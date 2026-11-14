namespace SpaceLink.Protocol;

// Control message payloads. Field order here is the canonical JSON key order
// (see docs/PROTOCOL.md); do not reorder.

/// <summary>Client → host. First message on every connection.</summary>
public sealed record HelloMessage(
    int ProtocolVersion,
    string ClientId,
    string ClientName,
    string Platform,
    int ScreenWidth,
    int ScreenHeight,
    IReadOnlyList<string> Codecs);

/// <summary>Host → client. Reply to <see cref="HelloMessage"/>.</summary>
public sealed record HelloAckMessage(
    bool Accepted,
    int ProtocolVersion,
    string HostId,
    string HostName,
    string Reason,
    string Message);

/// <summary>Client → host, after an accepting HelloAck. Empty token when the client holds none for this host.</summary>
public sealed record AuthMessage(string Token);

/// <summary>Host → client. Answer to Auth and to each PairPin, and the final pairing decision.</summary>
public sealed record AuthResultMessage(
    string Status,
    string Token,
    int AttemptsLeft,
    string Reason);

/// <summary>Client → host while pairing. The PIN shown on the host.</summary>
public sealed record PairPinMessage(string Pin);

/// <summary>Host → client. Describes the video that follows; sent before the first VideoFrame and whenever it changes.</summary>
public sealed record DisplayConfigMessage(
    string Codec,
    int Width,
    int Height,
    int FramesPerSecond,
    int BitrateKbps,
    string DisplayName);

/// <summary>
/// Host → client. One encoded picture. Binary payload, not JSON:
/// byte 0 flags (bit 0 = key frame), bytes 1–8 timestamp in microseconds
/// (int64 little-endian), then the H.264 access unit in Annex B format.
/// </summary>
public sealed record VideoFrameMessage(bool IsKeyFrame, long TimestampMicroseconds, ReadOnlyMemory<byte> Data);

/// <summary>Either direction. Sent before a clean close.</summary>
public sealed record GoodbyeMessage(string Reason);

/// <summary>Machine-readable values for <see cref="HelloAckMessage.Reason"/>.</summary>
public static class RejectReasons
{
    public const string None = "";
    public const string VersionMismatch = "version_mismatch";
}

/// <summary>Values for <see cref="AuthResultMessage.Status"/>.</summary>
public static class AuthStatus
{
    /// <summary>Session open. Token is new when the client was just paired, empty otherwise.</summary>
    public const string Ok = "ok";

    /// <summary>The client is not trusted yet. It may send PairPin; the host user may also approve.</summary>
    public const string PairingRequired = "pairing_required";

    /// <summary>PairPin was wrong. AttemptsLeft says how many remain.</summary>
    public const string WrongPin = "wrong_pin";

    /// <summary>Pairing ended without success. Reason says why; the host closes the connection.</summary>
    public const string Rejected = "rejected";
}

/// <summary>Values for <see cref="AuthResultMessage.Reason"/> when the status is <see cref="AuthStatus.Rejected"/>.</summary>
public static class PairingRejectReasons
{
    public const string HostRejected = "host_rejected";
    public const string TooManyAttempts = "too_many_attempts";
    public const string Timeout = "pairing_timeout";
    public const string Cooldown = "cooldown";
}
