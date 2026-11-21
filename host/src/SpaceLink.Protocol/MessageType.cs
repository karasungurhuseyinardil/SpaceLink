namespace SpaceLink.Protocol;

/// <summary>
/// Message type identifiers. Values are part of the wire format: never renumber,
/// only append. Must stay in sync with docs/PROTOCOL.md and
/// client/lib/core/protocol_info.dart.
/// </summary>
public enum MessageType : byte
{
    Hello = 1,
    HelloAck = 2,
    DisplayConfig = 3,
    VideoFrame = 4,
    InputEvent = 5,
    Ping = 6,
    Pong = 7,
    Goodbye = 8,
    Auth = 9,
    AuthResult = 10,
    PairPin = 11,
    KeyFrameRequest = 12,
    InputPermission = 13,
    CursorShape = 14,
    CursorPosition = 15,
    ScreenshotRequest = 16,
    Screenshot = 17,
    ClientDisplay = 18,
}
