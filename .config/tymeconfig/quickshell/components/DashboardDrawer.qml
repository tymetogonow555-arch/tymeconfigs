import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../services"

PanelWindow {
    id: dashWin

    property bool open: false
    property int currentTab: 0 // 0=Dashboard, 1=Calendar, 2=Performance, 3=Media, 4=Themes, 5=Games, 6=VMs, 7=Recorder, 8=AI, 9=soundf**ker
    property bool vmControlLocked: false
    property int brightnessPct: 100

    function refreshBrightness() {
        if (!brightProc.running) brightProc.running = true;
    }

    function setBrightness(pct) {
        const clamped = Math.max(5, Math.min(100, Math.round(pct)));
        brightnessPct = clamped;
        Quickshell.execDetached(["brightnessctl", "set", `${clamped}%`]);
    }

    Process {
        id: brightProc
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = (text || "").trim().split(",");
                if (parts.length >= 4) {
                    const val = parseInt(parts[3].replace("%", ""), 10);
                    if (!isNaN(val)) dashWin.brightnessPct = Math.max(5, Math.min(100, val));
                }
            }
        }
    }

    onOpenChanged: {
        if (!open && vmControlLocked) {
            vmsCard.exitControlMode();
        }
        if (open) {
            refreshBrightness();
            if (currentTab === 5)
                gamesHub.focusActiveGame();
            if (currentTab === 6)
                vmsCard.focus();
        }
    }

    Component.onCompleted: refreshBrightness()

    Component.onDestruction: {
        if (vmControlLocked) {
            Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.submap(\"reset\"))"]);
        }
    }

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
    WlrLayershell.keyboardFocus: !open ? WlrKeyboardFocus.None : (vmControlLocked ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)

    MouseArea {
        anchors.fill: parent
        enabled: !dashWin.vmControlLocked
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

        Keys.onEscapePressed: {
            if (!dashWin.vmControlLocked) dashWin.open = false;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Header bar + Utility Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: dashWin.vmControlLocked ? "󰍹  VM CONTROL LOCKED — type 'tymeclose' to exit" : "󰣇  tymeconfig v2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.bold: true
                    color: dashWin.vmControlLocked ? Theme.danger : Theme.fg
                }

                Item { Layout.fillWidth: true }

                // Brightness Slider Pill
                Rectangle {
                    visible: !dashWin.vmControlLocked
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: 168
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.06)
                    border.width: 1
                    border.color: Theme.glassMutedBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        Text {
                            text: "󰃟"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: Theme.warning
                        }

                        Rectangle {
                            id: brightTrack
                            Layout.fillWidth: true
                            Layout.preferredHeight: 6
                            radius: 3
                            color: Qt.rgba(1, 1, 1, 0.14)

                            Rectangle {
                                width: parent.width * (dashWin.brightnessPct / 100.0)
                                height: parent.height
                                radius: 3
                                color: Theme.warning
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.topMargin: -8
                                anchors.bottomMargin: -8
                                cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => dashWin.setBrightness((mouse.x / Math.max(1, brightTrack.width)) * 100)
                                onPositionChanged: mouse => {
                                    if (pressed) dashWin.setBrightness((mouse.x / Math.max(1, brightTrack.width)) * 100);
                                }
                            }
                        }

                        Text {
                            text: dashWin.brightnessPct + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: Theme.fgMuted
                            Layout.preferredWidth: 26
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }

                Rectangle {
                    visible: !dashWin.vmControlLocked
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
                    visible: !dashWin.vmControlLocked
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
                    visible: !dashWin.vmControlLocked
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
                visible: !dashWin.vmControlLocked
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
                            { idx: 3, icon: "󰎆", label: "Media" },
                            { idx: 4, icon: "󰏘", label: "Themes" },
                            { idx: 5, icon: "󰊗", label: "Games" },
                            { idx: 6, icon: "󰍹", label: "VMs" },
                            { idx: 7, icon: "󰑊", label: "Recorder" },
                            { idx: 8, icon: "󰚩", label: "AI Chat" },
                            { idx: 9, icon: "󰓃", label: "soundf**ker" }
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
                                spacing: 5
                                Text {
                                    text: tabBtn.modelData.icon
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: tabBtn.active ? "#0d1117" : Theme.primary
                                }
                                Text {
                                    text: tabBtn.modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: tabBtn.active
                                    color: tabBtn.active ? "#0d1117" : Theme.fg
                                    elide: Text.ElideRight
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
                                        gamesHub.focusActiveGame();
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

            // Tab 5: Games (Tetris & Rubik's Cube 3D)
            GamesHubCard {
                id: gamesHub
                visible: dashWin.currentTab === 5
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 6: VMs (QEMU/KVM Inline Console + Secret Hyprland VM + Full-PC Arch Clone)
            VMsCard {
                id: vmsCard
                visible: dashWin.currentTab === 6
                Layout.fillWidth: true
                Layout.fillHeight: true
                onControlLockChanged: locked => {
                    dashWin.vmControlLocked = locked;
                }
            }

            // Tab 7: Screen Recorder
            ScreenRecorderCard {
                id: screenRecorderCard
                visible: dashWin.currentTab === 7
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 8: Chattable AI (Train & Chat + Model Manager)
            AiStudioCard {
                id: aiStudioCard
                visible: dashWin.currentTab === 8
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Tab 9: soundf**ker
            SoundfckerCard {
                id: soundfckerCard
                visible: dashWin.currentTab === 9
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }
}
