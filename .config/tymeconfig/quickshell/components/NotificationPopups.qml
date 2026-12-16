import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: popupWin

    visible: NotifService.activePopups.length > 0
    anchors {
        top: true
        right: true
    }
    implicitWidth: 340
    implicitHeight: Math.max(80, popupCol.implicitHeight + 12)
    margins {
        top: 56
        right: 10
    }
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-popups"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore

    ColumnLayout {
        id: popupCol
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8

        Repeater {
            model: NotifService.activePopups
            delegate: Rectangle {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: cardCol.implicitHeight + 20
                radius: 14
                color: Theme.glassBg
                border.width: 1.2
                border.color: Theme.glassBorder

                ColumnLayout {
                    id: cardCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: modelData.appName
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.primary
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: modelData.time
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.fgMuted
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: modelData.summary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.fg
                    }

                    Text {
                        visible: (modelData.body || "") !== ""
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        text: modelData.body
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.fgMuted
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotifService.dismissPopup(modelData.id)
                }
            }
        }
    }
}
