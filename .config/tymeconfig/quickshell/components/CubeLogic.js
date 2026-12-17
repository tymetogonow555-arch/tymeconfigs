.pragma library

// 3x3x3 Cubie-based Engine, csTimer Default Keybinds, Scramble Generator, and WCA Statistics

const FACE_COLORS_SCHEMES = {
    wca: {
        U: "#f8fafc",
        D: "#facc15",
        F: "#22c55e",
        B: "#2563eb",
        R: "#ef4444",
        L: "#f97316",
        plastic: "#10141c"
    },
    contrast: {
        U: "#ffffff",
        D: "#ffe600",
        F: "#00e676",
        B: "#0091ff",
        R: "#ff1744",
        L: "#ff9100",
        plastic: "#090c12"
    },
    neon: {
        U: "#e2e8f0",
        D: "#fde047",
        F: "#2dd4bf",
        B: "#38bdf8",
        R: "#fb7185",
        L: "#fb923c",
        plastic: "#0a0e17"
    }
};

// Every move mapped to axis, layer predicate, and quarter-turn steps (right-hand rule around +axis).
// Coordinate system: +x = R, +y = U, +z = F.
// dir = -1 means -90 deg (clockwise when looking from +axis toward origin).
const MOVE_SPECS = {
    "R":   { axis: "x", layer: c => c.x === 1,  steps: -1, isRotation: false },
    "R'":  { axis: "x", layer: c => c.x === 1,  steps:  1, isRotation: false },
    "R2":  { axis: "x", layer: c => c.x === 1,  steps:  2, isRotation: false },
    "L":   { axis: "x", layer: c => c.x === -1, steps:  1, isRotation: false },
    "L'":  { axis: "x", layer: c => c.x === -1, steps: -1, isRotation: false },
    "L2":  { axis: "x", layer: c => c.x === -1, steps:  2, isRotation: false },
    "U":   { axis: "y", layer: c => c.y === 1,  steps: -1, isRotation: false },
    "U'":  { axis: "y", layer: c => c.y === 1,  steps:  1, isRotation: false },
    "U2":  { axis: "y", layer: c => c.y === 1,  steps:  2, isRotation: false },
    "D":   { axis: "y", layer: c => c.y === -1, steps:  1, isRotation: false },
    "D'":  { axis: "y", layer: c => c.y === -1, steps: -1, isRotation: false },
    "D2":  { axis: "y", layer: c => c.y === -1, steps:  2, isRotation: false },
    "F":   { axis: "z", layer: c => c.z === 1,  steps: -1, isRotation: false },
    "F'":  { axis: "z", layer: c => c.z === 1,  steps:  1, isRotation: false },
    "F2":  { axis: "z", layer: c => c.z === 1,  steps:  2, isRotation: false },
    "B":   { axis: "z", layer: c => c.z === -1, steps:  1, isRotation: false },
    "B'":  { axis: "z", layer: c => c.z === -1, steps: -1, isRotation: false },
    "B2":  { axis: "z", layer: c => c.z === -1, steps:  2, isRotation: false },

    // Wide moves
    "Rw":  { axis: "x", layer: c => c.x >= 0,   steps: -1, isRotation: false },
    "Rw'": { axis: "x", layer: c => c.x >= 0,   steps:  1, isRotation: false },
    "Rw2": { axis: "x", layer: c => c.x >= 0,   steps:  2, isRotation: false },
    "Lw":  { axis: "x", layer: c => c.x <= 0,   steps:  1, isRotation: false },
    "Lw'": { axis: "x", layer: c => c.x <= 0,   steps: -1, isRotation: false },
    "Lw2": { axis: "x", layer: c => c.x <= 0,   steps:  2, isRotation: false },
    "Uw":  { axis: "y", layer: c => c.y >= 0,   steps: -1, isRotation: false },
    "Uw'": { axis: "y", layer: c => c.y >= 0,   steps:  1, isRotation: false },
    "Uw2": { axis: "y", layer: c => c.y >= 0,   steps:  2, isRotation: false },
    "Dw":  { axis: "y", layer: c => c.y <= 0,   steps:  1, isRotation: false },
    "Dw'": { axis: "y", layer: c => c.y <= 0,   steps: -1, isRotation: false },
    "Dw2": { axis: "y", layer: c => c.y <= 0,   steps:  2, isRotation: false },
    "Fw":  { axis: "z", layer: c => c.z >= 0,   steps: -1, isRotation: false },
    "Fw'": { axis: "z", layer: c => c.z >= 0,   steps:  1, isRotation: false },
    "Fw2": { axis: "z", layer: c => c.z >= 0,   steps:  2, isRotation: false },
    "Bw":  { axis: "z", layer: c => c.z <= 0,   steps:  1, isRotation: false },
    "Bw'": { axis: "z", layer: c => c.z <= 0,   steps: -1, isRotation: false },
    "Bw2": { axis: "z", layer: c => c.z <= 0,   steps:  2, isRotation: false },

    // Slice moves (WCA: M follows L, E follows D, S follows F)
    "M":   { axis: "x", layer: c => c.x === 0,  steps:  1, isRotation: false },
    "M'":  { axis: "x", layer: c => c.x === 0,  steps: -1, isRotation: false },
    "M2":  { axis: "x", layer: c => c.x === 0,  steps:  2, isRotation: false },
    "E":   { axis: "y", layer: c => c.y === 0,  steps:  1, isRotation: false },
    "E'":  { axis: "y", layer: c => c.y === 0,  steps: -1, isRotation: false },
    "E2":  { axis: "y", layer: c => c.y === 0,  steps:  2, isRotation: false },
    "S":   { axis: "z", layer: c => c.z === 0,  steps: -1, isRotation: false },
    "S'":  { axis: "z", layer: c => c.z === 0,  steps:  1, isRotation: false },
    "S2":  { axis: "z", layer: c => c.z === 0,  steps:  2, isRotation: false },

    // Whole-cube rotations (do not start timer during inspection)
    "x":   { axis: "x", layer: () => true,      steps: -1, isRotation: true },
    "x'":  { axis: "x", layer: () => true,      steps:  1, isRotation: true },
    "x2":  { axis: "x", layer: () => true,      steps:  2, isRotation: true },
    "y":   { axis: "y", layer: () => true,      steps: -1, isRotation: true },
    "y'":  { axis: "y", layer: () => true,      steps:  1, isRotation: true },
    "y2":  { axis: "y", layer: () => true,      steps:  2, isRotation: true },
    "z":   { axis: "z", layer: () => true,      steps: -1, isRotation: true },
    "z'":  { axis: "z", layer: () => true,      steps:  1, isRotation: true },
    "z2":  { axis: "z", layer: () => true,      steps:  2, isRotation: true }
};

