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

    public IReadOnlyList<DisplayInfo> GetDisplays() => [new("fake", "Fake display", 1920, 1080, 60, IsPrimary: true, IsVirtual: false)];

    public IScreenStream Open(DisplayInfo display, StreamSettings settings)
    {
        if (Fail)
        {
            throw new InvalidOperationException("No GPU");
        }

        var stream = new FakeScreenStream();
        lock (Opened)
        {
            Opened.Add(stream);
        }

        return stream;
    }
}

internal sealed class FakeScreenStream : IScreenStream
{
    private readonly Channel<EncodedFrame> _frames = Channel.CreateUnbounded<EncodedFrame>();
    private int _keyFrameRequests;
    private long _time;

    public VideoStreamFormat Format { get; } = new("h264", 1280, 720, 30, 6000);

    public string EncoderName => "Fake encoder";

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
