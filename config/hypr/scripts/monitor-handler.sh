#!/usr/bin/env bash
set -euo pipefail

detect_internal() {
    hyprctl monitors -j 2>/dev/null | jq -r '
        ([ .[] | select(.name == "eDP-1") ][0].name)
        // ([ .[] | select(.name | test("^(eDP|LVDS)-")) ][0].name)
        // (.[0].name)
        // "eDP-1"
    ' 2>/dev/null || echo "eDP-1"
}

INTERNAL_MONITOR="$(detect_internal)"
EXTERNAL_MONITOR="${EXTERNAL_MONITOR:-HDMI-A-1}"

active_external() {
    hyprctl monitors -j 2>/dev/null | jq -r --arg internal "$INTERNAL_MONITOR" --arg ext "$EXTERNAL_MONITOR" '
        [ .[] | select(.disabled == false and .name != $internal) ] as $exts |
        if ($exts | map(select(.name == $ext)) | length) > 0 then
            $ext
        elif ($exts | length) > 0 then
            $exts[0].name
        else
            ""
        end
    ' 2>/dev/null || true
}

ensure_internal() {
    local internal_active
    internal_active="$(hyprctl monitors -j 2>/dev/null | jq -r --arg internal "$INTERNAL_MONITOR" '
        any(.[]; .name == $internal and .disabled == false)
    ' 2>/dev/null || echo "false")"

    if [[ "$internal_active" != "true" ]]; then
        hyprctl keyword monitor "${INTERNAL_MONITOR},preferred,0x0,1" >/dev/null 2>&1 || true
    fi
}

migrate_to_internal() {
    ensure_internal

    local batch=""
    local active_ws
    active_ws="$(hyprctl workspaces -j 2>/dev/null | jq -r --arg internal "$INTERNAL_MONITOR" '
        .[] | select(.monitor != $internal and (.name | startswith("special:") | not)) | .name
    ' 2>/dev/null || true)"

    while IFS= read -r ws; do
        [[ -n "$ws" ]] || continue
        batch+="dispatch moveworkspacetomonitor ${ws} ${INTERNAL_MONITOR};"
    done <<< "$active_ws"

    batch+="dispatch focusmonitor ${INTERNAL_MONITOR};"
    hyprctl --batch "$batch" >/dev/null 2>&1 || true
}

migrate_to_external() {
    local ext="$1"
    ensure_internal

    local batch=""
    batch+="keyword workspace name:gaming,monitor:${ext},default:true;"
    batch+="keyword workspace 1,monitor:${ext},default:true,persistent:true;"
    for i in {2..5}; do
        batch+="keyword workspace ${i},monitor:${ext},persistent:true;"
    done
    batch+="keyword workspace 6,monitor:${INTERNAL_MONITOR},default:true,persistent:true;"
    for i in {7..10}; do
        batch+="keyword workspace ${i},monitor:${INTERNAL_MONITOR},persistent:true;"
    done

    for ws in name:gaming 1 2 3 4 5; do
        batch+="dispatch moveworkspacetomonitor ${ws} ${ext};"
    done
    for ws in 6 7 8 9 10; do
        batch+="dispatch moveworkspacetomonitor ${ws} ${INTERNAL_MONITOR};"
    done

    batch+="dispatch focusmonitor ${ext};"
    hyprctl --batch "$batch" >/dev/null 2>&1 || true
}

sync_monitors() {
    local ext
    ext="$(active_external)"
    if [[ -n "$ext" ]]; then
        migrate_to_external "$ext"
    else
        migrate_to_internal
    fi
}

toggle_external() {
    local ext
    ext="$(active_external)"
    if [[ -n "$ext" ]]; then
        migrate_to_internal
        hyprctl keyword monitor "${ext},disable" >/dev/null 2>&1 || true
    else
        hyprctl keyword monitor "${EXTERNAL_MONITOR},preferred,auto,1" >/dev/null 2>&1 || true
        sleep 0.3
        sync_monitors
    fi
}

listen_events() {
    local sock="${XDG_RUNTIME_DIR}/hypr/${HYPRLAND_INSTANCE_SIGNATURE}/.socket2.sock"
    [[ -S "$sock" ]] || exit 1

    socat -u "UNIX-CONNECT:${sock}" STDOUT | while IFS= read -r line; do
        case "$line" in
            monitorremoved\>\>*|monitoradded\>\>*)
                sleep 0.15
                sync_monitors
                ;;
        esac
    done
}

case "${1:-sync}" in
    sync)
        sync_monitors
        ;;
    toggle)
        toggle_external
        ;;
    listen)
        lockfile="/run/user/$(id -u)/hypr-monitor-handler.lock"
        exec flock -n "$lockfile" "$0" _listen
        ;;
    _listen)
        listen_events
        ;;
    *)
        echo "Usage: $0 {sync|toggle|listen}" >&2
        exit 1
        ;;
esac