// Lowercase aliases (r, l, u, d, f, b -> Rw, Lw, Uw, Dw, Fw, Bw)
function normalizeMove(token) {
    if (!token) return "";
    const t = String(token).trim();
    const map = {
        "r": "Rw", "r'": "Rw'", "r2": "Rw2",
        "l": "Lw", "l'": "Lw'", "l2": "Lw2",
        "u": "Uw", "u'": "Uw'", "u2": "Uw2",
        "d": "Dw", "d'": "Dw'", "d2": "Dw2",
        "f": "Fw", "f'": "Fw'", "f2": "Fw2",
        "b": "Bw", "b'": "Bw'", "b2": "Bw2"
    };
    return map[t] || t;
}

// csTimer virtual cube keymap + full coverage for every single move + timer actions.
// Primary binds match csTimer's virtual cube keyboard layout 1:1.
const CSTIMER_DEFAULT_BINDS = {
    // Face moves (csTimer exact defaults)
    "R":  "I",
    "R'": "K",
    "R2": "Shift+I",
    "U":  "J",
    "U'": "F",
    "U2": "Shift+J",
    "F":  "H",
    "F'": "G",
    "F2": "Shift+H",
    "L":  "D",
    "L'": "E",
    "L2": "Shift+D",
    "D":  "S",
    "D'": "L",
    "D2": "Shift+S",
    "B":  "W",
    "B'": "O",
    "B2": "Shift+W",

    // Wide moves (csTimer exact defaults for Rw/Lw/Uw/Dw + non-conflicting keys for Fw/Bw)
    "Rw":  "U",
    "Rw'": "M",
    "Rw2": "Shift+U",
    "Lw":  "V",
    "Lw'": "R",
    "Lw2": "Shift+V",
    "Uw":  ",",
    "Uw'": "C",
    "Uw2": "Shift+C",
    "Dw":  "Z",
    "Dw'": "/",
    "Dw2": "Shift+Z",
    "Fw":  "7",
    "Fw'": "8",
    "Fw2": "Shift+7",
    "Bw":  "9",
    "Bw'": "0",
    "Bw2": "Shift+9",

    // Slice moves (csTimer exact defaults for M/M' + non-conflicting keys for E/S)
    "M":   "X",
    "M'":  "5",
    "M2":  "Shift+X",
    "E":   "3",
    "E'":  "4",
    "E2":  "Shift+3",
    "S":   "1",
    "S'":  "2",
    "S2":  "Shift+1",

    // Cube rotations (csTimer exact defaults)
    "x":   "Y",
    "x'":  "N",
    "x2":  "Shift+Y",
    "y":   ";",
    "y'":  "A",
    "y2":  "Shift+A",
    "z":   "P",
    "z'":  "Q",
    "z2":  "Shift+P",

    // Timer & Session actions
    "TIMER_TOGGLE": "Space",
    "NEW_SCRAMBLE": "Alt+N",
    "RESET_CUBE":   "Backspace",
    "PENALTY_P2":   "Alt+2",
    "PENALTY_DNF":  "Alt+D"
};

