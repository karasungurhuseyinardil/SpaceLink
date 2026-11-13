# SpaceLink

Use another device as a second screen for a Windows PC.

Current state: **milestone 1**. The host advertises itself on the network; clients find it or connect by address, complete the protocol handshake, and both sides show latency. Nothing is captured or streamed yet.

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

Host:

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

Check a running host from the command line (uses the client's own connection code):

```
cd client
dart run tool/probe.dart 192.168.1.20               # prints host name and latency
dart run tool/probe.dart 192.168.1.20 --version 2   # shows the version-mismatch rejection
```

The host listens on TCP port 47800. Allow it through Windows Firewall when asked, or other devices cannot connect.
