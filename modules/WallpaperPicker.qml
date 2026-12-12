import QtQuick
import Quickshell
import Quickshell.Io
import "../components" as Components
import "../core" as Core
import "../services" as Services

// Wallpaper Picker (Horizontal Carousel attached to Dynamic Island)

Components.LauncherView {
    id: launcher

    launcherId: "wallpaper"
    promptIcon: Core.Icons.image
    placeholder: "Search wallpapers"

    cardWidth: 780
    horizontalMode: true
    boundaryWrap: true
    carouselHeight: 210
    contentMargins: 16
    columns: 1

    // The wheel, Left/Right, Up/Down, and h/j/k/l move the carousel focus;
    // Enter or click applies the selected wallpaper.
    vimNavigation: true

    readonly property var results: Services.WallpaperService.search(launcher.query)

    itemCount: launcher.results.length

    counterText: Services.WallpaperService.scanning ? "scanning" : (launcher.query.length === 0 ? launcher.results.length + " wallpapers" : launcher.results.length + " of " + Services.WallpaperService.count)

    onDidOpen: {
        Services.WallpaperService.refresh();
        const cur = Services.WallpaperService.current;
        if (cur && cur.length > 0) {
            for (let i = 0; i < launcher.results.length; i++) {
                if (launcher.results[i].path === cur) {
                    launcher.selectedIndex = i;
                    break;
                }
            }
        }
    }

    onAccepted: {
        const item = launcher.results[launcher.selectedIndex];
        if (!item)
            return;

        launcher.dismiss();
        Services.WallpaperService.apply(item.path);
    }

    IpcHandler {
        target: "wallpaper"

        function toggle(): void {
            launcher.toggle();
        }

        function open(): void {
            launcher.show();
        }

        function close(): void {
            launcher.dismiss();
        }
    }

    contentComponent: Component {
        ListView {
            id: carousel

            readonly property int itemWidth: 264
            readonly property int itemHeight: Math.max(150, height - 8)

            model: launcher.results
            currentIndex: launcher.selectedIndex

            orientation: ListView.Horizontal
            layoutDirection: Qt.LeftToRight
            spacing: 10
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds

            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: Math.max(0, Math.round((width - carousel.itemWidth) / 2))
            preferredHighlightEnd: Math.max(carousel.itemWidth, Math.round((width + carousel.itemWidth) / 2))
            highlightMoveDuration: 280
            highlightMoveVelocity: -1

            Component.onCompleted: launcher.registerView(carousel)
            Component.onDestruction: launcher.registerView(null)

            Text {
                anchors.centerIn: parent
                visible: launcher.results.length === 0 && !Services.WallpaperService.scanning

                text: Services.WallpaperService.error.length > 0 ? Services.WallpaperService.error : "No wallpapers in ~/Pictures/Wallpapers"

                color: Core.Theme.foregroundFaint
                font.family: Core.Theme.fontMono
                font.pixelSize: Core.Theme.fontSize
            }

            delegate: Item {
                id: cell

                required property var modelData
                required property int index

                width: carousel.itemWidth
                height: carousel.height

                readonly property bool selected: cell.index === launcher.selectedIndex
                readonly property bool applied: Services.WallpaperService.current === cell.modelData.path

                z: cell.selected ? 3 : (cell.applied ? 1 : 0)

                Rectangle {
                    id: tile

                    width: carousel.itemWidth
                    height: carousel.itemHeight
                    anchors.centerIn: parent

                    radius: Core.Theme.radiusLarge
                    color: Core.Theme.surfaceGlass
                    clip: true
                    antialiasing: true

                    scale: cell.selected ? 1.0 : 0.82

                    Behavior on scale {
                        NumberAnimation {
                            duration: 240
                            easing.type: Easing.OutQuint
                        }
                    }

                    opacity: cell.selected ? 1.0 : 0.62

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Core.Theme.durBase
                            easing.type: Easing.OutQuint
                        }
                    }

                    border.width: cell.selected ? Core.Theme.borderWidth * 2 : Core.Theme.borderWidth
                    border.color: cell.selected ? Core.Theme.accent : (cell.applied ? Core.Theme.accentMuted : Core.Theme.border)

                    Behavior on border.color {
                        ColorAnimation {
                            duration: Core.Theme.durFast
                            easing.type: Easing.OutQuint
                        }
                    }

                    Image {
                        id: preview

                        anchors.fill: parent

                        asynchronous: true
                        cache: true
                        sourceSize.width: 520

                        fillMode: Image.PreserveAspectCrop
                        source: "file://" + (cell.modelData.thumbPath || cell.modelData.path)

                        scale: cell.selected ? 1.08 : 1.0

                        Behavior on scale {
                            NumberAnimation {
                                duration: 360
                                easing.type: Easing.OutQuint
                            }
                        }

                        opacity: status === Image.Ready ? 1.0 : 0.0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Core.Theme.durBase
                                easing.type: Easing.OutQuint
                            }
                        }
                    }

                    // Filename plate
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom

                        height: 28
                        color: Core.Theme.surfaceGlass

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter

                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter

                                visible: cell.applied

                                text: Core.Icons.checkCircle

                                font.family: Core.Theme.iconFont
                                font.pixelSize: Core.Theme.iconSizeSmall

                                color: Core.Theme.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter

                                width: parent.width - (cell.applied ? 18 : 0)

                                text: cell.modelData.label
                                color: Core.Theme.foreground
                                font.family: Core.Theme.fontMono
                                font.pixelSize: Core.Theme.fontSizeSmall
                                elide: Text.ElideMiddle
                            }
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent

                    cursorShape: Qt.PointingHandCursor

                    onClicked: {
                        launcher.selectedIndex = cell.index;
                        launcher.accepted();
                    }
                }
            }
        }
    }
}
