# SpaceLink Architecture

Status: **draft, pending review** before milestone 1. Written during milestone 0 from the decisions taken at project start.

## Goal

Use another device as a second screen for a Windows PC over the local network. The PC (host) captures a display, encodes it, and streams it; the other device (client) decodes, renders, and sends input back.

## Decisions

| # | Area | Decision | Reason |
|---|---|---|---|
| D1 | Host platform | Windows only | Product scope |
| D2 | Host stack | .NET 10, C# | Direct access to Windows capture and Media Foundation APIs; SDK already available |
| D3 | Host UI | WPF | Builds with the plain `dotnet` CLI; UI is a thin settings shell |
| D4 | Client stack | One Flutter app for Android, Windows, iOS/iPadOS, Web | Single codebase for four targets |
| D5 | Display mode | Mirror an existing display first; extended desktop later via an IddCx virtual display driver | Driver needs WDK and signing; isolated behind `IDisplayProvider` so nothing else changes when it arrives |
| D6 | Transport | WebSocket, binary frames, for both control and video | Browsers cannot open raw TCP/UDP. Kept behind `ITransport` so a UDP/WebRTC path can be added if latency requires |
| D7 | Video codec | H.264 (Annex B), hardware encode on host | Hardware decode exists on every client target, including WebCodecs |
| D8 | Discovery | mDNS (`_spacelink._tcp`) for native clients; manual address or QR code for web | Browsers cannot do mDNS |
| D9 | Protocol | Versioned; one spec in `PROTOCOL.md`, implemented independently in C# and Dart | No cross-language code generation dependency |

Changing any of these requires explicit approval.

## Components

```
Windows host (host/)                               Client (client/, Flutter)
┌──────────────────────────────────────┐          ┌──────────────────────────────┐
│ SpaceLink.Host.App   WPF shell       │          │ features/connection          │
│        │                             │          │ features/display             │
│ SpaceLink.Windows    capture, encode,│          │ core/      protocol, session │
│        │             transport, mDNS │◄────────►│ platform/  decoder bindings, │
│ SpaceLink.Core       interfaces,     │ WebSocket│            web/native splits │
│        │             session logic   │          └──────────────────────────────┘
│ SpaceLink.Protocol   wire constants, │
│                      message codec   │
└──────────────────────────────────────┘
```

Dependency direction on the host is strictly downward: `Host.App → Windows → Core → Protocol`.

### Host projects

- **SpaceLink.Protocol** (`net10.0`): protocol version, message types, and (from milestone 1) message encoding. No platform dependency.
- **SpaceLink.Core** (`net10.0`): platform-neutral interfaces and session logic. Interfaces: `IDisplayProvider`, `IScreenCapturer`, `IVideoEncoder`, `ITransport`, `ITransportConnection`, `IDiscoveryService`.
- **SpaceLink.Windows** (`net10.0-windows`): the only place Win32, WinRT, or Media Foundation code may live. Implements the Core interfaces.
- **SpaceLink.Host.App** (`net10.0-windows`): WPF application; composes the above.
- **SpaceLink.Core.Tests**: xUnit tests for Protocol and Core.

### Client layout

- `lib/core/`: protocol constants and codec, session state. Platform-neutral.
- `lib/features/connection/`: discovery and connect UI.
- `lib/features/display/`: video surface and input capture.
- `lib/platform/`: the only place platform-specific code (method channels, web/native conditional imports) may live.

## Data flow (target, from milestone 2)

1. Client finds host (mDNS or manual address) and opens a WebSocket.
2. `Hello` / `HelloAck` exchange protocol version and client display capabilities.
3. Host sends `DisplayConfig`, then a stream of `VideoFrame` messages: `IScreenCapturer → IVideoEncoder → ITransportConnection`.
4. Client decodes and renders; sends `InputEvent` messages back; host injects them.
5. `Ping` / `Pong` measure latency; `Goodbye` ends the session.

## Platform isolation rules

1. `SpaceLink.Core` and `SpaceLink.Protocol` never reference Windows-specific assemblies. A test enforces this.
2. On the client, nothing outside `lib/platform/` imports `dart:io`, `dart:html`/`package:web`, or method channels.
3. `Core` contains interfaces and real logic only. No stand-in implementations of capture, encoding, or transport.

## UI

Final UI comes from Google Stitch designs, which do not exist yet. Exports go in `designs/`. Until they are approved, host and client show a placeholder screen only.

## Open points

- The `CapturedFrame` shape (CPU BGRA buffer) is provisional. Milestone 2 will likely need a GPU texture path to avoid a readback; the interface may change then.
- iOS builds need a Mac. The `client/ios` folder is generated but unverified.
- Release distribution of the milestone 6 driver needs an EV code-signing certificate.