// Secondary csTimer duplicate keys (csTimer maps T=Y=x, B=N=x', 6=5=M', .=M)
const CSTIMER_ALIAS_BINDS = {
    "T": "x",
    "B": "x'",
    "6": "M'",
    ".": "M"
};

const BIND_GROUPS = [
    {
        title: "Face Turns (csTimer)",
        moves: ["R", "R'", "R2", "U", "U'", "U2", "F", "F'", "F2", "L", "L'", "L2", "D", "D'", "D2", "B", "B'", "B2"]
    },
    {
        title: "Wide Moves",
        moves: ["Rw", "Rw'", "Rw2", "Lw", "Lw'", "Lw2", "Uw", "Uw'", "Uw2", "Dw", "Dw'", "Dw2", "Fw", "Fw'", "Fw2", "Bw", "Bw'", "Bw2"]
    },
    {
        title: "Slice Moves",
        moves: ["M", "M'", "M2", "E", "E'", "E2", "S", "S'", "S2"]
    },
    {
        title: "Cube Rotations",
        moves: ["x", "x'", "x2", "y", "y'", "y2", "z", "z'", "z2"]
    },
    {
        title: "Timer & Controls",
        moves: ["TIMER_TOGGLE", "NEW_SCRAMBLE", "RESET_CUBE", "PENALTY_P2", "PENALTY_DNF"]
    }
];

function defaultBindsCopy() {
    const out = {};
    for (const k of Object.keys(CSTIMER_DEFAULT_BINDS)) {
        out[k] = CSTIMER_DEFAULT_BINDS[k];
    }
    return out;
}

function createSolvedCube() {
    const cubies = [];
    for (let x = -1; x <= 1; x++) {
        for (let y = -1; y <= 1; y++) {
            for (let z = -1; z <= 1; z++) {
                if (x === 0 && y === 0 && z === 0) continue;
                cubies.push({
                    x: x,
                    y: y,
                    z: z,
                    stickers: {
                        px: x === 1 ? "R" : "",
                        nx: x === -1 ? "L" : "",
                        py: y === 1 ? "U" : "",
                        ny: y === -1 ? "D" : "",
                        pz: z === 1 ? "F" : "",
                        nz: z === -1 ? "B" : ""
                    }
                });
            }
        }
    }
    return cubies;
}

function cloneCube(cubies) {
    return cubies.map(c => ({
        x: c.x,
        y: c.y,
        z: c.z,
        stickers: {
            px: c.stickers.px,
            nx: c.stickers.nx,
            py: c.stickers.py,
            ny: c.stickers.ny,
            pz: c.stickers.pz,
            nz: c.stickers.nz
        }
    }));
}

