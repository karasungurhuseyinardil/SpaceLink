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

/// <summary>
/// Client → host. One input event; see docs/PROTOCOL.md "Input". Every field
/// is always present; fields a kind does not use are zero or empty.
/// Coordinates are 0–65535 across the streamed picture.
/// </summary>
public sealed record InputEventMessage(
    string Kind,
    string Device,
    string Action,
    int PointerId,
    int X,
    int Y,
    int Buttons,
    int Pressure,
    int DeltaX,
    int DeltaY,
    string Code,
    string Text);

/// <summary>Host → client. Whether this client may control the host; sent after Auth and whenever it changes.</summary>
public sealed record InputPermissionMessage(bool Allowed);

/// <summary>Host → client. Where the host's mouse pointer is, 0–65535 across the streamed picture.</summary>
public sealed record CursorPositionMessage(int X, int Y, bool Visible);

/// <summary>The client's screen in pixels, sent when it changes (the device was rotated).</summary>
public sealed record ClientDisplayMessage(int Width, int Height);

/// <summary>
/// Host → client. The mouse pointer's image. Binary payload, not JSON:
/// uint16 width, uint16 height, uint16 hotspot x, uint16 hotspot y,
/// uint16 display width (pixels the shape is drawn for), all little-endian,
/// then width × height × 4 bytes RGBA with straight alpha.
/// </summary>
public sealed record CursorShapeMessage(int Width, int Height, int HotspotX, int HotspotY, int DisplayWidth, ReadOnlyMemory<byte> Rgba);

/// <summary>Values of <see cref="InputEventMessage.Kind"/>.</summary>
public static class InputKinds
{
    /// <summary>Absolute pointer (mouse, touch, pen) at X, Y.</summary>
    public const string Pointer = "pointer";

    /// <summary>Relative mouse movement by DeltaX, DeltaY stream pixels (trackpad mode).</summary>
    public const string Move = "move";

    /// <summary>Mouse button press or release at the current pointer position.</summary>
    public const string Button = "button";

    /// <summary>Wheel by DeltaX, DeltaY; 120 per notch, positive is down and right.</summary>
    public const string Wheel = "wheel";

    /// <summary>Physical key press or release; Code is a W3C KeyboardEvent.code.</summary>
    public const string Key = "key";

    /// <summary>Typed text, independent of keyboard layout.</summary>
    public const string Text = "text";
}

/// <summary>Values of <see cref="InputEventMessage.Device"/> for pointer events.</summary>
public static class InputDevices
{
    public const string Mouse = "mouse";
    public const string Touch = "touch";
    public const string Pen = "pen";
}

/// <summary>Values of <see cref="InputEventMessage.Action"/>.</summary>
public static class InputActions
{
    public const string Down = "down";
    public const string Move = "move";
    public const string Up = "up";
    public const string Cancel = "cancel";

    /// <summary>Pen in range but not touching.</summary>
    public const string Hover = "hover";
}

/// <summary>Bits of <see cref="InputEventMessage.Buttons"/>.</summary>
public static class InputButtons
{
    public const int Left = 1;
    public const int Right = 2;
    public const int Middle = 4;

    /// <summary>Pen barrel button.</summary>
    public const int Barrel = 2;

    /// <summary>Pen used upside down.</summary>
    public const int Eraser = 32;
}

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

    /// <summary>
    /// The client is trusted, but the host user approves each connection.
    /// The client waits; the next AuthResult is ok or rejected (host_rejected, pairing_timeout).
    /// </summary>
    public const string ApprovalRequired = "approval_required";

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
