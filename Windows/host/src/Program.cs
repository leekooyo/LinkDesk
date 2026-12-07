using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Net;
using System.ServiceProcess;
using System.Text;
using System.Threading;
using System.Windows.Forms;

internal static class Program
{
    private static string Service(string name)
    {
        try {
            using (var service = new ServiceController(name)) return service.Status.ToString();
        } catch (InvalidOperationException ex) {
            var cause = ex.InnerException as Win32Exception;
            return cause != null && cause.NativeErrorCode == 1060 ? "not_installed" : "unavailable";
        } catch (Win32Exception) { return "unavailable"; }
    }

    private static string SunshineProcess()
    {
        try {
            var processes = Process.GetProcessesByName("sunshine");
            foreach (var process in processes) process.Dispose();
            return processes.Length > 0 ? "running" : "not_observed";
        } catch (Win32Exception) { return "unavailable"; }
          catch (InvalidOperationException) { return "unavailable"; }
    }

    internal static object Snapshot(string peer)
    {
        return new {
            schemaVersion = 1, observedUtc = DateTime.UtcNow.ToString("o"),
            displays = Displays.Read(),
            sunshine = new { service = Service("SunshineService"), process = SunshineProcess() },
            tailscale = new { service = Service("Tailscale"), status = Tailnet.Read(peer) }
        };
    }

    [STAThread]
    public static int Main(string[] args)
    {
        if (args.Length == 0 || (args.Length == 1 && args[0] == "ui")) {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new HostForm());
            return 0;
        }
        if (args.Length == 1 && (args[0] == "--help" || args[0] == "-h")) {
            Console.WriteLine("LinkDeskHost ui | status [--peer NAME_OR_IP | --peer-stdin]");
            Console.WriteLine("LinkDeskHost devices --state FILE --grants BASE");
            Console.WriteLine("LinkDeskHost grant|revoke --state FILE --grants BASE --device SHA256");
            Console.WriteLine("LinkDeskHost serve --state FILE --grants BASE --cert FILE --key FILE --bind IP [--base-port N]");
            return 0;
        }
        if (args[0] == "devices" || args[0] == "grant" || args[0] == "revoke" || args[0] == "serve")
            return AuthorizationCommand(args);
        string peer = null;
        if (args[0] != "status") return Usage();
        if (args.Length == 3 && args[1] == "--peer") peer = args[2];
        else if (args.Length == 2 && args[1] == "--peer-stdin") peer = Console.ReadLine() ?? "";
        else if (args.Length != 1) return Usage();
        if (peer != null) {
            peer = peer.Trim();
            if (peer.Length == 0 || peer.Length > 512 || peer.Any(Char.IsControl)) return Usage();
        }
        Console.OutputEncoding = new UTF8Encoding(false);
        Console.WriteLine(Tailnet.Serializer().Serialize(Snapshot(peer)));
        return 0;
    }

    private static int AuthorizationCommand(string[] args)
    {
        string command = args[0];
        var options = new Dictionary<string, string>(StringComparer.Ordinal);
        string[] allowed = command == "devices" ? new[] { "--state", "--grants" } :
            command == "serve" ? new[] { "--state", "--grants", "--cert", "--key", "--bind", "--base-port" } :
            new[] { "--state", "--grants", "--device" };
        for (int i = 1; i < args.Length; i += 2) {
            if (i + 1 >= args.Length || !allowed.Contains(args[i]) || options.ContainsKey(args[i])) return Usage();
            options.Add(args[i], args[i + 1]);
        }
        if (allowed.Any(key => key != "--base-port" && !options.ContainsKey(key))) return Usage();
        Console.OutputEncoding = new UTF8Encoding(false);
        try {
            string state = HostAuthorization.LocalPath(options["--state"]);
            string basePath = HostAuthorization.LocalPath(options["--grants"]);
            string grants = HostAuthorization.ScopedGrantsPath(state, basePath);
            if (command == "devices") {
                var devices = HostAuthorization.Devices(state).Select(d => new {
                    name = d.Name, sha256 = d.Thumbprint, granted = HostAuthorization.IsGranted(grants, d.Thumbprint)
                }).ToArray();
                Console.WriteLine(Tailnet.Serializer().Serialize(new { devices = devices }));
            } else if (command == "serve") {
                int port = 47989;
                IPAddress bind;
                if (!IPAddress.TryParse(options["--bind"], out bind) ||
                    (options.ContainsKey("--base-port") && !Int32.TryParse(options["--base-port"], out port)) ||
                    port < 1 || port > 65503) return Usage();
                using (var server = new CapabilityServer(state, HostAuthorization.LocalPath(options["--cert"]),
                        HostAuthorization.LocalPath(options["--key"]), grants, bind, port + 32))
                using (var quit = new ManualResetEvent(false)) {
                    ConsoleCancelEventHandler stop = (sender, e) => { e.Cancel = true; quit.Set(); };
                    Console.CancelKeyPress += stop;
                    try {
                        server.Start();
                        Console.WriteLine(Tailnet.Serializer().Serialize(new { listening = true, address = bind.ToString(), port = port + 32 }));
                        Console.Out.Flush();
                        quit.WaitOne();
                    } finally { Console.CancelKeyPress -= stop; }
                }
            } else {
                string thumbprint = HostAuthorization.Normalize(options["--device"]);
                HostAuthorization.Change(state, basePath, thumbprint, command == "grant");
                Console.WriteLine(Tailnet.Serializer().Serialize(new { sha256 = thumbprint, granted = command == "grant" }));
            }
            return 0;
        } catch (Exception ex) {
            // Parsers can include fragments of malformed configuration in their messages.
            Console.Error.WriteLine("Authorization command failed (" + ex.GetType().Name + "). Check the local paths, device and configuration.");
            return 1;
        }
    }

    private static int Usage()
    {
        Console.Error.WriteLine("Invalid arguments. Run LinkDeskHost --help.");
        return 2;
    }
}
