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
  - **Terminals & Tools:** Syncs Kitty, Neovim (`theme_sync.lua`), Cava, Fastfetch, Eww, and `wlogout`.
- **Compositor-Blurred `wlogout` Power Menu (`SUPER + X`):**
  - Live Hyprland layer blur (`logout_dialog` namespace) with a neutral dark translucent tint + tileable SVG film grain (`grain.svg`), Nothing `Ndot 57` dot-matrix labels, custom 1-bit pixel-art PNG icons, and theme-accent hover/focus glow.
- **Theme-Matched Lockscreen (`SUPER + L`):**
  - `WlSessionLock` + PAM authentication, `MultiEffect` blurred wallpaper + grain, `Ndot 57` hero clock, MPRIS media dock, privacy-safe notification stack, and a Cava audio visualizer that stays hidden unless media is actively playing.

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
   This installs `packages-pacman.txt` and `packages-aur.txt`, backs up any existing `~/.config/<app>` folders to `~/.config-backup-<timestamp>/`, symlinks configs, installs fonts, sets up `pywalfox`, copies starter wallpapers if `~/Pictures/Wallpapers` is empty, and runs the initial theme sync.

3. **Enable Firefox Pywalfox:**
   Install the **Pywalfox** extension in Firefox and enable `toolkit.legacyUserProfileCustomizations.stylesheets` in `about:config` for `userChrome.css`.

> **Tip:** Drop any `.mp4`, `.webm`, `.mkv`, `.jpg`, or `.png` files into `~/Pictures/Wallpapers/` and pick them with `SUPER + SHIFT + P`.

---

## Credits

- **Sunflower** theme system & Quickshell base architecture.
- **glyph-sddm** ([xCaptaiN09/glyph-sddm](https://github.com/xCaptaiN09/glyph-sddm)) for the lockscreen dot-matrix aesthetic and power-pill inspiration.
