using System.Diagnostics;
using SpaceLink.Core;
using SpaceLink.Windows.Video;
using Xunit.Abstractions;

namespace SpaceLink.Windows.Tests;

/// <summary>
/// Runs the real capture and encoding stack on this PC's GPU. These tests
/// need an interactive desktop session (Desktop Duplication does not work in
/// a service or over some remote sessions).
/// </summary>
public class VideoPipelineTests(ITestOutputHelper log)
{
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void Encoder_OutputDecodes_WithSpsPpsInKeyFrames(bool allowHardware)
    {
        const int width = 640, height = 360, fps = 30;
        using var encoder = H264Encoder.Create(width, height, fps, 4000, allowHardware);
        log.WriteLine($"Encoder: {encoder.Name} (hardware: {encoder.IsHardware}, async: {encoder.IsAsync}, allocates output: {encoder.AllocatesOutput})");
        Assert.Equal(allowHardware ? encoder.IsHardware : false, encoder.IsHardware && allowHardware);

        var frames = new List<EncodedFrame>();
        for (var i = 0; i < 30; i++)
        {
            frames.AddRange(encoder.Encode(TestPicture(width, height, i), TimeSpan.FromSeconds(i / (double)fps), keyFrame: i == 0));
        }

        for (var i = 0; i < 20 && frames.Count < 30; i++)
        {
            Thread.Sleep(20);
            frames.AddRange(encoder.Poll());
        }

        Assert.True(frames.Count >= 25, $"Only {frames.Count} of 30 frames came out.");
        var first = frames[0];
        var types = AnnexB.NalTypes(first.Data.Span);
        log.WriteLine($"First frame: {first.Data.Length} bytes, NAL types {string.Join(",", types)}, key {first.IsKeyFrame}");
        Assert.True(first.IsKeyFrame);
        Assert.Contains(7, types);
        Assert.Contains(8, types);
        Assert.Contains(5, types);

        using var decoder = new H264TestDecoder(width, height);
        var decoded = decoder.Decode(frames.Select(f => f.Data));
        Assert.Equal(frames.Count, decoded);
        AssertDecodedSize(width, height, decoder.OutputSize);
    }

    [Fact]
    public void Encoder_HonoursKeyFrameRequests()
    {
        const int width = 640, height = 360;
        using var encoder = H264Encoder.Create(width, height, 30, 4000);
        var frames = new List<EncodedFrame>();
        for (var i = 0; i < 20; i++)
        {
            frames.AddRange(encoder.Encode(TestPicture(width, height, i), TimeSpan.FromSeconds(i / 30.0), keyFrame: i is 0 or 10));
        }

        Thread.Sleep(100);
        frames.AddRange(encoder.Poll());

        var keyIndexes = frames.Select((f, i) => (f, i)).Where(x => x.f.IsKeyFrame).Select(x => x.i).ToList();
        log.WriteLine($"{encoder.Name}: key frames at {string.Join(",", keyIndexes)} of {frames.Count}");
        Assert.Contains(0, keyIndexes);
        Assert.Contains(keyIndexes, i => i >= 9);
        Assert.All(keyIndexes, i => Assert.Contains(7, AnnexB.NalTypes(frames[i].Data.Span)));
    }

    [Fact]
    public void Displays_AreListed_WithOnePrimary()
    {
        var displays = new DxgiScreenStreamSource().GetDisplays();
        foreach (var display in displays)
        {
            log.WriteLine($"{display.Id}: {display.Name} {display.Width}x{display.Height} primary={display.IsPrimary}");
        }

        Assert.NotEmpty(displays);
        Assert.Single(displays, d => d.IsPrimary);
    }

    [Fact]
    public async Task PrimaryDisplay_StreamsDecodableH264()
    {
        var source = new DxgiScreenStreamSource();
        var display = source.GetDisplays().Single(d => d.IsPrimary);
        await using var stream = source.Open(display, new StreamSettings(1280, 720, 30, 6000));
        log.WriteLine($"{display.Width}x{display.Height} → {stream.Format.Width}x{stream.Format.Height} with {stream.EncoderName}");

        var frames = new List<EncodedFrame>();
        var clock = Stopwatch.StartNew();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
        try
        {
            await foreach (var frame in stream.ReadFramesAsync(timeout.Token))
            {
                frames.Add(frame);
                if (frames.Count % 15 == 0)
                {
                    stream.RequestKeyFrame(); // also proves re-encoding a static screen
                }
            }
        }
        catch (OperationCanceledException)
        {
            // Three seconds of stream.
        }

        log.WriteLine($"{frames.Count} frames in {clock.Elapsed.TotalSeconds:0.0} s, first {frames[0].Data.Length} bytes");
        Assert.NotEmpty(frames);
        Assert.True(frames[0].IsKeyFrame);
        Assert.Contains(7, AnnexB.NalTypes(frames[0].Data.Span));

        var path = Path.Combine(Path.GetTempPath(), "spacelink-primary.h264");
        await File.WriteAllBytesAsync(path, frames.SelectMany(f => f.Data.ToArray()).ToArray());
        log.WriteLine($"Raw stream written to {path}");

        using var decoder = new H264TestDecoder(stream.Format.Width, stream.Format.Height);
        Assert.Equal(frames.Count, decoder.Decode(frames.Select(f => f.Data)));
        AssertDecodedSize(stream.Format.Width, stream.Format.Height, decoder.OutputSize);
    }

    [Theory]
    [InlineData(1920, 1080, 1920, 1080, 1920, 1080)]
    [InlineData(2560, 1600, 1920, 1080, 1728, 1080)]
    [InlineData(1366, 768, 1920, 1080, 1366, 768)]
    [InlineData(3840, 2160, 1280, 720, 1280, 720)]
    [InlineData(1081, 721, 1920, 1080, 1080, 720)]
    [InlineData(1080, 2400, 1920, 1080, 864, 1920)] // portrait virtual display: limits apply to the long and short side
    [InlineData(1440, 2160, 1280, 720, 720, 1080)]
    public void FitWithin_KeepsAspect_AndEvenSizes(int w, int h, int maxW, int maxH, int expectedW, int expectedH)
    {
        Assert.Equal((expectedW, expectedH), DxgiScreenStream.FitWithin(w, h, maxW, maxH));
    }

    /// <summary>
    /// Decoders report the coded size, which is the picture size rounded up
    /// to whole 16-pixel macroblocks; the stream crops it back (SPS cropping).
    /// </summary>
    private static void AssertDecodedSize(int width, int height, (int Width, int Height) decoded)
    {
        Assert.InRange(decoded.Width, width, (width + 15) & ~15);
        Assert.InRange(decoded.Height, height, (height + 15) & ~15);
    }

    /// <summary>A moving gradient, so consecutive frames differ.</summary>
    private static byte[] TestPicture(int width, int height, int index)
    {
        var picture = new byte[width * height * 3 / 2];
        for (var y = 0; y < height; y++)
        {
            for (var x = 0; x < width; x++)
            {
                picture[(y * width) + x] = (byte)(x + y + (index * 4));
            }
        }

        for (var i = width * height; i < picture.Length; i += 2)
        {
            picture[i] = (byte)(128 + index);
            picture[i + 1] = 128;
        }

        return picture;
    }
}
