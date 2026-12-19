import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: recRoot

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: recording ? Theme.danger : Theme.glassMutedBorder
    clip: true

    readonly property string recScript: `${Theme.scriptsDir}/screen-recorder.py`

    property bool recording: false
    property bool replayMode: false
    property int elapsedSec: 0
    property string outputFile: ""
    property string recordingsDir: ""
    property string statusMsg: ""
    property string errorMsg: ""

    property var monitors: []
    property var audioDevices: []
    property var recordings: []

    property string selectedTarget: "portal"
    property string selectedRegion: ""
    property int selectedFps: 60
    property string selectedQuality: "very_high"
    property string selectedCodec: "h264"
    property string selectedAudio: "system"
    property string selectedAudioDevice: "auto"
    property bool captureCursor: true
    property int replaySec: 0

    function formatElapsed(sec) {
        const m = Math.floor(sec / 60);
        const s = sec % 60;
        return `${String(m).padStart(2, "0")}:${String(s).padStart(2, "0")}`;
    }

    function runCmd(args, onDone) {
        cmdProc.callback = onDone || null;
        cmdProc.command = ["python3", recScript].concat(args);
        cmdProc.running = true;
    }

    function refreshStatus() {
        if (!statusProc.running) {
            statusProc.command = ["python3", recScript, "status"];
            statusProc.running = true;
        }
    }

    function applyStatusData(d) {
        if (!d || !d.ok) {
            if (d && d.error) errorMsg = d.error;
            return;
        }
        errorMsg = "";
        recording = !!d.recording;
        replayMode = !!d.replay_mode;
        elapsedSec = d.elapsed_sec || 0;
        outputFile = d.output_file || "";
        recordingsDir = d.recordings_dir || "";
        monitors = d.monitors || [];
        audioDevices = d.audio_devices || [];
        recordings = d.recordings || [];
        if (monitors.length > 0 && selectedTarget === "portal") {
            // Keep portal or first monitor if user hasn't picked
        }
    }

    Component.onCompleted: refreshStatus()
    onVisibleChanged: if (visible) refreshStatus()

    Timer {
        interval: 1000
        running: recRoot.visible && recRoot.recording
        repeat: true
        onTriggered: recRoot.elapsedSec += 1
    }

    Timer {
        interval: 5000
        running: recRoot.visible
        repeat: true
        onTriggered: recRoot.refreshStatus()
    }

    Process {
        id: statusProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    recRoot.applyStatusData(JSON.parse(text));
                } catch (e) {}
            }
        }
    }

    Process {
        id: cmdProc
        property var callback: null
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (cmdProc.callback) cmdProc.callback(d);
                    else recRoot.applyStatusData(d);
                } catch (e) {
                    recRoot.errorMsg = "Command failed";
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        // Header + Live Status
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: 10; height: 10; radius: 5
                color: recRoot.recording ? Theme.danger : Theme.fgMuted
                opacity: recRoot.recording ? (pulseTimer.tick ? 1.0 : 0.35) : 0.6
                Timer {
                    id: pulseTimer
                    property bool tick: true
                    interval: 550
                    running: recRoot.recording
                    repeat: true
                    onTriggered: tick = !tick
                }
            }

            Text {
                text: recRoot.recording
                    ? (recRoot.replayMode ? `REPLAY BUFFER ACTIVE  •  ${recRoot.formatElapsed(recRoot.elapsedSec)}` : `RECORDING  •  ${recRoot.formatElapsed(recRoot.elapsedSec)}`)
                    : "Screen Recorder (gpu-screen-recorder)"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.bold: true
                color: recRoot.recording ? Theme.danger : Theme.fg
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: recRoot.errorMsg.length > 0
                text: recRoot.errorMsg
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.danger
                elide: Text.ElideRight
                Layout.maximumWidth: 260
            }

            Text {
                visible: recRoot.statusMsg.length > 0 && recRoot.errorMsg.length === 0
                text: recRoot.statusMsg
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.success
            }

            Rectangle {
                visible: recRoot.recording && recRoot.replayMode
                Layout.preferredHeight: 32
                Layout.preferredWidth: saveRepTxt.implicitWidth + 22
                radius: 10
                color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.22)
                border.width: 1
                border.color: Theme.warning
                Text {
                    id: saveRepTxt
                    anchors.centerIn: parent
                    text: "󰆓 Save Replay"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: Theme.warning
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: recRoot.runCmd(["save-replay"], d => {
                        if (d.ok) recRoot.statusMsg = "Replay saved!";
                        else recRoot.errorMsg = d.error || "Failed";
                    })
                }
            }

            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: recBtnTxt.implicitWidth + 26
                radius: 10
                color: recRoot.recording ? Theme.danger : Theme.primary
                Text {
                    id: recBtnTxt
                    anchors.centerIn: parent
                    text: recRoot.recording ? "󰓛 Stop Recording" : (recRoot.replaySec > 0 ? "󰑋 Start Replay Buffer" : "󰑊 Start Recording")
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: recRoot.recording ? "#ffffff" : "#0d1117"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (recRoot.recording) {
                            recRoot.statusMsg = "";
                            recRoot.runCmd(["stop"]);
                        } else {
                            recRoot.statusMsg = "";
                            const payload = {
                                target: recRoot.selectedTarget,
                                region: recRoot.selectedRegion,
                                fps: recRoot.selectedFps,
                                quality: recRoot.selectedQuality,
                                codec: recRoot.selectedCodec,
                                audio: recRoot.selectedAudio,
                                audio_device: recRoot.selectedAudioDevice,
                                cursor: recRoot.captureCursor,
                                replay_sec: recRoot.replaySec
                            };
                            recRoot.runCmd(["start", JSON.stringify(payload)]);
                        }
                    }
                }
            }
        }

        // Main Split: Left = Settings, Right = Recordings Library
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Left: Capture & Encoding Settings
            Rectangle {
                Layout.preferredWidth: 440
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.03)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true

                    ColumnLayout {
                        width: parent.width
                        spacing: 12

                        // Capture Target
                        Text {
                            text: "CAPTURE SOURCE"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: recRoot.monitors
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: recRoot.selectedRegion === "" && recRoot.selectedTarget === modelData.id
                                    height: 28
                                    width: monLbl.implicitWidth + 18
                                    radius: 8
                                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                    border.width: 1
                                    border.color: active ? Theme.primary : Theme.glassMutedBorder
                                    Text {
                                        id: monLbl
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
                                        enabled: !recRoot.recording
                                        onClicked: {
                                            recRoot.selectedRegion = "";
                                            recRoot.selectedTarget = modelData.id;
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                height: 28
                                width: regLbl.implicitWidth + 18
                                radius: 8
                                color: recRoot.selectedRegion !== "" ? Theme.tertiary : Qt.rgba(1, 1, 1, 0.06)
                                border.width: 1
                                border.color: recRoot.selectedRegion !== "" ? Theme.tertiary : Theme.glassMutedBorder
                                Text {
                                    id: regLbl
                                    anchors.centerIn: parent
                                    text: recRoot.selectedRegion !== "" ? `Region: ${recRoot.selectedRegion}` : "󰆞 Pick Region (slurp)"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: recRoot.selectedRegion !== ""
                                    color: recRoot.selectedRegion !== "" ? "#0d1117" : Theme.fg
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: !recRoot.recording
                                    onClicked: recRoot.runCmd(["pick-region"], d => {
                                        if (d.ok && d.region) recRoot.selectedRegion = d.region;
                                        else if (d.error) recRoot.errorMsg = d.error;
                                    })
                                }
                            }
                        }

                        // FPS
                        Text {
                            text: "FRAME RATE"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        RowLayout {
                            spacing: 6
                            Repeater {
                                model: [30, 60, 120]
                                delegate: Rectangle {
                                    required property int modelData
                                    readonly property bool active: recRoot.selectedFps === modelData
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: 64
                                    radius: 8
                                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        anchors.centerIn: parent
                                        text: `${modelData} FPS`
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.selectedFps = modelData
                                    }
                                }
                            }
                        }

                        // Quality
                        Text {
                            text: "QUALITY"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        RowLayout {
                            spacing: 6
                            Repeater {
                                model: [
                                    { id: "medium", label: "Medium" },
                                    { id: "high", label: "High" },
                                    { id: "very_high", label: "Very High" },
                                    { id: "ultra", label: "Ultra" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: recRoot.selectedQuality === modelData.id
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: qTxt.implicitWidth + 16
                                    radius: 8
                                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        id: qTxt
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.selectedQuality = modelData.id
                                    }
                                }
                            }
                        }

                        // Codec & Cursor
                        Text {
                            text: "CODEC & CURSOR"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        RowLayout {
                            spacing: 6
                            Repeater {
                                model: ["h264", "hevc", "av1"]
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool active: recRoot.selectedCodec === modelData
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: 64
                                    radius: 8
                                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.toUpperCase()
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.selectedCodec = modelData
                                    }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: curTxt.implicitWidth + 18
                                radius: 8
                                color: recRoot.captureCursor ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                                border.width: 1
                                border.color: recRoot.captureCursor ? Theme.success : Theme.glassMutedBorder
                                Text {
                                    id: curTxt
                                    anchors.centerIn: parent
                                    text: recRoot.captureCursor ? "󰇀 Cursor: On" : "󰇀 Cursor: Off"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: recRoot.captureCursor ? Theme.success : Theme.fgMuted
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    enabled: !recRoot.recording
                                    onClicked: recRoot.captureCursor = !recRoot.captureCursor
                                }
                            }
                        }

                        // Audio
                        Text {
                            text: "AUDIO INPUT"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        RowLayout {
                            spacing: 6
                            Repeater {
                                model: [
                                    { id: "none", label: "Mute" },
                                    { id: "system", label: "System" },
                                    { id: "mic", label: "Mic" },
                                    { id: "both", label: "Sys + Mic" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: recRoot.selectedAudio === modelData.id
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: aTxt.implicitWidth + 16
                                    radius: 8
                                    color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        id: aTxt
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.selectedAudio = modelData.id
                                    }
                                }
                            }
                        }

                        // Audio Device
                        Text {
                            visible: recRoot.audioDevices.length > 1 && (recRoot.selectedAudio === "system" || recRoot.selectedAudio === "both")
                            text: "OUTPUT DEVICE"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        Flow {
                            visible: recRoot.audioDevices.length > 1 && (recRoot.selectedAudio === "system" || recRoot.selectedAudio === "both")
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: recRoot.audioDevices
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: recRoot.selectedAudioDevice === modelData.id
                                    height: 26
                                    width: Math.min(400, devTxt.implicitWidth + 16)
                                    radius: 8
                                    color: active ? Theme.secondary : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        id: devTxt
                                        anchors.centerIn: parent
                                        width: Math.min(384, implicitWidth)
                                        elide: Text.ElideRight
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.selectedAudioDevice = modelData.id
                                    }
                                }
                            }
                        }

                        // Replay Buffer
                        Text {
                            text: "REPLAY BUFFER"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        RowLayout {
                            spacing: 6
                            Repeater {
                                model: [
                                    { sec: 0, label: "Off" },
                                    { sec: 30, label: "30s" },
                                    { sec: 60, label: "60s" },
                                    { sec: 120, label: "120s" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool active: recRoot.replaySec === modelData.sec
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: 58
                                    radius: 8
                                    color: active ? Theme.warning : Qt.rgba(1, 1, 1, 0.06)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.label
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: active
                                        color: active ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        enabled: !recRoot.recording
                                        onClicked: recRoot.replaySec = modelData.sec
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right: Saved Recordings
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.03)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: `SAVED RECORDINGS (${recRoot.recordings.length})`
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            color: Theme.fgMuted
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredHeight: 24
                            Layout.preferredWidth: openDirTxt.implicitWidth + 14
                            radius: 7
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: openDirTxt
                                anchors.centerIn: parent
                                text: "󰉋 Open Folder"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                color: Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (recRoot.recordingsDir)
                                        Quickshell.execDetached(["xdg-open", recRoot.recordingsDir]);
                                }
                            }
                        }
                    }

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 6
                        model: recRoot.recordings

                        delegate: Rectangle {
                            required property var modelData
                            width: ListView.view.width
                            height: 46
                            radius: 10
                            color: Qt.rgba(1, 1, 1, 0.045)
                            border.width: 1
                            border.color: Theme.glassMutedBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: modelData.name
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: Theme.fg
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                    }
                                    Text {
                                        text: `${modelData.date_str}  •  ${modelData.size_mb} MB`
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        color: Theme.fgMuted
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 50; Layout.preferredHeight: 24; radius: 6
                                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                                    Text {
                                        anchors.centerIn: parent; text: "▶ Play"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.primary
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: Quickshell.execDetached(["xdg-open", modelData.path])
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 26; Layout.preferredHeight: 24; radius: 6
                                    color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                    Text {
                                        anchors.centerIn: parent; text: "󰆴"
                                        font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.danger
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: recRoot.runCmd(["delete", modelData.path])
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: recRoot.recordings.length === 0
                        text: "No recordings yet. Hit Start Recording to capture."
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.fgMuted
                        Layout.alignment: Qt.AlignHCenter
                    }
                }
            }
        }
    }
}
