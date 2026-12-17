import QtQuick
import "CubeLogic.js" as CubeLogic

Canvas {
    id: netCanvas

    property string scramble: ""
    property string colorScheme: "wca"
    property var faceGrids: null

    function updateNet() {
        const solved = CubeLogic.createSolvedCube();
        const scrambled = CubeLogic.applyMoveSequence(solved, scramble);
        faceGrids = CubeLogic.getFaceGrids(scrambled);
        requestPaint();
    }

    onScrambleChanged: updateNet()
    onColorSchemeChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    Component.onCompleted: updateNet()

    onPaint: {
        const ctx = getContext("2d");
        ctx.clearRect(0, 0, width, height);
        if (!faceGrids || width < 40 || height < 30) return;

        const pal = CubeLogic.FACE_COLORS_SCHEMES[colorScheme] || CubeLogic.FACE_COLORS_SCHEMES.wca;
        const pad = 4;
        const faceGap = 3;
        const stickerGap = 1.2;

        // Grid is 4 faces wide x 3 faces tall
        const cellW = (width - pad * 2 - faceGap * 3) / 12;
        const cellH = (height - pad * 2 - faceGap * 2) / 9;
        const cell = Math.max(2, Math.floor(Math.min(cellW, cellH)));
        const faceSize = cell * 3;
        const totalW = faceSize * 4 + faceGap * 3;
        const totalH = faceSize * 3 + faceGap * 2;
        const ox = Math.floor((width - totalW) * 0.5);
        const oy = Math.floor((height - totalH) * 0.5);

        const layout = [
            { face: "U", gx: 1, gy: 0 },
            { face: "L", gx: 0, gy: 1 },
            { face: "F", gx: 1, gy: 1 },
            { face: "R", gx: 2, gy: 1 },
            { face: "B", gx: 3, gy: 1 },
            { face: "D", gx: 1, gy: 2 }
        ];

        for (const item of layout) {
            const stickers = faceGrids[item.face];
            if (!stickers) continue;
            const fx = ox + item.gx * (faceSize + faceGap);
            const fy = oy + item.gy * (faceSize + faceGap);
            for (let i = 0; i < 9; i++) {
                const col = i % 3;
                const row = Math.floor(i / 3);
                const sx = fx + col * cell;
                const sy = fy + row * cell;
                ctx.fillStyle = pal[stickers[i]] || "#888";
                ctx.fillRect(sx + stickerGap * 0.5, sy + stickerGap * 0.5, cell - stickerGap, cell - stickerGap);
            }
        }
    }
}
