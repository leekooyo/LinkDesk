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
using System.Threading;
using System.Threading.Tasks;

internal sealed class CapabilityServer : IDisposable
{
    private static readonly byte[] Request = Encoding.ASCII.GetBytes("LINKDESK/1 CAPABILITIES\n");
    private const int MaxClients = 16;
    private readonly object gate = new object();
    private readonly HashSet<TcpClient> clients = new HashSet<TcpClient>();
    private readonly string statePath, certPath, keyPath, grantsPath;
    private readonly TcpListener listener;
    private X509Certificate2 certificate;
    private bool disposed;

    public CapabilityServer(string statePath, string certPath, string keyPath, string grantsPath, IPAddress bind, int port)
    {
        this.statePath = HostAuthorization.LocalPath(statePath);
        this.certPath = HostAuthorization.LocalPath(certPath);
        this.keyPath = HostAuthorization.LocalPath(keyPath);
        this.grantsPath = HostAuthorization.LocalPath(grantsPath);
        listener = new TcpListener(bind, port);
    }

    public int BoundPort { get { return ((IPEndPoint)listener.LocalEndpoint).Port; } }

    public void Start()
    {
        lock (gate) {
            if (disposed) throw new ObjectDisposedException("CapabilityServer");
            if (certificate != null) throw new InvalidOperationException("Server already started.");
            certificate = LoadCertificate(certPath, keyPath);
            try { listener.Start(MaxClients); }
            catch { certificate.Dispose(); certificate = null; throw; }
        }
        AcceptClients();
    }

    internal static X509Certificate2 LoadCertificate(string certPath, string keyPath)
    {
        return SunshineCredentials.Load(certPath, keyPath);
    }

    private async void AcceptClients()
    {
        while (true) {
            TcpClient client;
            try { client = await listener.AcceptTcpClientAsync().ConfigureAwait(false); }
            catch (SocketException) { lock (gate) { if (disposed) return; } continue; }
            catch (ObjectDisposedException) { return; }
            catch (InvalidOperationException) { lock (gate) { if (disposed) return; } throw; }
            lock (gate) {
                if (disposed || clients.Count >= MaxClients) { client.Close(); if (disposed) return; continue; }
                clients.Add(client);
            }
            Handle(client);
        }
    }

    private bool AcceptCertificate(object sender, X509Certificate cert, X509Chain chain, SslPolicyErrors errors)
    {
        if (cert == null || (errors & SslPolicyErrors.RemoteCertificateNotAvailable) != 0) return false;
        using (var candidate = new X509Certificate2(cert)) {
            var now = DateTime.UtcNow;
            return candidate.NotBefore.ToUniversalTime() <= now && now <= candidate.NotAfter.ToUniversalTime()
                && CheckAccess(HostAuthorization.Fingerprint(candidate), false);
        }
    }

    private bool CheckAccess(string fingerprint, bool requireGrant)
    {
        try {
            return HostAuthorization.IsPaired(statePath, fingerprint)
                && (!requireGrant || HostAuthorization.IsGrantedForHost(statePath, grantsPath, fingerprint));
        } catch (Exception ex) {
            if (ex is IOException || ex is UnauthorizedAccessException || ex is FormatException
                || ex is ArgumentException || ex is InvalidOperationException || ex is CryptographicException
                || ex is InvalidDataException) return false;
            throw;
        }
    }

    private async void Handle(TcpClient client)
    {
        try {
            using (var deadline = new Timer(o => ((TcpClient)o).Close(), client, 12000, Timeout.Infinite))
            using (var stream = new SslStream(client.GetStream(), false, AcceptCertificate)) {
                await stream.AuthenticateAsServerAsync(certificate, true, SslProtocols.Tls12, false).ConfigureAwait(false);
                // Schannel may complete with no client certificate. Require authenticated possession before reading.
                if (!stream.IsMutuallyAuthenticated || stream.RemoteCertificate == null) return;
                int offset = 0;
                var buffer = new byte[Request.Length];
                while (offset < Request.Length) {
                    int read = await stream.ReadAsync(buffer, offset, buffer.Length - offset).ConfigureAwait(false);
                    if (read == 0) return;
                    for (int i = offset; i < offset + read; i++) if (buffer[i] != Request[i]) return;
                    offset += read;
                }
                string fp = HostAuthorization.Fingerprint(stream.RemoteCertificate);
                object response;
                if (!CheckAccess(fp, true))
                    response = new { version = 1, error = "not_authorized" };
                else {
                    var peer = ((IPEndPoint)client.Client.RemoteEndPoint).Address;
                    if (peer.IsIPv4MappedToIPv6) peer = peer.MapToIPv4();
                    response = new { version = 1, capabilities = new [] { "readStatus" }, status = Program.Snapshot(peer.ToString()) };
                }
                var bytes = Encoding.UTF8.GetBytes(Tailnet.Serializer().Serialize(response) + "\n");
                await stream.WriteAsync(bytes, 0, bytes.Length).ConfigureAwait(false);
            }
        } catch (Exception ex) {
            // Failed handshakes, closed sockets, malformed or unavailable authorization files fail closed.
            if (ex is OutOfMemoryException || ex is StackOverflowException || ex is AccessViolationException) throw;
        } finally {
            client.Close();
            lock (gate) {
                clients.Remove(client);
                if (disposed && clients.Count == 0) ReleaseCertificate();
            }
        }
    }

    private void ReleaseCertificate()
    {
        if (certificate != null) { certificate.Dispose(); certificate = null; }
    }

    public void Dispose()
    {
        TcpClient[] closing;
        lock (gate) {
            if (disposed) return;
            disposed = true;
            listener.Stop();
            closing = new TcpClient[clients.Count];
            clients.CopyTo(closing);
            if (clients.Count == 0) ReleaseCertificate();
        }
        foreach (var client in closing) client.Close();
    }
}
