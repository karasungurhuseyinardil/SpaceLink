# SpaceLink Protocol

Version **3**. Handshake, authentication and pairing, keep-alive, the screen stream (DisplayConfig, VideoFrame, KeyFrameRequest), input (InputEvent, InputPermission), the host's mouse pointer (CursorShape, CursorPosition), screenshots (ScreenshotRequest, Screenshot) and session end are specified.

Version 3 requires TLS (`wss://`); the messages are those of version 2. Version 2 clients cannot reach a version 3 host (it answers plain connections with `426 Upgrade Required`).

Input and pointer messages (5, 13–15) were added to version 2 without a version change: they are new message types, and receivers ignore types they do not know. A client that does not understand them simply has no input; a host that does not send InputPermission is treated as view-only.

Version 2 added `clientId` to Hello, `hostId` to HelloAck, and the Auth, AuthResult and PairPin messages. Version 1 clients are turned away with `version_mismatch`.

Implementations:
- C#: `host/src/SpaceLink.Protocol/` (`ProtocolInfo`, `MessageType`, `Messages`, `MessageCodec`)
- Dart: `client/lib/core/protocol_info.dart`, `client/lib/core/protocol/`

Hosts: SpaceLink Host on Windows (`host/`), and an Android phone sharing its own screen from the client app (`client/lib/host/`). The phone host sends no CursorShape/CursorPosition (Android draws no separate pointer) and answers ScreenshotRequest with an empty Screenshot.

Both are tested against the same bytes in `protocol-fixtures/messages.json`. A change to this document means changing both implementations and the fixtures together.

## Constants

| Name | Value |
|---|---|
| Protocol version | `2` |
| Default port | `47800` (TCP) |
| mDNS service type | `_spacelink._tcp` |
| Maximum message size | 16 MiB (16 777 216 bytes), envelope included |
| Handshake timeout | 5 s (Hello, then Auth) |
| Ping interval | 2 s |
| PIN | 6 decimal digits |
| PIN lifetime | 5 min, and replaced after every successful pairing |
| Wrong PINs per request | 5 |
| Pairing lockout | 1 min after a request used up its PINs |
| Pairing timeout | 2 min |

## Discovery

The host registers a DNS-SD service over mDNS:

- Instance name: the host's display name (dots replaced by `-`, at most 63 UTF-8 bytes)
- Type: `_spacelink._tcp`, domain `local`
- Port: the port the host listens on
- TXT record: `v=<protocol version>`

Native clients browse for `_spacelink._tcp`. Browsers cannot; there the user enters the host address. Every client also accepts a manually entered address: `host`, `host:port`, `[ipv6]:port`, `ws://host:port` or `wss://host:port` (both mean the encrypted connection). The port defaults to 47800.

## Transport

A WebSocket (RFC 6455) connection over TLS 1.2 or 1.3 to `wss://<host>:<port>/`. No subprotocol, no extensions.

- Each WebSocket **binary** message carries exactly one SpaceLink message.
- Text messages are a protocol error.
- A connection that does not start with a TLS handshake gets `426 Upgrade Required`.
- Over TLS, a request that is not a WebSocket version 13 upgrade gets a short HTML page (`200`); a browser that opens `https://<host>:<port>/` shows it after the user accepted the certificate. Anything else gets `400 Bad Request`.

