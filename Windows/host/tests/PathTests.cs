using System;
using System.Collections.Generic;
using Obj = System.Collections.Generic.Dictionary<string, object>;

internal static class PathTests
{
    private static int count;
    private static Obj Peer(string id)
    {
        return new Obj { {"ID", id}, {"DNSName", "sample.test."}, {"HostName", "unit"}, {"TailscaleIPs", new [] {"192.0.2.1"}},
            {"Online", true}, {"Active", true}, {"CurAddr", ""}, {"PeerRelay", ""}, {"Relay", "region"} };
    }
    private static void Check(Obj peers, string lookup, string expected, string backend = "Running")
    {
        var codec = Tailnet.Serializer();
        var fields = new Obj { {"BackendState", backend}, {"Peer", peers} };
        var output = codec.Serialize(Tailnet.Decode(codec.Serialize(fields), lookup));
        var path = (Obj)((Obj)codec.DeserializeObject(output))["path"];
        if (!Object.Equals(path.ContainsKey("kind") ? path["kind"] : path["reason"], expected))
            throw new Exception("Expected " + expected + ", got " + output);
        string state = path.ContainsKey("kind") ? "available" : "unavailable";
        if (!Object.Equals(path["state"], state) || (state == "available" && !path.ContainsKey("source")))
            throw new Exception("Incorrect path state or source");
        foreach (string secret in new[] {"sample.test", "192.0.2.1", "region", "relay-id", "endpoint"}) {
            if (output.Contains(secret)) throw new Exception("Identifier leak");
        }
        count++;
    }
    public static int Main()
    {
        var p = Peer("id1");
        var peers = new Obj { {"key1", p} };
        Check(peers, null, "peer_not_requested");
        Check(peers, "absent", "peer_not_found");
        Check(peers, "ID1", "derp");
        Check(peers, "UNIT", "derp");
        Check(peers, "sample.test", "derp");
        p["PeerRelay"] = "relay-id";
        Check(peers, "192.0.2.1", "peer-relay");
        p["CurAddr"] = "endpoint";
        Check(peers, "unit", "direct");
        p["Online"] = false;
        Check(peers, "unit", "peer_offline");
        p["Online"] = true;
        p["Active"] = false;
        Check(peers, "unit", "no_active_path");
        p.Remove("Online");
        Check(peers, "unit", "peer_online_unknown");
        p["Active"] = p["Online"] = true;
        p["CurAddr"] = ""; p.Remove("PeerRelay");
        Check(peers, "unit", "path_fields_unavailable");
        p["PeerRelay"] = ""; p["Relay"] = "";
        Check(peers, "unit", "path_fields_unavailable");
        peers["key2"] = Peer("id2");
        Check(peers, "unit", "ambiguous_peer");
        Check(peers, "unit", "backend_not_running", "Stopped");
        Check(null, "unit", "peer_list_unavailable");
        Check(peers, "unit", "unknown_backend_state", "surprise");
        Console.WriteLine("PATH_CASES_PASS=" + count);
        return 0;
    }
}
