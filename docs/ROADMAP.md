# SpaceLink Roadmap

Status: **draft, pending review**. One milestone at a time; the next one starts only after approval.

## 0. Project scaffolding — done

Repository, host solution, Flutter client, draft docs.

Acceptance:
- `dotnet build` and `dotnet test` pass for `host/SpaceLink.sln` with no warnings
- `flutter analyze` and `flutter test` pass for `client/`
- Client builds for Windows, web, and Android
- Host and Windows client launch and show the placeholder screen

## 1. Protocol, discovery, handshake

Host listens on WebSocket and advertises over mDNS; Android and Windows clients find it, connect, and complete `Hello` / `HelloAck`.

Acceptance:
- Message envelope and payloads specified in `PROTOCOL.md`, with round-trip codec tests in C# and Dart using shared byte fixtures
- Client lists hosts found on the network and can connect by manual address
- Version mismatch is rejected with a clear message on both sides
- Ping/Pong latency shown on both sides

## 2. Mirror streaming

Capture one physical display, hardware H.264 encode, stream, decode, and render on Android and Windows clients.

Acceptance:
- 1080p at 30 fps or better on local Wi-Fi
- Measured glass-to-glass latency reported
- Stream recovers after a dropped connection

## 3. Input back-channel

Touch, mouse, and keyboard from client injected on host.

Acceptance:
- Touch maps to correct screen coordinates at any client aspect ratio
- Mouse buttons, scroll, and keyboard text entry work

## 4. Web client

Flutter web build decodes with WebCodecs and connects by manual address or QR code.

Acceptance:
- Works in current Chrome and Edge
- Unsupported browsers get a clear message

## 5. UI from Stitch designs

Blocked until Stitch designs are approved and exported into `designs/`.

Acceptance:
- Host and client screens match the approved designs

## 6. Extended desktop

IddCx virtual display driver so the client is a true extra monitor. Needs the Windows Driver Kit and test-signing mode on the development PC.

Acceptance:
- Windows shows the client as an additional display and it can be arranged in Display Settings
- Mirror mode still works without the driver installed

## 7. iOS, packaging, release

Needs a Mac for the iOS build and an EV certificate for driver release signing.

Acceptance:
- iOS/iPadOS build runs on a device
- Host installer (including driver) and signed client packages
