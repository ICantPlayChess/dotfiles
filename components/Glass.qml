import QtQuick

import "../core" as Core

Item {
    id: glass
    property real radius: 0
    property real strength: 1.0

    Rectangle {
        anchors.fill: parent
        radius: glass.radius
        antialiasing: true
        color: Qt.rgba(Core.Theme.background.r, Core.Theme.background.g, Core.Theme.background.b, Core.Theme.glassOpacity * glass.strength)
    }
}
