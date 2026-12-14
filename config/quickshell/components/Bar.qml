import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import Quickshell
import Quickshell.Wayland

import "../core" as Core
import "../modules" as Modules
import "../services" as Services

// The one PanelWindow for the bar and the launcher popups.
//
// A single `surface` morphs between three states:
//
//   normal pill   ->  contentWidth  x pillHeight,  fully rounded
//   OSD pill      ->  osdWidth      x pillHeight,  fully rounded
//   popup         ->  cardWidth     x viewHeight,  radiusLarge
//
// Only that surface animates. The window itself is a fixed tall box so the popup
// has somewhere to live, and its exclusive zone stays at pill height so the
// workspace gap never moves.

PanelWindow {
    id: root

    anchors {
        top: true
        left: true
        right: true
    }

    margins.top: Core.Theme.barMarginTop

    // Fixed, and deliberately never animated: tall enough for the largest
    // launcher plus the pill above it. Animating this would move the reserved
    // area and shove windows around on every popup.
    implicitHeight: root.launcherOpen ? (root.surfaceTop + Core.Theme.launcherMaxHeight + 40) : ((root.mediaDrawerOpen || surface.height > Core.Theme.pillHeight + 2) ? (Core.Theme.pillHeight + 96) : 52)

    property bool screenAvailable: true

    color: "transparent"

    visible: root.screenAvailable

    // Independent of implicitHeight, so a tall window still only reserves the
    // pill. Unchanged from before so the gap stays exactly where it was.
    // Exact gap math:
    // barTopOffset (4 + 1) + collapsedPillHeight (37) + bottomBorder (1) = 43px.
    // Total gap between two tiled windows is 2 * gaps_in (2 * 3 = 6px).
    // With Hyprland applying gaps_out (8px) below exclusiveZone: (43 + 6) - 8 = 41.
    exclusiveZone: 41

    WlrLayershell.namespace: "sunflower-bar"

    // Keyboard while a launcher is up or the Pomodoro DONE banner is active.
    WlrLayershell.keyboardFocus: (root.launcherOpen || root.pomodoroDoneActive) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Where the surface sits inside the window. Reproduces the old geometry: the
    // pill used to be centred in a (pillHeight + 20) window.
    readonly property int surfaceTop: 1

    // Launchers

    readonly property var launchers: [appLauncher, wallpaperPicker, themePicker, clipboardView, emojiPicker, pomodoroPopup]

    readonly property var activeLauncher: {
        const list = root.launchers;

        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].open)
                return list[i];
        }

        return null;
    }

    readonly property bool launcherOpen: root.activeLauncher !== null

    // While a launcher is open the whole window takes input, so clicking beside
    // the popup still dismisses it. Otherwise only the pill is clickable and
    // everything else passes through to the desktop.
    property Region surfaceRegion: Region {
        item: surfaceBorder
    }

    mask: root.launcherOpen ? null : root.surfaceRegion

    // Reveal state

    // Only the module popups (network, bluetooth, battery, audio, calendar,
    // notifications) hold the bar open. Their cards are anchored under the icon
    // that spawned them, so that icon has to stay on screen.
    //
    // Launcher ids are filtered out here rather than leaning on `launcherOpen`.
    // That value is derived through the launcher items, so it settles one pass
    // later than `PopupManager.current` - long enough for the bar to start
    // expanding before the popup takes the surface over.
    readonly property bool modulePopupOpen: {
        const id = Core.PopupManager.current;

        if (id === "")
            return false;

        const list = root.launchers;

        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].launcherId === id)
                return false;
        }

        return true;
    }

    readonly property bool wantExpanded: !root.launcherOpen && (surfaceHover.hovered || mediaDrawer.isDragging || root.modulePopupOpen)

    property bool expanded: false

    onWantExpandedChanged: {
        if (root.wantExpanded) {
            collapseTimer.stop();
            root.expanded = true;
            return;
        }

        collapseTimer.restart();
    }

    Timer {
        id: collapseTimer

        interval: Core.Theme.barCollapseDelay
        repeat: false

        onTriggered: root.expanded = root.wantExpanded
    }

    // 0 = collapsed
    // 1 = fully expanded
    property real reveal: root.expanded ? 1.0 : 0.0

    Behavior on reveal {
        NumberAnimation {
            // Instant while a launcher is up. `onLauncherOpenChanged` clears
            // `expanded` the moment a popup appears, and that drop must not be
            // visible: an expanded bar shrinking underneath the growing card is
            // exactly the intermediate state we never want.
            duration: root.launcherOpen ? 0 : (root.expanded ? Core.Theme.barRevealDuration : Core.Theme.barHideDuration)
            easing.type: Easing.OutQuint
        }
    }

    // Popup takeover
    //
    // A popup always grows out of the normal pill, never out of the expanded bar.

    // True for one pass of the event loop when a launcher opens. While it is set
    // the surface is snapped back to pill geometry unanimated, so the morph has
    // the pill as its starting point even if the bar happened to be hovered open
    // a moment earlier.
    property bool fromPill: false

    // The surface has to keep animating for a moment after `launcherOpen` goes
    // false, otherwise the card would snap to the pill instead of shrinking into
    // it.
    property bool closing: false

    function releasePill() {
        root.fromPill = false;
    }

    onLauncherOpenChanged: {
        // No collapse delay and no collapse animation: the expanded bar is gone
        // before the popup draws a single frame.
        collapseTimer.stop();
        root.expanded = false;

        if (root.launcherOpen) {
            closeTimer.stop();
            root.closing = false;

            root.fromPill = true;
            Qt.callLater(root.releasePill);
            return;
        }

        root.fromPill = false;
        root.closing = true;
        closeTimer.restart();
    }

    Timer {
        id: closeTimer

        interval: Core.Theme.barRevealDuration

        onTriggered: root.closing = false
    }

    readonly property bool modulesVisible: root.reveal > 0.012 && !root.launcherOpen

    Binding {
        target: Services.SystemStatsService
        property: "active"
        value: root.modulesVisible || Core.PopupManager.isOpen("perf")
    }

    // OSD takeover

    readonly property bool osd: Core.OsdController.active && !root.expanded && !root.launcherOpen

    property real osdMix: root.osd ? 1.0 : 0.0

    Behavior on osdMix {
        NumberAnimation {
            // Snapped for the same reason as `reveal`: the pill a popup grows out
            // of has to be the normal pill, not a half-faded OSD readout.
            duration: root.launcherOpen ? 0 : Core.Theme.barRevealDuration
            easing.type: Easing.OutQuint
        }
    }

    // Track-change banner (ytm-rs only)

    property bool trackInitialized: false
    property string lastTrackKey: ""
    property bool showTrackBanner: false

    readonly property string currentTrackKey: (Services.MprisService.available && Services.MprisService.title !== "")
        ? (Services.MprisService.title + "|" + Services.MprisService.artist)
        : ""

    function checkTrackBanner() {
        if (!root.trackInitialized) {
            if (root.currentTrackKey !== "") {
                root.lastTrackKey = root.currentTrackKey;
                root.trackInitialized = true;
            }
            return;
        }

        if (root.currentTrackKey !== "" && root.currentTrackKey !== root.lastTrackKey) {
            root.lastTrackKey = root.currentTrackKey;
            if (!root.expanded && !root.launcherOpen && !root.osd && Services.MprisService.playing) {
                root.showTrackBanner = true;
                trackBannerTimer.restart();
            }
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: false
        onTriggered: {
            if (!root.trackInitialized) {
                root.lastTrackKey = root.currentTrackKey;
                root.trackInitialized = true;
            }
        }
    }

    Timer {
        id: trackBannerTimer
        interval: 1500
        repeat: false
        onTriggered: root.showTrackBanner = false
    }

    onCurrentTrackKeyChanged: root.checkTrackBanner()

    Connections {
        target: Services.MprisService
        function onPlayingChanged() {
            if (Services.MprisService.playing)
                root.checkTrackBanner();
        }
    }

    onExpandedChanged: {
        if (root.expanded) {
            trackBannerTimer.stop();
            root.showTrackBanner = false;
        }
    }

    onOsdChanged: {
        if (root.osd) {
            trackBannerTimer.stop();
            root.showTrackBanner = false;
        }
    }

    readonly property bool greetingBannerActive: Core.OsdController.greetingActive && !root.expanded && !root.launcherOpen && !root.osd

    readonly property bool trackBannerActive: (root.showTrackBanner || root.greetingBannerActive) && !root.expanded && !root.launcherOpen && !root.osd

    property real bannerMix: root.trackBannerActive ? 1.0 : 0.0

    Behavior on bannerMix {
        NumberAnimation {
            duration: root.launcherOpen ? 0 : 160
            easing.type: Easing.OutQuint
        }
    }

    // Pomodoro island states (under-pill progress, phase flash alert, DONE expansion)

    readonly property bool pomodoroRunningPhase: Services.PomodoroService.showProgressBar

    readonly property bool pomodoroDoneActive: Services.PomodoroService.hasActiveAlert && !root.expanded && !root.launcherOpen && !root.osd

    property real doneMix: root.pomodoroDoneActive ? 1.0 : 0.0

    Behavior on doneMix {
        NumberAnimation {
            duration: root.launcherOpen ? 0 : Core.Theme.barRevealDuration
            easing.type: Easing.OutQuint
        }
    }

    property real pomodoroFlashAlpha: 0.0

    SequentialAnimation {
        id: pomodoroFlashAnim
        loops: 3

        NumberAnimation {
            target: root
            property: "pomodoroFlashAlpha"
            from: 0.0
            to: 1.0
            duration: 160
            easing.type: Easing.OutQuad
        }

        NumberAnimation {
            target: root
            property: "pomodoroFlashAlpha"
            from: 1.0
            to: 0.0
            duration: 240
            easing.type: Easing.InQuad
        }
    }

    onPomodoroDoneActiveChanged: {
        if (root.pomodoroDoneActive) {
            Qt.callLater(function () {
                doneFocusScope.forceActiveFocus();
            });
        }
    }

    Connections {
        target: Services.PomodoroService
        function onFlashTriggerChanged() {
            pomodoroFlashAnim.restart();
        }
    }

    readonly property real wingWidth: Math.max(leftWing.implicitWidth, rightWing.implicitWidth)

    readonly property real expandedBarWidth: Math.min(root.width > 0 ? root.width - 16 : 1900, clockModule.implicitWidth + (root.wingWidth * 2) + 32)

    readonly property real baseCollapsedWidth: clockModule.implicitWidth + 20

    property real bannerWidth: Math.min(320, trackBanner.implicitWidth + 24)

    Behavior on bannerWidth {
        NumberAnimation {
            duration: root.launcherOpen ? 0 : 180
            easing.type: Easing.OutQuint
        }
    }

    readonly property real collapsedBarWidth: root.baseCollapsedWidth + (root.bannerWidth - root.baseCollapsedWidth) * root.bannerMix

    readonly property real normalBarWidth: root.collapsedBarWidth + (root.expandedBarWidth - root.collapsedBarWidth) * root.reveal

    readonly property real barWithOsdWidth: root.normalBarWidth + (osdView.implicitWidth + 24 - root.normalBarWidth) * root.osdMix

    readonly property real doneWidth: Math.max(224, Math.min(580, pomodoroDoneView.implicitWidth + 44))

    readonly property real doneHeight: Core.Theme.pillHeight + 12

    readonly property real barContentWidth: root.barWithOsdWidth + (root.doneWidth - root.barWithOsdWidth) * root.doneMix

    // Surface geometry
    //
    // One target per dimension, so there is exactly one animation on each and
    // nothing competes.

    // Bar shape until the pill snap has been released, so opening a launcher
    // reads pill -> card and never bar -> card.
    readonly property bool popupShape: root.launcherOpen && !root.fromPill

    readonly property bool mediaDrawerOpen: root.expanded && !root.launcherOpen && !root.osd && Services.MprisService.available && (Services.MprisService.playing || Services.MprisService.title !== "")

    readonly property real drawerWidth: Math.max(root.expandedBarWidth, 350)

    readonly property real drawerHeight: Core.Theme.pillHeight + 82

    readonly property real targetWidth: root.popupShape ? root.activeLauncher.cardWidth : (root.mediaDrawerOpen ? Math.max(root.barContentWidth, root.collapsedBarWidth + (root.drawerWidth - root.collapsedBarWidth) * root.reveal) : root.barContentWidth)

    readonly property real barTargetHeight: Core.Theme.pillHeight + (root.doneHeight - Core.Theme.pillHeight) * root.doneMix

    readonly property real targetHeight: root.popupShape ? root.activeLauncher.viewHeight : (root.mediaDrawerOpen ? root.drawerHeight : root.barTargetHeight)

    readonly property real targetRadius: Core.Theme.radius

    // Zero while the surface is a bar.
    //
    // In bar state the width comes from `content.implicitWidth`, which `reveal`
    // is already animating. Animating the surface on top of that was a second
    // animation on the same dimension: the surface trailed its own content, and
    // because it clips, the modules were sliced against its edge while expanding
    // and then popped into view. That is the hover jitter.
    //
    // So `reveal` owns hover motion, and the Behaviors below own only the
    // pill <-> card morph and the launcher's live resize as results filter.
    readonly property int morphDuration: root.fromPill ? 0 : ((root.launcherOpen || root.closing) ? Core.Theme.barRevealDuration : 0)

    // OUTER BORDER RING

    Rectangle {
        id: surfaceBorder

        anchors.horizontalCenter: parent.horizontalCenter

        y: root.surfaceTop - Core.Theme.borderWidth

        width: surface.width + (Core.Theme.borderWidth * 2)

        height: surface.height + (Core.Theme.borderWidth * 2)

        radius: surface.radius + Core.Theme.borderWidth

        antialiasing: true

        color: "transparent"

        readonly property real accentRingMix: Math.max(root.pomodoroFlashAlpha, root.doneMix * 0.85)
        border.width: Core.Theme.borderWidth + (accentRingMix > 0.05 ? 1 : 0)
        border.color: accentRingMix > 0.01
            ? Qt.tint(Core.Theme.border, Qt.alpha(Core.Theme.accent, accentRingMix))
            : Core.Theme.border
    }

    // THE SURFACE

    Rectangle {
        id: surface

        anchors.horizontalCenter: parent.horizontalCenter

        y: root.surfaceTop

        width: root.targetWidth

        height: root.targetHeight

        radius: root.targetRadius

        color: "transparent"

        antialiasing: true

        clip: true

        Behavior on width {
            NumberAnimation {
                duration: root.morphDuration
                easing.type: Easing.OutQuint
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: (!root.launcherOpen && !root.closing) ? (root.mediaDrawerOpen ? Core.Theme.barRevealDuration : Core.Theme.barHideDuration) : root.morphDuration
                easing.type: Easing.OutQuint
            }
        }

        Behavior on radius {
            NumberAnimation {
                duration: root.morphDuration
                easing.type: Easing.OutCubic
            }
        }

        Glass {
            anchors.fill: parent
            radius: parent.radius
        }

        // Hover
        //
        // On the surface rather than a MouseArea, so it cannot swallow clicks
        // meant for the popup content inside it.
        HoverHandler {
            id: surfaceHover
        }

        // OSD READOUT

        BarOsd {
            id: osdView

            anchors.centerIn: parent

            opacity: root.osdMix

            visible: root.osdMix > 0.01 && !root.launcherOpen

            transform: Translate {
                y: (1.0 - root.osdMix) * 4
            }
        }

        // NORMAL BAR CONTENT (Dead-center clock + symmetric left/right wings)

        RowLayout {
            id: trackBanner

            anchors.centerIn: parent
            spacing: 8

            opacity: root.bannerMix * (1.0 - root.osdMix) * (1.0 - root.reveal)
            visible: opacity > 0.01 && !root.launcherOpen

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: 4
                color: Core.Theme.surface
                border.width: 1
                border.color: Core.Theme.border
                clip: true

                Image {
                    id: bannerCover
                    anchors.fill: parent
                    source: Core.OsdController.greetingActive ? "" : Services.MprisService.artUrl
                    sourceSize.width: 96
                    sourceSize.height: 96
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: !Core.OsdController.greetingActive && status === Image.Ready && source !== ""
                }

                Canvas {
                    id: unlockedIcon
                    anchors.centerIn: parent
                    visible: Core.OsdController.greetingActive
                    width: 14
                    height: 14
                    antialiasing: false

                    readonly property color iconColor: Core.Theme.accent
                    onIconColorChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        ctx.imageSmoothingEnabled = false;
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = iconColor;
                        const grid = [
                            "....######....",
                            "...##....##...",
                            "...##....##...",
                            "...##.........",
                            "...##.........",
                            "..............",
                            "..##########..",
                            "..##########..",
                            "..####..####..",
                            "..####..####..",
                            "..##########..",
                            "..##########..",
                            "..##########..",
                            ".............."
                        ];
                        for (let r = 0; r < grid.length; r++) {
                            const line = grid[r];
                            for (let c = 0; c < line.length; c++) {
                                if (line.charAt(c) === "#")
                                    ctx.fillRect(c, r, 1, 1);
                            }
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: !Core.OsdController.greetingActive && !bannerCover.visible
                    text: "\udb80\udf87"
                    color: Core.Theme.accent
                    font.family: Core.Theme.iconFont
                    font.pixelSize: 13
                }
            }

            Text {
                Layout.maximumWidth: 260
                text: Core.OsdController.greetingActive ? Core.OsdController.greetingText : Services.MprisService.title
                color: Core.Theme.text
                font.family: Core.Theme.fontFamily
                font.pixelSize: Core.Theme.fontSize
                font.weight: Font.Medium
                elide: Text.ElideRight
                renderType: Text.QtRendering
            }
        }

        Modules.Clock {
            id: clockModule

            anchors.top: parent.top
            anchors.topMargin: Math.round((Core.Theme.pillHeight - Core.Theme.moduleHeight) / 2)
            anchors.horizontalCenter: parent.horizontalCenter

            height: Core.Theme.moduleHeight
            reveal: root.reveal

            opacity: (1.0 - root.osdMix) * (1.0 - root.bannerMix) * (1.0 - root.doneMix)
            visible: opacity > 0.01 && !root.launcherOpen
        }

        // POMODORO COMPLETION ("DONE") EXPANSION
        FocusScope {
            id: doneFocusScope

            anchors.fill: parent
            focus: root.pomodoroDoneActive

            Keys.onEscapePressed: function (event) {
                if (root.pomodoroDoneActive) {
                    Services.PomodoroService.dismissDone();
                    event.accepted = true;
                }
            }

            RowLayout {
                id: pomodoroDoneView

                anchors.centerIn: parent
                spacing: 10

                opacity: root.doneMix
                visible: opacity > 0.01 && !root.launcherOpen

                Text {
                    id: doneLabelText
                    Layout.maximumWidth: 460
                    text: Services.PomodoroService.currentAlertText.length > 0 ? Services.PomodoroService.currentAlertText : "DONE"
                    color: Core.Theme.accent
                    font.family: "Ndot 57"
                    font.pixelSize: text.length > 18 ? 16 : 22
                    font.letterSpacing: text.length > 18 ? 1.2 : 2.5
                    elide: Text.ElideRight
                }

                Rectangle {
                    implicitWidth: escBadgeText.implicitWidth + 12
                    implicitHeight: 20
                    radius: 6
                    color: Core.Theme.surface
                    border.width: 1
                    border.color: Qt.alpha(Core.Theme.accent, 0.45)

                    Text {
                        id: escBadgeText
                        anchors.centerIn: parent
                        text: "ESC"
                        color: Core.Theme.textSecondary
                        font.family: Core.Theme.fontMono
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }
                }
            }
        }

        // POMODORO PHASE FLASH OVERLAY
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Qt.alpha(Core.Theme.accent, root.pomodoroFlashAlpha * 0.22)
            visible: root.pomodoroFlashAlpha > 0.01
            z: 6
        }

        // POMODORO UNDER-PILL PROGRESS BAR (clipped to exact pill curvature)
        Rectangle {
            id: pomodoroProgressMask
            anchors.fill: parent
            radius: surface.radius
            color: "white"
            visible: false
            layer.enabled: root.pomodoroRunningPhase && !root.launcherOpen
        }

        Item {
            anchors.fill: parent
            visible: root.pomodoroRunningPhase && !root.launcherOpen
            z: 7

            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: pomodoroProgressMask
            }

            Rectangle {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 3
                width: parent.width * Services.PomodoroService.progress
                color: Services.PomodoroService.pomodoroPhase === "focus" ? Core.Theme.accent : Core.Theme.accentHover

                Behavior on width {
                    NumberAnimation {
                        duration: 300
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        RowLayout {
            id: leftWing

            anchors.top: parent.top
            anchors.topMargin: Math.round((Core.Theme.pillHeight - Core.Theme.moduleHeight) / 2)
            anchors.right: clockModule.left
            anchors.rightMargin: 8

            spacing: 4

            opacity: (1.0 - root.osdMix) * root.reveal
            visible: root.modulesVisible && root.osdMix < 0.99

            Modules.Perf {
                id: perfModule

                Layout.preferredWidth: perfModule.implicitWidth
                Layout.preferredHeight: Core.Theme.moduleHeight
            }

            Separator {
                reveal: root.reveal
            }

            Modules.NotificationCenter {
                id: notificationCenter

                Layout.preferredWidth: 30
                Layout.preferredHeight: Core.Theme.moduleHeight
            }

            Separator {
                reveal: root.reveal
            }

            Modules.Volume {
                Layout.preferredWidth: 58
                Layout.preferredHeight: Core.Theme.moduleHeight
            }

            Separator {
                reveal: root.reveal
            }
        }

        RowLayout {
            id: rightWing

            anchors.top: parent.top
            anchors.topMargin: Math.round((Core.Theme.pillHeight - Core.Theme.moduleHeight) / 2)
            anchors.left: clockModule.right
            anchors.leftMargin: 8

            spacing: 4

            opacity: (1.0 - root.osdMix) * root.reveal
            visible: root.modulesVisible && root.osdMix < 0.99

            Separator {
                reveal: root.reveal
            }

            Modules.Network {
                Layout.preferredWidth: 30
                Layout.preferredHeight: Core.Theme.moduleHeight
            }

            Separator {
                reveal: root.reveal
            }

            Modules.Bluetooth {
                Layout.preferredWidth: 30
                Layout.preferredHeight: Core.Theme.moduleHeight
            }

            Separator {
                reveal: root.reveal
                available: Services.BatteryService.available
            }

            Modules.Battery {
                Layout.preferredWidth: 58
                Layout.preferredHeight: Core.Theme.moduleHeight
                visible: Services.BatteryService.available
            }

            Separator {
                reveal: root.reveal
            }

            Modules.Tray {
                id: tray

                barWindow: root

                Layout.preferredWidth: tray.implicitWidth
                Layout.preferredHeight: Core.Theme.moduleHeight
            }
        }

        // HOVER MEDIA DRAWER (ytm-rs)

        Item {
            id: mediaDrawer

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: Core.Theme.pillHeight
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 10

            property bool isDragging: false
            property real dragPosition: 0
            readonly property real displayPosition: isDragging ? dragPosition : Services.MprisService.position

            opacity: root.mediaDrawerOpen ? 1.0 : 0.0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation {
                    duration: Core.Theme.barRevealDuration
                    easing.type: Easing.OutQuint
                }
            }

            function fmtSec(sec) {
                const s = Math.max(0, Math.floor(sec || 0));
                const m = Math.floor(s / 60);
                const r = s % 60;
                return m + ":" + (r < 10 ? "0" + r : r);
            }

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Core.Theme.separator
            }

            RowLayout {
                anchors.fill: parent
                anchors.topMargin: 8
                spacing: 10

                // Cover art
                Rectangle {
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52
                    radius: Core.Theme.radiusSmall
                    color: Core.Theme.surface
                    border.width: 1
                    border.color: Core.Theme.border
                    clip: true

                    Image {
                        id: coverImg
                        anchors.fill: parent
                        source: Services.MprisService.artUrl
                        sourceSize.width: 128
                        sourceSize.height: 128
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: status === Image.Ready && source !== ""
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !coverImg.visible
                        text: "\udb80\udf87"
                        color: Core.Theme.accent
                        font.family: Core.Theme.iconFont
                        font.pixelSize: 22
                    }
                }

                // Track info + seek bar
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        text: Services.MprisService.title !== "" ? Services.MprisService.title : "Unknown Track"
                        color: Core.Theme.text
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: Core.Theme.fontSize
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        renderType: Text.QtRendering
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Services.MprisService.artist !== "" ? Services.MprisService.artist : "ytm-rs"
                        color: Core.Theme.textSecondary
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: Core.Theme.fontSizeSmall + 1
                        elide: Text.ElideRight
                        renderType: Text.QtRendering
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        spacing: 6

                        Text {
                            text: mediaDrawer.fmtSec(mediaDrawer.displayPosition)
                            color: Core.Theme.textMuted
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall
                            renderType: Text.QtRendering
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 14

                            Rectangle {
                                id: seekTrack
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 4
                                radius: 2
                                color: Core.Theme.surface

                                Rectangle {
                                    width: Services.MprisService.length > 0
                                        ? Math.max(0, Math.min(parent.width, parent.width * (mediaDrawer.displayPosition / Services.MprisService.length)))
                                        : 0
                                    height: parent.height
                                    radius: 2
                                    color: Core.Theme.accent
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: Services.MprisService.canSeek && Services.MprisService.length > 0
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                function clampedTarget(mx) {
                                    const ratio = Math.max(0, Math.min(1, mx / width));
                                    const maxSeek = Math.max(0, Services.MprisService.length - 0.5);
                                    return Math.min(maxSeek, ratio * Services.MprisService.length);
                                }

                                onPressed: mouse => {
                                    mediaDrawer.isDragging = true;
                                    Services.MprisService.dragging = true;
                                    mediaDrawer.dragPosition = clampedTarget(mouse.x);
                                }

                                onPositionChanged: mouse => {
                                    if (pressed)
                                        mediaDrawer.dragPosition = clampedTarget(mouse.x);
                                }

                                onReleased: mouse => {
                                    const target = clampedTarget(mouse.x);
                                    mediaDrawer.dragPosition = target;
                                    Services.MprisService.seek(target);
                                    mediaDrawer.isDragging = false;
                                    Services.MprisService.dragging = false;
                                }

                                onCanceled: {
                                    mediaDrawer.isDragging = false;
                                    Services.MprisService.dragging = false;
                                }
                            }
                        }

                        Text {
                            text: mediaDrawer.fmtSec(Services.MprisService.length)
                            color: Core.Theme.textMuted
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall
                            renderType: Text.QtRendering
                        }
                    }
                }

                // Controls
                RowLayout {
                    spacing: 4

                    Rectangle {
                        width: 26
                        height: 26
                        radius: Core.Theme.radiusSmall
                        color: prevMouse.containsMouse ? Core.Theme.surfaceHover : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\udb81\udcae"
                            color: Services.MprisService.canPrevious ? Core.Theme.text : Core.Theme.textMuted
                            font.family: Core.Theme.iconFont
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: prevMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.MprisService.previous()
                        }
                    }

                    Rectangle {
                        width: 28
                        height: 28
                        radius: Core.Theme.radiusSmall
                        color: playMouse.containsMouse ? Core.Theme.accentHover : Core.Theme.surface

                        Text {
                            anchors.centerIn: parent
                            text: Services.MprisService.playing ? "\udb80\udfe4" : "\udb81\udc0a"
                            color: Core.Theme.text
                            font.family: Core.Theme.iconFont
                            font.pixelSize: 16
                        }

                        MouseArea {
                            id: playMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.MprisService.toggle()
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: Core.Theme.radiusSmall
                        color: nextMouse.containsMouse ? Core.Theme.surfaceHover : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\udb81\udcad"
                            color: Services.MprisService.canNext ? Core.Theme.text : Core.Theme.textMuted
                            font.family: Core.Theme.iconFont
                            font.pixelSize: 15
                        }

                        MouseArea {
                            id: nextMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Services.MprisService.next()
                        }
                    }
                }
            }
        }

        // POPUP CONTENT
        //
        // The launchers live here instead of each owning a PanelWindow. They draw
        // content only: the background, border, radius and clipping all come from
        // the surface above.

        Item {
            id: popupLayer

            anchors.fill: parent

            visible: root.launcherOpen

            Modules.AppLauncher {
                id: appLauncher

                anchors.fill: parent
            }

            Modules.WallpaperPicker {
                id: wallpaperPicker

                anchors.fill: parent
            }

            Modules.ThemePicker {
                id: themePicker

                anchors.fill: parent
            }

            Modules.Clipboard {
                id: clipboardView

                anchors.fill: parent
            }

            Modules.EmojiPicker {
                id: emojiPicker

                anchors.fill: parent
            }

            Modules.PomodoroPopup {
                id: pomodoroPopup

                anchors.fill: parent
            }
        }
    }

    // Click-away dismiss while a launcher is open. Behind the surface, so popup
    // content is never blocked.
    MouseArea {
        anchors.fill: parent

        z: -1

        enabled: root.launcherOpen

        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onClicked: function (mouse) {
            const pt = mapToItem(surface, mouse.x, mouse.y);
            if (!surface.contains(pt))
                Core.PopupManager.close();
        }
    }

    component Separator: Item {
        id: sep

        property real reveal: 1.0

        property bool available: true

        readonly property color tint: Core.Theme.separator

        Layout.preferredWidth: 1

        Layout.preferredHeight: 18

        visible: sep.available && sep.reveal > 0.012

        opacity: sep.reveal * 0.9

        Rectangle {
            anchors.centerIn: parent

            width: 1

            height: parent.height

            antialiasing: true

            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: Qt.rgba(sep.tint.r, sep.tint.g, sep.tint.b, 0.0)
                }

                GradientStop {
                    position: 0.32
                    color: sep.tint
                }

                GradientStop {
                    position: 0.68
                    color: sep.tint
                }

                GradientStop {
                    position: 1.0
                    color: Qt.rgba(sep.tint.r, sep.tint.g, sep.tint.b, 0.0)
                }
            }
        }
    }
}
