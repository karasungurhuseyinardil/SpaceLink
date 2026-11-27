using SpaceLink.Core.Session;

namespace SpaceLink.Core.Display;

/// <summary>What a client is to the host's desktop, as in Windows' Project menu (Win+P).</summary>
public enum HostDisplayMode
{
    /// <summary>Duplicate: the client shows one of the PC's displays.</summary>
    Mirror,

    /// <summary>Extend: the client is an extra monitor beside the PC's.</summary>
    Extend,

    /// <summary>Second screen only: the client is the only monitor; the PC's displays are off while it is connected.</summary>
    SecondScreenOnly,
}

/// <summary>
/// Monitors that exist only for clients (an Indirect Display driver on
/// Windows), numbered from 0. Implementations live in the platform project.
/// </summary>
public interface IVirtualDisplay
{
    /// <summary>How many monitors the driver offers; 0 when it is not installed.</summary>
    int MonitorCount { get; }

    /// <summary>
    /// Shows monitor <paramref name="monitor"/> at <paramref name="width"/> × <paramref name="height"/>
    /// (or changes its size), beside the PC's displays or, with
    /// <paramref name="onlyScreen"/>, with the PC's displays off. Returns the
    /// id the screen stream source knows it by.
    /// </summary>
    Task<string> ShowAsync(int monitor, int width, int height, bool onlyScreen, CancellationToken cancellationToken);

    /// <summary>Removes the monitor; when it was the last, turns the PC's displays back on if they were off.</summary>
    Task HideAsync(int monitor);
}

/// <summary>
/// Hears when viewers join, rotate and leave, and decides which stream (and
/// so which display) each one gets.
/// </summary>
public interface IViewerDisplayPolicy
{
    /// <summary>Before the viewer joins a stream; <see cref="HubFor"/> then gives the right one.</summary>
    Task ViewerJoiningAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken);

    /// <summary>The viewer's screen changed size (it was rotated).</summary>
    Task ViewerResizedAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken);

    /// <summary>After the viewer left its stream.</summary>
    Task ViewerLeftAsync(Guid sessionId);

    /// <summary>The stream this viewer watches now; null means the host's own stream.</summary>
    StreamHub? HubFor(Guid sessionId);

    /// <summary>
    /// Set by the server: moves a connected viewer to the stream <see cref="HubFor"/> now
    /// gives. Awaited before the stream it leaves is closed.
    /// </summary>
    Func<Guid, Task>? MoveViewer { get; set; }
}

