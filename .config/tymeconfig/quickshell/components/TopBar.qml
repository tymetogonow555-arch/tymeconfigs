import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import "../services"

PanelWindow {
    id: bar

    signal toggleDashboard()
    signal togglePopout(string name, real centerX)
    signal hoverPopout(string name, real centerX)

    property string activePopoutName: ""

    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: 48
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-bar"
    WlrLayershell.layer: WlrLayer.Top

    property string clockText: Qt.formatDateTime(new Date(), "HH:mm  •  ddd dd MMM")
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: bar.clockText = Qt.formatDateTime(new Date(), "HH:mm  •  ddd dd MMM")
    }

    readonly property var workspaceIds: {
        const ids = [1, 2, 3, 4, 5];
        for (const ws of HyprService.workspaces.values) {
            if (ws.id > 5 && (ws.id === HyprService.activeWsId || HyprService.isOccupied(ws.id)) && !ids.includes(ws.id))
                ids.push(ws.id);
        }
        ids.sort((a, b) => a - b);
        return ids;
    }

    function itemCenterX(item) {
        return item.mapToItem(bar.contentItem, item.width / 2, 0).x;
    }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: 8
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 8

        // LEFT CAPSULE: Arch/Tyme Launcher + Workspace Pills
        Rectangle {
            id: leftCapsule
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignBottom
            readonly property real maxLeftWidth: Math.max(180, parent.width - rightCapsule.width - Math.min(540, centerRow.implicitWidth + 24) - 24)
            Layout.preferredWidth: Math.min(launcherBtn.width + 1 + 12 + wsRow.implicitWidth + 16, maxLeftWidth)
            clip: true
            radius: 20
            color: Theme.glassBg
            border.width: 1.2
            border.color: Theme.glassBorder

            RowLayout {
                id: leftRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 6

                Rectangle {
                    id: launcherBtn
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: launcherHover.containsMouse
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
                        : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)

                    Text {
                        anchors.centerIn: parent
                        text: "󰣇"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        color: Theme.primary
                    }

                    MouseArea {
                        id: launcherHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                Theme.openPalette();
                            else
                                Quickshell.execDetached(["sh", "-c", "pkill -x rofi || rofi -show drun"]);
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 18
                    color: Theme.glassMutedBorder
                }

                Flickable {
                    id: wsFlick
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    contentWidth: wsRow.implicitWidth
                    contentHeight: 26
                    clip: true
                    interactive: false

                    Row {
                        id: wsRow
                        spacing: 6

                        Repeater {
                            model: bar.workspaceIds
                            delegate: Rectangle {
                                id: wsPill
                                required property int modelData
                                readonly property bool isActive: HyprService.activeWsId === modelData
                                readonly property bool isOccupied: HyprService.isOccupied(modelData)

                                height: 26
                                width: isActive ? 34 : 26
                                radius: 13
                                color: isActive
                                    ? Theme.primary
                                    : (wsHover.containsMouse
                                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                                        : (isOccupied ? Qt.rgba(1, 1, 1, 0.10) : "transparent"))

                                Behavior on width { NumberAnimation { duration: 140 } }

                                onIsActiveChanged: {
                                    if (isActive) {
                                        if (x < wsFlick.contentX)
                                            wsFlick.contentX = x;
                                        else if (x + width > wsFlick.contentX + wsFlick.width)
                                            wsFlick.contentX = Math.max(0, x + width - wsFlick.width);
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: String(modelData)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: isActive || isOccupied
                                    color: isActive ? "#0d1117" : (isOccupied ? Theme.fg : Theme.fgMuted)
                                }

                                MouseArea {
                                    id: wsHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HyprService.focusWorkspace(modelData)
                                    onWheel: wheel => {
                                        HyprService.cycleWorkspace(wheel.angleDelta.y > 0 ? -1 : 1);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Item { Layout.fillWidth: true }

        // CENTER CAPSULE: Dynamic Media / Notification + Clock Pill (click opens Media/Notif popout)
        Rectangle {
            id: centerCapsule
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignBottom
            Layout.preferredWidth: Math.min(540, centerRow.implicitWidth + 24)
            Layout.maximumWidth: 540
            Layout.minimumWidth: 140
            clip: true
            radius: 20
            color: (bar.activePopoutName === "media" || centerHover.containsMouse)
                ? Qt.rgba(Theme.bgCard.r, Theme.bgCard.g, Theme.bgCard.b, 0.94)
                : Theme.glassBg
            border.width: 1.2
            border.color: bar.activePopoutName === "media" ? Theme.primary : Theme.glassBorder

            readonly property MprisPlayer player: MediaAudioService.activePlayer
            readonly property bool hasPlaying: player !== null && (player.trackTitle || "") !== ""
            readonly property var latestNotif: NotifService.latestNotif

            RowLayout {
                id: centerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                RowLayout {
                    visible: centerCapsule.hasPlaying || centerCapsule.latestNotif !== null
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 24
                        radius: 12
                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20)
                        Text {
                            anchors.centerIn: parent
                            text: centerCapsule.hasPlaying
                                ? (centerCapsule.player.playbackState === MprisPlaybackState.Playing ? "󰏤" : "󰐊")
                                : "󰂚"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            color: Theme.primary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (centerCapsule.hasPlaying && centerCapsule.player.canTogglePlaying)
                                    centerCapsule.player.togglePlaying();
                                else
                                    bar.togglePopout("media", bar.itemCenterX(centerCapsule));
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 240
                        elide: Text.ElideRight
                        text: centerCapsule.hasPlaying
                            ? (centerCapsule.player.trackArtist
                                ? `${centerCapsule.player.trackTitle} — ${centerCapsule.player.trackArtist}`
                                : centerCapsule.player.trackTitle)
                            : `${centerCapsule.latestNotif?.summary ?? ""}`
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: Theme.fg
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 16
                        color: Theme.glassMutedBorder
                    }
                }

                Text {
                    text: `  ${bar.clockText}`
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: Theme.fg
                }
            }

            MouseArea {
                id: centerHover
                anchors.fill: parent
                z: -1
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onEntered: bar.hoverPopout("media", bar.itemCenterX(centerCapsule))
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) bar.toggleDashboard();
                    else bar.togglePopout("media", bar.itemCenterX(centerCapsule));
                }
            }
        }

        Item { Layout.fillWidth: true }

        // RIGHT CAPSULE: Lang + Wi-Fi + BT + Audio + BAT1 + Palette/Switch
        Rectangle {
            id: rightCapsule
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignBottom
            Layout.preferredWidth: rightRow.implicitWidth + 16
            radius: 20
            color: Theme.glassBg
            border.width: 1.2
            border.color: Theme.glassBorder

            RowLayout {
                id: rightRow
                anchors.centerIn: parent
                spacing: 6

                // Language pill
                Rectangle {
                    id: langPill
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: langTxt.implicitWidth + 14
                    radius: 13
                    color: bar.activePopoutName === "language"
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                        : (langHover.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                    Text {
                        id: langTxt
                        anchors.centerIn: parent
                        text: ` ${SystemService.inputLang}`
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.secondary
                    }
                    MouseArea {
                        id: langHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: bar.hoverPopout("language", bar.itemCenterX(langPill))
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) SystemService.cycleLanguage();
                            else bar.togglePopout("language", bar.itemCenterX(langPill));
                        }
                    }
                }

                // Wi-Fi pill
                Rectangle {
                    id: wifiPill
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: Math.min(wifiTxt.implicitWidth, 140) + 14
                    radius: 13
                    color: bar.activePopoutName === "network"
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                        : (wifiHover.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                    Text {
                        id: wifiTxt
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 140)
                        elide: Text.ElideRight
                        text: SystemService.wifiEnabled
                            ? (SystemService.wifiSsid ? ` ${SystemService.wifiSsid}` : " On")
                            : "󰖪 Off"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: SystemService.wifiEnabled ? Theme.fg : Theme.fgMuted
                    }
                    MouseArea {
                        id: wifiHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: bar.hoverPopout("network", bar.itemCenterX(wifiPill))
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) SystemService.toggleWifi();
                            else bar.togglePopout("network", bar.itemCenterX(wifiPill));
                        }
                    }
                }

                // Bluetooth pill
                Rectangle {
                    id: btPill
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: btTxt.implicitWidth + 14
                    radius: 13
                    color: bar.activePopoutName === "bluetooth"
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                        : (btHover.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                    Text {
                        id: btTxt
                        anchors.centerIn: parent
                        text: SystemService.btEnabled
                            ? (SystemService.btConnectedCount > 0 ? `󰂱 ${SystemService.btConnectedCount}` : "")
                            : "󰂲"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: SystemService.btEnabled ? Theme.tertiary : Theme.fgMuted
                    }
                    MouseArea {
                        id: btHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: bar.hoverPopout("bluetooth", bar.itemCenterX(btPill))
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) SystemService.toggleBluetooth();
                            else bar.togglePopout("bluetooth", bar.itemCenterX(btPill));
                        }
                    }
                }

                // Audio pill
                Rectangle {
                    id: audioPill
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: audioTxt.implicitWidth + 14
                    radius: 13
                    color: bar.activePopoutName === "audio"
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                        : (audioHover.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                    Text {
                        id: audioTxt
                        anchors.centerIn: parent
                        readonly property int pct: Math.round(MediaAudioService.volume * 100)
                        text: MediaAudioService.muted
                            ? " Muted"
                            : (pct > 60 ? ` ${pct}%` : (pct > 0 ? ` ${pct}%` : " 0%"))
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: MediaAudioService.muted ? Theme.fgMuted : Theme.fg
                    }
                    MouseArea {
                        id: audioHover
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onEntered: bar.hoverPopout("audio", bar.itemCenterX(audioPill))
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) MediaAudioService.toggleMute();
                            else bar.togglePopout("audio", bar.itemCenterX(audioPill));
                        }
                        onWheel: wheel => {
                            const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05;
                            MediaAudioService.setVolume(MediaAudioService.volume + step);
                        }
                    }
                }

                // BAT1 Battery pill
                Rectangle {
                    id: batPill
                    visible: SystemService.hasBattery
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: batTxt.implicitWidth + 14
                    radius: 13
                    readonly property bool isCharging: SystemService.batStatus === "Charging" || SystemService.batStatus === "Full"
                    readonly property bool isCrit: !isCharging && SystemService.batCapacity <= 15
                    readonly property bool isWarn: !isCharging && SystemService.batCapacity <= 30 && !isCrit
                    color: bar.activePopoutName === "battery"
                        ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
                        : (isCrit ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.24)
                                  : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14))
                    border.width: 1
                    border.color: isCrit ? Theme.danger : (isWarn ? Theme.warning : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.35))

                    Text {
                        id: batTxt
                        anchors.centerIn: parent
                        readonly property string icon: SystemService.batStatus === "Charging"
                            ? ""
                            : (SystemService.batCapacity >= 85 ? ""
                            : SystemService.batCapacity >= 60 ? ""
                            : SystemService.batCapacity >= 35 ? ""
                            : SystemService.batCapacity >= 15 ? "" : "")
                        text: `${icon} ${SystemService.batCapacity}%`
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: parent.isCrit ? Theme.danger : (parent.isWarn ? Theme.warning : Theme.fg)
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: bar.hoverPopout("battery", bar.itemCenterX(batPill))
                        onClicked: bar.togglePopout("battery", bar.itemCenterX(batPill))
                    }
                }

                // Palette / Switcher Quick Button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: palBtnHover.containsMouse
                        ? Theme.primary
                        : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                    Text {
                        anchors.centerIn: parent
                        text: "󰒓"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        color: palBtnHover.containsMouse ? "#0d1117" : Theme.primary
                    }
                    MouseArea {
                        id: palBtnHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Theme.openPalette()
                    }
                }
            }
        }
    }
}