The host's certificate is self-signed (ECDSA P-256, subject `CN=SpaceLink Host <hostId>`, ten years). Clients do not check it against a certificate authority; see "Security".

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
| 3 | DisplayConfig | host → client | JSON | specified |
| 4 | VideoFrame | host → client | binary | specified |
| 5 | InputEvent | client → host | JSON | specified |
| 6 | Ping | either | 8 bytes | specified |
| 7 | Pong | either | 8 bytes | specified |
| 8 | Goodbye | either | JSON | specified |
| 9 | Auth | client → host | JSON | specified (v2) |
| 10 | AuthResult | host → client | JSON | specified (v2) |
| 11 | PairPin | client → host | JSON | specified (v2) |
| 12 | KeyFrameRequest | client → host | empty | specified |
| 13 | InputPermission | host → client | JSON | specified |
| 14 | CursorShape | host → client | binary | specified |
| 15 | CursorPosition | host → client | JSON | specified |
| 16 | ScreenshotRequest | client → host | empty | specified |
| 17 | Screenshot | host → client | binary (PNG) | specified |
| 18 | ClientDisplay | client → host | JSON | specified |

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
| `clientId` | string | Stable random identifier of this client installation, 1 to 128 characters. Clients use 32 lowercase hex digits (128 random bits) |
| `clientName` | string | Name to show on the host |
| `platform` | string | `android`, `windows`, `web`, … (informational) |
| `screenWidth` | integer | Client screen width, physical pixels |
| `screenHeight` | integer | Client screen height, physical pixels |
| `codecs` | array of strings | Video codecs the client can decode; `h264` |

```json
{"protocolVersion":2,"clientId":"3f2a9c1e5b7d4a608e1f2c3b4d5e6f70","clientName":"Pixel 8","platform":"android","screenWidth":2400,"screenHeight":1080,"codecs":["h264"]}
```

### HelloAck (2)

The host's answer to Hello.

| Key | Type | Meaning |
|---|---|---|
| `accepted` | boolean | `true`: versions match, continue with Auth. `false`: turned away, see `reason` |
| `protocolVersion` | integer | Protocol version the host speaks |
| `hostId` | string | Stable random identifier of the host (32 hex digits). Clients store their token per `hostId` |
| `hostName` | string | Name to show on the client |
| `reason` | string | Empty when accepted; otherwise a code from the table below |
| `message` | string | Empty when accepted; otherwise an English explanation |

| `reason` | Meaning |
|---|---|
| `version_mismatch` | Client and host protocol versions differ |

Clients must treat an unknown `reason` as a rejection and show `message`.

### Auth (9)

Sent by the client right after an accepting HelloAck.

| Key | Type | Meaning |
|---|---|---|
| `token` | string | The token this host issued to this client when they paired; empty when the client holds none for `hostId` |

### AuthResult (10)

Sent by the host in answer to Auth, to each PairPin, and when the host user decides.

| Key | Type | Meaning |
|---|---|---|
| `status` | string | See below |
| `token` | string | After pairing: the new token, which the client stores for `hostId`. Otherwise empty |
| `attemptsLeft` | integer | With `pairing_required` and `wrong_pin`: wrong PINs still allowed. Otherwise 0 |
| `reason` | string | With `rejected`: see below. Otherwise empty |

| `status` | Meaning |
|---|---|
| `ok` | The session is open |
| `pairing_required` | The client is not trusted. It may send PairPin; the host user may also approve or reject it |
| `approval_required` | The token is valid, but the host asks its user before every connection. The client waits (no PIN); the next AuthResult is `ok` or `rejected` (`host_rejected`, `pairing_timeout`). The client keeps its token either way |
| `wrong_pin` | The PIN was wrong; the client may try again |
| `rejected` | Pairing failed; the host closes the connection |

| `reason` (with `rejected`) | Meaning |
|---|---|
| `host_rejected` | The host user rejected the request |
| `too_many_attempts` | The client used up its wrong PINs. Pairing is locked for everyone for the lockout period, and the PIN changes |
| `pairing_timeout` | Nothing was decided within the pairing timeout |
| `cooldown` | Pairing is locked after another request used up its PINs |

### PairPin (11)

Sent by the client while pairing.

| Key | Type | Meaning |
|---|---|---|
| `pin` | string | The 6 digits shown on the host |

### Goodbye (8)

Sent before closing on purpose. The receiver ends the session without treating it as an error.

| Key | Type | Meaning |
|---|---|---|
| `reason` | string | Informational. `user_disconnect`: the user ended the session (or pairing) on the client. `host_disconnect`: the session was ended from the host UI, or the client was forgotten there |

## Screen stream

Once the session is open, a host that streams its screen sends **DisplayConfig** and then a **VideoFrame** for every encoded picture. A host that cannot capture the screen sends neither; the session stays open.

