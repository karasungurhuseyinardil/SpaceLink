# SpaceLink

Use another device as a second screen for a Windows PC.

Current state: **milestone 3**. The host advertises itself; clients find it or connect by address. A new device pairs once (PIN shown on the host, or approval on the host). After that the host streams its primary display as H.264 and the Windows client shows it live; the Android client is built but not yet tried on a device. Clients can also control the host (milestone 3): touch, trackpad mode, mouse, pen and keyboard, with a Control switch per paired device on the host, and the host's mouse pointer is drawn on the client. New devices pair in one step by scanning the QR code in SpaceLink Host. All traffic is encrypted with TLS; clients pin the host's certificate.

The UI follows the Google Stitch designs in `designs/stitch/`, in Turkish and English. Every designed screen is present; parts whose feature is not built are dimmed and tagged "Soon".

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): components and decisions
- [docs/ROADMAP.md](docs/ROADMAP.md): milestones and acceptance criteria
- [docs/PROTOCOL.md](docs/PROTOCOL.md): wire protocol

## Layout

| Path | What |
|---|---|
| `host/` | Windows host, .NET 10 (WPF shell, core, protocol, tests) |
| `client/` | Flutter client for Android, Windows, iOS, Web |
| `protocol-fixtures/` | Canonical protocol bytes read by host and client tests |
| `designs/` | Google Stitch UI exports and design system |
| `docs/` | Architecture, roadmap, protocol |

## Requirements

- .NET SDK 10
- Flutter 3.44 or newer
- Visual Studio with "Desktop development with C++" (Flutter Windows client)
- Windows Developer Mode on (`start ms-settings:developers`): Flutter plugins need symlinks
- Android SDK (Android client)
- A Mac with Xcode (iOS client only)

## Build and test

Host (build the web client first if the host should serve it; see below):

```
cd host
dotnet build SpaceLink.sln
dotnet test SpaceLink.sln
dotnet run --project src/SpaceLink.Host.App
```

Client:

```
cd client
flutter analyze
flutter test
flutter run -d windows        # or: -d chrome, -d <android device>
```

Web client, served by SpaceLink Host at `https://<computer>:47800/` (the browser asks once to accept the host's certificate; WebCodecs and the camera need https):

```
cd client
flutter build web --no-web-resources-cdn   # then build the host: it copies client/build/web into its output
```

App icons are drawn by `client/tool/make_icons.py` (Python with Pillow) for Android, iOS, web and Windows.

Check a running host from the command line (uses the client's own connection code):

```
cd client
dart run tool/probe.dart 192.168.1.20               # waits for approval on the host, then prints latency
dart run tool/probe.dart 192.168.1.20 --pin 123456  # pairs with the PIN shown on the host
dart run tool/probe.dart 192.168.1.20 --version 4   # shows the version-mismatch rejection
```

The host listens on TCP port 47800. Allow it through Windows Firewall when asked, or other devices cannot connect.
