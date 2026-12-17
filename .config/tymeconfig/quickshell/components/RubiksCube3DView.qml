import QtQuick
import "CubeLogic.js" as CubeLogic

Item {
    id: view3d

    property var cubies: CubeLogic.createSolvedCube()
    property string colorScheme: "wca"
    property int animDurationMs: 75

    // Camera angles in radians (csTimer-style 3/4 isometric view)
    property real camYaw: 0.52
    property real camPitch: 0.42
    property real _dragStartX: 0
    property real _dragStartY: 0
    property real _dragStartYaw: 0
    property real _dragStartPitch: 0

    // Animation queue state
    property var _moveQueue: []
    property var _activeAnim: null
    property real _animElapsed: 0
    property real _lastTickMs: 0

    signal moveCommitted(string moveToken, bool isRotation)
    signal interacted()

    function resetCamera() {
        camYaw = 0.52;
        camPitch = 0.42;
        canvas.requestPaint();
    }

    function setInstantState(newCubies) {
        _moveQueue = [];
        _activeAnim = null;
        animTimer.stop();
        cubies = CubeLogic.cloneCube(newCubies);
        canvas.requestPaint();
    }

    function enqueueMove(moveToken) {
        const norm = CubeLogic.normalizeMove(moveToken);
        const spec = CubeLogic.MOVE_SPECS[norm];
        if (!spec) return false;

        if (animDurationMs <= 0) {
            CubeLogic.applyMoveInPlace(cubies, norm);
            canvas.requestPaint();
            moveCommitted(norm, spec.isRotation);
            return true;
        }

        _moveQueue.push({
            token: norm,
            axis: spec.axis,
            layer: spec.layer,
            steps: spec.steps,
            isRotation: spec.isRotation
        });

        if (!_activeAnim) {
            _startNextAnim();
        }
        return true;
    }

    function _startNextAnim() {
        if (_moveQueue.length === 0) {
            _activeAnim = null;
            animTimer.stop();
            canvas.requestPaint();
            return;
        }
        _activeAnim = _moveQueue.shift();
        _animElapsed = 0;
        _lastTickMs = Date.now();
        animTimer.start();
        canvas.requestPaint();
    }

    function _finishCurrentAnim() {
        if (!_activeAnim) return;
        const done = _activeAnim;
        CubeLogic.applyMoveInPlace(cubies, done.token);
        _activeAnim = null;
        moveCommitted(done.token, done.isRotation);
        _startNextAnim();
    }

    Timer {
        id: animTimer
        interval: 16
        repeat: true
        onTriggered: {
            if (!view3d._activeAnim) {
                stop();
                return;
            }
            const now = Date.now();
            const dt = Math.max(1, now - view3d._lastTickMs);
            view3d._lastTickMs = now;
            // Speed up if moves are queued so fast bursts stay snappy
            const speedMult = view3d._moveQueue.length > 0 ? 1.85 : 1.0;
            view3d._animElapsed += dt * speedMult;
            if (view3d._animElapsed >= view3d.animDurationMs) {
                view3d._finishCurrentAnim();
            } else {
                canvas.requestPaint();
            }
        }
    }

    onCubiesChanged: canvas.requestPaint()
    onColorSchemeChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            ctx.clearRect(0, 0, w, h);
            if (w < 20 || h < 20 || !view3d.cubies) return;

            const palette = CubeLogic.FACE_COLORS_SCHEMES[view3d.colorScheme] || CubeLogic.FACE_COLORS_SCHEMES.wca;
            const size = Math.min(w, h);
            const scale = size * 0.205;
            const cx = w * 0.5;
            const cy = h * 0.5;
            const camDist = 7.2;

            // Active animation angle
            let animAxis = "";
            let animLayer = null;
            let animAngle = 0;
            if (view3d._activeAnim && view3d.animDurationMs > 0) {
                const rawT = Math.min(1, view3d._animElapsed / view3d.animDurationMs);
                // Cubic ease-out
                const eased = 1 - Math.pow(1 - rawT, 3);
                animAxis = view3d._activeAnim.axis;
                animLayer = view3d._activeAnim.layer;
                animAngle = view3d._activeAnim.steps * (Math.PI / 2) * eased;
            }

            const cosYaw = Math.cos(view3d.camYaw);
            const sinYaw = Math.sin(view3d.camYaw);
            const cosPitch = Math.cos(view3d.camPitch);
            const sinPitch = Math.sin(view3d.camPitch);

            const cosAnim = animAxis ? Math.cos(animAngle) : 1;
            const sinAnim = animAxis ? Math.sin(animAngle) : 0;

            function transformPoint(px, py, pz, inLayer) {
                let x = px, y = py, z = pz;
                if (inLayer && animAxis) {
                    if (animAxis === "x") {
                        const ny = y * cosAnim - z * sinAnim;
                        const nz = y * sinAnim + z * cosAnim;
                        y = ny; z = nz;
                    } else if (animAxis === "y") {
                        const nx = z * sinAnim + x * cosAnim;
                        const nz = z * cosAnim - x * sinAnim;
                        x = nx; z = nz;
                    } else if (animAxis === "z") {
                        const nx = x * cosAnim - y * sinAnim;
                        const ny = x * sinAnim + y * cosAnim;
                        x = nx; y = ny;
                    }
                }
                // Rotate around Y (yaw)
                const x1 = x * cosYaw - z * sinYaw;
                const z1 = x * sinYaw + z * cosYaw;
                // Rotate around X (pitch)
                const y2 = y * cosPitch - z1 * sinPitch;
                const z2 = y * sinPitch + z1 * cosPitch;
                return { x: x1, y: y2, z: z2 };
            }

            function project(pt) {
                const depth = camDist - pt.z;
                const f = camDist / Math.max(1.5, depth);
                return {
                    sx: cx + pt.x * scale * f,
                    sy: cy - pt.y * scale * f
                };
            }

            function shadeColor(hex, factor) {
                const r = parseInt(hex.slice(1, 3), 16);
                const g = parseInt(hex.slice(3, 5), 16);
                const b = parseInt(hex.slice(5, 7), 16);
                const clamp = v => Math.max(0, Math.min(255, Math.round(v)));
                return `rgb(${clamp(r * factor)}, ${clamp(g * factor)}, ${clamp(b * factor)})`;
            }

            // Light direction in view space (top-front-left)
            const lx = -0.35, ly = 0.65, lz = 0.67;

            // Cubie geometry constants
            const half = 0.475;
            const stHalf = 0.395;
            const stOffset = 0.481;

            const faceDefs = [
                { key: "px", nx:  1, ny:  0, nz:  0, verts: [[ half,-half,-half],[ half, half,-half],[ half, half, half],[ half,-half, half]], stVerts: [[ stOffset,-stHalf,-stHalf],[ stOffset, stHalf,-stHalf],[ stOffset, stHalf, stHalf],[ stOffset,-stHalf, stHalf]] },
                { key: "nx", nx: -1, ny:  0, nz:  0, verts: [[-half,-half, half],[-half, half, half],[-half, half,-half],[-half,-half,-half]], stVerts: [[-stOffset,-stHalf, stHalf],[-stOffset, stHalf, stHalf],[-stOffset, stHalf,-stHalf],[-stOffset,-stHalf,-stHalf]] },
                { key: "py", nx:  0, ny:  1, nz:  0, verts: [[-half, half,-half],[-half, half, half],[ half, half, half],[ half, half,-half]], stVerts: [[-stHalf, stOffset,-stHalf],[-stHalf, stOffset, stHalf],[ stHalf, stOffset, stHalf],[ stHalf, stOffset,-stHalf]] },
                { key: "ny", nx:  0, ny: -1, nz:  0, verts: [[-half,-half, half],[-half,-half,-half],[ half,-half,-half],[ half,-half, half]], stVerts: [[-stHalf,-stOffset, stHalf],[-stHalf,-stOffset,-stHalf],[ stHalf,-stOffset,-stHalf],[ stHalf,-stOffset, stHalf]] },
                { key: "pz", nx:  0, ny:  0, nz:  1, verts: [[-half,-half, half],[ half,-half, half],[ half, half, half],[-half, half, half]], stVerts: [[-stHalf,-stHalf, stOffset],[ stHalf,-stHalf, stOffset],[ stHalf, stHalf, stOffset],[-stHalf, stHalf, stOffset]] },
                { key: "nz", nx:  0, ny:  0, nz: -1, verts: [[ half,-half,-half],[-half,-half,-half],[-half, half,-half],[ half, half,-half]], stVerts: [[ stHalf,-stHalf,-stOffset],[-stHalf,-stHalf,-stOffset],[-stHalf, stHalf,-stOffset],[ stHalf, stHalf,-stOffset]] }
            ];

            const quads = [];

            for (const c of view3d.cubies) {
                const inLayer = animLayer ? animLayer(c) : false;
                for (const fd of faceDefs) {
                    const nView = transformPoint(fd.nx, fd.ny, fd.nz, inLayer);
                    // Backface cull: only draw faces pointing toward camera (+z)
                    if (nView.z <= -0.05) continue;

                    const light = 0.72 + 0.30 * Math.max(0, nView.x * lx + nView.y * ly + nView.z * lz);

                    // Plastic face
                    const pts = [];
                    let zSum = 0;
                    for (const v of fd.verts) {
                        const tp = transformPoint(c.x + v[0], c.y + v[1], c.z + v[2], inLayer);
                        zSum += tp.z;
                        pts.push(project(tp));
                    }
                    quads.push({
                        z: zSum * 0.25,
                        pts: pts,
                        fill: shadeColor(palette.plastic, light),
                        stroke: "#07090e",
                        lineWidth: 1.0
                    });

                    // Colored sticker if outer face
                    const stickerCode = c.stickers[fd.key];
                    if (stickerCode && palette[stickerCode]) {
                        const sPts = [];
                        let szSum = 0;
                        for (const sv of fd.stVerts) {
                            const tp = transformPoint(c.x + sv[0], c.y + sv[1], c.z + sv[2], inLayer);
                            szSum += tp.z;
                            sPts.push(project(tp));
                        }
                        quads.push({
                            z: szSum * 0.25 + 0.004,
                            pts: sPts,
                            fill: shadeColor(palette[stickerCode], light),
                            stroke: "rgba(0,0,0,0.28)",
                            lineWidth: 0.75
                        });
                    }
                }
            }

            // Sort back-to-front
            quads.sort((a, b) => a.z - b.z);

            for (const q of quads) {
                ctx.beginPath();
                ctx.moveTo(q.pts[0].sx, q.pts[0].sy);
                ctx.lineTo(q.pts[1].sx, q.pts[1].sy);
                ctx.lineTo(q.pts[2].sx, q.pts[2].sy);
                ctx.lineTo(q.pts[3].sx, q.pts[3].sy);
                ctx.closePath();
                ctx.fillStyle = q.fill;
                ctx.fill();
                ctx.strokeStyle = q.stroke;
                ctx.lineWidth = q.lineWidth;
                ctx.stroke();
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            view3d._dragStartX = mouse.x;
            view3d._dragStartY = mouse.y;
            view3d._dragStartYaw = view3d.camYaw;
            view3d._dragStartPitch = view3d.camPitch;
            view3d.interacted();
        }
        onPositionChanged: mouse => {
            if (!pressed) return;
            const dx = mouse.x - view3d._dragStartX;
            const dy = mouse.y - view3d._dragStartY;
            view3d.camYaw = view3d._dragStartYaw - dx * 0.008;
            view3d.camPitch = Math.max(-1.35, Math.min(1.35, view3d._dragStartPitch + dy * 0.008));
            canvas.requestPaint();
        }
        onDoubleClicked: view3d.resetCamera()
    }
}
