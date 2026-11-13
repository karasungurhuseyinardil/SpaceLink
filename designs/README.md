# designs/

Google Stitch UI designs for SpaceLink, exported from the Stitch project "SpaceLink Cross-Platform Display Suite" (`projects/17873021857250467434`).

`stitch/` holds, per screen, the Stitch HTML and a PNG screenshot, plus:

- `stitch/DESIGN.md`: the design system ("Obsidian Telemetry"): colors, typography, spacing, shapes, components.
- `stitch/theme.json`: the same tokens as Stitch stores them.

These files are the reference for UI work. Do not edit them by hand; re-export from Stitch when the designs change.

## Screens

| File | Stitch title | App | Needs (roadmap milestone) |
|---|---|---|---|
| `host-01-dashboard` | Windows — Ana Kontrol Paneli | Host | 1 (status, client list, activity); 2 (FPS, bitrate, encoder); 6 (virtual displays) |
| `host-02-device-manager` | Windows — Cihaz Yöneticisi | Host | 1 (connected clients); pairing; 3 (input permissions); 6 |
| `host-03-device-pairing` | Windows — Cihaz Eşleştirme | Host | pairing (not yet on the roadmap as its own item) |
| `host-04-display-manager` | Windows — Ekran Yöneticisi | Host | 6 |
| `host-05-stream-settings` | Windows — Yayın ve Performans Ayarları | Host | 2 |
| `host-06-general-settings` | Windows — Genel Sistem Ayarları | Host | 7 and later |
| `mobile-01-discovery-home` | Mobile — Cihaz Keşfi ve Ana Sayfa | Client | 1 (discovery, manual address); pairing (QR); USB not planned |
| `mobile-02-connecting-errors` | Mobile — Bağlantı Süreci ve Hata Durumları | Client | 1 (connecting, errors); encryption and reconnect not built |
| `mobile-03-qr-pin-pairing` | Mobile — QR Tarayıcı ve PIN Eşleştirme | Client | pairing |
| `mobile-04-connected-hud` | Mobile — Bağlı İkincil Ekran (HUD) | Client | 1 (latency); 2 (video, FPS, bitrate); 3 (input) |
| `mobile-05-settings-usb` | Mobile — Ayarlar ve USB Rehberi | Client | later; USB not planned |
| `web-01-connect-discovery` | Web — Bağlantı ve Host Keşfi | Client (web) | 1 (manual address); 4 |
| `logo` | SpaceLink Logo | Both | any |

## Where the designs and the built product differ

The designs show sample data and features that do not exist. When a screen is implemented, only real data is shown; a feature that is not built is left out or shown disabled, never faked.

- **Port**: designs show `7083` and `8080`; the protocol uses `47800`.
- **Version / stack labels**: designs say "v2.4.0", "Tauri Virtual Host", "Flutter v3.22". The host is .NET/WPF and the version is 0.1.0.
- **USB / cable link, Wi-Fi Direct**: not in the architecture or roadmap.
- **TLS encryption, PIN/QR pairing, trusted devices, SHA fingerprints**: not built; pairing is proposed for milestone 2.
- **Encoder, FPS, bitrate, resolution, HDR, H.265/AV1**: no video until milestone 2; the architecture fixes H.264.
- **Virtual displays, display arrangement**: milestone 6.
- **Host OS edition, signal strength, packet loss, auto-reconnect counters, history and performance tabs**: no data source yet.
