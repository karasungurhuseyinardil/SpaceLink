using SpaceLink.Protocol;

namespace SpaceLink.Core;

// Platform seams. Implementations live in platform projects (SpaceLink.Windows);
// this assembly must not reference any platform API.

/// <summary>
/// Displays that can be streamed, and the capture-and-encode pipeline for one
/// of them. Capture and encoding are one seam because both run on the GPU
/// that drives the display; splitting them would force a copy through the
/// CPU between the two.
/// </summary>
public interface IScreenStreamSource
{
    /// <summary>Displays attached to the desktop (physical now, virtual in milestone 6).</summary>
    IReadOnlyList<DisplayInfo> GetDisplays();

    /// <summary>Starts capturing and encoding <paramref name="display"/>.</summary>
    IScreenStream Open(DisplayInfo display, StreamSettings settings);
}

/// <summary>A running capture-and-encode pipeline for one display.</summary>
public interface IScreenStream : IAsyncDisposable
{
    /// <summary>What the encoded frames contain.</summary>
    VideoStreamFormat Format { get; }

    /// <summary>Human-readable encoder name, for diagnostics.</summary>
    string EncoderName { get; }

    /// <summary>
    /// Encoded frames (H.264 Annex B) as the display changes. A static screen
    /// produces no frames until it changes or a key frame is requested.
    /// </summary>
    IAsyncEnumerable<EncodedFrame> ReadFramesAsync(CancellationToken cancellationToken);

    /// <summary>Makes the next frame a key frame, re-encoding the last picture if the screen is static.</summary>
    void RequestKeyFrame();

    /// <summary>Changes the encoder's bitrate while running (congestion control). May apply a frame later.</summary>
    void SetBitrate(int kbps);

    /// <summary>The latest captured picture at the display's full resolution, for screenshots; null when there is none yet.</summary>
    Task<ScreenStill?> CaptureStillAsync(CancellationToken cancellationToken);

    /// <summary>
    /// Raised (on the capture thread) when the mouse pointer moved, appeared,
    /// disappeared, or changed its image. The shape is null when unchanged.
    /// </summary>
    event Action<CursorPosition, CursorShape?>? CursorChanged;
}

/// <summary>One connected client. Carries framed protocol messages in both directions.</summary>
public interface ITransportConnection : IAsyncDisposable
{
    string RemoteEndpoint { get; }

    ValueTask SendAsync(MessageType type, ReadOnlyMemory<byte> payload, CancellationToken cancellationToken);

    IAsyncEnumerable<(MessageType Type, ReadOnlyMemory<byte> Payload)> ReceiveAsync(CancellationToken cancellationToken);
}

/// <summary>Accepts client connections.</summary>
public interface ITransport : IAsyncDisposable
{
    /// <summary>Port actually bound. Valid after <see cref="StartAsync"/>.</summary>
    int Port { get; }

    /// <param name="port">Port to listen on; 0 lets the system pick one.</param>
    Task StartAsync(int port, CancellationToken cancellationToken);

    IAsyncEnumerable<ITransportConnection> AcceptAsync(CancellationToken cancellationToken);
}

/// <summary>Advertises this host on the local network.</summary>
public interface IDiscoveryService : IAsyncDisposable
{
    Task AdvertiseAsync(string hostName, int port, CancellationToken cancellationToken);
}
