# SpaceLink Protocol

Version **1**. Handshake, keep-alive and session end are specified and implemented. `DisplayConfig`, `VideoFrame` and `InputEvent` are reserved and specified in later milestones.

Implementations:
- C#: `host/src/SpaceLink.Protocol/` (`ProtocolInfo`, `MessageType`, `Messages`, `MessageCodec`)
- Dart: `client/lib/core/protocol_info.dart`, `client/lib/core/protocol/`

Both are tested against the same bytes in `protocol-fixtures/messages.json`. A change to this document means changing both implementations and the fixtures together.

## Constants

| Name | Value |
|---|---|
| Protocol version | `1` |
| Default port | `47800` (TCP) |
| mDNS service type | `_spacelink._tcp` |
| Maximum message size | 16 MiB (16 777 216 bytes), envelope included |
| Handshake timeout | 5 s |
| Ping interval | 2 s |

## Discovery

The host registers a DNS-SD service over mDNS:

- Instance name: the host's display name (dots replaced by `-`, at most 63 UTF-8 bytes)
- Type: `_spacelink._tcp`, domain `local`
- Port: the port the host listens on
- TXT record: `v=<protocol version>`

Native clients browse for `_spacelink._tcp`. Browsers cannot; there the user enters the host address. Every client also accepts a manually entered address: `host`, `host:port`, `[ipv6]:port` or `ws://host:port`. The port defaults to 47800.

## Transport

A WebSocket (RFC 6455) connection to `ws://<host>:<port>/`. No subprotocol, no extensions.

- Each WebSocket **binary** message carries exactly one SpaceLink message.
- Text messages are a protocol error.
- The host answers any request that is not a WebSocket version 13 upgrade with `400 Bad Request`.

The connection is not encrypted or authenticated in version 1. See "Not yet specified".

## Envelope

```
byte 0      message type
bytes 1..n  payload (may be empty)
```

- A message of zero bytes is a protocol error.
- A message longer than the maximum size is a protocol error.
- A message whose type the receiver does not know, or does not handle yet, is **ignored**. This lets later versions append types.
- On a protocol error the receiver closes the connection.

## Message types

Values are part of the wire format: never renumber, only append.

| Value | Name | Direction | Payload | Status |
|---|---|---|---|---|
| 1 | Hello | client → host | JSON | specified |
| 2 | HelloAck | host → client | JSON | specified |
| 3 | DisplayConfig | host → client | | reserved (milestone 2) |
| 4 | VideoFrame | host → client | | reserved (milestone 2) |
| 5 | InputEvent | client → host | | reserved (milestone 3) |
| 6 | Ping | either | 8 bytes | specified |
| 7 | Pong | either | 8 bytes | specified |
| 8 | Goodbye | either | JSON | specified |

## JSON payloads

UTF-8 JSON object, no byte order mark.

Receivers must:
- accept any valid JSON encoding of the object (any key order, any whitespace, any escaping);
- ignore keys they do not know;
- treat a missing key, a `null`, or a value of the wrong JSON type as a protocol error.

Senders write the **canonical form**, which is what the fixtures contain:
- keys in the order listed below, no whitespace;
- numbers are integers, written without fraction or exponent;
- strings as raw UTF-8, escaping only `"` as `\"`, `\` as `\\`, and control characters below U+0020 as `\b` `\f` `\n` `\r` `\t` or `\u00xx` (lowercase hex).

Only integers, booleans, strings and arrays of strings are used, so that both implementations produce identical bytes.

### Hello (1)

First message on every connection, sent by the client.

| Key | Type | Meaning |
|---|---|---|
| `protocolVersion` | integer | Protocol version the client speaks |
| `clientName` | string | Name to show on the host |
| `platform` | string | `android`, `ios`, `windows`, `web`, … (informational) |
| `screenWidth` | integer | Client screen width, physical pixels |
| `screenHeight` | integer | Client screen height, physical pixels |
| `codecs` | array of strings | Video codecs the client can decode; `h264` in version 1 |

```json
{"protocolVersion":1,"clientName":"Pixel 8","platform":"android","screenWidth":2400,"screenHeight":1080,"codecs":["h264"]}
```

### HelloAck (2)

The host's answer to Hello.

| Key | Type | Meaning |
|---|---|---|
| `accepted` | boolean | Whether the session is open |
| `protocolVersion` | integer | Protocol version the host speaks |
| `hostName` | string | Name to show on the client |
| `reason` | string | Empty when accepted; otherwise a code from the table below |
| `message` | string | Empty when accepted; otherwise an explanation the client shows to the user |

| `reason` | Meaning |
|---|---|
| `version_mismatch` | Client and host protocol versions differ |

Clients must treat an unknown `reason` as a rejection and show `message`.

### Goodbye (8)

Sent before closing on purpose. The receiver ends the session without treating it as an error.

| Key | Type | Meaning |
|---|---|---|
| `reason` | string | Informational. `user_disconnect`: the user ended the session on the client. `host_disconnect`: the session was ended from the host UI |

## Ping (6) and Pong (7)

- Payload is exactly 8 bytes, opaque to the receiver. Any other length is a protocol error.
- The receiver of a Ping answers with a Pong carrying the same 8 bytes.
- The sender measures round-trip time from sending a Ping to receiving the Pong with the same bytes. A Pong that matches no outstanding Ping is ignored.
- After the handshake, each side sends a Ping every 2 s, independently.

## Session flow

```
client                                   host
  │ ── WebSocket upgrade ──────────────▶ │
  │ ── Hello ──────────────────────────▶ │
  │ ◀──────────── HelloAck (accepted) ── │      session open
  │ ◀──────────────────────────── Ping ─ │
  │ ── Pong ───────────────────────────▶ │
  │ ── Ping ───────────────────────────▶ │
  │ ◀──────────────────────────── Pong ─ │
  │ ── Goodbye ────────────────────────▶ │
  │ ── WebSocket close ────────────────▶ │
```

Rules:

1. The client sends Hello immediately after the WebSocket opens. The host closes the connection if the first message is not Hello, or if none arrives within the handshake timeout.
2. The client closes the connection if the first message it receives is not HelloAck, or if none arrives within the handshake timeout.
3. No other message is sent in either direction before an accepting HelloAck.

### Version negotiation

Version 1 requires an exact match. When `Hello.protocolVersion` differs from the host's:

- the host answers `HelloAck` with `accepted: false`, `reason: "version_mismatch"`, its own `protocolVersion`, and a `message` naming both versions;
- the host then closes the connection and shows the rejection in its own UI;
- the client shows `message` to the user.

## Not yet specified

- **Pairing and authorization.** Version 1 accepts any client that can reach the port, and any web page open in a browser on the network can attempt a connection. This is acceptable only while no screen content or input flows. It must be specified and implemented before `VideoFrame` or `InputEvent` are.
- **Encryption** (`wss://`).
- Payloads of `DisplayConfig`, `VideoFrame`, `InputEvent`.