// Rotate one cubie by +1 (CCW/+90deg) or -1 (CW/-90deg) around axis using right-hand rule.
function rotateCubie90(c, axis, dir) {
    const s = c.stickers;
    if (axis === "x") {
        // +x: (y, z) -> dir=+1: (-z, y), dir=-1: (z, -y)
        const ny = dir > 0 ? -c.z : c.z;
        const nz = dir > 0 ? c.y : -c.y;
        c.y = ny;
        c.z = nz;
        if (dir > 0) {
            const oldPy = s.py;
            s.py = s.nz; s.nz = s.ny; s.ny = s.pz; s.pz = oldPy;
        } else {
            const oldPy = s.py;
            s.py = s.pz; s.pz = s.ny; s.ny = s.nz; s.nz = oldPy;
        }
    } else if (axis === "y") {
        // +y: (x, z) -> dir=+1: (z, -x), dir=-1: (-z, x)
        const nx = dir > 0 ? c.z : -c.z;
        const nz = dir > 0 ? -c.x : c.x;
        c.x = nx;
        c.z = nz;
        if (dir > 0) {
            const oldPx = s.px;
            s.px = s.pz; s.pz = s.nx; s.nx = s.nz; s.nz = oldPx;
        } else {
            const oldPx = s.px;
            s.px = s.nz; s.nz = s.nx; s.nx = s.pz; s.pz = oldPx;
        }
    } else if (axis === "z") {
        // +z: (x, y) -> dir=+1: (-y, x), dir=-1: (y, -x)
        const nx = dir > 0 ? -c.y : c.y;
        const ny = dir > 0 ? c.x : -c.x;
        c.x = nx;
        c.y = ny;
        if (dir > 0) {
            const oldPx = s.px;
            s.px = s.ny; s.ny = s.nx; s.nx = s.py; s.py = oldPx;
        } else {
            const oldPx = s.px;
            s.px = s.py; s.py = s.nx; s.nx = s.ny; s.ny = oldPx;
        }
    }
}

function applyMoveInPlace(cubies, moveToken) {
    const norm = normalizeMove(moveToken);
    const spec = MOVE_SPECS[norm];
    if (!spec) return false;
    const count = Math.abs(spec.steps);
    const dir = spec.steps >= 0 ? 1 : -1;
    for (const c of cubies) {
        if (spec.layer(c)) {
            for (let i = 0; i < count; i++) {
                rotateCubie90(c, spec.axis, dir);
            }
        }
    }
    return true;
}

function applyMoveSequence(cubies, seqStr) {
    const out = cloneCube(cubies);
    if (!seqStr) return out;
    const tokens = String(seqStr).trim().split(/\s+/).filter(Boolean);
    for (const tok of tokens) {
        applyMoveInPlace(out, tok);
    }
    return out;
}

function isCubeSolved(cubies) {
    if (!cubies || cubies.length !== 26) return false;
    const faces = [
        { check: c => c.y === 1,  key: "py" },
        { check: c => c.y === -1, key: "ny" },
        { check: c => c.z === 1,  key: "pz" },
        { check: c => c.z === -1, key: "nz" },
        { check: c => c.x === 1,  key: "px" },
        { check: c => c.x === -1, key: "nx" }
    ];
    const seen = {};
    for (const f of faces) {
        let color = "";
        for (const c of cubies) {
            if (!f.check(c)) continue;
            const st = c.stickers[f.key];
            if (!st) return false;
            if (!color) color = st;
            else if (st !== color) return false;
        }
        if (!color || seen[color]) return false;
        seen[color] = true;
    }
    return true;
}

// Returns 3x3 sticker arrays for each face (row-major top-to-bottom, left-to-right as unfolded in WCA/csTimer net)
function getFaceGrids(cubies) {
    const grid = { U: [], D: [], F: [], B: [], R: [], L: [] };
    const find = (x, y, z) => cubies.find(c => c.x === x && c.y === y && c.z === z);

    // U: z from -1..1 (back to front), x from -1..1 (left to right)
    for (let z = -1; z <= 1; z++) {
        for (let x = -1; x <= 1; x++) grid.U.push(find(x, 1, z).stickers.py);
    }
    // D: z from 1..-1 (front to back), x from -1..1 (left to right)
    for (let z = 1; z >= -1; z--) {
        for (let x = -1; x <= 1; x++) grid.D.push(find(x, -1, z).stickers.ny);
    }
    // F: y from 1..-1 (top to bottom), x from -1..1 (left to right)
    for (let y = 1; y >= -1; y--) {
        for (let x = -1; x <= 1; x++) grid.F.push(find(x, y, 1).stickers.pz);
    }
    // B: y from 1..-1 (top to bottom), x from 1..-1 (right to left when looking at B)
    for (let y = 1; y >= -1; y--) {
        for (let x = 1; x >= -1; x--) grid.B.push(find(x, y, -1).stickers.nz);
    }
    // R: y from 1..-1, z from 1..-1 (front to back)
    for (let y = 1; y >= -1; y--) {
        for (let z = 1; z >= -1; z--) grid.R.push(find(1, y, z).stickers.px);
    }
    // L: y from 1..-1, z from -1..1 (back to front)
    for (let y = 1; y >= -1; y--) {
        for (let z = -1; z <= 1; z++) grid.L.push(find(-1, y, z).stickers.nx);
    }
    return grid;
}

