import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Bluetooth
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../services"

PanelWindow {
    id: root

    signal openDashboard()

    property string currentName: "" // "", "media", "network", "bluetooth", "audio", "battery", "language"
    property real anchorX: 960
    property string passwordPromptSsid: ""
    readonly property bool hasOpen: currentName !== ""

    function toggle(name, xPos) {
        if (currentName === name) {
            close();
        } else {
            open(name, xPos);
        }
    }

    function open(name, xPos) {
        if (xPos !== undefined && xPos > 0)
            anchorX = xPos;
        passwordPromptSsid = "";
        currentName = name;
        if (name === "network")
            SystemService.refreshWifiList(false);
        popoutCard.forceActiveFocus();
    }

    function close() {
        currentName = "";
        passwordPromptSsid = "";
    }

    visible: hasOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    WlrLayershell.namespace: "tymeconfig-popouts"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: hasOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Click outside closes popout
    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    readonly property real targetWidth: {
        if (currentName === "media") return 380;
        if (currentName === "network") return 330;
        if (currentName === "bluetooth") return 310;
        if (currentName === "audio") return 350;
        if (currentName === "battery") return 300;
        if (currentName === "language") return 220;
        return 300;
    }

    readonly property real targetHeight: Math.min(540, contentCol.implicitHeight + 28)

    Rectangle {
        id: popoutCard
        y: 56 // Exact 8px below TopBar (y=8..48)
        x: Math.max(80, Math.min(root.width - width - 10, root.anchorX - width / 2))
        width: root.targetWidth
        height: root.targetHeight
        radius: 18
        color: Qt.rgba(Theme.bgDeep.r, Theme.bgDeep.g, Theme.bgDeep.b, 0.92)
        border.width: 1.4
        border.color: Theme.glassBorder
        clip: true

        Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } }
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } }
        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutQuint } }

        Keys.onEscapePressed: root.close()

        // Absorb clicks inside the popout
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: contentCol
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            spacing: 10

            // ================= MEDIA & NOTIFICATIONS POPOUT =================
            ColumnLayout {
                visible: root.currentName === "media"
                Layout.fillWidth: true
                spacing: 10

                readonly property MprisPlayer player: MediaAudioService.activePlayer

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "󰎆  Media & Notifications"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.primary
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: dashBtnTxt.implicitWidth + 12
                        radius: 11
                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                        Text {
                            id: dashBtnTxt
                            anchors.centerIn: parent
                            text: "Dashboard"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.primary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.close();
                                root.openDashboard();
                            }
                        }
                    }
                }

                // Player Card
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 92
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.04)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 40
                                Layout.preferredHeight: 40
                                radius: 8
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                                clip: true
                                Image {
                                    anchors.fill: parent
                                    fillMode: Image.PreserveAspectCrop
                                    source: parent.parent.parent.parent.parent.player?.trackArtUrl ?? ""
                                    visible: status === Image.Ready
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: !(parent.parent.parent.parent.parent.player?.trackArtUrl)
                                    text: "󰝚"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 18
                                    color: Theme.primary
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: MediaAudioService.activePlayer ? (MediaAudioService.activePlayer.trackTitle || "Unknown Track") : "Nothing Playing"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: Theme.fg
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: MediaAudioService.activePlayer ? (MediaAudioService.activePlayer.trackArtist || MediaAudioService.activePlayer.identity || "") : "Open Spotify or browser media"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.fgMuted
                                }
                            }

                            RowLayout {
                                spacing: 4
                                Rectangle {
                                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.08)
                                    Text { anchors.centerIn: parent; text: "󰒮"; font.family: Theme.fontFamily; color: Theme.fg }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (MediaAudioService.activePlayer?.canGoPrevious) MediaAudioService.activePlayer.previous()
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                                    color: Theme.primary
                                    Text {
                                        anchors.centerIn: parent
                                        text: MediaAudioService.activePlayer?.playbackState === MprisPlaybackState.Playing ? "󰏤" : "󰐊"
                                        font.family: Theme.fontFamily
                                        color: "#0d1117"
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (MediaAudioService.activePlayer?.canTogglePlaying) MediaAudioService.activePlayer.togglePlaying()
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.08)
                                    Text { anchors.centerIn: parent; text: "󰒭"; font.family: Theme.fontFamily; color: Theme.fg }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (MediaAudioService.activePlayer?.canGoNext) MediaAudioService.activePlayer.next()
                                    }
                                }
                            }
                        }

                        Slider {
                            Layout.fillWidth: true
                            from: 0
                            to: Math.max(1, MediaAudioService.activePlayer?.length ?? 1)
                            value: pressed ? value : (MediaAudioService.activePlayer?.position ?? 0)
                            enabled: !!(MediaAudioService.activePlayer && MediaAudioService.activePlayer.canSeek && MediaAudioService.activePlayer.length > 0)
                            onMoved: {
                                if (MediaAudioService.activePlayer && MediaAudioService.activePlayer.canSeek)
                                    MediaAudioService.activePlayer.position = value;
                            }
                        }
                    }
                }

                // Notifications Section
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: `Notifications (${NotifService.history.length})`
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: Theme.secondary
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: NotifService.dnd ? "DND: On" : "DND: Off"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: NotifService.dnd ? Theme.warning : Theme.fgMuted
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: NotifService.dnd = !NotifService.dnd
                        }
                    }
                    Text {
                        visible: NotifService.history.length > 0
                        text: "  •  Clear"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        color: Theme.danger
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: NotifService.clearAll()
                        }
                    }
                }

                Repeater {
                    model: NotifService.history.slice(0, 4)
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        radius: 9
                        color: Qt.rgba(1, 1, 1, 0.04)
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 7
                            spacing: 1
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: modelData.summary || modelData.appName
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: Theme.fg
                                }
                                Text {
                                    text: modelData.time
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    color: Theme.fgMuted
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.body || modelData.appName
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                color: Theme.fgMuted
                            }
                        }
                    }
                }

                Text {
                    visible: NotifService.history.length === 0
                    text: "No recent notifications"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.fgMuted
                }
            }

            // ================= WI-FI / NETWORK POPOUT =================
            ColumnLayout {
                visible: root.currentName === "network"
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "  Wi-Fi Networks"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.primary
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: scanLbl.implicitWidth + 12
                        radius: 11
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            id: scanLbl
                            anchors.centerIn: parent
                            text: SystemService.wifiScanning ? "Scanning..." : "↻ Scan"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Theme.secondary
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.refreshWifiList(true)
                        }
                    }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 44
                        radius: 11
                        color: SystemService.wifiEnabled ? Theme.primary : Qt.rgba(1, 1, 1, 0.10)
                        Text {
                            anchors.centerIn: parent
                            text: SystemService.wifiEnabled ? "ON" : "OFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                            color: SystemService.wifiEnabled ? "#0d1117" : Theme.fgMuted
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.toggleWifi()
                        }
                    }
                }

                Text {
                    visible: SystemService.wifiError !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: SystemService.wifiError
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.danger
                }

                // Inline Password Input when connecting to secured SSID
                Rectangle {
                    visible: root.passwordPromptSsid !== ""
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    radius: 10
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)
                    border.width: 1
                    border.color: Theme.primary

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6
                        Text {
                            text: `Password for ${root.passwordPromptSsid}:`
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fg
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 7
                                color: Qt.rgba(0, 0, 0, 0.35)
                                TextInput {
                                    id: wifiPassInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    echoMode: TextInput.Password
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    color: Theme.fg
                                    onAccepted: {
                                        SystemService.connectWifi(root.passwordPromptSsid, text);
                                        text = "";
                                        root.passwordPromptSsid = "";
                                    }
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 56
                                Layout.preferredHeight: 28
                                radius: 7
                                color: Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: "Join"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                    color: "#0d1117"
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SystemService.connectWifi(root.passwordPromptSsid, wifiPassInput.text);
                                        wifiPassInput.text = "";
                                        root.passwordPromptSsid = "";
                                    }
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: SystemService.wifiNetworks
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 9
                        color: modelData.active
                            ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                            : (netH.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.035))
                        border.width: modelData.active ? 1 : 0
                        border.color: Theme.primary

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Text {
                                text: modelData.secured ? "" : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: modelData.active ? Theme.primary : Theme.fgMuted
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.ssid
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: modelData.active
                                color: Theme.fg
                            }
                            Text {
                                text: SystemService.wifiConnectingSsid === modelData.ssid
                                    ? "..."
                                    : (modelData.active ? "Connected" : `${modelData.signal}%`)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: modelData.active ? Theme.primary : Theme.fgMuted
                            }
                        }

                        MouseArea {
                            id: netH
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.active) return;
                                if (modelData.secured) {
                                    root.passwordPromptSsid = modelData.ssid;
                                    wifiPassInput.forceActiveFocus();
                                } else {
                                    SystemService.connectWifi(modelData.ssid, "");
                                }
                            }
                        }
                    }
                }
            }

            // ================= BLUETOOTH POPOUT =================
            ColumnLayout {
                visible: root.currentName === "bluetooth"
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "  Bluetooth"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        color: Theme.primary
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: btScanTxt.implicitWidth + 12
                        radius: 11
                        color: SystemService.btDiscovering ? Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.22) : Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            id: btScanTxt
                            anchors.centerIn: parent
                            text: SystemService.btDiscovering ? "Scanning..." : "Scan"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: SystemService.btDiscovering ? Theme.tertiary : Theme.secondary
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.toggleBtDiscovery()
                        }
                    }
                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 44
                        radius: 11
                        color: SystemService.btEnabled ? Theme.primary : Qt.rgba(1, 1, 1, 0.10)
                        Text {
                            anchors.centerIn: parent
                            text: SystemService.btEnabled ? "ON" : "OFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                            color: SystemService.btEnabled ? "#0d1117" : Theme.fgMuted
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.toggleBluetooth()
                        }
                    }
                }

                Repeater {
                    model: SystemService.btDevices.slice(0, 7)
                    delegate: Rectangle {
                        required property BluetoothDevice modelData
                        readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 9
                        color: modelData.connected
                            ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                            : (btH.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.035))
                        border.width: modelData.connected ? 1 : 0
                        border.color: Theme.primary

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            Text {
                                text: modelData.connected ? "󰂱" : ""
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                color: modelData.connected ? Theme.primary : Theme.fgMuted
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData.name || modelData.deviceName || modelData.address
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: modelData.connected
                                color: Theme.fg
                            }
                            Text {
                                text: busy ? "..." : (modelData.connected ? "Disconnect" : "Connect")
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: modelData.connected ? Theme.danger : Theme.secondary
                            }
                        }

                        MouseArea {
                            id: btH
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.toggleBtDevice(modelData)
                        }
                    }
                }

                Text {
                    visible: SystemService.btDevices.length === 0
                    text: SystemService.btEnabled ? "No paired or discovered devices" : "Bluetooth adapter is disabled"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.fgMuted
                }
            }

            // ================= PIPEWIRE AUDIO POPOUT =================
            ColumnLayout {
                visible: root.currentName === "audio"
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "  Audio & PipeWire"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: Theme.primary
                }

                // Master Output Slider
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 7
                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
                        Text {
                            anchors.centerIn: parent
                            text: MediaAudioService.muted ? "" : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: MediaAudioService.muted ? Theme.danger : Theme.primary
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MediaAudioService.toggleMute() }
                    }
                    Slider {
                        Layout.fillWidth: true
                        from: 0; to: 1.4
                        value: MediaAudioService.volume
                        onMoved: MediaAudioService.setVolume(value)
                    }
                    Text {
                        Layout.preferredWidth: 36
                        horizontalAlignment: Text.AlignRight
                        text: `${Math.round(MediaAudioService.volume * 100)}%`
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary
                    }
                }

                // Mic Input Slider
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 7
                        color: Qt.rgba(1, 1, 1, 0.06)
                        Text {
                            anchors.centerIn: parent
                            text: MediaAudioService.sourceMuted ? "" : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            color: MediaAudioService.sourceMuted ? Theme.danger : Theme.fg
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MediaAudioService.toggleSourceMute() }
                    }
                    Slider {
                        Layout.fillWidth: true
                        from: 0; to: 1.4
                        value: MediaAudioService.sourceVolume
                        onMoved: MediaAudioService.setSourceVolume(value)
                    }
                    Text {
                        Layout.preferredWidth: 36
                        horizontalAlignment: Text.AlignRight
                        text: `${Math.round(MediaAudioService.sourceVolume * 100)}%`
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                    }
                }

                Text {
                    text: "Output Devices"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                }

                Repeater {
                    model: MediaAudioService.outputSinks
                    delegate: Rectangle {
                        required property PwNode modelData
                        readonly property bool active: MediaAudioService.activeOutputSink?.id === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 8
                        color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20) : Qt.rgba(1, 1, 1, 0.04)
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            Text { text: active ? "●" : "○"; font.pixelSize: 10; color: active ? Theme.primary : Theme.fgMuted }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: modelData.description || modelData.name
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                            }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MediaAudioService.setAudioSink(modelData) }
                    }
                }

                Text {
                    visible: MediaAudioService.streams.length > 0
                    text: "App Mixer"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                }

                Repeater {
                    model: MediaAudioService.streams
                    delegate: Rectangle {
                        required property PwNode modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.035)
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 6
                            Text {
                                text: modelData?.audio?.muted ? "" : ""
                                font.family: Theme.fontFamily; font.pixelSize: 11
                                color: modelData?.audio?.muted ? Theme.danger : Theme.secondary
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: MediaAudioService.toggleStreamMute(modelData) }
                            }
                            Text {
                                Layout.preferredWidth: 92; elide: Text.ElideRight
                                text: MediaAudioService.streamLabel(modelData)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                            }
                            Slider {
                                Layout.fillWidth: true; from: 0; to: 1.4
                                value: modelData?.audio?.volume ?? 1.0
                                onMoved: MediaAudioService.setStreamVolume(modelData, value)
                            }
                            Text {
                                Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight
                                text: `${Math.round((modelData?.audio?.volume ?? 0) * 100)}%`
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                            }
                        }
                    }
                }
            }

            // ================= BATTERY & POWER PROFILE POPOUT =================
            ColumnLayout {
                visible: root.currentName === "battery"
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: `BAT1 • ${SystemService.batCapacity}%`
                        font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true; color: Theme.primary
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: SystemService.batStatus
                        font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.secondary
                    }
                }

                Text {
                    visible: SystemService.batTimeText !== ""
                    text: `${SystemService.batStatus === "Charging" ? "Time to full:" : "Time remaining:"} ${SystemService.batTimeText}`
                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                }

                Text {
                    text: "Power Profile"
                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                }

                Repeater {
                    model: [
                        { id: "power-saver", label: "󰌪  Power Saver", desc: "Lower clocks & longer battery" },
                        { id: "balanced", label: "󰗑  Balanced", desc: "Adaptive performance & battery" },
                        { id: "performance", label: "  Performance", desc: "Maximum CPU/GPU boost" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: SystemService.powerProfile === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredHeight: 40
                        radius: 9
                        color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : Qt.rgba(1, 1, 1, 0.04)
                        border.width: active ? 1 : 0
                        border.color: Theme.primary

                        ColumnLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 5; anchors.bottomMargin: 5; spacing: 1
                            Text { text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: active; color: Theme.fg }
                            Text { text: modelData.desc; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: SystemService.setPowerProfile(modelData.id)
                        }
                    }
                }
            }

            // ================= LANGUAGE / IME POPOUT =================
            ColumnLayout {
                visible: root.currentName === "language"
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "  Input Method"
                    font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.primary
                }

                Repeater {
                    model: [
                        { code: "EN", ime: "keyboard-us", label: "English (US)" },
                        { code: "RU", ime: "keyboard-ru-phonetic", label: "Russian (Phonetic)" },
                        { code: "TH", ime: "keyboard-th", label: "Thai (Kedmanee)" },
                        { code: "ZH", ime: "pinyin", label: "Chinese (Pinyin)" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: SystemService.inputLang === modelData.code
                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 8
                        color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : Qt.rgba(1, 1, 1, 0.04)
                        border.width: active ? 1 : 0
                        border.color: Theme.primary

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            Text { text: modelData.code; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: active ? Theme.primary : Theme.secondary }
                            Text { Layout.fillWidth: true; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fg }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SystemService.setLanguage(modelData.ime);
                                root.close();
                            }
                        }
                    }
                }
            }
        }
    }
}
