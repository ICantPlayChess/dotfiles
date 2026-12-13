pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core" as Core

// Sunflower Theme Service

QtObject {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string sunflowerDirectory: root.home + "/.config/sunflower"
    readonly property string switcherPath: root.home + "/.local/bin/sunflower-theme"
    readonly property string syncScriptPath: root.home + "/.config/quickshell/scripts/sync-terminal-theme.py"
    readonly property string autoScriptPath: root.home + "/.config/quickshell/scripts/generate-auto-theme.py"

    // Sources

    property FileView listFile: FileView {
        path: root.sunflowerDirectory + "/themes.list"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: this.reload()
    }

    property FileView catalogueFile: FileView {
        path: root.sunflowerDirectory + "/themes.json"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: this.reload()
    }

    property FileView activeFile: FileView {
        path: root.sunflowerDirectory + "/active-theme"
        watchChanges: true
        blockLoading: true
        printErrors: false
        onFileChanged: this.reload()
    }

    property FileView defaultThemeFile: FileView {
        path: root.sunflowerDirectory + "/default-theme"
        blockLoading: true
        printErrors: false
        onFileChanged: this.reload()
    }

    // Derived state

    // Must match a theme id that lib/themes.nix actually defines. Nix generates
    // ~/.config/sunflower/default-theme from global.activeTheme, so the picker
    // marks the same palette Hyprland/kitty/tmux fall back to whenever no
    // active-theme file exists yet.
    readonly property string defaultId: {
        const raw = root.defaultThemeFile.text();
        const trimmed = (raw || "").trim();

        return trimmed.length > 0 ? trimmed : "sunflower";
    }

    readonly property string activeId: {
        const raw = root.activeFile.text();
        if (!raw)
            return root.defaultId;

        const trimmed = raw.trim();
        return trimmed.length > 0 ? trimmed : root.defaultId;
    }

    readonly property var catalogue: {
        const raw = root.catalogueFile.text();
        if (!raw)
            return ({});

        try {
            return JSON.parse(raw);
        } catch (e) {
            return ({});
        }
    }

    // themes.list is the ordering authority.
    readonly property var themes: {
        const raw = root.listFile.text();
        if (!raw)
            return [];

        const catalogue = root.catalogue;
        const entries = (catalogue && catalogue.themes) ? catalogue.themes : ({});
        const lines = raw.split("\n");
        const out = [];

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (!line || line.trim().length === 0)
                continue;
            const parts = line.split("\t");
            const id = parts[0].trim();
            if (id.length === 0)
                continue;
            const name = (parts.length > 1 && parts[1].trim().length > 0) ? parts[1].trim() : id;

            const entry = entries[id];

            out.push({
                "id": id,
                "name": name,
                "colors": (entry && entry.colors) ? entry.colors : ({})
            });
        }

        // Pin "auto" at index 0 (top of the Theme Picker list).
        const autoIdx = out.findIndex(function (t) { return t.id === "auto"; });
        if (autoIdx > 0) {
            const autoItem = out.splice(autoIdx, 1)[0];
            out.unshift(autoItem);
        } else if (autoIdx === -1) {
            const autoEntry = entries["auto"];
            out.unshift({
                "id": "auto",
                "name": "Auto",
                "colors": (autoEntry && autoEntry.colors) ? autoEntry.colors : ({})
            });
        }

        return out;
    }

    readonly property int count: root.themes.length

    // Search

    function search(query) {
        const all = root.themes;

        if (!query || query.trim().length === 0)
            return all;

        const q = query.trim().toLowerCase();
        const scored = [];

        for (let i = 0; i < all.length; i++) {
            const theme = all[i];
            const name = theme.name.toLowerCase();
            const id = theme.id.toLowerCase();

            let score = -1;

            if (name.indexOf(q) === 0 || id.indexOf(q) === 0)
                score = 100;
            else if (name.indexOf(q) !== -1)
                score = 60;
            else if (id.indexOf(q) !== -1)
                score = 50;

            if (score < 0)
                continue;
            if (theme.id === root.activeId)
                score += 5;

            scored.push({
                "theme": theme,
                "score": score,
                "index": i
            });
        }

        // Stable: equal scores keep themes.list ordering.
        scored.sort(function (a, b) {
            if (b.score !== a.score)
                return b.score - a.score;

            return a.index - b.index;
        });

        const out = [];
        for (let j = 0; j < scored.length; j++)
            out.push(scored[j].theme);

        return out;
    }

    // Actions

    function syncTerminalTheme(themeId) {
        if (!themeId || themeId.length === 0)
            return;
        Quickshell.execDetached(["python3", root.syncScriptPath, themeId]);
    }

    onActiveIdChanged: root.syncTerminalTheme(root.activeId)

    Component.onCompleted: root.syncTerminalTheme(root.activeId)

    property Connections wallpaperConnections: Connections {
        target: WallpaperService

        function onCurrentChanged() {
            if (!WallpaperService.current || WallpaperService.current.length === 0)
                return;

            if (root.activeId !== "auto") {
                Quickshell.execDetached([
                    "python3",
                    root.syncScriptPath,
                    "--wlogout-bg-only"
                ]);
                return;
            }

            Quickshell.execDetached([
                "sh",
                "-c",
                "python3 \"$1\" \"$2\" && python3 \"$3\" auto",
                "sh",
                root.autoScriptPath,
                WallpaperService.current,
                root.syncScriptPath
            ]);
        }
    }

    function apply(themeId) {
        if (!themeId || themeId.length === 0)
            return;

        if (themeId === "auto") {
            Quickshell.execDetached([
                "sh",
                "-c",
                "python3 \"$1\" \"$2\" && \"$3\" auto && python3 \"$4\" auto",
                "sh",
                root.autoScriptPath,
                WallpaperService.current || "",
                root.switcherPath,
                root.syncScriptPath
            ]);
            Core.Theme.themeFile.reload();
            return;
        }

        Quickshell.execDetached([root.switcherPath, themeId]);
    }
}
