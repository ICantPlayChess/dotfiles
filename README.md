# Quickshell Dynamic Island

A standalone [Quickshell](https://quickshell.outfoxxed.me/) Dynamic Island bar and popup suite for **CachyOS + Hyprland**, styled with the **`mystical-blue`** frosted midnight-blue palette.

## Upstream Credit

The core Quickshell Dynamic Island architecture, bar primitives, services, and popup modules are based on [**Sunflower**](https://github.com/subha279/Sunflower) by `subha279`.

### Customizations Layered on Top

- **External Monitor Targeting (`shell.qml`)**: Automatically targets `HDMI-A-1` (or any non-`eDP-1` external display) rather than mirroring onto laptop internal panels.
- **Performance Monitor (`modules/Perf.qml`, `modules/PerfPopup.qml`, `services/SystemStatsService.qml`)**: Live CPU, memory, and system telemetry pill and detailed popup.
- **Typography & Clock (`core/Theme.qml`, `modules/Clock.qml`)**: Departure Mono styling and 12-hour clock formatting.
- **Media Hover Drawer & Seekbar (`components/Bar.qml`, `modules/NowPlaying.qml`, `services/MprisService.qml`)**: Track-change banner, hover media drawer with interactive seekbar, and `cava` audio visualizer working with any standard MPRIS player (e.g., Firefox, Spotify, `mpv`).

## Features

- **Dynamic Island Bar (`components/Bar.qml`)**: Glassmorphism surfaces, workspace/window indicators, status pills, and hover media drawer.
- **Popups (`modules/*Popup.qml`)**:
  - **Network (`NetworkPopup.qml`)**: Wi-Fi scanning, connection, and inline password prompt via `nmcli`.
  - **Bluetooth (`BluetoothPopup.qml`)**: Device pairing, connection management, and status.
  - **Audio (`AudioPopup.qml`)**: Volume slider, sink/source controls, and OSD (`BarOsd.qml`).
  - **Battery (`BatteryPopup.qml`)**: Power status and battery telemetry.
  - **Calendar (`CalendarPopup.qml`)**: Interactive calendar and 12-hour clock (`Clock.qml`).
  - **Notification Center (`NotificationPopup.qml`, `Notifications.qml`)**: Desktop notification server (`NotificationServer.qml`) with action buttons and popups.
  - **Performance Monitor (`Perf.qml`, `PerfPopup.qml`)**: Live CPU, memory, and system stats (`SystemStatsService.qml`).
- **Media Controls (`NowPlaying.qml`, `MprisService.qml`, `CavaService.qml`)**: Generic MPRIS integration with track-change banner, hover media drawer, seekbar, and `cava` audio visualizer (`cava.conf`).
- **Theme (`core/Theme.qml`, `themes/mystical-blue.json`)**: Frosted midnight-blue (`#121721`) with luminous blue accents (`#5b8def`).

## Directory Structure

```text
.
├── assets/                 # Emoji dataset and glass grain texture
├── components/             # Bar, OSD, glass/elevation primitives, popup surfaces
├── core/                   # Theme, Icons, OsdController, PopupManager singletons
├── modules/                # Bar modules and interactive popups
├── services/               # QML backends (MPRIS, Network, Bluetooth, Audio, SystemStats, etc.)
├── themes/                 # Active Quickshell palette (mystical-blue.json)
├── cava.conf               # Cava audio visualizer config for media drawer
└── shell.qml               # Root Quickshell entry point
```

## Dependencies

- `quickshell`
- `qt6` (`qt6-declarative`, `qt6-wayland`)
- `inter-font`
- `departure-mono`
- Optional runtime integrations: `cava`, `networkmanager` (`nmcli`), `bluez`, `pipewire` / `wireplumber`, any MPRIS-compatible media player

## Installation

1. Copy the Quickshell configuration to `~/.config/quickshell/`:
   ```bash
   mkdir -p ~/.config/quickshell
   cp -r assets components core modules services cava.conf shell.qml ~/.config/quickshell/
   ```

2. *(Optional)* Install the `mystical-blue` palette file where `core/Theme.qml` expects it (otherwise `Theme.qml` falls back to its built-in default colors):
   ```bash
   mkdir -p ~/.config/sunflower/themes
   cp themes/mystical-blue.json ~/.config/sunflower/themes/
   echo "mystical-blue" > ~/.config/sunflower/active-theme
   ```

3. Launch Quickshell:
   ```bash
   quickshell
   ```
