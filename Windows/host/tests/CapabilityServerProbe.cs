using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;

internal static class CapabilityServerProbe
{
    private static int port;
    private static string pinned;
    private static int checks;

    private static void Check(bool success, string what)
    {
        if (!success) throw new Exception(what);
        Console.WriteLine("PASS " + what);
        checks++;
    }

    private static X509Certificate2 Identity(string name)
    {
        using (var key = new RSACng(2048)) {
            var request = new CertificateRequest("CN=" + name, key, HashAlgorithmName.SHA256, RSASignaturePadding.Pkcs1);
            using (var cert = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddDays(1))) {
                byte[] pfx = cert.Export(X509ContentType.Pfx);
                try { return new X509Certificate2(pfx, (string)null, X509KeyStorageFlags.DefaultKeySet); }
                finally { Array.Clear(pfx, 0, pfx.Length); }
            }
        }
    }

    private static string Exchange(X509Certificate2 identity, string instruction, Action afterHandshake)
    {
        using (var client = new TcpClient()) {
            client.ReceiveTimeout = client.SendTimeout = 8000;
            client.Connect(IPAddress.Loopback, port);
            using (var tls = new SslStream(client.GetStream(), false,
                (s, c, chain, errors) => c != null && HostAuthorization.Fingerprint(c) == pinned,
                (s, target, local, remote, issuers) => identity)) {
                var collection = new X509CertificateCollection();
                if (identity != null) collection.Add(identity);
                tls.AuthenticateAsClient("probe", collection, SslProtocols.Tls12, false);
                if (afterHandshake != null) afterHandshake();
                var bytes = Encoding.ASCII.GetBytes(instruction);
                tls.Write(bytes, 0, bytes.Length);
                using (var input = new StreamReader(tls, Encoding.UTF8)) return input.ReadLine();
            }
        }
    }

    private static bool Refused(X509Certificate2 id, string request, Action afterHandshake = null)
    {
        try { return Exchange(id, request, afterHandshake) == null; }
        catch (IOException) { return true; }
        catch (AuthenticationException) { return true; }
        catch (SocketException) { return true; }
    }

    private static bool Denied(string json)
    {
        if (json == null) return false;
        var data = Tailnet.Serializer().DeserializeObject(json) as Dictionary<string, object>;
        return data != null && data.Count == 2 && Object.Equals(data["error"], "not_authorized") && Object.Equals(data["version"], 1);
    }

    public static int Main(string[] args)
    {
        const string read = "LINKDESK/1 CAPABILITIES\n";
        string fixture = Path.GetFullPath(args[0]);
        string scratch = Path.Combine(Path.GetFullPath(args[1]), "tls-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(scratch);
        string state = Path.Combine(scratch, "state.json"), grants = Path.Combine(scratch, "grants");
        try {
            using (var client = Identity("probe-paired"))
            using (var stranger = Identity("probe-unpaired"))
            using (var server = CapabilityServer.LoadCertificate(Path.Combine(fixture,"cert.pem"), Path.Combine(fixture,"key.pem"))) {
                pinned = HostAuthorization.Fingerprint(server);
                string cert = "-----BEGIN CERTIFICATE-----\n" + Convert.ToBase64String(client.RawData) + "\n-----END CERTIFICATE-----\n";
                Action<bool> enabled = on => File.WriteAllText(state, Tailnet.Serializer().Serialize(
                    new { root = new { uniqueid = "loopback", named_devices = new[] { new { cert=cert, enabled=on, name="QA" } } } }));
                enabled(true);
                string fp = HostAuthorization.Fingerprint(client);
                string derived = HostAuthorization.ScopedGrantsPath(state, grants);
                using (var service = new CapabilityServer(state, Path.Combine(fixture,"cert.pem"), Path.Combine(fixture,"key.pem"),
                       derived, IPAddress.Loopback, 0)) {
                    service.Start(); port = service.BoundPort;
                    bool clientHandshakeReturned = false;
                    Check(Refused(stranger, read, () => clientHandshakeReturned = true), "unpaired Schannel client refused");
                    Console.WriteLine("UNPAIRED_CLIENT_HANDSHAKE_RETURNED=" + clientHandshakeReturned);
                    Check(Refused(null, read), "missing client certificate refused");
                    Check(Denied(Exchange(client, read, null)), "paired without grant returns only not_authorized");
                    HostAuthorization.Change(state, grants, fp, true);
                    using (var contender = new CapabilityServer(state, Path.Combine(fixture,"cert.pem"), Path.Combine(fixture,"key.pem"),
                               derived, IPAddress.Loopback, port)) {
                        bool occupied = false;
                        try { contender.Start(); } catch (SocketException) { occupied = true; }
                        Check(occupied, "failed bind releases the temporary server key");
                    }
                    using (var stalled = new TcpClient()) {
                        stalled.ReceiveTimeout = 15500;
                        stalled.Connect(IPAddress.Loopback, port);
                        string ok = Exchange(client, read, null);
                        var data = (Dictionary<string,object>)Tailnet.Serializer().DeserializeObject(ok);
                        Check(data.ContainsKey("status") && ((object[])data["capabilities"]).Length == 1,
                              "authorized Schannel mTLS snapshot during pending handshake");
                        bool closed;
                        try { closed = stalled.GetStream().ReadByte() < 0; }
                        catch (IOException ex) {
                            var cause = ex.InnerException as SocketException;
                            closed = cause != null && cause.SocketErrorCode == SocketError.ConnectionReset;
                        }
                        Check(closed, "stalled handshake closed by the deadline");
                    }
                    Check(Refused(client, "LINKDESK/1 OTHER\n"), "invalid request refused");
                    Check(Denied(Exchange(client, read, () => HostAuthorization.Change(state, grants, fp, false))),
                          "grant checked again after TLS handshake");
                    HostAuthorization.Change(state, grants, fp, true);
                    Check(Denied(Exchange(client, read, () => enabled(false))), "pairing checked again after TLS handshake");
                    Check(Refused(client, read), "disabled paired certificate refused");
                }
            }
            Console.WriteLine("TLS_PROBE_CHECKS=" + checks);
            return 0;
        } catch (Exception ex) {
            for (var error = ex; error != null; error = error.InnerException)
                Console.Error.WriteLine(error.GetType().Name + " " + error.HResult.ToString("X") + " " + error.Message + " " + error.StackTrace);
            return 1;
        } finally { Directory.Delete(scratch, true); }
    }
}
