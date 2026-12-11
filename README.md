# Quickshell Dynamic Island

A standalone [Quickshell](https://quickshell.outfoxxed.me/) Dynamic Island bar and popup suite for **CachyOS + Hyprland**, styled with the **`jux-mystical-blue`** frosted midnight-blue palette.

## Features

- **Dynamic Island Bar (`components/Bar.qml`)**: Targets the external monitor (`HDMI-A-1` preferred, or any non-`eDP-1` display in `shell.qml`) with glassmorphism surfaces, workspace/window indicators, and integrated status pills.
- **Popups (`modules/*Popup.qml`)**:
  - **Network (`NetworkPopup.qml`)**: Wi-Fi scanning, connection, and inline password prompt via `nmcli`.
  - **Bluetooth (`BluetoothPopup.qml`)**: Device pairing, connection management, and status.
  - **Audio (`AudioPopup.qml`)**: Volume slider, sink/source controls, and OSD (`BarOsd.qml`).
  - **Battery (`BatteryPopup.qml`)**: Power status and battery telemetry.
  - **Calendar (`CalendarPopup.qml`)**: Interactive calendar and clock (`Clock.qml`).
  - **Notification Center (`NotificationPopup.qml`, `Notifications.qml`)**: Desktop notification server (`NotificationServer.qml`) with action buttons and popups.
  - **Performance Monitor (`Perf.qml`, `PerfPopup.qml`)**: Live CPU, memory, and system stats (`SystemStatsService.qml`).
- **Media Controls (`NowPlaying.qml`, `MprisService.qml`, `CavaService.qml`)**: `ytm-rs` MPRIS integration with track-change banner, hover media drawer, and `cava` audio visualizer (`cava.conf`).
- **Theme (`core/Theme.qml`, `themes/jux-mystical-blue.json`)**: Frosted midnight-blue (`#121721`) with luminous blue accents (`#5b8def`).

## Directory Structure

```text
.
├── assets/                 # Emoji dataset and glass grain texture
├── components/             # Bar, OSD, glass/elevation primitives, popup surfaces
├── core/                   # Theme, Icons, OsdController, PopupManager singletons
├── modules/                # Bar modules and interactive popups
├── services/               # QML backends (MPRIS, Network, Bluetooth, Audio, SystemStats, etc.)
├── themes/                 # Active Quickshell palette (jux-mystical-blue.json)
├── cava.conf               # Cava audio visualizer config for media drawer
└── shell.qml               # Root Quickshell entry point
```

## Dependencies

- `quickshell`
- `qt6` (`qt6-declarative`, `qt6-wayland`)
- `inter-font`
- `departure-mono`
- Optional runtime integrations: `cava`, `networkmanager` (`nmcli`), `bluez`, `pipewire` / `wireplumber`, `ytm-rs`

## Installation

1. Copy the Quickshell configuration to `~/.config/quickshell/`:
   ```bash
   mkdir -p ~/.config/quickshell
   cp -r assets components core modules services cava.conf shell.qml ~/.config/quickshell/
   ```

2. *(Optional)* Install the `jux-mystical-blue` palette file where `core/Theme.qml` expects it (otherwise `Theme.qml` falls back to its built-in default colors):
   ```bash
   mkdir -p ~/.config/sunflower/themes
   cp themes/jux-mystical-blue.json ~/.config/sunflower/themes/
   echo "jux-mystical-blue" > ~/.config/sunflower/active-theme
   ```

3. Launch Quickshell:
   ```bash
   quickshell
   ```
