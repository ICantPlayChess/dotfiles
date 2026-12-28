#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.config-backup-$(date +%Y%m%d-%H%M%S)"
BACKED_UP=0
DRY_RUN=0
WITH_GREETD=0

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*"; }

run() {
    if [[ $DRY_RUN -eq 1 ]]; then
        printf '[dry-run] %s\n' "$*"
        return 0
    fi
    "$@"
}

usage() {
    cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Options:
  -n, --dry-run       Print actions without modifying the system
      --with-greetd   Install and enable greetd + tuigreet without prompting
  -h, --help          Show this help message
EOF
}

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n|--dry-run)
                DRY_RUN=1
                ;;
            --with-greetd)
                WITH_GREETD=1
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                warn "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
        shift
    done
}

# 1. Package installation (pacman + AUR)
install_packages() {
    if ! command -v pacman >/dev/null 2>&1; then
        warn "pacman not found; skipping package installation."
        return
    fi

    local aur_fallback=()
    if [[ -f "$REPO_DIR/packages-pacman.txt" ]]; then
        mapfile -t pacman_pkgs < <(grep -vE '^[[:space:]]*(#|$)' "$REPO_DIR/packages-pacman.txt")
        local filtered_pacman=()
        local pkg
        for pkg in "${pacman_pkgs[@]}"; do
            if [[ "$pkg" == "adw-gtk-theme" ]] && ! pacman -Si adw-gtk-theme >/dev/null 2>&1; then
                warn "adw-gtk-theme not found in pacman repos; will fall back to adw-gtk3-git via AUR."
                aur_fallback+=("adw-gtk3-git")
                continue
            fi
            filtered_pacman+=("$pkg")
        done

        if [[ ${#filtered_pacman[@]} -gt 0 ]]; then
            log "Installing official repository packages..."
            if [[ $DRY_RUN -eq 1 ]]; then
                printf '[dry-run] sudo pacman -S --needed --noconfirm %s\n' "${filtered_pacman[*]}"
            else
                sudo pacman -S --needed --noconfirm "${filtered_pacman[@]}"
            fi
        fi
    fi

    local aur_helper=""
    if command -v paru >/dev/null 2>&1; then
        aur_helper="paru"
        log "Detected AUR helper: paru"
    elif command -v yay >/dev/null 2>&1; then
        aur_helper="yay"
        log "Detected AUR helper: yay"
    else
        log "No AUR helper found; bootstrapping yay-bin..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] install git base-devel and build yay-bin from AUR\n'
            aur_helper="yay"
        else
            sudo pacman -S --needed --noconfirm git base-devel
            local tmp_dir
            tmp_dir="$(mktemp -d)"
            git clone https://aur.archlinux.org/yay-bin.git "$tmp_dir/yay-bin"
            (cd "$tmp_dir/yay-bin" && makepkg -si --noconfirm)
            rm -rf "$tmp_dir"
            aur_helper="yay"
        fi
    fi

    local aur_pkgs=()
    if [[ -f "$REPO_DIR/packages-aur.txt" ]]; then
        mapfile -t aur_pkgs < <(grep -vE '^[[:space:]]*(#|$)' "$REPO_DIR/packages-aur.txt")
    fi
    if [[ ${#aur_fallback[@]} -gt 0 ]]; then
        aur_pkgs+=("${aur_fallback[@]}")
    fi

    if [[ ${#aur_pkgs[@]} -gt 0 ]]; then
        log "Installing AUR packages via $aur_helper..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] %s -S --needed --noconfirm %s\n' "$aur_helper" "${aur_pkgs[*]}"
        else
            "$aur_helper" -S --needed --noconfirm "${aur_pkgs[@]}"
        fi
    fi
}

# 2. Optional greetd display manager setup
setup_display_manager() {
    local enable_greetd=$WITH_GREETD

    if [[ $enable_greetd -eq 0 ]] && [[ -t 0 ]] && [[ $DRY_RUN -eq 0 ]]; then
        printf '\033[1;34m==>\033[0m Optional: install and enable greetd (tuigreet) for Hyprland? [y/N] '
        read -r reply
        if [[ "$reply" =~ ^[Yy]$ ]]; then
            enable_greetd=1
        fi
    elif [[ $enable_greetd -eq 0 ]] && [[ $DRY_RUN -eq 1 ]]; then
        log "Skipping optional greetd setup in dry-run (pass --with-greetd to preview)."
        return
    fi

    if [[ $enable_greetd -eq 0 ]]; then
        log "Skipping greetd setup (optional)."
        return
    fi

    if ! command -v pacman >/dev/null 2>&1; then
        warn "pacman not found; skipping greetd setup."
        return
    fi

    log "Installing and configuring greetd + greetd-tuigreet..."
    run sudo pacman -S --needed --noconfirm greetd greetd-tuigreet
    run sudo mkdir -p /etc/greetd
    if [[ $DRY_RUN -eq 1 ]]; then
        printf '[dry-run] write /etc/greetd/config.toml for Hyprland\n'
    else
        sudo tee /etc/greetd/config.toml >/dev/null <<'EOF'
[terminal]
vt = 1

[default_session]
command = "tuigreet --time --remember --cmd Hyprland"
user = "greeter"
EOF
    fi
    run sudo systemctl enable greetd.service
}

# 3. Backup & symlink configs (exclude Niri/Crabshell)
expand_home_placeholders() {
    local target="$1"
    local fallback="${2:-}"
    local check_path="$target"
    if [[ ! -f "$check_path" && $DRY_RUN -eq 1 && -n "$fallback" ]]; then
        check_path="$fallback"
    fi
    [[ -f "$check_path" ]] || return 0
    if grep -qE '\$HOME|/home/[^/]+/\.config/' "$check_path"; then
        log "Substituting \$HOME in $target..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] sed -i -E "s|\\$HOME|%s|g; s|/home/[^/]+/\\.config/|%s/.config/|g" %s\n' "$HOME" "$HOME" "$target"
        else
            sed -i -E "s|\\\$HOME|$HOME|g; s|/home/[^/]+/\.config/|$HOME/.config/|g" "$target"
        fi
    fi
}

link_config() {
    local src="$1"
    local dst="$2"

    if [[ -L "$dst" ]] && [[ "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
        return
    fi

    if [[ -e "$dst" || -L "$dst" ]]; then
        if [[ $BACKED_UP -eq 0 ]]; then
            run mkdir -p "$BACKUP_DIR"
            BACKED_UP=1
            log "Backing up existing configs to $BACKUP_DIR"
        fi
        run mv "$dst" "$BACKUP_DIR/"
    fi

    run mkdir -p "$(dirname "$dst")"
    run ln -s "$src" "$dst"
}

deploy_configs() {
    log "Deploying desktop config symlinks (excluding Niri/Crabshell)..."
    for app_name in hypr quickshell kitty fastfetch sunflower qt6ct wlogout fish cava; do
        local app_dir="$REPO_DIR/config/$app_name"
        if [[ -d "$app_dir" ]]; then
            link_config "$app_dir" "$HOME/.config/$app_name"
        else
            warn "Missing config directory: $app_dir"
        fi
    done

    if [[ -f "$REPO_DIR/config/starship.toml.tmpl" ]]; then
        link_config "$REPO_DIR/config/starship.toml" "$HOME/.config/starship.toml"
    fi

    expand_home_placeholders "$HOME/.config/qt6ct/qt6ct.conf" "$REPO_DIR/config/qt6ct/qt6ct.conf"
    expand_home_placeholders "$HOME/.config/wlogout/style.css" "$REPO_DIR/config/wlogout/style.css"

    if [[ ! -f "$HOME/.config/brave-flags.conf" ]]; then
        log "Creating ~/.config/brave-flags.conf with dark-mode flags..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] write %s/.config/brave-flags.conf\n' "$HOME"
        else
            cat >"$HOME/.config/brave-flags.conf" <<'EOF'
--enable-features=WebUIDarkMode
--force-dark-mode
EOF
        fi
    fi

    for bin_name in sunflower-theme reload-gtk-theme; do
        if [[ -f "$REPO_DIR/local-bin/$bin_name" ]]; then
            run chmod +x "$REPO_DIR/local-bin/$bin_name"
            link_config "$REPO_DIR/local-bin/$bin_name" "$HOME/.local/bin/$bin_name"
        fi
    done

    if [[ -d "$REPO_DIR/local-share/fonts" ]]; then
        log "Installing local fonts..."
        run mkdir -p "$HOME/.local/share/fonts"
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] copy %s/local-share/fonts/* -> %s/.local/share/fonts/\n' "$REPO_DIR" "$HOME"
        else
            cp -rn "$REPO_DIR/local-share/fonts/"* "$HOME/.local/share/fonts/" 2>/dev/null || \
                cp -r "$REPO_DIR/local-share/fonts/"* "$HOME/.local/share/fonts/"
            if command -v fc-cache >/dev/null 2>&1; then
                fc-cache -fv >/dev/null
            fi
        fi
    fi
}

# 4. Cache directories & wallpapers
setup_directories_and_wallpapers() {
    log "Creating cache and wallpaper directories..."
    run mkdir -p \
        "$HOME/.cache/wal" \
        "$HOME/.cache/sunflower" \
        "$HOME/.cache/quickshell/wallpaper-thumbs" \
        "$HOME/Pictures/Wallpapers"

    if [[ -d "$REPO_DIR/wallpapers" ]]; then
        log "Syncing missing wallpapers to ~/Pictures/Wallpapers..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] cp -n %s/wallpapers/* %s/Pictures/Wallpapers/\n' "$REPO_DIR" "$HOME"
        else
            cp -n "$REPO_DIR/wallpapers/"* "$HOME/Pictures/Wallpapers/" 2>/dev/null || true
        fi
    fi

    if [[ ! -f "$HOME/.cache/sunflower/current-wallpaper" ]]; then
        local starter=""
        for candidate in \
            "$HOME/Pictures/Wallpapers/47q8pcem4wpa1.jpg" \
            "$HOME/Pictures/Wallpapers/a_pile_of_wood_with_snow_on_top.jpg"; do
            if [[ -f "$candidate" ]]; then
                starter="$candidate"
                break
            fi
        done
        if [[ -n "$starter" ]]; then
            if [[ $DRY_RUN -eq 1 ]]; then
                printf '[dry-run] seed %s/.cache/sunflower/current-wallpaper -> %s\n' "$HOME" "$starter"
            else
                printf '%s\n' "$starter" > "$HOME/.cache/sunflower/current-wallpaper"
            fi
        fi
    fi
}

# 5. Pywalfox & initial theme sync
setup_theming() {
    if [[ -x /usr/bin/pywalfox ]]; then
        log "Configuring Pywalfox native messaging host..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] sudo /usr/bin/pywalfox install --global\n'
        else
            sudo /usr/bin/pywalfox install --global || warn "pywalfox install failed; run 'sudo /usr/bin/pywalfox install --global' manually."
        fi
    fi

    local auto_script="$HOME/.config/quickshell/scripts/generate-auto-theme.py"
    if [[ -f "$auto_script" ]] || { [[ $DRY_RUN -eq 1 ]] && [[ -f "$REPO_DIR/config/quickshell/scripts/generate-auto-theme.py" ]]; }; then
        log "Generating initial auto theme..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] python3 %s\n' "$auto_script"
        else
            python3 "$auto_script" || warn "generate-auto-theme.py exited with a warning."
        fi
    fi

    local initial_theme=""
    for state_file in "$HOME/.config/sunflower/active-theme" "$HOME/.config/sunflower/default-theme"; do
        if [[ -r "$state_file" ]]; then
            initial_theme="$(tr -d '[:space:]' < "$state_file")"
            [[ -n "$initial_theme" ]] && break
        fi
    done
    [[ -z "$initial_theme" ]] && initial_theme="sunflower"

    if [[ -x "$HOME/.local/bin/sunflower-theme" ]]; then
        log "Applying initial Sunflower theme ($initial_theme)..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] %s/.local/bin/sunflower-theme %s\n' "$HOME" "$initial_theme"
        else
            "$HOME/.local/bin/sunflower-theme" "$initial_theme" || warn "sunflower-theme exited with a warning."
        fi
    fi

    local sync_script="$HOME/.config/quickshell/scripts/sync-terminal-theme.py"
    if [[ -f "$sync_script" ]] || { [[ $DRY_RUN -eq 1 ]] && [[ -f "$REPO_DIR/config/quickshell/scripts/sync-terminal-theme.py" ]]; }; then
        log "Running initial theme sync..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] python3 %s\n' "$sync_script"
        else
            python3 "$sync_script" || warn "sync-terminal-theme.py exited with a warning."
        fi
    fi

    if [[ -x "$HOME/.local/bin/reload-gtk-theme" ]]; then
        log "Applying GTK dark theme..."
        if [[ $DRY_RUN -eq 1 ]]; then
            printf '[dry-run] %s/.local/bin/reload-gtk-theme dark\n' "$HOME"
        else
            "$HOME/.local/bin/reload-gtk-theme" dark || warn "reload-gtk-theme exited with a warning."
        fi
    fi
}

main() {
    parse_args "$@"
    install_packages
    setup_display_manager
    deploy_configs
    setup_directories_and_wallpapers
    setup_theming
    log "Installation complete! Log into Hyprland (or run 'qs') to start your desktop."
}

main "$@"
