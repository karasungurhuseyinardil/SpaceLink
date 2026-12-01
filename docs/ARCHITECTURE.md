# SpaceLink Architecture

Status: **approved** (2026-11-14). Written during milestone 0 from the decisions taken at project start; updated in milestone 1 (D10 to D12, transport location).

## Goal

Use another device as a second screen for a Windows PC over the local network. The PC (host) captures a display, encodes it, and streams it; the other device (client) decodes, renders, and sends input back.

## Decisions

| # | Area | Decision | Reason |
|---|---|---|---|
| D1 | Host platform | Windows only | Product scope |
| D2 | Host stack | .NET 10, C# | Direct access to Windows capture and Media Foundation APIs; SDK already available |
| D3 | Host UI | WPF | Builds with the plain `dotnet` CLI; UI is a thin settings shell |
| D4 | Client stack | One Flutter app for Android, Windows, Web | Single codebase for three targets; Apple devices (iPhone, iPad, Mac) are out of scope (decision 2026-12-01) |
| D5 | Display mode | Mirror an existing display first; extended desktop later via an IddCx virtual display driver | Driver needs WDK and signing; isolated behind `IDisplayProvider` so nothing else changes when it arrives |
| D6 | Transport | WebSocket, binary frames, for both control and video | Browsers cannot open raw TCP/UDP. Kept behind `ITransport` so a UDP/WebRTC path can be added if latency requires |
| D7 | Video codec | H.264 (Annex B), hardware encode on host | Hardware decode exists on every client target, including WebCodecs |
| D8 | Discovery | mDNS (`_spacelink._tcp`) for native clients; manual address or QR code for web | Browsers cannot do mDNS |
| D9 | Protocol | Versioned; one spec in `PROTOCOL.md`, implemented independently in C# and Dart | No cross-language code generation dependency |
| D10 | Envelope | One type byte + payload per WebSocket binary message; control payloads are JSON restricted to integers, booleans and strings; Ping/Pong are 8 opaque bytes | Debuggable, no schema tooling, and both languages can emit identical bytes for shared fixtures. Video payloads will be binary |
| D11 | Host networking | WebSocket server on `TcpListener` with a hand-written HTTP upgrade; mDNS through Windows `DnsServiceRegister` | No third-party packages, no administrator rights or URL reservation |
| D12 | Client packages | `web_socket_channel` (WebSocket on all targets including web), `nsd` (mDNS through each OS's own service), `shared_preferences` (pairing tokens, added with D16), `mobile_scanner` (QR, D21). Host: `QRCoder` (D21) | Each needed for the approved targets |

| D13 | UI | Google Stitch designs in `designs/stitch/` ("Obsidian Telemetry" design system). Every designed screen exists; a part whose feature is not built was shown dimmed with a "Soon" tag and never sample data. Since QR pairing no "Soon" part remains; virtual displays were removed from the UI instead (milestone 6) | Requested: all screens as skeletons, no fake data |
| D14 | Languages | Turkish and English. Client: Flutter `gen-l10n` with ARB files. Host: one XAML resource dictionary per language, read with `DynamicResource` | Requested. Both switch at runtime; both follow the system language at start |
| D15 | Events as data | Core reports what happened as typed values (`HostActivity`, `ConnectionFailure`, `SessionEnd`), not text; the UI turns them into the user's language | Needed for D14; keeps Core free of UI strings |

| D16 | Pairing | New clients pair by entering a 6-digit PIN shown on the host, or by host-user approval; the host then issues a per-client token (stored hashed on the host, per host on the client). Protocol v2 | Approved before milestone 2: no screen content may flow to unknown devices |
| D17 | Host video (milestone 2) | DXGI Desktop Duplication for capture, Media Foundation hardware H.264 encoder, through the Vortice.Direct3D11 / Vortice.DXGI / Vortice.MediaFoundation packages in `SpaceLink.Windows` only | Approved: thin MIT-licensed wrappers, far less interop code than hand-written COM |
| D18 | Client video (milestone 2) | Platform decoders, no packages: Android MediaCodec, Windows Media Foundation, each rendering into a Flutter texture; web WebCodecs in milestone 4 | Approved: lowest latency and full control of a pushed raw stream |
| D19 | Video seam | `IScreenStreamSource` / `IScreenStream` replace the milestone 0 draft `IScreenCapturer` + `IVideoEncoder` (CPU frames between them) | Capture, scaling and colour conversion stay on the GPU that drives the display; only the NV12 picture is read back. The draft already marked the CPU frame shape as provisional |

| D20 | Input and pointer (milestone 3) | Clients send input as JSON InputEvents in picture coordinates 0–65535; `InputRouter` (Core) checks ranges and tracks what is held, `IInputInjector` (Windows: SendInput with scan codes, touch injection, synthetic pen) puts it in. Each paired device has a Control permission, on by default. The pointer is sent as its own messages and drawn by the client | Coordinates independent of resolution; physical keys follow the host's layout; nothing stays pressed when a client drops; the pointer moves without waiting for a video frame |

| D21 | QR pairing | The host's QR code is a `spacelink://pair` link with its addresses and current PIN (QRCoder on the host). Clients scan it with `mobile_scanner` (Android, browsers in a secure context) or paste the link (Windows, and as a fallback everywhere) | One step instead of typing an address and a PIN; Windows has no camera scanning in `mobile_scanner` |

| D22 | Encryption (protocol v3) | TLS only (`wss://`) with a self-signed ECDSA P-256 certificate per host, kept in the user's Windows certificate store; native clients pin its SHA-256 per host (from the pairing link, else on first trusted use) and check it before sending the token; browsers accept it once on an https page the host serves | No certificate authority exists for LAN devices; pinning gives the same protection after pairing. `crypto` and `web` packages added to the client |

| D23 | Web client delivery | SpaceLink Host serves the Flutter web build (`--no-web-resources-cdn`, copied into its output) on its TLS port; the web client decodes with WebCodecs into a canvas shown by HtmlElementView | WebCodecs and the camera need a secure context; one origin means one certificate to accept, and no internet access is needed |
| D24 | App icons | Drawn from the Stitch logo by `client/tool/make_icons.py` (Pillow) at 4096 px and scaled down: Android legacy and adaptive, web favicon/PWA/maskable, Windows `.ico`, in-app logo | The design's 240 px PNG is too small for 512–1024 px icons; a script keeps them reproducible |
| D25 | Android phone as host | The client app can share its own screen (milestone 8). The server and protocol are Dart (`client/lib/host/`: same messages, pairing, tokens and TLS as SpaceLink Host); Kotlin captures with MediaProjection into MediaCodec H.264 in a foreground service, makes the self-signed certificate, and applies input through an accessibility service (`dispatchGesture`, global Back/Home, `ACTION_SET_TEXT`) | Reuses the client's codec and fixtures, so a phone host speaks exactly the protocol every client already understands. Android lets no app inject touches into others; an accessibility service the user switches on is the only way without root |

D10 to D15 were taken during implementation and approved on 2026-11-14 together with D16 to D18. Changing any decision requires explicit approval.

## Components

```
Windows host (host/)                               Client (client/, Flutter)
┌──────────────────────────────────────┐          ┌──────────────────────────────┐
│ SpaceLink.Host.App   WPF shell       │          │ features/connection          │
│        │                             │          │ features/display             │
│ SpaceLink.Windows    capture, encode,│          │ core/      protocol, session │
│        │             mDNS            │          │ platform/  mDNS, decoder     │
│ SpaceLink.Core       interfaces,     │◄────────►│            bindings,         │
│        │             session logic,  │ WebSocket│            web/native splits │
│        │             WebSocket server│          └──────────────────────────────┘
│ SpaceLink.Protocol   wire constants, │
│                      message codec   │
└──────────────────────────────────────┘
```

Dependency direction on the host is strictly downward: `Host.App → Windows → Core → Protocol`.

### Host projects

- **SpaceLink.Protocol** (`net10.0`): protocol version, message types, message records, and `MessageCodec` (envelope and payload encoding). No platform dependency.
- **SpaceLink.Core** (`net10.0`): platform-neutral interfaces and logic.
  - Interfaces: `IScreenStreamSource` / `IScreenStream` (capture and encode as one seam, D19), `ITransport`, `ITransportConnection`, `IDiscoveryService`.
  - `Session/HostServer`: accepts connections, runs the handshake, authenticates or pairs the client, keeps sessions alive with Ping/Pong, exposes the session list and an activity feed.
  - `Session/PairingCoordinator`: the current PIN (rotation, lockout) and the clients waiting to pair.
  - `Security/JsonFileTrustStore`: host id and paired clients (token hashes) in `%AppData%\SpaceLink\trust.json`.
  - `Transport/WebSocketTransport`: the `ITransport` implementation. It lives here, not in `SpaceLink.Windows` as the milestone 0 draft showed, because it uses only portable .NET sockets; that also lets the tests run it over loopback.
- **SpaceLink.Windows** (`net10.0-windows`): the only place Win32, WinRT, or Media Foundation code may live. Implements the Core interfaces that need the OS:
  - `Discovery/DnsSdDiscoveryService` (P/Invoke to `dnsapi.dll`).
  - `Video/DxgiScreenStreamSource` and `DxgiScreenStream`: one capture thread per stream running `DesktopDuplicator` (DXGI Desktop Duplication) → `Nv12Converter` (D3D11 video processor: scale + BGRA→NV12 on the GPU, then read back 1.5 bytes per pixel) → `H264Encoder` (Media Foundation transform, hardware first; includes a minimal `ICodecAPI` interop for key frames and rate control).
- **SpaceLink.Windows.Tests** (`net10.0-windows`): integration tests on the real GPU: encoder output decoded by Windows' H.264 decoder, key frames on request, and a live capture of the primary display. They need an interactive desktop session.
- **SpaceLink.Host.App** (`net10.0-windows`): WPF application; composes the above.
  - `HostState`: view model. Owns the `HostServer`, exposes status, client rows and the activity feed, and marshals server events to the UI thread.
  - `MainWindow`: shell (sidebar navigation, top telemetry bar). `Pages/`: Overview, My Displays, Devices, Connections, Settings.
  - `Theme/Theme.xaml`: design tokens and control styles. `Strings/Strings.<lang>.xaml` + `Loc`: UI text.
  - `Assets/`: Inter and JetBrains Mono (SIL OFL) and the logo. Icons use the Windows icon font (Segoe Fluent Icons), not the designs' Material Symbols.
  - Start options for testing: `--lang tr|en`, `--page overview|displays|devices|connections|settings`.
- **SpaceLink.Core.Tests**: xUnit tests for Protocol and Core, including `HostServer` over real loopback WebSockets.

### Client layout

- `lib/core/`: pure Dart, no Flutter imports, platform-neutral.
  - `protocol/`: messages and `MessageCodec`.
  - `session/host_connection.dart`: WebSocket session (handshake, authentication, pairing prompt, Ping/Pong, latency).
  - `session/credentials.dart`: `CredentialStore` (client id, tokens per host). The persistent implementation, on `shared_preferences`, is `lib/platform/prefs_credential_store.dart`.
  - `discovery/host_discovery.dart`: the `HostDiscovery` interface and address parsing.
- `lib/ui/`: design system. `sl_theme.dart` (tokens, `ThemeData`), `sl_widgets.dart` (card, badge, "Soon" badge, `Unavailable` wrapper, …).
- `lib/l10n/`: `app_en.arb` (template) and `app_tr.arb`; `flutter gen-l10n` writes `app_localizations*.dart` next to them.
- `lib/features/shell/`: `AppShell` picks the tabbed home, the connection progress screen or the connected screen from the controller's state.
- `lib/features/connection/`: `ConnectionController` (state), `DiscoverScreen` (narrow and wide layouts), `ConnectionProgressScreen`.
- `lib/features/display/`: `ConnectedScreen` (status HUD, the decoded picture in a `Texture`, live FPS; input arrives in milestone 3).
- `lib/core/video/video_decoder.dart`: the `VideoDecoder` seam. `lib/platform/channel_video_decoder.dart` talks to the native decoders over the `spacelink/video` method channel:
  - Windows: `windows/runner/video_decoder_plugin.cpp` (Media Foundation H.264 decoder on its own thread, NV12 → RGBA, Flutter pixel-buffer texture).
  - Android: `android/app/src/main/kotlin/.../VideoDecoderPlugin.kt` (MediaCodec in asynchronous mode rendering into a Flutter `SurfaceProducer`).
  - Web: none yet (milestone 4, WebCodecs).
- `lib/features/pairing/`, `lib/features/settings/`: pairing skeleton; settings (language is live).
- `lib/platform/`: the only place platform-specific code may live. `platform_services.dart` selects the native (`nsd`, `dart:io`) or web implementation at compile time.
- `tool/probe.dart`: command-line check that runs the client's connection code against a live host.

`protocol-fixtures/messages.json` at the repository root holds the canonical bytes both test suites read.

## Data flow

Steps 1, 2 and 5 are implemented. Steps 3 and 4 come with milestones 2 and 3.

1. Client finds host (mDNS or manual address) and opens a WebSocket.
2. `Hello` / `HelloAck` exchange protocol version and client display capabilities.
3. Host sends `DisplayConfig`, then a stream of `VideoFrame` messages: `IScreenCapturer → IVideoEncoder → ITransportConnection`.
4. Client decodes and renders; sends `InputEvent` messages back; host injects them.
5. `Ping` / `Pong` measure latency; `Goodbye` ends the session.

## Platform isolation rules

1. `SpaceLink.Core` and `SpaceLink.Protocol` never reference Windows-specific assemblies. A test enforces this.
2. On the client, nothing outside `lib/platform/` imports `dart:io`, `dart:html`/`package:web`, plugins, or method channels. (`tool/` and `test/` are exempt.)
3. `Core` contains interfaces and real logic only. No stand-in implementations of capture, encoding, or transport.

## UI

The UI follows the Google Stitch designs in `designs/stitch/`; `designs/README.md` maps each design to its screen and lists where designs and product differ.

Rules:

1. Colors, type, spacing and shapes come from the design tokens (`lib/ui/sl_theme.dart`, `Theme/Theme.xaml`), never from literals in a screen.
2. A screen shows only real data. Where the design shows a feature that is not built, the layout is kept, dimmed and inert, with a "Soon" tag. Sample values from the designs (versions, ports, device names, latency figures) are never copied.
3. When a feature is built, its section is switched on in place; the layout is already there.
4. Every user-visible string exists in Turkish and English.

Which parts are live today:

| Screen | Live | Shown as "Soon" |
|---|---|---|
| Client: Discover | Host list, manual address, scan status | USB link, QR card (opens the pairing skeleton), capability checks, recent hosts |
| Client: Connecting / errors | Progress, cancel, every failure with retry | Encryption and video steps, network diagnosis |
| Client: Connected | Host name, latency, disconnect | Video, FPS, input controls |
| Client: Pairing | Link to manual address | QR scanner, PIN |
| Client: Settings | Language, device name, versions | Quality, input, USB guide |
| Client: History, Performance | | Whole tab |
| Host: Overview | Server status, addresses, device count, average latency, device list with disconnect, activity | Virtual displays, encoder, layout |
| Host: Devices | Connected devices, details, disconnect | Frame rate, bitrate, permissions, assignment, trust, forget |
| Host: Connections | Host name, IP, port, discovery state, copy address | QR, PIN, request approval |
| Host: My Displays | | Whole page |
| Host: Settings | Language, port, protocol, discovery state, version | Autostart, tray, driver, firewall diagnosis, updates, all stream settings |

## Open points

- Pairing by typed address trusts the host's certificate on first use; QR pairing checks it. See "Security" in `PROTOCOL.md`.
- In a browser the camera is only available on https or localhost; the web client served over plain http on the LAN pairs by pasting the link instead.
- The host UI has no automated tests (its project targets Windows and is not referenced by the test project). It was checked by running it.
- Building the client on Windows needs Windows Developer Mode switched on (Flutter plugins use symlinks).
- Android needs `CHANGE_WIFI_MULTICAST_STATE` for discovery; without it the `nsd` plugin refuses to browse. Found on a real device.
- The host needs an inbound Windows Firewall allowance for its port; Windows asks on first run.
- The encoder reads NV12 back from the GPU (about 3 MB per 1080p frame). Feeding textures to the encoder through a DXGI device manager would remove that copy if it ever limits frame rate.
- Input into programs running as administrator, and on the lock screen or UAC prompt, is blocked by Windows unless the host runs elevated.
- Input was checked end to end with automated tests (protocol, router, host server with a recording injector, and the real injector moving the pointer to an exact pixel). Driving the host from the Windows client on the same PC cannot be tried by hand (the pointer would feed back into itself); touch and trackpad mode were checked from a phone; the on-screen keyboard and pen still need a device test.
- The Windows client converts NV12 to RGBA on the CPU (BT.709 limited range); fine at 1080p30, a GPU path would be needed for higher rates.
- On Android, the decoder does not yet handle the app going to the background and back (the texture surface is recreated); reconnecting restores the picture.
- Phone host (D25): touches are played back as one gesture once every finger is up, so a drag shows its effect when the finger lifts; there is no mouse pointer, no screenshots (answered with an empty picture), and the host lives in the app's Flutter engine, so Android closing the app (swiping it from recents, memory pressure) stops sharing.
- The host setup (`host/tools/build-installer.ps1`) is not code-signed: Windows SmartScreen shows "unknown publisher" on other PCs until it is signed with a code-signing certificate. The virtual display driver it carries is already signed by its own project.
