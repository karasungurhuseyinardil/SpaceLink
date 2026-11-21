using System.Runtime.InteropServices;
using SpaceLink.Core.Display;
using SpaceLink.Windows.Video;

namespace SpaceLink.Windows.Display;

/// <summary>
/// The virtual monitor of the Virtual Display Driver (github.com/VirtualDrivers/Virtual-Display-Driver,
/// MIT, signed by SignPath Foundation), installed once by SpaceLink Host
/// with administrator rights. The driver offers one monitor with the modes
/// in <see cref="VirtualDisplayModes"/>; this class attaches it to the
/// desktop at a mode, detaches it, and switches the PC's own displays off
/// and on, all with the ordinary display settings API (no administrator rights).
/// </summary>
public sealed class WindowsVirtualDisplay : IVirtualDisplay
{
    /// <summary>Adapter name from the driver's INF.</summary>
    public const string AdapterName = "Virtual Display Driver";

    /// <summary>Where the driver reads vdd_settings.xml.</summary>
    public const string ConfigFolder = @"C:\VirtualDisplayDriver";

    private bool _turnedPcDisplaysOff;

    /// <summary>The adapter's GDI name (\\.\DISPLAYn), or null when the driver is not installed or not running.</summary>
    public static string? FindDevice()
    {
        var device = NewDisplayDevice();
        for (uint i = 0; EnumDisplayDevicesW(null, i, ref device, 0); i++)
        {
            if (device.DeviceString.Contains(AdapterName, StringComparison.OrdinalIgnoreCase))
            {
                return device.DeviceName;
            }

            device = NewDisplayDevice();
        }

        return null;
    }

    public bool IsAvailable => FindDevice() is not null;

    public async Task<string> ShowAsync(int width, int height, bool onlyScreen, CancellationToken cancellationToken)
    {
        var name = FindDevice() ?? throw new InvalidOperationException("The virtual display driver is not installed.");

        // Beside the primary display, to its right.
        var primaryWidth = GetSystemMetrics(SmCxScreen);
        var mode = NewDevMode();
        mode.dmPelsWidth = (uint)width;
        mode.dmPelsHeight = (uint)height;
        mode.dmPositionX = primaryWidth;
        mode.dmPositionY = 0;
        mode.dmFields = DmPelsWidth | DmPelsHeight | DmPosition;
        Check(ChangeDisplaySettingsExW(name, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero), "attach");
        Check(ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero), "apply");

        if (onlyScreen && !_turnedPcDisplaysOff)
        {
            // Windows' "Second screen only" (Win+P).
            Check(SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExternal), "second screen only");
            _turnedPcDisplaysOff = true;
        }
        else if (!onlyScreen && _turnedPcDisplaysOff)
        {
            Check(SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend), "extend");
            _turnedPcDisplaysOff = false;
        }

        // Desktop Duplication sees the output once Windows has set it up.
        for (var waited = 0; waited < 5000; waited += 100)
        {
            if (OutputSize(name) == (width, height))
            {
                return name;
            }

            await Task.Delay(100, cancellationToken).ConfigureAwait(false);
        }

        throw new InvalidOperationException($"The virtual display did not come up at {width}×{height}.");
    }

    public Task HideAsync()
    {
        if (_turnedPcDisplaysOff)
        {
            // The PC's displays first, so there is never no display at all.
            _ = SetDisplayConfig(0, IntPtr.Zero, 0, IntPtr.Zero, SdcApply | SdcTopologyExtend);
            _turnedPcDisplaysOff = false;
        }

        if (FindDevice() is { } name)
        {
            var mode = NewDevMode();
            mode.dmFields = DmPelsWidth | DmPelsHeight | DmPosition; // 0×0 detaches
            _ = ChangeDisplaySettingsExW(name, ref mode, IntPtr.Zero, CdsUpdateRegistry | CdsNoReset, IntPtr.Zero);
            _ = ChangeDisplaySettingsExW(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
        }

        return Task.CompletedTask;
    }

    /// <summary>
    /// Detaches a virtual monitor left attached (SpaceLink Host ended while a
    /// client was connected) and turns the PC's displays on if only it was on.
    /// </summary>
    public static void CleanUpAfterUnexpectedExit()
    {
        if (FindDevice() is not { } name || OutputSize(name) is null)
        {
            return;
        }

        var display = new WindowsVirtualDisplay { _turnedPcDisplaysOff = OnlyVirtualIsAttached(name) };
        display.HideAsync().GetAwaiter().GetResult();
    }

    private static bool OnlyVirtualIsAttached(string name)
    {
        var others = 0;
        DxgiScreenStreamSource.ForEachOutput((_, _, description) =>
        {
            if (description.DeviceName != name)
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

    private const int SmCxScreen = 0;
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

    [DllImport("user32.dll")]
    private static extern int SetDisplayConfig(uint pathCount, IntPtr paths, uint modeCount, IntPtr modes, uint flags);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int index);
}
