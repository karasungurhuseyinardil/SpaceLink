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
- **2a Pairing — done.** Protocol v2 (Auth, AuthResult, PairPin), PIN and host approval, per-client tokens, forgetting devices. "Ask before every connection" (on by default) makes paired devices wait for the host user's accept or reject too (`approval_required`); the client shows a waiting view without PIN boxes. Verified live: approval from the host window, PIN pairing with the PIN changing after use, wrong-PIN countdown and the 2-minute timeout.
- **2b Host capture and encode — done.** Desktop Duplication on the GPU that drives the display, GPU scaling and NV12 conversion, Media Foundation H.264 (hardware first, software fallback), Baseline profile, CBR, key frames on request. Verified on this PC: Intel Quick Sync and the Microsoft software encoder both produce streams that Windows' own decoder decodes frame for frame; the primary display (1920x1080) streamed at 1280x720 and about 29 fps. Not yet: the mouse pointer is not drawn into the picture.
- **2c Stream and render — done.** DisplayConfig, VideoFrame and KeyFrameRequest on both sides; `StreamHub` shares one capture between all viewers and lets a slow viewer skip to the next key frame. Clients decode natively (D18): Media Foundation into a pixel-buffer texture on Windows, MediaCodec into a surface texture on Android. Verified: an end-to-end test over loopback (720p, about 29 fps, every frame decodable), and the Windows client showing the host's screen live at 1080p, about 24 fps while the screen changed, about 10 Mbit/s. On a Galaxy S10+ (Android 12) over Wi-Fi: paired by PIN over TLS, MediaCodec showed the host's screen live with its pointer, about 18 fps while the screen changed, 10–35 ms round trip.

Acceptance:
- [x] Pairing/authorization of new clients specified in `PROTOCOL.md` and enforced before any frame is sent
- [ ] 1080p at 30 fps or better on local Wi-Fi — not met on the test network: the Galaxy S10+ on 2.4 GHz Wi-Fi gets about 7.6 Mbit/s of TCP throughput and showed 7–11 fps at 1080p. Congestion control (per-viewer queue, bitrate down 30% when a viewer backs up, up 15% after calm, floor 1 Mbit/s) keeps the picture moving instead of stalling; 5 GHz Wi-Fi or a lower resolution is needed for 30 fps there
- [x] Measured glass-to-glass latency reported — `host/tools/LatencyProbe` flashes a marker on the host and times it on the client's picture: median 55.5 ms at 720p60 over loopback (capture, encode, send, decode, present). `SPACELINK_TRACE=1` writes per-second stream stats for Wi-Fi checks
- [x] Stream recovers after a dropped connection — the decoder recovers from lost or bad frames with key-frame requests; a dropped session (network lost, host closed or restarted) is reconnected for up to five minutes, waiting 1, 2, 4, 8, then 15 s between attempts; checked on the phone by restarting SpaceLink Host. Not when the host sent the device away, asks to pair again, or presents another certificate. Can be turned off in Settings.

## 3. Input back-channel — done, needs a device test

Touch, mouse, pen and keyboard from the client injected on the host (D20), with a Control permission per paired device, and the host's mouse pointer drawn on the client.

- Host: `InputRouter` validates and tracks held input and releases it when a session ends or permission is taken away; `WindowsInputInjector` uses SendInput (absolute mouse in real pixels on the streamed display, wheel, scan-code keys, Unicode text), touch injection (ten contacts) and a synthetic pen (pressure, barrel, eraser). Desktop Duplication's pointer shape and position are sent to clients.
- Screenshots: the dock's camera button asks the host for a full-resolution PNG (ScreenshotRequest/Screenshot), saved to Pictures/SpaceLink on Android (gallery) and Windows, downloaded in browsers.
- Client: direct touch or trackpad mode (tap, two-finger right click and scroll, tap-and-drag), mouse with buttons and wheel, pen with pressure, hardware keys by physical position, an on-screen keyboard bar (Ctrl, Alt, Win, Esc, Tab, arrows, Delete, Enter) for phones; "view only" when not allowed.

