using System.Threading.Channels;

namespace SpaceLink.Core.Session;

/// <summary>
/// Shares one screen stream between all connected clients. The stream starts
/// with the first subscriber and stops with the last. Each subscriber gets its
/// own bounded queue; a client that falls behind skips ahead to the next key
/// frame instead of slowing the others down.
/// </summary>
public sealed class StreamHub(IScreenStreamSource source, StreamSettings settings) : IAsyncDisposable
{
    private const int QueueLength = 30;

    private readonly Lock _gate = new();
    private readonly List<Subscription> _subscribers = [];
    private IScreenStream? _stream;
    private CancellationTokenSource? _pumpStop;
    private Task? _pump;

    /// <summary>Format of the running stream; null when none is running.</summary>
    public VideoStreamFormat? Format => _stream?.Format;

    /// <summary>Encoder of the running stream; null when none is running.</summary>
    public string? EncoderName => _stream?.EncoderName;

    /// <summary>Name of the display being streamed; empty when none is.</summary>
    public string DisplayName { get; private set; } = string.Empty;

    /// <summary>
    /// Joins the stream, starting it if needed. The first frame the subscriber
    /// receives is a key frame. Throws when the screen cannot be captured.
    /// </summary>
    public async Task<Subscription> SubscribeAsync(CancellationToken cancellationToken)
    {
        IScreenStream? stream;
        lock (_gate)
        {
            stream = _stream;
        }

        if (stream is null)
        {
            // Opening creates DirectX and Media Foundation objects; keep it off the caller's thread.
            var opened = await Task.Run(OpenPrimary, cancellationToken).ConfigureAwait(false);
            var lostRace = false;
            lock (_gate)
            {
                if (_stream is null)
                {
                    var stop = new CancellationTokenSource();
                    _stream = opened;
                    _pumpStop = stop;
                    _pump = Task.Run(() => PumpAsync(opened, stop.Token), CancellationToken.None);
                    stream = opened;
                }
                else
                {
                    stream = _stream;
                    lostRace = true;
                }
            }

            if (lostRace)
            {
                await opened.DisposeAsync().ConfigureAwait(false); // Another subscriber opened it first.
            }
        }

        Subscription? subscription = new(this, stream.Format);
        lock (_gate)
        {
            if (!ReferenceEquals(_stream, stream))
            {
                // The last subscriber left and stopped the stream meanwhile: start over.
                subscription = null;
            }
            else
            {
                _subscribers.Add(subscription);
            }
        }

        if (subscription is null)
        {
            return await SubscribeAsync(cancellationToken).ConfigureAwait(false);
        }

        stream.RequestKeyFrame();
        return subscription;
    }

    public async ValueTask DisposeAsync()
    {
        Subscription[] remaining;
        lock (_gate)
        {
            remaining = [.. _subscribers];
        }

        foreach (var subscription in remaining)
        {
            await subscription.DisposeAsync().ConfigureAwait(false);
        }

        await StopIfIdleAsync().ConfigureAwait(false);
    }

    private IScreenStream OpenPrimary()
    {
        var displays = source.GetDisplays();
        var display = displays.FirstOrDefault(d => d.IsPrimary) ?? displays.FirstOrDefault()
            ?? throw new InvalidOperationException("No display is attached to the desktop.");
        var stream = source.Open(display, settings);
        DisplayName = display.Name;
        return stream;
    }

    private void RequestKeyFrame() => _stream?.RequestKeyFrame();

    private async Task PumpAsync(IScreenStream stream, CancellationToken stop)
    {
        Exception? failure = null;
        try
        {
            await foreach (var frame in stream.ReadFramesAsync(stop).ConfigureAwait(false))
            {
                Subscription[] targets;
                lock (_gate)
                {
                    targets = [.. _subscribers];
                }

                foreach (var target in targets)
                {
                    target.Offer(frame);
                }
            }
        }
        catch (OperationCanceledException) when (stop.IsCancellationRequested)
        {
            // Stopped because the last subscriber left.
        }
        catch (Exception e)
        {
            failure = e;
        }

        // The capture ended on its own (display gone, encoder failure): tell everyone.
        if (!stop.IsCancellationRequested)
        {
            Subscription[] targets;
            lock (_gate)
            {
                targets = [.. _subscribers];
            }

            foreach (var target in targets)
            {
                target.Complete(failure ?? new InvalidOperationException("The screen stream ended."));
            }
        }
    }

    private async Task UnsubscribeAsync(Subscription subscription)
    {
        lock (_gate)
        {
            _subscribers.Remove(subscription);
        }

        await StopIfIdleAsync().ConfigureAwait(false);
    }

    private async Task StopIfIdleAsync()
    {
        IScreenStream? stream;
        CancellationTokenSource? stop;
        Task? pump;
        lock (_gate)
        {
            if (_subscribers.Count > 0 || _stream is null)
            {
                return;
            }

            (stream, stop, pump) = (_stream, _pumpStop, _pump);
            (_stream, _pumpStop, _pump) = (null, null, null);
        }

        await stop!.CancelAsync().ConfigureAwait(false);
        await pump!.ConfigureAwait(false);
        await stream.DisposeAsync().ConfigureAwait(false);
        stop.Dispose();
    }

    /// <summary>One client's view of the stream.</summary>
    public sealed class Subscription : IAsyncDisposable
    {
        private readonly StreamHub _hub;
        private readonly Channel<EncodedFrame> _queue = Channel.CreateBounded<EncodedFrame>(
            new BoundedChannelOptions(QueueLength)
            {
                SingleReader = true,
                SingleWriter = true,

                // Only TryWrite is used, which fails when full in this mode. (DropWrite
                // would report success and lose frames silently.)
                FullMode = BoundedChannelFullMode.Wait,
            });

        private bool _waitingForKeyFrame = true;
        private int _disposed;

        internal Subscription(StreamHub hub, VideoStreamFormat format)
        {
            _hub = hub;
            Format = format;
        }

        public VideoStreamFormat Format { get; }

        /// <summary>Frames dropped because this client fell behind.</summary>
        public int Dropped { get; private set; }

        public ChannelReader<EncodedFrame> Frames => _queue.Reader;

        /// <summary>The client's decoder needs a fresh start.</summary>
        public void RequestKeyFrame()
        {
            _waitingForKeyFrame = true;
            _hub.RequestKeyFrame();
        }

        public async ValueTask DisposeAsync()
        {
            if (Interlocked.Exchange(ref _disposed, 1) != 0)
            {
                return;
            }

            _queue.Writer.TryComplete();
            await _hub.UnsubscribeAsync(this).ConfigureAwait(false);
        }

        internal void Offer(EncodedFrame frame)
        {
            // Called from the hub's single pump task only.
            if (_waitingForKeyFrame && !frame.IsKeyFrame)
            {
                Dropped++;
                return;
            }

            if (_queue.Writer.TryWrite(frame))
            {
                _waitingForKeyFrame = false;
                return;
            }

            // Queue full: the frames after this one would not decode. Wait for a key frame.
            Dropped++;
            _waitingForKeyFrame = true;
            _hub.RequestKeyFrame();
        }

        internal void Complete(Exception error) => _queue.Writer.TryComplete(error);
    }
}
