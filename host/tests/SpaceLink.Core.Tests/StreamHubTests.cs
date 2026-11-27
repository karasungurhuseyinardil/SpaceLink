using System.Threading.Channels;
using SpaceLink.Core.Session;

namespace SpaceLink.Core.Tests;

public class StreamHubTests
{
    private static readonly TimeSpan TestTimeout = TimeSpan.FromSeconds(10);

    [Fact]
    public async Task FirstSubscriber_StartsStream_AndGetsKeyFrameFirst()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);

        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        var stream = source.Opened.Single();
        stream.Push(isKey: false); // before the key frame: must be skipped
        stream.Push(isKey: true);
        stream.Push(isKey: false);

        var first = await ReadAsync(subscription);
        var second = await ReadAsync(subscription);

        Assert.True(first.IsKeyFrame);
        Assert.False(second.IsKeyFrame);
        Assert.Equal(1, stream.KeyFrameRequests);
        Assert.Equal(1, subscription.Dropped);
        Assert.Equal("Fake display", hub.DisplayName);
    }

    [Fact]
    public async Task SecondSubscriber_SharesStream_AndRequestsKeyFrame()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);

        await using var a = await hub.SubscribeAsync(CancellationToken.None);
        await using var b = await hub.SubscribeAsync(CancellationToken.None);

        Assert.Single(source.Opened);
        Assert.Equal(2, source.Opened[0].KeyFrameRequests);
    }

    [Fact]
    public async Task LastSubscriberLeaving_StopsStream_AndNextOneStartsANewOne()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);

        var first = await hub.SubscribeAsync(CancellationToken.None);
        await first.DisposeAsync();

        Assert.True(source.Opened[0].Disposed);
        Assert.Null(hub.Format);

        await using var second = await hub.SubscribeAsync(CancellationToken.None);
        Assert.Equal(2, source.Opened.Count);
        Assert.False(source.Opened[1].Disposed);
    }

    [Fact]
    public async Task SlowSubscriber_SkipsToNextKeyFrame_AndAsksForOne()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);
        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        var stream = source.Opened.Single();

        stream.Push(isKey: true);
        for (var i = 0; i < 40; i++)
        {
            stream.Push(isKey: false); // never read: the queue overflows
        }

        await WaitUntilAsync(() => subscription.Dropped > 0);
        var requestsAfterOverflow = stream.KeyFrameRequests;
        Assert.True(requestsAfterOverflow >= 2, "An overflow should ask for a key frame.");

        // Drain what was queued, then only a key frame may follow.
        while (subscription.Frames.TryRead(out _))
        {
        }

        stream.Push(isKey: false);
        stream.Push(isKey: true);
        var next = await ReadAsync(subscription);
        Assert.True(next.IsKeyFrame);
    }

    [Fact]
    public async Task ABackedUpViewer_LowersTheBitrate_ThenItRecovers()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default, congestionInterval: TimeSpan.FromMilliseconds(20));
        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        var stream = source.Opened.Single();
        Assert.Equal(12_000, hub.CurrentBitrateKbps);

        // The viewer does not read: its queue backs up.
        stream.Push(isKey: true);
        for (var i = 0; i < 5; i++)
        {
            stream.Push(isKey: false);
        }

        await WaitUntilAsync(() => hub.CurrentBitrateKbps <= 12_000 * 7 / 10 * 7 / 10);
        var lowest = hub.CurrentBitrateKbps;
        Assert.True(lowest >= 1000, "never below 1 Mbit/s");

        // It catches up: the bitrate climbs back to the target.
        while (subscription.Frames.TryRead(out _))
        {
        }

        await WaitUntilAsync(() => hub.CurrentBitrateKbps == 12_000);
        lock (stream.Bitrates)
        {
            Assert.Contains(lowest, stream.Bitrates);
            Assert.Equal(12_000, stream.Bitrates[^1]);
        }
    }

    [Fact]
    public async Task UnderSteadyOverload_TheBitrateDrops_WithTheDefaultInterval()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, new StreamSettings(1920, 1080, 30, 6000));
        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        var stream = source.Opened.Single();
        using var stop = new CancellationTokenSource();
        var producer = Task.Run(async () =>
        {
            var i = 0;
            while (!stop.IsCancellationRequested)
            {
                stream.Push(isKey: i++ % 30 == 0);
                await Task.Delay(33);
            }
        });

        await WaitUntilAsync(() => hub.CurrentBitrateKbps < 6000);
        await stop.CancelAsync();
        await producer;
    }

    [Fact]
    public async Task AfterReconfiguring_TheBitrateStillAdapts()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, new StreamSettings(1920, 1080, 30, 48_000), congestionInterval: TimeSpan.FromMilliseconds(20));
        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        await hub.ReconfigureAsync(new StreamSettings(1920, 1080, 30, 6000), null);
        var stream = source.Opened.Last();
        Assert.Equal(6000, hub.CurrentBitrateKbps);

        stream.Push(isKey: true);
        for (var i = 0; i < 6; i++)
        {
            stream.Push(isKey: false);
        }

        await WaitUntilAsync(() => hub.CurrentBitrateKbps < 6000);
    }

    [Fact]
    public async Task Reconfigure_ReplacesTheStream_AndViewersFollow()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);
        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        var first = source.Opened.Single();
        first.Push(isKey: true);
        await ReadAsync(subscription);

        await hub.ReconfigureAsync(new StreamSettings(640, 360, 60, 4000), "second");

        Assert.Equal(2, source.Opened.Count);
        Assert.True(first.Disposed);
        var second = source.Opened[1];
        Assert.Equal("second", second.Display.Id);
        Assert.Equal("Second display", hub.DisplayName);
        Assert.Equal(1, subscription.FormatVersion);
        Assert.Equal((640, 360, 60), (subscription.Format.Width, subscription.Format.Height, subscription.Format.FramesPerSecond));

        second.Push(isKey: false); // must wait for the new stream's key frame
        second.Push(isKey: true);
        Assert.True((await ReadAsync(subscription)).IsKeyFrame);
    }

    [Fact]
    public async Task Reconfigure_WithoutViewers_OnlyStoresTheChoice()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default);

        await hub.ReconfigureAsync(new StreamSettings(640, 360, 30, 4000), "second");
        Assert.Empty(source.Opened);

        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);
        Assert.Equal("second", source.Opened.Single().Display.Id);
        Assert.Equal(640, subscription.Format.Width);
    }

    [Fact]
    public async Task UnknownDisplay_FallsBackToThePrimaryOne()
    {
        var source = new FakeScreenSource();
        await using var hub = new StreamHub(source, StreamSettings.Default, displayId: "unplugged");

        await using var subscription = await hub.SubscribeAsync(CancellationToken.None);

        Assert.Equal("fake", source.Opened.Single().Display.Id);
    }

    [Fact]
    public async Task OpenFailure_IsThrownToTheSubscriber()
    {
        var source = new FakeScreenSource { Fail = true };
        await using var hub = new StreamHub(source, StreamSettings.Default);

        var error = await Assert.ThrowsAsync<InvalidOperationException>(() => hub.SubscribeAsync(CancellationToken.None));
        Assert.Equal("No GPU", error.Message);
    }

    private static async Task<EncodedFrame> ReadAsync(StreamHub.Subscription subscription)
    {
        using var timeout = new CancellationTokenSource(TestTimeout);
        return await subscription.Frames.ReadAsync(timeout.Token);
    }

    private static async Task WaitUntilAsync(Func<bool> condition)
    {
        var deadline = DateTime.UtcNow + TestTimeout;
        while (!condition())
        {
            Assert.True(DateTime.UtcNow < deadline, "Condition not reached in time.");
            await Task.Delay(10);
        }
    }
}

