using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

internal static class Displays
{
    private const uint ActivePaths = 2;
    private const int InsufficientBuffer = 122;

    [StructLayout(LayoutKind.Sequential)]
    private struct Luid { public uint Low; public int High; }

    [StructLayout(LayoutKind.Sequential)]
    private struct Source { public Luid Adapter; public uint Id, Mode, Flags; }

    [StructLayout(LayoutKind.Sequential)]
    private struct Target
    {
        public Luid Adapter;
        public uint Id, Mode, Technology, Rotation, Scaling, RateNum, RateDen, Scan, Available, Flags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct DisplayPath { public Source Source; public Target Target; public uint Flags; }

    // DISPLAYCONFIG_MODE_INFO contains a native union. These offsets select its source-mode variant.
    [StructLayout(LayoutKind.Explicit, Size = 64)]
    private struct Mode
    {
        [FieldOffset(0)] public uint Type;
        [FieldOffset(16)] public uint Width;
        [FieldOffset(20)] public uint Height;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Header { public uint Type, Size; public Luid Adapter; public uint Id; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct SourceName
    {
        public Header Header;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct TargetName
    {
        public Header Header;
        public uint Flags, Technology;
        public ushort Manufacturer, Product;
        public uint Connector;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string FriendlyName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DevicePath;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DeviceInfo
    {
        public uint Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key;
    }

    [DllImport("user32.dll")]
    private static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
    [DllImport("user32.dll")]
    private static extern int QueryDisplayConfig(uint flags, ref uint count, [Out] DisplayPath[] paths,
        ref uint modeCount, [Out] Mode[] modes, IntPtr topology);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo", CharSet = CharSet.Unicode)]
    private static extern int GetSourceName(ref SourceName source);
    [DllImport("user32.dll", EntryPoint = "DisplayConfigGetDeviceInfo", CharSet = CharSet.Unicode)]
    private static extern int GetTargetName(ref TargetName target);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplayDevices(string device, uint index, ref DeviceInfo info, uint flags);

    private static Dictionary<string, bool> ReadPrimaryFlags()
    {
        var names = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
        for (uint i = 0; ; i++) {
            var device = new DeviceInfo { Size = (uint)Marshal.SizeOf(typeof(DeviceInfo)) };
            if (!EnumDisplayDevices(null, i, ref device, 0)) break;
            names[device.Name] = (device.Flags & 4) != 0;
        }
        return names;
    }

    public static object Read()
    {
        for (int attempt = 0; attempt < 3; attempt++) {
            uint pathCount, modeCount;
            int rc = GetDisplayConfigBufferSizes(ActivePaths, out pathCount, out modeCount);
            if (rc != 0) return Failure(rc);
            var paths = new DisplayPath[pathCount];
            var modes = new Mode[modeCount];
            rc = QueryDisplayConfig(ActivePaths, ref pathCount, paths, ref modeCount, modes, IntPtr.Zero);
            if (rc == InsufficientBuffer) continue;
            if (rc != 0) return Failure(rc);

            var primary = ReadPrimaryFlags();
            var items = new List<object>();
            for (int i = 0; i < pathCount; i++) {
                var p = paths[i];
                var source = new SourceName { Header = new Header { Type = 1, Size = (uint)Marshal.SizeOf(typeof(SourceName)),
                    Adapter = p.Source.Adapter, Id = p.Source.Id } };
                var target = new TargetName { Header = new Header { Type = 2, Size = (uint)Marshal.SizeOf(typeof(TargetName)),
                    Adapter = p.Target.Adapter, Id = p.Target.Id } };
                string sourceName = GetSourceName(ref source) == 0 ? source.Device : null;
                string model = GetTargetName(ref target) == 0 && !String.IsNullOrWhiteSpace(target.FriendlyName)
                    ? target.FriendlyName : null;
                bool isPrimary;
                bool? primaryValue = sourceName != null && primary.TryGetValue(sourceName, out isPrimary) ? (bool?)isPrimary : null;
                var idx = p.Source.Mode;
                bool hasSize = idx < modeCount && modes[idx].Type == 1 && modes[idx].Width > 0 && modes[idx].Height > 0;
                items.Add(new {
                    source = sourceName, targetId = p.Target.Id, model = model, primary = primaryValue,
                    width = hasSize ? (uint?)modes[idx].Width : null,
                    height = hasSize ? (uint?)modes[idx].Height : null,
                    refreshHz = p.Target.RateNum > 0 && p.Target.RateDen > 0
                        ? (double?)Math.Round((double)p.Target.RateNum / p.Target.RateDen, 3) : null
                });
            }
            return new { state = "available", source = "QueryDisplayConfig.active", items = items };
        }
        return Failure(InsufficientBuffer);
    }

    private static object Failure(int code)
    {
        return new { state = "unavailable", source = "QueryDisplayConfig.active", win32Error = code, items = new object[0] };
    }
}
