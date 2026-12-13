-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    hl.exec_cmd("env QS_ICON_THEME=Papirus-Dark QS_START_LOCKED=1 qs")
    hl.exec_cmd("xhost +SI:localuser:root")
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd("eww daemon && eww open desktop_cava && eww open laptop_clock")
end)
