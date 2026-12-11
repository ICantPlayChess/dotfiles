import QtQuick
import QtQuick.Layouts

import "../core" as Core
import "../services" as Services

// Perf (bar module)

Item {
    id: root

    implicitWidth: row.implicitWidth + 12
    implicitHeight: Core.Theme.moduleHeight

    readonly property bool menuOpen: Core.PopupManager.isOpen("perf")
    readonly property var svc: Services.SystemStatsService

    Rectangle {
        anchors.fill: parent
        radius: Core.Theme.radiusRow
        color: root.menuOpen ? Core.Theme.surfaceGlass : (mouse.containsMouse ? Core.Theme.surfaceGlassHover : "transparent")

        Behavior on color {
            ColorAnimation {
                duration: 120
                easing.type: Easing.OutQuint
            }
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Text {
            text: "\udb83\udee0"
            color: root.menuOpen ? Core.Theme.accent : Core.Theme.textMuted
            font.family: Core.Theme.iconFont
            font.pixelSize: Core.Theme.iconSizeSmall
            renderType: Text.QtRendering
        }

        Text {
            text: root.svc.cpuPercent + "%"
            color: root.menuOpen ? Core.Theme.accent : Core.Theme.textMuted
            font.family: Core.Theme.fontFamily
            font.pixelSize: Core.Theme.fontSizeSmall + 1
            font.weight: Font.Medium
            renderType: Text.QtRendering
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            const p = root.mapToItem(null, 0, 0);
            Core.PopupManager.toggle("perf", p.x + root.width / 2, p.y + Core.Theme.barMarginTop);
        }
    }
}
