pragma Singleton

import QtQuick
import Quickshell

// OsdController

QtObject {
    id: root

    property string kind: ""

    // Always normalised 0..1.
    property real value: 0

    property bool muted: false

    readonly property bool active: root.kind !== ""

    property string greetingText: ""
    readonly property bool greetingActive: root.greetingText !== ""

    // How long the readout stays up after the last change.
    readonly property int holdDuration: 1600

    // Startup guard

    property bool armed: false

    property Timer armTimer: Timer {
        interval: 1500

        running: true
        repeat: false

        onTriggered: root.armed = true
    }

    // Hold timer

    property Timer hideTimer: Timer {
        interval: root.holdDuration

        repeat: false

        onTriggered: root.kind = ""
    }

    property Timer greetingTimer: Timer {
        interval: 3500
        repeat: false
        onTriggered: root.greetingText = ""
    }

    // API

    readonly property string currentUser: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"

    function flashGreeting(text) {
        root.greetingText = (text && text.length > 0) ? text : ("Hello, " + root.currentUser + " :3");
        root.greetingTimer.restart();
    }

    // Raise (or refresh) an OSD.
    function show(kind, value, muted) {
        if (!root.armed)
            return;
        root.kind = kind;

        root.value = Math.max(0, Math.min(1, value));

        root.muted = muted === true;

        root.hideTimer.restart();
    }

    function hide() {
        root.hideTimer.stop();
        root.kind = "";
    }
}
