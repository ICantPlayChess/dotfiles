-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    hl.exec_cmd("sh -c 'pgrep -x qs >/dev/null || flock -n /run/user/$(id -u)/quickshell-watchdog.lock sh -c \"while [ -n \\\"\\$WAYLAND_DISPLAY\\\" ] && [ -S \\\"\\${XDG_RUNTIME_DIR}/\\${WAYLAND_DISPLAY}\\\" ]; do QS_ICON_THEME=Papirus-Dark qs; [ \\$? -eq 0 ] && break; sleep 1; done\"'")
    hl.exec_cmd("sh -c '$HOME/.config/hypr/scripts/monitor-handler.sh listen'")
    hl.exec_cmd("sh -c '[ -d \"$HOME/.config/eww\" ] && eww daemon && eww open laptop_clock'")
end)