Acceptance:
- [x] Touch maps to correct screen coordinates at any client aspect ratio — picture coordinates follow the fitted or filled picture; tested for both fits
- [x] Mouse buttons, scroll, and keyboard text entry work — tested through the protocol and router; the injector moves the real pointer to the exact pixel on this PC
- [x] Tried on a phone (Galaxy S10+, Android 12, over wireless adb): a direct touch on the host's window clicked it (found and fixed: Windows refuses injected touch flagged as primary, error 87); trackpad mode moved the host's pointer
- [x] On-screen keyboard and QR scanning with the camera, tried by the user on the Galaxy S10+ (2026-11-21; a chat message was typed with the on-screen keyboard). Not tried: pen (the S10+ has none)

## 4. Web client — done

Flutter web build decodes with WebCodecs and connects by manual address or QR code. SpaceLink Host serves the web client itself over https on its port, so the page is a secure context (WebCodecs and the camera need one), the browser accepts one certificate, and the host that served the page is listed automatically.

Acceptance:
- [x] Works in current Chrome and Edge — checked in Chromium: served by the host, paired by PIN, showed the host's screen live with its pointer (about 15 fps in headless Chromium with software decoding)
- [x] Unsupported browsers get a clear message — without WebCodecs (or over plain http) the connected screen says how to open the page from the host
- [x] Tried in a browser on a phone or tablet: Samsung Internet on the Galaxy S10+, landscape (the user, 2026-11-21); the side dock was fixed to fit its short window

## 5. UI from Stitch designs — skeleton done, brought forward

Done ahead of milestones 2 to 4 on request. Designs are in `designs/stitch/`.

Acceptance:
- [x] Design system (colors, Inter + JetBrains Mono, spacing, shapes) applied to host and client
- [x] All 13 designed screens exist and are reachable; unbuilt parts are disabled and tagged "Soon", with no sample data
- [x] Turkish and English, switchable at runtime
- [x] Each "Soon" section switched on as its feature lands; no "Soon" is left in either app. Done: every host page; on the client the USB guide (USB tethering and `adb reverse`), History (recent computers, one-tap reconnect), Performance (latency, frame rate and bitrate over the last minute, session totals; also from the connected screen), network diagnosis (same network, name, TCP port, WebSocket answer; web: WebSocket only), picture fit/fill, keep screen on (Android, Windows), orientation lock (Android), real client capabilities, and a saved language. QR pairing (scan on Android and secure-context browsers; paste the link anywhere) and input are done too. Encryption (TLS, protocol v3) and web video are done too. Virtual displays were removed from the UI by decision (milestone 6).
- [ ] Host and client screens match the approved designs in full (possible only once the features exist)

Checked by running: the host, the Windows client, and the web client in a browser at phone and desktop widths; the client's Performance view and History against a live host. On the Galaxy S10+: keep screen on (FLAG_KEEP_SCREEN_ON set while connected), orientation lock, full screen while connected, and the side dock in landscape. Not tried: USB tethering.

## 6. Extended desktop — done

The client can be a monitor of its own, chosen on the host's Displays page as in Windows' Project menu (Win+P): Duplicate (the chosen PC display), Extend, or Second screen only. Instead of writing and test-signing an own IddCx driver (decision on 2026-11-21), SpaceLink Host installs the open-source Virtual Display Driver (VirtualDrivers/Virtual-Display-Driver 25.7.23, MIT, signed by SignPath Foundation) with one UAC prompt; downloads are checked against pinned SHA-256. The monitor offers phone and tablet shapes in both orientations; while a client is connected it is attached at the shape nearest to the client's screen, follows the client's rotation (ClientDisplay, 18), and is detached when the last client leaves.

Acceptance:
- [x] Windows shows the client as an additional display — checked on this PC (Intel Iris Xe and RTX 4050 laptop) with the web client: a 450×900 browser got a 720×1440 monitor to the right of the panel, showing the desktop live; turning the browser to 900×450 changed it to 1440×720; it went away when the browser disconnected
- [x] Mirror mode still works without the driver installed
- [x] Extend tried from a phone: on the Galaxy S10+ the monitor came up at 2160×1080 held sideways and turned to 1080×2160 and back as the phone was rotated; taps on the picture kept it showing (the black-after-tap bug is gone)
- [x] Second screen only tried from a phone (by the user on 2026-11-21: the panel went off while the phone was the only screen and came back after)

