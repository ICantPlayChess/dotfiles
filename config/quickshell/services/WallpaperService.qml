pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sunflower Wallpaper Service

QtObject {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string wallpaperDirectory: root.home + "/Pictures/Wallpapers"
    readonly property string statePath: root.home + "/.cache/sunflower/current-wallpaper"
    readonly property string thumbCacheDir: root.home + "/.cache/quickshell/wallpaper-thumbs"

    property bool scanning: false
    property string error: ""
    property var wallpapers: []

    function isVideoPath(path) {
        if (!path)
            return false

        const lower = path.toLowerCase()
        return lower.endsWith(".mp4") || lower.endsWith(".webm") || lower.endsWith(".mkv")
    }

    function thumbPathFor(path) {
        if (!path || path.length === 0)
            return ""

        return root.thumbCacheDir + "/" + Qt.md5(path) + ".jpg"
    }

    function previewPath(path) {
        if (!path || path.length === 0)
            return ""

        return root.isVideoPath(path) ? root.thumbPathFor(path) : path
    }

    // Applied wallpaper

    property FileView stateFile: FileView {
        path: root.statePath
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: this.reload()
    }

    readonly property string current: {
        const raw = root.stateFile.text()
        if (!raw)
            return ""

        return raw.trim()
    }

    // Scanning

    property Process scanProcess: Process {
        command: [
            "sh",
            "-c",
            "mkdir -p \"$2\"; find \"$1\" -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' \\) -printf '%f\\t%p\\n' 2>/dev/null | sort -f | while IFS='\t' read -r name path; do lower=$(printf '%s' \"$path\" | tr '[:upper:]' '[:lower:]'); case \"$lower\" in *.mp4|*.webm|*.mkv) hash=$(printf '%s' \"$path\" | md5sum | cut -d' ' -f1); thumb=\"$2/$hash.jpg\"; if [ ! -f \"$thumb\" ] || [ \"$path\" -nt \"$thumb\" ]; then ffmpeg -nostdin -y -loglevel error -ss 00:00:01 -i \"$path\" -vframes 1 -q:v 3 \"$thumb\" </dev/null 2>/dev/null || ffmpeg -nostdin -y -loglevel error -ss 00:00:00 -i \"$path\" -vframes 1 -q:v 3 \"$thumb\" </dev/null 2>/dev/null || true; fi ;; esac; printf '%s\\t%s\\n' \"$name\" \"$path\"; done",
            "sh",
            root.wallpaperDirectory,
            root.thumbCacheDir
        ]

        stdout: StdioCollector {
            onStreamFinished: root.ingest(this.text)
        }

        onExited: function (exitCode, exitStatus) {
            root.scanning = false

            if (exitCode !== 0 && root.wallpapers.length === 0)
                root.error = "Could not read " + root.wallpaperDirectory
        }
    }

    function refresh() {
        if (root.scanning)
            return

        root.scanning = true
        root.error = ""
        root.scanProcess.running = true
    }

    function ingest(text) {
        if (!text) {
            root.wallpapers = []
            return
        }

        const lines = text.split("\n")
        const out = []

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i]
            if (!line || line.trim().length === 0)
                continue

            const tab = line.indexOf("\t")
            if (tab <= 0)
                continue

            const name = line.substring(0, tab)
            const path = line.substring(tab + 1)
            const isVideo = root.isVideoPath(path)

            out.push({
                "name": name,
                "path": path,
                "thumbPath": isVideo ? root.thumbPathFor(path) : path,
                "isVideo": isVideo,
                "label": name.replace(/\.[^.]+$/, "")
            })
        }

        root.wallpapers = out
    }

    readonly property int count: root.wallpapers.length

    // Search

    function search(query) {
        const all = root.wallpapers

        if (!query || query.trim().length === 0)
            return all

        const q = query.trim().toLowerCase()
        const out = []

        for (let i = 0; i < all.length; i++) {
            if (all[i].label.toLowerCase().indexOf(q) !== -1)
                out.push(all[i])
        }

        return out
    }

    // Actions

    readonly property string mpvOpts: "no-audio loop-file=inf hwdec=auto-safe demuxer-max-bytes=8M demuxer-max-back-bytes=2M vd-lavc-threads=2 profile=fast"

    function apply(path) {
        if (!path || path.length === 0)
            return

        if (root.isVideoPath(path)) {
            Quickshell.execDetached([
                "sh",
                "-c",
                "mkdir -p \"$(dirname \"$2\")\"; pkill -x awww-daemon 2>/dev/null || true; pkill -x mpvpaper 2>/dev/null || true; i=0; while pgrep -x mpvpaper >/dev/null 2>&1 && [ \"$i\" -lt 10 ]; do sleep 0.05; i=$((i + 1)); done; nohup mpvpaper -o \"$3\" '*' \"$1\" >/dev/null 2>&1 & printf '%s\\n' \"$1\" > \"$2\"",
                "sh",
                path,
                root.statePath,
                root.mpvOpts
            ])
            return
        }

        Quickshell.execDetached([
            "sh",
            "-c",
            "pkill -x mpvpaper 2>/dev/null || true; if ! pgrep -x awww-daemon >/dev/null 2>&1; then nohup awww-daemon >/dev/null 2>&1 & sleep 0.25; fi; mkdir -p \"$(dirname \"$2\")\" && awww img \"$1\" --transition-type grow --transition-pos 0.5,0.5 --transition-duration 0.6 --transition-fps 60 && printf '%s\\n' \"$1\" > \"$2\"",
            "sh",
            path,
            root.statePath
        ])
    }

    readonly property int screenCount: Quickshell.screens.length
    property bool _screensInitialized: false

    property Timer screenReapplyTimer: Timer {
        interval: 400
        repeat: false
        onTriggered: {
            const cur = root.current
            if (!cur || cur.length === 0)
                return

            if (root.isVideoPath(cur)) {
                Quickshell.execDetached([
                    "sh",
                    "-c",
                    "if [ -f \"$1\" ]; then pkill -x awww-daemon 2>/dev/null || true; pkill -x mpvpaper 2>/dev/null || true; i=0; while pgrep -x mpvpaper >/dev/null 2>&1 && [ \"$i\" -lt 10 ]; do sleep 0.05; i=$((i + 1)); done; nohup mpvpaper -o \"$2\" '*' \"$1\" >/dev/null 2>&1 & fi",
                    "sh",
                    cur,
                    root.mpvOpts
                ])
            } else {
                Quickshell.execDetached([
                    "sh",
                    "-c",
                    "if [ -f \"$1\" ]; then pkill -x mpvpaper 2>/dev/null || true; if ! pgrep -x awww-daemon >/dev/null 2>&1; then nohup awww-daemon >/dev/null 2>&1 & sleep 0.25; fi; awww img \"$1\" --transition-type none >/dev/null 2>&1; fi",
                    "sh",
                    cur
                ])
            }
        }
    }

    onScreenCountChanged: {
        if (!root._screensInitialized) {
            root._screensInitialized = true
            return
        }
        if (root.screenCount > 0)
            root.screenReapplyTimer.restart()
    }

    Component.onCompleted: {
        root._screensInitialized = true
        const cur = root.current
        if (!cur || cur.length === 0)
            return

        if (root.isVideoPath(cur)) {
            Quickshell.execDetached([
                "sh",
                "-c",
                "if [ -f \"$1\" ]; then pkill -x awww-daemon 2>/dev/null || true; if ! pgrep -x mpvpaper >/dev/null 2>&1; then nohup mpvpaper -o \"$2\" '*' \"$1\" >/dev/null 2>&1 & fi; fi",
                "sh",
                cur,
                root.mpvOpts
            ])
        } else {
            Quickshell.execDetached([
                "sh",
                "-c",
                "pkill -x mpvpaper 2>/dev/null || true; if [ -f \"$1\" ] && ! pgrep -x awww-daemon >/dev/null 2>&1; then nohup awww-daemon >/dev/null 2>&1 & sleep 0.25; awww img \"$1\" --transition-type none >/dev/null 2>&1; fi",
                "sh",
                cur
            ])
        }
    }
}