function generateScramble(scrambleType) {
    const mods = ["", "'", "2"];
    if (scrambleType === "2gen") {
        const faces = ["R", "U"];
        let last = "";
        const moves = [];
        for (let i = 0; i < 20; i++) {
            const f = last === "R" ? "U" : (last === "U" ? "R" : faces[Math.floor(Math.random() * 2)]);
            last = f;
            moves.push(f + mods[Math.floor(Math.random() * 3)]);
        }
        return moves.join(" ");
    }

    if (scrambleType === "ll") {
        // Random Last-Layer setup using common PLL/OLL-mixing commutators & AUF
        const algs = [
            "R U R' U' R' F R2 U' R' U' R U R' F'",
            "R U R' F' R U R' U' R' F R2 U' R'",
            "F R U R' U' F'",
            "R U2 R' U' R U' R'",
            "R' U2 R U R' U R",
            "M2 U M2 U2 M2 U M2",
            "R U' R U R U R U' R' U' R2",
            "R2 U R U R' U' R' U' R' U R'",
            "F R U' R' U' R U R' F' R U R' U' R' F R F'"
        ];
        const a1 = algs[Math.floor(Math.random() * algs.length)];
        const a2 = algs[Math.floor(Math.random() * algs.length)];
        const auf1 = ["", "U", "U'", "U2"][Math.floor(Math.random() * 4)];
        const auf2 = ["", "U", "U'", "U2"][Math.floor(Math.random() * 4)];
        return [auf1, a1, auf2, a2].filter(Boolean).join(" ");
    }

    if (scrambleType === "f2l") {
        const faces = ["R", "U", "F", "L"];
        const axisMap = { R: 0, L: 0, U: 1, F: 2 };
        let lastFace = "";
        let secondLast = "";
        const moves = [];
        for (let i = 0; i < 16; i++) {
            let f = "";
            while (true) {
                f = faces[Math.floor(Math.random() * faces.length)];
                if (f === lastFace) continue;
                if (secondLast && axisMap[f] === axisMap[lastFace] && f === secondLast) continue;
                break;
            }
            secondLast = lastFace;
            lastFace = f;
            moves.push(f + mods[Math.floor(Math.random() * 3)]);
        }
        return moves.join(" ");
    }

    // Standard 3x3 WCA-style non-redundant 20-move scramble
    const faces = ["U", "D", "R", "L", "F", "B"];
    const axisMap = { U: 0, D: 0, R: 1, L: 1, F: 2, B: 2 };
    let lastFace = "";
    let secondLast = "";
    const moves = [];
    for (let i = 0; i < 20; i++) {
        let f = "";
        while (true) {
            f = faces[Math.floor(Math.random() * faces.length)];
            if (f === lastFace) continue;
            if (secondLast && axisMap[f] === axisMap[lastFace] && f === secondLast) continue;
            break;
        }
        secondLast = lastFace;
        lastFace = f;
        moves.push(f + mods[Math.floor(Math.random() * 3)]);
    }
    return moves.join(" ");
}

// Effective time in ms for stats (Infinity for DNF)
function effectiveMs(solve) {
    if (!solve || solve.penalty === "DNF") return Infinity;
    return Math.max(0, Number(solve.timeMs || 0)) + (solve.penalty === "+2" ? 2000 : 0);
}

function formatMs(ms, decimals) {
    if (ms === Infinity || ms === null || ms === undefined || isNaN(ms)) return "DNF";
    const dec = decimals === 3 ? 3 : (decimals === 1 ? 1 : 2);
    const totalMs = Math.max(0, Math.round(ms));
    const mins = Math.floor(totalMs / 60000);
    const remMs = totalMs % 60000;
    const secs = Math.floor(remMs / 1000);
    let frac = "";
    if (dec === 3) frac = String(remMs % 1000).padStart(3, "0");
    else if (dec === 2) frac = String(Math.floor((remMs % 1000) / 10)).padStart(2, "0");
    else frac = String(Math.floor((remMs % 1000) / 100));

    if (mins > 0) {
        return `${mins}:${String(secs).padStart(2, "0")}.${frac}`;
    }
    return `${secs}.${frac}`;
}

