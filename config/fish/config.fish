if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

if test -d "$HOME/.local/bin"
    fish_add_path -g "$HOME/.local/bin"
end

# Run fastfetch once as the fish greeting (overrides CachyOS default)
function fish_greeting
    command -q fastfetch; and fastfetch
end

if status is-interactive
    command -q starship; and starship init fish | source
end
