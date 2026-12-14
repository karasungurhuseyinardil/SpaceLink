# SpaceLink

Use another device as a second screen for a Windows PC, or view and control an Android phone from another device.

Current state: milestones 1 to 6 and 8 work and were tried on a Galaxy S10+, the Windows client and Chromium; a setup file for other PCs is built by `host/tools/build-installer.ps1` (milestone 7, see the roadmap). Apple devices (iPhone, iPad, Mac) are not supported.

- **Pairing and security.** A new device pairs once with the PIN shown on the host, its QR code, or approval on the host; by default the host also asks before every later connection. All traffic is TLS; clients pin the host's certificate.
- **Picture.** The host streams a display as H.264 (hardware encoder first); Android (MediaCodec), Windows (Media Foundation) and browsers (WebCodecs) decode it. Bitrate adapts when a viewer falls behind; dropped connections reconnect by themselves.
- **Display modes** (as Windows' Win+P): Duplicate a display, or with the open-source Virtual Display Driver installed from the host, Extend the desktop onto the device or make it the Second screen only. The virtual monitor takes the device's shape and turns with it.
- **A phone as host.** "Share this phone" in the Android app lets another phone, a tablet, a browser or the Windows client view this phone and, with SpaceLink's accessibility service switched on, control it by touch (milestone 8).
- **Control.** Touch, trackpad mode, mouse, pen and keyboard (with an on-screen key bar), switched per device on the host; the host's pointer is drawn on the client. Screenshots save the host's screen on the device.

The UI follows the Google Stitch designs in `designs/stitch/`, in Turkish and English.

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): components and decisions
- [docs/ROADMAP.md](docs/ROADMAP.md): milestones and acceptance criteria
- [docs/PROTOCOL.md](docs/PROTOCOL.md): wire protocol

## Layout

| Path | What |
|---|---|
| `host/` | Windows host, .NET 10 (WPF shell, core, protocol, tests) |
| `client/` | Flutter client for Android, Windows, Web |
| `protocol-fixtures/` | Canonical protocol bytes read by host and client tests |
| `designs/` | Google Stitch UI exports and design system |
| `docs/` | Architecture, roadmap, protocol |
| `backend/`, `supabase/`, `web/` | Download website and admin panel (see below) |

## Requirements

- .NET SDK 10
- Flutter 3.44 or newer
- Visual Studio with "Desktop development with C++" (Flutter Windows client)
- Windows Developer Mode on (`start ms-settings:developers`): Flutter plugins need symlinks
- Android SDK (Android client)
- Inno Setup 6 (setup file only: `winget install JRSoftware.InnoSetup`)

## Install SpaceLink Host

```
powershell -ExecutionPolicy Bypass -File host\tools\install-host.ps1
```

Builds a Release host into `%LOCALAPPDATA%\Programs\SpaceLink Host` with desktop and Start menu shortcuts and starts it; run it again to update. Settings, paired devices and the certificate live outside that folder and are kept. Only one SpaceLink Host runs at a time; opening it again brings the running one to the front. Build the web client first (below) so the host can serve it.

## Setup file for other PCs

```
powershell -ExecutionPolicy Bypass -File host\tools\build-installer.ps1 [-Offline]
```

Builds the web client, a Release host and `host\dist\SpaceLinkHost-Setup-<version>.exe` (about 9 MB, Turkish and English). The host is framework-dependent: when the PC lacks the .NET Desktop Runtime 10, setup downloads it from Microsoft and installs it (Windows asks for administrator approval once). `-Offline` builds `SpaceLinkHost-Setup-<version>-offline.exe` instead (about 56 MB, self-contained, nothing to download).

Setup installs per user without administrator rights into the same folder as `install-host.ps1`, adds Start menu and optional desktop shortcuts, can turn on "Start with Windows", and registers an uninstaller in Settings > Apps; settings and paired devices survive updates and uninstalling. The file is not code-signed, so Windows SmartScreen says "unknown publisher" on other PCs ("More info" > "Run anyway") until it is signed with a code-signing certificate.

