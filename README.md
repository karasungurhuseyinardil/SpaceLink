# SpaceLink

Use another device as a second screen for a Windows PC.

Current state: **milestone 0 (scaffolding)**. Projects build and show a placeholder screen. Nothing is captured or streamed yet.

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): components and decisions
- [docs/ROADMAP.md](docs/ROADMAP.md): milestones and acceptance criteria
- [docs/PROTOCOL.md](docs/PROTOCOL.md): wire protocol

## Layout

| Path | What |
|---|---|
| `host/` | Windows host, .NET 10 (WPF shell, core, protocol, tests) |
| `client/` | Flutter client for Android, Windows, iOS, Web |
| `designs/` | Google Stitch UI exports (none yet) |
| `docs/` | Architecture, roadmap, protocol |

## Requirements

- .NET SDK 10
- Flutter 3.44 or newer
- Visual Studio with "Desktop development with C++" (Flutter Windows client)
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
