if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

if test -d "$HOME/.local/bin"
    fish_add_path -g "$HOME/.local/bin"
end

# Silence default fish greeting
set -g fish_greeting

if status is-interactive
    command -q fastfetch; and fastfetch
    command -q starship; and starship init fish | source
end
