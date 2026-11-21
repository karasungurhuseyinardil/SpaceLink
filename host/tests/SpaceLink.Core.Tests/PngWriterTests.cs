using System.Buffers.Binary;
using System.IO.Compression;
using SpaceLink.Core.Video;

namespace SpaceLink.Core.Tests;

public sealed class PngWriterTests
{
    [Fact]
    public void WritesAValidRgbPng_DroppingAlpha_AndHonouringTheStride()
    {
        // 2×2, stride 12 (4 bytes of padding per row). BGRA.
        byte[] bgra =
        [
            0, 0, 255, 255,   0, 255, 0, 255,   9, 9, 9, 9,
            255, 0, 0, 255,   10, 20, 30, 0,    9, 9, 9, 9,
        ];

        var png = PngWriter.FromBgra(bgra, 2, 2, 12);

        Assert.Equal([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], png[..8]);
        var chunks = ReadChunks(png);
        Assert.Equal(["IHDR", "IDAT", "IEND"], chunks.Select(c => c.Type));

        var header = chunks[0].Data;
        Assert.Equal(2, BinaryPrimitives.ReadInt32BigEndian(header));
        Assert.Equal(2, BinaryPrimitives.ReadInt32BigEndian(header.AsSpan(4)));
        Assert.Equal(8, header[8]); // bit depth
        Assert.Equal(2, header[9]); // colour type: RGB

        using var inflate = new ZLibStream(new MemoryStream(chunks[1].Data), CompressionMode.Decompress);
        using var raw = new MemoryStream();
        inflate.CopyTo(raw);
        // Each row: filter byte 0, then RGB.
        Assert.Equal(
            [0, 255, 0, 0, 0, 255, 0,
             0, 0, 0, 255, 30, 20, 10],
            raw.ToArray());
    }

    [Fact]
    public void RejectsABufferSmallerThanItsDimensions()
    {
        Assert.Throws<ArgumentException>(() => PngWriter.FromBgra(new byte[15], 2, 2, 8));
    }

    /// <summary>Splits a PNG into chunks, checking each CRC-32.</summary>
    private static List<(string Type, byte[] Data)> ReadChunks(byte[] png)
    {
        var chunks = new List<(string, byte[])>();
        var at = 8;
        while (at < png.Length)
        {
            var length = BinaryPrimitives.ReadInt32BigEndian(png.AsSpan(at));
            var typeAndData = png.AsSpan(at + 4, 4 + length);
            var crc = BinaryPrimitives.ReadUInt32BigEndian(png.AsSpan(at + 8 + length));
            Assert.Equal(Crc32(typeAndData), crc);
            chunks.Add((System.Text.Encoding.ASCII.GetString(typeAndData[..4]), typeAndData[4..].ToArray()));
            at += 12 + length;
        }

        return chunks;
    }

    /// <summary>Bit-by-bit CRC-32 (ISO 3309), independent of the writer's table.</summary>
    private static uint Crc32(ReadOnlySpan<byte> data)
    {
        var crc = 0xFFFFFFFFu;
        foreach (var b in data)
        {
            crc ^= b;
            for (var i = 0; i < 8; i++)
            {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320u : crc >> 1;
            }
        }

        return ~crc;
    }
}
