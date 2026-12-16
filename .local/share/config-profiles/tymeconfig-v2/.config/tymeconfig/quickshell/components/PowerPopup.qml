import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: powerWin

    property bool open: false

    visible: open
    anchors {
        bottom: true
        left: true
    }
    implicitWidth: 210
    implicitHeight: 204
    margins {
        bottom: 10
        left: 76
    }
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-popups"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: Theme.glassBg
        border.width: 1.4
        border.color: Theme.glassBorder

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            Repeater {
                model: [
                    { icon: "", label: "Lock Screen", cmd: ["hyprlock"], danger: false },
                    { icon: "󰒲", label: "Suspend", cmd: ["systemctl", "suspend"], danger: false },
                    { icon: "", label: "Reboot", cmd: ["systemctl", "reboot"], danger: true },
                    { icon: "", label: "Shutdown", cmd: ["systemctl", "poweroff"], danger: true }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    radius: 10
                    color: itemMouse.containsMouse
                        ? (modelData.danger
                            ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22)
                            : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22))
                        : Qt.rgba(1, 1, 1, 0.04)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10
                        Text {
                            text: modelData.icon
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            color: modelData.danger ? Theme.danger : Theme.primary
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                            color: Theme.fg
                        }
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            powerWin.open = false;
                            Quickshell.execDetached(modelData.cmd);
                        }
                    }
                }
            }
        }
    }
}
