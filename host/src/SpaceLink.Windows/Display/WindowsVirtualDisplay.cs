using System.Runtime.InteropServices;
using SpaceLink.Core.Display;
using SpaceLink.Windows.Video;

namespace SpaceLink.Windows.Display;

/// <summary>
/// The virtual monitors of the Virtual Display Driver (github.com/VirtualDrivers/Virtual-Display-Driver,
/// MIT, signed by SignPath Foundation), installed once by SpaceLink Host
/// with administrator rights. The driver offers <see cref="VirtualDisplayModes.MonitorCount"/>
/// monitors with the modes in <see cref="VirtualDisplayModes"/>; this class
/// attaches one to the desktop at a mode, detaches it, and switches the PC's
/// own displays off and on, all with the ordinary display settings API (no
/// administrator rights). Monitors nobody uses are kept detached: Windows
/// attaches all of them whenever it applies a topology.
/// </summary>
public sealed class WindowsVirtualDisplay : IVirtualDisplay
{
    /// <summary>Adapter name from the driver's INF.</summary>
    public const string AdapterName = "Virtual Display Driver";

    /// <summary>Where the driver reads vdd_settings.xml.</summary>
    public const string ConfigFolder = @"C:\VirtualDisplayDriver";

    private readonly HashSet<string> _shown = [];
    private bool _turnedPcDisplaysOff;

    /// <summary>GDI names (\\.\DISPLAYn) of the driver's monitors, in a stable order; empty when it is not installed or not running.</summary>
    public static IReadOnlyList<string> FindDevices()
    {
        var names = new List<string>();
        var device = NewDisplayDevice();
        for (uint i = 0; EnumDisplayDevicesW(null, i, ref device, 0); i++)
        {
            if (device.DeviceString.Contains(AdapterName, StringComparison.OrdinalIgnoreCase))
            {
                names.Add(device.DeviceName);
            }

            device = NewDisplayDevice();
        }

        return names;
    }

    public int MonitorCount => FindDevices().Count;

    public async Task<string> ShowAsync(int monitor, int width, int height, bool onlyScreen, CancellationToken cancellationToken)
    {
        var names = FindDevices();
        if (monitor < 0 || monitor >= names.Count)
        {
            throw new InvalidOperationException(names.Count == 0
                ? "The virtual display driver is not installed."
                : $"The virtual display driver offers {names.Count} monitors; update it for more.");
        }

        var name = names[monitor];
        lock (_shown)
        {
            _shown.Add(name);
        }

        if (OutputSize(name) is null)
        {
            // Windows may hold the monitor as a copy of another display (it
            // picks Duplicate when a monitor first appears) or off. Extend
            // gives it a desktop of its own, which can then be sized and placed.
            // Windows applies the topology a moment later and with a mode of
            // its own choosing, so wait for it before setting ours.
            Check(SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend), "extend");
            await WaitUntilAsync(() => OutputSize(name) is not null, cancellationToken).ConfigureAwait(false);
        }

