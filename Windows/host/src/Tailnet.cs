using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Obj = System.Collections.Generic.Dictionary<string, object>;

internal static class Tailnet
{
    internal static JavaScriptSerializer Serializer()
    {
        return new JavaScriptSerializer { MaxJsonLength = 32 * 1024 * 1024 };
    }

    private static object Field(Obj obj, string name)
    {
        object value;
        return obj != null && obj.TryGetValue(name, out value) ? value : null;
    }

    private static string Str(Obj obj, string name) { return Field(obj, name) as string; }

    private static bool Matches(string selector, string candidate)
    {
        return !String.IsNullOrWhiteSpace(candidate)
            && String.Equals(selector.TrimEnd('.'), candidate.TrimEnd('.'), StringComparison.OrdinalIgnoreCase);
    }

    private static bool Matches(string selector, Obj peer)
    {
        if (Matches(selector, Str(peer, "ID")) || Matches(selector, Str(peer, "HostName"))
            || Matches(selector, Str(peer, "DNSName"))) return true;
        var ips = Field(peer, "TailscaleIPs") as object[];
        if (ips != null) foreach (var ip in ips) if (Matches(selector, ip as string)) return true;
        return false;
    }

    private static object MissingPath(string reason)
    {
        return new { state = "unavailable", reason = reason };
    }

    private static object PathFor(Obj status, string selector)
    {
        if (selector == null) return MissingPath("peer_not_requested");
        if (Str(status, "BackendState") != "Running") return MissingPath("backend_not_running");
        var peers = Field(status, "Peer") as Obj;
        if (peers == null) return MissingPath("peer_list_unavailable");
        Obj selected = null;
        foreach (var value in peers.Values) {
            var peer = value as Obj;
            if (peer == null || !Matches(selector, peer)) continue;
            if (selected != null) return MissingPath("ambiguous_peer");
            selected = peer;
        }
        if (selected == null) return MissingPath("peer_not_found");
        if (Object.Equals(Field(selected, "Online"), false)) return MissingPath("peer_offline");
        if (!Object.Equals(Field(selected, "Online"), true)) return MissingPath("peer_online_unknown");
        if (!Object.Equals(Field(selected, "Active"), true)) return MissingPath("no_active_path");

        // Match Tailscale CLI status precedence, and require explicit empty fields before inferring DERP.
        string direct = Str(selected, "CurAddr"), viaPeer = Str(selected, "PeerRelay");
        string kind;
        if (!String.IsNullOrWhiteSpace(direct)) kind = "direct";
        else if (direct == "" && !String.IsNullOrWhiteSpace(viaPeer)) kind = "peer-relay";
        else if (direct == "" && viaPeer == "" && !String.IsNullOrWhiteSpace(Str(selected, "Relay"))) kind = "derp";
        else return MissingPath("path_fields_unavailable");
        return new { state = "available", kind = kind, source = "tailscale.status.json.active_peer" };
    }

    internal static object Decode(string json, string selector)
    {
        var status = Serializer().DeserializeObject(json) as Obj;
        if (status == null) return Failure("invalid_status");
        string backend = Str(status, "BackendState");
        switch (backend) {
            case "NoState": case "Starting": case "Running": case "Stopped": case "NeedsLogin":
            case "NeedsMachineAuth": case "InUseOtherUser": break;
            default: return Failure("unknown_backend_state");
        }
        return new { state = "available", backend = backend, path = PathFor(status, selector) };
    }

    private static object Failure(string reason)
    {
        return new { state = "unavailable", reason = reason, path = MissingPath(reason) };
    }

    public static object Read(string selector)
    {
        string cli = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            "Tailscale", "tailscale.exe");
        if (!File.Exists(cli)) return Failure("cli_not_found");
        try {
            var info = new ProcessStartInfo(cli, "status --json") {
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true
            };
            using (var child = Process.Start(info)) {
                var output = child.StandardOutput.ReadToEndAsync();
                var error = child.StandardError.ReadToEndAsync();
                if (!child.WaitForExit(5000)) {
                    try { child.Kill(); } catch (InvalidOperationException) {}
                    return Failure("cli_timeout");
                }
                if (!Task.WaitAll(new Task[] { output, error }, 1000)) return Failure("cli_timeout");
                if (child.ExitCode != 0) return Failure("cli_failed");
                return Decode(output.Result, selector);
            }
        } catch (Exception ex) {
            if (ex is InvalidOperationException || ex is ArgumentException || ex is IOException
                || ex is System.ComponentModel.Win32Exception || ex is AggregateException || ex is UnauthorizedAccessException)
                return Failure("status_unreadable");
            throw;
        }
    }
}
