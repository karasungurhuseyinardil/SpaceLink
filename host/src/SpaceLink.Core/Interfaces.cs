using SpaceLink.Protocol;

namespace SpaceLink.Core;

// Platform seams. Implementations live in platform projects (SpaceLink.Windows);
// this assembly must not reference any platform API.

/// <summary>Enumerates displays available for streaming (physical now, virtual in milestone 6).</summary>
public interface IDisplayProvider
{
    IReadOnlyList<DisplayInfo> GetDisplays();
}

/// <summary>Captures frames from one display.</summary>
public interface IScreenCapturer : IAsyncDisposable
{
    IAsyncEnumerable<CapturedFrame> CaptureAsync(DisplayInfo display, CancellationToken cancellationToken);
}

/// <summary>Encodes raw frames to H.264.</summary>
public interface IVideoEncoder : IAsyncDisposable
{
    Task InitializeAsync(EncoderSettings settings, CancellationToken cancellationToken);

    ValueTask<EncodedFrame?> EncodeAsync(CapturedFrame frame, bool forceKeyFrame, CancellationToken cancellationToken);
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