### DisplayConfig (3)

Describes the video that follows. Sent before the first VideoFrame and again whenever the format changes; the client then restarts its decoder.

| Key | Type | Meaning |
|---|---|---|
| `codec` | string | `h264` |
| `width` | integer | Picture width in pixels |
| `height` | integer | Picture height in pixels |
| `framesPerSecond` | integer | Target frame rate; actual frames follow screen changes and can be fewer |
| `bitrateKbps` | integer | Target bitrate |
| `displayName` | string | Which host display this is, for showing to the user |

```json
{"codec":"h264","width":1280,"height":720,"framesPerSecond":30,"bitrateKbps":6000,"displayName":"DISPLAY1"}
```

### VideoFrame (4)

One encoded picture. The payload is **binary**, not JSON:

```
byte 0       flags: bit 0 = key frame, other bits 0
bytes 1..8   timestamp, microseconds since the stream started, int64 little-endian
bytes 9..n   one H.264 access unit, Annex B (start codes), at least one byte
```

- H.264 is Constrained Baseline–compatible (Baseline profile, no B-frames), so pictures arrive in display order and can be shown as soon as they are decoded.
- Every key frame carries SPS and PPS, so a decoder can start at any key frame.
- The first VideoFrame a client receives is a key frame. If the client falls behind, the host skips frames up to the next key frame for that client and asks the encoder for one.
- A static screen produces no frames; the last picture stays valid.

### KeyFrameRequest (12)

Sent by a client whose decoder needs a fresh start (after a decoding error, or when it opens its decoder late). Empty payload. The host makes the next frame a key frame; this may come with a short delay. Clients should not send it more than about once a second.

## Input

Coordinates in input and pointer messages are integers 0–65535 across the streamed picture (0 = left or top edge, 65535 = right or bottom edge), whatever its pixel size. Integers keep the JSON identical in both languages.

### InputPermission (13)

```json
{"allowed":true}
```

Sent by the host right after the session opens, and again whenever the host user changes whether this client may control the PC (per paired device, on by default). While `allowed` is false the host ignores every InputEvent from this client, and it releases anything the client still held when permission is taken away.

### InputEvent (5)

Every field is always present, in this order; fields a kind does not use are `0` or `""`.

```json
{"kind":"pointer","device":"touch","action":"down","pointerId":1,"x":32768,"y":16384,"buttons":0,"pressure":512,"deltaX":0,"deltaY":0,"code":"","text":""}
```

| `kind` | Meaning | Fields used |
|---|---|---|
| `pointer` | Absolute pointer at `x`, `y` | `device`, `action`, `pointerId`, `x`, `y`, `buttons`, `pressure` |
| `move` | Relative mouse movement (trackpad mode) | `deltaX`, `deltaY` in stream pixels; the host scales to display pixels |
| `button` | Mouse button at the current pointer position | `action` (`down`/`up`), `buttons` (one bit) |
| `wheel` | Wheel at the current pointer position | `deltaX`, `deltaY`: 120 per notch, positive is down and right |
| `key` | Physical key | `action` (`down`/`up`), `code`: W3C `KeyboardEvent.code` (`KeyA`, `ShiftLeft`, `ArrowUp`, …) |
| `text` | Typed text, independent of keyboard layout | `text`, at most 256 UTF-16 units |

Pointer devices:

- `mouse`: `buttons` is the set of buttons held after the event (1 left, 2 right, 4 middle); the host presses and releases whatever changed. `action` is informational except `cancel`, which releases all buttons.
- `touch`: `pointerId` 0–9 names a contact. `down` starts it, `move` moves it, `up` or `cancel` ends it; a `move` or `up` for a contact that is not down is ignored. `pressure` 0–1024.
- `pen`: one pen. `down`/`move` while touching, `hover` in range, `up`/`cancel`. `pressure` 0–1024; `buttons` bit 2 is the barrel button, bit 32 the eraser end.

Keys are physical positions, so the host's own keyboard layout decides the character, as for a keyboard plugged into the host. Use `text` for characters typed on a device keyboard. A key code the host does not know is ignored.