function formatSolve(solve, decimals) {
    if (!solve) return "-";
    if (solve.penalty === "DNF") return "DNF";
    const base = formatMs(effectiveMs(solve), decimals);
    return solve.penalty === "+2" ? `${base}+` : base;
}

// WCA trimmed average of N (N>=3: drop ceil(N*0.05) best and worst, i.e., 1 each for Ao5/Ao12, 3 each for Ao50, 5 each for Ao100)
function calcWindowAvg(solvesSlice, isMean) {
    const n = solvesSlice.length;
    if (n === 0) return null;
    const vals = solvesSlice.map(effectiveMs);
    if (isMean || n < 3) {
        let sum = 0;
        for (const v of vals) {
            if (v === Infinity) return Infinity;
            sum += v;
        }
        return sum / n;
    }
    const trim = n <= 12 ? 1 : Math.ceil(n * 0.05);
    const sorted = vals.slice().sort((a, b) => a - b);
    let dnfCount = 0;
    for (const v of sorted) {
        if (v === Infinity) dnfCount++;
    }
    if (dnfCount > trim) return Infinity;
    let sum = 0;
    const count = n - 2 * trim;
    for (let i = trim; i < n - trim; i++) {
        sum += sorted[i];
    }
    return sum / count;
}

function bestWindowAvg(solves, n, isMean) {
    if (!solves || solves.length < n) return null;
    let best = null;
    for (let i = 0; i <= solves.length - n; i++) {
        const avg = calcWindowAvg(solves.slice(i, i + n), isMean);
        if (avg !== null && (best === null || avg < best)) {
            best = avg;
        }
    }
    return best;
}

function calcSessionStats(solves) {
    const list = solves || [];
    const total = list.length;
    let validCount = 0;
    let sumValid = 0;
    let bestSingle = null;
    for (const s of list) {
        const v = effectiveMs(s);
        if (v !== Infinity) {
            validCount++;
            sumValid += v;
            if (bestSingle === null || v < bestSingle) bestSingle = v;
        }
    }
    const current = total > 0 ? effectiveMs(list[total - 1]) : null;
    const curMo3 = total >= 3 ? calcWindowAvg(list.slice(total - 3), true) : null;
    const bestMo3 = bestWindowAvg(list, 3, true);
    const curAo5 = total >= 5 ? calcWindowAvg(list.slice(total - 5), false) : null;
    const bestAo5 = bestWindowAvg(list, 5, false);
    const curAo12 = total >= 12 ? calcWindowAvg(list.slice(total - 12), false) : null;
    const bestAo12 = bestWindowAvg(list, 12, false);
    const curAo50 = total >= 50 ? calcWindowAvg(list.slice(total - 50), false) : null;
    const curAo100 = total >= 100 ? calcWindowAvg(list.slice(total - 100), false) : null;

    return {
        total: total,
        validCount: validCount,
        mean: validCount > 0 ? sumValid / validCount : null,
        current: current,
        best: bestSingle,
        curMo3: curMo3,
        bestMo3: bestMo3,
        curAo5: curAo5,
        bestAo5: bestAo5,
        curAo12: curAo12,
        bestAo12: bestAo12,
        curAo50: curAo50,
        curAo100: curAo100
    };
}

// Parse manual csTimer time input:
// Supports "12.34", "1:02.34", "1234" (csTimer integer-centisecond typing -> 12.34s), "12.34+", "DNF"
function parseSingleTimeToken(raw) {
    if (!raw) return null;
    let s = String(raw).trim().toUpperCase();
    if (!s) return null;
    if (s === "DNF") return { timeMs: 0, penalty: "DNF" };

    let penalty = "OK";
    if (s.endsWith("+")) {
        penalty = "+2";
        s = s.slice(0, -1).trim();
    }

    if (s.includes(":")) {
        const parts = s.split(":");
        if (parts.length !== 2) return null;
        const mins = parseInt(parts[0], 10);
        const secs = parseFloat(parts[1]);
        if (isNaN(mins) || isNaN(secs) || mins < 0 || secs < 0) return null;
        return { timeMs: Math.round((mins * 60 + secs) * 1000), penalty: penalty };
    }

    if (/^\d+$/.test(s)) {
        // csTimer typing mode: 3+ digits without dot => centiseconds (e.g. 1234 -> 12.34s); 1-2 digits => seconds
        const n = parseInt(s, 10);
        const ms = s.length >= 3 ? n * 10 : n * 1000;
        return { timeMs: ms, penalty: penalty };
    }

    const f = parseFloat(s);
    if (isNaN(f) || f < 0) return null;
    return { timeMs: Math.round(f * 1000), penalty: penalty };
}

