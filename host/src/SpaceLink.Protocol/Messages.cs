namespace SpaceLink.Protocol;

// Control message payloads. Field order here is the canonical JSON key order
// (see docs/PROTOCOL.md); do not reorder.

/// <summary>Client → host. First message on every connection.</summary>
public sealed record HelloMessage(
    int ProtocolVersion,
    string ClientName,
    string Platform,
    int ScreenWidth,
    int ScreenHeight,
    IReadOnlyList<string> Codecs);

/// <summary>Host → client. Reply to <see cref="HelloMessage"/>.</summary>
public sealed record HelloAckMessage(
    bool Accepted,
    int ProtocolVersion,
    string HostName,
    string Reason,
    string Message);

/// <summary>Either direction. Sent before a clean close.</summary>
public sealed record GoodbyeMessage(string Reason);

/// <summary>Machine-readable values for <see cref="HelloAckMessage.Reason"/>.</summary>
public static class RejectReasons
{
    public const string None = "";
    public const string VersionMismatch = "version_mismatch";
}
