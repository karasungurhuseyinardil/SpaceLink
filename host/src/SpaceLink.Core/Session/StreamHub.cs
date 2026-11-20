using System.Threading.Channels;

namespace SpaceLink.Core.Session;

/// <summary>
/// Shares one screen stream between all connected clients. The stream starts
/// with the first subscriber and stops with the last. Each subscriber gets its
/// own bounded queue; a client that falls behind skips ahead to the next key
/// frame instead of slowing the others down.
/// </summary>
public sealed class StreamHub(IScreenStreamSource source, StreamSettings settings, string? displayId = null) : IAsyncDisposable
{
    private const int QueueLength = 30;

    private readonly Lock _gate = new();
    // Serialises opening, replacing and stopping the capture.
    private readonly SemaphoreSlim _gateAsync = new(1, 1);
    private StreamSettings _settings = settings;
    private string? _displayId = displayId;
    private readonly List<Subscription> _subscribers = [];
    private IScreenStream? _stream;
    private CancellationTokenSource? _pumpStop;
    private Task? _pump;
    private CursorState _cursor = CursorState.None;
    private TaskCompletionSource _cursorSignal = new(TaskCreationOptions.RunContinuationsAsynchronously);

    /// <summary>Format of the running stream; null when none is running.</summary>
    public VideoStreamFormat? Format => _stream?.Format;

    /// <summary>Encoder of the running stream; null when none is running.</summary>
    public string? EncoderName => _stream?.EncoderName;

    /// <summary>Name of the display being streamed; empty when none is.</summary>
    public string DisplayName { get; private set; } = string.Empty;

    /// <summary>Settings used for the next (or running) stream.</summary>
    public StreamSettings Settings => _settings;

    /// <summary>Display to stream; null for the primary display.</summary>
    public string? DisplayId => _displayId;

    /// <summary>The display being streamed; null when none is.</summary>
    public DisplayInfo? StreamedDisplay { get; private set; }

    /// <summary>Latest pointer image and position of the running stream, with change counters.</summary>
    public CursorState Cursor
    {
        get
        {
            lock (_gate)
            {
                return _cursor;
            }
        }
    }

    /// <summary>Completes on the next pointer change. Take it before reading <see cref="Cursor"/> to miss nothing.</summary>
    public Task CursorChanged
    {
        get
        {
            lock (_gate)
            {
                return _cursorSignal.Task;
            }
        }
    }

    /// <summary>The displays this host can stream.</summary>
    public IReadOnlyList<DisplayInfo> GetDisplays() => source.GetDisplays();

    /// <summary>
    /// Changes what is streamed. A running stream is replaced: viewers stay
    /// subscribed, get the new format, and continue from the new stream's first
    /// key frame. The old capture is closed before the new one opens (Windows
    /// allows one duplication of a display per process). If the new settings
    /// cannot be opened, the previous ones are restored and the error thrown.
    /// </summary>
    public async Task ReconfigureAsync(StreamSettings newSettings, string? newDisplayId)
    {
        await _gateAsync.WaitAsync().ConfigureAwait(false);
        try
        {
            var (previousSettings, previousDisplay) = (_settings, _displayId);
            (_settings, _displayId) = (newSettings, newDisplayId);
            if (!await StopStreamAsync().ConfigureAwait(false))
            {
                return; // Nothing was running; the choice applies to the next stream.
            }

            IScreenStream replacement;
            DisplayInfo name;
            try
            {
                (replacement, name) = await Task.Run(() => OpenStream(newSettings, newDisplayId)).ConfigureAwait(false);
            }
            catch (Exception)
            {
                (_settings, _displayId) = (previousSettings, previousDisplay);
                try
                {
                    (replacement, name) = await Task.Run(() => OpenStream(previousSettings, previousDisplay)).ConfigureAwait(false);
                }
                catch (Exception restoreFailure)
                {
                    FailSubscribers(restoreFailure);
                    throw;
                }

                StartStream(replacement, name, reformat: true);
                throw;
            }

            StartStream(replacement, name, reformat: true);
        }
        finally
        {
            _gateAsync.Release();
        }
    }

    /// <summary>
    /// Joins the stream, starting it if needed. The first frame the subscriber
    /// receives is a key frame. Throws when the screen cannot be captured.
    /// </summary>
    public async Task<Subscription> SubscribeAsync(CancellationToken cancellationToken)
    {
        await _gateAsync.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            IScreenStream? stream;
            lock (_gate)
            {
                stream = _stream;
            }

            if (stream is null)
            {
                // Opening creates DirectX and Media Foundation objects; keep it off the caller's thread.
                var (opened, name) = await Task.Run(() => OpenStream(_settings, _displayId), cancellationToken).ConfigureAwait(false);
                StartStream(opened, name, reformat: false);
                stream = opened;
            }

            var subscription = new Subscription(this, stream.Format);
            lock (_gate)
            {
                _subscribers.Add(subscription);
            }

            stream.RequestKeyFrame();
            return subscription;
        }
        finally
        {
            _gateAsync.Release();
        }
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

