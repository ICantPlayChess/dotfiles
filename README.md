# CachyOS + Hyprland + Quickshell Dotfiles

Complete, reproducible CachyOS Wayland desktop setup featuring a **Quickshell Dynamic Island**, live `.mp4` wallpapers, **Pywalfox** live Firefox theming, dynamic Hyprland window borders, a compositor-blurred **`wlogout`** power menu, and a theme-synced lockscreen with Cava and Nothing dot-matrix typography.

---

## Features

- **Quickshell Dynamic Island (`config/quickshell/`):**
  - Adaptive Dynamic Island bar with workspaces, active window, clock, audio/network/battery status, media controls, and theme-synced styling.
  - Built-in theme picker (`SUPER + SHIFT + C`), wallpaper picker (`SUPER + SHIFT + P`), app launcher (`SUPER + A`), emoji picker (`SUPER + SHIFT + E`), and clipboard history (`SUPER + SHIFT + V`).
  - **Live Video Wallpapers:** Supports static images via `awww` and `.mp4`/`.webm`/`.mkv` live wallpapers via `mpvpaper` with `ffmpeg`-cached thumbnails.
  - **Auto Wallpaper Theming:** Extracts Material You / dynamic palettes from the active wallpaper (`generate-auto-theme.py`) or switches cleanly between curated palettes (`jux-mystical-blue`, `everforest`, `monochrome`, `gruvbox`, `catppuccin`, etc.).
- **Dynamic Theme Sync (`sync-terminal-theme.py`):**
  - **Firefox (Pywalfox):** Dynamically maps active theme accents and surfaces into `~/.cache/wal/colors.json` and triggers `pywalfox update`.
  - **Hyprland Borders:** Generates `config/hypr/config/theme-colors.lua` & `theme-colors.conf` and runs `hyprctl reload` so active/inactive window borders recolor live.
  - **Terminals & Tools:** Syncs Kitty, Neovim (`theme_sync.lua`), Cava, Fastfetch (theme-colored ASCII cat logo in `config/fastfetch/cat-ascii.txt`), Eww, and `wlogout`.
- **Compositor-Blurred `wlogout` Power Menu (`SUPER + X`):**
  - Live Hyprland layer blur (`logout_dialog` namespace) with a neutral dark translucent tint + tileable SVG film grain (`grain.svg`), Nothing `Ndot 57` dot-matrix labels, custom 1-bit pixel-art PNG icons, and theme-accent hover/focus glow.
- **Theme-Matched Lockscreen (`SUPER + L`):**
  - `WlSessionLock` + PAM authentication, `MultiEffect` blurred wallpaper + grain, `Ndot 57` hero clock, MPRIS media dock, privacy-safe notification stack, and a Cava audio visualizer that stays hidden unless media is actively playing.

---

## Screenshots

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

---

## Keybinds

| Keybind | Action |
| :--- | :--- |
| `SUPER + Return` | Launch default terminal |
| `SUPER + T` | Launch Kitty |
| `SUPER + E` | Launch file manager |
| `SUPER + W` | Launch browser |
| `SUPER + A` | Toggle Quickshell app launcher |
| `SUPER + SHIFT + C` | Toggle theme picker |
| `SUPER + SHIFT + P` | Toggle wallpaper picker |
| `SUPER + SHIFT + E` | Toggle emoji picker |
| `SUPER + SHIFT + V` | Toggle clipboard picker |
| `SUPER + L` | Lock screen |
| `SUPER + X` | Open `wlogout` power menu |
| `SUPER + Q` | Close active window |
| `SUPER + F` / `SUPER + D` | Fullscreen / Maximize |
| `SUPER + 1..0` | Switch workspace `1..10` |
| `SUPER + S` / `SUPER + SHIFT + S` | Toggle / move to scratchpad |

---

## Directory Structure

```text
.
├── config/
│   ├── cava/           # Cava audio visualizer config
│   ├── fastfetch/      # Fastfetch config & theme-synced ASCII cat logo
│   ├── fish/           # Fish shell config
│   ├── hypr/           # Hyprland Lua configs (binds, windowrules, theme-colors)
│   ├── kitty/          # Kitty terminal config & frosted themes
│   ├── qt6ct/          # Qt6ct color scheme config
│   ├── quickshell/     # Quickshell Dynamic Island, Lockscreen, Services & Scripts
│   ├── sunflower/      # Theme JSON palettes & active theme state
│   └── wlogout/        # Power menu layout, grain.svg, style.css & pixel icons
├── firefox/
│   └── chrome/         # Firefox userChrome.css
├── local-bin/
│   └── sunflower-theme # CLI theme switcher
├── local-share/
│   └── fonts/          # Local fonts (DepartureMono)
├── wallpapers/         # Starter static & .mp4 live wallpapers
├── packages-pacman.txt # Official repo packages
├── packages-aur.txt    # AUR packages
└── install.sh          # Idempotent setup script
```

---

## Installation (Fresh CachyOS / Arch)

1. **Clone the repository:**
   ```bash
   git clone https://github.com/ICantPlayChess/dotfiles.git ~/Projects/dotfiles
   cd ~/Projects/dotfiles
   ```

2. **Run the installer:**
   ```bash
   chmod +x install.sh
   ./install.sh
   ```
   This installs `packages-pacman.txt` (falling back to `adw-gtk3-git` from AUR if `adw-gtk-theme` isn't available) and `packages-aur.txt`, backs up any existing `~/.config/<app>` folders to `~/.config-backup-<timestamp>/`, symlinks `hypr`, `quickshell`, `kitty`, `fastfetch`, `sunflower`, `qt6ct`, `wlogout`, `fish`, and `cava`, expands `$HOME` paths in `qt6ct.conf` and `wlogout/style.css`, creates `~/.config/brave-flags.conf` with dark-mode flags if missing, installs fonts, sets up `pywalfox`, copies missing starter wallpapers to `~/Pictures/Wallpapers`, and runs initial theme generation (`generate-auto-theme.py`, `sunflower-theme`, `sync-terminal-theme.py`, and `reload-gtk-theme dark`).

3. **Brave dark-mode flags (`~/.config/brave-flags.conf`):**
   If you use Brave Origin, `install.sh` seeds `~/.config/brave-flags.conf` when absent:
   ```text
   --enable-features=WebUIDarkMode
   --force-dark-mode
   ```

4. **Enable Firefox Pywalfox (optional):**
   Install the **Pywalfox** extension in Firefox and enable `toolkit.legacyUserProfileCustomizations.stylesheets` in `about:config` for `userChrome.css`.

> **Tip:** Drop any `.mp4`, `.webm`, `.mkv`, `.jpg`, or `.png` files into `~/Pictures/Wallpapers/` and pick them with `SUPER + SHIFT + P`.

---

## Credits

- **Sunflower** theme system & Quickshell base architecture.
- **glyph-sddm** ([xCaptaiN09/glyph-sddm](https://github.com/xCaptaiN09/glyph-sddm)) for the lockscreen dot-matrix aesthetic and power-pill inspiration.
