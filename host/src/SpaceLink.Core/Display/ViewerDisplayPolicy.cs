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
/// A monitor that exists only for clients (an Indirect Display driver on
/// Windows). Implementations live in the platform project.
/// </summary>
public interface IVirtualDisplay
{
    /// <summary>The driver is installed and can show a monitor.</summary>
    bool IsAvailable { get; }

    /// <summary>
    /// Shows the monitor at <paramref name="width"/> × <paramref name="height"/>
    /// (or changes its size), beside the PC's displays or, with
    /// <paramref name="onlyScreen"/>, as the only one. Returns the id the
    /// screen stream source knows it by.
    /// </summary>
    Task<string> ShowAsync(int width, int height, bool onlyScreen, CancellationToken cancellationToken);

    /// <summary>Removes the monitor and turns the PC's displays back on if they were off.</summary>
    Task HideAsync();
}

/// <summary>
/// Hears when viewers join, rotate and leave, before and after the screen
/// stream; decides which display they get.
/// </summary>
public interface IViewerDisplayPolicy
{
    /// <summary>Before the viewer joins the stream; the stream it joins already shows the right display.</summary>
    Task ViewerJoiningAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken);

    /// <summary>The viewer's screen changed size (it was rotated).</summary>
    Task ViewerResizedAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken);

    /// <summary>After the viewer left the stream.</summary>
    Task ViewerLeftAsync(Guid sessionId);
}

/// <summary>
/// Shows the virtual monitor while viewers are connected in
/// <see cref="HostDisplayMode.Extend"/> or <see cref="HostDisplayMode.SecondScreenOnly"/>,
/// sized to the shape of the first viewer's screen and following its
/// rotation, and streams it; in <see cref="HostDisplayMode.Mirror"/>, or
/// without the driver, viewers get the chosen PC display.
/// </summary>
public sealed class VirtualDisplayPolicy(
    IVirtualDisplay display,
    StreamHub hub,
    Func<HostDisplayMode> mode,
    Func<string?> mirroredDisplayId,
    Func<StreamSettings> settings) : IViewerDisplayPolicy
{
    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly Dictionary<Guid, (int Width, int Height)> _viewers = [];
    private Guid? _owner;
    private (int Width, int Height, bool OnlyScreen)? _shown;

    /// <summary>The size the virtual monitor has, or null while it is hidden.</summary>
    public (int Width, int Height)? ShownSize => _shown is { } s ? (s.Width, s.Height) : null;

    /// <summary>The monitor is being shown, resized or hidden right now.</summary>
    public bool Busy => _gate.CurrentCount == 0;

    /// <summary>Raised after the virtual monitor was shown, resized or hidden.</summary>
    public event Action? Changed;

    /// <summary>Why the virtual monitor could not be shown, if it failed last time.</summary>
    public string? LastError { get; private set; }

    public async Task ViewerJoiningAsync(Guid sessionId, int screenWidth, int screenHeight, CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken).ConfigureAwait(false);
        try
        {
            _viewers[sessionId] = (screenWidth, screenHeight);
            _owner ??= sessionId;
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
            if (!_viewers.ContainsKey(sessionId))
            {
                return;
            }

            _viewers[sessionId] = (screenWidth, screenHeight);
            if (_owner == sessionId)
            {
                await ApplyAsync(cancellationToken).ConfigureAwait(false);
            }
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
            _viewers.Remove(sessionId);
            if (_owner == sessionId)
            {
                // The next viewer, if any, decides the shape from now on.
                _owner = _viewers.Count > 0 ? _viewers.Keys.First() : null;
            }

            await ApplyAsync(CancellationToken.None).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    /// <summary>Applies a changed mode or mirrored display while viewers are connected.</summary>
    public async Task RefreshAsync()
    {
        await _gate.WaitAsync().ConfigureAwait(false);
        try
        {
            await ApplyAsync(CancellationToken.None).ConfigureAwait(false);
        }
        finally
        {
            _gate.Release();
        }
    }

    /// <summary>Makes the monitor and the stream match the viewers and the mode. Holding the gate.</summary>
    private async Task ApplyAsync(CancellationToken cancellationToken)
    {
        var current = mode();
        if (_owner is { } owner && current != HostDisplayMode.Mirror && display.IsAvailable)
        {
            var (width, height) = VirtualDisplayModes.Pick(_viewers[owner].Width, _viewers[owner].Height);
            var onlyScreen = current == HostDisplayMode.SecondScreenOnly;
            if (_shown == (width, height, onlyScreen))
            {
                return;
            }

            try
            {
                var id = await display.ShowAsync(width, height, onlyScreen, cancellationToken).ConfigureAwait(false);
                _shown = (width, height, onlyScreen);
                LastError = null;
                await hub.ReconfigureAsync(settings(), id).ConfigureAwait(false);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // Without the monitor, viewers still get the PC's display. The
                // monitor may be half set up: take it away whatever state it is in.
                LastError = e.Message;
                _shown = null;
                await hub.ReconfigureAsync(settings(), mirroredDisplayId()).ConfigureAwait(false);
                await display.HideAsync().ConfigureAwait(false);
            }

            Changed?.Invoke();
            return;
        }

        if (_shown is not null || hub.DisplayId != mirroredDisplayId())
        {
            await HideAsync().ConfigureAwait(false);
            Changed?.Invoke();
        }
    }

    private async Task HideAsync()
    {
        // Stream the PC's display first, so the stream never shows a monitor that is going away.
        await hub.ReconfigureAsync(settings(), mirroredDisplayId()).ConfigureAwait(false);
        if (_shown is not null)
        {
            _shown = null;
            await display.HideAsync().ConfigureAwait(false);
        }
    }
}
