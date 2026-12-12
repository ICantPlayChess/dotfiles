# Quickshell Dynamic Island

A standalone [Quickshell](https://quickshell.outfoxxed.me/) Dynamic Island bar, popup suite, Nothing OS-inspired lockscreen, and live cross-app theme sync engine for **CachyOS + Hyprland**, styled with the **`mystical-blue`** frosted midnight-blue palette.

## Previews

### Dynamic Island States & Notifications

| Idle Pill | Volume OSD | Post-Unlock Greeting |
| :---: | :---: | :---: |
| ![Idle Dynamic Island](assets/screenshots/island-idle.png) | ![Volume OSD](assets/screenshots/island-osd.png) | ![Post-Unlock Greeting](assets/screenshots/island-greeting.png) |

| Compact Media Banner | Expanded Media Drawer | Notification Toasts |
| :---: | :---: | :---: |
| ![Compact Media Banner](assets/screenshots/island-media-compact.png) | ![Expanded Media Drawer](assets/screenshots/island-media-expanded.png) | ![Notification Toasts](assets/screenshots/island-notif.png) |

### Launchers & Pickers

| App Launcher | Theme Picker |
| :---: | :---: |
| ![App Launcher](assets/screenshots/launcher.png) | ![Theme Picker](assets/screenshots/theme-picker.png) |

| Wallpaper Picker | Emoji Picker |
| :---: | :---: |
| ![Wallpaper Picker](assets/screenshots/wallpaper-picker.png) | ![Emoji Picker](assets/screenshots/emoji-picker.png) |

### Nothing-Style Lockscreen

![Lockscreen](assets/screenshots/lockscreen.png)

## Upstream Credit

- The core Quickshell Dynamic Island architecture, bar primitives, services, and popup modules are based on [**Sunflower**](https://github.com/subha279/Sunflower) by `subha279`.
- The Nothing OS-inspired lockscreen (`modules/Lock.qml`) adapts its `Ndot 57` dot-matrix clock typography, fixed-width per-character digit cells, and power-control grouping from [**glyph-sddm**](https://github.com/xCaptaiN09/glyph-sddm) by `xCaptaiN09`, rebuilt natively for Wayland with `WlSessionLock`, `Quickshell.Services.Pam`, `Components.Glass`, and `Core.Theme`.

## Features

### Dynamic Island Bar & Popups
- **Dynamic Island Bar (`components/Bar.qml`)**: Top-center pill with frosted `Glass.qml` (`0.75` opacity + `assets/grain.png`), `375 ms` hover-close debounce (`barCollapseDelay`), workspace/window indicators, status pills, generalized MPRIS hover media drawer with smooth width/height interpolation and seekbar, track-change banner, and a post-unlock `"Hello, {user} :3"` greeting flash (`core/OsdController.qml`).
- **Dot-Matrix Titles (`components/PopupHeader.qml`, `modules/CalendarPopup.qml`)**: `Ndot 57` typography on popup header titles and the calendar popup's clock/month header, paired with `Departure Mono` across body text, sliders, and list rows.
- **Interactive Popups (`modules/*Popup.qml`)**:
  - **Network (`NetworkPopup.qml`)**: Wi-Fi scanning, connection management, and inline password prompt via `nmcli`.
  - **Bluetooth (`BluetoothPopup.qml`)**: Device discovery, pairing, and connection toggles.
  - **Audio (`AudioPopup.qml`)**: Sink/source volume sliders, mute controls, and OSD (`BarOsd.qml`).
  - **Battery (`BatteryPopup.qml`)**: Charge telemetry and power profile switching.
  - **Calendar (`CalendarPopup.qml`)**: Interactive month grid with `Ndot 57` clock and month header.
  - **Notifications (`NotificationPopup.qml`, `Notifications.qml`, `NotificationCenter.qml`)**: Full desktop notification server (`NotificationServer.qml`) with action buttons, inline replies, and DND.
  - **Performance Monitor (`Perf.qml`, `PerfPopup.qml`)**: Live CPU, memory, and system telemetry (`SystemStatsService.qml`).
- **Launchers & Pickers**:
  - App launcher (`AppLauncher.qml`), clipboard history (`Clipboard.qml`), and theme picker (`ThemePicker.qml` with `qs ipc call theme apply <id>`).
  - **Horizontal Wallpaper Carousel (`WallpaperPicker.qml` + `LauncherView.qml`)**: Integrated horizontal `ListView` drawer attached directly to the Dynamic Island with centered focus scaling (`1.0` vs `0.82` neighbors), mouse-wheel/trackpad/arrow-key scrolling, and active accent framing.
  - **Emoji Picker (`EmojiPicker.qml` + `EmojiService.qml`)**: Supports Discord/Slack-style shortcode aliases (`:rofl:`, `skull`, `wilted`, etc. with automatic `:` stripping and exact/prefix/substring ranking) and **direct typing** into the focused window (`wtype` on native Wayland, with `wl-copy` + `Ctrl+V` + clipboard-restore fallback on XWayland, plus copy-only mode).

### Nothing-Style Lockscreen (`modules/Lock.qml`)
- **Native Wayland Session Lock**: Built on `WlSessionLock`, `WlSessionLockSurface`, and `Quickshell.Services.Pam` (`PamContext`) with clean PAM re-arming and `faillock` message surfacing.
- **Full-Bleed Blurred Backdrop**: Renders the active wallpaper from `WallpaperService.qml` behind a live `QtQuick.Effects` `MultiEffect` blur, dark vignette, and `assets/grain.png` texture.
- **Asymmetrical Left Zone**: `136px` `Ndot 57` fixed-cell `HH:mm` clock, `Departure Mono` date and `user@host` subtitle, the Braille ASCII cat, and a `320x46` `4px`-rounded `Glass` password box with a PowerShell-style blinking `_` cursor, inline `↵` submit glyph, and horizontal shake-on-error animation.
- **Reactive Cat Speech Bubble**: After 5 failed PAM attempts, a `4px`-rounded `Glass` speech bubble (`"dont make me angwy"`) fades in beside the cat and auto-fades out after `1.5s`.
- **Top-Right Media Dock**: Generalized `Quickshell.Services.Mpris` now-playing card (supports Firefox/Chromium YouTube, Spotify, `mpv`, `ytm-rs`, etc.) with album art fallback and transport controls.
- **Privacy-Safe Notification Stack**: Groups active notifications by `appName` with app icon + count badge only—never exposing notification `summary` or `body` on the lockscreen.
- **Bottom Cava Visualizer & Expanding Power Pill**: Transparent 48-bar `cava` equalizer (`height: 124`) along the bottom, plus a `4px`-rounded `Glass` power pill with custom `16x16` solid pixel-art icons (`Suspend`, `Reboot`, `Power Off`) that lifts above Cava when audio is active and expands leftward on hover.
- **Post-Unlock Greeting**: Triggers a `3.5s` `"Hello, {user} :3"` Dynamic Island toast via `Core.OsdController.flashGreeting()` right after unlock.

### Live Theme Engine (`services/ThemeService.qml` + `scripts/sync-terminal-theme.py`)
- Includes **`Auto`** (pinned at index 0 of the Theme Picker, generated dynamically from the active wallpaper via `scripts/generate-auto-theme.py` using `matugen` with a `Pillow` fallback, and auto-regenerated whenever the wallpaper changes), **`mystical-blue`**, and the **`monochrome`** near-black carbon preset (`themes/monochrome.json`: `#070707` / `#0A0A0A` base, stepped `#111111`–`#1E1E1E` surfaces, `#F5F5F5` / `#FFFFFF` accents, `#BDBDBD` silver secondary accent, and `rgba(255, 255, 255, 0.14)` hairline borders via `core/Theme.qml` `ui.borderColor` / `ui.surfaceGlassColor` overrides).
- Automatically runs `scripts/sync-terminal-theme.py` whenever the active Sunflower theme changes (`~/.config/sunflower/themes/<id>.json`), propagating colors to:
  - **Firefox (Live, No Restart)** (`firefox-live-theme/` + `~/.cache/quickshell/firefox-theme.json`): AMO-ready WebExtension (`data_collection_permissions: { required: ["none"] }`) + `host.py` Native Messaging watcher calling `browser.theme.update()` in real time, using high-opacity (`0.96`) darkest-tinted `frame` colors and stepped `toolbar` / `tab_selected` contrast.
  - **Fastfetch** (`~/.config/fastfetch/config.jsonc`): Updates `display.color` while preserving native image logo configs (`kitty`, `kitty-direct`, `sixel`, `iterm`, `chafa`).
  - **Neovim** (`~/.config/nvim/lua/theme_sync.lua`): Generates highlight overrides (including LazyVim surfaces) and signals running `nvim` instances via `SIGUSR1`.
  - **Eww** (`~/.config/eww/theme.scss`): Exports theme tokens + lightened shades (`$theme-fg-light`, `$theme-primary-light`) and runs `eww reload`.
  - **Cava** (`~/.config/cava/config`): Updates `[color]` 4-stop vertical gradient with `background = 'default'` and reloads running `cava` instances via `SIGUSR1`.

## Directory Structure

```text
.
├── assets/                 # Emoji dataset, glass grain texture, and showcase screenshots
├── components/             # Bar, OSD, Glass, Elevation, PopupHeader, PopupSurface, LauncherView
├── core/                   # Theme, Icons, OsdController, PopupManager singletons
├── firefox-live-theme/     # Local Firefox WebExtension + Python native-messaging host
├── modules/                # Bar modules, popups, launchers, and Lock.qml
├── scripts/                # generate-auto-theme.py & sync-terminal-theme.py (Firefox, Fastfetch, Neovim, Eww, Cava sync)
├── services/               # QML backends (MPRIS, Network, Bluetooth, Audio, SystemStats, Theme, etc.)
├── themes/                 # Quickshell palettes (mystical-blue.json, monochrome.json)
├── cava.conf               # Cava audio visualizer config for the Dynamic Island bar
└── shell.qml               # Root Quickshell entry point
```

## Dependencies

- **Core**: `quickshell`, `qt6` (`qt6-declarative`, `qt6-wayland`, `qt6-5compat` / `QtQuick.Effects`)
- **Fonts**: `Departure Mono`, `Ndot 57`, `JetBrainsMono Nerd Font` (for Nerd Font glyphs & Braille support), `Inter`
- **Audio / Media / System**: `cava`, `playerctl`, `brightnessctl`, `wireplumber` (`wpctl`), `networkmanager` (`nmcli`), `bluez`
- **Utilities**: `python3` (for `sync-terminal-theme.py` & Firefox native host), `imagemagick`, `grim`, `slurp`, `wl-clipboard` (`wl-copy` / `wl-paste`), `wtype` (direct emoji typing)

## Installation & Usage

1. Copy the configuration to `~/.config/quickshell/`:
   ```bash
   mkdir -p ~/.config/quickshell
   cp -r assets components core firefox-live-theme modules scripts services cava.conf shell.qml ~/.config/quickshell/
   chmod +x ~/.config/quickshell/scripts/sync-terminal-theme.py ~/.config/quickshell/firefox-live-theme/host.py
   ```

2. *(Optional)* Install the bundled palettes (`mystical-blue`, `monochrome`) where `core/Theme.qml` reads them:
   ```bash
   mkdir -p ~/.config/sunflower/themes
   cp themes/*.json ~/.config/sunflower/themes/
   echo "monochrome" > ~/.config/sunflower/active-theme
   ```

3. *(Optional)* Enable live Firefox theme updates:
   - Register the native messaging host in `~/.config/mozilla/native-messaging-hosts/quickshell_live_theme.json` (and `~/.mozilla/native-messaging-hosts/quickshell_live_theme.json`) pointing `path` to `~/.config/quickshell/firefox-live-theme/host.py`.
   - Load `~/.config/quickshell/firefox-live-theme/extension/manifest.json` once via `about:debugging#/runtime/this-firefox` (or install `quickshell-live-theme.xpi` via `/etc/firefox/policies/policies.json` / `about:addons` on Firefox Dev/Nightly/ESR).

3. Launch Quickshell (for example in Hyprland autostart):
   ```bash
   setsid -f env QS_ICON_THEME=Papirus-Dark qs >/dev/null 2>&1
   ```

4. **Hyprland Keybinds / IPC Commands**:
   ```ini
   bind = SUPER, A, exec, qs ipc call launcher toggle
   bind = SUPER, I, exec, qs ipc call emoji toggle
   bind = SUPER SHIFT, C, exec, qs ipc call theme toggle
   bind = SUPER SHIFT, P, exec, qs ipc call wallpaper toggle
   bind = SUPER SHIFT, V, exec, qs ipc call clipboard toggle
   bind = SUPER, L, exec, sh -c 'qs ipc call lock lock || hyprlock'
   ```