// Parse one or multiple space/comma-separated times (for manual single OR batch Ao5 input)
function parseBatchTimeInput(raw) {
    if (!raw) return [];
    const tokens = String(raw).trim().split(/[\s,;]+/).filter(Boolean);
    const out = [];
    for (const t of tokens) {
        const parsed = parseSingleTimeToken(t);
        if (!parsed) return [];
        out.push(parsed);
    }
    return out;
}

// Convert Qt KeyEvent to normalized key string like "I", "Shift+I", "Alt+N", "Space", ",", ";", "/"
function keyEventToBindString(event) {
    if (!event) return "";
    const k = event.key;
    // Ignore bare modifier presses
    if (k === Qt.Key_Shift || k === Qt.Key_Control || k === Qt.Key_Alt || k === Qt.Key_Meta) {
        return "";
    }

    let base = "";
    if (k === Qt.Key_Space) base = "Space";
    else if (k === Qt.Key_Backspace) base = "Backspace";
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) base = "Enter";
    else if (k === Qt.Key_Escape) base = "Esc";
    else if (k === Qt.Key_Tab) base = "Tab";
    else if (k === Qt.Key_Up) base = "Up";
    else if (k === Qt.Key_Down) base = "Down";
    else if (k === Qt.Key_Left) base = "Left";
    else if (k === Qt.Key_Right) base = "Right";
    else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) base = "F" + (k - Qt.Key_F1 + 1);
    else if (k >= Qt.Key_A && k <= Qt.Key_Z) base = String.fromCharCode(65 + (k - Qt.Key_A));
    else if (k >= Qt.Key_0 && k <= Qt.Key_9) base = String.fromCharCode(48 + (k - Qt.Key_0));
    else if (k === Qt.Key_Comma || k === Qt.Key_Less) base = ",";
    else if (k === Qt.Key_Period || k === Qt.Key_Greater) base = ".";
    else if (k === Qt.Key_Slash || k === Qt.Key_Question) base = "/";
    else if (k === Qt.Key_Semicolon || k === Qt.Key_Colon) base = ";";
    else if (k === Qt.Key_Apostrophe || k === Qt.Key_QuoteDbl) base = "'";
    else if (k === Qt.Key_BracketLeft || k === Qt.Key_BraceLeft) base = "[";
    else if (k === Qt.Key_BracketRight || k === Qt.Key_BraceRight) base = "]";
    else if (k === Qt.Key_Minus || k === Qt.Key_Underscore) base = "-";
    else if (k === Qt.Key_Equal || k === Qt.Key_Plus) base = "=";
    else if (k === Qt.Key_Backslash || k === Qt.Key_Bar) base = "\\";
    else if (k === Qt.Key_QuoteLeft || k === Qt.Key_AsciiTilde) base = "`";
    else if (event.text && event.text.length === 1) base = event.text.toUpperCase();

    if (!base) return "";

    const mods = event.modifiers || 0;
    const prefix = [];
    if (mods & Qt.ControlModifier) prefix.push("Ctrl");
    if (mods & Qt.AltModifier) prefix.push("Alt");
    if (mods & Qt.ShiftModifier) prefix.push("Shift");
    return prefix.length > 0 ? `${prefix.join("+")}+${base}` : base;
}

function findActionForBind(bindsMap, keyStr, useCsTimerAliases) {
    if (!keyStr || !bindsMap) return "";
    for (const action of Object.keys(bindsMap)) {
        if (bindsMap[action] === keyStr) return action;
    }
    if (useCsTimerAliases && CSTIMER_ALIAS_BINDS[keyStr]) {
        return CSTIMER_ALIAS_BINDS[keyStr];
    }
    return "";
}
