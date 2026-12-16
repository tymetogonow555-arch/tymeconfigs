import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: dashWin

    property bool open: false
    property int currentTab: 0 // 0=Dashboard, 1=Calendar, 2=Performance, 3=Media, 4=Themes, 5=Games

    visible: open
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-dashboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        onClicked: dashWin.open = false
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0.02, 0.03, 0.05, 0.38)
        }
    }

    Rectangle {
        id: panel
        width: Math.min(1060, parent.width - 140)
        height: Math.min(700, parent.height - 104)
        anchors.centerIn: parent
        radius: 22
        color: Qt.rgba(Theme.bgDeep.r, Theme.bgDeep.g, Theme.bgDeep.b, 0.92)
        border.width: 1.5
        border.color: Theme.glassBorder

        MouseArea { anchors.fill: parent } // swallow backdrop clicks inside panel

        Keys.onEscapePressed: dashWin.open = false

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Header bar + Utility Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: "󰣇  tymeconfig v2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.bold: true
                    color: Theme.fg
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 28; Layout.preferredWidth: dndTxt.implicitWidth + 16; radius: 14
                    color: NotifService.dnd ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.22) : Qt.rgba(1,1,1,0.06)
                    Text {
                        id: dndTxt
                        anchors.centerIn: parent
                        text: NotifService.dnd ? "󰂛 DND On" : "󰂚 DND Off"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: NotifService.dnd ? Theme.warning : Theme.fgMuted
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: NotifService.dnd = !NotifService.dnd
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 28; Layout.preferredWidth: palTxt.implicitWidth + 16; radius: 14
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20)
                    border.width: 1
                    border.color: Theme.primary
                    Text {
                        id: palTxt
                        anchors.centerIn: parent
                        text: "󰒓 Palette (Super+-)"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: Theme.primary
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dashWin.open = false;
                            Theme.openPalette();
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 16; color: Theme.fg }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: dashWin.open = false
                    }
                }
            }

            // Tab Strip (Every Dashboard Module + Games)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                radius: 13
                color: Qt.rgba(1, 1, 1, 0.035)
                border.width: 1
                border.color: Theme.glassMutedBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4

                    Repeater {
                        model: [
                            { idx: 0, icon: "󰕮", label: "Dashboard" },
                            { idx: 1, icon: "", label: "Calendar" },
                            { idx: 2, icon: "", label: "Performance" },
                            { idx: 3, icon: "󰎆", label: "Media & Mixer" },
                            { idx: 4, icon: "󰏘", label: "Themes & Walls" },
                            { idx: 5, icon: "󰊗", label: "Games" }
                        ]
                        delegate: Rectangle {
                            id: tabBtn
                            required property var modelData
                            readonly property bool active: dashWin.currentTab === modelData.idx

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 10
                            color: active
                                ? Theme.primary
                                : (tabHover.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: tabBtn.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    color: tabBtn.active ? "#0d1117" : Theme.primary
                                }
                                Text {
                                    text: tabBtn.modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: tabBtn.active
                                    color: tabBtn.active ? "#0d1117" : Theme.fg
                                }
                            }

                            MouseArea {
                                id: tabHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dashWin.currentTab = tabBtn.modelData.idx;
                                    if (tabBtn.modelData.idx === 5)
                                        tetrisGame.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Tab 0: Dashboard 2x2 Overview
            GridLayout {
                visible: dashWin.currentTab === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: 2
                rowSpacing: 12
                columnSpacing: 12

                CalendarCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                PerformanceCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                MediaMixerCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }

                ThemeWallpaperCard {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
            }

            // Tab 1: Calendar & Markdown Notes
            CalendarCard {
                visible: dashWin.currentTab === 1
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 2: Performance & Processes
            PerformanceCard {
                visible: dashWin.currentTab === 2
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 3: Media & PipeWire Mixer
            MediaMixerCard {
                visible: dashWin.currentTab === 3
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 4: Themes & Wallpaper Grid
            ThemeWallpaperCard {
                visible: dashWin.currentTab === 4
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 5: Games (Interactive Tetris)
            TetrisGameCard {
                id: tetrisGame
                visible: dashWin.currentTab === 5
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }
}
