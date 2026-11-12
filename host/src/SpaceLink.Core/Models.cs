namespace SpaceLink.Core;

/// <summary>A display that can be streamed to a client.</summary>
public sealed record DisplayInfo(string Id, string Name, int Width, int Height, int RefreshRateHz, bool IsVirtual);

/// <summary>One raw captured frame in BGRA byte order.</summary>
public readonly record struct CapturedFrame(ReadOnlyMemory<byte> Bgra, int Width, int Height, int Stride, TimeSpan Timestamp);

/// <summary>One encoded video access unit (H.264 Annex B).</summary>
public readonly record struct EncodedFrame(ReadOnlyMemory<byte> Data, bool IsKeyFrame, TimeSpan Timestamp);

/// <summary>Encoder settings negotiated for a session.</summary>
public sealed record EncoderSettings(int Width, int Height, int FramesPerSecond, int BitrateKbps);

/// <summary>A host found on the local network.</summary>
public sealed record DiscoveredHost(string Name, string Address, int Port);