Rules:

- Values outside these ranges, and unknown kinds or actions, are ignored (not a protocol error); a payload that is not this JSON is a protocol error.
- When the session ends for any reason the host releases every key, button, touch contact and pen the client still held.
- The host cannot put input into windows of programs running as administrator, or onto the secure desktop (lock screen, UAC prompt), unless the host itself runs elevated. Events are then dropped by Windows.

## Mouse pointer

Desktop Duplication does not include the pointer in the picture, so the host sends it separately and the client draws it over the picture. This also shows pointer movement without waiting for a video frame.

### CursorShape (14)

Sent when the pointer's image changes, and once when the stream starts. Binary payload, all integers little-endian:

| Offset | Size | Field |
|---|---|---|
| 0 | 2 | width (1–256) |
| 2 | 2 | height (1–256) |
| 4 | 2 | hotspot x |
| 6 | 2 | hotspot y |
| 8 | 2 | display width: pixels of the display the image is drawn for; the client scales the image by (picture width on screen ÷ display width) |
| 10 | width × height × 4 | RGBA, straight alpha, rows top to bottom |

A payload whose length does not match is a protocol error. Pointer pixels that Windows draws by inverting the screen (the text I-beam) are sent as black with a white edge.

### CursorPosition (15)

```json
{"x":1000,"y":65535,"visible":false}
```

The position of the pointer's hotspot. Sent when the pointer moves, at most about every 8 ms; `visible` is false when the pointer is hidden or on another display.

## Screenshots

### ScreenshotRequest (16)

Empty. Asks for a picture of the streamed display at its full resolution (not the possibly scaled stream). The host answers at most one request a second per session and ignores the rest.

### Screenshot (17)

A PNG (8-bit RGB) of the display, or an empty payload when the host has no picture (nothing is streamed yet). The client saves it on its own device.

## Client screen

### ClientDisplay (18)

```json
{"width":1080,"height":2400}
```

The client's screen in physical pixels, sent when it changes after Hello (the device was rotated or its window resized). Both sides are 1 to 16384; anything else is a protocol error. A host that made the client a monitor of its own (Extend, Second screen only) gives that monitor the mode nearest to the new shape; the stream then restarts with a new DisplayConfig.

## Pairing link

The QR code in SpaceLink Host holds a link that lets a client connect and pair in one step:

```
spacelink://pair?v=1&id=<hostId>&n=<host name>&a=<address>,<address>&p=<port>&pin=<PIN>
```

- Parameters in this order; values percent-encoded except RFC 3986 unreserved characters (`A–Z a–z 0–9 - . _ ~`). Examples in `protocol-fixtures/pairing-links.json`, tested in both languages.
- `a`: the host's IPv4 addresses, those of adapters with a gateway first. The client tries them in order and moves on only when one cannot be reached.
- `pin`: the PIN shown on the host at that moment. The client sends it as soon as the host asks to pair. The QR code changes whenever the PIN does, so a photo of an old code does not pair.
- `v` other than 1, a missing `a` or a port outside 1–65535: not a link this version understands.

The link carries the PIN, so it is as sensitive as the PIN on the screen: anyone who sees the QR code while it is valid can pair once. The host user also sees every pairing in the Devices list and can remove it.

## Ping (6) and Pong (7)

- Payload is exactly 8 bytes, opaque to the receiver. Any other length is a protocol error.
- The receiver of a Ping answers with a Pong carrying the same 8 bytes.
- The sender measures round-trip time from sending a Ping to receiving the Pong with the same bytes. A Pong that matches no outstanding Ping is ignored.
- Once the session is open, each side sends a Ping every 2 s, independently.

## Session flow

A client the host already trusts:

```
client                                   host
  │ ── WebSocket upgrade ──────────────▶ │
  │ ── Hello ──────────────────────────▶ │
  │ ◀──────────── HelloAck (accepted) ── │
  │ ── Auth {token} ───────────────────▶ │
  │ ◀───────────────── AuthResult ok ─── │      session open
  │ ◀──────────────────── DisplayConfig ─ │
  │ ◀────────────────── InputPermission ─ │
  │ ◀── VideoFrame, CursorShape/Position ─ │
  │ ── InputEvent … ───────────────────▶ │      when allowed
  │ ◀──────────────────────────── Ping ─ │
  │ ── Pong ───────────────────────────▶ │
  │ ── Goodbye ────────────────────────▶ │
```

