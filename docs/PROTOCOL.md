# SpaceLink Protocol

Status: **stub**. Only the constants below are fixed and implemented. Message layouts are defined in milestone 1.

## Constants

| Name | Value |
|---|---|
| Protocol version | `1` |
| Default port | `47800` (TCP, WebSocket) |
| mDNS service type | `_spacelink._tcp` |

Implemented in:
- `host/src/SpaceLink.Protocol/ProtocolInfo.cs`
- `client/lib/core/protocol_info.dart`

Tests on both sides pin these values. Change all three places together.

## Message types

One byte. Values are part of the wire format: never renumber, only append.

| Value | Name | Direction | Purpose |
|---|---|---|---|
| 1 | Hello | client → host | Protocol version, client name, screen size, supported codecs |
| 2 | HelloAck | host → client | Accept or reject, host name |
| 3 | DisplayConfig | host → client | Stream resolution, frame rate, codec parameters |
| 4 | VideoFrame | host → client | One encoded H.264 access unit |
| 5 | InputEvent | client → host | Touch, mouse, keyboard |
| 6 | Ping | either | Latency probe |
| 7 | Pong | either | Reply to Ping |
| 8 | Goodbye | either | Clean session end |

## To be defined in milestone 1

- Frame envelope (type byte, payload layout, byte order)
- Payload fields for each message
- Version negotiation and rejection rules
- Pairing / authorization of new clients
