namespace SpaceLink.Protocol;

/// <summary>
/// Wire protocol constants. Must stay in sync with docs/PROTOCOL.md and
/// client/lib/core/protocol_info.dart.
/// </summary>
public static class ProtocolInfo
{
    /// <summary>Incremented on any incompatible wire change.</summary>
    public const int Version = 3;

    /// <summary>Default TCP port the host listens on for WebSocket connections.</summary>
    public const int DefaultPort = 47800;

    /// <summary>mDNS service type advertised by the host.</summary>
    public const string MdnsServiceType = "_spacelink._tcp";
}
