# Quickshell Dynamic Island

[Quickshell](https://quickshell.outfoxxed.me/) desktop shell configuration for Hyprland featuring a top-center Dynamic Island bar, module popups, launcher/picker drawers, Wayland session lockscreen, and cross-app theme sync.

## Previews

| Idle Pill | Volume OSD | Post-Unlock Greeting |
| :---: | :---: | :---: |
| ![Idle Dynamic Island](assets/screenshots/island-idle.png) | ![Volume OSD](assets/screenshots/island-osd.png) | ![Post-Unlock Greeting](assets/screenshots/island-greeting.png) |

| Compact Media Banner | Expanded Media Drawer | Notification Toasts |
| :---: | :---: | :---: |
| ![Compact Media Banner](assets/screenshots/island-media-compact.png) | ![Expanded Media Drawer](assets/screenshots/island-media-expanded.png) | ![Notification Toasts](assets/screenshots/island-notif.png) |

| App Launcher | Theme Picker | Wallpaper Picker |
| :---: | :---: | :---: |
| ![App Launcher](assets/screenshots/launcher.png) | ![Theme Picker](assets/screenshots/theme-picker-v2.png) | ![Wallpaper Picker](assets/screenshots/wallpaper-picker-v2.png) |

| Emoji Picker | Lockscreen |
| :---: | :---: |
| ![Emoji Picker](assets/screenshots/emoji-picker.png) | ![Lockscreen](assets/screenshots/lockscreen.png) |

| Calendar | Battery | Audio |
| :---: | :---: | :---: |
| ![Calendar Popup](assets/screenshots/calendar-popup.png) | ![Battery Popup](assets/screenshots/battery-popup.png) | ![Audio Popup](assets/screenshots/audio-popup.png) |

| Performance | Notifications | Bluetooth |
| :---: | :---: | :---: |
| ![Performance Popup](assets/screenshots/perf-popup.png) | ![Notifications Popup](assets/screenshots/notifications-popup.png) | ![Bluetooth Popup](assets/screenshots/bluetooth-popup.png) |

## Upstream Credit

- Core bar primitives, services, and popup architecture are based on [**Sunflower**](https://github.com/subha279/Sunflower) by `subha279`.
- `modules/Lock.qml` adapts its `Ndot 57` dot-matrix clock layout and power-control grouping from [**glyph-sddm**](https://github.com/xCaptaiN09/glyph-sddm) by `xCaptaiN09`.

## Implemented Components

### Dynamic Island & Popups
- **Monitor Targeting (`shell.qml`)**: Attaches `Bar`, popups, and `Notifications` to `HDMI-A-1` (or the first non-`eDP-1` screen).
- **Bar (`components/Bar.qml`)**: Top-center pill (`core/Theme.qml`: `pillHeight: 37`, `barCollapseDelay: 375` ms) with hover expansion, left/right module wings, `BarOsd.qml` volume/brightness OSD, track-change banner, and expandable `ytm` MPRIS media drawer (`services/MprisService.qml`).
- **Module Popups (`modules/*Popup.qml`)**:
  - `NetworkPopup.qml` (`services/NetworkService.qml` via `nmcli`)
  - `BluetoothPopup.qml` (`services/BluetoothService.qml`)
  - `AudioPopup.qml` (`services/AudioService.qml` via `wpctl`)
  - `BatteryPopup.qml` (`services/BatteryService.qml`)
  - `CalendarPopup.qml`
  - `NotificationPopup.qml` & `Notifications.qml` (`services/NotificationServer.qml`)
  - `PerfPopup.qml` (`services/SystemStatsService.qml`)
- **Launchers & Pickers (hosted inside `Bar.qml` via `components/LauncherView.qml`)**:
  - `AppLauncher.qml` (`services/AppsService.qml`)
  - `Clipboard.qml` (`services/ClipboardService.qml`)
  - `ThemePicker.qml` (`services/ThemeService.qml`)
  - `WallpaperPicker.qml` (`services/WallpaperService.qml`): Horizontal `ListView` carousel (`boundaryWrap: true`, `300 ms` wheel boundary cooldown, centered focus scaling `1.0` vs `0.82`, Left/Right/Up/Down/Vim/wheel navigation); applies static images via `awww` and live `.mp4`/`.webm`/`.mkv` video wallpapers via `mpvpaper` with cached `ffmpeg` thumbnails.
  - `EmojiPicker.qml` (`services/EmojiService.qml` + `assets/emoji.json`): Shortcode alias search (`:` stripped, exact/prefix/substring ranking) and direct typing (`wtype` on Wayland, `wl-copy` + `Ctrl+V` + clipboard restore on XWayland, or copy-only).

### Lockscreen (`modules/Lock.qml`)
- Wayland `WlSessionLock` + `Quickshell.Services.Pam` (`PamContext`) authentication with shake-on-error feedback and a `5`-failure cat speech bubble.
- Blurred active wallpaper backdrop with `assets/grain.png` overlay, `Ndot 57` `HH:mm` clock, `user@host` subtitle, MPRIS media card, app-grouped notification count badges, `cava` visualizer (`services/CavaService.qml`), power pill (`Suspend`, `Reboot`, `Power Off`), and post-unlock greeting (`core/OsdController.qml`).

### Theme System & Sync
- **Palette Reader (`core/Theme.qml`)**: Reads `~/.config/sunflower/active-theme` and `~/.config/sunflower/themes/<id>.json`, supporting `ui.borderColor`, `ui.glassOpacity`, `ui.surfaceGlassColor`, and `ui.surfaceGlassHoverColor`.
- **Bundled Palettes (`themes/`)**: `mystical-blue.json` and `monochrome.json`.
- **Dynamic `Auto` Theme (`scripts/generate-auto-theme.py` + `services/ThemeService.qml`)**: Pinned at index `0` of the Theme Picker; extracts a dark palette from the active wallpaper (`matugen` with `Pillow` fallback, using `ffmpeg` frame extraction for `.mp4`/`.webm`/`.mkv` video wallpapers) into `~/.config/sunflower/themes/auto.json` and regenerates automatically on `WallpaperService.current` changes while `auto` is active.
- **Cross-App Sync (`scripts/sync-terminal-theme.py`)**: Triggered by `ThemeService.qml` on active theme change:
  - **Firefox (`firefox-live-theme/` + `~/.cache/quickshell/firefox-theme.json`)**: Native-messaging host (`host.py`) streams theme JSON (`0.96` opacity darkest-tinted `frame`, stepped `toolbar`/`tab_selected`) to the WebExtension (`extension/manifest.json` with `data_collection_permissions: { required: ["none"] }`, `extension/background.js` calling `browser.theme.update()`). Packaged archive at `firefox-live-theme/quickshell-live-theme.xpi`.
  - **Fastfetch** (`~/.config/fastfetch/config.jsonc`)
  - **Neovim** (`~/.config/nvim/lua/theme_sync.lua`, signaled via `SIGUSR1`)
  - **Eww** (`~/.config/eww/theme.scss`, reloaded via `eww reload`)
  - **Cava** (`~/.config/cava/config`, signaled via `SIGUSR1`)

## Repository Layout

```text
.
├── assets/                 # emoji.json, grain.png, screenshots/
├── components/             # Bar, BarOsd, Elevation, Glass, LauncherRow, LauncherView, ListRow, NotificationActions, PopupHeader, PopupSurface, VolumeSlider
├── core/                   # Icons, OsdController, PopupManager, Theme, qmldir
├── firefox-live-theme/     # extension/{manifest.json,background.js}, host.py, quickshell-live-theme.xpi
├── modules/                # Bar modules, popups, pickers, Lock.qml
├── scripts/                # generate-auto-theme.py, sync-terminal-theme.py
├── services/               # QML singletons and qmldir
├── themes/                 # monochrome.json, mystical-blue.json
├── cava.conf               # Cava config
└── shell.qml               # Root Scope
```

## Dependencies

- `quickshell`, Qt6 (`qt6-declarative`, `qt6-wayland`, `qt6-5compat` / `QtQuick.Effects`)
- Fonts: `Departure Mono`, `Ndot 57`, `JetBrainsMono Nerd Font`, `Inter`, `Noto Color Emoji`
- System tools: `awww`, `mpvpaper`, `ffmpeg`, `cava`, `brightnessctl`, `wireplumber` (`wpctl`), `networkmanager` (`nmcli`), `bluez`, `wl-clipboard`, `wtype`, `python3`
- Optional for `Auto` theme generation: `matugen` or Python `Pillow`

## Setup & IPC

1. Copy runtime files to `~/.config/quickshell/`:
   ```bash
   mkdir -p ~/.config/quickshell
   cp -r assets components core firefox-live-theme modules scripts services cava.conf shell.qml ~/.config/quickshell/
   chmod +x ~/.config/quickshell/scripts/generate-auto-theme.py ~/.config/quickshell/scripts/sync-terminal-theme.py ~/.config/quickshell/firefox-live-theme/host.py
   ```

2. Copy bundled themes to `~/.config/sunflower/themes/`:
   ```bash
   mkdir -p ~/.config/sunflower/themes
   cp themes/*.json ~/.config/sunflower/themes/
   ```

3. *(Optional)* Enable live Firefox theme updates:
   - Point `~/.config/mozilla/native-messaging-hosts/quickshell_live_theme.json` (and `~/.mozilla/native-messaging-hosts/quickshell_live_theme.json`) to `~/.config/quickshell/firefox-live-theme/host.py` with `allowed_extensions: ["quickshell-live-theme@sunflower.local"]`.
   - Load `firefox-live-theme/extension/manifest.json` via `about:debugging#/runtime/this-firefox` (or install a signed `quickshell-live-theme.xpi`).

4. Available `qs ipc` targets:
   ```text
   launcher   -> open(), close(), toggle()
   wallpaper  -> open(), close(), toggle()
   theme      -> open(), close(), toggle(), apply(themeId)
   emoji      -> open(), close(), toggle()
   clipboard  -> open(), close(), toggle()
   popup      -> open(id), close()
   lock       -> lock()
   ```