/// <summary>
/// In <see cref="HostDisplayMode.Extend"/> and <see cref="HostDisplayMode.SecondScreenOnly"/>
/// every viewer gets a virtual monitor of its own (as many as the driver
/// offers, first come first served), shaped like its screen and following
/// its rotation, with a stream of its own. In <see cref="HostDisplayMode.Mirror"/>,
/// without the driver, and for viewers beyond the monitors, viewers share
/// the host's stream of a PC display. In Second screen only a viewer without
/// a monitor shares the first viewer's, as the PC's displays are off.
/// </summary>
public sealed class VirtualDisplayPolicy(
    IVirtualDisplay display,
    StreamHub sharedHub,
    Func<string, StreamSettings, StreamHub> createHub,
    Func<HostDisplayMode> mode,
    Func<string?> mirroredDisplayId,
    Func<StreamSettings> settings) : IViewerDisplayPolicy
{
    private sealed class Viewer(Guid id, long order, int width, int height)
    {
        public Guid Id { get; } = id;

        public long Order { get; } = order;

        public int Width { get; set; } = width;

        public int Height { get; set; } = height;

        public int? Monitor { get; set; }

        public StreamHub? Hub { get; set; }

        public string? DisplayId { get; set; }

        public (int Width, int Height, bool OnlyScreen)? Shown { get; set; }
    }

    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly Dictionary<Guid, Viewer> _viewers = [];
    private long _joined;

    public Func<Guid, Task>? MoveViewer { get; set; }

    /// <summary>Sizes of the virtual monitors shown now, in the order viewers joined.</summary>
    public IReadOnlyList<(int Width, int Height)> ShownSizes
    {
        get
        {
            lock (_viewers)
            {
                return [.. _viewers.Values.OrderBy(v => v.Order).Where(v => v.Shown is not null).Select(v => (v.Shown!.Value.Width, v.Shown.Value.Height))];
            }
        }
    }

    /// <summary>A virtual monitor is shown.</summary>
    public bool AnyShown => ShownSizes.Count > 0;

    /// <summary>Monitors are being shown, resized or hidden right now.</summary>
    public bool Busy => _gate.CurrentCount == 0;

    /// <summary>Raised after a virtual monitor was shown, resized or hidden.</summary>
    public event Action? Changed;

    /// <summary>Why a virtual monitor could not be shown, if it failed last time.</summary>
    public string? LastError { get; private set; }

    public StreamHub? HubFor(Guid sessionId)
    {
        lock (_viewers)
        {
            if (!_viewers.TryGetValue(sessionId, out var viewer))
            {
                return null;
            }

            if (viewer.Hub is not null)
            {
                return viewer.Hub;
            }

            // The PC's displays are off: share a viewer's monitor rather than stream nothing.
            return mode() == HostDisplayMode.SecondScreenOnly
                ? _viewers.Values.OrderBy(v => v.Order).FirstOrDefault(v => v.Hub is not null)?.Hub
                : null;
        }
    }

    public async Task ViewerJoiningAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            lock (_viewers)
            {
                _viewers[sessionId] = new Viewer(sessionId, ++_joined, screenWidth, screenHeight);
            }

            await ApplyAsync(cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    public async Task ViewerResizedAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            lock (_viewers)
            {
                if (!_viewers.TryGetValue(sessionId, out var viewer))
                {
                    return;
                }

                (viewer.Width, viewer.Height) = (screenWidth, screenHeight);
            }

            await ApplyAsync(cancellationToken).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    public async Task ViewerLeftAsync(Guid sessionId)
    {
        await _gate.WaitAsync().ConfigureAwait(false);
        try
        {
            Viewer? viewer;
            lock (_viewers)
            {
                _viewers.Remove(sessionId, out viewer);
            }

            if (viewer is not null)
            {
                // Its session has left the stream already: nobody to move.
                await ReleaseAsync(viewer, moveFirst: false).ConfigureAwait(false);
            }

            // A monitor became free: a viewer without one may get it.
            await ApplyAsync(CancellationToken.None).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    /// <summary>Applies a changed mode or mirrored display while viewers are connected; with <paramref name="settingsChanged"/> also new stream settings (each stream restarts).</summary>
    public async Task RefreshAsync(bool settingsChanged = false)
    {
        await _gate.WaitAsync().ConfigureAwait(false);
        try
        {
            await ApplyAsync(CancellationToken.None, settingsChanged).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    /// <summary>Makes monitors and streams match the viewers and the mode. Holding the gate.</summary>
    private async Task ApplyAsync(CancellationToken cancellationToken, bool settingsChanged = false)
    {
        var current = mode();
        var onlyScreen = current == HostDisplayMode.SecondScreenOnly;
        var useMonitors = current != HostDisplayMode.Mirror && display.MonitorCount > 0;
        List<Viewer> viewers;
        lock (_viewers)
        {
            viewers = [.. _viewers.Values.OrderBy(v => v.Order)];
        }

        var changed = false;
        if (!useMonitors)
        {
            foreach (var viewer in viewers.Where(v => v.Hub is not null))
            {
                await ReleaseAsync(viewer, moveFirst: true).ConfigureAwait(false);
                changed = true;
            }
        }
        else
        {
            var taken = viewers.Where(v => v.Monitor is not null).Select(v => v.Monitor!.Value).ToHashSet();
            var free = new Queue<int>(Enumerable.Range(0, display.MonitorCount).Where(m => !taken.Contains(m)));
            foreach (var viewer in viewers)
            {
                if (viewer.Monitor is null)
                {
                    if (free.Count == 0)
                    {
                        continue; // more viewers than monitors: this one shares the host's stream
                    }

                    viewer.Monitor = free.Dequeue();
                }

                var (width, height) = VirtualDisplayModes.Pick(viewer.Width, viewer.Height);
                if (viewer.Shown == (width, height, onlyScreen))
                {
                    if (settingsChanged && viewer.Hub is { } hub && viewer.DisplayId is { } id)
                    {
                        await hub.ReconfigureAsync(settings(), id).ConfigureAwait(false);
                    }

                    continue;
                }

                changed = true;
                try
                {
                    var id = await display.ShowAsync(viewer.Monitor.Value, width, height, onlyScreen, cancellationToken).ConfigureAwait(false);
                    viewer.Shown = (width, height, onlyScreen);
                    viewer.DisplayId = id;
                    LastError = null;
                    if (viewer.Hub is null)
                    {
                        lock (_viewers)
                        {
                            viewer.Hub = createHub(id, settings());
                        }

                        await MoveAsync(viewer.Id).ConfigureAwait(false);
                    }
                    else
                    {
                        // Same stream, new size: its viewer gets a new DisplayConfig.
                        await viewer.Hub.ReconfigureAsync(settings(), id).ConfigureAwait(false);
                    }
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    // Without a monitor this viewer shares the host's stream. The monitor
                    // may be half set up: take it away whatever state it is in.
                    LastError = e.Message;
                    await ReleaseAsync(viewer, moveFirst: true).ConfigureAwait(false);
                }
            }

            if (onlyScreen)
            {
                // Viewers without a monitor of their own now share the first viewer's.
                foreach (var viewer in viewers.Where(v => v.Hub is null))
                {
                    await MoveAsync(viewer.Id).ConfigureAwait(false);
                }
            }
        }

        if (sharedHub.DisplayId != mirroredDisplayId() || settingsChanged)
        {
            await sharedHub.ReconfigureAsync(settings(), mirroredDisplayId()).ConfigureAwait(false);
        }

        if (changed)
        {
            Changed?.Invoke();
        }
    }

    /// <summary>Takes a viewer's monitor and stream away; with <paramref name="moveFirst"/> it moves to the shared stream before.</summary>
    private async Task ReleaseAsync(Viewer viewer, bool moveFirst)
    {
        var hub = viewer.Hub;
        var monitor = viewer.Monitor;
        lock (_viewers)
        {
            viewer.Hub = null;
        }

        viewer.Monitor = null;
        viewer.Shown = null;
        viewer.DisplayId = null;
        if (moveFirst)
        {
            await MoveAsync(viewer.Id).ConfigureAwait(false);
        }

        // Viewers without a monitor may have shared this one's stream: move them too
        // (the server leaves a viewer already on the right stream as it is).
        List<Guid> others;
        lock (_viewers)
        {
            others = [.. _viewers.Values.Where(v => v.Hub is null && v.Id != viewer.Id).Select(v => v.Id)];
        }

        foreach (var other in others)
        {
            await MoveAsync(other).ConfigureAwait(false);
        }

        if (hub is not null)
        {
            await hub.DisposeAsync().ConfigureAwait(false);
        }

        if (monitor is { } m)
        {
            await display.HideAsync(m).ConfigureAwait(false);
        }
    }

    private Task MoveAsync(Guid sessionId) => MoveViewer?.Invoke(sessionId) ?? Task.CompletedTask;
}
