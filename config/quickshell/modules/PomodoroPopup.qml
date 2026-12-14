import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../core" as Core
import "../services" as Services

// Pomodoro Setup & Control Popup inside the Dynamic Island

FocusScope {
    id: root

    property string launcherId: "pomodoro"
    readonly property bool open: Core.PopupManager.isOpen(root.launcherId)

    property int cardWidth: 480
    readonly property bool activeMode: Services.PomodoroService.phase === "focus" || Services.PomodoroService.phase === "rest"
    readonly property int viewHeight: root.activeMode ? 244 : 268

    // 0 = Focus duration, 1 = Rest duration, 2 = Cycles
    property int selectedField: 0

    function toggle() {
        if (Services.PomodoroService.phase === "done") {
            Services.PomodoroService.dismissDone();
            return;
        }
        Core.PopupManager.toggle(root.launcherId, 0, 0);
    }

    function show() {
        if (Services.PomodoroService.phase === "done")
            Services.PomodoroService.dismissDone();
        Core.PopupManager.open(root.launcherId, 0, 0);
    }

    function dismiss() {
        Core.PopupManager.close();
    }

    function adjustSelectedField(delta) {
        if (root.selectedField === 0)
            Services.PomodoroService.setFocusMinutes(Services.PomodoroService.focusMinutes + delta);
        else if (root.selectedField === 1)
            Services.PomodoroService.setRestMinutes(Services.PomodoroService.restMinutes + delta);
        else
            Services.PomodoroService.setTotalCycles(Services.PomodoroService.totalCycles + (delta > 0 ? 1 : -1));
    }

    onOpenChanged: {
        if (root.open) {
            if (Services.PomodoroService.phase === "done")
                Services.PomodoroService.dismissDone();
            Qt.callLater(function () {
                root.forceActiveFocus();
            });
        }
    }

    IpcHandler {
        target: "pomodoro"

        function toggle(): void {
            root.toggle();
        }

        function open(): void {
            root.show();
        }

        function start(): void {
            Services.PomodoroService.start();
            root.dismiss();
        }

        function reset(): void {
            Services.PomodoroService.reset();
        }
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Escape) {
            root.dismiss();
            event.accepted = true;
            return;
        }

        if (!root.activeMode) {
            const step = (event.modifiers & Qt.ShiftModifier) ? 5 : 1;

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Services.PomodoroService.start();
                root.dismiss();
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                root.selectedField = (root.selectedField + 1) % 3;
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                root.selectedField = (root.selectedField + 2) % 3;
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Up || event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
                root.adjustSelectedField(step);
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Down || event.key === Qt.Key_Minus) {
                root.adjustSelectedField(-step);
                event.accepted = true;
                return;
            }
        } else {
            if (event.key === Qt.Key_Space) {
                Services.PomodoroService.togglePause();
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_S) {
                Services.PomodoroService.skipPhase();
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_R) {
                Services.PomodoroService.reset();
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.dismiss();
                event.accepted = true;
                return;
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12
        visible: root.open

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: root.activeMode
                    ? (Services.PomodoroService.phase === "focus" ? "FOCUS" : "REST")
                    : "POMODORO"
                color: root.activeMode && Services.PomodoroService.phase === "rest"
                    ? Core.Theme.accentHover
                    : Core.Theme.text
                font.family: "Ndot 57"
                font.pixelSize: 18
                font.letterSpacing: 1.5
            }

            Rectangle {
                visible: root.activeMode
                implicitWidth: cycleBadge.implicitWidth + 14
                implicitHeight: 20
                radius: 10
                color: Qt.alpha(Core.Theme.accent, 0.16)
                border.width: 1
                border.color: Qt.alpha(Core.Theme.accent, 0.40)

                Text {
                    id: cycleBadge
                    anchors.centerIn: parent
                    text: "Cycle " + Services.PomodoroService.currentCycle + " / " + Services.PomodoroService.totalCycles
                    color: Core.Theme.accent
                    font.family: Core.Theme.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }

            Rectangle {
                visible: root.activeMode && !Services.PomodoroService.running
                implicitWidth: pausedLabel.implicitWidth + 14
                implicitHeight: 20
                radius: 10
                color: Qt.alpha(Core.Theme.warning, 0.16)
                border.width: 1
                border.color: Qt.alpha(Core.Theme.warning, 0.45)

                Text {
                    id: pausedLabel
                    anchors.centerIn: parent
                    text: "PAUSED"
                    color: Core.Theme.warning
                    font.family: Core.Theme.fontMono
                    font.pixelSize: 10
                    font.weight: Font.Bold
                }
            }

            Item {
                Layout.fillWidth: true
            }

            Text {
                text: root.activeMode ? "Space pause  ·  Esc close" : "←/→ field  ·  ↑/↓ adjust  ·  Enter start"
                color: Core.Theme.textMuted
                font.family: Core.Theme.fontFamily
                font.pixelSize: 11
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Core.Theme.separator
        }

        // SETUP VIEW
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: !root.activeMode

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Focus duration card
                DurationCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 112
                    title: "FOCUS"
                    subtitle: "Main"
                    valueText: Services.PomodoroService.focusMinutes + "m"
                    selected: root.selectedField === 0
                    accentColor: Core.Theme.accent
                    onSelectedClicked: root.selectedField = 0
                    onDeltaRequested: function (delta) {
                        root.selectedField = 0;
                        Services.PomodoroService.setFocusMinutes(Services.PomodoroService.focusMinutes + delta);
                    }
                }

                // Rest duration card
                DurationCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 112
                    title: "REST"
                    subtitle: "Break"
                    valueText: Services.PomodoroService.restMinutes + "m"
                    selected: root.selectedField === 1
                    accentColor: Core.Theme.accentHover
                    onSelectedClicked: root.selectedField = 1
                    onDeltaRequested: function (delta) {
                        root.selectedField = 1;
                        Services.PomodoroService.setRestMinutes(Services.PomodoroService.restMinutes + delta);
                    }
                }

                // Cycles count card
                DurationCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 112
                    title: "CYCLES"
                    subtitle: "Repeats"
                    valueText: Services.PomodoroService.totalCycles + "×"
                    selected: root.selectedField === 2
                    accentColor: Core.Theme.accentActive
                    onSelectedClicked: root.selectedField = 2
                    onDeltaRequested: function (delta) {
                        root.selectedField = 2;
                        Services.PomodoroService.setTotalCycles(Services.PomodoroService.totalCycles + delta);
                    }
                }
            }

            // Presets + Start
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                PresetChip {
                    label: "25 / 5 × 4"
                    active: Services.PomodoroService.focusMinutes === 25 && Services.PomodoroService.restMinutes === 5 && Services.PomodoroService.totalCycles === 4
                    onClicked: Services.PomodoroService.setPreset(25, 5, 4)
                }

                PresetChip {
                    label: "50 / 10 × 2"
                    active: Services.PomodoroService.focusMinutes === 50 && Services.PomodoroService.restMinutes === 10 && Services.PomodoroService.totalCycles === 2
                    onClicked: Services.PomodoroService.setPreset(50, 10, 2)
                }

                PresetChip {
                    label: "45 / 15 × 3"
                    active: Services.PomodoroService.focusMinutes === 45 && Services.PomodoroService.restMinutes === 15 && Services.PomodoroService.totalCycles === 3
                    onClicked: Services.PomodoroService.setPreset(45, 15, 3)
                }

                Item {
                    Layout.fillWidth: true
                }

                Rectangle {
                    implicitWidth: startText.implicitWidth + 24
                    implicitHeight: 34
                    radius: Core.Theme.radiusSmall
                    color: startMouse.containsMouse ? Core.Theme.accentHover : Core.Theme.accent

                    Text {
                        id: startText
                        anchors.centerIn: parent
                        text: "Start Focus"
                        color: Core.Theme.accentForeground
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        id: startMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Services.PomodoroService.start();
                            root.dismiss();
                        }
                    }
                }
            }
        }

        // ACTIVE / PAUSED VIEW
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            visible: root.activeMode

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 84

                Text {
                    anchors.centerIn: parent
                    text: Services.PomodoroService.formattedTime(Services.PomodoroService.remainingSeconds)
                    color: Services.PomodoroService.phase === "focus" ? Core.Theme.text : Core.Theme.accentHover
                    font.family: "Ndot 57"
                    font.pixelSize: 52
                    font.letterSpacing: 3
                }
            }

            // Progress bar
            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: Core.Theme.surface

                Rectangle {
                    height: parent.height
                    radius: 2
                    width: parent.width * Services.PomodoroService.progress
                    color: Services.PomodoroService.phase === "focus" ? Core.Theme.accent : Core.Theme.accentHover

                    Behavior on width {
                        NumberAnimation {
                            duration: 280
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ActionPill {
                    Layout.fillWidth: true
                    label: Services.PomodoroService.running ? "Pause" : "Resume"
                    primary: true
                    onClicked: Services.PomodoroService.togglePause()
                }

                ActionPill {
                    label: Services.PomodoroService.phase === "focus"
                        ? "Skip to Rest"
                        : (Services.PomodoroService.currentCycle < Services.PomodoroService.totalCycles ? "Next Cycle" : "Finish")
                    onClicked: Services.PomodoroService.skipPhase()
                }

                ActionPill {
                    label: "Reset"
                    onClicked: Services.PomodoroService.reset()
                }
            }
        }
    }

    component DurationCard: Rectangle {
        id: card

        property string title: ""
        property string subtitle: ""
        property string valueText: "25m"
        property bool selected: false
        property color accentColor: Core.Theme.accent

        signal selectedClicked
        signal deltaRequested(int delta)

        radius: Core.Theme.radiusSmall
        color: Core.Theme.surface
        border.width: card.selected ? 1.5 : 1
        border.color: card.selected ? card.accentColor : Core.Theme.border

        MouseArea {
            anchors.fill: parent
            onClicked: card.selectedClicked()
        }

        WheelHandler {
            onWheel: function (wheel) {
                const delta = wheel.angleDelta.y > 0 ? 1 : -1;
                card.deltaRequested(delta);
                wheel.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: card.title
                    color: card.selected ? card.accentColor : Core.Theme.textSecondary
                    font.family: "Ndot 57"
                    font.pixelSize: 12
                    font.letterSpacing: 1
                }

                Item {
                    Layout.fillWidth: true
                }

                Text {
                    text: card.subtitle
                    color: Core.Theme.textMuted
                    font.family: Core.Theme.fontFamily
                    font.pixelSize: 10
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4

                StepButton {
                    symbol: "−"
                    onClicked: card.deltaRequested(-1)
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.centerIn: parent
                        text: card.valueText
                        color: Core.Theme.text
                        font.family: "Ndot 57"
                        font.pixelSize: 24
                    }
                }

                StepButton {
                    symbol: "+"
                    onClicked: card.deltaRequested(1)
                }
            }
        }
    }

    component StepButton: Rectangle {
        id: btn

        property string symbol: "+"
        signal clicked

        implicitWidth: 26
        implicitHeight: 26
        radius: 7
        color: btnMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surfaceActive
        border.width: 1
        border.color: Core.Theme.border

        Text {
            anchors.centerIn: parent
            text: btn.symbol
            color: Core.Theme.text
            font.family: Core.Theme.fontMono
            font.pixelSize: 14
            font.weight: Font.Bold
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    component PresetChip: Rectangle {
        id: chip

        property string label: ""
        property bool active: false
        signal clicked

        implicitWidth: chipText.implicitWidth + 14
        implicitHeight: 28
        radius: 14
        color: chip.active
            ? Qt.alpha(Core.Theme.accent, 0.22)
            : (chipMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surface)
        border.width: 1
        border.color: chip.active ? Core.Theme.accent : Core.Theme.border

        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            color: chip.active ? Core.Theme.accent : Core.Theme.textSecondary
            font.family: Core.Theme.fontMono
            font.pixelSize: 10
            font.weight: Font.Medium
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component ActionPill: Rectangle {
        id: pill

        property string label: ""
        property bool primary: false
        signal clicked

        implicitWidth: pillText.implicitWidth + 24
        implicitHeight: 34
        radius: Core.Theme.radiusSmall
        color: pill.primary
            ? (pillMouse.containsMouse ? Core.Theme.accentHover : Core.Theme.accent)
            : (pillMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surface)
        border.width: pill.primary ? 0 : 1
        border.color: Core.Theme.border

        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.primary ? Core.Theme.accentForeground : Core.Theme.text
            font.family: Core.Theme.fontFamily
            font.pixelSize: 13
            font.weight: pill.primary ? Font.DemiBold : Font.Medium
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
}