/// <summary>Screen source whose frames the test pushes by hand.</summary>
internal sealed class FakeScreenSource : IScreenStreamSource
{
    public List<FakeScreenStream> Opened { get; } = [];

    public bool Fail { get; init; }

    /// <summary>Displays beyond the two fixed ones (virtual monitors in policy tests).</summary>
    public List<DisplayInfo> Extra { get; } = [];

    public IReadOnlyList<DisplayInfo> GetDisplays() =>
    [
        new("fake", "Fake display", 1920, 1080, 60, IsPrimary: true, IsVirtual: false),
        new("second", "Second display", 1280, 1024, 60, IsPrimary: false, IsVirtual: false, Left: 1920),
        .. Extra,
    ];

    /// <summary>Adds virtual0 … virtual{count-1}, as a FakeVirtualDisplay names them.</summary>
    public FakeScreenSource WithVirtualMonitors(int count)
    {
        for (var i = 0; i < count; i++)
        {
            Extra.Add(new($"virtual{i}", $"virtual{i}", 1920, 1080, 60, IsPrimary: false, IsVirtual: true, Left: 3200 + (i * 1920)));
        }

        return this;
    }

    public IScreenStream Open(DisplayInfo display, StreamSettings settings)
    {
        if (Fail)
        {
            throw new InvalidOperationException("No GPU");
        }

        // Fake format: at most 1280 x 720, so default settings give 1280 x 720.
        var stream = new FakeScreenStream(display, new VideoStreamFormat(
            "h264", Math.Min(settings.MaxWidth, 1280), Math.Min(settings.MaxHeight, 720), settings.FramesPerSecond, 6000));
        lock (Opened)
        {
            Opened.Add(stream);
        }

        return stream;
    }
}

