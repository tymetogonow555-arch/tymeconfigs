import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: vmsRoot

    signal controlLockChanged(bool locked)

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: controlling ? Theme.danger : Theme.glassMutedBorder
    clip: true

    readonly property string vmScript: `${Theme.scriptsDir}/vm-manager.py`
    readonly property string consoleBridgeScript: `${Theme.scriptsDir}/vm-console-bridge.py`

    property var vmList: []
    property var isoList: []
    property string selectedId: ""
    property bool showCreateQemu: false
    property bool showCopyArchModal: false
    property bool showSecretHyprModal: false
    property bool busy: false
    property string errorMsg: ""
    property string confirmDeleteId: ""

    // Operation ETA & progress tracking
    property bool opActive: false
    property bool opDoneHold: false
    property string opLabel: ""
    property real opProgress: 0.0
    property int opEtaSec: 0
    property double opStartMs: 0
    property double opEstMs: 2000

    function formatEta(sec) {
        if (sec <= 0) return "0s";
        if (sec < 60) return sec + "s";
        const m = Math.floor(sec / 60);
        const s = sec % 60;
        return m + "m " + s + "s";
    }

    function startOpEta(cmd) {
        opDoneTimer.stop();
        opDoneHold = false;
        opActive = true;
        const labels = {
            "create-qemu": "Creating QEMU VM",
            "create-secret-hypr": "Provisioning Secret Hyprland VM",
            "copy-arch": "Starting Arch PC Clone",
            "clone-reflink": "Cloning VM (CoW)",
            "start": "Booting VM",
            "stop": "Stopping VM",
            "poweroff": "Powering off VM",
            "delete": "Deleting VM",
            "attach-iso": "Attaching ISO",
            "eject-iso": "Ejecting ISO"
        };
        const ests = {
            "create-qemu": 1800,
            "create-secret-hypr": 2500,
            "copy-arch": 2500,
            "clone-reflink": 2200,
            "start": 1600,
            "stop": 1500,
            "delete": 1000
        };
        opLabel = labels[cmd] || ("Running " + cmd);
        opEstMs = ests[cmd] || 1500;
        opStartMs = Date.now();
        opProgress = 0.08;
        opEtaSec = Math.max(1, Math.ceil(opEstMs / 1000));
        opEtaTimer.start();
    }

    function finishOpEta(ok) {
        opEtaTimer.stop();
        opActive = false;
        opProgress = ok ? 1.0 : 0.0;
        opEtaSec = 0;
        if (ok) {
            opDoneHold = true;
            opDoneTimer.restart();
        } else {
            opDoneHold = false;
            opLabel = "";
        }
    }

    // Inline VM Console + Locked Control State
    property bool controlling: false
    property string phraseBuf: ""
    property var heldQCodes: ({})
    property int frameW: 0
    property int frameH: 0
    property string frameSource: ""
    property string activeConsoleId: ""

    // Create ISO VM form state
    property int formRamMb: 4096
    property int formCpus: 4
    property int formDiskGb: 40
    property bool formUefi: true

    function selectedVm() {
        for (const v of vmList) {
            if (v.id === selectedId) return v;
        }
        return vmList.length > 0 ? vmList[0] : null;
    }

    function anyCloning() {
        for (const v of vmList) {
            if (v.status === "cloning") return true;
        }
        return false;
    }

    function statusColor(st) {
        if (st === "running") return Theme.success;
        if (st === "paused") return Theme.warning;
        if (st === "cloning") return Theme.tertiary;
        if (st === "clone_failed") return Theme.danger;
        return Theme.fgMuted;
    }

    function enterControlMode() {
        const cur = selectedVm();
        if (!cur || cur.status !== "running") return;
        phraseBuf = "";
        heldQCodes = ({});
        controlling = true;
        controlLockChanged(true);
        Quickshell.execDetached([
            "hyprctl", "eval",
            "hl.define_submap(\"vm_grab\", function() hl.bind(\"CTRL + ALT + SHIFT + F12\", hl.dsp.submap(\"reset\")) end); hl.dispatch(hl.dsp.submap(\"vm_grab\"))"
        ]);
        if (consoleBridge.running) {
            consoleBridge.write(JSON.stringify({ type: "rate", fps: 25 }) + "\n");
        }
        vmScreenFocus.forceActiveFocus();
    }

    function exitControlMode() {
        if (!controlling) return;
        // Release any held keys inside VM so modifiers never stick
        if (consoleBridge.running) {
            for (const qc of Object.keys(heldQCodes)) {
                consoleBridge.write(JSON.stringify({ type: "key", qcode: qc, down: false }) + "\n");
            }
            consoleBridge.write(JSON.stringify({ type: "rate", fps: 8 }) + "\n");
        }
        heldQCodes = ({});
        phraseBuf = "";
        controlling = false;
        controlLockChanged(false);
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.submap(\"reset\"))"]);
    }

    function syncConsoleBridge() {
        const cur = selectedVm();
        const shouldRun = vmsRoot.visible && cur && (cur.status === "running" || cur.status === "paused") && cur.qmpSock && !vmsRoot.showCreateQemu && !vmsRoot.showCopyArchModal && !vmsRoot.showSecretHyprModal;
        if (!shouldRun) {
            if (controlling) exitControlMode();
            if (consoleBridge.running) consoleBridge.running = false;
            activeConsoleId = "";
            frameSource = "";
            frameW = 0;
            frameH = 0;
            return;
        }
        if (activeConsoleId !== cur.id || !consoleBridge.running) {
            if (consoleBridge.running) consoleBridge.running = false;
            activeConsoleId = cur.id;
            frameSource = "";
            consoleBridge.command = ["python3", consoleBridgeScript, cur.qmpSock, cur.id];
            consoleBridge.running = true;
        }
    }

    function qtKeyToQCode(event) {
        const k = event.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(97 + (k - Qt.Key_A));
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(48 + (k - Qt.Key_0));
        if (k >= Qt.Key_F1 && k <= Qt.Key_F12) return "f" + (k - Qt.Key_F1 + 1);
        switch (k) {
            case Qt.Key_Space: return "spc";
            case Qt.Key_Return:
            case Qt.Key_Enter: return "ret";
            case Qt.Key_Escape: return "esc";
            case Qt.Key_Tab:
            case Qt.Key_Backtab: return "tab";
            case Qt.Key_Backspace: return "backspace";
            case Qt.Key_Delete: return "delete";
            case Qt.Key_Insert: return "insert";
            case Qt.Key_Home: return "home";
            case Qt.Key_End: return "end";
            case Qt.Key_PageUp: return "pgup";
            case Qt.Key_PageDown: return "pgdn";
            case Qt.Key_Up: return "up";
            case Qt.Key_Down: return "down";
            case Qt.Key_Left: return "left";
            case Qt.Key_Right: return "right";
            case Qt.Key_Shift: return "shift";
            case Qt.Key_Control: return "ctrl";
            case Qt.Key_Alt: return "alt";
            case Qt.Key_AltGr: return "alt_r";
            case Qt.Key_Meta:
            case Qt.Key_Super_L: return "meta_l";
            case Qt.Key_Super_R: return "meta_r";
            case Qt.Key_CapsLock: return "caps_lock";
            case Qt.Key_Minus:
            case Qt.Key_Underscore: return "minus";
            case Qt.Key_Equal:
            case Qt.Key_Plus: return "equal";
            case Qt.Key_BracketLeft:
            case Qt.Key_BraceLeft: return "bracket_left";
            case Qt.Key_BracketRight:
            case Qt.Key_BraceRight: return "bracket_right";
            case Qt.Key_Backslash:
            case Qt.Key_Bar: return "backslash";
            case Qt.Key_Semicolon:
            case Qt.Key_Colon: return "semicolon";
            case Qt.Key_Apostrophe:
            case Qt.Key_QuoteDbl: return "apostrophe";
            case Qt.Key_QuoteLeft:
            case Qt.Key_AsciiTilde: return "grave_accent";
            case Qt.Key_Comma:
            case Qt.Key_Less: return "comma";
            case Qt.Key_Period:
            case Qt.Key_Greater: return "dot";
            case Qt.Key_Slash:
            case Qt.Key_Question: return "slash";
        }
        return "";
    }

    function sendBridgeMouse(evObj) {
        if (!controlling || !consoleBridge.running) return;
        consoleBridge.write(JSON.stringify(evObj) + "\n");
    }

    function mapMouseCoords(mx, my) {
        const pw = Math.max(1, vmScreenImg.paintedWidth || vmScreenBox.width);
        const ph = Math.max(1, vmScreenImg.paintedHeight || vmScreenBox.height);
        const rx = (vmScreenImg.width - pw) * 0.5;
        const ry = (vmScreenImg.height - ph) * 0.5;
        const nx = Math.max(0, Math.min(32767, Math.round(((mx - rx) / pw) * 32767)));
        const ny = Math.max(0, Math.min(32767, Math.round(((my - ry) / ph) * 32767)));
        return { x: nx, y: ny };
    }

    Process {
        id: consoleBridge
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const raw = line.trim();
                if (!raw) return;
                try {
                    const msg = JSON.parse(raw);
                    if (msg.path) {
                        vmsRoot.frameW = msg.w || 0;
                        vmsRoot.frameH = msg.h || 0;
                        vmsRoot.frameSource = "file://" + msg.path;
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: opEtaTimer
        interval: 100
        repeat: true
        onTriggered: {
            const elapsed = Date.now() - vmsRoot.opStartMs;
            if (elapsed < vmsRoot.opEstMs) {
                vmsRoot.opProgress = Math.max(0.08, Math.min(0.95, elapsed / vmsRoot.opEstMs));
                vmsRoot.opEtaSec = Math.max(1, Math.ceil((vmsRoot.opEstMs - elapsed) / 1000));
            } else {
                const over = (elapsed - vmsRoot.opEstMs) / 1000.0;
                vmsRoot.opProgress = Math.min(0.98, 0.95 + 0.03 * (1 - Math.exp(-over / 4.0)));
                vmsRoot.opEtaSec = 1;
            }
        }
    }

    Timer {
        id: opDoneTimer
        interval: 2200
        repeat: false
        onTriggered: {
            vmsRoot.opDoneHold = false;
            vmsRoot.opLabel = "";
            vmsRoot.opProgress = 0.0;
        }
    }

    Process {
        id: listProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const res = JSON.parse((text || "").trim());
                    if (!res.ok) return;
                    if (res.vms) {
                        vmsRoot.vmList = res.vms;
                        if (res.isos) vmsRoot.isoList = res.isos;
                        if (!vmsRoot.selectedId && res.vms.length > 0) {
                            vmsRoot.selectedId = res.vms[0].id;
                        }
                        vmsRoot.syncConsoleBridge();
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: vmProc
        stdinEnabled: true
        property string lastErr: ""
        property string pendingStdin: ""
        onRunningChanged: {
            if (running && pendingStdin !== "") {
                write(pendingStdin);
                pendingStdin = "";
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                vmProc.lastErr = (text || "").trim();
            }
        }
        stdout: StdioCollector {
            onStreamFinished: {
                vmsRoot.busy = false;
                try {
                    const raw = (text || "").trim();
                    if (!raw) {
                        vmsRoot.errorMsg = vmProc.lastErr || "Empty response from vm-manager.py";
                        vmsRoot.finishOpEta(false);
                        return;
                    }
                    const res = JSON.parse(raw);
                    if (!res.ok) {
                        vmsRoot.errorMsg = res.error || vmProc.lastErr || "VM command failed";
                        vmsRoot.finishOpEta(false);
                        return;
                    }
                    vmsRoot.errorMsg = "";
                    vmsRoot.finishOpEta(true);
                    if (res.vms) {
                        vmsRoot.vmList = res.vms;
                        if (res.isos) vmsRoot.isoList = res.isos;
                        if (!vmsRoot.selectedId && res.vms.length > 0) {
                            vmsRoot.selectedId = res.vms[0].id;
                        }
                        vmsRoot.syncConsoleBridge();
                    } else {
                        if (res.vm && res.vm.id) {
                            vmsRoot.selectedId = res.vm.id;
                        }
                        vmsRoot.refreshList();
                    }
                } catch (e) {
                    vmsRoot.errorMsg = "Parse error: " + String(e) + (vmProc.lastErr ? (" (" + vmProc.lastErr + ")") : "");
                    vmsRoot.finishOpEta(false);
                }
                vmProc.lastErr = "";
            }
        }
    }

    function runVmCmd(cmd, payloadObj, useStdin) {
        if (controlling || vmProc.running) return;
        errorMsg = "";
        busy = true;
        vmProc.lastErr = "";
        startOpEta(cmd);
        const args = ["python3", vmScript, cmd];
        if (payloadObj !== undefined) {
            if (useStdin) {
                args.push("-");
                vmProc.pendingStdin = JSON.stringify(payloadObj) + "\n";
            } else {
                vmProc.pendingStdin = "";
                args.push(JSON.stringify(payloadObj));
            }
        } else {
            vmProc.pendingStdin = "";
        }
        vmProc.command = args;
        vmProc.running = true;
    }

    function refreshList() {
        if (listProc.running) return;
        listProc.command = ["python3", vmScript, "list"];
        listProc.running = true;
    }

    Timer {
        interval: vmsRoot.controlling ? 4000 : (vmsRoot.anyCloning() ? 1200 : 2500)
        repeat: true
        running: vmsRoot.visible
        onTriggered: vmsRoot.refreshList()
    }

    onVisibleChanged: {
        if (visible) refreshList();
        else {
            if (controlling) exitControlMode();
            syncConsoleBridge();
        }
    }

    onSelectedIdChanged: syncConsoleBridge()
    onShowCreateQemuChanged: syncConsoleBridge()
    onShowCopyArchModalChanged: syncConsoleBridge()
    onShowSecretHyprModalChanged: syncConsoleBridge()

    Component.onCompleted: refreshList()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: vmsRoot.controlling ? 6 : 12
        spacing: 8

        // TOP ACTION BAR (disabled / hidden while Controlling VM)
        RowLayout {
            visible: !vmsRoot.controlling
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "󰍹  VMs (Secret Hyprland VM & ISO Runner)"
                font.family: Theme.fontFamily; font.pixelSize: 13; font.bold: true; color: Theme.fg
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredHeight: 28; Layout.preferredWidth: shLbl.implicitWidth + 16; radius: 7
                color: vmsRoot.showSecretHyprModal ? Theme.primary : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                border.width: 1; border.color: Theme.primary
                Text { id: shLbl; anchors.centerIn: parent; text: "+ Secret Hyprland VM"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: vmsRoot.showSecretHyprModal ? "#0d1117" : Theme.primary }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        vmsRoot.showCreateQemu = false;
                        vmsRoot.showCopyArchModal = false;
                        vmsRoot.showSecretHyprModal = !vmsRoot.showSecretHyprModal;
                        if (vmsRoot.showSecretHyprModal) shPassIn.forceActiveFocus();
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 28; Layout.preferredWidth: isoLbl.implicitWidth + 16; radius: 7
                color: vmsRoot.showCreateQemu ? Theme.tertiary : Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.20)
                border.width: 1; border.color: Theme.tertiary
                Text { id: isoLbl; anchors.centerIn: parent; text: "+ New ISO VM"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: vmsRoot.showCreateQemu ? "#0d1117" : Theme.tertiary }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        vmsRoot.showCopyArchModal = false;
                        vmsRoot.showSecretHyprModal = false;
                        vmsRoot.showCreateQemu = !vmsRoot.showCreateQemu;
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 28; Layout.preferredWidth: cpLbl.implicitWidth + 16; radius: 7
                color: vmsRoot.showCopyArchModal ? Theme.success : Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.20)
                border.width: 1; border.color: Theme.success
                Text { id: cpLbl; anchors.centerIn: parent; text: "󰆏 Copy Arch Config (Full PC)"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: vmsRoot.showCopyArchModal ? "#0d1117" : Theme.success }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        vmsRoot.showCreateQemu = false;
                        vmsRoot.showSecretHyprModal = false;
                        vmsRoot.showCopyArchModal = !vmsRoot.showCopyArchModal;
                        if (vmsRoot.showCopyArchModal) clonePassIn.forceActiveFocus();
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 28; Layout.preferredWidth: etaPill.implicitWidth + 14; radius: 7
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1; border.color: vmsRoot.opActive ? Theme.primary : Theme.glassMutedBorder
                Text {
                    id: etaPill
                    anchors.centerIn: parent
                    text: {
                        const cur = vmsRoot.selectedVm();
                        if (cur && cur.status === "cloning")
                            return "ETA " + (cur.etaText || "...");
                        if (cur && cur.status === "clone_failed")
                            return "Build Failed";
                        if (vmsRoot.opActive)
                            return "ETA " + vmsRoot.formatEta(vmsRoot.opEtaSec);
                        if (vmsRoot.opDoneHold)
                            return "ETA 0s • Done";
                        return "ETA: Ready";
                    }
                    font.family: Theme.fontFamily; font.pixelSize: 9
                    color: {
                        const cur = vmsRoot.selectedVm();
                        if (cur && cur.status === "clone_failed") return Theme.danger;
                        if (vmsRoot.opActive) return Theme.primary;
                        if (vmsRoot.opDoneHold) return Theme.success;
                        return Theme.fgMuted;
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 28; Layout.preferredWidth: 58; radius: 7
                color: Qt.rgba(1, 1, 1, 0.08)
                Text { anchors.centerIn: parent; text: vmsRoot.busy ? "..." : "Refresh"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.refreshList() }
            }
        }

        // ERROR BANNER
        Rectangle {
            visible: !vmsRoot.controlling && vmsRoot.errorMsg !== ""
            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 7; clip: true
            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.20)
            border.width: 1; border.color: Theme.danger
            Text {
                anchors.fill: parent; anchors.margins: 6; verticalAlignment: Text.AlignVCenter
                text: vmsRoot.errorMsg; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.danger; elide: Text.ElideRight
            }
        }

        // OPERATION ETA BANNER
        Rectangle {
            visible: !vmsRoot.controlling && (vmsRoot.opActive || vmsRoot.opDoneHold)
            Layout.fillWidth: true; Layout.preferredHeight: 38; radius: 8; clip: true
            color: Qt.rgba(1, 1, 1, 0.05)
            border.width: 1; border.color: vmsRoot.opDoneHold ? Theme.success : Theme.primary

            ColumnLayout {
                anchors.fill: parent; anchors.margins: 7; spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: vmsRoot.opLabel
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fg
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }
                    Text {
                        text: Math.round(vmsRoot.opProgress * 100) + "% • ETA " + vmsRoot.formatEta(vmsRoot.opEtaSec)
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                        color: vmsRoot.opDoneHold ? Theme.success : Theme.primary
                    }
                }
                Rectangle {
                    Layout.fillWidth: true; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, 0.1)
                    Rectangle {
                        width: parent.width * vmsRoot.opProgress
                        height: parent.height; radius: 2
                        color: vmsRoot.opDoneHold ? Theme.success : Theme.primary
                        Behavior on width { NumberAnimation { duration: 90 } }
                    }
                }
            }
        }

        // MAIN SPLIT
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // LEFT PANE: VM LIST (hidden while Controlling VM so screen expands full width!)
            Rectangle {
                visible: !vmsRoot.controlling
                Layout.preferredWidth: 280
                Layout.minimumWidth: 240
                Layout.fillHeight: true
                clip: true
                radius: 10
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1; border.color: Theme.glassMutedBorder

                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 8; spacing: 6

                    Text { text: `VM INSTANCES (${vmsRoot.vmList.length})`; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fgMuted }

                    Text {
                        visible: vmsRoot.vmList.length === 0
                        Layout.fillWidth: true; Layout.fillHeight: true
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        wrapMode: Text.WordWrap
                        text: "No VMs yet.\nClick '+ Secret Hyprland VM', '+ New ISO VM', or 'Copy Arch Config'."
                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                    }

                    ListView {
                        id: vmListView
                        visible: vmsRoot.vmList.length > 0
                        Layout.fillWidth: true; Layout.fillHeight: true
                        spacing: 5
                        clip: true
                        model: vmsRoot.vmList

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: {
                                const cur = vmsRoot.selectedVm();
                                return cur ? cur.id === modelData.id : false;
                            }
                            width: vmListView.width
                            height: 52
                            clip: true
                            radius: 8
                            color: active ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16) : (vh.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04))
                            border.width: 1; border.color: active ? Theme.primary : Theme.glassMutedBorder

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 8; spacing: 8

                                Text {
                                    text: modelData.type === "secret-hypr" ? "󰖲" : (modelData.type === "arch-clone" ? "󱇛" : "󰍹")
                                    font.family: Theme.fontFamily; font.pixelSize: 16
                                    color: active ? Theme.primary : Theme.tertiary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true; Layout.minimumWidth: 0; spacing: 2
                                    Text {
                                        Layout.fillWidth: true; Layout.minimumWidth: 0
                                        text: modelData.name
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                        color: active ? Theme.primary : Theme.fg
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true; Layout.minimumWidth: 0
                                        text: modelData.status === "cloning"
                                            ? `${modelData.progressPct || 0}% • ETA ${modelData.etaText || "..."}`
                                            : `${modelData.cpus}c • ${(modelData.ramMb / 1024).toFixed(1)}G${modelData.isoPath ? " • ISO" : ""}`
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: modelData.status === "cloning" ? Theme.tertiary : Theme.fgMuted
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    Layout.preferredHeight: 18; Layout.preferredWidth: stL.implicitWidth + 10; radius: 5
                                    color: Qt.rgba(vmsRoot.statusColor(modelData.status).r, vmsRoot.statusColor(modelData.status).g, vmsRoot.statusColor(modelData.status).b, 0.20)
                                    Text {
                                        id: stL; anchors.centerIn: parent
                                        text: String(modelData.status || "stopped").toUpperCase()
                                        font.family: Theme.fontFamily; font.pixelSize: 8; font.bold: true
                                        color: vmsRoot.statusColor(modelData.status)
                                    }
                                }
                            }

                            MouseArea {
                                id: vh; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    vmsRoot.showCreateQemu = false;
                                    vmsRoot.showCopyArchModal = false;
                                    vmsRoot.showSecretHyprModal = false;
                                    vmsRoot.confirmDeleteId = "";
                                    vmsRoot.selectedId = modelData.id;
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT PANE: FORMS / CONTROLS + INLINE VM CONSOLE
            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.fillHeight: true
                clip: true
                radius: 10
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1; border.color: vmsRoot.controlling ? Theme.danger : Theme.glassMutedBorder

                // FORM 1: CREATE NEW ISO VM
                ColumnLayout {
                    visible: !vmsRoot.controlling && vmsRoot.showCreateQemu
                    anchors.fill: parent; anchors.margins: 12; spacing: 8

                    Text { text: "Create New QEMU/KVM VM (Boot ISOs & OS Images)"; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.tertiary }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: "Name:"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 6
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: vmNameIn.activeFocus ? Theme.primary : Theme.glassMutedBorder
                            TextInput {
                                id: vmNameIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; selectByMouse: true; clip: true
                                text: "Arch / ISO VM"
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: "ISO Path:"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 6
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: vmIsoIn.activeFocus ? Theme.primary : Theme.glassMutedBorder
                            TextInput {
                                id: vmIsoIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg; selectByMouse: true; clip: true
                                Text { visible: !vmIsoIn.text && !vmIsoIn.activeFocus; anchors.verticalCenter: parent.verticalCenter; text: "/home/tyme/archlinux-2026.12.01-x86_64.iso"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                            }
                        }
                    }

                    Flow {
                        visible: vmsRoot.isoList.length > 0
                        Layout.fillWidth: true; spacing: 5
                        Repeater {
                            model: vmsRoot.isoList
                            delegate: Rectangle {
                                required property var modelData
                                width: isL.implicitWidth + 12; height: 22; radius: 5
                                color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.16)
                                Text { id: isL; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.tertiary }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmIsoIn.text = modelData.path }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 6
                        Text { text: "RAM:"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        Repeater {
                            model: [2048, 4096, 8192, 16384]
                            delegate: Rectangle {
                                required property int modelData
                                Layout.preferredHeight: 24; Layout.preferredWidth: 48; radius: 6
                                color: vmsRoot.formRamMb === modelData ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                Text { anchors.centerIn: parent; text: `${modelData / 1024}G`; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: vmsRoot.formRamMb === modelData; color: vmsRoot.formRamMb === modelData ? "#0d1117" : Theme.fg }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.formRamMb = modelData }
                            }
                        }
                        Text { text: "CPU:"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        Repeater {
                            model: [2, 4, 6, 8]
                            delegate: Rectangle {
                                required property int modelData
                                Layout.preferredHeight: 24; Layout.preferredWidth: 32; radius: 6
                                color: vmsRoot.formCpus === modelData ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                Text { anchors.centerIn: parent; text: `${modelData}c`; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: vmsRoot.formCpus === modelData; color: vmsRoot.formCpus === modelData ? "#0d1117" : Theme.fg }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.formCpus = modelData }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 6
                        Text { text: "Disk:"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        Repeater {
                            model: [0, 20, 40, 80, 120]
                            delegate: Rectangle {
                                required property int modelData
                                Layout.preferredHeight: 24; Layout.preferredWidth: 46; radius: 6
                                color: vmsRoot.formDiskGb === modelData ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                Text { anchors.centerIn: parent; text: modelData === 0 ? "Live" : `${modelData}G`; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: vmsRoot.formDiskGb === modelData; color: vmsRoot.formDiskGb === modelData ? "#0d1117" : Theme.fg }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.formDiskGb = modelData }
                            }
                        }
                        Rectangle {
                            Layout.preferredHeight: 24; Layout.preferredWidth: 74; radius: 6
                            color: vmsRoot.formUefi ? Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.22) : Qt.rgba(1, 1, 1, 0.06)
                            Text { anchors.centerIn: parent; text: vmsRoot.formUefi ? "UEFI: On" : "BIOS"; font.family: Theme.fontFamily; font.pixelSize: 9; color: vmsRoot.formUefi ? Theme.success : Theme.fgMuted }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.formUefi = !vmsRoot.formUefi }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 32; radius: 8
                            color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Create & Boot ISO"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    vmsRoot.showCreateQemu = false;
                                    vmsRoot.runVmCmd("create-qemu", {
                                        name: vmNameIn.text,
                                        isoPath: vmIsoIn.text,
                                        ramMb: vmsRoot.formRamMb,
                                        cpus: vmsRoot.formCpus,
                                        diskGb: vmsRoot.formDiskGb,
                                        uefi: vmsRoot.formUefi,
                                        bootNow: true
                                    });
                                }
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 110; Layout.preferredHeight: 32; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Create Only"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    vmsRoot.showCreateQemu = false;
                                    vmsRoot.runVmCmd("create-qemu", {
                                        name: vmNameIn.text,
                                        isoPath: vmIsoIn.text,
                                        ramMb: vmsRoot.formRamMb,
                                        cpus: vmsRoot.formCpus,
                                        diskGb: vmsRoot.formDiskGb,
                                        uefi: vmsRoot.formUefi,
                                        bootNow: false
                                    });
                                }
                            }
                        }
                    }
                }

                // FORM 2: COPY ARCH CONFIG (FULL PC CLONE)
                ColumnLayout {
                    visible: !vmsRoot.controlling && vmsRoot.showCopyArchModal
                    anchors.fill: parent; anchors.margins: 12; spacing: 10

                    Text { text: "Copy Arch Config -> Full Bootable PC Clone"; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.success }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: "Creates a new UEFI QEMU/KVM VM instance and clones your Arch system via BTRFS snapshots/copy + virtio initramfs so it boots directly into your installed desktop."
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: "Instance Name:"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 6; clip: true
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: cloneNameIn.activeFocus ? Theme.success : Theme.glassMutedBorder
                            TextInput {
                                id: cloneNameIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; selectByMouse: true; clip: true
                                text: "Arch PC Clone"
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: "Sudo Password:"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 6; clip: true
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: clonePassIn.activeFocus ? Theme.success : Theme.glassMutedBorder
                            TextInput {
                                id: clonePassIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; selectByMouse: true; clip: true
                                echoMode: TextInput.Password
                                onAccepted: startCloneBtn.trigger()
                                Text { visible: !clonePassIn.text; anchors.verticalCenter: parent.verticalCenter; text: "Enter sudo password (stays in dashboard)"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            id: startCloneBtn
                            function trigger() {
                                const pw = clonePassIn.text;
                                clonePassIn.text = "";
                                vmsRoot.showCopyArchModal = false;
                                vmsRoot.runVmCmd("copy-arch", { name: cloneNameIn.text, ramMb: 6144, cpus: 4, sudoPass: pw }, true);
                            }
                            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 8
                            color: Theme.success
                            Text { anchors.centerIn: parent; text: "Start Full PC Clone"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: startCloneBtn.trigger()
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 90; Layout.preferredHeight: 34; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { clonePassIn.text = ""; vmsRoot.showCopyArchModal = false; } }
                        }
                    }
                }

                // FORM 3: SECRET HYPRLAND VM
                ColumnLayout {
                    visible: !vmsRoot.controlling && vmsRoot.showSecretHyprModal
                    anchors.fill: parent; anchors.margins: 12; spacing: 10

                    Text { text: "Build Secret Hyprland VM (Isolated Desktop)"; font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.primary }
                    Text {
                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                        text: "Builds a bootable UEFI QEMU/KVM VM with your Arch OS + clean Hyprland/tymeconfig-v2 desktop. Subsequent VMs clone instantly via CoW without needing a password."
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                    }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Text { text: "Sudo Password:"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 28; radius: 6; clip: true
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: shPassIn.activeFocus ? Theme.primary : Theme.glassMutedBorder
                            TextInput {
                                id: shPassIn; anchors.fill: parent; anchors.margins: 6; verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; selectByMouse: true; clip: true
                                echoMode: TextInput.Password
                                onAccepted: startShBtn.trigger()
                                Text { visible: !shPassIn.text; anchors.verticalCenter: parent.verticalCenter; text: "Enter sudo password (optional if base VM exists)"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        Layout.fillWidth: true; spacing: 8
                        Rectangle {
                            id: startShBtn
                            function trigger() {
                                const pw = shPassIn.text;
                                shPassIn.text = "";
                                vmsRoot.showSecretHyprModal = false;
                                vmsRoot.runVmCmd("create-secret-hypr", { ramMb: 4096, cpus: 4, bootNow: true, sudoPass: pw }, true);
                            }
                            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: 8
                            color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Build & Boot Secret Hyprland VM"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117" }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: startShBtn.trigger()
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 90; Layout.preferredHeight: 34; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { shPassIn.text = ""; vmsRoot.showSecretHyprModal = false; } }
                        }
                    }
                }

                // SELECTED VM CONTROL DECK + INLINE CONSOLE
                ColumnLayout {
                    id: inspectorCol
                    readonly property var cur: vmsRoot.selectedVm()
                    visible: !vmsRoot.showCreateQemu && !vmsRoot.showCopyArchModal && !vmsRoot.showSecretHyprModal
                    anchors.fill: parent; anchors.margins: vmsRoot.controlling ? 6 : 10; spacing: 6

                    Text {
                        visible: !inspectorCol.cur
                        Layout.fillWidth: true; Layout.fillHeight: true
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        text: "Select a VM instance on the left."
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                    }

                    // VM Toolbar (hidden while Controlling VM — only exit phrase works!)
                    RowLayout {
                        visible: !vmsRoot.controlling && Boolean(inspectorCol.cur)
                        Layout.fillWidth: true; spacing: 5

                        Text {
                            Layout.fillWidth: true; Layout.minimumWidth: 0
                            text: inspectorCol.cur ? inspectorCol.cur.name : ""
                            font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.primary
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            visible: inspectorCol.cur && inspectorCol.cur.status === "stopped"
                            Layout.preferredWidth: 68; Layout.preferredHeight: 26; radius: 6
                            color: Theme.primary
                            Text { anchors.centerIn: parent; text: "Start"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: "#0d1117" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("start", { id: inspectorCol.cur.id }) }
                        }
                        Rectangle {
                            visible: inspectorCol.cur && inspectorCol.cur.status === "running"
                            Layout.preferredWidth: 96; Layout.preferredHeight: 26; radius: 6
                            color: Theme.success
                            Text { anchors.centerIn: parent; text: "Control VM"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: "#0d1117" }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.enterControlMode() }
                        }
                        Rectangle {
                            visible: inspectorCol.cur && (inspectorCol.cur.status === "running" || inspectorCol.cur.status === "paused")
                            Layout.preferredWidth: 58; Layout.preferredHeight: 26; radius: 6
                            color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.20)
                            Text { anchors.centerIn: parent; text: (inspectorCol.cur && inspectorCol.cur.status === "paused") ? "Resume" : "Pause"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.warning }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: vmsRoot.runVmCmd(inspectorCol.cur.status === "paused" ? "resume" : "pause", { id: inspectorCol.cur.id })
                            }
                        }
                        Rectangle {
                            visible: inspectorCol.cur && (inspectorCol.cur.status === "running" || inspectorCol.cur.status === "paused")
                            Layout.preferredWidth: 54; Layout.preferredHeight: 26; radius: 6
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Reboot"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("reboot", { id: inspectorCol.cur.id }) }
                        }
                        Rectangle {
                            visible: inspectorCol.cur && (inspectorCol.cur.status === "running" || inspectorCol.cur.status === "paused")
                            Layout.preferredWidth: 46; Layout.preferredHeight: 26; radius: 6
                            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22)
                            Text { anchors.centerIn: parent; text: "Stop"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.danger }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("stop", { id: inspectorCol.cur.id }) }
                        }
                        Rectangle {
                            visible: inspectorCol.cur && inspectorCol.cur.status === "stopped"
                            Layout.preferredWidth: 74; Layout.preferredHeight: 26; radius: 6
                            color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.18)
                            Text { anchors.centerIn: parent; text: "Clone CoW"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.tertiary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("clone-reflink", { id: inspectorCol.cur.id }) }
                        }
                        Rectangle {
                            Layout.preferredWidth: 56; Layout.preferredHeight: 26; radius: 6
                            color: vmsRoot.confirmDeleteId === (inspectorCol.cur ? inspectorCol.cur.id : "") ? Theme.danger : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                anchors.centerIn: parent
                                text: vmsRoot.confirmDeleteId === (inspectorCol.cur ? inspectorCol.cur.id : "") ? "Sure?" : "Delete"
                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                color: vmsRoot.confirmDeleteId === (inspectorCol.cur ? inspectorCol.cur.id : "") ? "#0d1117" : Theme.fgMuted
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (vmsRoot.confirmDeleteId === inspectorCol.cur.id) {
                                        vmsRoot.confirmDeleteId = "";
                                        vmsRoot.runVmCmd("delete", { id: inspectorCol.cur.id });
                                    } else {
                                        vmsRoot.confirmDeleteId = inspectorCol.cur.id;
                                    }
                                }
                            }
                        }
                    }

                    // INLINE VM DISPLAY + DIRECT INPUT CAPTURE
                    Rectangle {
                        id: vmScreenBox
                        visible: Boolean(inspectorCol.cur) && (inspectorCol.cur.status === "running" || inspectorCol.cur.status === "paused")
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: "#05070b"
                        border.width: vmsRoot.controlling ? 2 : 1
                        border.color: vmsRoot.controlling ? Theme.danger : Theme.glassMutedBorder
                        clip: true

                        Item {
                            id: vmScreenFocus
                            anchors.fill: parent
                            focus: vmsRoot.controlling

                            Keys.onPressed: event => {
                                if (!vmsRoot.controlling) return;
                                event.accepted = true;
                                const qc = vmsRoot.qtKeyToQCode(event);
                                if (!event.isAutoRepeat) {
                                    const noCtrlAltMeta = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier));
                                    if (noCtrlAltMeta && event.key >= Qt.Key_A && event.key <= Qt.Key_Z) {
                                        const ch = String.fromCharCode(97 + (event.key - Qt.Key_A));
                                        vmsRoot.phraseBuf = (vmsRoot.phraseBuf + ch).slice(-9);
                                        if (vmsRoot.phraseBuf === "tymeclose") {
                                            vmsRoot.exitControlMode();
                                            return;
                                        }
                                    } else if (event.key !== Qt.Key_Shift) {
                                        vmsRoot.phraseBuf = "";
                                    }
                                    if (qc) {
                                        const nextHeld = Object.assign({}, vmsRoot.heldQCodes);
                                        nextHeld[qc] = true;
                                        vmsRoot.heldQCodes = nextHeld;
                                    }
                                }
                                if (qc && consoleBridge.running) {
                                    consoleBridge.write(JSON.stringify({ type: "key", qcode: qc, down: true }) + "\n");
                                }
                            }

                            Keys.onReleased: event => {
                                if (!vmsRoot.controlling) return;
                                event.accepted = true;
                                if (event.isAutoRepeat) return;
                                const qc = vmsRoot.qtKeyToQCode(event);
                                if (qc) {
                                    const nextHeld = Object.assign({}, vmsRoot.heldQCodes);
                                    delete nextHeld[qc];
                                    vmsRoot.heldQCodes = nextHeld;
                                    if (consoleBridge.running) {
                                        consoleBridge.write(JSON.stringify({ type: "key", qcode: qc, down: false }) + "\n");
                                    }
                                }
                            }
                        }

                        Image {
                            id: vmScreenImg
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectFit
                            cache: false
                            asynchronous: false
                            smooth: true
                            source: vmsRoot.frameSource
                        }

                        Text {
                            visible: vmsRoot.frameSource === ""
                            anchors.centerIn: parent
                            text: "Connecting to VM display..."
                            font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: vmsRoot.controlling
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            cursorShape: vmsRoot.controlling ? Qt.BlankCursor : Qt.PointingHandCursor
                            onPositionChanged: mouse => {
                                if (!vmsRoot.controlling) return;
                                const pt = vmsRoot.mapMouseCoords(mouse.x, mouse.y);
                                vmsRoot.sendBridgeMouse({ type: "mouse_move", x: pt.x, y: pt.y });
                            }
                            onPressed: mouse => {
                                if (!vmsRoot.controlling) {
                                    vmsRoot.enterControlMode();
                                    return;
                                }
                                const pt = vmsRoot.mapMouseCoords(mouse.x, mouse.y);
                                let b = "left";
                                if (mouse.button === Qt.RightButton) b = "right";
                                else if (mouse.button === Qt.MiddleButton) b = "middle";
                                vmsRoot.sendBridgeMouse({ type: "mouse_btn", btn: b, down: true, x: pt.x, y: pt.y });
                            }
                            onReleased: mouse => {
                                if (!vmsRoot.controlling) return;
                                const pt = vmsRoot.mapMouseCoords(mouse.x, mouse.y);
                                let b = "left";
                                if (mouse.button === Qt.RightButton) b = "right";
                                else if (mouse.button === Qt.MiddleButton) b = "middle";
                                vmsRoot.sendBridgeMouse({ type: "mouse_btn", btn: b, down: false, x: pt.x, y: pt.y });
                            }
                            onWheel: wheel => {
                                if (!vmsRoot.controlling) return;
                                const b = wheel.angleDelta.y > 0 ? "wheel-up" : "wheel-down";
                                vmsRoot.sendBridgeMouse({ type: "mouse_btn", btn: b, down: true });
                                vmsRoot.sendBridgeMouse({ type: "mouse_btn", btn: b, down: false });
                            }
                        }

                        // Preview hint overlay (before clicking Control VM)
                        Rectangle {
                            visible: !vmsRoot.controlling
                            anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottomMargin: 8
                            width: pvT.implicitWidth + 18; height: 22; radius: 6
                            color: Qt.rgba(Theme.bgDeep.r, Theme.bgDeep.g, Theme.bgDeep.b, 0.85)
                            border.width: 1; border.color: Theme.primary
                            Text {
                                id: pvT; anchors.centerIn: parent
                                text: "Click screen or 'Control VM' to lock input (type 'tymeclose' to exit)"
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.primary
                            }
                        }
                    }

                    // ISO Drive Mount / Eject (hidden while Controlling VM)
                    Rectangle {
                        visible: !vmsRoot.controlling && Boolean(inspectorCol.cur)
                        Layout.fillWidth: true; Layout.preferredHeight: 58; radius: 8; clip: true
                        color: Qt.rgba(1, 1, 1, 0.04); border.width: 1; border.color: Theme.glassMutedBorder
                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 6; spacing: 4
                            Text {
                                Layout.fillWidth: true; elide: Text.ElideRight
                                text: `ISO: ${(inspectorCol.cur && inspectorCol.cur.isoPath) ? inspectorCol.cur.isoPath : "(none)"}   •   Disk: ${inspectorCol.cur ? (inspectorCol.cur.diskActualGb || 0) : 0} GB`
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                            }
                            RowLayout {
                                Layout.fillWidth: true; spacing: 5
                                Rectangle {
                                    Layout.fillWidth: true; Layout.preferredHeight: 24; radius: 5
                                    color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: mountIsoIn.activeFocus ? Theme.primary : Theme.glassMutedBorder
                                    TextInput {
                                        id: mountIsoIn; anchors.fill: parent; anchors.margins: 4; verticalAlignment: TextInput.AlignVCenter
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg; selectByMouse: true; clip: true
                                        Text { visible: !mountIsoIn.text && !mountIsoIn.activeFocus; anchors.verticalCenter: parent.verticalCenter; text: "Path to .iso to mount..."; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 54; Layout.preferredHeight: 24; radius: 5
                                    color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.20)
                                    Text { anchors.centerIn: parent; text: "Mount"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.tertiary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("mount-iso", { id: inspectorCol.cur.id, isoPath: mountIsoIn.text }) }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 50; Layout.preferredHeight: 24; radius: 5
                                    color: Qt.rgba(1, 1, 1, 0.08)
                                    Text { anchors.centerIn: parent; text: "Eject"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: vmsRoot.runVmCmd("eject-iso", { id: inspectorCol.cur.id }) }
                                }
                            }
                        }
                    }

                    // CLONE / BUILD ESTIMATE & PROGRESS BAR
                    Rectangle {
                        visible: !vmsRoot.controlling && Boolean(inspectorCol.cur) && inspectorCol.cur.status === "cloning"
                        Layout.fillWidth: true; Layout.preferredHeight: 68; radius: 8; clip: true
                        color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.10)
                        border.width: 1; border.color: Theme.tertiary

                        ColumnLayout {
                            anchors.fill: parent; anchors.margins: 8; spacing: 5

                            RowLayout {
                                Layout.fillWidth: true; spacing: 8
                                Text {
                                    text: `Building VM (${inspectorCol.cur ? (inspectorCol.cur.progressPct || 0) : 0}%)`
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.tertiary
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: inspectorCol.cur && inspectorCol.cur.etaText
                                        ? `Est. Remaining: ${inspectorCol.cur.etaText}`
                                        : "Estimating..."
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.success
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 8; radius: 4
                                color: Qt.rgba(1, 1, 1, 0.10)
                                Rectangle {
                                    width: parent.width * Math.max(0.02, Math.min(1, (inspectorCol.cur ? (inspectorCol.cur.progressPct || 0) : 0) / 100.0))
                                    height: parent.height; radius: 4
                                    color: Theme.tertiary
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true; spacing: 10
                                Text {
                                    text: inspectorCol.cur && inspectorCol.cur.totalGb > 0
                                        ? `Copied: ${inspectorCol.cur.copiedGb} / ${inspectorCol.cur.totalGb} GB`
                                        : "Preparing partitions & snapshots..."
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: Boolean(inspectorCol.cur && inspectorCol.cur.rateMBs > 0)
                                    text: `${inspectorCol.cur ? inspectorCol.cur.rateMBs : 0} MB/s`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg
                                }
                                Text {
                                    visible: Boolean(inspectorCol.cur && inspectorCol.cur.elapsedSec > 0)
                                    text: `Elapsed: ${inspectorCol.cur ? inspectorCol.cur.elapsedSec : 0}s`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                }
                            }
                        }
                    }

                    // Log box when stopped/cloning (hidden when running inline display or controlling)
                    Rectangle {
                        visible: !vmsRoot.controlling && Boolean(inspectorCol.cur) && inspectorCol.cur.status !== "running" && inspectorCol.cur.status !== "paused"
                        Layout.fillWidth: true; Layout.fillHeight: true; clip: true; radius: 8
                        color: Qt.rgba(0, 0, 0, 0.35); border.width: 1; border.color: Theme.glassMutedBorder

                        Flickable {
                            anchors.fill: parent; anchors.margins: 8
                            contentWidth: width
                            contentHeight: logTxt.implicitHeight
                            clip: true
                            Text {
                                id: logTxt
                                width: parent.width
                                wrapMode: Text.WrapAnywhere
                                text: (inspectorCol.cur && inspectorCol.cur.logTail) ? inspectorCol.cur.logTail : "VM is stopped. Click Start to boot it inside this console."
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                            }
                        }
                    }
                }
            }
        }
    }
}
