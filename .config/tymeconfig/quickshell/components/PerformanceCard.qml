import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

Rectangle {
    id: card

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder

    property string activeMetric: "cpu"

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "  Performance & Processes"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: Theme.primary
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                Layout.preferredHeight: 22; Layout.preferredWidth: btopLbl.implicitWidth + 14; radius: 11
                color: Qt.rgba(1, 1, 1, 0.06)
                Text { id: btopLbl; anchors.centerIn: parent; text: "btop"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["kitty", "-e", "btop"])
                }
            }
        }

        // Clickable CPU / RAM / BAT1 Stat Tiles
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { key: "cpu", label: "CPU", val: `${SystemService.cpuPercent}%`, pct: SystemService.cpuPercent / 100.0, col: Theme.primary },
                    { key: "ram", label: "RAM", val: `${SystemService.ramUsedGb}/${SystemService.ramTotalGb}G`, pct: SystemService.ramPercent / 100.0, col: Theme.secondary },
                    { key: "bat", label: "BAT1", val: `${SystemService.batCapacity}% (${SystemService.batStatus})`, pct: SystemService.batCapacity / 100.0, col: Theme.tertiary }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: card.activeMetric === modelData.key
                    Layout.fillWidth: true
                    Layout.preferredHeight: 50
                    radius: 10
                    color: sel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16) : Qt.rgba(1, 1, 1, 0.04)
                    border.width: sel ? 1 : 0
                    border.color: Theme.primary

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fgMuted }
                            Item { Layout.fillWidth: true }
                            Text { text: modelData.val; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fg }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 5
                            radius: 3
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Rectangle {
                                width: Math.max(4, parent.width * Math.min(1, Math.max(0, modelData.pct)))
                                height: parent.height
                                radius: 3
                                color: modelData.col
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            card.activeMetric = modelData.key;
                            SystemService.refreshFast();
                            SystemService.refreshSlow();
                        }
                    }
                }
            }
        }

        // Power Profile Toggles
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: "Power:"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: Theme.fgMuted
            }
            Repeater {
                model: [
                    { id: "power-saver", label: "󰌪 Saver" },
                    { id: "balanced", label: "󰗑 Balanced" },
                    { id: "performance", label: " Perf" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: SystemService.powerProfile === modelData.id
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 8
                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.05)
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: active
                        color: active ? "#0d1117" : Theme.fg
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SystemService.setPowerProfile(modelData.id)
                    }
                }
            }
        }

        // Top Processes with Kill Controls
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: SystemService.topProcesses

            delegate: Rectangle {
                required property var modelData
                width: ListView.view.width
                height: 28
                radius: 7
                color: Qt.rgba(1, 1, 1, 0.035)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: `${modelData.comm} (${modelData.pid})`
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.fg
                    }
                    Text {
                        text: `CPU ${modelData.cpu}%`
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.secondary
                    }
                    Text {
                        text: `RAM ${modelData.mem}%`
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.fgMuted
                    }
                    Rectangle {
                        Layout.preferredWidth: 40; Layout.preferredHeight: 20; radius: 6
                        color: killH.containsMouse ? Theme.danger : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22)
                        Text {
                            anchors.centerIn: parent
                            text: "Kill"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                            color: killH.containsMouse ? "#ffffff" : Theme.danger
                        }
                        MouseArea {
                            id: killH
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => SystemService.killProcess(modelData.pid, mouse.button === Qt.RightButton)
                        }
                    }
                }
            }
        }
    }
}