A new client, paired by PIN:

```
client                                   host
  │ ── Hello ──────────────────────────▶ │
  │ ◀──────────── HelloAck (accepted) ── │
  │ ── Auth {token: ""} ───────────────▶ │
  │ ◀──── AuthResult pairing_required ── │      host shows the request and its PIN
  │ ── PairPin {pin} ──────────────────▶ │
  │ ◀─────────── AuthResult wrong_pin ── │      attemptsLeft: 4
  │ ── PairPin {pin} ──────────────────▶ │
  │ ◀──────── AuthResult ok {token} ──── │      session open; client stores token
```

If the host user approves instead, the host sends `AuthResult ok {token}` without waiting for a PIN.

Rules:

1. The client sends Hello immediately after the WebSocket opens, and Auth immediately after an accepting HelloAck. The host closes the connection if the first message is not Hello or the second is not Auth, or if either takes longer than the handshake timeout.
2. The client closes the connection if the first message it receives is not HelloAck.
3. Before `AuthResult ok`, the host sends only HelloAck and AuthResult, and ignores client messages other than PairPin and Goodbye.
4. When a client sent a token and gets `pairing_required`, the host has forgotten it; the client deletes that token.
5. The host lets a client wait for pairing for at most the pairing timeout.
6. With "ask before every connection" on (SpaceLink Host's default), a client with a valid token gets `AuthResult approval_required` and waits, like a pairing request, until the host user accepts (`ok`) or rejects it, or the pairing timeout passes (`rejected`).

### Version negotiation

Versions must match exactly. When `Hello.protocolVersion` differs from the host's:

- the host answers `HelloAck` with `accepted: false`, `reason: "version_mismatch"`, its own `protocolVersion`, and a `message` naming both versions;
- the host then closes the connection and shows the rejection in its own UI;
- the client explains the mismatch to the user.

## Security

What pairing provides:

- Only clients that were shown the host's PIN, or that the host user approved, can open a session.
- A token is bound to the `clientId` it was issued to and to the host that issued it. The host stores only the SHA-256 of each token, compares in constant time, and can forget a client at any time, which also ends its open sessions.
- Guessing the PIN: 5 tries per request, then a 1-minute lockout for everyone and a new PIN. That allows about 5 guesses a minute, so finding one PIN takes months on average; the host user also sees every request.

Encryption and the host's identity:

- Everything after the TCP connection is encrypted with TLS: PIN, token, screen, pointer and input.
- The host's certificate fingerprint is the SHA-256 of its DER encoding, written as 64 lowercase hex digits (SpaceLink Host shows it in Settings, in groups of four).
- Native clients pin it per `hostId`. The first session that authenticates pins the certificate it saw; every later connection must present the same one, checked after HelloAck and **before Auth**, so a token is never sent to a host with another certificate. A mismatch ends the attempt with "certificate changed"; the user can forget the host on the client and pair again (for example after reinstalling SpaceLink Host).
- A pairing link (QR code) carries the fingerprint (`f`), so a client that pairs by QR code checks the certificate during the TLS handshake, before anything is sent. A client that pairs by typing an address trusts the certificate on first use; the PIN screen shows the fingerprint so the user can compare it with the host.
- Browsers check certificates themselves and do not show them to the page, so the web client cannot pin. The user accepts the certificate once by opening `https://<host>:<port>/`; the browser then remembers that decision.

What is still not protected:

- Before a first pairing by address, someone who controls the network could put their own certificate in between; comparing the fingerprint on the PIN screen with the host's, or pairing by QR code, rules that out.
- mDNS announcements are not authenticated; a fake host can appear in the list, but it cannot present the pinned certificate of a host the client already knows.

## Not yet specified

- Audio.
