import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.Mpris

import "../components" as Components
import "../core" as Core
import "../services" as Services

// Theme-Matched Wayland Session Lockscreen
//
// Lockscreen aesthetic, Ndot 57 dot-matrix clock typography, fixed-width digit
// cells, and power-control grouping adapted from xCaptaiN09/glyph-sddm
// (https://github.com/xCaptaiN09/glyph-sddm).
//
// Rebuilt natively for Quickshell Dynamic Island (WlSessionLock + PAM,
// asymmetrical Left Zone + Braille cat + 5-fail speech bubble, MultiEffect
// blurred wallpaper, Components.Glass / Core.Theme bindings, generalized MPRIS
// dock, privacy-safe notification stack, Cava visualizer, 16x16 pixel-art
// power pill, and post-unlock Dynamic Island greeting flash).

Scope {
    id: root

    property bool locked: false
    property bool authenticating: false
    property bool showFailure: false
    property int failedAttempts: 0
    property bool showAngwyBubble: false
    property string statusMessage: ""
    property string passwordText: ""
    property string pendingPassword: ""
    property int shakeNonce: 0

    signal refocusRequested

    // Cava state (shared at Scope level so only one process runs across all screens)
    readonly property int cavaBarCount: 48
    readonly property real cavaRange: 8.0
    property var cavaValues: root.zeroCava()
    property bool cavaNonSilent: false

    readonly property bool anyMediaPlaying: {
        const list = (Mpris.players && Mpris.players.values) ? Mpris.players.values : [];
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (p && p.playbackState === MprisPlaybackState.Playing)
                return true;
        }
        return false;
    }

    function zeroCava() {
        const out = [];
        for (let i = 0; i < root.cavaBarCount; i++)
            out.push(0.0);
        return out;
    }

    function resetCava() {
        root.cavaValues = root.zeroCava();
        root.cavaNonSilent = false;
        cavaSilenceTimer.stop();
    }

    onLockedChanged: {
        if (!root.locked)
            root.resetCava();
    }

    onAnyMediaPlayingChanged: {
        if (!root.anyMediaPlaying)
            root.resetCava();
    }

    Timer {
        id: cavaSilenceTimer
        interval: 1200
        repeat: false
        onTriggered: root.cavaNonSilent = false
    }

    Process {
        id: cavaProc
        running: root.locked && root.anyMediaPlaying
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/cava/eww.conf"]

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: function (line) {
                const parts = line.split(";");
                const out = [];
                let peak = 0.0;
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i].length === 0)
                        continue;
                    const v = parseInt(parts[i], 10);
                    const norm = isNaN(v) ? 0.0 : Math.min(1.0, v / root.cavaRange);
                    if (norm > peak)
                        peak = norm;
                    out.push(norm);
                }
                if (out.length > 0) {
                    root.cavaValues = out;
                    if (peak > 0.04) {
                        root.cavaNonSilent = true;
                        cavaSilenceTimer.restart();
                    }
                }
            }
        }
    }

    readonly property string currentUser: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"
    readonly property string hostName: Quickshell.env("HOSTNAME") || "cachyos"

    readonly property string asciiCat:
        "⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢀⡀⠀\n" +
        "⠀⠀⠀⠀⢀⡴⣆⠀⠀⠀⠀⠀⣠⡀⠀⠀⠀⠀⠀⠀⣼⣿⡗⠀\n" +
        "⠀⠀⠀⣠⠟⠀⠘⠷⠶⠶⠶⠾⠉⢳⡄⠀⠀⠀⠀⠀⣧⣿⠀⠀\n" +
        "⠀⠀⣰⠃⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢻⣤⣤⣤⣤⣤⣿⢿⣄⠀\n" +
        "⠀⠀⡇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⣧⠀⠀⠀⠀⠀⠀⠙⣷⡴⠶⣦\n" +
        "⠀⠀⢱⡀⠀⠉⠉⠀⠀⠀⠀⠛⠃⠀⢠⡟⠀⠀⠀⢀⣀⣠⣤⠿⠞⠛⠋\n" +
        "⣠⠾⠋⠙⣶⣤⣤⣤⣤⣤⣀⣠⣤⣾⣿⠴⠶⠚⠋⠉⠁⠀⠀\n" +
        "⠛⠒⠛⠉⠉⠀⠀⠀⣴⠟⢃⡴⠛⠋⠀\n" +
        "⠀⠀⠀ ⠀⠀⠀⠀⠛⠛⠋⠁"

    Component.onCompleted: {
        if (Quickshell.env("QS_START_LOCKED") === "1")
            root.lock();
    }

    function lock(): void {
        if (root.locked)
            return;
        root.passwordText = "";
        root.pendingPassword = "";
        root.showFailure = false;
        root.failedAttempts = 0;
        root.showAngwyBubble = false;
        angwyTimer.stop();
        root.statusMessage = "";
        root.authenticating = false;
        root.locked = true;
    }

    function submitPassword(): void {
        if (root.authenticating)
            return;
        if (root.passwordText.length === 0) {
            root.showFailure = true;
            root.statusMessage = "Enter password";
            root.shakeNonce++;
            return;
        }

        root.authenticating = true;
        root.showFailure = false;
        root.statusMessage = "";
        root.pendingPassword = root.passwordText;
        failSafeTimer.restart();

        if (pam.active)
            pam.abort();

        if (!pam.start()) {
            root.authenticating = false;
            root.pendingPassword = "";
            root.showFailure = true;
            root.statusMessage = "PAM failed to start";
            root.shakeNonce++;
            failSafeTimer.stop();
        }
    }

    Timer {
        id: failSafeTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (root.authenticating) {
                if (pam.active)
                    pam.abort();
                root.authenticating = false;
                root.pendingPassword = "";
                root.showFailure = true;
                root.statusMessage = "Authentication timed out";
                root.shakeNonce++;
            }
        }
    }

    Timer {
        id: angwyTimer
        interval: 1500
        repeat: false
        onTriggered: root.showAngwyBubble = false
    }

    Timer {
        id: unlockGreetingTimer
        interval: 150
        repeat: false
        onTriggered: Core.OsdController.flashGreeting("Hello, " + root.currentUser + " :3")
    }

    PamContext {
        id: pam
        config: "login"
        user: root.currentUser

        onPamMessage: {
            if (pam.responseRequired) {
                const pw = root.pendingPassword;
                root.pendingPassword = "";
                pam.respond(pw);
            } else if (pam.message.length > 0) {
                root.statusMessage = pam.message;
            }
        }

        onCompleted: function (result) {
            failSafeTimer.stop();
            root.pendingPassword = "";
            root.authenticating = false;

            if (result === PamResult.Success) {
                root.passwordText = "";
                root.showFailure = false;
                root.failedAttempts = 0;
                root.showAngwyBubble = false;
                angwyTimer.stop();
                root.statusMessage = "";
                root.locked = false;
                unlockGreetingTimer.restart();
            } else {
                if (pam.active)
                    pam.abort();
                root.passwordText = "";
                root.showFailure = true;
                root.failedAttempts += 1;
                if (root.failedAttempts >= 5) {
                    root.showAngwyBubble = true;
                    angwyTimer.restart();
                }
                if (pam.message.length > 0)
                    root.statusMessage = pam.message;
                else if (result === PamResult.MaxTries)
                    root.statusMessage = "Account temporarily locked (faillock)";
                else
                    root.statusMessage = "Invalid password";
                root.shakeNonce++;
                root.refocusRequested();
            }
        }

        onError: function (err) {
            failSafeTimer.stop();
            if (pam.active)
                pam.abort();
            root.pendingPassword = "";
            root.authenticating = false;
            root.showFailure = true;
            root.failedAttempts += 1;
            if (root.failedAttempts >= 5) {
                root.showAngwyBubble = true;
                angwyTimer.restart();
            }
            root.statusMessage = pam.message.length > 0 ? pam.message : ("PAM error: " + PamError.toString(err));
            root.shakeNonce++;
            root.refocusRequested();
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): void {
            root.lock();
        }
    }

    component PixelIcon: Item {
        id: pxIcon
        property string kind: "power"
        property color color: Core.Theme.foreground

        width: 16
        height: 16

        onColorChanged: pxCanvas.requestPaint()
        onKindChanged: pxCanvas.requestPaint()

        Canvas {
            id: pxCanvas
            anchors.fill: parent
            antialiasing: false

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.imageSmoothingEnabled = false;
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = pxIcon.color;

                const maps = {
                    power: [
                        ".......##.......",
                        ".......##.......",
                        "....##.##.##....",
                        "...###.##.###...",
                        "..##...##...##..",
                        ".##....##....##.",
                        ".##....##....##.",
                        ".##..........##.",
                        ".##..........##.",
                        ".##..........##.",
                        ".##..........##.",
                        "..##........##..",
                        "...###....###...",
                        "....########....",
                        "......####......",
                        "................"
                    ],
                    reboot: [
                        "................",
                        ".....######..#..",
                        "...#########.##.",
                        "..###......####.",
                        ".##........#####",
                        ".##.............",
                        ".##.............",
                        ".##..........##.",
                        ".##..........##.",
                        ".##..........##.",
                        ".##..........##.",
                        "..##........##..",
                        "...###....###...",
                        "....########....",
                        "......####......",
                        "................"
                    ],
                    suspend: [
                        "................",
                        "......#####.....",
                        "....######......",
                        "...#####........",
                        "..#####.........",
                        "..####..........",
                        ".#####..........",
                        ".#####..........",
                        ".#####..........",
                        ".#####..........",
                        "..####..........",
                        "..#####.........",
                        "...#####........",
                        "....######......",
                        "......#####.....",
                        "................"
                    ]
                };

                const grid = maps[pxIcon.kind] || maps.power;
                for (let row = 0; row < grid.length; row++) {
                    const line = grid[row];
                    for (let col = 0; col < line.length; col++) {
                        if (line.charAt(col) === "#")
                            ctx.fillRect(col, row, 1, 1);
                    }
                }
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: root.locked

        WlSessionLockSurface {
            id: surface
            color: Core.Theme.backgroundDark

            readonly property color subtleBorder: Qt.rgba(Core.Theme.foreground.r, Core.Theme.foreground.g, Core.Theme.foreground.b, 0.12)

            // Active MPRIS player (supports Firefox/Chromium YouTube, Spotify, YTM, etc.)
            readonly property var mprisPlayers: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []
            readonly property var activePlayer: {
                const list = surface.mprisPlayers;
                for (let i = 0; i < list.length; i++) {
                    const p = list[i];
                    if (p && p.playbackState === MprisPlaybackState.Playing && String(p.trackTitle || "") !== "")
                        return p;
                }
                for (let i = 0; i < list.length; i++) {
                    const p = list[i];
                    if (p && p.playbackState === MprisPlaybackState.Playing)
                        return p;
                }
                for (let i = 0; i < list.length; i++) {
                    const p = list[i];
                    if (p && String(p.trackTitle || "") !== "")
                        return p;
                }
                return null;
            }

            readonly property bool mediaAvailable: surface.activePlayer !== null
            readonly property bool mediaPlaying: surface.mediaAvailable && surface.activePlayer.playbackState === MprisPlaybackState.Playing
            readonly property string mediaTitle: surface.mediaAvailable ? String(surface.activePlayer.trackTitle || surface.activePlayer.identity || "Playing") : ""
            readonly property string mediaArtist: surface.mediaAvailable ? String(surface.activePlayer.trackArtist || surface.activePlayer.identity || "") : ""
            readonly property string mediaArtUrl: surface.mediaAvailable ? String(surface.activePlayer.trackArtUrl || "") : ""
            readonly property bool canPrev: surface.mediaAvailable && surface.activePlayer.canGoPrevious
            readonly property bool canToggle: surface.mediaAvailable && surface.activePlayer.canTogglePlaying
            readonly property bool canNext: surface.mediaAvailable && surface.activePlayer.canGoNext
            readonly property bool audioActive: surface.mediaPlaying

            // Privacy-safe grouped notifications (appName + count only; never summary/body)
            readonly property var rawNotifications: (Services.NotificationServer.notifications && Services.NotificationServer.notifications.values)
                                                    ? Services.NotificationServer.notifications.values
                                                    : []

            readonly property var groupedNotifications: {
                const list = surface.rawNotifications;
                const map = ({});
                const order = [];
                for (let i = 0; i < list.length; i++) {
                    const n = list[i];
                    if (!n)
                        continue;
                    const app = String(n.appName || "Notification").trim() || "Notification";
                    const icon = String(n.appIcon || "");
                    if (!map[app]) {
                        map[app] = { appName: app, appIcon: icon, count: 1 };
                        order.push(app);
                    } else {
                        map[app].count += 1;
                        if (map[app].appIcon === "" && icon !== "")
                            map[app].appIcon = icon;
                    }
                }
                const out = [];
                for (let j = 0; j < order.length; j++)
                    out.push(map[order[j]]);
                return out;
            }

            SystemClock {
                id: sysClock
                precision: SystemClock.Minutes
            }

            readonly property string timeStr: Qt.formatDateTime(sysClock.date, "h:mm AP").split(" ")[0]
            readonly property string meridiemStr: Qt.formatDateTime(sysClock.date, "AP")
            readonly property string dateStr: Qt.formatDate(sysClock.date, "dddd, dd MMM")

            // Full-Bleed Blurred Wallpaper Backdrop + Vignette
            Image {
                id: wallpaperBg
                anchors.fill: parent
                source: Services.WallpaperService.current !== "" ? ("file://" + Services.WallpaperService.previewPath(Services.WallpaperService.current)) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }

            MultiEffect {
                anchors.fill: wallpaperBg
                source: wallpaperBg
                visible: wallpaperBg.status === Image.Ready
                blurEnabled: true
                blurMax: 36
                blur: root.passwordText.length > 0 ? 0.62 : 0.45
                autoPaddingEnabled: false

                Behavior on blur {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutQuint
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(Core.Theme.backgroundDark.r, Core.Theme.backgroundDark.g, Core.Theme.backgroundDark.b, wallpaperBg.status === Image.Ready ? 0.32 : 0.92) }
                    GradientStop { position: 0.55; color: Qt.rgba(Core.Theme.backgroundDark.r, Core.Theme.backgroundDark.g, Core.Theme.backgroundDark.b, wallpaperBg.status === Image.Ready ? 0.46 : 0.96) }
                    GradientStop { position: 1.0; color: Qt.rgba(Core.Theme.backgroundDark.r, Core.Theme.backgroundDark.g, Core.Theme.backgroundDark.b, wallpaperBg.status === Image.Ready ? 0.68 : 1.0) }
                }
            }

            Image {
                anchors.fill: parent
                source: Core.Theme.glassGrainSource
                fillMode: Image.Tile
                opacity: 0.035
                smooth: false
            }

            MouseArea {
                anchors.fill: parent
                onClicked: passwordInput.forceActiveFocus()
            }

            onVisibleChanged: {
                if (surface.visible)
                    focusTimer.restart();
            }

            Timer {
                id: focusTimer
                interval: 40
                onTriggered: {
                    if (surface.visible)
                        passwordInput.forceActiveFocus();
                }
            }

            Connections {
                target: root
                function onRefocusRequested() {
                    passwordInput.text = "";
                    focusTimer.restart();
                }
            }

            // 1. Unified Left Stack: Hero Clock, Date/User, Braille Cat & Password Box
            Column {
                id: leftZone
                anchors.left: parent.left
                anchors.leftMargin: Math.round(parent.width * 0.08)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -12
                spacing: 20

                Column {
                    spacing: 4

                    Row {
                        spacing: 0

                        Repeater {
                            model: surface.timeStr.length

                            delegate: Item {
                                required property int index
                                readonly property string ch: surface.timeStr.charAt(index)

                                width: ch === "1" ? 60 : (ch === ":" ? 32 : 88)
                                height: 140

                                Text {
                                    anchors.centerIn: parent
                                    text: parent.ch
                                    font.family: "Ndot 57"
                                    font.pixelSize: 136
                                    color: parent.ch === ":" ? Core.Theme.accent : Core.Theme.foreground
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }

                        Item {
                            width: meridiemText.implicitWidth + 10
                            height: 140

                            Text {
                                id: meridiemText
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 24
                                text: surface.meridiemStr
                                font.family: "Ndot 57"
                                font.pixelSize: 28
                                color: Core.Theme.foregroundMuted
                            }
                        }
                    }

                    Text {
                        text: surface.dateStr
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: 15
                        color: Core.Theme.foregroundMuted
                    }

                    Text {
                        text: (root.currentUser + "@" + root.hostName).toLowerCase()
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: 13
                        color: Core.Theme.foregroundFaint
                    }
                }

                // Original hyprlock Braille cat (font_size: 14) + 5-fail speech bubble
                Item {
                    width: catArt.implicitWidth
                    height: catArt.implicitHeight

                    Text {
                        id: catArt
                        visible: true
                        text: root.asciiCat
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignLeft
                        font.family: "JetBrainsMono Nerd Font Mono"
                        font.pixelSize: 14
                        lineHeight: 1.0
                        opacity: 0.94
                        color: root.showFailure ? Core.Theme.error : (root.passwordText.length > 0 ? Core.Theme.accent : Core.Theme.foreground)

                        Behavior on color {
                            ColorAnimation {
                                duration: 180
                            }
                        }
                    }

                    // Speech bubble to the left of the cat after 5 failed attempts
                    Item {
                        id: catBubble
                        anchors.right: catArt.left
                        anchors.rightMargin: 14
                        anchors.top: catArt.top
                        anchors.topMargin: 4
                        width: bubbleText.implicitWidth + 20
                        height: bubbleText.implicitHeight + 14
                        opacity: root.showAngwyBubble ? 1.0 : 0.0
                        visible: opacity > 0.01

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 250
                                easing.type: Easing.OutQuint
                            }
                        }

                        Components.Glass {
                            anchors.fill: parent
                            radius: 4
                            strength: 1.0
                        }

                        Image {
                            anchors.fill: parent
                            source: Core.Theme.glassGrainSource
                            fillMode: Image.Tile
                            opacity: 0.03
                            smooth: false
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 4
                            color: "transparent"
                            border.width: 1
                            border.color: Qt.rgba(Core.Theme.error.r, Core.Theme.error.g, Core.Theme.error.b, 0.55)
                        }

                        Text {
                            id: bubbleText
                            anchors.centerIn: parent
                            text: "dont make me\nangwy"
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: 12
                            color: Core.Theme.error
                            horizontalAlignment: Text.AlignHCenter
                        }

                        // Right-pointing speech tail aimed at the cat
                        Canvas {
                            anchors.left: parent.right
                            anchors.leftMargin: -1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 10
                            antialiasing: true

                            readonly property color fillCol: Qt.rgba(Core.Theme.background.r, Core.Theme.background.g, Core.Theme.background.b, Core.Theme.glassOpacity)
                            readonly property color strokeCol: Qt.rgba(Core.Theme.error.r, Core.Theme.error.g, Core.Theme.error.b, 0.55)

                            onFillColChanged: requestPaint()
                            onStrokeColChanged: requestPaint()

                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                ctx.clearRect(0, 0, width, height);
                                ctx.beginPath();
                                ctx.moveTo(0, 0);
                                ctx.lineTo(width, height / 2);
                                ctx.lineTo(0, height);
                                ctx.closePath();
                                ctx.fillStyle = fillCol;
                                ctx.fill();
                                ctx.beginPath();
                                ctx.moveTo(0, 0);
                                ctx.lineTo(width, height / 2);
                                ctx.lineTo(0, height);
                                ctx.strokeStyle = strokeCol;
                                ctx.lineWidth = 1;
                                ctx.stroke();
                            }
                        }
                    }
                }

                // Minimal 320x46 4px Glass Password Box directly under the cat
                Column {
                    spacing: 6

                    Item {
                        width: 320
                        height: 46

                        Item {
                            id: passwordBoxWrapper
                            width: parent.width
                            height: parent.height
                            x: 0

                            Connections {
                                target: root
                                function onShakeNonceChanged() {
                                    if (root.shakeNonce > 0)
                                        shakeAnim.restart();
                                }
                            }

                            SequentialAnimation {
                                id: shakeAnim
                                NumberAnimation { target: passwordBoxWrapper; property: "x"; to: -10; duration: 42; easing.type: Easing.OutCubic }
                                NumberAnimation { target: passwordBoxWrapper; property: "x"; to: 10; duration: 42; easing.type: Easing.OutCubic }
                                NumberAnimation { target: passwordBoxWrapper; property: "x"; to: -7; duration: 42; easing.type: Easing.OutCubic }
                                NumberAnimation { target: passwordBoxWrapper; property: "x"; to: 7; duration: 42; easing.type: Easing.OutCubic }
                                NumberAnimation { target: passwordBoxWrapper; property: "x"; to: 0; duration: 42; easing.type: Easing.OutCubic }
                            }

                            Components.Glass {
                                anchors.fill: parent
                                radius: 4
                                strength: 1.0
                            }

                            Image {
                                anchors.fill: parent
                                source: Core.Theme.glassGrainSource
                                fillMode: Image.Tile
                                opacity: 0.03
                                smooth: false
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: "transparent"
                                border.width: 1
                                border.color: root.showFailure ? Core.Theme.error : (passwordInput.activeFocus ? Core.Theme.accent : surface.subtleBorder)

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: 150
                                    }
                                }
                            }

                            Item {
                                id: inputArea
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 38
                                clip: true

                                TextInput {
                                    id: passwordInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: TextInput.AlignLeft
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    color: Core.Theme.foreground
                                    selectionColor: Core.Theme.accent
                                    font.family: Core.Theme.fontFamily
                                    font.pixelSize: 15
                                    enabled: !root.authenticating
                                    text: root.passwordText
                                    cursorDelegate: Item {}

                                    onTextEdited: {
                                        root.passwordText = text;
                                        if (root.showFailure) {
                                            root.showFailure = false;
                                            root.statusMessage = "";
                                        }
                                    }

                                    Keys.onReturnPressed: root.submitPassword()
                                    Keys.onEnterPressed: root.submitPassword()
                                    Keys.onEscapePressed: {
                                        root.passwordText = "";
                                        root.showFailure = false;
                                        root.statusMessage = "";
                                    }
                                }

                                // Retro PowerShell blinking underscore cursor
                                Text {
                                    id: psUnderscoreCursor
                                    x: passwordInput.cursorRectangle.x
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: 2
                                    visible: passwordInput.activeFocus && !root.authenticating
                                    text: "_"
                                    font.family: Core.Theme.fontFamily
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                    color: Core.Theme.accent

                                    SequentialAnimation on opacity {
                                        running: passwordInput.activeFocus && !root.authenticating
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 1.0; duration: 0 }
                                        PauseAnimation { duration: 500 }
                                        NumberAnimation { to: 0.0; duration: 0 }
                                        PauseAnimation { duration: 500 }
                                    }
                                }

                                Text {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: passwordInput.text.length === 0
                                    text: "Enter password"
                                    font.family: Core.Theme.fontFamily
                                    font.pixelSize: 13
                                    color: Core.Theme.foregroundFaint
                                }
                            }

                            // Minimal borderless inline return trigger
                            Item {
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24
                                height: 24

                                Text {
                                    anchors.centerIn: parent
                                    text: root.authenticating ? Core.Icons.spinner : "↵"
                                    font.family: root.authenticating ? Core.Theme.iconFont : Core.Theme.fontFamily
                                    font.pixelSize: 14
                                    font.weight: Font.Bold
                                    color: passwordInput.text.length > 0 ? Core.Theme.accent : Core.Theme.foreground
                                    opacity: root.authenticating ? 0.85 : (submitMouse.containsMouse ? 1.0 : (passwordInput.text.length > 0 ? 0.9 : 0.35))
                                    scale: submitMouse.pressed ? 0.88 : 1.0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: 140
                                        }
                                    }

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: 140
                                        }
                                    }

                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: 100
                                            easing.type: Easing.OutQuint
                                        }
                                    }
                                }

                                MouseArea {
                                    id: submitMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.submitPassword()
                                }
                            }
                        }
                    }

                    Text {
                        width: 320
                        height: 20
                        visible: true
                        opacity: (root.showFailure && root.statusMessage !== "") ? 1.0 : 0.0
                        text: root.statusMessage
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: 11
                        color: Core.Theme.error
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.OutQuint
                            }
                        }
                    }
                }
            }

            // 2. Top-Right Media Dock (Any active MPRIS player including Firefox/Chromium YouTube)
            Item {
                id: mediaDock
                visible: surface.mediaAvailable
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 28
                width: 344
                height: 72
                z: 2

                Components.Glass {
                    anchors.fill: parent
                    radius: 4
                    strength: 1.0
                }

                Image {
                    anchors.fill: parent
                    source: Core.Theme.glassGrainSource
                    fillMode: Image.Tile
                    opacity: 0.03
                    smooth: false
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: surface.subtleBorder
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 50
                        Layout.preferredHeight: 50
                        radius: 4
                        color: Qt.rgba(Core.Theme.surface.r, Core.Theme.surface.g, Core.Theme.surface.b, 0.75)
                        clip: true

                        Image {
                            id: artImg
                            anchors.fill: parent
                            source: surface.mediaArtUrl
                            fillMode: Image.PreserveAspectCrop
                            visible: surface.mediaArtUrl !== "" && status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !artImg.visible
                            text: Core.Icons.musicNote
                            font.family: Core.Theme.iconFont
                            font.pixelSize: Core.Theme.iconSizeMedium
                            color: Core.Theme.accent
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            width: parent.width
                            text: surface.mediaTitle
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSize
                            font.weight: Font.DemiBold
                            color: Core.Theme.foreground
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            text: surface.mediaArtist
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall
                            color: Core.Theme.foregroundMuted
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        spacing: 4

                        Repeater {
                            model: [
                                { icon: "󰒮", enabled: surface.canPrev, fn: function () { if (surface.activePlayer) surface.activePlayer.previous(); } },
                                { icon: surface.mediaPlaying ? "󰏤" : "󰐊", enabled: surface.canToggle, fn: function () { if (surface.activePlayer) surface.activePlayer.togglePlaying(); } },
                                { icon: "󰒭", enabled: surface.canNext, fn: function () { if (surface.activePlayer) surface.activePlayer.next(); } }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                width: 28
                                height: 28
                                radius: 4
                                color: mediaBtnMouse.containsMouse ? Core.Theme.surfaceHover : "transparent"
                                opacity: modelData.enabled ? 1.0 : 0.35
                                scale: mediaBtnMouse.pressed ? 0.90 : 1.0

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                    }
                                }

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: 100
                                        easing.type: Easing.OutQuint
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    font.family: Core.Theme.iconFont
                                    font.pixelSize: Core.Theme.iconSize
                                    color: Core.Theme.foreground
                                }

                                MouseArea {
                                    id: mediaBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: modelData.enabled
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modelData.fn()
                                }
                            }
                        }
                    }
                }
            }

            // 3. Right-Side Privacy-Safe Grouped Notification Stack (Between Media Dock & Power Pill)
            ListView {
                id: notifStack
                visible: surface.groupedNotifications.length > 0
                anchors.right: parent.right
                anchors.rightMargin: 28
                anchors.top: mediaDock.visible ? mediaDock.bottom : parent.top
                anchors.topMargin: mediaDock.visible ? 16 : 28
                anchors.bottom: powerPill.top
                anchors.bottomMargin: 16
                width: 344
                spacing: 8
                clip: true
                interactive: count > 4
                z: 2

                model: surface.groupedNotifications

                delegate: Item {
                    required property var modelData
                    width: notifStack.width
                    height: 54

                    Components.Glass {
                        anchors.fill: parent
                        radius: 4
                        strength: 1.0
                    }

                    Image {
                        anchors.fill: parent
                        source: Core.Theme.glassGrainSource
                        fillMode: Image.Tile
                        opacity: 0.03
                        smooth: false
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: "transparent"
                        border.width: 1
                        border.color: surface.subtleBorder
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12

                        Rectangle {
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            radius: 4
                            color: Qt.rgba(Core.Theme.surface.r, Core.Theme.surface.g, Core.Theme.surface.b, 0.75)
                            clip: true

                            Image {
                                id: appIconImg
                                anchors.fill: parent
                                anchors.margins: 5
                                source: modelData.appIcon !== "" ? Quickshell.iconPath(modelData.appIcon, true) : ""
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                visible: source !== "" && status === Image.Ready
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !appIconImg.visible
                                text: Core.Icons.forApp(modelData.appName)
                                font.family: Core.Theme.iconFont
                                font.pixelSize: 16
                                color: Core.Theme.accent
                            }
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                width: parent.width
                                text: modelData.appName
                                font.family: Core.Theme.fontFamily
                                font.pixelSize: Core.Theme.fontSize
                                font.weight: Font.DemiBold
                                color: Core.Theme.foreground
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: "NOTIFICATION"
                                font.family: Core.Theme.fontFamily
                                font.pixelSize: 10
                                font.letterSpacing: 0.8
                                color: Core.Theme.foregroundMuted
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: Math.max(24, countLabel.implicitWidth + 12)
                            Layout.preferredHeight: 22
                            radius: 4
                            color: Core.Theme.accent

                            Text {
                                id: countLabel
                                anchors.centerIn: parent
                                text: String(modelData.count)
                                font.family: Core.Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Core.Theme.accentForeground
                            }
                        }
                    }
                }
            }

            // 4. Bottom Transparent Cava Audio Visualizer
            Item {
                id: cavaDock
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                anchors.left: parent.left
                anchors.leftMargin: 28
                anchors.right: parent.right
                anchors.rightMargin: surface.audioActive ? 28 : 96
                height: 124
                z: 1
                opacity: surface.mediaPlaying ? 0.75 : 0.0
                visible: opacity > 0.01

                Behavior on opacity {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on anchors.rightMargin {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                Row {
                    anchors.fill: parent
                    spacing: 4

                    Repeater {
                        model: root.cavaBarCount

                        delegate: Item {
                            required property int index
                            readonly property real level: (root.cavaValues[index] !== undefined) ? root.cavaValues[index] : 0.0

                            width: Math.max(2, (cavaDock.width - (root.cavaBarCount - 1) * 4) / root.cavaBarCount)
                            height: cavaDock.height

                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: Math.max(5, Math.round(parent.level * parent.height))
                                radius: 2

                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Core.Theme.accentActive }
                                    GradientStop { position: 1.0; color: Core.Theme.accent }
                                }

                                Behavior on height {
                                    NumberAnimation {
                                        duration: 75
                                        easing.type: Easing.OutQuad
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 4. Bottom-Right Power Pill (Lifts Above Cava on Audio, Uniform 18px Icons, Clean Spacing)
            Item {
                id: powerPill
                anchors.bottom: parent.bottom
                anchors.bottomMargin: surface.audioActive ? 150 : 28
                anchors.right: parent.right
                anchors.rightMargin: 28
                height: 46
                implicitWidth: powerHover.hovered ? (powerActionsRow.implicitWidth + 14) : 46
                width: implicitWidth
                clip: true
                z: 2

                Behavior on anchors.bottomMargin {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on implicitWidth {
                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                HoverHandler {
                    id: powerHover
                }

                Components.Glass {
                    anchors.fill: parent
                    radius: 4
                    strength: 1.0
                }

                // Default light-blue accent tint
                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: Qt.rgba(Core.Theme.accent.r, Core.Theme.accent.g, Core.Theme.accent.b, 0.22)
                    border.width: 1
                    border.color: Qt.rgba(Core.Theme.accent.r, Core.Theme.accent.g, Core.Theme.accent.b, 0.45)
                }

                Image {
                    anchors.fill: parent
                    source: Core.Theme.glassGrainSource
                    fillMode: Image.Tile
                    opacity: 0.03
                    smooth: false
                }

                // Compact idle icon pinned on the right (46x46)
                Item {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 46
                    height: 46
                    visible: !powerHover.hovered && powerPill.width < 64

                    PixelIcon {
                        anchors.centerIn: parent
                        kind: "power"
                        color: Core.Theme.accent
                    }
                }

                // Expanded horizontal actions: labels on the left, pixel icons on the right
                Row {
                    id: powerActionsRow
                    anchors.right: parent.right
                    anchors.rightMargin: 7
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    opacity: powerHover.hovered ? 1.0 : 0.0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: 160
                            easing.type: Easing.OutCubic
                        }
                    }

                    Repeater {
                        model: [
                            { kind: "suspend", label: "Suspend", accent: false, cmd: ["systemctl", "suspend"] },
                            { kind: "reboot", label: "Reboot", accent: false, cmd: ["systemctl", "reboot"] },
                            { kind: "power", label: "Power Off", accent: true, cmd: ["systemctl", "poweroff"] }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            height: 34
                            width: btnContent.implicitWidth + 24
                            radius: 4
                            color: modelData.accent
                                   ? (btnMouse.containsMouse ? Qt.rgba(Core.Theme.accent.r, Core.Theme.accent.g, Core.Theme.accent.b, 0.36) : Qt.rgba(Core.Theme.accent.r, Core.Theme.accent.g, Core.Theme.accent.b, 0.16))
                                   : (btnMouse.containsMouse ? Core.Theme.surfaceGlassHover : "transparent")
                            scale: btnMouse.pressed ? 0.94 : 1.0

                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                }
                            }

                            Behavior on scale {
                                NumberAnimation {
                                    duration: 100
                                    easing.type: Easing.OutQuint
                                }
                            }

                            Row {
                                id: btnContent
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    text: modelData.label
                                    font.family: Core.Theme.fontFamily
                                    font.pixelSize: 12
                                    color: modelData.accent ? Core.Theme.accent : Core.Theme.foreground
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                PixelIcon {
                                    kind: modelData.kind
                                    color: modelData.accent ? Core.Theme.accent : Core.Theme.foreground
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: btnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Quickshell.execDetached(modelData.cmd)
                            }
                        }
                    }
                }
            }
        }
    }
}
