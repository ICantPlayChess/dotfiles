if test -f /usr/share/cachyos-fish-config/cachyos-config.fish
    source /usr/share/cachyos-fish-config/cachyos-config.fish
end

# Silence default fish greeting
set -g fish_greeting

if status is-interactive
    command -q fastfetch; and fastfetch
end
