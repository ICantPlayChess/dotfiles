import QtQuick
import QtQuick.Layouts

import "../core" as Core
import "../services" as Services
import "../components" as Components

// PerfPopup

Components.PopupSurface {
    id: popup

    popupId: "perf"

    cardWidth: 360
    maxCardHeight: 500

    readonly property var svc: Services.SystemStatsService

    onDidOpen: Services.SystemStatsService.detailed = true
    onDidClose: Services.SystemStatsService.detailed = false

    contentComponent: Component {
        Column {
            id: body
            spacing: Core.Theme.spacing + 2

            Components.PopupHeader {
                width: body.width
                title: "System Monitor"
                subtitle: "Uptime " + popup.svc.uptimeText
            }

            // CPU
            Rectangle {
                width: body.width
                height: cpuCol.implicitHeight + 16
                radius: Core.Theme.radiusRow
                color: Core.Theme.surfaceGlass
                border.width: 1
                border.color: Core.Theme.border

                ColumnLayout {
                    id: cpuCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "CPU"
                            color: Core.Theme.text
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSize
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: popup.svc.cpuPercent + "%  •  " + popup.svc.cpuFreqGhz.toFixed(2) + " GHz" + (popup.svc.cpuTempC > 0 ? "  •  " + popup.svc.cpuTempC + "°C" : "")
                            color: Core.Theme.textSecondary
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: Core.Theme.radiusSmall
                        color: Core.Theme.surface

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, popup.svc.cpuPercent / 100))
                            height: parent.height
                            radius: Core.Theme.radiusSmall
                            color: popup.svc.cpuPercent > 85 ? Core.Theme.error : Core.Theme.accent
                        }
                    }
                }
            }

            // Memory & Swap
            Rectangle {
                width: body.width
                height: memCol.implicitHeight + 16
                radius: Core.Theme.radiusRow
                color: Core.Theme.surfaceGlass
                border.width: 1
                border.color: Core.Theme.border

                ColumnLayout {
                    id: memCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Memory"
                            color: Core.Theme.text
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSize
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: popup.svc.ramUsedGb.toFixed(1) + " / " + popup.svc.ramTotalGb.toFixed(1) + " GB (" + popup.svc.ramPercent + "%)"
                            color: Core.Theme.textSecondary
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: Core.Theme.radiusSmall
                        color: Core.Theme.surface

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, popup.svc.ramPercent / 100))
                            height: parent.height
                            radius: Core.Theme.radiusSmall
                            color: popup.svc.ramPercent > 85 ? Core.Theme.warning : Core.Theme.info
                        }
                    }

                    RowLayout {
                        visible: popup.svc.swapTotalGb > 0
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Text {
                            text: "Swap"
                            color: Core.Theme.textMuted
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: popup.svc.swapUsedGb.toFixed(1) + " / " + popup.svc.swapTotalGb.toFixed(1) + " GB (" + popup.svc.swapPercent + "%)"
                            color: Core.Theme.textMuted
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                    }
                }
            }

            // GPU (if available)
            Rectangle {
                visible: popup.svc.gpuAvailable
                width: body.width
                height: gpuCol.implicitHeight + 16
                radius: Core.Theme.radiusRow
                color: Core.Theme.surfaceGlass
                border.width: 1
                border.color: Core.Theme.border

                ColumnLayout {
                    id: gpuCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "GPU"
                            color: Core.Theme.text
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSize
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: popup.svc.gpuPercent + "%" + (popup.svc.gpuTempC > 0 ? "  •  " + popup.svc.gpuTempC + "°C" : "")
                            color: Core.Theme.textSecondary
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: Core.Theme.radiusSmall
                        color: Core.Theme.surface

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, popup.svc.gpuPercent / 100))
                            height: parent.height
                            radius: Core.Theme.radiusSmall
                            color: Core.Theme.accent
                        }
                    }
                }
            }

            // Storage (/)
            Rectangle {
                width: body.width
                height: diskCol.implicitHeight + 16
                radius: Core.Theme.radiusRow
                color: Core.Theme.surfaceGlass
                border.width: 1
                border.color: Core.Theme.border

                ColumnLayout {
                    id: diskCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Storage (/)"
                            color: Core.Theme.text
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSize
                            font.weight: Font.Medium
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: popup.svc.diskUsedGb.toFixed(1) + " / " + popup.svc.diskTotalGb.toFixed(1) + " GB (" + popup.svc.diskPercent + "%)"
                            color: Core.Theme.textSecondary
                            font.family: Core.Theme.fontFamily
                            font.pixelSize: Core.Theme.fontSizeSmall + 1
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 5
                        radius: Core.Theme.radiusSmall
                        color: Core.Theme.surface

                        Rectangle {
                            width: parent.width * Math.max(0, Math.min(1, popup.svc.diskPercent / 100))
                            height: parent.height
                            radius: Core.Theme.radiusSmall
                            color: Core.Theme.success
                        }
                    }
                }
            }

            // Top Processes
            Rectangle {
                width: body.width
                height: procCol.implicitHeight + 16
                radius: Core.Theme.radiusRow
                color: Core.Theme.surfaceGlass
                border.width: 1
                border.color: Core.Theme.border

                ColumnLayout {
                    id: procCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 4

                    Text {
                        text: "Top Processes"
                        color: Core.Theme.text
                        font.family: Core.Theme.fontFamily
                        font.pixelSize: Core.Theme.fontSize
                        font.weight: Font.Medium
                    }

                    Repeater {
                        model: popup.svc.topProcesses

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: Core.Theme.textSecondary
                                font.family: Core.Theme.fontFamily
                                font.pixelSize: Core.Theme.fontSizeSmall + 1
                                elide: Text.ElideRight
                            }
                            Text {
                                text: modelData.cpu + "% CPU  " + modelData.mem + "% MEM"
                                color: Core.Theme.textMuted
                                font.family: Core.Theme.fontFamily
                                font.pixelSize: Core.Theme.fontSizeSmall + 1
                            }
                        }
                    }
                }
            }
        }
    }
}
