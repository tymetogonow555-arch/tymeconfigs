import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: dock

    signal togglePowerMenu()
    signal toggleDashboard()
    signal togglePopout(string name, real centerX)

    anchors {
        top: true
        bottom: true
        left: true
    }
    implicitWidth: 58
    margins {
        top: 8
        bottom: 10
        left: 10
    }
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-dock"
    WlrLayershell.layer: WlrLayer.Top

    Rectangle {
        anchors.fill: parent
        radius: 22
        color: Theme.glassBg
        border.width: 1.2
        border.color: Theme.glassBorder

        ColumnLayout {
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 8

            // Top Pinned Apps
            Repeater {
                model: [
                    { icon: "󰣇", tip: "App Launcher", cmd: "pkill -x rofi || rofi -show drun" },
                    { icon: "", tip: "Kitty Terminal", cmd: "kitty" },
                    { icon: "", tip: "File Manager", cmd: "/usr/bin/thunar" },
                    { icon: "", tip: "Google Chrome", cmd: "google-chrome-stable" },
                    { icon: "", tip: "tymevim", cmd: "kitty -e tymevim" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    radius: 13
                    color: appHover.containsMouse
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24)
                        : Qt.rgba(1, 1, 1, 0.04)
                    border.width: appHover.containsMouse ? 1 : 0
                    border.color: Theme.primary

                    Text {
                        anchors.centerIn: parent
                        text: modelData.icon
                        font.family: Theme.fontFamily
                        font.pixelSize: 19
                        color: appHover.containsMouse ? Theme.primary : Theme.fg
                    }

                    MouseArea {
                        id: appHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["sh", "-c", modelData.cmd])
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 30
                Layout.preferredHeight: 1
                color: Theme.glassMutedBorder
            }

            // Active Taskbar Icons (wlr-foreign-toplevel-management via ToplevelManager)
            ListView {
                id: taskbar
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: ToplevelManager.toplevels

                delegate: Item {
                    id: tbItem
                    required property Toplevel modelData
                    readonly property bool isFocused: modelData.activated
                    readonly property string iconSource: {
                        const id = modelData.appId || "";
                        const entry = DesktopEntries.heuristicLookup(id);
                        return Quickshell.iconPath(entry?.icon || id, true);
                    }

                    width: taskbar.width
                    height: 44

                    Rectangle {
                        anchors.centerIn: parent
                        width: 40
                        height: 40
                        radius: 12
                        color: tbItem.isFocused
                            ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
                            : (tbHover.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.035))
                        border.width: tbItem.isFocused ? 1.5 : 0
                        border.color: Theme.primary

                        // Active indicator bar on left edge
                        Rectangle {
                            visible: tbItem.isFocused
                            width: 3
                            height: 16
                            radius: 2
                            anchors.left: parent.left
                            anchors.leftMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.primary
                        }

                        Image {
                            id: appIcon
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            sourceSize: Qt.size(22, 22)
                            source: tbItem.iconSource
                            visible: tbItem.iconSource !== "" && status === Image.Ready
                            smooth: true
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !appIcon.visible
                            text: HyprService.appGlyph(tbItem.modelData.appId || tbItem.modelData.title || "")
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            color: tbItem.isFocused ? Theme.primary : Theme.fg
                        }

                        MouseArea {
                            id: tbHover
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton || mouse.button === Qt.RightButton)
                                    tbItem.modelData.close();
                                else
                                    tbItem.modelData.activate();
                            }
                        }

                        ToolTip.visible: tbHover.containsMouse && (tbItem.modelData.title || tbItem.modelData.appId) !== ""
                        ToolTip.delay: 300
                        ToolTip.text: tbItem.modelData.title || tbItem.modelData.appId
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 30
                Layout.preferredHeight: 1
                color: Theme.glassMutedBorder
            }

            // Bottom System Controls: Wi-Fi, Lock, Power
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 12
                color: dockWifiHover.containsMouse
                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                    : Qt.rgba(1, 1, 1, 0.04)
                Text {
                    anchors.centerIn: parent
                    text: SystemService.wifiEnabled ? "" : "󰖪"
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    color: SystemService.wifiEnabled ? Theme.secondary : Theme.fgMuted
                }
                MouseArea {
                    id: dockWifiHover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) SystemService.toggleWifi();
                        else dock.togglePopout("network", 240);
                    }
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 12
                color: dockLockHover.containsMouse
                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                    : Qt.rgba(1, 1, 1, 0.04)
                Text {
                    anchors.centerIn: parent
                    text: ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    color: Theme.fg
                }
                MouseArea {
                    id: dockLockHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["hyprlock"])
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                radius: 12
                color: dockPowerHover.containsMouse
                    ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.28)
                    : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.12)
                border.width: 1
                border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.45)

                Text {
                    anchors.centerIn: parent
                    text: ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    color: Theme.danger
                }
                MouseArea {
                    id: dockPowerHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dock.togglePowerMenu()
                }
            }
        }
    }
}