        if (onlyScreen && !_turnedPcDisplaysOff)
        {
            // Windows' "Second screen only" (Win+P).
            Check(SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExternal), "second screen only");
            _turnedPcDisplaysOff = true;
            await WaitUntilAsync(() => OnlyVirtualsAttached(names), cancellationToken).ConfigureAwait(false);
        }
        else if (!onlyScreen && _turnedPcDisplaysOff)
        {
            Check(SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend), "extend");
            _turnedPcDisplaysOff = false;
            await WaitUntilAsync(() => !OnlyVirtualsAttached(names), cancellationToken).ConfigureAwait(false);
        }

        // A topology brings up every monitor of the driver; keep only those in use.
        DetachUnused(names);

        // To the right of everything else on the desktop (the PC's displays,
        // other devices' monitors), in the physical pixels DXGI reports.
        var left = RightEdgeOfOthers(name);
        for (var attempt = 0; attempt < 3; attempt++)
        {
            var mode = NewDevMode();
            mode.dmPelsWidth = (uint)width;
            mode.dmPelsHeight = (uint)height;
            mode.dmPositionX = left;
            mode.dmPositionY = 0;
            mode.dmFields = DmPelsWidth | DmPelsHeight | DmPosition;
            Check(ChangeDisplaySettingsExW(name, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero), "set mode");
            Check(ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero), "apply");
            if (await WaitUntilAsync(() => CurrentMode(name) == (width, height) && OutputSize(name) is not null, cancellationToken).ConfigureAwait(false))
            {
                return name;
            }
        }

        throw new InvalidOperationException($"The virtual display did not come up at {width}×{height} (it is {CurrentMode(name)?.ToString() ?? "off"}).");
    }

    public Task HideAsync(int monitor)
    {
        var names = FindDevices();
        bool last;
        lock (_shown)
        {
            if (monitor >= 0 && monitor < names.Count)
            {
                _shown.Remove(names[monitor]);
            }

            last = _shown.Count == 0;
        }

        if (last && _turnedPcDisplaysOff)
        {
            // The PC's displays first, so there is never no display at all.
            _ = SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend);
            _turnedPcDisplaysOff = false;
        }

        DetachUnused(names);
        return Task.CompletedTask;
    }

    /// <summary>Detaches every monitor of the driver that no viewer uses.</summary>
    private void DetachUnused(IReadOnlyList<string> names)
    {
        List<string> unused;
        lock (_shown)
        {
            unused = [.. names.Where(n => !_shown.Contains(n) && OutputSize(n) is not null)];
        }

        if (unused.Count == 0)
        {
            return;
        }

        foreach (var name in unused)
        {
            var mode = NewDevMode();
            mode.dmFields = DmPelsWidth | DmPelsHeight | DmPosition; // 0×0 detaches
            _ = ChangeDisplaySettingsExW(name, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero);
        }

        _ = ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
    }

    /// <summary>The display's current mode in real pixels, or null while it is detached.</summary>
    private static (int Width, int Height)? CurrentMode(string name)
    {
        var mode = NewDevMode();
        return EnumDisplaySettingsW(name, EnumCurrentSettings, ref mode) && mode.dmPelsWidth > 0
            ? ((int)mode.dmPelsWidth, (int)mode.dmPelsHeight)
            : null;
    }

    /// <summary>Polls for up to two seconds.</summary>
    private static async Task<bool> WaitUntilAsync(Func<bool> condition, CancellationToken cancellationToken)
    {
        for (var waited = 0; waited < 2000; waited += 100)
        {
            if (condition())
            {
                return true;
            }

            await Task.Delay(100, cancellationToken).ConfigureAwait(false);
        }

        return condition();
    }

    private static int RightEdgeOfOthers(string name)
    {
        var right = 0;
        DxgiScreenStreamSource.ForEachOutput((_, _, description) =>
        {
            if (description.DeviceName != name)
            {
                right = Math.Max(right, description.DesktopCoordinates.Right);
            }

            return false;
        });
        return right;
    }

    /// <summary>
    /// Detaches virtual monitors left attached (SpaceLink Host ended while
    /// clients were connected) and turns the PC's displays on if only they were on.
    /// </summary>
    public static void CleanUpAfterUnexpectedExit()
    {
        var names = FindDevices();
        if (names.Count == 0)
        {
            return;
        }

        if (names.Any(n => OutputSize(n) is not null))
        {
            var display = new WindowsVirtualDisplay { _turnedPcDisplaysOff = OnlyVirtualsAttached(names) };
            display.HideAsync(-1).GetAwaiter().GetResult();
        }
        else if (MonitorIsCopyingAnotherDisplay())
        {
            // Duplicate, as Windows set it up when the driver was installed:
            // the PC's display would be limited to modes the virtual monitors
            // share. Give them desktops of their own, then switch them off.
            _ = SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend);
            Thread.Sleep(1000);
            new WindowsVirtualDisplay().HideAsync(-1).GetAwaiter().GetResult();
        }
    }

    /// <summary>A monitor of the driver (EDID id MTT1337) is active on another adapter's desktop: Windows duplicates a display to it.</summary>
    private static bool MonitorIsCopyingAnotherDisplay()
    {
        var adapter = NewDisplayDevice();
        for (uint a = 0; EnumDisplayDevicesW(null, a, ref adapter, 0); a++)
        {
            if (!adapter.DeviceString.Contains(AdapterName, StringComparison.OrdinalIgnoreCase))
            {
                var monitor = NewDisplayDevice();
                for (uint m = 0; EnumDisplayDevicesW(adapter.DeviceName, m, ref monitor, 0); m++)
                {
                    if ((monitor.StateFlags & DisplayDeviceActive) != 0 && monitor.DeviceID.Contains(MonitorId, StringComparison.OrdinalIgnoreCase))
                    {
                        return true;
                    }

                    monitor = NewDisplayDevice();
                }
            }

            adapter = NewDisplayDevice();
        }

        return false;
    }

    private static bool OnlyVirtualsAttached(IReadOnlyList<string> names)
    {
        var others = 0;
        DxgiScreenStreamSource.ForEachOutput((_, _, description) =>
        {
            if (!names.Contains(description.DeviceName))
            {
                others++;
            }

            return false;
        });
        return others == 0;
    }

    private static (int Width, int Height)? OutputSize(string name)
    {
        (int, int)? size = null;
        DxgiScreenStreamSource.ForEachOutput((_, _, description) =>
        {
            if (description.DeviceName != name)
            {
                return false;
            }

            var bounds = description.DesktopCoordinates;
            size = (bounds.Right - bounds.Left, bounds.Bottom - bounds.Top);
            return true;
        });
        return size;
    }

    private static void Check(int result, string step)
    {
        if (result != 0)
        {
            throw new InvalidOperationException($"Windows refused to change the displays ({step}, code {result}).");
        }
    }

    private static DisplayDevice NewDisplayDevice() => new() { cb = Marshal.SizeOf<DisplayDevice>() };

    private static DevMode NewDevMode() => new() { dmSize = (ushort)Marshal.SizeOf<DevMode>() };

    /// <summary>The monitor id in the driver's EDID.</summary>
    private const string MonitorId = "MTT1337";
    private const uint DisplayDeviceActive = 0x00000001;
    private const int EnumCurrentSettings = -1;
    private const uint DmPosition = 0x00000020;
    private const uint DmPelsWidth = 0x00080000;
    private const uint DmPelsHeight = 0x00100000;
    private const uint CdsUpdateRegistry = 0x00000001;
    private const uint CdsNoReset = 0x10000000;
    private const uint SdcTopologyExtend = 0x00000004;
    private const uint SdcTopologyExternal = 0x00000008;
    private const uint SdcApply = 0x00000080;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DisplayDevice
    {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public uint StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    /// <summary>DEVMODEW, display variant.</summary>
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DevMode
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public ushort dmSpecVersion;
        public ushort dmDriverVersion;
        public ushort dmSize;
        public ushort dmDriverExtra;
        public uint dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public uint dmDisplayOrientation;
        public uint dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public ushort dmLogPixels;
        public uint dmBitsPerPel;
        public uint dmPelsWidth;
        public uint dmPelsHeight;
        public uint dmDisplayFlags;
        public uint dmDisplayFrequency;
        public uint dmICMMethod;
        public uint dmICMIntent;
        public uint dmMediaType;
        public uint dmDitherType;
        public uint dmReserved1;
        public uint dmReserved2;
        public uint dmPanningWidth;
        public uint dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplayDevicesW(string? device, uint index, ref DisplayDevice displayDevice, uint flags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int ChangeDisplaySettingsExW(string? deviceName, ref DevMode mode, IntPtr window, uint flags, IntPtr parameter);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int ChangeDisplaySettingsExW(string? deviceName, IntPtr mode, IntPtr window, uint flags, IntPtr parameter);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool EnumDisplaySettingsW(string deviceName, int modeIndex, ref DevMode mode);

    [DllImport("user32.dll")]
    private static extern int SetDisplayConfig(uint pathCount, IntPtr paths, uint modeCount, IntPtr modes, uint flags);
}