    /// <summary>Opens the chosen display, or the primary one when it is gone.</summary>
    private (IScreenStream Stream, DisplayInfo Display) OpenStream(StreamSettings streamSettings, string? id)
    {
        var displays = source.GetDisplays();
        var display = displays.FirstOrDefault(d => d.Id == id)
            ?? displays.FirstOrDefault(d => d.IsPrimary)
            ?? displays.FirstOrDefault()
            ?? throw new InvalidOperationException("No display is attached to the desktop.");
        return (source.Open(display, streamSettings), display);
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
                    // A replaced stream may still deliver a frame or two; drop them.
                    if (!ReferenceEquals(_stream, stream))
                    {
                        continue;
                    }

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
        await _gateAsync.WaitAsync().ConfigureAwait(false);
        try
        {
            lock (_gate)
            {
                if (_subscribers.Count > 0)
                {
                    return;
                }
            }

            await StopStreamAsync().ConfigureAwait(false);
        }
        finally
        {
            _gateAsync.Release();
        }
    }

    /// <summary>Stops the running capture, if any. Call holding the async gate. True when one was running.</summary>
    private async Task<bool> StopStreamAsync()
    {
        IScreenStream? stream;
        CancellationTokenSource? stop;
        Task? pump;
        lock (_gate)
        {
            (stream, stop, pump) = (_stream, _pumpStop, _pump);
            (_stream, _pumpStop, _pump) = (null, null, null);
            StreamedDisplay = null;
        }

        if (stream is null)
        {
            return false;
        }

        stream.CursorChanged -= OnCursorChanged;
        await stop!.CancelAsync().ConfigureAwait(false);
        await pump!.ConfigureAwait(false);
        await stream.DisposeAsync().ConfigureAwait(false);
        stop.Dispose();
        return true;
    }

    /// <summary>Makes <paramref name="stream"/> the running capture. Call holding the async gate.</summary>
    private void StartStream(IScreenStream stream, DisplayInfo display, bool reformat)
    {
        var stop = new CancellationTokenSource();
        lock (_gate)
        {
            _stream = stream;
            _pumpStop = stop;
            _pump = Task.Run(() => PumpAsync(stream, stop.Token), CancellationToken.None);
            DisplayName = display.Name;
            StreamedDisplay = display;

            // The new capture reports its pointer from scratch.
            _cursor = new CursorState(null, _cursor.ShapeVersion + 1, new CursorPosition(0, 0, false), _cursor.PositionVersion + 1);
            SignalCursor();
            if (reformat)
            {
                foreach (var subscriber in _subscribers)
                {
                    subscriber.Reformat(stream.Format);
                }
            }
        }

        stream.CursorChanged += OnCursorChanged;

        // A new encoder starts with a key frame; no request needed.
    }

    private void OnCursorChanged(CursorPosition position, CursorShape? shape)
    {
        lock (_gate)
        {
            var c = _cursor;
            _cursor = shape is null
                ? c with { Position = position, PositionVersion = c.PositionVersion + 1 }
                : new CursorState(shape, c.ShapeVersion + 1, position, c.PositionVersion + 1);
            SignalCursor();
        }
    }

    /// <summary>Call holding the lock.</summary>
    private void SignalCursor()
    {
        var signal = _cursorSignal;
        _cursorSignal = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        signal.TrySetResult();
    }

    private void FailSubscribers(Exception error)
    {
        Subscription[] targets;
        lock (_gate)
        {
            targets = [.. _subscribers];
        }

        foreach (var target in targets)
        {
            target.Complete(error);
        }
    }

    /// <summary>Pointer of the running stream. Versions grow on every change.</summary>
    public sealed record CursorState(CursorShape? Shape, int ShapeVersion, CursorPosition Position, int PositionVersion)
    {
        public static CursorState None { get; } = new(null, 0, new CursorPosition(0, 0, false), 0);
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

        private int _formatVersion;

        internal Subscription(StreamHub hub, VideoStreamFormat format)
        {
            _hub = hub;
            Format = format;
        }

        /// <summary>Current format; changes when the host reconfigures the stream.</summary>
        public VideoStreamFormat Format { get; private set; }

        /// <summary>Incremented on every format change, so a sender knows to announce it.</summary>
        public int FormatVersion => Volatile.Read(ref _formatVersion);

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
            // Asked for before the drop is counted, so whoever sees the count also sees the request.
            _waitingForKeyFrame = true;
            _hub.RequestKeyFrame();
            Dropped++;
        }

        internal void Complete(Exception error) => _queue.Writer.TryComplete(error);

        /// <summary>The stream was replaced: queued frames belong to the old one.</summary>
        internal void Reformat(VideoStreamFormat format)
        {
            while (_queue.Reader.TryRead(out _))
            {
            }

            Format = format;
            _waitingForKeyFrame = true;
            Interlocked.Increment(ref _formatVersion);
        }
    }
}