Each device gets a virtual monitor of its own (the driver offers four, first come first served) with a stream of its own; devices beyond four, and all in Duplicate, share the host's stream. A mode change moves connected devices between streams on the same connection. Checked with two probes (`client/tool/probe.dart --screen`): a 1080×2400 and a 2560×1600 monitor came up side by side, and switching to Duplicate moved both to the panel. The driver package and its device tool ship with the host (`host/third-party/virtual-display`), so installing needs no internet; an older one-monitor install offers Update Driver.

Found on the way: the host must be per-monitor DPI aware (a 100% virtual monitor beside a 125% panel was seen scaled), and Windows puts a new monitor in Duplicate; SpaceLink switches it to Extend before sizing it.

## 7. Packaging, release — in progress

Apple devices (iPhone, iPad, Mac) were dropped on 2026-12-01: no iOS build, the `client/ios` folder is gone.

Acceptance:
- [x] Host setup file for other PCs, including the virtual display driver and the web client — `host/tools/build-installer.ps1` (Inno Setup 6, per user, no administrator rights). Checked on this PC: silent install, the host started and served the web client, "Start with Windows" wrote the Run entry, uninstall removed the files and the Apps entry and kept the settings, reinstall worked
- [x] Small setup (about 9 MB, 2026-12-03): the host is framework-dependent and setup installs the .NET Desktop Runtime 10 from Microsoft only when it is missing; `-Offline` still builds the self-contained one (about 56 MB). Checked on this PC: with .NET present nothing is downloaded, files of an older self-contained install are removed, the host starts
- [x] Android release APK signed with a release key kept outside Git (`client/android/key.properties`); arm64 APK about 26 MB
- [x] Download website and admin panel (`backend/`, `supabase/`, `web/`, `render.yaml`): checked locally end to end (2026-12-03): the Windows setup and the APK were uploaded and published from the panel, the site listed both with size and SHA-256, downloading through the API gave files with matching SHA-256, and the panel counted both downloads
- [x] Website deployed (2026-12-03): https://spacelink-site-xrpq.onrender.com, API https://spacelink-api-vx6k.onrender.com (Render, Frankfurt), Supabase project "SpaceLink" (eu-central-1, separate from MockGps). Version 0.1.0 of the Windows setup and the Android APK published from the admin panel; downloading both through the live API gave files with matching SHA-256
- [ ] Code-signed setup file and client packages — needs a code-signing certificate; unsigned, SmartScreen warns "unknown publisher"

## 8. Android phone as host — done, needs a two-phone test

A phone shares its own screen from the SpaceLink app ("Share this phone" on the Discover tab), so another phone, a tablet, a browser or the Windows client can view and control it. Same protocol, pairing and TLS as SpaceLink Host (D25).

- Dart host (`client/lib/host/`): Hello/Auth, PIN pairing (5 tries, lockout, new PIN after use), approval and "ask before every connection", tokens stored as SHA-256, ping, key frames for new viewers, forgetting a device ends its sessions; mDNS advertising, so phones show up in other devices' lists.
- Android (`ScreenCaptureService`, `ScreenSharePlugin`, `ControlService`, `HostCertificate`): MediaProjection in a foreground service with a notification, H.264 Baseline at up to 1280 px on the long side, 30 fps, 6 Mbit/s, the last picture repeated every 250 ms when the screen is still; rotation rebuilds the encoder and resizes the same virtual display (Android 14 allows one per projection).
- Control: an accessibility service the user switches on (the share screen links to the setting). Touch and pen as gestures (taps, long presses, swipes, pinches), the left mouse button as a finger, the wheel as a swipe, right click and Escape as Back, the Windows key as Home, typing into the focused field.

Acceptance:
- [x] Protocol tested against the real client connection code (`client/test/phone_host_test.dart`): PIN pairing, a wrong PIN, approval instead of a PIN, a paired device rejected when asked, forgetting ends the session, view-only, version mismatch, first frame a key frame
- [x] Shares on Android 14 (emulator, Pixel 7 profile): `client/tool/probe.dart` paired over TLS through adb port forwarding with the PIN and with approval on the phone; the certificate matched the one shown; 576×1280 H.264 decoded without errors by ffmpeg and showed the phone's screen; turning the phone sideways changed the stream to 1280×576; the host kept answering with the app in the background
- [x] A tap sent from the probe pressed a button on the phone (accessibility service)
- [ ] Tried phone to phone over Wi-Fi with two real phones

