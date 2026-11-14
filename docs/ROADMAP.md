# SpaceLink Roadmap

Status: **draft, pending review**. One milestone at a time; the next one starts only after approval.

## 0. Project scaffolding — done

Repository, host solution, Flutter client, draft docs.

Acceptance:
- `dotnet build` and `dotnet test` pass for `host/SpaceLink.sln` with no warnings
- `flutter analyze` and `flutter test` pass for `client/`
- Client builds for Windows, web, and Android
- Host and Windows client launch and show the placeholder screen

## 1. Protocol, discovery, handshake — done

Host listens on WebSocket and advertises over mDNS; Android and Windows clients find it, connect, and complete `Hello` / `HelloAck`.

Acceptance:
- [x] Message envelope and payloads specified in `PROTOCOL.md`, with round-trip codec tests in C# and Dart using shared byte fixtures
- [x] Client lists hosts found on the network and can connect by manual address
- [x] Version mismatch is rejected with a clear message on both sides
- [x] Ping/Pong latency shown on both sides

Verified on real targets:
- Windows client on the host PC: host listed by discovery, connected from the list.
- Android client on a Galaxy S10+ (Android 12) over home Wi-Fi: host listed by discovery, connected from the list; the host showed the phone at its Wi-Fi address with about 50 ms latency (weak signal, RSSI -73 dBm). This also passed through Windows Firewall from a second device.
- Manual address from a browser and from the Android app.

## 2. Mirror streaming — in progress

Capture one physical display, hardware H.264 encode, stream, decode, and render on Android and Windows clients.

Steps:
- **2a Pairing — done.** Protocol v2 (Auth, AuthResult, PairPin), PIN and host approval, per-client tokens, forgetting devices. Verified live: approval from the host window, PIN pairing with the PIN changing after use, wrong-PIN countdown and the 2-minute timeout.
- **2b Host capture and encode — done.** Desktop Duplication on the GPU that drives the display, GPU scaling and NV12 conversion, Media Foundation H.264 (hardware first, software fallback), Baseline profile, CBR, key frames on request. Verified on this PC: Intel Quick Sync and the Microsoft software encoder both produce streams that Windows' own decoder decodes frame for frame; the primary display (1920x1080) streamed at 1280x720 and about 29 fps. Not yet: the mouse pointer is not drawn into the picture.
- **2c Stream and render — host side done, clients in progress.** DisplayConfig, VideoFrame and KeyFrameRequest are specified and implemented on the host; `StreamHub` shares one capture between all viewers and lets a slow viewer skip to the next key frame. Verified end to end on this PC over loopback: a newly paired client received 720p at about 29 fps (about 3.6 Mbit/s) and Windows' decoder decoded every frame. Still to do: the Windows and Android client decoders (D18) and showing the picture.

Acceptance:
- [x] Pairing/authorization of new clients specified in `PROTOCOL.md` and enforced before any frame is sent
- [ ] 1080p at 30 fps or better on local Wi-Fi
- [ ] Measured glass-to-glass latency reported
- [ ] Stream recovers after a dropped connection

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

## 5. UI from Stitch designs — skeleton done, brought forward

Done ahead of milestones 2 to 4 on request. Designs are in `designs/stitch/`.

Acceptance:
- [x] Design system (colors, Inter + JetBrains Mono, spacing, shapes) applied to host and client
- [x] All 13 designed screens exist and are reachable; unbuilt parts are disabled and tagged "Soon", with no sample data
- [x] Turkish and English, switchable at runtime
- [ ] Each "Soon" section switched on as its feature lands (milestones 2, 3, 4, 6, pairing)
- [ ] Host and client screens match the approved designs in full (possible only once the features exist)

Checked by running: the host, the Windows client, and the web client in a browser at phone and desktop widths. Not verified: Android on a device.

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
