pragma Singleton

import QtQuick

import Quickshell
import Quickshell.Services.Mpris

// MprisService
//
// Thin wrapper around the MPRIS players Quickshell exposes over D-Bus.
//
// Everything the bar needs is flattened into plain properties (available /
// playing / title / artist) so NowPlaying.qml stays a pure view and never has
// to import the Mpris module or reach into Mpris.players itself.

Singleton {
    id: root

    // Players

    readonly property var players: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []

    // Active player
    //
    // Prefers whatever is actually playing, then whatever carries track
    // metadata, then simply the first player that registered. Browsers publish
    // a player per tab, so picking blindly would happily show a paused YouTube
    // tab while Spotify is the thing making noise.

    function isYtm(p) {
        if (!p)
            return false;

        const id = String(p.identity || "").toLowerCase();
        const desktop = String(p.desktopEntry || "").toLowerCase();
        const dbus = String(p.dbusName || "").toLowerCase();

        return id.indexOf("ytm") !== -1 || desktop.indexOf("ytm") !== -1 || dbus.indexOf("ytm") !== -1;
    }

    readonly property var active: {
        const list = root.players;

        for (let i = 0; i < list.length; i++) {
            const p = list[i];

            if (root.isYtm(p) && p.playbackState === MprisPlaybackState.Playing)
                return p;
        }

        for (let i = 0; i < list.length; i++) {
            const p = list[i];

            if (root.isYtm(p) && String(p.trackTitle || "") !== "")
                return p;
        }

        for (let i = 0; i < list.length; i++) {
            const p = list[i];

            if (root.isYtm(p))
                return p;
        }

        return null;
    }

    readonly property bool available: root.active !== null

    readonly property bool playing: root.available && root.active.playbackState === MprisPlaybackState.Playing

    // Track info

    readonly property string title: root.available ? String(root.active.trackTitle || "") : ""

    readonly property string artist: root.available ? String(root.active.trackArtist || "") : ""

    readonly property string identity: root.available ? String(root.active.identity || "") : ""

    readonly property string artUrl: root.available ? String(root.active.trackArtUrl || "") : ""

    readonly property real length: (root.available && root.active.length > 0) ? root.active.length : 0

    readonly property real rawPosition: (root.available && root.active.position >= 0) ? root.active.position : 0

    property real position: root.rawPosition

    property bool dragging: false

    onRawPositionChanged: {
        if (!root.dragging)
            root.position = root.rawPosition;
    }

    onActiveChanged: root.position = root.rawPosition

    Timer {
        interval: 1000
        repeat: true
        running: root.playing && root.length > 0 && !root.dragging
        onTriggered: {
            if (root.active && root.active.position >= 0) {
                if (typeof root.active.positionChanged === "function")
                    root.active.positionChanged();
                root.position = Math.min(root.length, root.position + 1);
            }
        }
    }

    // What the bar prints.
    //
    // Falls back to the player name so the module never shows an empty label
    // while a stream is still resolving its metadata.
    readonly property string label: {
        if (!root.available)
            return "";

        if (root.title !== "")
            return root.title;

        if (root.identity !== "")
            return root.identity;

        return "Playing";
    }

    // Controls
    //
    // Guarded individually: MPRIS compliance varies wildly by player, so the
    // canXyz flags are the only safe way to call any of this.

    readonly property bool canToggle: root.available && root.active.canTogglePlaying

    readonly property bool canNext: root.available && root.active.canGoNext

    readonly property bool canPrevious: root.available && root.active.canGoPrevious

    readonly property bool canSeek: root.available && root.active.canSeek === true

    function seek(seconds) {
        if (!root.canSeek || !root.active)
            return;
        const clamped = Math.max(0, Math.min(root.length, seconds));
        if (typeof root.active.seek === "function")
            root.active.seek(clamped - root.position);
        else
            root.active.position = clamped;
        root.position = clamped;
    }

    function toggle() {
        if (root.canToggle)
            root.active.togglePlaying();
    }

    function next() {
        if (root.canNext)
            root.active.next();
    }

    function previous() {
        if (root.canPrevious)
            root.active.previous();
    }
}
