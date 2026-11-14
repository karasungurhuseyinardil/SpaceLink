namespace SpaceLink.Core;

/// <summary>A display that can be streamed to a client.</summary>
/// <param name="Left">Position on the Windows desktop, in pixels; for drawing the layout.</param>
/// <param name="Top">See <paramref name="Left"/>.</param>
public sealed record DisplayInfo(string Id, string Name, int Width, int Height, int RefreshRateHz, bool IsPrimary, bool IsVirtual, int Left = 0, int Top = 0);

/// <summary>What the host asks of a stream. The source picks the nearest it can do.</summary>
/// <param name="MaxWidth">The stream is scaled down to fit, keeping the display's aspect ratio.</param>
/// <param name="MaxHeight">See <paramref name="MaxWidth"/>.</param>
public sealed record StreamSettings(int MaxWidth, int MaxHeight, int FramesPerSecond, int BitrateKbps)
{
    public static StreamSettings Default { get; } = new(1920, 1080, 30, 12_000);
}

/// <summary>What an <see cref="IScreenStream"/> produces.</summary>
public sealed record VideoStreamFormat(string Codec, int Width, int Height, int FramesPerSecond, int BitrateKbps);

/// <summary>One encoded video access unit (H.264 Annex B).</summary>
public readonly record struct EncodedFrame(ReadOnlyMemory<byte> Data, bool IsKeyFrame, TimeSpan Timestamp);

/// <summary>A host found on the local network.</summary>
public sealed record DiscoveredHost(string Name, string Address, int Port);
