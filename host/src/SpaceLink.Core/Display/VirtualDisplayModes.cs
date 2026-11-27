using System.Globalization;
using System.Text;

namespace SpaceLink.Core.Display;

/// <summary>
/// The display modes the virtual monitor offers, and the choice of one for a
/// client's screen. The driver reads its mode list once, when it starts, so
/// the list covers the screen shapes of phones and tablets in both
/// orientations; a client gets the mode nearest to its shape.
/// </summary>
public static class VirtualDisplayModes
{
    /// <summary>Monitors the driver offers: one per device connected in Extend or Second screen only.</summary>
    public const int MonitorCount = 4;

    /// <summary>Landscape modes; each is offered in portrait as well.</summary>
    private static readonly (int Width, int Height)[] Landscape =
    [
        // 16:9
        (1280, 720), (1600, 900), (1920, 1080), (2560, 1440),
        // 16:10
        (1280, 800), (1680, 1050), (1920, 1200), (2560, 1600),
        // 4:3
        (1024, 768), (1600, 1200), (2048, 1536),
        // 3:2
        (1440, 960), (1920, 1280), (2160, 1440),
        // 5:3
        (1280, 768), (2000, 1200),
        // 18:9
        (1440, 720), (2160, 1080),
        // 19:9
        (1520, 720), (2280, 1080),
        // 19.5:9
        (1560, 720), (2340, 1080),
        // 20:9
        (1600, 720), (2400, 1080),
        // 21:9
        (2560, 1080),
    ];

    /// <summary>Every mode, landscape then portrait.</summary>
    public static IReadOnlyList<(int Width, int Height)> All { get; } =
        [.. Landscape, .. Landscape.Select(m => (m.Height, m.Width))];

    /// <summary>
    /// The mode for a client screen of <paramref name="width"/> × <paramref name="height"/>
    /// pixels: same orientation, nearest aspect ratio, then the largest that
    /// is not bigger than the screen (the smallest of that shape if all are).
    /// </summary>
    public static (int Width, int Height) Pick(int width, int height)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(width, 1);
        ArgumentOutOfRangeException.ThrowIfLessThan(height, 1);
        var portrait = height > width;
        var aspect = Math.Log((double)width / height);
        var sameOrientation = All.Where(m => (m.Height > m.Width) == portrait).ToList();
        var nearest = sameOrientation.Min(m => Math.Abs(Math.Log((double)m.Width / m.Height) - aspect));
        var shape = sameOrientation
            .Where(m => Math.Abs(Math.Abs(Math.Log((double)m.Width / m.Height) - aspect) - nearest) < 1e-9)
            .OrderBy(m => m.Width * m.Height)
            .ToList();
        var fitting = shape.Where(m => m.Width <= Math.Max(width, height) && m.Height <= Math.Max(width, height) && m.Width * m.Height <= width * height).ToList();
        return fitting.Count > 0 ? fitting[^1] : shape[0];
    }

    /// <summary>The driver's vdd_settings.xml: <see cref="MonitorCount"/> monitors, every mode at 60 Hz.</summary>
    public static string BuildDriverSettings()
    {
        var xml = new StringBuilder();
        xml.Append("<?xml version='1.0' encoding='utf-8'?>\n");
        xml.Append("<!-- Written by SpaceLink Host: the modes offered to phones and tablets. -->\n");
        xml.Append("<vdd_settings>\n");
        xml.Append(CultureInfo.InvariantCulture, $"    <monitors>\n        <count>{MonitorCount}</count>\n    </monitors>\n");
        xml.Append("    <gpu>\n        <friendlyname>default</friendlyname>\n    </gpu>\n");
        xml.Append("    <global>\n        <g_refresh_rate>60</g_refresh_rate>\n    </global>\n");
        xml.Append("    <resolutions>\n");
        foreach (var (width, height) in All)
        {
            xml.Append(CultureInfo.InvariantCulture,
                $"        <resolution>\n            <width>{width}</width>\n            <height>{height}</height>\n            <refresh_rate>60</refresh_rate>\n        </resolution>\n");
        }

        xml.Append("    </resolutions>\n");
        xml.Append("    <options>\n");
        xml.Append("        <CustomEdid>false</CustomEdid>\n        <PreventSpoof>false</PreventSpoof>\n        <EdidCeaOverride>false</EdidCeaOverride>\n");
        xml.Append("        <HardwareCursor>true</HardwareCursor>\n        <SDR10bit>false</SDR10bit>\n        <HDRPlus>false</HDRPlus>\n");
        xml.Append("        <logging>false</logging>\n        <debuglogging>false</debuglogging>\n");
        xml.Append("    </options>\n");
        xml.Append("</vdd_settings>\n");
        return xml.ToString();
    }
}
