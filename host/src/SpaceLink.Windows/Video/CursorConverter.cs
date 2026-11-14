namespace SpaceLink.Windows.Video;

/// <summary>
/// Turns a pointer shape from Desktop Duplication into straight-alpha RGBA.
/// Pixels that Windows draws by inverting the screen (the text I-beam, for
/// example) cannot be reproduced on a viewer that draws over the picture;
/// they become black with a one-pixel white outline, visible on any
/// background.
/// </summary>
internal static class CursorConverter
{
    public const uint Monochrome = 1;
    public const uint Color = 2;
    public const uint MaskedColor = 4;

    /// <summary>Converts one shape. <paramref name="height"/> is as reported: for monochrome it covers both masks.</summary>
    public static (int Width, int Height, byte[] Rgba) ToRgba(uint type, int width, int height, int pitch, ReadOnlySpan<byte> buffer)
    {
        return type switch
        {
            Monochrome => FromMonochrome(width, height / 2, pitch, buffer),
            Color => FromColor(width, height, pitch, buffer, masked: false),
            MaskedColor => FromColor(width, height, pitch, buffer, masked: true),
            _ => throw new NotSupportedException($"Pointer shape type {type} is not known."),
        };
    }

    private static (int, int, byte[]) FromMonochrome(int width, int height, int pitch, ReadOnlySpan<byte> buffer)
    {
        var rgba = new byte[width * height * 4];
        var invert = new bool[width * height];
        for (var y = 0; y < height; y++)
        {
            for (var x = 0; x < width; x++)
            {
                var mask = (byte)(0x80 >> (x & 7));
                var and = (buffer[y * pitch + x / 8] & mask) != 0;
                var xor = (buffer[(y + height) * pitch + x / 8] & mask) != 0;
                var i = (y * width + x) * 4;
                switch (and, xor)
                {
                    case (false, false): Set(rgba, i, 0, 0, 0, 255); break;
                    case (false, true): Set(rgba, i, 255, 255, 255, 255); break;
                    case (true, false): break; // Transparent.
                    case (true, true): invert[y * width + x] = true; Set(rgba, i, 0, 0, 0, 255); break;
                }
            }
        }

        Outline(rgba, invert, width, height);
        return (width, height, rgba);
    }

    private static (int, int, byte[]) FromColor(int width, int height, int pitch, ReadOnlySpan<byte> buffer, bool masked)
    {
        var rgba = new byte[width * height * 4];
        var invert = new bool[width * height];
        for (var y = 0; y < height; y++)
        {
            for (var x = 0; x < width; x++)
            {
                var s = y * pitch + x * 4;
                var (b, g, r, a) = (buffer[s], buffer[s + 1], buffer[s + 2], buffer[s + 3]);
                var i = (y * width + x) * 4;
                if (!masked)
                {
                    Set(rgba, i, r, g, b, a);
                }
                else if (a == 0)
                {
                    Set(rgba, i, r, g, b, 255); // Replaces the screen.
                }
                else if ((r | g | b) != 0)
                {
                    invert[y * width + x] = true; // XOR with the screen.
                    Set(rgba, i, 0, 0, 0, 255);
                }
            }
        }

        Outline(rgba, invert, width, height);
        return (width, height, rgba);
    }

    /// <summary>Gives inverting pixels a white edge where they border transparency.</summary>
    private static void Outline(byte[] rgba, bool[] invert, int width, int height)
    {
        for (var y = 0; y < height; y++)
        {
            for (var x = 0; x < width; x++)
            {
                var i = (y * width + x) * 4;
                if (rgba[i + 3] != 0)
                {
                    continue;
                }

                var next = (x > 0 && invert[y * width + x - 1])
                    || (x + 1 < width && invert[y * width + x + 1])
                    || (y > 0 && invert[(y - 1) * width + x])
                    || (y + 1 < height && invert[(y + 1) * width + x]);
                if (next)
                {
                    Set(rgba, i, 255, 255, 255, 255);
                }
            }
        }
    }

    private static void Set(byte[] rgba, int i, byte r, byte g, byte b, byte a)
    {
        rgba[i] = r;
        rgba[i + 1] = g;
        rgba[i + 2] = b;
        rgba[i + 3] = a;
    }
}
