import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: sfRoot

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: (cfg.loudmic || cfg.dogshit_enabled) ? Theme.danger : Theme.glassMutedBorder
    clip: true

    readonly property string ctlScript: `${Theme.scriptsDir}/soundfcker-ctl.py`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000"
    readonly property string statePath: `${runtimeDir}/soundfcker-state.json`
    readonly property string meterPath: `${runtimeDir}/soundfcker-meter.json`

    property var cfg: ({
        enabled: true,
        mic_passthrough: true,
        monitor_enabled: false,
        monitor_volume: 0.35,
        input_source: "",
        mic_gain: 1.0,
        loudmic: false,
        clip_mode: "hard",
        dogshit_enabled: false,
        dogshit_amount: 0.75,
        voice_preset: "normal",
        pitch_semitones: 0.0,
        fx_bass: 0.0,
        fx_echo: 0.0,
        fx_reverb: 0.0,
        fx_bitcrush: 0.0,
        fx_ringmod: 0.0,
        noise_gate: 0.0,
        sb_volume: 1.0,
        sb_speed: 1.0,
        sb_overlap: true,
        sb_loop: false,
        tts_voice: "normal"
    })
    property var sounds: []
    property var playing: []
    property var sources: []
    property string activeSource: ""
    property string defaultSource: ""
    property bool recordingClip: false
    property real inPeak: 0.0
    property real outPeak: 0.0
    property bool isClipping: false
    property string searchQuery: ""
    property bool browserOpen: false
    property string browsePath: ""
    property string browseParent: ""
    property string homePath: Quickshell.env("HOME") || "/home/tyme"
    property var browseDirs: []
    property var browseFiles: []
    property var selectedImportPaths: []

    function openBrowser(dirPath) {
        browserOpen = true;
        selectedImportPaths = [];
        browseProc.command = ["python3", ctlScript, "browse", dirPath || browsePath || homePath];
        browseProc.running = true;
    }

    function toggleSelectImport(path) {
        const idx = selectedImportPaths.indexOf(path);
        const next = selectedImportPaths.slice();
        if (idx === -1) next.push(path);
        else next.splice(idx, 1);
        selectedImportPaths = next;
    }

    function importSelected() {
        if (selectedImportPaths.length === 0) return;
        Quickshell.execDetached(["python3", ctlScript, "import-paths", JSON.stringify(selectedImportPaths)]);
        selectedImportPaths = [];
        browserOpen = false;
    }

    Process {
        id: browseProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    sfRoot.browsePath = d.path || "";
                    sfRoot.browseParent = d.parent || "";
                    if (d.home) sfRoot.homePath = d.home;
                    sfRoot.browseDirs = d.dirs || [];
                    sfRoot.browseFiles = d.files || [];
                } catch (e) {}
            }
        }
    }

    readonly property bool virtMicActive: defaultSource === "virt_mic_mic"

    readonly property var filteredSounds: {
        const q = searchQuery.trim().toLowerCase();
        if (!q) return sounds;
        return sounds.filter(s => (s.name || "").toLowerCase().indexOf(q) !== -1);
    }

    function isSoundPlaying(path) {
        for (let i = 0; i < playing.length; i++) {
            if (playing[i].path === path) return true;
        }
        return false;
    }

    function sendCmd(payload) {
        Quickshell.execDetached(["python3", ctlScript, "cmd", JSON.stringify(payload)]);
    }

    function setCfg(updates) {
        const next = Object.assign({}, cfg, updates);
        cfg = next;
        sendCmd({ op: "set_config", values: updates });
    }

    Component.onCompleted: {
        Quickshell.execDetached(["python3", ctlScript, "ensure"]);
    }

    FileView {
        id: stateFile
        path: sfRoot.statePath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (d.config) sfRoot.cfg = Object.assign({}, sfRoot.cfg, d.config);
                if (d.sounds) sfRoot.sounds = d.sounds;
                if (d.playing) sfRoot.playing = d.playing;
                if (d.sources) sfRoot.sources = d.sources;
                if (d.active_source !== undefined) sfRoot.activeSource = d.active_source;
                if (d.default_source !== undefined) sfRoot.defaultSource = d.default_source;
                if (d.recording !== undefined) sfRoot.recordingClip = !!d.recording;
            } catch (e) {}
        }
    }

    FileView {
        id: meterFile
        path: sfRoot.meterPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const m = JSON.parse(text());
                sfRoot.inPeak = m.in || 0;
                sfRoot.outPeak = m.out || 0;
                sfRoot.isClipping = !!m.clip;
            } catch (e) {}
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        // Header Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "󰓃"
                font.family: Theme.fontFamily
                font.pixelSize: 16
                color: cfg.enabled ? Theme.danger : Theme.fgMuted
            }
            Text {
                text: "soundf**ker"
                font.family: Theme.fontFamily
                font.pixelSize: 14
                font.bold: true
                color: Theme.fg
            }

            // Live VU Meters
            Rectangle {
                Layout.preferredWidth: 150
                Layout.preferredHeight: 22
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1
                border.color: isClipping ? Theme.danger : Theme.glassMutedBorder
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 2
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 5
                        radius: 2
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Rectangle {
                            width: Math.min(parent.width, parent.width * Math.min(1.0, inPeak * 1.8))
                            height: parent.height
                            radius: 2
                            color: Theme.tertiary
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 5
                        radius: 2
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Rectangle {
                            width: Math.min(parent.width, parent.width * Math.min(1.0, outPeak))
                            height: parent.height
                            radius: 2
                            color: isClipping ? Theme.danger : Theme.primary
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // 1-Click Virtual Mic Switch
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: vmLbl.implicitWidth + 16
                radius: 7
                color: virtMicActive ? Theme.tertiary : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: virtMicActive ? Theme.tertiary : Theme.glassMutedBorder
                Text {
                    id: vmLbl
                    anchors.centerIn: parent
                    text: virtMicActive ? "● Mic: virt_mic_mic" : "Use virt_mic_mic"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: virtMicActive ? "#0d1117" : Theme.fg
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sendCmd({ op: virtMicActive ? "restore_mic" : "use_virt_mic" })
                }
            }

            // Mic Passthrough Toggle
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: mpLbl.implicitWidth + 14
                radius: 7
                color: cfg.mic_passthrough ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: cfg.mic_passthrough ? Theme.primary : Theme.glassMutedBorder
                Text {
                    id: mpLbl
                    anchors.centerIn: parent
                    text: cfg.mic_passthrough ? " Mic ON" : " Mic OFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: cfg.mic_passthrough ? Theme.primary : Theme.fgMuted
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: setCfg({ mic_passthrough: !cfg.mic_passthrough })
                }
            }

            // Monitor Toggle
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: monLbl.implicitWidth + 14
                radius: 7
                color: cfg.monitor_enabled ? Qt.rgba(Theme.secondary.r, Theme.secondary.g, Theme.secondary.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: cfg.monitor_enabled ? Theme.secondary : Theme.glassMutedBorder
                Text {
                    id: monLbl
                    anchors.centerIn: parent
                    text: cfg.monitor_enabled ? " Hear ON" : " Hear OFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: cfg.monitor_enabled ? Theme.secondary : Theme.fgMuted
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: setCfg({ monitor_enabled: !cfg.monitor_enabled })
                }
            }

            // STOP ALL Panic Button
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: stopLbl.implicitWidth + 16
                radius: 7
                color: playing.length > 0 ? Theme.danger : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                border.width: 1
                border.color: Theme.danger
                Text {
                    id: stopLbl
                    anchors.centerIn: parent
                    text: "■ STOP ALL"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: playing.length > 0 ? "#0d1117" : Theme.danger
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sendCmd({ op: "stop_all" })
                }
            }
        }

        // Main Split: Left DSP Controls | Right Soundboard
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // LEFT: Loudmic, Dogshit Micer, Voice Changer, Effects
            Flickable {
                Layout.preferredWidth: 370
                Layout.fillHeight: true
                contentHeight: leftCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: leftCol
                    width: parent.width - 4
                    spacing: 8

                    // 1. LOUDMIC + NO-LIMIT GAIN
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: loudCol.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: cfg.loudmic ? Theme.danger : Theme.glassMutedBorder

                        ColumnLayout {
                            id: loudCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    text: "LOUDMIC & NO-LIMIT GAIN"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.danger
                                }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    Layout.preferredHeight: 22; Layout.preferredWidth: clipLbl.implicitWidth + 12; radius: 6
                                    color: Qt.rgba(1, 1, 1, 0.07)
                                    Text {
                                        id: clipLbl; anchors.centerIn: parent
                                        text: cfg.clip_mode === "hard" ? "Clip: HARD" : "Clip: SOFT"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: setCfg({ clip_mode: cfg.clip_mode === "hard" ? "soft" : "hard" })
                                    }
                                }
                                Rectangle {
                                    Layout.preferredHeight: 22; Layout.preferredWidth: lmBtn.implicitWidth + 14; radius: 6
                                    color: cfg.loudmic ? Theme.danger : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16)
                                    Text {
                                        id: lmBtn; anchors.centerIn: parent
                                        text: cfg.loudmic ? "⚡ LOUDMIC ON" : "LOUDMIC"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                        color: cfg.loudmic ? "#0d1117" : Theme.danger
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: setCfg({ loudmic: !cfg.loudmic })
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Slider {
                                    Layout.fillWidth: true
                                    from: 0.0; to: 50.0
                                    value: Math.min(50.0, cfg.mic_gain)
                                    onMoved: setCfg({ mic_gain: Math.round(value * 10) / 10 })
                                }
                                TextField {
                                    Layout.preferredWidth: 68
                                    Layout.preferredHeight: 24
                                    text: `${Math.round(cfg.mic_gain * 100)}%`
                                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                                    horizontalAlignment: Text.AlignRight
                                    background: Rectangle { radius: 5; color: Qt.rgba(0,0,0,0.3); border.width: 1; border.color: Theme.glassMutedBorder }
                                    onAccepted: {
                                        const v = parseFloat(text.replace("%", ""));
                                        if (!isNaN(v) && v >= 0) setCfg({ mic_gain: v / 100.0 });
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: [
                                        { label: "100%", val: 1.0 },
                                        { label: "500%", val: 5.0 },
                                        { label: "1500%", val: 15.0 },
                                        { label: "3000%", val: 30.0 },
                                        { label: "5000%", val: 50.0 }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true; Layout.preferredHeight: 20; radius: 5
                                        color: Math.abs(cfg.mic_gain - modelData.val) < 0.1 ? Theme.danger : Qt.rgba(1,1,1,0.06)
                                        Text {
                                            anchors.centerIn: parent; text: modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                            color: Math.abs(cfg.mic_gain - modelData.val) < 0.1 ? "#0d1117" : Theme.fgMuted
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setCfg({ mic_gain: modelData.val }) }
                                    }
                                }
                            }
                        }
                    }

                    // 2. DOGSHIT MICER
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: dogCol.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: cfg.dogshit_enabled ? Theme.secondary : Theme.glassMutedBorder

                        ColumnLayout {
                            id: dogCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: "DOGSHIT MICER"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                                }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    Layout.preferredHeight: 22; Layout.preferredWidth: dogBtn.implicitWidth + 14; radius: 6
                                    color: cfg.dogshit_enabled ? Theme.secondary : Qt.rgba(1,1,1,0.07)
                                    Text {
                                        id: dogBtn; anchors.centerIn: parent
                                        text: cfg.dogshit_enabled ? "● ON" : "OFF"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                        color: cfg.dogshit_enabled ? "#0d1117" : Theme.fgMuted
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: setCfg({ dogshit_enabled: !cfg.dogshit_enabled })
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                Slider {
                                    Layout.fillWidth: true; from: 0.1; to: 1.0
                                    value: cfg.dogshit_amount
                                    onMoved: setCfg({ dogshit_enabled: true, dogshit_amount: Math.round(value * 100) / 100 })
                                }
                                Text {
                                    Layout.preferredWidth: 36; horizontalAlignment: Text.AlignRight
                                    text: `${Math.round(cfg.dogshit_amount * 100)}%`
                                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 4
                                Repeater {
                                    model: [
                                        { label: "Mild", val: 0.3 },
                                        { label: "COD Lobby", val: 0.65 },
                                        { label: "2008 Skype", val: 0.85 },
                                        { label: "Nuclear", val: 1.0 }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true; Layout.preferredHeight: 20; radius: 5
                                        color: (cfg.dogshit_enabled && Math.abs(cfg.dogshit_amount - modelData.val) < 0.05) ? Theme.secondary : Qt.rgba(1,1,1,0.06)
                                        Text {
                                            anchors.centerIn: parent; text: modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: 9
                                            color: (cfg.dogshit_enabled && Math.abs(cfg.dogshit_amount - modelData.val) < 0.05) ? "#0d1117" : Theme.fg
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setCfg({ dogshit_enabled: true, dogshit_amount: modelData.val }) }
                                    }
                                }
                            }
                        }
                    }

                    // 3. VOICE CHANGER
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: vcCol.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        ColumnLayout {
                            id: vcCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "VOICE CHANGER"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.primary }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: `Pitch: ${cfg.pitch_semitones >= 0 ? "+" : ""}${cfg.pitch_semitones.toFixed(1)} st`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                }
                            }

                            Flow {
                                Layout.fillWidth: true; spacing: 4
                                Repeater {
                                    model: [
                                        { id: "normal", label: "Normal", pitch: 0.0 },
                                        { id: "deep", label: "Deep", pitch: -4.5 },
                                        { id: "chipmunk", label: "Chipmunk", pitch: 6.5 },
                                        { id: "demon", label: "Demon", pitch: -8.0 },
                                        { id: "robot", label: "Robot", pitch: 0.0 },
                                        { id: "radio", label: "Radio", pitch: 0.0 },
                                        { id: "megaphone", label: "Megaphone", pitch: 0.0 },
                                        { id: "alien", label: "Alien", pitch: 2.0 }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool active: cfg.voice_preset === modelData.id
                                        height: 22; width: vcLbl.implicitWidth + 14; radius: 6
                                        color: active ? Theme.primary : Qt.rgba(1,1,1,0.06)
                                        Text {
                                            id: vcLbl; anchors.centerIn: parent; text: modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: active
                                            color: active ? "#0d1117" : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: setCfg({ voice_preset: modelData.id, pitch_semitones: modelData.pitch })
                                        }
                                    }
                                }
                            }

                            Slider {
                                Layout.fillWidth: true; from: -12.0; to: 12.0; stepSize: 0.5
                                value: cfg.pitch_semitones
                                onMoved: setCfg({ pitch_semitones: value })
                            }
                        }
                    }

                    // 4. STACKABLE EFFECTS
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: fxCol.implicitHeight + 16
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        ColumnLayout {
                            id: fxCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: "EFFECTS"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.tertiary }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    Layout.preferredHeight: 18; Layout.preferredWidth: rstLbl.implicitWidth + 10; radius: 4
                                    color: Qt.rgba(1,1,1,0.07)
                                    Text { id: rstLbl; anchors.centerIn: parent; text: "Reset FX"; font.family: Theme.fontFamily; font.pixelSize: 8; color: Theme.fgMuted }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: setCfg({ fx_bass: 0, fx_echo: 0, fx_reverb: 0, fx_bitcrush: 0, fx_ringmod: 0, noise_gate: 0 })
                                    }
                                }
                            }

                            Repeater {
                                model: [
                                    { key: "fx_bass", label: "Bass Boost" },
                                    { key: "fx_echo", label: "Echo" },
                                    { key: "fx_reverb", label: "Reverb" },
                                    { key: "fx_bitcrush", label: "Bitcrush" },
                                    { key: "fx_ringmod", label: "Ring Mod" },
                                    { key: "noise_gate", label: "Noise Gate" }
                                ]
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true; spacing: 6
                                    Text {
                                        Layout.preferredWidth: 72
                                        text: modelData.label
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                    }
                                    Slider {
                                        Layout.fillWidth: true; from: 0.0; to: 1.0
                                        value: cfg[modelData.key] || 0.0
                                        onMoved: {
                                            const u = {}; u[modelData.key] = Math.round(value * 100) / 100;
                                            setCfg(u);
                                        }
                                    }
                                    Text {
                                        Layout.preferredWidth: 32; horizontalAlignment: Text.AlignRight
                                        text: `${Math.round((cfg[modelData.key] || 0) * 100)}%`
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg
                                    }
                                }
                            }
                        }
                    }

                    // 5. HARDWARE INPUT MIC + MONITOR VOL
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hwCol.implicitHeight + 14
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        ColumnLayout {
                            id: hwCol; anchors.fill: parent; anchors.margins: 8; spacing: 5
                            Text { text: "HARDWARE MIC INPUT"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fgMuted }
                            Flow {
                                Layout.fillWidth: true; spacing: 4
                                Repeater {
                                    model: sfRoot.sources
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool active: sfRoot.activeSource === modelData.name
                                        height: 22; width: Math.min(260, srcLbl.implicitWidth + 14); radius: 5; clip: true
                                        color: active ? Theme.tertiary : Qt.rgba(1,1,1,0.06)
                                        Text {
                                            id: srcLbl; anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7
                                            verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                                            text: (active ? "● " : "") + (modelData.description || modelData.name)
                                            font.family: Theme.fontFamily; font.pixelSize: 9
                                            color: active ? "#0d1117" : Theme.fg
                                        }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setCfg({ input_source: modelData.name }) }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 6
                                visible: cfg.monitor_enabled
                                Text { text: "Monitor Vol"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.secondary }
                                Slider {
                                    Layout.fillWidth: true; from: 0.0; to: 1.0
                                    value: cfg.monitor_volume
                                    onMoved: setCfg({ monitor_volume: Math.round(value * 100) / 100 })
                                }
                                Text { text: `${Math.round(cfg.monitor_volume * 100)}%`; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.secondary }
                            }
                        }
                    }
                }
            }

            // RIGHT: Soundboard + TTS + Clip Recorder
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Soundboard Toolbar
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: sbToolCol.implicitHeight + 14
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.width: 1
                    border.color: Theme.glassMutedBorder

                    ColumnLayout {
                        id: sbToolCol
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            TextField {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                placeholderText: "Search sounds..."
                                text: sfRoot.searchQuery
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                                placeholderTextColor: Theme.fgMuted
                                background: Rectangle { radius: 6; color: Qt.rgba(0,0,0,0.28); border.width: 1; border.color: Theme.glassMutedBorder }
                                onTextChanged: sfRoot.searchQuery = text
                            }

                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: impLbl.implicitWidth + 14; radius: 6
                                color: Theme.primary
                                Text { id: impLbl; anchors.centerIn: parent; text: "+ Import"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sfRoot.openBrowser("") }
                            }

                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: fldLbl.implicitWidth + 12; radius: 6
                                color: Qt.rgba(1,1,1,0.08)
                                Text { id: fldLbl; anchors.centerIn: parent; text: "󰉋 Folder"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Quickshell.execDetached(["python3", ctlScript, "open-folder"]) }
                            }

                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: refLbl.implicitWidth + 12; radius: 6
                                color: Qt.rgba(1,1,1,0.08)
                                Text { id: refLbl; anchors.centerIn: parent; text: ""; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fg }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sendCmd({ op: "refresh" }) }
                            }

                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: recLbl.implicitWidth + 14; radius: 6
                                color: recordingClip ? Theme.danger : Qt.rgba(1,1,1,0.08)
                                Text {
                                    id: recLbl; anchors.centerIn: parent
                                    text: recordingClip ? "■ Save Clip" : "● Rec Mic"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: recordingClip
                                    color: recordingClip ? "#0d1117" : Theme.danger
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: sendCmd({ op: recordingClip ? "rec_stop" : "rec_start" })
                                }
                            }
                        }

                        // Soundboard Volume (No Limit) + Speed + Overlap/Loop
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text { text: "SB Vol"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                            Slider {
                                Layout.fillWidth: true; from: 0.0; to: 50.0
                                value: Math.min(50.0, cfg.sb_volume)
                                onMoved: setCfg({ sb_volume: Math.round(value * 10) / 10 })
                            }
                            TextField {
                                Layout.preferredWidth: 62; Layout.preferredHeight: 22
                                text: `${Math.round(cfg.sb_volume * 100)}%`
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg
                                horizontalAlignment: Text.AlignRight
                                background: Rectangle { radius: 5; color: Qt.rgba(0,0,0,0.3); border.width: 1; border.color: Theme.glassMutedBorder }
                                onAccepted: {
                                    const v = parseFloat(text.replace("%", ""));
                                    if (!isNaN(v) && v >= 0) setCfg({ sb_volume: v / 100.0 });
                                }
                            }
                            Text { text: "Spd"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                            Slider {
                                Layout.preferredWidth: 70; from: 0.5; to: 2.0; stepSize: 0.05
                                value: cfg.sb_speed
                                onMoved: setCfg({ sb_speed: Math.round(value * 100) / 100 })
                            }
                            Text { text: `${cfg.sb_speed.toFixed(2)}x`; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.primary }

                            Rectangle {
                                Layout.preferredHeight: 22; Layout.preferredWidth: ovLbl.implicitWidth + 10; radius: 5
                                color: cfg.sb_overlap ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.2) : Qt.rgba(1,1,1,0.06)
                                Text { id: ovLbl; anchors.centerIn: parent; text: cfg.sb_overlap ? "Overlap" : "Single"; font.family: Theme.fontFamily; font.pixelSize: 9; color: cfg.sb_overlap ? Theme.primary : Theme.fgMuted }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setCfg({ sb_overlap: !cfg.sb_overlap }) }
                            }
                            Rectangle {
                                Layout.preferredHeight: 22; Layout.preferredWidth: lpLbl.implicitWidth + 10; radius: 5
                                color: cfg.sb_loop ? Theme.secondary : Qt.rgba(1,1,1,0.06)
                                Text { id: lpLbl; anchors.centerIn: parent; text: "Loop"; font.family: Theme.fontFamily; font.pixelSize: 9; color: cfg.sb_loop ? "#0d1117" : Theme.fgMuted }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setCfg({ sb_loop: !cfg.sb_loop }) }
                            }
                        }

                        // TTS Voice Selector
                        Flickable {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            contentWidth: ttsVoiceRow.implicitWidth
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Row {
                                id: ttsVoiceRow
                                spacing: 4
                                Repeater {
                                    model: [
                                        { id: "normal", label: "Normal" },
                                        { id: "screaming", label: "🤬 Screaming" },
                                        { id: "ai_ahh", label: "🤖 AI Ahh" },
                                        { id: "random", label: "🎲 Random" },
                                        { id: "chaos", label: "🌀 Chaos" },
                                        { id: "demon", label: "😈 Demon" },
                                        { id: "xbox_mic", label: "🎮 Xbox Mic" },
                                        { id: "chipmunk", label: "🐿️ Chipmunk" },
                                        { id: "announcer", label: "🎬 Trailer" },
                                        { id: "anxious", label: "😰 Anxious" },
                                        { id: "grandpa", label: "👴 Grandpa" },
                                        { id: "whisper", label: "🤫 Whisper" },
                                        { id: "robot", label: "🦾 Robot" },
                                        { id: "british", label: "🎩 Bri'ish" },
                                        { id: "scottish", label: "🏴 Scottish" },
                                        { id: "croak", label: "🐸 Croak" },
                                        { id: "girl", label: "🌸 Girl" }
                                    ]
                                    delegate: Rectangle {
                                        readonly property bool active: (cfg.tts_voice || "normal") === modelData.id
                                        height: 22; width: tvLbl.implicitWidth + 12; radius: 6
                                        color: active ? Theme.tertiary : Qt.rgba(1, 1, 1, 0.06)
                                        border.width: 1
                                        border.color: active ? Theme.tertiary : Theme.glassMutedBorder
                                        Text {
                                            id: tvLbl
                                            anchors.centerIn: parent
                                            text: modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: active
                                            color: active ? "#0d1117" : Theme.fg
                                        }
                                        MouseArea {
                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onClicked: setCfg({ tts_voice: modelData.id })
                                        }
                                    }
                                }
                            }
                        }

                        // TTS to Mic
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            TextField {
                                id: ttsInput
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                placeholderText: "Type TTS to blast into mic..."
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                                placeholderTextColor: Theme.fgMuted
                                background: Rectangle { radius: 6; color: Qt.rgba(0,0,0,0.28); border.width: 1; border.color: Theme.glassMutedBorder }
                                onAccepted: {
                                    if (text.trim()) {
                                        sendCmd({ op: "speak", text: text.trim(), voice: cfg.tts_voice || "normal" });
                                        text = "";
                                    }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: ttsBtn.implicitWidth + 14; radius: 6
                                color: Theme.tertiary
                                Text { id: ttsBtn; anchors.centerIn: parent; text: "Speak"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (ttsInput.text.trim()) {
                                            sendCmd({ op: "speak", text: ttsInput.text.trim(), voice: cfg.tts_voice || "normal" });
                                            ttsInput.text = "";
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Soundboard Pads Grid
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: Qt.rgba(0, 0, 0, 0.20)
                    border.width: 1
                    border.color: Theme.glassMutedBorder
                    clip: true

                    GridView {
                        id: padGrid
                        anchors.fill: parent
                        anchors.margins: 8
                        cellWidth: Math.max(125, Math.floor(width / Math.max(1, Math.floor(width / 138))))
                        cellHeight: 54
                        model: sfRoot.filteredSounds
                        clip: true

                        delegate: Item {
                            required property var modelData
                            width: padGrid.cellWidth
                            height: padGrid.cellHeight

                            readonly property bool isPlaying: sfRoot.isSoundPlaying(modelData.path)

                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 9
                                color: isPlaying
                                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.28)
                                    : (padMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.05))
                                border.width: isPlaying ? 2 : 1
                                border.color: isPlaying ? Theme.primary : Theme.glassMutedBorder

                                MouseArea {
                                    id: padMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            sendCmd({ op: "stop_sound", path: modelData.path });
                                        } else {
                                            sendCmd({ op: "play", path: modelData.path, name: modelData.name });
                                        }
                                    }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 6
                                    spacing: 4

                                    Text {
                                        Layout.fillWidth: true
                                        text: (isPlaying ? "▶ " : "") + (modelData.name || "Sound")
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: isPlaying
                                        color: isPlaying ? Theme.primary : Theme.fg
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                        wrapMode: Text.WordWrap
                                    }

                                    Rectangle {
                                        visible: padMouse.containsMouse || delMouse.containsMouse
                                        Layout.preferredWidth: 20; Layout.preferredHeight: 20; radius: 5
                                        color: delMouse.containsMouse ? Theme.danger : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.28)
                                        Text {
                                            anchors.centerIn: parent; text: "✕"; font.pixelSize: 9; font.bold: true
                                            color: delMouse.containsMouse ? "#0d1117" : Theme.danger
                                        }
                                        MouseArea {
                                            id: delMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: sendCmd({ op: "delete_sound", path: modelData.path })
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: sfRoot.filteredSounds.length === 0
                        anchors.centerIn: parent
                        text: "No sounds found. Click + Import or drop files in ~/.local/share/soundfcker/sounds"
                        font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fgMuted
                    }
                }
            }
        }
    }

    // In-Dashboard File Manager Overlay
    Rectangle {
        visible: sfRoot.browserOpen
        anchors.fill: parent
        z: 50
        radius: Theme.radiusCard
        color: Qt.rgba(0.05, 0.07, 0.10, 0.94)

        MouseArea { anchors.fill: parent } // block clicks behind

        Rectangle {
            anchors.fill: parent
            anchors.margins: 18
            radius: 12
            color: Theme.bgCard
            border.width: 1
            border.color: Theme.primary

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text { text: "󰉋 Import Audio Files"; font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true; color: Theme.fg }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredHeight: 24; Layout.preferredWidth: impSelLbl.implicitWidth + 16; radius: 6
                        visible: sfRoot.selectedImportPaths.length > 0
                        color: Theme.primary
                        Text { id: impSelLbl; anchors.centerIn: parent; text: `Import (${sfRoot.selectedImportPaths.length})`; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sfRoot.importSelected() }
                    }
                    Rectangle {
                        Layout.preferredHeight: 24; Layout.preferredWidth: clsLbl.implicitWidth + 14; radius: 6
                        color: Qt.rgba(1,1,1,0.08)
                        Text { id: clsLbl; anchors.centerIn: parent; text: "Close"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sfRoot.browserOpen = false }
                    }
                }

                // Quick locations + Up + Current Path
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Repeater {
                        model: [
                            { label: "Up ↑", path: sfRoot.browseParent, enabled: sfRoot.browseParent !== "" },
                            { label: "Home", path: sfRoot.homePath, enabled: true },
                            { label: "Downloads", path: `${sfRoot.homePath}/Downloads`, enabled: true },
                            { label: "Music", path: `${sfRoot.homePath}/Music`, enabled: true },
                            { label: "Desktop", path: `${sfRoot.homePath}/Desktop`, enabled: true }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            Layout.preferredHeight: 22; Layout.preferredWidth: qlLbl.implicitWidth + 12; radius: 5
                            opacity: modelData.enabled ? 1.0 : 0.4
                            color: Qt.rgba(1,1,1,0.07)
                            Text { id: qlLbl; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                            MouseArea {
                                anchors.fill: parent; enabled: modelData.enabled; cursorShape: Qt.PointingHandCursor
                                onClicked: sfRoot.openBrowser(modelData.path)
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 22; radius: 5
                        color: Qt.rgba(0,0,0,0.3)
                        Text {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                            verticalAlignment: Text.AlignVCenter; elide: Text.ElideLeft
                            text: sfRoot.browsePath
                            font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                        }
                    }
                }

                // Directory + Audio File List
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 3
                    model: {
                        const rows = [];
                        for (let i = 0; i < sfRoot.browseDirs.length; i++) {
                            rows.push({ kind: "dir", name: sfRoot.browseDirs[i].name, path: sfRoot.browseDirs[i].path });
                        }
                        for (let i = 0; i < sfRoot.browseFiles.length; i++) {
                            rows.push({ kind: "file", name: sfRoot.browseFiles[i].name, path: sfRoot.browseFiles[i].path });
                        }
                        return rows;
                    }
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isDir: modelData.kind === "dir"
                        readonly property bool selected: !isDir && sfRoot.selectedImportPaths.indexOf(modelData.path) !== -1
                        width: ListView.view.width
                        height: 28
                        radius: 6
                        color: selected
                            ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                            : (rowMouse.containsMouse ? Qt.rgba(1,1,1,0.08) : Qt.rgba(1,1,1,0.03))
                        border.width: selected ? 1 : 0
                        border.color: Theme.primary

                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                            Text {
                                text: isDir ? "󰉋" : (selected ? "☑" : "󰎆")
                                font.family: Theme.fontFamily; font.pixelSize: 12
                                color: isDir ? Theme.secondary : (selected ? Theme.primary : Theme.tertiary)
                            }
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: modelData.name
                                font.family: Theme.fontFamily; font.pixelSize: 10
                                color: Theme.fg
                            }
                            Rectangle {
                                visible: !isDir
                                Layout.preferredHeight: 20; Layout.preferredWidth: addOneLbl.implicitWidth + 10; radius: 4
                                color: Theme.tertiary
                                Text { id: addOneLbl; anchors.centerIn: parent; text: "+ Add"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: "#0d1117" }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Quickshell.execDetached(["python3", sfRoot.ctlScript, "import-paths", JSON.stringify([modelData.path])]);
                                        sfRoot.browserOpen = false;
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            anchors.rightMargin: isDir ? 0 : 54
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (isDir) sfRoot.openBrowser(modelData.path);
                                else sfRoot.toggleSelectImport(modelData.path);
                            }
                        }
                    }

                    Text {
                        visible: parent.count === 0
                        anchors.centerIn: parent
                        text: "No subfolders or audio files here"
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                    }
                }
            }
        }
    }
}
