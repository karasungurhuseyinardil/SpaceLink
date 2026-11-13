---
name: Obsidian Telemetry
colors:
  surface: '#10131b'
  surface-dim: '#10131b'
  surface-bright: '#363942'
  surface-container-lowest: '#0b0e16'
  surface-container-low: '#181b24'
  surface-container: '#1c1f28'
  surface-container-high: '#272a32'
  surface-container-highest: '#32353d'
  on-surface: '#e0e2ed'
  on-surface-variant: '#c7c4d7'
  inverse-surface: '#e0e2ed'
  inverse-on-surface: '#2d3039'
  outline: '#908fa0'
  outline-variant: '#464554'
  surface-tint: '#c0c1ff'
  primary: '#c0c1ff'
  on-primary: '#1000a9'
  primary-container: '#8083ff'
  on-primary-container: '#0d0096'
  inverse-primary: '#494bd6'
  secondary: '#7bd0ff'
  on-secondary: '#00354a'
  secondary-container: '#00a6e0'
  on-secondary-container: '#00374d'
  tertiary: '#4ae176'
  on-tertiary: '#003915'
  tertiary-container: '#00a74b'
  on-tertiary-container: '#003111'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#e1e0ff'
  primary-fixed-dim: '#c0c1ff'
  on-primary-fixed: '#07006c'
  on-primary-fixed-variant: '#2f2ebe'
  secondary-fixed: '#c4e7ff'
  secondary-fixed-dim: '#7bd0ff'
  on-secondary-fixed: '#001e2c'
  on-secondary-fixed-variant: '#004c69'
  tertiary-fixed: '#6bff8f'
  tertiary-fixed-dim: '#4ae176'
  on-tertiary-fixed: '#002109'
  on-tertiary-fixed-variant: '#005321'
  background: '#10131b'
  on-background: '#e0e2ed'
  surface-variant: '#32353d'
typography:
  headline-xl:
    fontFamily: Inter
    fontSize: 32px
    fontWeight: '600'
    lineHeight: 40px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Inter
    fontSize: 24px
    fontWeight: '600'
    lineHeight: 32px
    letterSpacing: -0.015em
  headline-md:
    fontFamily: Inter
    fontSize: 18px
    fontWeight: '500'
    lineHeight: 26px
    letterSpacing: -0.01em
  body-lg:
    fontFamily: Inter
    fontSize: 15px
    fontWeight: '400'
    lineHeight: 22px
    letterSpacing: -0.005em
  body-md:
    fontFamily: Inter
    fontSize: 13px
    fontWeight: '400'
    lineHeight: 18px
    letterSpacing: 0em
  body-sm:
    fontFamily: Inter
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
    letterSpacing: 0.01em
  label-md:
    fontFamily: JetBrains Mono
    fontSize: 12px
    fontWeight: '500'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: JetBrains Mono
    fontSize: 10px
    fontWeight: '500'
    lineHeight: 14px
    letterSpacing: 0.04em
  telemetry-num:
    fontFamily: JetBrains Mono
    fontSize: 11px
    fontWeight: '600'
    lineHeight: 14px
    letterSpacing: -0.01em
rounded:
  sm: 0.125rem
  DEFAULT: 0.25rem
  md: 0.375rem
  lg: 0.5rem
  xl: 0.75rem
  full: 9999px
spacing:
  gutter: 1rem
  margin: 1.5rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 0.75rem
  space-lg: 1.25rem
  space-xl: 2rem
---

## Brand & Style

This design system is tailored for an ultra-low-latency remote display and secondary screen ecosystem. The aesthetic fuses the meticulous utility of modern engineering tools (Linear, Raycast) with the performance-focused, high-fidelity HUD motifs of remote graphics rendering platforms (Parsec). 

The target audience comprises software engineers, designers, digital artists, hardware enthusiasts, and multi-monitor power users who demand zero input lag, visual clarity, and instant device topology control. The emotional tone conveys surgical precision, speed, industrial discipline, and reliability.

Key visual attributes:
- **Dark-First Instrumental UI:** Deep, pitch charcoal and graphite foundations that eliminate eye strain during multi-screen sessions.
- **Micro-Crisp Architecture:** Sub-pixel hairline boundaries, discrete dividers, and structural grid alignment without heavy drop shadows.
- **Telemetry HUD Accents:** Laser-focused focal points driven by electric violet and cyan status glows, providing immediate latency, bitrate, and FPS feedback.
- **Turkish Localization First:** Copy and spatial considerations account for Turkish grammatical suffixes, extended string lengths, and specific diacritics (ç, ğ, ı, ö, ş, ü).

## Colors

The palette is engineered specifically for deep-contrast environments and screen-over-network status monitoring:

- **Base Canvas (`#0A0C10`):** The absolute background canvas, providing maximum contrast for connected monitor viewports.
- **Layer 1 Surface (`#12151D`):** Primary structural surface for sidebars, hardware monitor lists, and persistent dock bars.
- **Layer 2 Container (`#181C26`):** Secondary cards, modal viewports, settings groups, and peripheral status clusters.
- **Layer 3 Elevated (`#222736`):** Hovered states, floating tooltips, and interactive telemetry badges.
- **Hairline Border (`#2B3245`):** Razor-sharp, low-luminance divider separating hardware panels and topology layouts.
- **Electric Violet (`#6366F1` & `#4F46E5`):** Primary action vectors, active virtual display nodes, and focused link indicators.
- **Cyan Beam (`#38BDF8`):** Wi-Fi Direct/USB high-bandwidth streaming status, encoding engine markers, and telemetry streams.
- **Telemetry Emerald (`#22C55E`):** Ping ratings under 8ms, 60+ FPS operational stability, and active encryption status.
- **Telemetry Amber/Rose (`#F59E0B` / `#EF4444`):** Frame drops, Wi-Fi packet drops, and disconnected pipeline alarms.

