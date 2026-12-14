import QtQuick
import QtQuick.Layouts
import Quickshell.Io

import "../core" as Core
import "../services" as Services

// Timer & Pomodoro Setup / Control Popup inside the Dynamic Island

FocusScope {
    id: root

    property string launcherId: "pomodoro"
    readonly property bool open: Core.PopupManager.isOpen(root.launcherId)

    readonly property bool activeMode: Services.PomodoroService.isActivePhase
    readonly property bool isTimerMode: Services.PomodoroService.mode === "timer"

    readonly property int cardPadding: 20
    readonly property int cardWidth: root.activeMode ? 420 : (root.isTimerMode ? 440 : 500)
    readonly property int viewHeight: Math.min(Core.Theme.launcherMaxHeight, Math.ceil(mainColumn.implicitHeight) + root.cardPadding * 2)

    // 0 = Focus duration, 1 = Rest duration, 2 = Cycles (Pomodoro mode)
    property int selectedField: 0

    // Open / close transition state
    property real contentOpacity: root.open ? 1.0 : 0.0
    property real contentScale: root.open ? 1.0 : 0.95
    property real contentYOffset: root.open ? 0.0 : -8.0

    Behavior on contentOpacity {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Behavior on contentScale {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    Behavior on contentYOffset {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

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
        if (root.isTimerMode) {
            Services.PomodoroService.setTimerMinutes(Services.PomodoroService.timerMinutes + delta);
            return;
        }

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
        } else if (messageInput.activeFocus) {
            messageInput.focus = false;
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

        if (messageInput.activeFocus)
            return;

        if (!root.activeMode) {
            const step = (event.modifiers & Qt.ShiftModifier) ? 5 : 1;

            if (event.key === Qt.Key_1) {
                Services.PomodoroService.setMode("timer");
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_2) {
                Services.PomodoroService.setMode("pomodoro");
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Services.PomodoroService.start();
                root.dismiss();
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Tab) {
                if (root.isTimerMode) {
                    Services.PomodoroService.setMode("pomodoro");
                } else {
                    root.selectedField = (root.selectedField + 1) % 3;
                }
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Right && !root.isTimerMode) {
                root.selectedField = (root.selectedField + 1) % 3;
                event.accepted = true;
                return;
            }

            if ((event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) && !root.isTimerMode) {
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

            if (event.key === Qt.Key_S && Services.PomodoroService.mode === "pomodoro") {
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

    // Absorb all clicks inside the popup card (padding, headers, labels, empty space)
    // so they never fall through to the backdrop dismiss area and keep keyboard focus alive.
    MouseArea {
        anchors.fill: parent
        z: -1
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        onPressed: function (mouse) {
            if (messageInput.activeFocus) {
                const pt = mapToItem(messageBox, mouse.x, mouse.y);
                if (!messageBox.contains(pt))
                    root.forceActiveFocus();
            } else {
                root.forceActiveFocus();
            }
            mouse.accepted = true;
        }
    }

    Item {
        anchors.fill: parent
        visible: root.open || root.contentOpacity > 0.01
        opacity: root.contentOpacity
        scale: root.contentScale
        transform: Translate {
            y: root.contentYOffset
        }

        ColumnLayout {
            id: mainColumn

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: root.cardPadding
            spacing: 14

            // Centered Header & Mode Switcher
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: root.activeMode
                        ? (Services.PomodoroService.phase === "timer"
                            ? "TIMER"
                            : (Services.PomodoroService.phase === "focus" ? "FOCUS" : "REST"))
                        : (root.isTimerMode ? "TIMER" : "POMODORO")
                    color: root.activeMode && Services.PomodoroService.phase === "rest"
                        ? Core.Theme.accentHover
                        : Core.Theme.text
                    font.family: "Ndot 57"
                    font.pixelSize: 18
                    font.letterSpacing: 1.5
                }

                Item {
                    Layout.fillWidth: true
                }

                // Segmented Timer / Pomodoro switcher with sliding accent pill (idle only)
                Rectangle {
                    visible: !root.activeMode
                    implicitWidth: switcherRow.implicitWidth + 6
                    implicitHeight: 30
                    radius: 15
                    color: Core.Theme.surface
                    border.width: 1
                    border.color: Core.Theme.border

                    // Sliding active pill indicator
                    Rectangle {
                        id: tabIndicator
                        y: 3
                        height: parent.height - 6
                        radius: 12
                        color: Core.Theme.accent
                        x: root.isTimerMode ? 3 : (3 + timerTab.width + 2)
                        width: root.isTimerMode ? timerTab.width : pomodoroTab.width

                        Behavior on x {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on width {
                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Row {
                        id: switcherRow
                        anchors.centerIn: parent
                        spacing: 2

                        ModeTab {
                            id: timerTab
                            label: "Timer"
                            active: root.isTimerMode
                            onClicked: {
                                Services.PomodoroService.setMode("timer");
                                root.forceActiveFocus();
                            }
                        }

                        ModeTab {
                            id: pomodoroTab
                            label: "Pomodoro"
                            active: !root.isTimerMode
                            onClicked: {
                                Services.PomodoroService.setMode("pomodoro");
                                root.forceActiveFocus();
                            }
                        }
                    }
                }

                // Active mode badges
                Rectangle {
                    visible: root.activeMode && Services.PomodoroService.mode === "pomodoro"
                    implicitWidth: cycleBadge.implicitWidth + 14
                    implicitHeight: 22
                    radius: 11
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
                    implicitHeight: 22
                    radius: 11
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
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Core.Theme.separator
            }

            // TIMER SETUP VIEW
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                visible: !root.activeMode && root.isTimerMode
                opacity: visible ? 1.0 : 0.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }

                DurationCard {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 104
                    title: "DURATION"
                    subtitle: "1–180 min"
                    valueText: Services.PomodoroService.timerMinutes + "m"
                    selected: !messageInput.activeFocus
                    accentColor: Core.Theme.accent
                    valuePixelSize: 34
                    onSelectedClicked: root.forceActiveFocus()
                    onDeltaRequested: function (delta) {
                        root.forceActiveFocus();
                        Services.PomodoroService.setTimerMinutes(Services.PomodoroService.timerMinutes + delta);
                    }
                }

                // Optional custom message input
                Rectangle {
                    id: messageBox
                    Layout.fillWidth: true
                    height: 38
                    radius: Core.Theme.radiusSmall
                    color: Core.Theme.surface
                    border.width: messageInput.activeFocus ? 1.5 : 1
                    border.color: messageInput.activeFocus ? Core.Theme.accent : Core.Theme.border

                    Behavior on border.color {
                        ColorAnimation {
                            duration: 120
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onClicked: messageInput.forceActiveFocus()
                    }

                    TextInput {
                        id: messageInput

                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: Core.Theme.text
                        selectionColor: Qt.alpha(Core.Theme.accent, 0.35)
                        selectedTextColor: Core.Theme.text
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: 13
                        clip: true
                        text: Services.PomodoroService.timerMessage

                        onTextEdited: Services.PomodoroService.setTimerMessage(text)

                        onAccepted: {
                            Services.PomodoroService.start();
                            root.dismiss();
                        }

                        Keys.onEscapePressed: function (event) {
                            root.dismiss();
                            event.accepted = true;
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Label / message (optional)..."
                            color: Core.Theme.textMuted
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: 13
                            visible: messageInput.text.length === 0
                        }
                    }
                }

                // Centered presets
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

                    PresetChip {
                        label: "5m"
                        active: Services.PomodoroService.timerMinutes === 5
                        onClicked: Services.PomodoroService.setTimerMinutes(5)
                    }

                    PresetChip {
                        label: "10m"
                        active: Services.PomodoroService.timerMinutes === 10
                        onClicked: Services.PomodoroService.setTimerMinutes(10)
                    }

                    PresetChip {
                        label: "15m"
                        active: Services.PomodoroService.timerMinutes === 15
                        onClicked: Services.PomodoroService.setTimerMinutes(15)
                    }

                    PresetChip {
                        label: "30m"
                        active: Services.PomodoroService.timerMinutes === 30
                        onClicked: Services.PomodoroService.setTimerMinutes(30)
                    }

                    PresetChip {
                        label: "60m"
                        active: Services.PomodoroService.timerMinutes === 60
                        onClicked: Services.PomodoroService.setTimerMinutes(60)
                    }
                }

                StartButton {
                    Layout.fillWidth: true
                    label: "Start Timer"
                    onClicked: {
                        Services.PomodoroService.start();
                        root.dismiss();
                    }
                }
            }

            // POMODORO SETUP VIEW
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                visible: !root.activeMode && !root.isTimerMode
                opacity: visible ? 1.0 : 0.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    DurationCard {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 110
                        title: "FOCUS"
                        subtitle: "Main"
                        valueText: Services.PomodoroService.focusMinutes + "m"
                        selected: root.selectedField === 0
                        accentColor: Core.Theme.accent
                        onSelectedClicked: {
                            root.selectedField = 0;
                            root.forceActiveFocus();
                        }
                        onDeltaRequested: function (delta) {
                            root.selectedField = 0;
                            root.forceActiveFocus();
                            Services.PomodoroService.setFocusMinutes(Services.PomodoroService.focusMinutes + delta);
                        }
                    }

                    DurationCard {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 110
                        title: "REST"
                        subtitle: "Break"
                        valueText: Services.PomodoroService.restMinutes + "m"
                        selected: root.selectedField === 1
                        accentColor: Core.Theme.accentHover
                        onSelectedClicked: {
                            root.selectedField = 1;
                            root.forceActiveFocus();
                        }
                        onDeltaRequested: function (delta) {
                            root.selectedField = 1;
                            root.forceActiveFocus();
                            Services.PomodoroService.setRestMinutes(Services.PomodoroService.restMinutes + delta);
                        }
                    }

                    DurationCard {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 110
                        title: "CYCLES"
                        subtitle: "Repeats"
                        valueText: Services.PomodoroService.totalCycles + "×"
                        selected: root.selectedField === 2
                        accentColor: Core.Theme.accentActive
                        onSelectedClicked: {
                            root.selectedField = 2;
                            root.forceActiveFocus();
                        }
                        onDeltaRequested: function (delta) {
                            root.selectedField = 2;
                            root.forceActiveFocus();
                            Services.PomodoroService.setTotalCycles(Services.PomodoroService.totalCycles + delta);
                        }
                    }
                }

                // Centered presets
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8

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
                }

                StartButton {
                    Layout.fillWidth: true
                    label: "Start Focus"
                    onClicked: {
                        Services.PomodoroService.start();
                        root.dismiss();
                    }
                }
            }

            // ACTIVE / PAUSED VIEW
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                visible: root.activeMode
                opacity: visible ? 1.0 : 0.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: 160
                        easing.type: Easing.OutCubic
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 84

                    Text {
                        anchors.centerIn: parent
                        text: Services.PomodoroService.formattedTime(Services.PomodoroService.remainingSeconds)
                        color: Services.PomodoroService.phase === "rest" ? Core.Theme.accentHover : Core.Theme.text
                        font.family: "Ndot 57"
                        font.pixelSize: 52
                        font.letterSpacing: 3
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 4
                    radius: 2
                    color: Core.Theme.surface

                    Rectangle {
                        height: parent.height
                        radius: 2
                        width: parent.width * Services.PomodoroService.progress
                        color: Services.PomodoroService.phase === "rest" ? Core.Theme.accentHover : Core.Theme.accent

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
                        visible: Services.PomodoroService.mode === "pomodoro"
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
    }

    component ModeTab: Rectangle {
        id: tab

        property string label: ""
        property bool active: false
        signal clicked

        implicitWidth: tabLabel.implicitWidth + 20
        implicitHeight: 24
        radius: 12
        color: "transparent"

        Text {
            id: tabLabel
            anchors.centerIn: parent
            text: tab.label
            color: tab.active
                ? Core.Theme.accentForeground
                : (tabMouse.containsMouse ? Core.Theme.text : Core.Theme.textSecondary)
            font.family: Core.Theme.fontFamily
            font.pixelSize: 11
            font.weight: tab.active ? Font.DemiBold : Font.Medium

            Behavior on color {
                ColorAnimation {
                    duration: 120
                }
            }
        }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tab.clicked()
        }
    }

    component StartButton: Rectangle {
        id: startBtn

        property string label: "Start"
        signal clicked

        implicitWidth: startBtnText.implicitWidth + 24
        implicitHeight: 38
        radius: Core.Theme.radiusSmall
        color: startBtnMouse.containsMouse ? Core.Theme.accentHover : Core.Theme.accent
        scale: startBtnMouse.pressed ? 0.98 : (startBtnMouse.containsMouse ? 1.01 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }

        Text {
            id: startBtnText
            anchors.centerIn: parent
            text: startBtn.label
            color: Core.Theme.accentForeground
            font.family: Core.Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        MouseArea {
            id: startBtnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: startBtn.clicked()
        }
    }

    component DurationCard: Rectangle {
        id: card

        property string title: ""
        property string subtitle: ""
        property string valueText: "25m"
        property bool selected: false
        property color accentColor: Core.Theme.accent
        property int valuePixelSize: 24

        signal selectedClicked
        signal deltaRequested(int delta)

        radius: Core.Theme.radiusSmall
        color: Core.Theme.surface
        border.width: card.selected ? 1.5 : 1
        border.color: card.selected ? card.accentColor : Core.Theme.border

        Behavior on border.color {
            ColorAnimation {
                duration: 120
            }
        }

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
            anchors.margins: 12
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
                        font.pixelSize: card.valuePixelSize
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

        implicitWidth: 28
        implicitHeight: 28
        radius: 8
        color: btnMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surfaceActive
        border.width: 1
        border.color: Core.Theme.border
        scale: btnMouse.pressed ? 0.92 : (btnMouse.containsMouse ? 1.05 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }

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

        implicitWidth: chipText.implicitWidth + 18
        implicitHeight: 28
        radius: 14
        color: chip.active
            ? Qt.alpha(Core.Theme.accent, 0.22)
            : (chipMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surface)
        border.width: 1
        border.color: chip.active ? Core.Theme.accent : Core.Theme.border
        scale: chipMouse.pressed ? 0.95 : (chipMouse.containsMouse ? 1.03 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }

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
        implicitHeight: 36
        radius: Core.Theme.radiusSmall
        color: pill.primary
            ? (pillMouse.containsMouse ? Core.Theme.accentHover : Core.Theme.accent)
            : (pillMouse.containsMouse ? Core.Theme.surfaceHover : Core.Theme.surface)
        border.width: pill.primary ? 0 : 1
        border.color: Core.Theme.border
        scale: pillMouse.pressed ? 0.96 : (pillMouse.containsMouse ? 1.02 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 120
                easing.type: Easing.OutCubic
            }
        }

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
