using SpaceLink.Windows.Input;
using SpaceLink.Windows.Video;

namespace SpaceLink.Windows.Tests;

public class InputTests
{
    [Fact]
    public void KeyCodes_CoverTheMainBlock_WithUniqueScanCodes()
    {
        var table = KeyCodes.Table;
        foreach (var code in new[] { "KeyA", "KeyZ", "Digit0", "Enter", "Escape", "ShiftLeft", "ArrowLeft", "Delete", "F12", "MetaLeft", "Space", "Backquote" })
        {
            Assert.True(table.ContainsKey(code), code);
        }

        Assert.Equal(0x1E, table["KeyA"].Scan);
        Assert.Equal(0x2C, table["KeyZ"].Scan);
        Assert.True(table["ArrowLeft"].Extended);
        var scans = table.Values.Where(k => k.Scan != 0).Select(k => (k.Scan, k.Extended)).ToList();
        Assert.Equal(scans.Count, scans.Distinct().Count());
    }

    [Fact]
    public void MonochromeCursor_InvertingPixels_BecomeBlackWithAWhiteEdge()
    {
        // 3x1 cursor: transparent, invert, transparent. AND row then XOR row, one byte each.
        const int pitch = 1;
        byte[] buffer = [0b1110_0000, 0b0100_0000];

        var (width, height, rgba) = CursorConverter.ToRgba(CursorConverter.Monochrome, 3, 2, pitch, buffer);

        Assert.Equal((3, 1), (width, height));
        Assert.Equal(new byte[] { 255, 255, 255, 255, 0, 0, 0, 255, 255, 255, 255, 255 }, rgba);
    }

    [Fact]
    public void MonochromeCursor_BlackWhiteAndTransparent()
    {
        // AND 0 XOR 0 = black, AND 0 XOR 1 = white, AND 1 XOR 0 = transparent.
        byte[] buffer = [0b0010_0000, 0b0100_0000];

        var (_, _, rgba) = CursorConverter.ToRgba(CursorConverter.Monochrome, 3, 2, 1, buffer);

        Assert.Equal(new byte[] { 0, 0, 0, 255, 255, 255, 255, 255, 0, 0, 0, 0 }, rgba);
    }

    [Fact]
    public void ColorCursor_IsSwizzledToRgba()
    {
        byte[] bgra = [10, 20, 30, 128];

        var (_, _, rgba) = CursorConverter.ToRgba(CursorConverter.Color, 1, 1, 4, bgra);

        Assert.Equal(new byte[] { 30, 20, 10, 128 }, rgba);
    }

    [Fact]
    public void MaskedColorCursor_ReplacesOrInverts()
    {
        // Pixel 1 replaces the screen (alpha 0), pixel 2 XORs with black (no change), pixel 3 inverts.
        byte[] bgra = [1, 2, 3, 0, 0, 0, 0, 255, 255, 255, 255, 255];

        var (_, _, rgba) = CursorConverter.ToRgba(CursorConverter.MaskedColor, 3, 1, 12, bgra);

        Assert.Equal(new byte[] { 3, 2, 1, 255, 255, 255, 255, 255, 0, 0, 0, 255 }, rgba);
    }

    /// <summary>
    /// Moves the real pointer to the middle of the primary display and back.
    /// Real pixels must match, which checks the DPI handling and the
    /// virtual-desktop scaling of SendInput.
    /// </summary>
    [Fact]
    public async Task MouseMoveTo_LandsOnThePixel_OfTheNamedDisplay()
    {
        var monitors = WindowsInputInjector.ReadMonitors();
        var (name, rect) = monitors.First(m => m.Value.Left == 0 && m.Value.Top == 0);
        Assert.True(NativeInput.GetCursorPos(out var original));

        using var injector = new WindowsInputInjector();
        try
        {
            injector.MouseMoveTo(name, 32768, 32768);
            var expectedX = rect.Left + (int)Math.Round(32768 * (rect.Right - rect.Left - 1) / 65535.0);
            var expectedY = rect.Top + (int)Math.Round(32768 * (rect.Bottom - rect.Top - 1) / 65535.0);

            NativeInput.Point now = default;
            for (var i = 0; i < 50; i++)
            {
                await Task.Delay(20);
                PerMonitorCursorPos(out now);
                if (Math.Abs(now.X - expectedX) <= 1 && Math.Abs(now.Y - expectedY) <= 1)
                {
                    break;
                }
            }

            Assert.InRange(now.X, expectedX - 1, expectedX + 1);
            Assert.InRange(now.Y, expectedY - 1, expectedY + 1);
            Assert.Null(injector.LastError);
        }
        finally
        {
            injector.MouseMoveTo(name, 0, 0);
            await Task.Delay(50);
            RestoreCursor(original);
        }
    }

    private static void PerMonitorCursorPos(out NativeInput.Point point)
    {
        var previous = NativeInput.SetThreadDpiAwarenessContext(NativeInput.DpiAwarenessPerMonitorV2);
        NativeInput.GetCursorPos(out point);
        NativeInput.SetThreadDpiAwarenessContext(previous);
    }

    private static void RestoreCursor(NativeInput.Point point) => SetCursorPos(point.X, point.Y);

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern bool SetCursorPos(int x, int y);
}