## Typography

Typography pairs system-grade clarity with raw machine telemetry:

- **Inter:** Drives all primary product structure, navigation hierarchies, modal titles, and descriptive settings. Its neutral proportions ensure optimal legibility across varying DPI displays and long Turkish phrases (e.g., *"Donanım Hızlandırmalı Video Kod Çözümü"*).
- **JetBrains Mono:** Dedicated exclusively to numeric stats, hardware specs (e.g., `2560x1440 @ 120Hz`), IP addresses, port identifiers, bitrate values (`48.2 Mbps`), and round-trip ping calculations (`4.1 ms`).
- All Turkish characters (İ, ı, Ş, ş, Ğ, ğ) must maintain full baseline alignment without clipping in condensed telemetry strips.

## Layout & Spacing

Layout conforms to a dense desktop utility grid optimized for horizontal workspaces, virtual display staging, and multi-pane hardware orchestration:

- **Display Staging Canvas:** A central 2D spatial arrangement grid where user displays can be snapped and arranged in virtual desk coordinates.
- **Dock & Inspector Layout:** Master sidebar fixed at `280px` width for connected receiver lists; inspector panels collapsible at `320px` width.
- **Spacing Rhythm:** Standard spacing increments of `4px` (`space-xs`), `8px` (`space-sm`), `12px` (`space-md`), `20px` (`space-lg`), and `32px` (`space-xl`).
- **Responsive Handling:** When downscaled on mobile client viewers or compact tablet screens, the layout pivots into a single-column inspector view with an overhead viewport switcher.

## Elevation & Depth

This system avoids soft diffuse blurs and skeuomorphic drop shadows in favor of strict tonal stratification and structural hairline boundaries:

- **Surface Tiers:** Stacking depth is communicated entirely via lightness contrast (`#0A0C10` canvas $\rightarrow$ `#12151D` pane $\rightarrow$ `#181C26` widget $\rightarrow$ `#222736` active state).
- **Hairline Framing:** Every pane, modal, card, and row is separated by a 1px border rendered in `#2B3245`.
- **Selected Element Glow:** Focused display nodes and active sessions project a surgical, low-spread edge accent: `box-shadow: 0 0 0 1px #6366F1, 0 0 16px -2px rgba(99, 102, 241, 0.25)`.
- **Floating Modals & Command Palettes:** Floating overlays leverage high-opacity backdrop-filter (`backdrop-filter: blur(12px)`) combined with Layer 1 Surface (`#12151D` at 92% opacity) bounded by a `#2B3245` perimeter.

## Shapes

The interface embraces a compact, semi-sharp mechanical visual language (`roundedness: 1`):

- **Interactive Controls (Buttons, Inputs, Metric Badges):** Standardized with `4px` border radius (`rounded-sm`), delivering an authoritative desktop feel.
- **Display Nodes & Hardware Cards:** Engineered with `8px` border radius (`rounded-lg`) to mirror physical hardware displays and monitor bezels.
- **Flyouts & Command Overlays:** Bound with `12px` border radius (`rounded-xl`) to establish separation from the backdrop canvas.
- **Corner Proportions:** Radii are never purely circular or pill-shaped; squareness is prioritized to maximize screen real estate and data density.

## Components

### Buttons
- **Primary Action (Bağlantı Kur / Connect):** Background `#6366F1`, hover `#4F46E5`, active `#4338CA`. Text is Inter 13px weight 500, color `#FFFFFF`. 1px border of `#818CF8` at 30% opacity.
- **Secondary Action (Ekranı Düzenle / Edit Screen):** Background `#181C26`, hover `#222736`. Text is `#E2E8F0`. 1px solid `#2B3245`.
- **Destructive/Disconnect (Bağlantıyı Kes):** Subtle red ghost outline `#EF4444` at 20%, text `#F87171`, hover background `rgba(239, 68, 68, 0.1)`.

### Telemetry Badges & Chips
- Monospaced JetBrains Mono tags displaying real-time metrics:
  - *Gecikme (Latency):* `4.2 ms` (Green indicator: `#22C55E` dot + background `rgba(34, 197, 94, 0.1)`).
  - *Kare Hızı (FPS):* `60 FPS` / `120 FPS` in `#38BDF8`.
  - *Aktarım (Bitrate):* `35.4 Mbps` in neutral `#94A3B8`.
- Rendered in height `22px`, horizontal padding `6px`, border radius `4px`, border `1px solid #2B3245`.

### Display Canvas Nodes (Virtual Monitors)
- Visual rectangles representing secondary and extended displays.
- Includes monitor index badge in top-left corner (`Ekran 1`, `Ekran 2`, `Sanal Ekran`), resolution tag, active connection type (e.g., `Wi-Fi 6 5GHz`, `USB 3.2 Gen 1`), and aspect ratio guide.
- Drag-and-drop boundary handles styled with `#6366F1` corner ticks.

### Device List Items
- Structured hardware rows featuring Lucide line icons (`Monitor`, `Tablet`, `Laptop`, `Smartphone`).
- Sub-text displays Turkish connectivity status (*"Bağlandı"*, *"Hazır"*, *"Eşleşme Bekleniyor"*).
- Trailing actions show quick-connect toggles and stream quality indicators.

### Inputs & Configuration Fields
- Background `#0A0C10`, border `1px solid #2B3245`, border radius `4px`.
- Active focus state: `#38BDF8` ring `1px`, border `#38BDF8`.
- Monospaced numerical inputs for target manual IP address, port specification (`7083`), resolution override, and color depth selection (8-bit vs 10-bit HDR).