using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;

internal static class HostAuthorization
{
    internal sealed class Device
    {
        public string Name;
        public string Thumbprint;
    }

    internal static string LocalPath(string path)
    {
        if (String.IsNullOrWhiteSpace(path)) throw new ArgumentException("请选择本机文件。");
        string full = Path.GetFullPath(path);
        if (full.StartsWith(@"\\", StringComparison.Ordinal) ||
            new DriveInfo(Path.GetPathRoot(full)).DriveType == DriveType.Network)
            throw new ArgumentException("配置和授权文件必须位于本机磁盘。");
        return full;
    }

    private static string ReadText(string path)
    {
        using (var stream = new FileStream(LocalPath(path), FileMode.Open, FileAccess.Read,
                                            FileShare.ReadWrite | FileShare.Delete))
        using (var reader = new StreamReader(stream, Encoding.UTF8, true)) return reader.ReadToEnd();
    }

    private static Dictionary<string, object> ParseObject(string path)
    {
        var obj = Tailnet.Serializer().DeserializeObject(ReadText(path)) as Dictionary<string, object>;
        if (obj == null) throw new InvalidDataException("配置文件格式无效。");
        return obj;
    }

    private static object Field(Dictionary<string, object> obj, string name)
    {
        object value;
        return obj.TryGetValue(name, out value) ? value : null;
    }

    private static Dictionary<string, object> Root(string path)
    {
        var root = Field(ParseObject(path), "root") as Dictionary<string, object>;
        if (root == null) throw new InvalidDataException("缺少 Sunshine root 配置。");
        return root;
    }

    private static string HexHash(byte[] value)
    {
        using (var sha = SHA256.Create())
            return BitConverter.ToString(sha.ComputeHash(value)).Replace("-", "");
    }

    internal static string Fingerprint(X509Certificate cert)
    {
        return HexHash(cert.GetRawCertData());
    }

    internal static string Normalize(string value)
    {
        if (value == null || value.Length != 64 || !value.All(Uri.IsHexDigit))
            throw new ArgumentException("需要 64 位十六进制 SHA256 设备指纹。");
        return value.ToUpperInvariant();
    }

    internal static List<Device> Devices(string statePath)
    {
        object raw = Field(Root(statePath), "named_devices");
        var result = new List<Device>();
        if (raw == null || Object.Equals(raw, "")) return result;
        var entries = raw as object[];
        if (entries == null) throw new InvalidDataException("Sunshine 设备列表格式无效。");
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (object item in entries) {
            var entry = item as Dictionary<string, object>;
            if (entry == null) continue;
            bool enabled;
            if (!Boolean.TryParse(Convert.ToString(Field(entry, "enabled"), CultureInfo.InvariantCulture), out enabled) || !enabled) continue;
            string pem = Field(entry, "cert") as string;
            if (String.IsNullOrWhiteSpace(pem)) continue;
            const string first = "-----BEGIN CERTIFICATE-----", last = "-----END CERTIFICATE-----";
            pem = pem.Trim();
            if (!pem.StartsWith(first, StringComparison.Ordinal) || !pem.EndsWith(last, StringComparison.Ordinal)) continue;
            string thumbprint;
            try {
                byte[] der = Convert.FromBase64String(pem.Substring(first.Length, pem.Length - first.Length - last.Length));
                if (X509Certificate2.GetCertContentType(der) != X509ContentType.Cert) continue;
                using (var cert = new X509Certificate2(der)) thumbprint = Fingerprint(cert);
            } catch (FormatException) { continue; }
              catch (CryptographicException) { continue; }
            if (!seen.Add(thumbprint)) continue;
            string name = Field(entry, "name") as string ?? "";
            name = new string(name.Where(c => !Char.IsControl(c)).Take(128).ToArray()).Trim();
            result.Add(new Device { Name = name.Length == 0 ? "未命名设备" : name, Thumbprint = thumbprint });
        }
        return result;
    }

    internal static bool IsPaired(string statePath, string thumbprint)
    {
        string valid = Normalize(thumbprint);
        return Devices(statePath).Any(device => device.Thumbprint == valid);
    }

    private static string Scope(string statePath)
    {
        string identity = Field(Root(statePath), "uniqueid") as string;
        if (String.IsNullOrWhiteSpace(identity)) throw new InvalidDataException("缺少 Sunshine 主机标识。");
        return HexHash(Encoding.UTF8.GetBytes(LocalPath(statePath).ToUpperInvariant() + "\n" + identity));
    }

    internal static string ScopedGrantsPath(string statePath, string grantsPath)
    {
        return LocalPath(grantsPath) + "." + Scope(statePath) + ".json";
    }

    private static HashSet<string> ReadGrants(string path)
    {
        var grants = new HashSet<string>(StringComparer.Ordinal);
        try {
            var data = ParseObject(path);
            var list = Field(data, "devices") as object[];
            if (list == null || !Object.Equals(Field(data, "version"), 1)) throw new InvalidDataException("授权文件格式无效。");
            foreach (object value in list) grants.Add(Normalize(value as string));
        } catch (FileNotFoundException) { }
          catch (DirectoryNotFoundException) { }
        return grants;
    }

    internal static bool IsGranted(string grantsPath, string thumbprint)
    {
        return ReadGrants(grantsPath).Contains(Normalize(thumbprint));
    }

    internal static bool IsGrantedForHost(string statePath, string grantsPath, string thumbprint)
    {
        return LocalPath(grantsPath).EndsWith("." + Scope(statePath) + ".json", StringComparison.OrdinalIgnoreCase) &&
               IsGranted(grantsPath, thumbprint);
    }

    private static FileStream Lock(string path)
    {
        var timer = System.Diagnostics.Stopwatch.StartNew();
        while (true) {
            try { return new FileStream(path, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); }
            catch (IOException e) {
                int error = e.HResult & 65535;
                if ((error != 32 && error != 33) || timer.ElapsedMilliseconds >= 5000) throw;
                Thread.Sleep(25);
            }
        }
    }

    // The caller chooses a base path. Only its host-specific sibling stores capabilities.
    internal static void Change(string statePath, string basePath, string thumbprint, bool grant)
    {
        string device = Normalize(thumbprint);
        string path = ScopedGrantsPath(statePath, basePath);
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        using (Lock(path + ".lock")) {
            if (grant && !IsPaired(statePath, device)) throw new InvalidOperationException("只能授权当前已启用的配对设备。");
            if (ScopedGrantsPath(statePath, basePath) != path) throw new InvalidOperationException("主机配置已变化，请重新选择。");
            var grants = ReadGrants(path);
            if (!(grant ? grants.Add(device) : grants.Remove(device))) return;
            string tmp = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try {
                var data = Tailnet.Serializer().Serialize(new { version = 1, devices = grants.OrderBy(x => x).ToArray() });
                using (var file = new FileStream(tmp, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                    byte[] bytes = new UTF8Encoding(false).GetBytes(data);
                    file.Write(bytes, 0, bytes.Length);
                    file.Flush(true);
                }
                if (File.Exists(path)) File.Replace(tmp, path, null);
                else File.Move(tmp, path);
            } finally { if (File.Exists(tmp)) File.Delete(tmp); }
        }
    }
}