internal sealed class FakeScreenStream(DisplayInfo display, VideoStreamFormat format) : IScreenStream
{
    public DisplayInfo Display { get; } = display;

    private readonly Channel<EncodedFrame> _frames = Channel.CreateUnbounded<EncodedFrame>();
    private int _keyFrameRequests;
    private long _time;

    public VideoStreamFormat Format { get; } = format;

    public string EncoderName => "Fake encoder";

    public event Action<CursorPosition, CursorShape?>? CursorChanged;

    /// <summary>Bitrates asked for with <see cref="SetBitrate"/>, in order.</summary>
    public List<int> Bitrates { get; } = [];

    /// <summary>What <see cref="CaptureStillAsync"/> returns.</summary>
    public ScreenStill? Still { get; set; } = new(2, 1, 8, [10, 20, 30, 255, 40, 50, 60, 255]);

    public Task<ScreenStill?> CaptureStillAsync(CancellationToken cancellationToken) => Task.FromResult(Still);

    public void SetBitrate(int kbps)
    {
        lock (Bitrates)
        {
            Bitrates.Add(kbps);
        }
    }

    /// <summary>Reports a pointer change as the capture thread would.</summary>
    public void MoveCursor(int x, int y, CursorShape? shape = null) => CursorChanged?.Invoke(new CursorPosition(x, y, true), shape);

    public int KeyFrameRequests => Volatile.Read(ref _keyFrameRequests);

    public bool Disposed { get; private set; }

    /// <summary>Emits a frame: 00 00 00 01 then the NAL type (5 = IDR, 1 = slice).</summary>
    public void Push(bool isKey)
    {
        var data = new byte[] { 0, 0, 0, 1, (byte)(isKey ? 0x65 : 0x41), 0x88 };
        _frames.Writer.TryWrite(new EncodedFrame(data, isKey, TimeSpan.FromMilliseconds(Interlocked.Add(ref _time, 33))));
    }

    public async IAsyncEnumerable<EncodedFrame> ReadFramesAsync([System.Runtime.CompilerServices.EnumeratorCancellation] CancellationToken cancellationToken)
    {
        await foreach (var frame in _frames.Reader.ReadAllAsync(cancellationToken))
        {
            yield return frame;
        }
    }

    public void RequestKeyFrame() => Interlocked.Increment(ref _keyFrameRequests);

    public ValueTask DisposeAsync()
    {
        Disposed = true;
        _frames.Writer.TryComplete();
        return ValueTask.CompletedTask;
    }
}
