using SpaceLink.Windows.Display;
using SpaceLink.Windows.Video;
using Xunit.Abstractions;

namespace SpaceLink.Windows.Tests;

/// <summary>
/// Runs only while the virtual display driver's monitor is attached
/// (a client connected in Extend mode); otherwise it passes without checking.
/// </summary>
public sealed class VirtualDisplayCaptureTests(ITestOutputHelper log)
{
    [Fact]
    public void TheVirtualMonitor_ConvertsToAPictureThatIsNotBlank()
    {
        var name = WindowsVirtualDisplay.FindDevices().FirstOrDefault();
        DesktopDuplicator? duplicator = null;
        DxgiScreenStreamSource.ForEachOutput((adapter, output, description) =>
        {
            if (description.DeviceName != name)
            {
                return false;
            }

            log.WriteLine($"{name} on {adapter.Description1.Description}");
            duplicator = new DesktopDuplicator(adapter, output);
            return true;
        });
        if (duplicator is null)
        {
            log.WriteLine("The virtual monitor is not attached; nothing to check.");
            return;
        }

        using (duplicator)
        {
            for (var i = 0; i < 20 && !duplicator.TryAcquire(100); i++)
            {
            }

            using var converter = new Nv12Converter(duplicator.Device, duplicator.Context, duplicator.Frame, duplicator.Width, duplicator.Height, duplicator.Width, duplicator.Height);
            var picture = new byte[duplicator.Width * duplicator.Height * 3 / 2];
            converter.Convert(picture);
            var luma = picture.AsSpan(0, duplicator.Width * duplicator.Height);
            int min = 255, max = 0;
            foreach (var y in luma)
            {
                min = Math.Min(min, y);
                max = Math.Max(max, y);
            }

            log.WriteLine($"{duplicator.Width}x{duplicator.Height}, luma {min}..{max}");
            Assert.True(max - min > 20, $"The converted picture is flat (luma {min}..{max}).");
        }
    }

    [Fact]
    public async Task TheVirtualMonitor_StreamsFramesThatDecode()
    {
        var source = new DxgiScreenStreamSource();
        var display = source.GetDisplays().FirstOrDefault(d => d.Id == WindowsVirtualDisplay.FindDevices().FirstOrDefault());
        if (display is null)
        {
            log.WriteLine("The virtual monitor is not attached; nothing to check.");
            return;
        }

        await using var stream = source.Open(display, new Core.StreamSettings(1920, 1080, 30, 6000));
        log.WriteLine($"{display.Width}x{display.Height} → {stream.Format.Width}x{stream.Format.Height} with {stream.EncoderName}");
        var frames = new List<Core.EncodedFrame>();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
        try
        {
            await foreach (var frame in stream.ReadFramesAsync(timeout.Token))
            {
                frames.Add(frame);
                if (frames.Count % 10 == 0)
                {
                    stream.RequestKeyFrame();
                }
            }
        }
        catch (OperationCanceledException)
        {
        }

        log.WriteLine($"{frames.Count} frames, {frames.Count(f => f.IsKeyFrame)} key, sizes {string.Join(",", frames.Take(8).Select(f => f.Data.Length))}");
        Assert.NotEmpty(frames);
        await File.WriteAllBytesAsync(Path.Combine(Path.GetTempPath(), "spacelink-virtual.h264"), frames.SelectMany(f => f.Data.ToArray()).ToArray());
        using var decoder = new H264TestDecoder(stream.Format.Width, stream.Format.Height);
        Assert.Equal(frames.Count, decoder.Decode(frames.Select(f => f.Data)));
    }
}
