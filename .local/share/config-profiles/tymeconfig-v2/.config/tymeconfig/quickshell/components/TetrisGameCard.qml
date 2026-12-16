import QtQuick
import QtQuick.Layouts
import "../services"

Rectangle {
    id: gameRoot

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder
    focus: visible

    readonly property int cols: 10
    readonly property int rows: 20

    property var board: []
    property var activePiece: null
    property string nextType: "T"
    property string holdType: ""
    property bool holdUsed: false

    property int score: 0
    property int lines: 0
    property int level: 1
    property int manualSpeedOffset: 0
    property bool autoSpeedOnLevel: true
    property bool autoPlay: false
    property string aiStrategy: "tetris" // "balanced", "tetris", "tspin", "downstack"
    property bool rollingMode: true
    property bool paused: false
    property bool gameOver: false
    property int renderTick: 0

    property string calloutText: ""
    property int comboCount: -1
    property bool backToBack: false

    // T-spin & lock-delay state
    property bool lastMoveWasRotation: false
    property int lockResets: 0
    property bool onFloor: false

    // Rolling / DAS-ARR state
    property int heldDir: 0 // -1, 0, 1
    property var aiPlan: null

    readonly property var shapes: ({
        "I": { color: "#00d2ff", blocks: [[0,1],[1,1],[2,1],[3,1]] },
        "O": { color: "#ffc048", blocks: [[1,0],[2,0],[1,1],[2,1]] },
        "T": { color: "#a855f7", blocks: [[1,0],[0,1],[1,1],[2,1]] },
        "S": { color: "#00e676", blocks: [[1,0],[2,0],[0,1],[1,1]] },
        "Z": { color: "#ff4757", blocks: [[0,0],[1,0],[1,1],[2,1]] },
        "J": { color: "#1e90ff", blocks: [[0,0],[0,1],[1,1],[2,1]] },
        "L": { color: "#ff9f43", blocks: [[2,0],[0,1],[1,1],[2,1]] }
    })
    readonly property var bagKeys: ["I", "O", "T", "S", "Z", "J", "L"]
    property var bagQueue: []

    readonly property int effectiveSpeed: {
        const base = autoSpeedOnLevel ? level : 1;
        return Math.max(1, Math.min(20, base + manualSpeedOffset));
    }

    readonly property int dropIntervalMs: Math.max(55, Math.round(680 * Math.pow(0.83, effectiveSpeed - 1)))

    // SRS-like wall-kick offsets (supports horizontal + vertical T-spin tucks)
    readonly property var srsKicks: [
        [0, 0], [-1, 0], [1, 0], [0, 1], [-1, 1], [1, 1], [0, -1], [-1, 2], [1, 2], [-2, 0], [2, 0]
    ]

    function emptyBoard() {
        const b = [];
        for (let r = 0; r < rows; r++) {
            const row = [];
            for (let c = 0; c < cols; c++) row.push("");
            b.push(row);
        }
        return b;
    }

    function cloneBlocks(blocks) {
        return blocks.map(p => [p[0], p[1]]);
    }

    function nextFromBag() {
        if (bagQueue.length === 0) {
            const bag = bagKeys.slice();
            for (let i = bag.length - 1; i > 0; i--) {
                const j = Math.floor(Math.random() * (i + 1));
                const tmp = bag[i];
                bag[i] = bag[j];
                bag[j] = tmp;
            }
            bagQueue = bag;
        }
        const t = bagQueue.shift();
        bagQueue = bagQueue;
        return t;
    }

    function makePiece(t) {
        return {
            type: t,
            color: shapes[t].color,
            blocks: cloneBlocks(shapes[t].blocks),
            x: 3,
            y: 0,
            rot: 0
        };
    }

    function collides(testBoard, blocks, px, py) {
        for (const b of blocks) {
            const nx = px + b[0];
            const ny = py + b[1];
            if (nx < 0 || nx >= cols || ny >= rows) return true;
            if (ny >= 0 && testBoard[ny][nx] !== "") return true;
        }
        return false;
    }

    function rotateBlocksCW(blocks, type) {
        if (type === "O") return cloneBlocks(blocks);
        const maxC = (type === "I") ? 3 : 2;
        return blocks.map(p => [maxC - p[1], p[0]]);
    }

    function rotateBlocksCCW(blocks, type) {
        if (type === "O") return cloneBlocks(blocks);
        const maxC = (type === "I") ? 3 : 2;
        return blocks.map(p => [p[1], maxC - p[0]]);
    }

    function computeGhostY() {
        if (!activePiece) return 0;
        let gy = activePiece.y;
        while (!collides(board, activePiece.blocks, activePiece.x, gy + 1))
            gy++;
        return gy;
    }

    function updateFloorState() {
        if (!activePiece) {
            onFloor = false;
            lockTimer.stop();
            return;
        }
        const grounded = collides(board, activePiece.blocks, activePiece.x, activePiece.y + 1);
        onFloor = grounded;
        if (grounded) {
            if (!lockTimer.running) lockTimer.restart();
        } else {
            lockTimer.stop();
        }
    }

    function resetLockIfGrounded() {
        if (onFloor && lockResets < 10) {
            lockResets++;
            lockTimer.restart();
        }
    }

    function showCallout(msg) {
        calloutText = msg;
        calloutTimer.restart();
    }

    function startNewGame() {
        board = emptyBoard();
        bagQueue = [];
        score = 0;
        lines = 0;
        level = 1;
        comboCount = -1;
        backToBack = false;
        manualSpeedOffset = 0;
        holdType = "";
        holdUsed = false;
        paused = false;
        gameOver = false;
        lastMoveWasRotation = false;
        lockResets = 0;
        nextType = nextFromBag();
        spawnNext();
        renderTick++;
    }

    function spawnNext() {
        const p = makePiece(nextType);
        nextType = nextFromBag();
        holdUsed = false;
        lastMoveWasRotation = false;
        lockResets = 0;
        aiPlan = null;
        if (collides(board, p.blocks, p.x, p.y)) {
            activePiece = null;
            gameOver = true;
            lockTimer.stop();
        } else {
            activePiece = p;
            updateFloorState();
            if (autoPlay) planAiMove();
        }
        renderTick++;
    }

    function moveHorizontal(dx) {
        if (!activePiece || paused || gameOver) return false;
        if (!collides(board, activePiece.blocks, activePiece.x + dx, activePiece.y)) {
            activePiece.x += dx;
            lastMoveWasRotation = false;
            updateFloorState();
            resetLockIfGrounded();
            renderTick++;
            return true;
        }
        return false;
    }

    // dir: +1 = Right (CW / X), -1 = Left (CCW / Z)
    function rotateActive(dir) {
        if (!activePiece || paused || gameOver) return false;
        const rot = dir > 0
            ? rotateBlocksCW(activePiece.blocks, activePiece.type)
            : rotateBlocksCCW(activePiece.blocks, activePiece.type);

        for (const k of srsKicks) {
            if (!collides(board, rot, activePiece.x + k[0], activePiece.y + k[1])) {
                activePiece.blocks = rot;
                activePiece.x += k[0];
                activePiece.y += k[1];
                activePiece.rot = (activePiece.rot + (dir > 0 ? 1 : 3)) % 4;
                lastMoveWasRotation = true;
                updateFloorState();
                resetLockIfGrounded();
                renderTick++;
                return true;
            }
        }
        return false;
    }

    // Instant Soft Drop to Floor (Up Arrow): lands on ghostY WITHOUT locking so T-Spins work!
    function instantSoftDrop() {
        if (!activePiece || paused || gameOver) return;
        const gy = computeGhostY();
        const dist = gy - activePiece.y;
        if (dist > 0) {
            activePiece.y = gy;
            score += dist;
            lastMoveWasRotation = false;
            renderTick++;
        }
        updateFloorState();
    }

    function stepDown(fromPlayer) {
        if (!activePiece || paused || gameOver) return false;
        if (!collides(board, activePiece.blocks, activePiece.x, activePiece.y + 1)) {
            activePiece.y += 1;
            if (fromPlayer) score += 1;
            lastMoveWasRotation = false;
            updateFloorState();
            renderTick++;
            return true;
        }
        updateFloorState();
        return false;
    }

    function hardDrop() {
        if (!activePiece || paused || gameOver) return;
        let dropped = 0;
        while (!collides(board, activePiece.blocks, activePiece.x, activePiece.y + 1)) {
            activePiece.y += 1;
            dropped++;
        }
        if (dropped > 0) lastMoveWasRotation = false;
        score += dropped * 2;
        lockPiece();
    }

    function holdPiece() {
        if (!activePiece || paused || gameOver || holdUsed) return;
        const curType = activePiece.type;
        lockTimer.stop();
        if (holdType === "") {
            holdType = curType;
            spawnNext();
        } else {
            const swap = holdType;
            holdType = curType;
            const p = makePiece(swap);
            lastMoveWasRotation = false;
            lockResets = 0;
            if (collides(board, p.blocks, p.x, p.y)) {
                gameOver = true;
                activePiece = null;
            } else {
                activePiece = p;
                updateFloorState();
                if (autoPlay) planAiMove();
            }
        }
        holdUsed = true;
        renderTick++;
    }

    function isTSpinPlacement(testBoard, piece) {
        if (!piece || piece.type !== "T" || !lastMoveWasRotation) return false;
        // 3-corner rule on the 3x3 T bounding box
        const cx = piece.x + 1;
        const cy = piece.y + 1;
        const corners = [[cx - 1, cy - 1], [cx + 1, cy - 1], [cx - 1, cy + 1], [cx + 1, cy + 1]];
        let occupied = 0;
        for (const c of corners) {
            if (c[0] < 0 || c[0] >= cols || c[1] < 0 || c[1] >= rows || testBoard[c[1]][c[0]] !== "")
                occupied++;
        }
        return occupied >= 3;
    }

    function lockPiece() {
        if (!activePiece) return;
        lockTimer.stop();

        const tspin = isTSpinPlacement(board, activePiece);

        for (const b of activePiece.blocks) {
            const nx = activePiece.x + b[0];
            const ny = activePiece.y + b[1];
            if (ny >= 0 && ny < rows && nx >= 0 && nx < cols)
                board[ny][nx] = activePiece.color;
        }

        let cleared = 0;
        const kept = [];
        for (let r = 0; r < rows; r++) {
            if (board[r].every(c => c !== "")) {
                cleared++;
            } else {
                kept.push(board[r]);
            }
        }
        while (kept.length < rows) {
            const emptyRow = [];
            for (let c = 0; c < cols; c++) emptyRow.push("");
            kept.unshift(emptyRow);
        }
        board = kept;

        if (cleared > 0) {
            comboCount++;
            let basePts = 0;
            let label = "";
            if (tspin) {
                const tPts = [0, 800, 1200, 1600];
                basePts = tPts[cleared] || 1600;
                label = cleared === 1 ? "T-SPIN SINGLE!" : (cleared === 2 ? "T-SPIN DOUBLE!" : "T-SPIN TRIPLE!");
            } else {
                const pts = [0, 100, 300, 500, 800];
                basePts = pts[cleared] || 800;
                if (cleared === 4) label = "TETRIS!";
            }

            const isDifficult = tspin || cleared === 4;
            if (isDifficult && backToBack) {
                basePts = Math.round(basePts * 1.5);
                label = "B2B " + label;
            }
            backToBack = isDifficult;

            score += (basePts + Math.max(0, comboCount) * 50) * level;
            lines += cleared;
            level = Math.floor(lines / 10) + 1;
            if (label) showCallout(label);
            else if (comboCount >= 2) showCallout(`${comboCount}x COMBO!`);
        } else {
            comboCount = -1;
            if (tspin) {
                score += 400 * level;
                showCallout("T-SPIN!");
            }
        }
        spawnNext();
    }

    // ================= PRO AUTO-PLAY STRATEGIES =================
    function evaluateBoardForStrategy(sim, clearedCount, pieceType, placedX, placedY, wasRot, strategy) {
        let aggregateHeight = 0;
        let maxHeight = 0;
        let holes = 0;
        let coveredCells = 0;
        let bumpiness = 0;
        let rightWellEmpty = 0;
        const heights = [];

        for (let c = 0; c < cols; c++) {
            let colH = 0;
            let seen = false;
            let blocksAbove = 0;
            for (let r = 0; r < rows; r++) {
                if (sim[r][c] !== "") {
                    if (!seen) {
                        colH = rows - r;
                        seen = true;
                    }
                    blocksAbove++;
                } else if (seen) {
                    holes++;
                    coveredCells += blocksAbove;
                }
            }
            heights.push(colH);
            aggregateHeight += colH;
            if (colH > maxHeight) maxHeight = colH;
        }
        for (let c = 0; c < cols - 1; c++) {
            // In Tetris 4-Line mode, ignore cliff into right well (col 8 -> col 9)
            if (strategy === "tetris" && c === cols - 2) continue;
            bumpiness += Math.abs(heights[c] - heights[c + 1]);
        }

        // Count clean right-well rows for Tetris 4-Line strategy
        for (let r = rows - 1; r >= 0; r--) {
            if (sim[r][cols - 1] === "") rightWellEmpty++;
            else break;
        }

        // Emergency survival reflex: switch weights to downstack if stack gets high
        const effStrat = (maxHeight >= 13) ? "downstack" : strategy;

        if (effStrat === "downstack") {
            return (
                (-0.72 * aggregateHeight) +
                (-0.85 * maxHeight) +
                (1.65 * clearedCount) +
                (-1.25 * holes) +
                (-0.35 * coveredCells) +
                (-0.22 * bumpiness)
            );
        }

        if (effStrat === "tetris") {
            // Preserve col 9 as a 4-line well unless clearing a Tetris or surviving
            const wellBonus = (heights[cols - 1] === 0) ? 1.8 : -2.2 * heights[cols - 1];
            const lineReward = (clearedCount === 4) ? 8.5 : (clearedCount === 1 ? -0.45 : clearedCount * 0.4);
            return (
                (-0.38 * aggregateHeight) +
                lineReward +
                wellBonus +
                (-0.95 * holes) +
                (-0.20 * bumpiness)
            );
        }

        if (effStrat === "tspin") {
            // Reward T-spin clears & T-slot overhangs (3-corner T patterns)
            let tSlotBonus = 0;
            if (pieceType === "T" && wasRot && clearedCount > 0)
                tSlotBonus += clearedCount * 4.5;
            // Detect open T-slot cavities (empty cell with overhang above neighbor)
            for (let r = 2; r < rows - 1; r++) {
                for (let c = 1; c < cols - 1; c++) {
                    if (sim[r][c] === "" && sim[r][c - 1] !== "" && sim[r][c + 1] !== "" && sim[r + 1][c] !== "") {
                        if (sim[r - 1][c] === "" && (sim[r - 1][c - 1] !== "" || sim[r - 1][c + 1] !== ""))
                            tSlotBonus += 0.9;
                    }
                }
            }
            return (
                (-0.44 * aggregateHeight) +
                (1.10 * clearedCount) +
                tSlotBonus +
                (-0.88 * holes) +
                (-0.22 * bumpiness)
            );
        }

        // "balanced" pro stacker
        const bClear = (clearedCount === 4) ? 3.4 : (clearedCount * 0.85);
        return (
            (-0.50 * aggregateHeight) +
            bClear +
            (-0.92 * holes) +
            (-0.20 * bumpiness)
        );
    }

    function bestPlacementForType(pieceType, strategy) {
        let bestScore = -1e9;
        let bestRot = 0;
        let bestX = 3;
        let bestUseTuck = false;

        let blocks = cloneBlocks(shapes[pieceType].blocks);
        const maxRots = (pieceType === "O") ? 1 : 4;

        for (let r = 0; r < maxRots; r++) {
            for (let x = -2; x < cols + 1; x++) {
                if (collides(board, blocks, x, 0)) continue;
                let y = 0;
                while (!collides(board, blocks, x, y + 1)) y++;

                const sim = board.map(row => row.slice());
                let valid = true;
                for (const b of blocks) {
                    const nx = x + b[0];
                    const ny = y + b[1];
                    if (ny < 0 || ny >= rows || nx < 0 || nx >= cols) {
                        valid = false;
                        break;
                    }
                    sim[ny][nx] = "X";
                }
                if (!valid) continue;

                let cleared = 0;
                const filtered = [];
                for (let rr = 0; rr < rows; rr++) {
                    if (sim[rr].every(v => v !== "")) cleared++;
                    else filtered.push(sim[rr]);
                }
                while (filtered.length < rows) {
                    const er = [];
                    for (let cc = 0; cc < cols; cc++) er.push("");
                    filtered.unshift(er);
                }

                const sc = evaluateBoardForStrategy(filtered, cleared, pieceType, x, y, r > 0, strategy);
                if (sc > bestScore) {
                    bestScore = sc;
                    bestRot = r;
                    bestX = x;
                    bestUseTuck = false;
                }
            }
            blocks = rotateBlocksCW(blocks, pieceType);
        }
        return { score: bestScore, rot: bestRot, x: bestX, useTuck: bestUseTuck };
    }

    function planAiMove() {
        if (!activePiece) return;
        const curPlan = bestPlacementForType(activePiece.type, aiStrategy);

        // Pro Hold consideration: swap if held/next piece fits the strategy meaningfully better
        if (!holdUsed) {
            const altType = holdType !== "" ? holdType : nextType;
            const altPlan = bestPlacementForType(altType, aiStrategy);
            if (altPlan.score > curPlan.score + 1.1) {
                holdPiece();
                return;
            }
        }

        aiPlan = { rotRemaining: curPlan.rot, targetX: curPlan.x };
    }

    // Fast pro reflex stepping (bursts rotation + horizontal rolling alignment smoothly)
    function stepAi() {
        if (!autoPlay || !activePiece || paused || gameOver) return;
        if (!aiPlan) planAiMove();
        if (!aiPlan) return;

        if (aiPlan.rotRemaining > 0) {
            rotateActive(1);
            aiPlan.rotRemaining--;
            return;
        }
        if (activePiece.x < aiPlan.targetX) {
            if (!moveHorizontal(1)) hardDrop();
            return;
        }
        if (activePiece.x > aiPlan.targetX) {
            if (!moveHorizontal(-1)) hardDrop();
            return;
        }
        hardDrop();
    }

    Component.onCompleted: startNewGame()

    Timer {
        id: gravityTimer
        interval: gameRoot.dropIntervalMs
        running: gameRoot.visible && !gameRoot.paused && !gameRoot.gameOver
        repeat: true
        onTriggered: gameRoot.stepDown(false)
    }

    Timer {
        id: lockTimer
        interval: 450
        repeat: false
        onTriggered: gameRoot.lockPiece()
    }

    Timer {
        id: calloutTimer
        interval: 1400
        repeat: false
        onTriggered: gameRoot.calloutText = ""
    }

    // Fast pro reflex AI timer (bursts rapidly in rolling mode)
    Timer {
        id: aiTimer
        interval: gameRoot.rollingMode
            ? Math.max(18, Math.round(gameRoot.dropIntervalMs / 9))
            : Math.max(40, Math.round(gameRoot.dropIntervalMs / 4))
        running: gameRoot.visible && gameRoot.autoPlay && !gameRoot.paused && !gameRoot.gameOver
        repeat: true
        onTriggered: gameRoot.stepAi()
    }

    // Rolling / fast-reflex horizontal repeat (DAS -> ARR)
    Timer {
        id: dasTimer
        interval: gameRoot.rollingMode ? 85 : 135
        repeat: false
        onTriggered: if (gameRoot.heldDir !== 0) arrTimer.start()
    }

    Timer {
        id: arrTimer
        interval: gameRoot.rollingMode ? 22 : 42
        repeat: true
        onTriggered: {
            if (gameRoot.heldDir !== 0)
                gameRoot.moveHorizontal(gameRoot.heldDir);
            else
                stop();
        }
    }

    Keys.onPressed: event => {
        if (event.isAutoRepeat) {
            // Allow down soft-drop repeat, let DAS/ARR handle crisp left/right rolling
            if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                stepDown(true); event.accepted = true;
            }
            return;
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
            heldDir = -1;
            moveHorizontal(-1);
            dasTimer.restart();
            arrTimer.stop();
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
            heldDir = 1;
            moveHorizontal(1);
            dasTimer.restart();
            arrTimer.stop();
            event.accepted = true;
        } else if (event.key === Qt.Key_Z) {
            rotateActive(-1); event.accepted = true; // Rotate Left (CCW)
        } else if (event.key === Qt.Key_X) {
            rotateActive(1); event.accepted = true;  // Rotate Right (CW)
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
            instantSoftDrop(); event.accepted = true; // Instant Soft Drop to Floor (for T-Spins!)
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
            stepDown(true); event.accepted = true;
        } else if (event.key === Qt.Key_Space) {
            hardDrop(); event.accepted = true;
        } else if (event.key === Qt.Key_C) {
            holdPiece(); event.accepted = true;
        } else if (event.key === Qt.Key_P) {
            paused = !paused; event.accepted = true;
        } else if (event.key === Qt.Key_R) {
            startNewGame(); event.accepted = true;
        } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
            manualSpeedOffset = Math.min(14, manualSpeedOffset + 1); event.accepted = true;
        } else if (event.key === Qt.Key_Minus) {
            manualSpeedOffset = Math.max(-5, manualSpeedOffset - 1); event.accepted = true;
        }
    }

    Keys.onReleased: event => {
        if (event.isAutoRepeat) return;
        if ((event.key === Qt.Key_Left || event.key === Qt.Key_A) && heldDir === -1) {
            heldDir = 0; dasTimer.stop(); arrTimer.stop();
        } else if ((event.key === Qt.Key_Right || event.key === Qt.Key_D) && heldDir === 1) {
            heldDir = 0; dasTimer.stop(); arrTimer.stop();
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 14

        // LEFT: Tetris Playfield
        Rectangle {
            id: playfieldFrame
            Layout.fillHeight: true
            Layout.preferredWidth: Math.floor((height - 8) / 2) + 8
            Layout.alignment: Qt.AlignVCenter
            radius: 14
            color: "#080c12"
            border.width: 1.5
            border.color: Theme.glassBorder

            readonly property int cellSize: Math.floor((height - 8) / gameRoot.rows)

            Grid {
                id: grid
                anchors.centerIn: parent
                columns: gameRoot.cols
                rows: gameRoot.rows
                spacing: 1

                readonly property int tick: gameRoot.renderTick
                readonly property int ghostY: gameRoot.computeGhostY()

                Repeater {
                    model: gameRoot.cols * gameRoot.rows
                    delegate: Rectangle {
                        required property int index
                        readonly property int r: Math.floor(index / gameRoot.cols)
                        readonly property int c: index % gameRoot.cols
                        readonly property int _t: grid.tick

                        readonly property string cellColor: {
                            const _ = _t;
                            if (gameRoot.activePiece) {
                                for (const b of gameRoot.activePiece.blocks) {
                                    if (gameRoot.activePiece.x + b[0] === c && gameRoot.activePiece.y + b[1] === r)
                                        return gameRoot.activePiece.color;
                                }
                            }
                            if (gameRoot.board.length === gameRoot.rows)
                                return gameRoot.board[r][c] || "";
                            return "";
                        }

                        readonly property bool isGhost: {
                            const _ = _t;
                            if (cellColor !== "" || !gameRoot.activePiece) return false;
                            for (const b of gameRoot.activePiece.blocks) {
                                if (gameRoot.activePiece.x + b[0] === c && grid.ghostY + b[1] === r)
                                    return true;
                            }
                            return false;
                        }

                        width: playfieldFrame.cellSize - 1
                        height: playfieldFrame.cellSize - 1
                        radius: 3
                        color: cellColor !== ""
                            ? cellColor
                            : (isGhost ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20) : "#0f1520")
                        border.width: isGhost ? 1 : 0
                        border.color: isGhost ? Theme.primary : "transparent"
                    }
                }
            }

            // Live T-Spin / Tetris / Combo Callout Banner
            Rectangle {
                visible: gameRoot.calloutText !== ""
                anchors.top: parent.top
                anchors.topMargin: 14
                anchors.horizontalCenter: parent.horizontalCenter
                width: calloutLbl.implicitWidth + 20
                height: 28
                radius: 14
                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.90)
                Text {
                    id: calloutLbl
                    anchors.centerIn: parent
                    text: gameRoot.calloutText
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.bold: true
                    color: "#0d1117"
                }
            }

            // Pause / Game Over Overlay
            Rectangle {
                visible: gameRoot.paused || gameRoot.gameOver
                anchors.fill: parent
                radius: 14
                color: Qt.rgba(0.03, 0.05, 0.08, 0.82)
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: gameRoot.gameOver ? "GAME OVER" : "PAUSED"
                        font.family: Theme.fontFamily
                        font.pixelSize: 20
                        font.bold: true
                        color: gameRoot.gameOver ? Theme.danger : Theme.primary
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: 34
                        radius: 10
                        color: Theme.primary
                        Text {
                            anchors.centerIn: parent
                            text: gameRoot.gameOver ? "Play Again" : "Resume"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                            color: "#0d1117"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (gameRoot.gameOver) gameRoot.startNewGame();
                                else gameRoot.paused = false;
                                gameRoot.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // RIGHT: Stats, Pro Strategy Picker, Speed/Rolling Controls & Emulator Pad
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Stats + Next/Hold Previews
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 84
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.04)
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "SCORE"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                            Item { Layout.fillWidth: true }
                            Text { text: String(gameRoot.score); font.family: Theme.fontFamily; font.pixelSize: 12; font.bold: true; color: Theme.primary }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "LINES"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                            Item { Layout.fillWidth: true }
                            Text { text: String(gameRoot.lines); font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.fg }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "LEVEL"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted }
                            Item { Layout.fillWidth: true }
                            Text { text: String(gameRoot.level); font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.secondary }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 86
                    Layout.preferredHeight: 84
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.04)
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 2
                        Text { Layout.alignment: Qt.AlignHCenter; text: "NEXT"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Grid {
                                anchors.centerIn: parent
                                columns: 4; rows: 2; spacing: 2
                                Repeater {
                                    model: 8
                                    delegate: Rectangle {
                                        required property int index
                                        readonly property int cx: index % 4
                                        readonly property int cy: Math.floor(index / 4)
                                        readonly property var shapeObj: gameRoot.shapes[gameRoot.nextType]
                                        readonly property bool filled: shapeObj.blocks.some(b => b[0] === cx && b[1] === cy)
                                        width: 11; height: 11; radius: 3
                                        color: filled ? shapeObj.color : "transparent"
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 86
                    Layout.preferredHeight: 84
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.04)
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 2
                        Text { Layout.alignment: Qt.AlignHCenter; text: "HOLD"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted }
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Grid {
                                visible: gameRoot.holdType !== ""
                                anchors.centerIn: parent
                                columns: 4; rows: 2; spacing: 2
                                Repeater {
                                    model: 8
                                    delegate: Rectangle {
                                        required property int index
                                        readonly property int cx: index % 4
                                        readonly property int cy: Math.floor(index / 4)
                                        readonly property var shapeObj: gameRoot.shapes[gameRoot.holdType] || gameRoot.shapes["T"]
                                        readonly property bool filled: gameRoot.holdType !== "" && shapeObj.blocks.some(b => b[0] === cx && b[1] === cy)
                                        width: 11; height: 11; radius: 3
                                        color: filled ? shapeObj.color : "transparent"
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Pro Auto-Play + Strategy Selector + Rolling & Speed Controls
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 118
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.04)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 6

                    // Top row: Auto-Play, Rolling Reflexes, Auto-Speed
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 8
                            color: gameRoot.autoPlay ? Theme.success : Qt.rgba(1, 1, 1, 0.07)
                            Text {
                                anchors.centerIn: parent
                                text: gameRoot.autoPlay ? "󰚩 Auto: ON" : "󰚩 Auto: OFF"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                color: gameRoot.autoPlay ? "#0d1117" : Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    gameRoot.autoPlay = !gameRoot.autoPlay;
                                    if (gameRoot.autoPlay) gameRoot.planAiMove();
                                    gameRoot.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 8
                            color: gameRoot.rollingMode ? Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.24) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: gameRoot.rollingMode ? 1 : 0
                            border.color: Theme.tertiary
                            Text {
                                anchors.centerIn: parent
                                text: gameRoot.rollingMode ? "󰓅 Rolling: PRO" : "󰓅 Rolling: STD"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: gameRoot.rollingMode
                                color: gameRoot.rollingMode ? Theme.tertiary : Theme.fgMuted
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    gameRoot.rollingMode = !gameRoot.rollingMode;
                                    gameRoot.forceActiveFocus();
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 8
                            color: gameRoot.autoSpeedOnLevel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.24) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: gameRoot.autoSpeedOnLevel ? 1 : 0
                            border.color: Theme.primary
                            Text {
                                anchors.centerIn: parent
                                text: gameRoot.autoSpeedOnLevel ? " LvlSpd: ON" : " LvlSpd: OFF"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: gameRoot.autoSpeedOnLevel
                                color: gameRoot.autoSpeedOnLevel ? Theme.primary : Theme.fgMuted
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    gameRoot.autoSpeedOnLevel = !gameRoot.autoSpeedOnLevel;
                                    gameRoot.forceActiveFocus();
                                }
                            }
                        }
                    }

                    // Middle row: Pro Auto-Play Strategy Selector
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Text {
                            text: "AI:"
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fgMuted
                        }
                        Repeater {
                            model: [
                                { id: "tetris", label: "4-Line Well" },
                                { id: "tspin", label: "T-Spin" },
                                { id: "balanced", label: "Balanced" },
                                { id: "downstack", label: "Cheese/Fast" }
                            ]
                            delegate: Rectangle {
                                id: stratBtn
                                required property var modelData
                                readonly property bool active: gameRoot.aiStrategy === modelData.id
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: 7
                                color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                                Text {
                                    anchors.centerIn: parent
                                    text: stratBtn.modelData.label
                                    font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: stratBtn.active
                                    color: stratBtn.active ? "#0d1117" : Theme.fg
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        gameRoot.aiStrategy = stratBtn.modelData.id;
                                        if (gameRoot.autoPlay) gameRoot.planAiMove();
                                        gameRoot.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Bottom row: Speed - / +
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text {
                            text: `Speed: ${gameRoot.effectiveSpeed}x (${gameRoot.dropIntervalMs}ms)`
                            font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.secondary
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredWidth: 68; Layout.preferredHeight: 24; radius: 7
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "− Slow"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    gameRoot.manualSpeedOffset = Math.max(-5, gameRoot.manualSpeedOffset - 1);
                                    gameRoot.forceActiveFocus();
                                }
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 68; Layout.preferredHeight: 24; radius: 7
                            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                            Text { anchors.centerIn: parent; text: "+ Fast"; font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true; color: Theme.primary }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    gameRoot.manualSpeedOffset = Math.min(14, gameRoot.manualSpeedOffset + 1);
                                    gameRoot.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }

            // Emulator Controller Deck (D-Pad + Z/X Rotate + Instant Floor Soft Drop)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(0, 0, 0, 0.28)
                border.width: 1
                border.color: Theme.glassMutedBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 12

                    // Left: Pro D-Pad (Up = Instant Soft Drop to Floor!)
                    GridLayout {
                        columns: 3
                        rows: 3
                        columnSpacing: 5
                        rowSpacing: 5
                        Layout.alignment: Qt.AlignVCenter

                        Item { Layout.preferredWidth: 44; Layout.preferredHeight: 44 }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                            color: upM.pressed ? Theme.tertiary : Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.18)
                            border.width: 1; border.color: Theme.tertiary
                            Text { anchors.centerIn: parent; text: "⤓"; font.pixelSize: 16; font.bold: true; color: upM.pressed ? "#0d1117" : Theme.tertiary }
                            MouseArea { id: upM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.instantSoftDrop(); gameRoot.forceActiveFocus(); } }
                        }
                        Item { Layout.preferredWidth: 44; Layout.preferredHeight: 44 }

                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                            color: leftM.pressed ? Theme.primary : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "◀"; font.pixelSize: 15; color: leftM.pressed ? "#0d1117" : Theme.fg }
                            MouseArea {
                                id: leftM
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: {
                                    gameRoot.heldDir = -1;
                                    gameRoot.moveHorizontal(-1);
                                    dasTimer.restart();
                                    gameRoot.forceActiveFocus();
                                }
                                onReleased: { gameRoot.heldDir = 0; dasTimer.stop(); arrTimer.stop(); }
                            }
                        }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                            color: Qt.rgba(1, 1, 1, 0.03)
                            Text { anchors.centerIn: parent; text: "●"; font.pixelSize: 10; color: Theme.fgMuted }
                        }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                            color: rightM.pressed ? Theme.primary : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "▶"; font.pixelSize: 15; color: rightM.pressed ? "#0d1117" : Theme.fg }
                            MouseArea {
                                id: rightM
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onPressed: {
                                    gameRoot.heldDir = 1;
                                    gameRoot.moveHorizontal(1);
                                    dasTimer.restart();
                                    gameRoot.forceActiveFocus();
                                }
                                onReleased: { gameRoot.heldDir = 0; dasTimer.stop(); arrTimer.stop(); }
                            }
                        }

                        Item { Layout.preferredWidth: 44; Layout.preferredHeight: 44 }
                        Rectangle {
                            Layout.preferredWidth: 44; Layout.preferredHeight: 44; radius: 10
                            color: downM.pressed ? Theme.primary : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "▼"; font.pixelSize: 15; color: downM.pressed ? "#0d1117" : Theme.fg }
                            MouseArea { id: downM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.stepDown(true); gameRoot.forceActiveFocus(); } }
                        }
                        Item { Layout.preferredWidth: 44; Layout.preferredHeight: 44 }
                    }

                    Item { Layout.fillWidth: true }

                    // Right: Z/X Rotate + Drop/Hold/Pause/Reset
                    GridLayout {
                        columns: 2
                        rowSpacing: 7
                        columnSpacing: 7
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 42; radius: 10
                            color: rotLM.pressed ? Theme.primary : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                            border.width: 1; border.color: Theme.primary
                            Text { anchors.centerIn: parent; text: "↺ Z (CCW)"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: rotLM.pressed ? "#0d1117" : Theme.fg }
                            MouseArea { id: rotLM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.rotateActive(-1); gameRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 42; radius: 10
                            color: rotRM.pressed ? Theme.primary : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)
                            border.width: 1; border.color: Theme.primary
                            Text { anchors.centerIn: parent; text: "↻ X (CW)"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: rotRM.pressed ? "#0d1117" : Theme.fg }
                            MouseArea { id: rotRM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.rotateActive(1); gameRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 42; radius: 10
                            color: dropM.pressed ? Theme.secondary : Theme.primary
                            Text { anchors.centerIn: parent; text: "DROP"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: "#0d1117" }
                            MouseArea { id: dropM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.hardDrop(); gameRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 42; radius: 10
                            color: holdM.pressed ? Theme.primary : Qt.rgba(1, 1, 1, 0.10)
                            Text { anchors.centerIn: parent; text: "HOLD (C)"; font.family: Theme.fontFamily; font.pixelSize: 11; font.bold: true; color: Theme.fg }
                            MouseArea { id: holdM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.holdPiece(); gameRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 36; radius: 10
                            color: gameRoot.paused ? Theme.warning : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: gameRoot.paused ? "RESUME" : "PAUSE"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: gameRoot.paused ? "#0d1117" : Theme.fg }
                            MouseArea { id: pauseM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.paused = !gameRoot.paused; gameRoot.forceActiveFocus(); } }
                        }
                        Rectangle {
                            Layout.preferredWidth: 94; Layout.preferredHeight: 36; radius: 10
                            color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22)
                            border.width: 1; border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.50)
                            Text { anchors.centerIn: parent; text: "RESET"; font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.danger }
                            MouseArea { id: resetM; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { gameRoot.startNewGame(); gameRoot.forceActiveFocus(); } }
                        }
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "Z: RotL • X: RotR • ↑: Floor SoftDrop (T-Spin) • Space: HardDrop • C: Hold"
                font.family: Theme.fontFamily
                font.pixelSize: 9
                color: Theme.fgMuted
            }
        }
    }
}
