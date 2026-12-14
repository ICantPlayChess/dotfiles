pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property var items: []
    property bool ready: false
    property bool requested: false

    readonly property string emojiPath: Quickshell.env("HOME") + "/.config/quickshell/assets/emoji.json"

    function ensureLoaded() {
        if (!root.requested)
            root.requested = true;
    }

    property FileView emojiFile: FileView {
        path: root.requested ? root.emojiPath : ""

        blockLoading: false
        printErrors: false

        onLoadedChanged: {
            if (loaded)
                root.load();
        }

        onFileChanged: {
            reload();
        }
    }

    function load() {
        if (!root.emojiFile.loaded)
            return;
        try {
            const data = JSON.parse(root.emojiFile.text());

            if (!Array.isArray(data)) {
                root.items = [];
                root.ready = false;
                return;
            }

            for (let i = 0; i < data.length; i++) {
                const item = data[i];

                if (!item)
                    continue;

                const nameLower = String(item.name || "").toLowerCase();
                const aliases = Array.isArray(item.aliases) ? item.aliases : [];
                const aliasesLower = [];

                for (let j = 0; j < aliases.length; j++) {
                    const a = String(aliases[j] || "").trim().toLowerCase();
                    if (a.length > 0)
                        aliasesLower.push(a);
                }

                item.nameLower = nameLower;
                item.aliasesLower = aliasesLower;
                item.haystack = (nameLower + " " + aliasesLower.join(" ") + " " + String(item.group || "") + " " + String(item.subgroup || "")).toLowerCase();
            }

            root.items = data;
            root.ready = true;
        } catch (error) {
            console.warn("Sunflower Emoji: failed to parse emoji database:", error);

            root.items = [];
            root.ready = false;
        }
    }

    function search(query) {
        const source = root.items || [];
        let q = String(query || "").trim().toLowerCase();

        if (q === "")
            return source;

        if (q.length > 1 && q.charAt(0) === ":")
            q = q.slice(1);
        if (q.length > 1 && q.charAt(q.length - 1) === ":")
            q = q.slice(0, -1);

        if (q === "")
            return source;

        const exactMatches = [];
        const prefixMatches = [];
        const nameAliasMatches = [];
        const otherMatches = [];

        for (let i = 0; i < source.length; i++) {
            const item = source[i];

            if (!item)
                continue;

            const nameLower = item.nameLower !== undefined ? item.nameLower : String(item.name || "").toLowerCase();
            const aliases = item.aliasesLower || [];

            let bestRank = 99;

            if (nameLower === q)
                bestRank = 0;
            else if (nameLower.indexOf(q) === 0)
                bestRank = 1;
            else if (nameLower.indexOf(q) !== -1)
                bestRank = 2;

            for (let j = 0; j < aliases.length; j++) {
                const a = aliases[j];
                if (a === q) {
                    bestRank = 0;
                    break;
                } else if (a.indexOf(q) === 0 && bestRank > 1) {
                    bestRank = 1;
                } else if (a.indexOf(q) !== -1 && bestRank > 2) {
                    bestRank = 2;
                }
            }

            if (bestRank === 0) {
                exactMatches.push(item);
            } else if (bestRank === 1) {
                prefixMatches.push(item);
            } else if (bestRank === 2) {
                nameAliasMatches.push(item);
            } else if ((item.haystack !== undefined && item.haystack.indexOf(q) !== -1) || String(item.emoji || "").indexOf(q) !== -1) {
                otherMatches.push(item);
            }
        }

        return exactMatches.concat(prefixMatches, nameAliasMatches, otherMatches);
    }

    Component.onCompleted: {
        if (root.emojiFile.loaded)
            root.load();
    }
}
