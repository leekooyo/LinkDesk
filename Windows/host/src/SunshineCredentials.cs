using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

internal static class SunshineCredentials
{
    [StructLayout(LayoutKind.Sequential)]
    private struct Blob { public int Count; public IntPtr Data; }
    [StructLayout(LayoutKind.Sequential)]
    private struct Algorithm { public IntPtr Oid; public Blob Parameters; }
    [StructLayout(LayoutKind.Sequential)]
    private struct PrivateKeyInfo { public uint Version; public Algorithm Algorithm; public Blob Key; public IntPtr Attributes; }

    [DllImport("crypt32.dll", SetLastError = true)]
    private static extern bool CryptDecodeObjectEx(uint encoding, IntPtr type, byte[] encoded, int count,
        uint flags, IntPtr parameters, out IntPtr decoded, ref int size);
    [DllImport("kernel32.dll")]
    private static extern IntPtr LocalFree(IntPtr handle);

    private static byte[] ReadPem(string path, string label)
    {
        string begin = "-----BEGIN " + label + "-----", end = "-----END " + label + "-----";
        string pem = File.ReadAllText(path);
        int start = pem.IndexOf(begin, StringComparison.Ordinal);
        int finish = start < 0 ? -1 : pem.IndexOf(end, start + begin.Length, StringComparison.Ordinal);
        if (finish < 0) throw new CryptographicException("Unsupported certificate or key format.");
        return Convert.FromBase64String(pem.Substring(start + begin.Length, finish - start - begin.Length));
    }

    // Let Windows parse DER. PKCS_PRIVATE_KEY_INFO contains PKCS#1, and PKCS_RSA_PRIVATE_KEY
    // decodes that RSA key to a CryptoAPI PRIVATEKEYBLOB.
    private static byte[] Decode(byte[] input, bool unwrapPkcs8)
    {
        int size = 0;
        IntPtr block;
        if (!CryptDecodeObjectEx(1, new IntPtr(unwrapPkcs8 ? 44 : 43), input, input.Length, 0x8000,
                                 IntPtr.Zero, out block, ref size))
            throw new CryptographicException(Marshal.GetLastWin32Error());
        try {
            int length = size;
            IntPtr data = block;
            if (unwrapPkcs8) {
                var key = (PrivateKeyInfo)Marshal.PtrToStructure(block, typeof(PrivateKeyInfo));
                if (Marshal.PtrToStringAnsi(key.Algorithm.Oid) != "1.2.840.113549.1.1.1")
                    throw new CryptographicException("Expected a Sunshine RSA key.");
                length = key.Key.Count;
                data = key.Key.Data;
            }
            var bytes = new byte[length];
            Marshal.Copy(data, bytes, 0, length);
            return bytes;
        } finally {
            Marshal.Copy(new byte[size], 0, block, size);
            LocalFree(block);
        }
    }

    public static X509Certificate2 Load(string certPath, string keyPath)
    {
        byte[] key = ReadPem(keyPath, "PRIVATE KEY"), inner = null, blob = null, pfx = null;
        try {
            inner = Decode(key, true);
            blob = Decode(inner, false);
            using (var cert = new X509Certificate2(ReadPem(certPath, "CERTIFICATE")))
            using (var rsa = new RSACryptoServiceProvider(new CspParameters(24) {
                Flags = CspProviderFlags.CreateEphemeralKey
            })) {
                rsa.ImportCspBlob(blob);
                using (var combined = cert.CopyWithPrivateKey(rsa)) {
                    pfx = combined.Export(X509ContentType.Pfx);
                    // DefaultKeySet gives Framework Schannel a named key. It is released with the certificate.
                    return new X509Certificate2(pfx, (string)null, X509KeyStorageFlags.DefaultKeySet);
                }
            }
        } finally {
            foreach (var bytes in new [] {key, inner, blob, pfx})
                if (bytes != null) Array.Clear(bytes, 0, bytes.Length);
        }
    }
}