## Android release APK

```
cd client
flutter build apk --release --split-per-abi --target-platform android-arm64
```

Gives `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` (about 26 MB; the universal APK is about 70 MB, over the 50 MB file limit of Supabase's free plan). Release builds are signed with the key named in `client/android/key.properties` (not in Git):

```
storeFile=C:/Users/<you>/.android/spacelink-release.jks
storePassword=...
keyPassword=...
keyAlias=spacelink
```

Without that file they fall back to the debug key, which is fine locally but not for publishing. Keep a backup of the keystore and its password: Android installs an update only when it is signed with the same key as the installed app.

## Website and admin panel

Live at https://spacelink-site-xrpq.onrender.com (API: https://spacelink-api-vx6k.onrender.com; on Render's free plan the API sleeps when idle, so the first request after a while takes up to a minute). A download site for the Windows setup and the Android APK, with an admin panel to publish releases, write announcements and read download counts. Same stack as MockGps, but its own Supabase project and ports, so the two never share a database or containers.

| Path | What |
|---|---|
| `backend/` | ASP.NET Core API, .NET 10 (`/api/v1/public/*` for the site, `/api/v1/admin/*` for the panel) |
| `supabase/` | Database migrations, row-level security, pgTAP tests, local Supabase config (project `spacelink`) |
| `web/apps/site` | Public website, React Router 7, prerendered, Turkish and English |
| `web/apps/admin` | Admin panel, Vite + React, run on your own computer only |
| `render.yaml` | Render blueprint: the API (Docker) and the site (static) |

Local run (Docker Desktop and Node 22 needed):

```
npx supabase start                                        # in the repo root; Studio at http://127.0.0.1:55323
powershell -ExecutionPolicy Bypass -File backend\run-local.ps1   # API on http://localhost:5090 (Swagger at /swagger)
cd web
npm install
npm run dev:site                                          # http://localhost:5175
npm run dev:admin                                         # http://localhost:5176
```

Copy `web/apps/admin/.env.example` to `.env.local` and fill in the publishable key from `npx supabase status`. Admin accounts: add a user in Supabase Studio (Authentication > Add user), then run `supabase/scripts/grant_superadmin.sql` with their email. Sign-ups are off.

Publishing a release: in the panel, Releases > New release, pick the platform, enter the version, choose the file (the `.exe` setup or the `.apk`), switch on Publish and save. The file goes to the `releases` storage bucket with its size and SHA-256; it is saved as a draft and published only after the upload succeeds. The site's download buttons go through `/api/v1/public/download/{platform}`, which counts the download and redirects to the file.

Against the cloud: `npm run dev:admin:prod` runs the panel on your computer against the deployed API and Supabase (Vite mode `prod`: put the cloud API URL, Supabase URL and publishable key in `web/apps/admin/.env.prod.local`, shaped like `.env.example`). Deploying needs a Supabase cloud project (`npx supabase link`, `npx supabase db push`) and a Render account (the blueprint in `render.yaml`; fill in the `sync: false` values in the Render dashboard).

Tests:

```
cd backend && dotnet test SpaceLink.sln            # unit and integration (integration needs local Supabase)
npx supabase test db                                # row-level security (pgTAP)
cd web && npm test && npm run typecheck
```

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

App icons are drawn by `client/tool/make_icons.py` (Python with Pillow) for Android, web and Windows.

Check a running host from the command line (uses the client's own connection code):

```
cd client
dart run tool/probe.dart 192.168.1.20               # waits for approval on the host, then prints latency
dart run tool/probe.dart 192.168.1.20 --pin 123456  # pairs with the PIN shown on the host
dart run tool/probe.dart 192.168.1.20 --version 4   # shows the version-mismatch rejection
```

The host listens on TCP port 47800. Allow it through Windows Firewall when asked, or other devices cannot connect.
