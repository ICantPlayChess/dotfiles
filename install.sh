#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
BACKED_UP=0

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }

# 1. Package installation (pacman + AUR)
install_packages() {
    if ! command -v pacman >/dev/null 2>&1; then
        warn "pacman not found; skipping package installation."
        return
    fi

    if [[ -f "$REPO_DIR/packages-pacman.txt" ]]; then
        log "Installing official repository packages..."
        sudo pacman -S --needed --noconfirm - < "$REPO_DIR/packages-pacman.txt"
    fi

    local aur_helper=""
    if command -v paru >/dev/null 2>&1; then
        aur_helper="paru"
    elif command -v yay >/dev/null 2>&1; then
        aur_helper="yay"
    else
        log "No AUR helper found; bootstrapping yay-bin..."
        sudo pacman -S --needed --noconfirm git base-devel
        local tmp_dir
        tmp_dir="$(mktemp -d)"
        git clone https://aur.archlinux.org/yay-bin.git "$tmp_dir/yay-bin"
        (cd "$tmp_dir/yay-bin" && makepkg -si --noconfirm)
        rm -rf "$tmp_dir"
        aur_helper="yay"
    fi

    if [[ -f "$REPO_DIR/packages-aur.txt" ]]; then
        log "Installing AUR packages via $aur_helper..."
        "$aur_helper" -S --needed --noconfirm - < "$REPO_DIR/packages-aur.txt"
    fi
}

# 2. Backup & symlink configs
link_config() {
    local src="$1"
    local dst="$2"

    if [[ -L "$dst" ]] && [[ "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
        return
    fi

    if [[ -e "$dst" || -L "$dst" ]]; then
        if [[ $BACKED_UP -eq 0 ]]; then
            mkdir -p "$BACKUP_DIR"
            BACKED_UP=1
            log "Backing up existing configs to $BACKUP_DIR"
        fi
        mv "$dst" "$BACKUP_DIR/"
    fi

    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
}

deploy_configs() {
    log "Deploying ~/.config symlinks..."
    for app_dir in "$REPO_DIR/config"/*; do
        [[ -e "$app_dir" ]] || continue
        local app_name
        app_name="$(basename "$app_dir")"
        link_config "$app_dir" "$HOME/.config/$app_name"
    done

    if [[ -f "$REPO_DIR/local-bin/sunflower-theme" ]]; then
        mkdir -p "$HOME/.local/bin"
        cp "$REPO_DIR/local-bin/sunflower-theme" "$HOME/.local/bin/sunflower-theme"
        chmod +x "$HOME/.local/bin/sunflower-theme"
    fi

    if [[ -d "$REPO_DIR/local-share/fonts" ]]; then
        log "Installing local fonts..."
        mkdir -p "$HOME/.local/share/fonts"
        cp -rn "$REPO_DIR/local-share/fonts/"* "$HOME/.local/share/fonts/" 2>/dev/null || \
            cp -r "$REPO_DIR/local-share/fonts/"* "$HOME/.local/share/fonts/"
        if command -v fc-cache >/dev/null 2>&1; then
            fc-cache -fv >/dev/null
        fi
    fi

    if [[ -f "$REPO_DIR/firefox/chrome/userChrome.css" ]]; then
        local ff_profiles=()
        while IFS= read -r -d '' p; do
            ff_profiles+=("$p")
        done < <(find "$HOME/.mozilla/firefox" "$HOME/.config/mozilla/firefox" -maxdepth 1 -type d -name "*.default*" -print0 2>/dev/null || true)

        if [[ ${#ff_profiles[@]} -gt 0 ]]; then
            log "Installing Firefox userChrome.css..."
            for prof in "${ff_profiles[@]}"; do
                mkdir -p "$prof/chrome"
                sed "s|\$HOME|$HOME|g" "$REPO_DIR/firefox/chrome/userChrome.css" > "$prof/chrome/userChrome.css"
            done
        else
            warn "No Firefox profile found yet. Launch Firefox once and re-run ./install.sh to install userChrome.css."
        fi
    fi
}

# 3. Cache directories & starter wallpapers
setup_directories_and_wallpapers() {
    log "Creating cache and wallpaper directories..."
    mkdir -p \
        "$HOME/.cache/wal" \
        "$HOME/.cache/sunflower" \
        "$HOME/.cache/quickshell/wallpaper-thumbs" \
        "$HOME/Pictures/Wallpapers"

    if [[ -d "$REPO_DIR/wallpapers" ]] && [[ -z "$(ls -A "$HOME/Pictures/Wallpapers" 2>/dev/null)" ]]; then
        log "Copying starter wallpapers to ~/Pictures/Wallpapers..."
        cp -n "$REPO_DIR/wallpapers/"* "$HOME/Pictures/Wallpapers/" 2>/dev/null || true
    fi

    if [[ ! -f "$HOME/.cache/sunflower/current-wallpaper" ]] && [[ -f "$HOME/Pictures/Wallpapers/a_pile_of_wood_with_snow_on_top.jpg" ]]; then
        printf '%s\n' "$HOME/Pictures/Wallpapers/a_pile_of_wood_with_snow_on_top.jpg" > "$HOME/.cache/sunflower/current-wallpaper"
    fi
}

# 4. Pywalfox & initial theme sync
setup_theming() {
    if [[ -x /usr/bin/pywalfox ]]; then
        log "Configuring Pywalfox native messaging host..."
        sudo /usr/bin/pywalfox install --global || warn "pywalfox install failed; run 'sudo /usr/bin/pywalfox install --global' manually."
        echo "    Reminder: Install the 'Pywalfox' extension in Firefox for live browser theming."
    fi

    if [[ -f "$HOME/.config/quickshell/scripts/sync-terminal-theme.py" ]]; then
        log "Running initial theme sync..."
        python3 "$HOME/.config/quickshell/scripts/sync-terminal-theme.py" || warn "sync-terminal-theme.py exited with a warning."
    fi
}

main() {
    install_packages
    deploy_configs
    setup_directories_and_wallpapers
    setup_theming
    log "Installation complete! Log into Hyprland (or run 'qs') to start your desktop."
}

main "$@"
