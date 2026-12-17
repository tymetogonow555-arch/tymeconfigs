import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"
import "CubeLogic.js" as CubeLogic

Rectangle {
    id: rubiksRoot

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder
    focus: visible

    readonly property string stateFilePath: `${Theme.homeDir}/.local/state/tyme-rubiks-cstimer.json`

    // Sub-tabs: "virtual" | "timer" | "binds" | "settings"
    property string activeView: "virtual"

    // Scramble & Puzzle type
    property string scrambleType: "wca" // "wca" | "2gen" | "f2l" | "ll"
    property string currentScramble: ""
    property int moveCount: 0

    // Sessions & Solves (each session: { name: string, solves: [{ timeMs, penalty, scramble, ts }] })
    property var sessions: [{ name: "Session 1", solves: [] }]
    property int activeSessionIdx: 0
    readonly property var currentSolves: (sessions[activeSessionIdx] && sessions[activeSessionIdx].solves) ? sessions[activeSessionIdx].solves : []
    readonly property var sessionStats: CubeLogic.calcSessionStats(currentSolves)

    // Selected solve index for quick inspection/penalty edit (-1 = latest)
    property int selectedSolveIdx: -1

    // csTimer Settings
    property int inspectionSec: 15           // 0 (off), 15 (WCA +2/DNF), -15 (15s no penalty)
    property int freezeMs: 300               // Hold spacebar duration: 0, 200, 300, 550
    property int timerDecimals: 2            // 1, 2, 3
    property string timerUpdateMode: "full"  // "full" | "seconds" | "hide"
    property string virtualStartMode: "move" // "move" | "space"
    property bool virtualAutoStop: true
    property int animDurationMs: 75          // 0, 55, 75, 140
    property string colorScheme: "wca"       // "wca" | "contrast" | "neon"
    property bool showNet2D: true
    property bool showBindHints: true
    property bool useCsTimerAliases: true

    // Keybinds map (preloaded with csTimer defaults)
    property var binds: CubeLogic.defaultBindsCopy()
    property string capturingAction: ""
    property bool showAllPadMoves: false

    // Timer state machine: "idle" | "inspect" | "holding" | "ready" | "running"
    property string timerState: "idle"
    property real timerStartEpoch: 0
    property real displayTimeMs: 0
    property real holdStartEpoch: 0
    property string holdReturnState: "idle"
    property real inspectStartEpoch: 0
    property int inspectRemainingSec: 15
    property string pendingInspectPenalty: "OK" // "OK" | "+2" | "DNF"
    property bool _solveDirty: false // prevents double stop

    property bool _stateLoaded: false

    // Manual / Ao5 input preview
    readonly property var parsedManualBatch: CubeLogic.parseBatchTimeInput(timeInput.text)
    readonly property var manualBatchAo5: parsedManualBatch.length === 5 ? CubeLogic.calcWindowAvg(parsedManualBatch, false) : null

    // Local persistence via FileView (load) + python3 atomic write (save)
    FileView {
        id: stateFile
        path: rubiksRoot.stateFilePath
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (d.settings) {
                    const s = d.settings;
                    if (s.activeView) rubiksRoot.activeView = s.activeView;
                    if (s.scrambleType) rubiksRoot.scrambleType = s.scrambleType;
                    if (s.inspectionSec !== undefined) rubiksRoot.inspectionSec = s.inspectionSec;
                    if (s.freezeMs !== undefined) rubiksRoot.freezeMs = s.freezeMs;
                    if (s.timerDecimals !== undefined) rubiksRoot.timerDecimals = s.timerDecimals;
                    if (s.timerUpdateMode) rubiksRoot.timerUpdateMode = s.timerUpdateMode;
                    if (s.virtualStartMode) rubiksRoot.virtualStartMode = s.virtualStartMode;
                    if (s.virtualAutoStop !== undefined) rubiksRoot.virtualAutoStop = s.virtualAutoStop;
                    if (s.animDurationMs !== undefined) rubiksRoot.animDurationMs = s.animDurationMs;
                    if (s.colorScheme) rubiksRoot.colorScheme = s.colorScheme;
                    if (s.showNet2D !== undefined) rubiksRoot.showNet2D = s.showNet2D;
                    if (s.showBindHints !== undefined) rubiksRoot.showBindHints = s.showBindHints;
                    if (s.useCsTimerAliases !== undefined) rubiksRoot.useCsTimerAliases = s.useCsTimerAliases;
                }
                if (d.binds && typeof d.binds === "object") {
                    const merged = CubeLogic.defaultBindsCopy();
                    for (const k of Object.keys(d.binds)) {
                        merged[k] = d.binds[k];
                    }
                    rubiksRoot.binds = merged;
                }
                if (Array.isArray(d.sessions) && d.sessions.length > 0) {
                    rubiksRoot.sessions = d.sessions;
                    rubiksRoot.activeSessionIdx = Math.max(0, Math.min(d.activeSessionIdx || 0, d.sessions.length - 1));
                }
            } catch (e) {}
            rubiksRoot._stateLoaded = true;
            rubiksRoot.prepareNewScramble(true);
        }
        onLoadFailed: {
            rubiksRoot._stateLoaded = true;
            rubiksRoot.prepareNewScramble(true);
        }
    }

    function saveState() {
        if (!_stateLoaded) return;
        const payload = {
            version: 1,
            activeSessionIdx: activeSessionIdx,
            sessions: sessions,
            binds: binds,
            settings: {
                activeView: activeView,
                scrambleType: scrambleType,
                inspectionSec: inspectionSec,
                freezeMs: freezeMs,
                timerDecimals: timerDecimals,
                timerUpdateMode: timerUpdateMode,
                virtualStartMode: virtualStartMode,
                virtualAutoStop: virtualAutoStop,
                animDurationMs: animDurationMs,
                colorScheme: colorScheme,
                showNet2D: showNet2D,
                showBindHints: showBindHints,
                useCsTimerAliases: useCsTimerAliases
            }
        };
        const py = "import os,sys,tempfile; p=sys.argv[1]; d=os.path.dirname(p); os.makedirs(d, exist_ok=True); fd,tp=tempfile.mkstemp(dir=d,prefix='.rubiks.'); os.write(fd,sys.argv[2].encode()); os.close(fd); os.replace(tp,p)";
        Quickshell.execDetached(["python3", "-c", py, stateFilePath, JSON.stringify(payload)]);
    }

    Component.onCompleted: {
        // Fallback if FileView does not fire immediately
        if (!currentScramble) {
            prepareNewScramble(true);
        }
    }

    function prepareNewScramble(resetTimer) {
        if (resetTimer) {
            timerState = "idle";
            pendingInspectPenalty = "OK";
            displayTimeMs = 0;
        }
        const scr = CubeLogic.generateScramble(scrambleType);
        currentScramble = scr;
        moveCount = 0;
        applyScrambleTo3DCube(scr);
    }

    function applyScrambleTo3DCube(scr) {
        const solved = CubeLogic.createSolvedCube();
        const scrambled = CubeLogic.applyMoveSequence(solved, scr);
        cube3d.setInstantState(scrambled);
    }

    function resetCubeToSolved() {
        if (timerState === "running" || timerState === "inspect" || timerState === "holding" || timerState === "ready") {
            timerState = "idle";
            pendingInspectPenalty = "OK";
            displayTimeMs = 0;
        }
        moveCount = 0;
        cube3d.setInstantState(CubeLogic.createSolvedCube());
    }

    function startInspection() {
        if (inspectionSec === 0) {
            startSolveTimer();
            return;
        }
        pendingInspectPenalty = "OK";
        inspectStartEpoch = Date.now();
        inspectRemainingSec = Math.abs(inspectionSec);
        timerState = "inspect";
    }

    function startSolveTimer() {
        if (timerState === "running") return;
        timerStartEpoch = Date.now();
        displayTimeMs = 0;
        _solveDirty = false;
        timerState = "running";
    }

    function stopSolveTimer(forceDnf) {
        if (timerState !== "running" || _solveDirty) return;
        _solveDirty = true;
        const elapsed = Math.max(1, Date.now() - timerStartEpoch);
        displayTimeMs = elapsed;
        timerState = "idle";

        const finalPenalty = forceDnf ? "DNF" : pendingInspectPenalty;
        pendingInspectPenalty = "OK";
        recordSolve(elapsed, finalPenalty, currentScramble);
        prepareNewScramble(false);
    }

    function recordSolve(timeMs, penalty, scr) {
        const list = sessions.slice();
        const cur = Object.assign({}, list[activeSessionIdx]);
        const solves = (cur.solves || []).slice();
        solves.push({
            timeMs: Math.round(timeMs),
            penalty: penalty || "OK",
            scramble: scr || "",
            ts: Date.now()
        });
        cur.solves = solves;
        list[activeSessionIdx] = cur;
        sessions = list;
        selectedSolveIdx = -1;
        saveState();
    }

    function setSolvePenalty(idx, pen) {
        const solves = currentSolves;
        if (!solves || solves.length === 0) return;
        const targetIdx = idx >= 0 && idx < solves.length ? idx : solves.length - 1;
        const list = sessions.slice();
        const cur = Object.assign({}, list[activeSessionIdx]);
        const nextSolves = cur.solves.slice();
        const item = Object.assign({}, nextSolves[targetIdx]);
        item.penalty = (item.penalty === pen) ? "OK" : pen;
        nextSolves[targetIdx] = item;
        cur.solves = nextSolves;
        list[activeSessionIdx] = cur;
        sessions = list;
        saveState();
    }

    function deleteSolve(idx) {
        const solves = currentSolves;
        if (!solves || solves.length === 0) return;
        const targetIdx = idx >= 0 && idx < solves.length ? idx : solves.length - 1;
        const list = sessions.slice();
        const cur = Object.assign({}, list[activeSessionIdx]);
        const nextSolves = cur.solves.slice();
        nextSolves.splice(targetIdx, 1);
        cur.solves = nextSolves;
        list[activeSessionIdx] = cur;
        sessions = list;
        selectedSolveIdx = -1;
        saveState();
    }

    function clearActiveSession() {
        const list = sessions.slice();
        const cur = Object.assign({}, list[activeSessionIdx]);
        cur.solves = [];
        list[activeSessionIdx] = cur;
        sessions = list;
        selectedSolveIdx = -1;
        displayTimeMs = 0;
        saveState();
    }

    function addSession() {
        const list = sessions.slice();
        list.push({ name: `Session ${list.length + 1}`, solves: [] });
        sessions = list;
        activeSessionIdx = list.length - 1;
        selectedSolveIdx = -1;
        saveState();
    }

    function deleteActiveSession() {
        if (sessions.length <= 1) {
            clearActiveSession();
            return;
        }
        const list = sessions.slice();
        list.splice(activeSessionIdx, 1);
        sessions = list;
        activeSessionIdx = Math.max(0, Math.min(activeSessionIdx, list.length - 1));
        selectedSolveIdx = -1;
        saveState();
    }

    function submitManualTimes() {
        const batch = CubeLogic.parseBatchTimeInput(timeInput.text);
        if (batch.length === 0) return;
        const list = sessions.slice();
        const cur = Object.assign({}, list[activeSessionIdx]);
        const solves = (cur.solves || []).slice();
        for (let i = 0; i < batch.length; i++) {
            const scr = i === 0 ? currentScramble : CubeLogic.generateScramble(scrambleType);
            solves.push({
                timeMs: batch[i].timeMs,
                penalty: batch[i].penalty,
                scramble: scr,
                ts: Date.now() + i
            });
        }
        cur.solves = solves;
        list[activeSessionIdx] = cur;
        sessions = list;
        timeInput.text = "";
        selectedSolveIdx = -1;
        saveState();
        prepareNewScramble(true);
        rubiksRoot.forceActiveFocus();
    }

    function triggerMove(moveToken) {
        const norm = CubeLogic.normalizeMove(moveToken);
        const spec = CubeLogic.MOVE_SPECS[norm];
        if (!spec) return;

        if (activeView === "virtual") {
            if (!spec.isRotation) {
                if (timerState === "idle" && virtualStartMode === "move") {
                    if (!CubeLogic.isCubeSolved(cube3d.cubies)) {
                        startSolveTimer();
                    }
                } else if (timerState === "inspect") {
                    startSolveTimer();
                }
            }
        }
        cube3d.enqueueMove(norm);
    }

    function handleAction(actionName) {
        if (!actionName) return false;
        if (actionName === "TIMER_TOGGLE") {
            if (timerState === "running") {
                stopSolveTimer(false);
            } else if (timerState === "idle") {
                if (inspectionSec !== 0) startInspection();
                else startSolveTimer();
            } else if (timerState === "inspect") {
                startSolveTimer();
            }
            return true;
        }
        if (actionName === "NEW_SCRAMBLE") {
            prepareNewScramble(true);
            return true;
        }
        if (actionName === "RESET_CUBE") {
            resetCubeToSolved();
            return true;
        }
        if (actionName === "PENALTY_P2") {
            setSolvePenalty(selectedSolveIdx, "+2");
            return true;
        }
        if (actionName === "PENALTY_DNF") {
            setSolvePenalty(selectedSolveIdx, "DNF");
            return true;
        }
        if (CubeLogic.MOVE_SPECS[actionName]) {
            triggerMove(actionName);
            return true;
        }
        return false;
    }

    function formattedTimerText() {
        if (timerState === "inspect") {
            if (pendingInspectPenalty === "DNF") return "DNF";
            if (pendingInspectPenalty === "+2") return "+2";
            return String(inspectRemainingSec);
        }
        if (timerState === "running") {
            if (timerUpdateMode === "hide") return "SOLVING";
            if (timerUpdateMode === "seconds") return String(Math.floor(displayTimeMs / 1000)) + "s";
            return CubeLogic.formatMs(displayTimeMs, timerDecimals);
        }
        if (currentSolves.length > 0 && displayTimeMs === 0) {
            return CubeLogic.formatSolve(currentSolves[currentSolves.length - 1], timerDecimals);
        }
        if (displayTimeMs > 0) {
            return CubeLogic.formatMs(displayTimeMs, timerDecimals);
        }
        return CubeLogic.formatMs(0, timerDecimals);
    }

    function timerTextColor() {
        if (timerState === "holding") return Theme.danger;
        if (timerState === "ready") return Theme.success;
        if (timerState === "inspect") {
            if (pendingInspectPenalty === "DNF" || inspectRemainingSec <= 3) return Theme.danger;
            if (pendingInspectPenalty === "+2" || inspectRemainingSec <= 7) return Theme.warning;
            return Theme.tertiary;
        }
        if (timerState === "running") return Theme.fg;
        return Theme.primary;
    }

    // 60fps Timer loop for running clock, freeze hold, and WCA inspection
    Timer {
        id: clockTick
        interval: 16
        repeat: true
        running: rubiksRoot.timerState !== "idle"
        onTriggered: {
            const now = Date.now();
            if (rubiksRoot.timerState === "running") {
                rubiksRoot.displayTimeMs = now - rubiksRoot.timerStartEpoch;
            } else if (rubiksRoot.timerState === "holding") {
                if (now - rubiksRoot.holdStartEpoch >= rubiksRoot.freezeMs) {
                    rubiksRoot.timerState = "ready";
                }
            } else if (rubiksRoot.timerState === "inspect") {
                const limit = Math.abs(rubiksRoot.inspectionSec);
                const elapsedSec = (now - rubiksRoot.inspectStartEpoch) / 1000.0;
                const rem = Math.ceil(limit - elapsedSec);
                rubiksRoot.inspectRemainingSec = Math.max(0, rem);
                if (rubiksRoot.inspectionSec > 0) {
                    if (elapsedSec >= limit + 2) {
                        rubiksRoot.pendingInspectPenalty = "DNF";
                        rubiksRoot.timerState = "idle";
                        rubiksRoot.recordSolve(0, "DNF", rubiksRoot.currentScramble);
                        rubiksRoot.prepareNewScramble(false);
                    } else if (elapsedSec >= limit) {
                        rubiksRoot.pendingInspectPenalty = "+2";
                    }
                }
            }
        }
    }

    Keys.onPressed: event => {
        if (timeInput.activeFocus) return;

        // Keybind Capture Mode
        if (rubiksRoot.capturingAction !== "") {
            event.accepted = true;
            if (event.key === Qt.Key_Escape) {
                rubiksRoot.capturingAction = "";
                return;
            }
            const ks = CubeLogic.keyEventToBindString(event);
            if (!ks) return;
            const nextBinds = Object.assign({}, rubiksRoot.binds);
            nextBinds[rubiksRoot.capturingAction] = ks;
            rubiksRoot.binds = nextBinds;
            rubiksRoot.capturingAction = "";
            rubiksRoot.saveState();
            return;
        }

        if (event.isAutoRepeat) {
            event.accepted = true;
            return;
        }

        const keyStr = CubeLogic.keyEventToBindString(event);
        if (!keyStr) return;

        // Non-virtual timer: ANY key stops running timer (except bare Escape if user wants to close, wait: stop timer first!)
        if (rubiksRoot.timerState === "running" && rubiksRoot.activeView === "timer") {
            event.accepted = true;
            rubiksRoot.stopSolveTimer(false);
            return;
        }

        const toggleKey = rubiksRoot.binds["TIMER_TOGGLE"] || "Space";

        // Spacebar / Timer toggle hold-to-ready csTimer mechanic
        if (keyStr === toggleKey && (rubiksRoot.activeView === "timer" || rubiksRoot.activeView === "virtual")) {
            event.accepted = true;
            if (rubiksRoot.timerState === "running") {
                rubiksRoot.stopSolveTimer(false);
                return;
            }
            if (rubiksRoot.timerState === "idle" || rubiksRoot.timerState === "inspect") {
                if (rubiksRoot.timerState === "idle" && rubiksRoot.inspectionSec !== 0 && rubiksRoot.activeView === "timer") {
                    // In non-virtual mode with inspection: first press starts inspection, second hold starts solve
                    rubiksRoot.startInspection();
                    return;
                }
                if (rubiksRoot.freezeMs <= 0) {
                    rubiksRoot.timerState = "ready";
                } else {
                    rubiksRoot.holdReturnState = rubiksRoot.timerState;
                    rubiksRoot.holdStartEpoch = Date.now();
                    rubiksRoot.timerState = "holding";
                }
                return;
            }
            return;
        }

        // Virtual cube & general binds
        const action = CubeLogic.findActionForBind(rubiksRoot.binds, keyStr, rubiksRoot.useCsTimerAliases);
        if (action) {
            // In timer (non-virtual) mode, ignore cube move keys so user doesn't accidentally alter virtual state while timing
            if (rubiksRoot.activeView === "timer" && CubeLogic.MOVE_SPECS[action]) {
                return;
            }
            event.accepted = true;
            rubiksRoot.handleAction(action);
        }
    }

    Keys.onReleased: event => {
        if (timeInput.activeFocus || rubiksRoot.capturingAction !== "") return;
        if (event.isAutoRepeat) {
            event.accepted = true;
            return;
        }
        const keyStr = CubeLogic.keyEventToBindString(event);
        const toggleKey = rubiksRoot.binds["TIMER_TOGGLE"] || "Space";
        if (keyStr === toggleKey) {
            event.accepted = true;
            if (rubiksRoot.timerState === "ready") {
                rubiksRoot.startSolveTimer();
            } else if (rubiksRoot.timerState === "holding") {
                rubiksRoot.timerState = rubiksRoot.holdReturnState || "idle";
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // TOP BAR: Sub-tabs + Scramble Type + Session + Scramble/Reset
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { id: "virtual", icon: "󰆧", label: "Virtual 3D" },
                    { id: "timer",   icon: "󰔛", label: "Timer" },
                    { id: "binds",   icon: "󰌌", label: "Binds" },
                    { id: "settings",icon: "󰒓", label: "Settings" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: rubiksRoot.activeView === modelData.id
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: viewLbl.implicitWidth + 18
                    radius: 8
                    color: active ? Theme.primary : (vHov.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.05))
                    RowLayout {
                        id: viewLbl
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: modelData.icon
                            font.family: Theme.fontFamily; font.pixelSize: 11
                            color: active ? "#0d1117" : Theme.primary
                        }
                        Text {
                            text: modelData.label
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: active
                            color: active ? "#0d1117" : Theme.fg
                        }
                    }
                    MouseArea {
                        id: vHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            rubiksRoot.activeView = modelData.id;
                            rubiksRoot.capturingAction = "";
                            rubiksRoot.saveState();
                            rubiksRoot.forceActiveFocus();
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Scramble Type Selector
            Repeater {
                model: [
                    { id: "wca",  label: "3x3" },
                    { id: "2gen", label: "2-Gen" },
                    { id: "f2l",  label: "F2L" },
                    { id: "ll",   label: "LL" }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: rubiksRoot.scrambleType === modelData.id
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: stLbl.implicitWidth + 12
                    radius: 7
                    color: active ? Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.24) : Qt.rgba(1, 1, 1, 0.05)
                    border.width: active ? 1 : 0
                    border.color: Theme.tertiary
                    Text {
                        id: stLbl
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: active
                        color: active ? Theme.tertiary : Theme.fgMuted
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            rubiksRoot.scrambleType = modelData.id;
                            rubiksRoot.prepareNewScramble(true);
                            rubiksRoot.saveState();
                            rubiksRoot.forceActiveFocus();
                        }
                    }
                }
            }

            // Session Pill
            Rectangle {
                Layout.preferredHeight: 26
                Layout.preferredWidth: sesTxt.implicitWidth + 14
                radius: 7
                color: Qt.rgba(1, 1, 1, 0.07)
                Text {
                    id: sesTxt
                    anchors.centerIn: parent
                    text: `${rubiksRoot.sessions[rubiksRoot.activeSessionIdx]?.name || "Session 1"} ▾`
                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.secondary
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        rubiksRoot.activeSessionIdx = (rubiksRoot.activeSessionIdx + 1) % rubiksRoot.sessions.length;
                        rubiksRoot.selectedSolveIdx = -1;
                        rubiksRoot.saveState();
                        rubiksRoot.forceActiveFocus();
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 7
                color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.16)
                Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 13; font.bold: true; color: Theme.success }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { rubiksRoot.addSession(); rubiksRoot.forceActiveFocus(); }
                }
            }

            Rectangle {
                Layout.preferredHeight: 26; Layout.preferredWidth: 68; radius: 7
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                border.width: 1; border.color: Theme.primary
                Text { anchors.centerIn: parent; text: "Scramble"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.primary }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: { rubiksRoot.prepareNewScramble(true); rubiksRoot.forceActiveFocus(); }
                }
            }
        }

        // MAIN SPLIT: Left csTimer Sidebar + Right Active View
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // LEFT SIDEBAR: Stats + Manual/Ao5 Input + Solves List
            Rectangle {
                Layout.preferredWidth: 252
                Layout.fillHeight: true
                radius: 12
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    // csTimer Stats Card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 136
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        GridLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            columns: 3
                            rowSpacing: 3
                            columnSpacing: 4

                            Text { text: "Stat"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fgMuted }
                            Text { text: "Cur"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fgMuted; Layout.alignment: Qt.AlignRight }
                            Text { text: "Best"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fgMuted; Layout.alignment: Qt.AlignRight }

                            Text { text: "Single"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            Text {
                                text: rubiksRoot.sessionStats.current === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.current, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; Layout.alignment: Qt.AlignRight
                            }
                            Text {
                                text: rubiksRoot.sessionStats.best === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.best, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.success; Layout.alignment: Qt.AlignRight
                            }

                            Text { text: "Mo3"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            Text {
                                text: rubiksRoot.sessionStats.curMo3 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.curMo3, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary; Layout.alignment: Qt.AlignRight
                            }
                            Text {
                                text: rubiksRoot.sessionStats.bestMo3 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.bestMo3, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.tertiary; Layout.alignment: Qt.AlignRight
                            }

                            Text { text: "Ao5"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.primary }
                            Text {
                                text: rubiksRoot.sessionStats.curAo5 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.curAo5, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.primary; Layout.alignment: Qt.AlignRight
                            }
                            Text {
                                text: rubiksRoot.sessionStats.bestAo5 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.bestAo5, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.tertiary; Layout.alignment: Qt.AlignRight
                            }

                            Text { text: "Ao12"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                            Text {
                                text: rubiksRoot.sessionStats.curAo12 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.curAo12, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary; Layout.alignment: Qt.AlignRight
                            }
                            Text {
                                text: rubiksRoot.sessionStats.bestAo12 === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.bestAo12, rubiksRoot.timerDecimals)
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.tertiary; Layout.alignment: Qt.AlignRight
                            }

                            Text {
                                Layout.columnSpan: 3
                                text: `Mean: ${rubiksRoot.sessionStats.mean === null ? "-" : CubeLogic.formatMs(rubiksRoot.sessionStats.mean, rubiksRoot.timerDecimals)}  •  Solves: ${rubiksRoot.sessionStats.validCount}/${rubiksRoot.sessionStats.total}`
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                            }
                        }
                    }

                    // Manual Time / Ao5 Input Box
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                radius: 7
                                color: Qt.rgba(0, 0, 0, 0.35)
                                border.width: 1
                                border.color: timeInput.activeFocus ? Theme.primary : Theme.glassMutedBorder

                                TextInput {
                                    id: timeInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    color: Theme.fg
                                    selectByMouse: true
                                    clip: true

                                    Text {
                                        visible: !timeInput.text && !timeInput.activeFocus
                                        anchors.fill: parent
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Input time or 5x Ao5..."
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                    }

                                    Keys.onReturnPressed: rubiksRoot.submitManualTimes()
                                    Keys.onEnterPressed: rubiksRoot.submitManualTimes()
                                    Keys.onEscapePressed: event => {
                                        event.accepted = true;
                                        rubiksRoot.forceActiveFocus();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 44
                                Layout.preferredHeight: 28
                                radius: 7
                                color: rubiksRoot.parsedManualBatch.length > 0 ? Theme.primary : Qt.rgba(1, 1, 1, 0.08)
                                Text {
                                    anchors.centerIn: parent
                                    text: "Add"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                    color: rubiksRoot.parsedManualBatch.length > 0 ? "#0d1117" : Theme.fgMuted
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: rubiksRoot.submitManualTimes()
                                }
                            }
                        }

                        Text {
                            visible: timeInput.text.length > 0
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: {
                                const b = rubiksRoot.parsedManualBatch;
                                if (b.length === 0) return "Format: 12.34, 1234, 1:05.2, 12.3+, DNF";
                                if (b.length === 5) return `5 solves → Ao5: ${CubeLogic.formatMs(rubiksRoot.manualBatchAo5, rubiksRoot.timerDecimals)}`;
                                if (b.length === 1) return `Add: ${CubeLogic.formatSolve(b[0], rubiksRoot.timerDecimals)}`;
                                return `Add ${b.length} solves`;
                            }
                            font.family: Theme.fontFamily; font.pixelSize: 9
                            color: rubiksRoot.parsedManualBatch.length > 0 ? Theme.tertiary : Theme.warning
                        }
                    }

                    // Solves Header + Clear
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "Solves"
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            visible: rubiksRoot.sessions.length > 1
                            Layout.preferredHeight: 18; Layout.preferredWidth: 40; radius: 5
                            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.14)
                            Text { anchors.centerIn: parent; text: "DelSes"; font.family: Theme.fontFamily; font.pixelSize: 8; color: Theme.danger }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { rubiksRoot.deleteActiveSession(); rubiksRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredHeight: 18; Layout.preferredWidth: 40; radius: 5
                            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.16)
                            Text { anchors.centerIn: parent; text: "Clear"; font.family: Theme.fontFamily; font.pixelSize: 8; color: Theme.danger }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { rubiksRoot.clearActiveSession(); rubiksRoot.forceActiveFocus(); } }
                        }
                    }

                    // Scrollable Solves List (newest at top like csTimer)
                    ListView {
                        id: solvesList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 4
                        model: rubiksRoot.currentSolves.length

                        delegate: Rectangle {
                            required property int index
                            readonly property int solveIdx: rubiksRoot.currentSolves.length - 1 - index
                            readonly property var solveObj: rubiksRoot.currentSolves[solveIdx]
                            readonly property bool isSel: rubiksRoot.selectedSolveIdx === solveIdx

                            width: solvesList.width
                            height: 26
                            radius: 7
                            color: isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22) : Qt.rgba(1, 1, 1, 0.04)
                            border.width: isSel ? 1 : 0
                            border.color: Theme.primary

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 7
                                anchors.rightMargin: 6
                                spacing: 5

                                Text {
                                    text: `#${solveIdx + 1}`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                    Layout.preferredWidth: 26
                                }
                                Text {
                                    text: CubeLogic.formatSolve(solveObj, rubiksRoot.timerDecimals)
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                    color: solveObj?.penalty === "DNF" ? Theme.danger : (solveObj?.penalty === "+2" ? Theme.warning : Theme.fg)
                                    Layout.fillWidth: true
                                }
                                Rectangle {
                                    Layout.preferredWidth: 20; Layout.preferredHeight: 17; radius: 4
                                    color: solveObj?.penalty === "+2" ? Theme.warning : Qt.rgba(1, 1, 1, 0.08)
                                    Text {
                                        anchors.centerIn: parent; text: "+2"
                                        font.family: Theme.fontFamily; font.pixelSize: 8; font.bold: true
                                        color: solveObj?.penalty === "+2" ? "#0d1117" : Theme.fgMuted
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { rubiksRoot.setSolvePenalty(solveIdx, "+2"); rubiksRoot.forceActiveFocus(); }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 24; Layout.preferredHeight: 17; radius: 4
                                    color: solveObj?.penalty === "DNF" ? Theme.danger : Qt.rgba(1, 1, 1, 0.08)
                                    Text {
                                        anchors.centerIn: parent; text: "DNF"
                                        font.family: Theme.fontFamily; font.pixelSize: 8; font.bold: true
                                        color: solveObj?.penalty === "DNF" ? "#0d1117" : Theme.fgMuted
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { rubiksRoot.setSolvePenalty(solveIdx, "DNF"); rubiksRoot.forceActiveFocus(); }
                                    }
                                }
                                Text {
                                    text: "×"
                                    font.pixelSize: 13; color: Theme.danger
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { rubiksRoot.deleteSolve(solveIdx); rubiksRoot.forceActiveFocus(); }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    rubiksRoot.selectedSolveIdx = (rubiksRoot.selectedSolveIdx === solveIdx) ? -1 : solveIdx;
                                    rubiksRoot.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // RIGHT WORKSPACE
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                // Scramble Strip (shown in Virtual 3D & Timer modes)
                Rectangle {
                    visible: rubiksRoot.activeView === "virtual" || rubiksRoot.activeView === "timer"
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    radius: 10
                    color: Qt.rgba(0, 0, 0, 0.28)
                    border.width: 1
                    border.color: Theme.glassMutedBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: rubiksRoot.currentScramble
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                            color: Theme.fg
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: 50; Layout.preferredHeight: 26; radius: 7
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Next"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.primary }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { rubiksRoot.prepareNewScramble(true); rubiksRoot.forceActiveFocus(); }
                            }
                        }
                    }
                }

                // VIEW 1: VIRTUAL 3D RUBIK'S CUBE
                ColumnLayout {
                    visible: rubiksRoot.activeView === "virtual"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 12
                        color: Qt.rgba(0, 0, 0, 0.34)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        RubiksCube3DView {
                            id: cube3d
                            anchors.fill: parent
                            anchors.margins: 8
                            colorScheme: rubiksRoot.colorScheme
                            animDurationMs: rubiksRoot.animDurationMs

                            onInteracted: rubiksRoot.forceActiveFocus()
                            onMoveCommitted: (moveToken, isRotation) => {
                                if (!isRotation) rubiksRoot.moveCount += 1;
                                if (rubiksRoot.virtualAutoStop && rubiksRoot.timerState === "running" && CubeLogic.isCubeSolved(cube3d.cubies)) {
                                    rubiksRoot.stopSolveTimer(false);
                                }
                            }
                        }

                        // Top-left status overlay (Timer + TPS + Moves)
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.margins: 10
                            width: timerCol.implicitWidth + 20
                            height: timerCol.implicitHeight + 14
                            radius: 10
                            color: Qt.rgba(Theme.bgDeep.r, Theme.bgDeep.g, Theme.bgDeep.b, 0.80)
                            border.width: 1
                            border.color: rubiksRoot.timerState === "ready" ? Theme.success : (rubiksRoot.timerState === "holding" ? Theme.danger : Theme.glassMutedBorder)

                            ColumnLayout {
                                id: timerCol
                                anchors.centerIn: parent
                                spacing: 2
                                Text {
                                    text: rubiksRoot.formattedTimerText()
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 28
                                    font.bold: true
                                    color: rubiksRoot.timerTextColor()
                                }
                                Text {
                                    readonly property real secs: Math.max(0.01, rubiksRoot.displayTimeMs / 1000.0)
                                    text: `${rubiksRoot.timerState.toUpperCase()} • ${rubiksRoot.moveCount} moves${rubiksRoot.moveCount > 0 && rubiksRoot.displayTimeMs > 50 ? ` (${(rubiksRoot.moveCount / secs).toFixed(1)} TPS)` : ""}`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                }
                            }
                        }

                        // Top-right 3D Camera & Solved Badge
                        ColumnLayout {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 10
                            spacing: 5

                            Rectangle {
                                visible: CubeLogic.isCubeSolved(cube3d.cubies)
                                Layout.alignment: Qt.AlignRight
                                Layout.preferredHeight: 22; Layout.preferredWidth: 74; radius: 6
                                color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.22)
                                border.width: 1; border.color: Theme.success
                                Text { anchors.centerIn: parent; text: "SOLVED"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.success }
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignRight
                                Layout.preferredHeight: 24; Layout.preferredWidth: 74; radius: 6
                                color: Qt.rgba(1, 1, 1, 0.08)
                                Text { anchors.centerIn: parent; text: "Reset Cam"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { cube3d.resetCamera(); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                        }

                        // Bottom-right quick Timer / Penalty controls
                        RowLayout {
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.margins: 10
                            spacing: 6

                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: 74; radius: 7
                                color: rubiksRoot.timerState === "running" ? Theme.danger : Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: rubiksRoot.timerState === "running" ? "Stop" : (rubiksRoot.timerState === "inspect" ? "Go!" : "Start")
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: "#0d1117"
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("TIMER_TOGGLE"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: 52; radius: 7
                                color: Qt.rgba(1, 1, 1, 0.09)
                                Text { anchors.centerIn: parent; text: "Inspect"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.tertiary }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.startInspection(); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: 34; radius: 7
                                color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.20)
                                Text { anchors.centerIn: parent; text: "+2"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.warning }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("PENALTY_P2"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: 38; radius: 7
                                color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.20)
                                Text { anchors.centerIn: parent; text: "DNF"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.danger }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("PENALTY_DNF"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 26; Layout.preferredWidth: 58; radius: 7
                                color: Qt.rgba(1, 1, 1, 0.09)
                                Text { anchors.centerIn: parent; text: "Solve"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.resetCubeToSolved(); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                        }
                    }

                    // Clickable Move Pad with csTimer Bind Labels
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: rubiksRoot.showAllPadMoves ? 104 : 68
                        radius: 10
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: ["U", "U'", "R", "R'", "F", "F'", "L", "L'", "D", "D'", "B", "B'"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: pmHov.pressed ? Theme.primary : (pmHov.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 0
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData
                                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                color: pmHov.pressed ? "#0d1117" : Theme.fg
                                            }
                                            Text {
                                                visible: rubiksRoot.showBindHints
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: rubiksRoot.binds[modelData] || ""
                                                font.family: Theme.fontFamily; font.pixelSize: 7
                                                color: pmHov.pressed ? "#0d1117" : Theme.tertiary
                                            }
                                        }
                                        MouseArea {
                                            id: pmHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { rubiksRoot.triggerMove(modelData); rubiksRoot.forceActiveFocus(); }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: ["Rw", "Rw'", "Lw", "Lw'", "M", "M'", "x", "x'", "y", "y'", "z", "z'"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: pmHov2.pressed ? Theme.primary : (pmHov2.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.05))
                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 0
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData
                                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                color: pmHov2.pressed ? "#0d1117" : Theme.secondary
                                            }
                                            Text {
                                                visible: rubiksRoot.showBindHints
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: rubiksRoot.binds[modelData] || ""
                                                font.family: Theme.fontFamily; font.pixelSize: 7
                                                color: pmHov2.pressed ? "#0d1117" : Theme.fgMuted
                                            }
                                        }
                                        MouseArea {
                                            id: pmHov2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { rubiksRoot.triggerMove(modelData); rubiksRoot.forceActiveFocus(); }
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.preferredWidth: 38; Layout.preferredHeight: 26; radius: 6
                                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
                                    Text {
                                        anchors.centerIn: parent
                                        text: rubiksRoot.showAllPadMoves ? "Less" : "More"
                                        font.family: Theme.fontFamily; font.pixelSize: 8; font.bold: true; color: Theme.primary
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { rubiksRoot.showAllPadMoves = !rubiksRoot.showAllPadMoves; rubiksRoot.forceActiveFocus(); }
                                    }
                                }
                            }

                            RowLayout {
                                visible: rubiksRoot.showAllPadMoves
                                Layout.fillWidth: true
                                spacing: 4
                                Repeater {
                                    model: ["Uw", "Uw'", "Dw", "Dw'", "Fw", "Fw'", "Bw", "Bw'", "E", "E'", "S", "S'"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 26
                                        radius: 6
                                        color: pmHov3.pressed ? Theme.primary : (pmHov3.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.05))
                                        Column {
                                            anchors.centerIn: parent
                                            spacing: 0
                                            Text {
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: modelData
                                                font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                color: pmHov3.pressed ? "#0d1117" : Theme.fg
                                            }
                                            Text {
                                                visible: rubiksRoot.showBindHints
                                                anchors.horizontalCenter: parent.horizontalCenter
                                                text: rubiksRoot.binds[modelData] || ""
                                                font.family: Theme.fontFamily; font.pixelSize: 7
                                                color: pmHov3.pressed ? "#0d1117" : Theme.fgMuted
                                            }
                                        }
                                        MouseArea {
                                            id: pmHov3; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { rubiksRoot.triggerMove(modelData); rubiksRoot.forceActiveFocus(); }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // VIEW 2: NON-VIRTUAL CSTIMER MODE
                Rectangle {
                    visible: rubiksRoot.activeView === "timer"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.34)
                    border.width: 1
                    border.color: rubiksRoot.timerState === "ready" ? Theme.success : (rubiksRoot.timerState === "holding" ? Theme.danger : Theme.glassMutedBorder)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 12

                        Item { Layout.fillHeight: true }

                        // Inspection / Status indicator
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                if (rubiksRoot.timerState === "inspect") {
                                    if (rubiksRoot.inspectRemainingSec <= 3) return "12 SECONDS — GET READY!";
                                    if (rubiksRoot.inspectRemainingSec <= 7) return "8 SECONDS";
                                    return "INSPECTION (Hold Space to Start)";
                                }
                                if (rubiksRoot.timerState === "holding") return `HOLDING (${rubiksRoot.freezeMs}ms)...`;
                                if (rubiksRoot.timerState === "ready") return "RELEASE TO START!";
                                if (rubiksRoot.timerState === "running") return "PRESS ANY KEY TO STOP";
                                return rubiksRoot.inspectionSec !== 0 ? "PRESS SPACE FOR INSPECTION (OR HOLD TO START)" : `HOLD SPACE (${rubiksRoot.freezeMs}ms) -> RELEASE TO START`;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                            color: rubiksRoot.timerTextColor()
                        }

                        // Giant Timer Display
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: rubiksRoot.formattedTimerText()
                            font.family: Theme.fontFamily
                            font.pixelSize: 74
                            font.bold: true
                            color: rubiksRoot.timerTextColor()
                        }

                        // Quick Action Row (+2 / DNF / Del / Start-Stop)
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 112; Layout.preferredHeight: 34; radius: 9
                                color: rubiksRoot.timerState === "running" ? Theme.danger : Theme.primary
                                Text {
                                    anchors.centerIn: parent
                                    text: rubiksRoot.timerState === "running" ? "STOP" : (rubiksRoot.timerState === "inspect" ? "START NOW" : "START")
                                    font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: "#0d1117"
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("TIMER_TOGGLE"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 58; Layout.preferredHeight: 34; radius: 9
                                color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.20)
                                border.width: 1; border.color: Theme.warning
                                Text { anchors.centerIn: parent; text: "+2"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.warning }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("PENALTY_P2"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 64; Layout.preferredHeight: 34; radius: 9
                                color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.20)
                                border.width: 1; border.color: Theme.danger
                                Text { anchors.centerIn: parent; text: "DNF"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.danger }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.handleAction("PENALTY_DNF"); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                            Rectangle {
                                Layout.preferredWidth: 74; Layout.preferredHeight: 34; radius: 9
                                color: Qt.rgba(1, 1, 1, 0.08)
                                Text { anchors.centerIn: parent; text: "Del Last"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { rubiksRoot.deleteSolve(-1); rubiksRoot.forceActiveFocus(); }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Classic csTimer 2D Unfolded Scramble Net
                        Rectangle {
                            visible: rubiksRoot.showNet2D
                            Layout.alignment: Qt.AlignRight | Qt.AlignBottom
                            Layout.preferredWidth: 230
                            Layout.preferredHeight: 162
                            radius: 10
                            color: Qt.rgba(0, 0, 0, 0.35)
                            border.width: 1
                            border.color: Theme.glassMutedBorder

                            ScrambleNet2D {
                                anchors.fill: parent
                                anchors.margins: 6
                                scramble: rubiksRoot.currentScramble
                                colorScheme: rubiksRoot.colorScheme
                            }
                        }
                    }
                }

                // VIEW 3: KEYBINDS EDITOR (Every Move + csTimer Defaults)
                Rectangle {
                    visible: rubiksRoot.activeView === "binds"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.30)
                    border.width: 1
                    border.color: Theme.glassMutedBorder

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: rubiksRoot.capturingAction
                                    ? `Press new key for "${rubiksRoot.capturingAction}" (Esc to cancel)...`
                                    : "csTimer Keybinds — Click any move to rebind"
                                font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true
                                color: rubiksRoot.capturingAction ? Theme.warning : Theme.primary
                            }
                            Item { Layout.fillWidth: true }

                            Rectangle {
                                Layout.preferredHeight: 24; Layout.preferredWidth: aliasTxt.implicitWidth + 14; radius: 6
                                color: rubiksRoot.useCsTimerAliases ? Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.22) : Qt.rgba(1, 1, 1, 0.08)
                                border.width: rubiksRoot.useCsTimerAliases ? 1 : 0; border.color: Theme.tertiary
                                Text {
                                    id: aliasTxt; anchors.centerIn: parent
                                    text: rubiksRoot.useCsTimerAliases ? "csTimer Aliases (T/B/6/.): ON" : "csTimer Aliases: OFF"
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: rubiksRoot.useCsTimerAliases ? Theme.tertiary : Theme.fgMuted
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        rubiksRoot.useCsTimerAliases = !rubiksRoot.useCsTimerAliases;
                                        rubiksRoot.saveState();
                                        rubiksRoot.forceActiveFocus();
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredHeight: 24; Layout.preferredWidth: 138; radius: 6
                                color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                                border.width: 1; border.color: Theme.danger
                                Text { anchors.centerIn: parent; text: "Reset csTimer Defaults"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.danger }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        rubiksRoot.binds = CubeLogic.defaultBindsCopy();
                                        rubiksRoot.capturingAction = "";
                                        rubiksRoot.saveState();
                                        rubiksRoot.forceActiveFocus();
                                    }
                                }
                            }
                        }

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentHeight: bindsCol.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: bindsCol
                                width: parent.width
                                spacing: 10

                                Repeater {
                                    model: CubeLogic.BIND_GROUPS
                                    delegate: ColumnLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: modelData.title
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.secondary
                                        }

                                        GridLayout {
                                            Layout.fillWidth: true
                                            columns: 6
                                            columnSpacing: 5
                                            rowSpacing: 5

                                            Repeater {
                                                model: modelData.moves
                                                delegate: Rectangle {
                                                    id: bindChip
                                                    required property string modelData
                                                    readonly property bool capturing: rubiksRoot.capturingAction === bindChip.modelData
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 30
                                                    radius: 7
                                                    color: bindChip.capturing ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.25) : Qt.rgba(1, 1, 1, 0.05)
                                                    border.width: 1
                                                    border.color: bindChip.capturing ? Theme.warning : Theme.glassMutedBorder

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 7
                                                        anchors.rightMargin: 7
                                                        spacing: 4
                                                        Text {
                                                            text: bindChip.modelData.replace("TIMER_TOGGLE", "Start/Stop").replace("NEW_SCRAMBLE", "Scramble").replace("RESET_CUBE", "Reset").replace("PENALTY_P2", "+2").replace("PENALTY_DNF", "DNF")
                                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.fg
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }
                                                        Text {
                                                            text: bindChip.capturing ? "..." : (rubiksRoot.binds[bindChip.modelData] || "-")
                                                            font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                                            color: bindChip.capturing ? Theme.warning : Theme.tertiary
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            rubiksRoot.capturingAction = bindChip.capturing ? "" : bindChip.modelData;
                                                            rubiksRoot.forceActiveFocus();
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // VIEW 4: CSTIMER SETTINGS
                Rectangle {
                    visible: rubiksRoot.activeView === "settings"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 12
                    color: Qt.rgba(0, 0, 0, 0.30)
                    border.width: 1
                    border.color: Theme.glassMutedBorder

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 14
                        clip: true
                        contentHeight: settingsCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: settingsCol
                            width: parent.width
                            spacing: 10

                            Text {
                                text: "csTimer & Virtual Cube Settings (Saved Locally)"
                                font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.primary
                            }

                            // Helper row layout for option pills
                            Repeater {
                                model: [
                                    {
                                        key: "inspectionSec",
                                        label: "WCA Inspection",
                                        opts: [
                                            { val: 0, label: "Off" },
                                            { val: 15, label: "15s (+2/DNF)" },
                                            { val: -15, label: "15s (No Pen)" }
                                        ]
                                    },
                                    {
                                        key: "freezeMs",
                                        label: "Hold Space to Start (Freeze)",
                                        opts: [
                                            { val: 0, label: "0ms" },
                                            { val: 200, label: "200ms" },
                                            { val: 300, label: "300ms" },
                                            { val: 550, label: "550ms" }
                                        ]
                                    },
                                    {
                                        key: "timerDecimals",
                                        label: "Timer Precision",
                                        opts: [
                                            { val: 1, label: "0.1s" },
                                            { val: 2, label: "0.01s" },
                                            { val: 3, label: "0.001s" }
                                        ]
                                    },
                                    {
                                        key: "timerUpdateMode",
                                        label: "Timer Display while Solving",
                                        opts: [
                                            { val: "full", label: "Full" },
                                            { val: "seconds", label: "Seconds" },
                                            { val: "hide", label: "Hide" }
                                        ]
                                    },
                                    {
                                        key: "virtualStartMode",
                                        label: "Virtual Cube Start Trigger",
                                        opts: [
                                            { val: "move", label: "First Face Move" },
                                            { val: "space", label: "Spacebar Only" }
                                        ]
                                    },
                                    {
                                        key: "virtualAutoStop",
                                        label: "Virtual Auto-Stop when Solved",
                                        opts: [
                                            { val: true, label: "ON" },
                                            { val: false, label: "OFF" }
                                        ]
                                    },
                                    {
                                        key: "animDurationMs",
                                        label: "3D Turn Animation Speed",
                                        opts: [
                                            { val: 0, label: "Instant (0ms)" },
                                            { val: 50, label: "Fast (50ms)" },
                                            { val: 75, label: "Smooth (75ms)" },
                                            { val: 130, label: "Slow (130ms)" }
                                        ]
                                    },
                                    {
                                        key: "colorScheme",
                                        label: "Cube Color Scheme",
                                        opts: [
                                            { val: "wca", label: "WCA" },
                                            { val: "contrast", label: "Contrast" },
                                            { val: "neon", label: "Neon" }
                                        ]
                                    },
                                    {
                                        key: "showNet2D",
                                        label: "Show 2D Scramble Net (Timer Mode)",
                                        opts: [
                                            { val: true, label: "ON" },
                                            { val: false, label: "OFF" }
                                        ]
                                    },
                                    {
                                        key: "showBindHints",
                                        label: "Show Keybinds on Move Pad",
                                        opts: [
                                            { val: true, label: "ON" },
                                            { val: false, label: "OFF" }
                                        ]
                                    }
                                ]

                                delegate: Rectangle {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: 9
                                    color: Qt.rgba(1, 1, 1, 0.04)
                                    border.width: 1
                                    border.color: Theme.glassMutedBorder

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 6

                                        Text {
                                            text: modelData.label
                                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fg
                                            Layout.fillWidth: true
                                        }

                                        Repeater {
                                            model: settingRow.modelData.opts
                                            delegate: Rectangle {
                                                id: optBtn
                                                required property var modelData
                                                readonly property bool selected: rubiksRoot[settingRow.modelData.key] === optBtn.modelData.val
                                                Layout.preferredHeight: 24
                                                Layout.preferredWidth: optLbl.implicitWidth + 14
                                                radius: 6
                                                color: optBtn.selected ? Theme.primary : Qt.rgba(1, 1, 1, 0.08)
                                                Text {
                                                    id: optLbl
                                                    anchors.centerIn: parent
                                                    text: optBtn.modelData.label
                                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: optBtn.selected
                                                    color: optBtn.selected ? "#0d1117" : Theme.fg
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        rubiksRoot[settingRow.modelData.key] = optBtn.modelData.val;
                                                        rubiksRoot.saveState();
                                                        rubiksRoot.forceActiveFocus();
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    id: settingRow
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
