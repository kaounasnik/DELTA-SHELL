import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"
import "TetrisEngine.js" as Engine

Item {
    id: tetrisIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.tetrisCyan

    // Reactive mirror properties synced from shared TetrisEngine.js singleton
    property string phase: Engine.state.phase
    property int score: Engine.state.score
    property int level: Engine.state.level
    property int lines: Engine.state.lines
    property int combo: Engine.state.combo
    property bool b2b: Engine.state.b2b
    property bool holdUsed: Engine.state.holdUsed
    property string holdType: Engine.state.holdType
    property bool newBest: Engine.state.newBest
    property real boardImpactY: Engine.state.boardImpactY
    property bool playFocused: false

    readonly property int highScore: Math.max(GameAudioService.tetrisHighScore, score)
    readonly property bool hasActiveRun: phase === "playing" || phase === "paused" || phase === "clearing"
    readonly property bool isLoopRunning: stage === "expanded"
        && visible
        && (phase === "playing" || phase === "clearing")

    // Explicit deterministic stage dimensions for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 436;
        if (stage === "extended") return 288;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 492;
        if (stage === "extended") return 116;
        return Theme.islandMinimalSize;
    }

    function formatScore6(val) {
        const n = Math.max(0, Math.min(999999, Math.floor(Number(val) || 0)));
        return ("000000" + String(n)).slice(-6);
    }

    function _syncFromEngine() {
        const s = Engine.state;
        phase = s.phase;
        score = s.score;
        level = s.level;
        lines = s.lines;
        combo = s.combo;
        b2b = s.b2b;
        holdUsed = s.holdUsed;
        holdType = s.holdType;
        newBest = s.newBest;
        boardImpactY = s.boardImpactY;
    }

    function _dispatchSfx(sfxList) {
        if (!sfxList || sfxList.length === 0) {
            return;
        }
        for (let i = 0; i < sfxList.length; ++i) {
            GameAudioService.play(sfxList[i]);
        }
    }

    function _handlePostAction(sfxList) {
        const prevPhase = phase;
        _syncFromEngine();
        if (score > GameAudioService.tetrisHighScore) {
            if (GameAudioService.recordScore("tetris", score)) {
                Engine.state.newBest = true;
                newBest = true;
            }
        }
        if (phase === "gameover" && prevPhase !== "gameover") {
            GameAudioService.recordScore("tetris", score);
        }
        _dispatchSfx(sfxList);
        _requestAllRepaints();
    }

    function _requestAllRepaints() {
        if (stage === "expanded") {
            if (boardCanvas.visible) boardCanvas.requestPaint();
            if (holdCanvas.visible) holdCanvas.requestPaint();
            if (nextCanvas.visible) nextCanvas.requestPaint();
        } else if (stage === "extended") {
            if (extendedMiniCanvas.visible) extendedMiniCanvas.requestPaint();
        } else if (stage === "minimal") {
            if (minimalCanvas.visible) minimalCanvas.requestPaint();
        }
    }

    function acquireFocus() {
        GameAudioService.ensureLoaded();
        playFocused = true;
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        Qt.callLater(() => {
            if (tetrisIsland.stage === "expanded" && tetrisIsland.visible && tetrisIsland.playFocused) {
                gameKeyScope.forceActiveFocus();
            }
        });
    }

    function releaseFocus(shouldPause) {
        playFocused = false;
        Engine.clearInputs();
        if (shouldPause && (Engine.state.phase === "playing" || Engine.state.phase === "clearing")) {
            Engine.setPaused(true);
            GameAudioService.recordScore("tetris", Engine.state.score);
        }
        _syncFromEngine();
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
        _requestAllRepaints();
    }

    function startNewRun() {
        GameAudioService.ensureLoaded();
        const sfx = Engine.startNewGame();
        _handlePostAction(sfx);
        acquireFocus();
    }

    function togglePause() {
        if (phase === "playing" || phase === "clearing") {
            Engine.setPaused(true);
            _syncFromEngine();
            _requestAllRepaints();
        } else if (phase === "paused") {
            Engine.setPaused(false);
            _syncFromEngine();
            acquireFocus();
            _requestAllRepaints();
        } else if (phase === "idle" || phase === "gameover") {
            startNewRun();
        }
    }

    // =========================================================================
    // OLED JEWEL-BEVEL CANVAS DRAWING HELPERS
    // =========================================================================
    function _roundRectPath(ctx, x, y, w, h, r) {
        const rr = Math.min(r, w * 0.5, h * 0.5);
        ctx.beginPath();
        ctx.moveTo(x + rr, y);
        ctx.lineTo(x + w - rr, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
        ctx.lineTo(x + w, y + h - rr);
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.closePath();
    }

    function _hexToRgba(hex, alpha) {
        const c = Qt.color(hex);
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")";
    }

    function _drawJewelBlock(ctx, px, py, sz, colorHex, alpha) {
        const gap = sz >= 16 ? 1.0 : (sz >= 10 ? 0.7 : 0.45);
        const bx = px + gap;
        const by = py + gap;
        const bw = Math.max(1.5, sz - gap * 2);
        const bh = Math.max(1.5, sz - gap * 2);
        const rad = sz >= 16 ? 3.0 : (sz >= 10 ? 2.0 : 1.0);

        ctx.save();
        if (alpha !== undefined && alpha < 0.999) {
            ctx.globalAlpha = alpha;
        }

        // Rich jewel core fill
        _roundRectPath(ctx, bx, by, bw, bh, rad);
        ctx.fillStyle = colorHex;
        ctx.fill();

        if (sz >= 8) {
            // Subtle inner neon sheen gradient (top-left bright -> bottom-right rich)
            const sheen = ctx.createLinearGradient(bx, by, bx + bw, by + bh);
            sheen.addColorStop(0.0, "rgba(255,255,255,0.34)");
            sheen.addColorStop(0.38, "rgba(255,255,255,0.06)");
            sheen.addColorStop(0.72, "rgba(0,0,0,0.08)");
            sheen.addColorStop(1.0, "rgba(0,0,0,0.34)");
            _roundRectPath(ctx, bx, by, bw, bh, rad);
            ctx.fillStyle = sheen;
            ctx.fill();

            // Crisp top-left inner specular highlight
            const inset = sz >= 16 ? 1.5 : 1.0;
            const innerR = Math.max(0.8, rad - 1.2);
            ctx.strokeStyle = "rgba(255,255,255,0.44)";
            ctx.lineWidth = sz >= 16 ? 1.15 : 0.85;
            ctx.beginPath();
            ctx.moveTo(bx + inset, by + bh - inset - innerR);
            ctx.lineTo(bx + inset, by + inset + innerR);
            ctx.quadraticCurveTo(bx + inset, by + inset, bx + inset + innerR, by + inset);
            ctx.lineTo(bx + bw - inset - innerR, by + inset);
            ctx.stroke();

            // Darker bottom-right inner bevel
            ctx.strokeStyle = "rgba(0,0,0,0.38)";
            ctx.lineWidth = sz >= 16 ? 1.15 : 0.85;
            ctx.beginPath();
            ctx.moveTo(bx + bw - inset, by + inset + innerR);
            ctx.lineTo(bx + bw - inset, by + bh - inset - innerR);
            ctx.quadraticCurveTo(bx + bw - inset, by + bh - inset, bx + bw - inset - innerR, by + bh - inset);
            ctx.lineTo(bx + inset + innerR, by + bh - inset);
            ctx.stroke();

            // Subtle centered jewel facet glint on full-size cells
            if (sz >= 14) {
                const fPad = Math.round(bw * 0.24);
                _roundRectPath(ctx, bx + fPad, by + fPad, bw - fPad * 2, bh - fPad * 2, Math.max(1.0, rad - 1.5));
                ctx.fillStyle = "rgba(255,255,255,0.14)";
                ctx.fill();
            }
        } else {
            // Crisp top glint for ultra-compact mini cells (Stage 2 54x76 preview)
            ctx.fillStyle = "rgba(255,255,255,0.30)";
            ctx.fillRect(bx + 0.5, by + 0.5, Math.max(1, bw - 1), Math.max(0.8, bh * 0.28));
        }

        ctx.restore();
    }

    function _drawGhostBlock(ctx, px, py, sz, colorHex) {
        const gap = 1.2;
        const bx = px + gap;
        const by = py + gap;
        const bw = sz - gap * 2;
        const bh = sz - gap * 2;
        const rad = 3.0;

        ctx.save();
        _roundRectPath(ctx, bx, by, bw, bh, rad);
        ctx.fillStyle = _hexToRgba(colorHex, 0.20);
        ctx.fill();
        ctx.strokeStyle = _hexToRgba(colorHex, 0.55);
        ctx.lineWidth = 1.0;
        ctx.stroke();
        ctx.restore();
    }

    function _drawCenteredPiece(ctx, pieceType, boxX, boxY, boxW, boxH, cellSz, alpha) {
        if (!pieceType || !Engine.SHAPES[pieceType]) {
            return;
        }
        const cells = Engine.SHAPES[pieceType][0];
        let minX = 99, maxX = -99, minY = 99, maxY = -99;
        for (let i = 0; i < cells.length; ++i) {
            if (cells[i][0] < minX) minX = cells[i][0];
            if (cells[i][0] > maxX) maxX = cells[i][0];
            if (cells[i][1] < minY) minY = cells[i][1];
            if (cells[i][1] > maxY) maxY = cells[i][1];
        }
        const pw = (maxX - minX + 1) * cellSz;
        const ph = (maxY - minY + 1) * cellSz;
        const ox = boxX + Math.round((boxW - pw) * 0.5);
        const oy = boxY + Math.round((boxH - ph) * 0.5);
        const col = Engine.COLORS[pieceType];

        for (let i = 0; i < cells.length; ++i) {
            const cx = ox + (cells[i][0] - minX) * cellSz;
            const cy = oy + (cells[i][1] - minY) * cellSz;
            _drawJewelBlock(ctx, cx, cy, cellSz, col, alpha);
        }
    }

    function _drawMinimalIcon(ctx) {
        ctx.clearRect(0, 0, minimalCanvas.width, minimalCanvas.height);
        // Optically centered luminous 4-block jewel T-tetromino inside 32x32
        const sz = 6.5;
        const ox = (32 - sz * 3) * 0.5;
        const oy = (32 - sz * 2) * 0.5;

        // Subtle cyan/violet ambient back-tint strictly behind the 4 blocks
        const glow = ctx.createRadialGradient(16, 16, 1, 16, 16, 12);
        glow.addColorStop(0.0, "rgba(0, 240, 240, 0.22)");
        glow.addColorStop(0.55, "rgba(191, 90, 242, 0.12)");
        glow.addColorStop(1.0, "rgba(0, 0, 0, 0.0)");
        ctx.fillStyle = glow;
        ctx.fillRect(0, 0, 32, 32);

        const tCells = [[1, 0], [0, 1], [1, 1], [2, 1]];
        for (let i = 0; i < tCells.length; ++i) {
            const bx = ox + tCells[i][0] * sz;
            const by = oy + tCells[i][1] * sz;
            // Top jewel tinted electric cyan highlight blend, classic violet T core
            const col = (i === 0) ? "#00F0F0" : "#BF5AF2";
            _drawJewelBlock(ctx, bx, by, sz, col, 1.0);
        }
    }

    function _drawExtendedMiniMatrix(ctx, w, h) {
        ctx.fillStyle = "#000000";
        ctx.fillRect(0, 0, w, h);

        // Compact 54x76 matrix: 10 cols x 15..20 visible rows -> cellSz = 5px (50x74 fits bottom 15 rows or 4.8x3.6? Use exact 3.6px? No, 10 cols x 20 rows at 3.5px? Let's fit 10x20 cleanly!)
        // Wait: 54 x 76 with 2px inner padding -> 50 x 72 -> 10 cols x 20 rows: cellW = 5.0, cellH = 3.6 -> square cells look FAR crisper!
        // With 3.5px square cells: 35 x 70 centered inside 54 x 76! OR show bottom 15 rows at 4.8px square (48 x 72)!
        // Showing exact 10x20 full board with 3.6px square cells (36 x 72 centered in 54 x 76) OR 5.0px x 3.6px?
        // Actually 3.6px square cells is 36 x 72 — tiny side borders inside 54 x 76 — let's check:
        // If we draw a 10 x 14 crop? No, a real Tetris snapshot should show the full 10-col well cleanly!
        // At 54 x 76: inner width 50, inner height 72. If we draw 10 cols x 15 rows (rows 5..19, or full 20 if stack reaches high) OR 3.6px square centered with crisp well rails!
        // Let's draw exact 10 x 20 full matrix at cellSz = 3.5px (35 x 70) centered inside 54 x 76 with subtle well border rails so aspect ratio is authentic 1:2!
        // WAIT: Look at 54 x 76 aspect ratio = 0.71, whereas 10 x 20 = 0.50.
        // If cellSz = 3.6px: 36 x 72 centered at x = 9, y = 2 -> looks super sleek like a real miniature OLED arcade screen inside the 54 x 76 bezel!
        const cellSz = 3.6;
        const wellW = Engine.COLS * cellSz;
        const wellH = Engine.VISIBLE_ROWS * cellSz;
        const ox = Math.floor((w - wellW) * 0.5);
        const oy = Math.floor((h - wellH) * 0.5);

        // Subtle inner well grid lines
        ctx.strokeStyle = "rgba(255,255,255,0.045)";
        ctx.lineWidth = 0.5;
        ctx.strokeRect(ox - 0.5, oy - 0.5, wellW + 1, wellH + 1);

        const s = Engine.state;
        const useLive = (s.phase === "playing" || s.phase === "paused" || s.phase === "clearing" || s.phase === "gameover");

        if (useLive) {
            // Draw locked board
            for (let vr = 0; vr < Engine.VISIBLE_ROWS; ++vr) {
                const mr = vr + Engine.BUFFER_ROWS;
                for (let c = 0; c < Engine.COLS; ++c) {
                    const t = s.board[mr][c];
                    if (t !== "") {
                        _drawJewelBlock(ctx, ox + c * cellSz, oy + vr * cellSz, cellSz, Engine.COLORS[t], 1.0);
                    }
                }
            }
            // Draw active piece if present
            if (s.active) {
                const p = s.active;
                const cells = Engine.getCells(p.type, p.rot, p.x, p.y);
                const col = Engine.COLORS[p.type];
                for (let i = 0; i < 4; ++i) {
                    const vr = cells[i][1] - Engine.BUFFER_ROWS;
                    if (vr >= 0 && vr < Engine.VISIBLE_ROWS) {
                        _drawJewelBlock(ctx, ox + cells[i][0] * cellSz, oy + vr * cellSz, cellSz, col, 1.0);
                    }
                }
            }
        } else {
            // Neat stacked jewel tetromino showcase when idle
            const rows = Engine.IDLE_SHOWCASE;
            for (let vr = 0; vr < Engine.VISIBLE_ROWS; ++vr) {
                const line = rows[vr];
                for (let c = 0; c < Engine.COLS; ++c) {
                    const ch = line.charAt(c);
                    if (ch !== "." && Engine.COLORS[ch]) {
                        _drawJewelBlock(ctx, ox + c * cellSz, oy + vr * cellSz, cellSz, Engine.COLORS[ch], 1.0);
                    }
                }
            }
        }
    }

    function _drawMainBoard(ctx, w, h) {
        const s = Engine.state;
        const cellSz = 20; // Canonical 10x20 = 200x400

        // Pure OLED #000000 backdrop
        ctx.fillStyle = "#000000";
        ctx.fillRect(0, 0, w, h);

        // Ultra-subtle inner cell grid (rgba(255,255,255,0.035))
        ctx.strokeStyle = "rgba(255,255,255,0.035)";
        ctx.lineWidth = 1.0;
        ctx.beginPath();
        for (let c = 1; c < Engine.COLS; ++c) {
            const gx = c * cellSz + 0.5;
            ctx.moveTo(gx, 0);
            ctx.lineTo(gx, h);
        }
        for (let r = 1; r < Engine.VISIBLE_ROWS; ++r) {
            const gy = r * cellSz + 0.5;
            ctx.moveTo(0, gy);
            ctx.lineTo(w, gy);
        }
        ctx.stroke();

        // 1. Hard-Drop Translucent Light Beams (0.28 -> 0.0 over 180ms)
        for (let b = 0; b < s.hardDropBeams.length; ++b) {
            const bm = s.hardDropBeams[b];
            const progress = Math.min(1.0, bm.age / bm.duration);
            const alpha = (1.0 - progress) * (1.0 - progress) * 0.28;
            if (alpha <= 0.004) continue;
            const bx = bm.x * cellSz + 1;
            const bw = bm.widthCols * cellSz - 2;
            const by0 = bm.yStart * cellSz;
            const by1 = bm.yEnd * cellSz;
            const grad = ctx.createLinearGradient(bx, by0, bx, by1);
            grad.addColorStop(0.0, _hexToRgba(bm.color, 0.0));
            grad.addColorStop(0.55, _hexToRgba(bm.color, alpha * 0.55));
            grad.addColorStop(1.0, _hexToRgba(bm.color, alpha));
            ctx.fillStyle = grad;
            ctx.fillRect(bx, by0, bw, Math.max(0, by1 - by0));
        }

        // 2. Locked Matrix Blocks
        const clearLookup = {};
        for (let ci = 0; ci < s.clearingRows.length; ++ci) {
            clearLookup[s.clearingRows[ci]] = true;
        }

        for (let vr = 0; vr < Engine.VISIBLE_ROWS; ++vr) {
            const mr = vr + Engine.BUFFER_ROWS;
            const isClearing = clearLookup[mr] === true;
            for (let c = 0; c < Engine.COLS; ++c) {
                const t = s.board[mr][c];
                if (t !== "") {
                    _drawJewelBlock(ctx, c * cellSz, vr * cellSz, cellSz, Engine.COLORS[t], isClearing ? 0.55 : 1.0);
                }
            }
        }

        // 3. Ghost Piece & Active Piece
        if (s.active && s.phase !== "clearing") {
            const p = s.active;
            const col = Engine.COLORS[p.type];
            const gy = Engine.getGhostY();

            if (gy > p.y) {
                const ghostCells = Engine.getCells(p.type, p.rot, p.x, gy);
                for (let i = 0; i < 4; ++i) {
                    const vr = ghostCells[i][1] - Engine.BUFFER_ROWS;
                    if (vr >= 0 && vr < Engine.VISIBLE_ROWS) {
                        _drawGhostBlock(ctx, ghostCells[i][0] * cellSz, vr * cellSz, cellSz, col);
                    }
                }
            }

            const activeCells = Engine.getCells(p.type, p.rot, p.x, p.y);
            // Subtle lock-delay darkening cue when resting on stack
            const lockRatio = s.lockTimer > 0.05 ? Math.min(1.0, s.lockTimer / Engine.LOCK_DELAY_SEC) : 0.0;
            const activeAlpha = 1.0 - lockRatio * 0.16;
            for (let i = 0; i < 4; ++i) {
                const vr = activeCells[i][1] - Engine.BUFFER_ROWS;
                if (vr >= 0 && vr < Engine.VISIBLE_ROWS) {
                    _drawJewelBlock(ctx, activeCells[i][0] * cellSz, vr * cellSz, cellSz, col, activeAlpha);
                }
            }
        }

        // 4. Line-Clear Flash & Expanding Horizontal Shockwave (140ms)
        if (s.phase === "clearing" && s.clearingRows.length > 0) {
            const u = Math.min(1.0, s.clearAnimTimer / Engine.CLEAR_ANIM_SEC);
            const flashAlpha = 1.0 - u * 0.65;
            const isHeroic = s.clearingRows.length === 4;
            const accentHex = isHeroic ? "#00F0F0" : "#64D2FF";

            for (let i = 0; i < s.clearingRows.length; ++i) {
                const vr = s.clearingRows[i] - Engine.BUFFER_ROWS;
                if (vr < 0 || vr >= Engine.VISIBLE_ROWS) continue;
                const ry = vr * cellSz;

                // Pure #FFFFFF -> accent sweep flash
                ctx.fillStyle = (u < 0.42)
                    ? ("rgba(255,255,255," + (0.92 * flashAlpha) + ")")
                    : _hexToRgba(accentHex, 0.80 * flashAlpha);
                ctx.fillRect(0, ry + 1, w, cellSz - 2);

                // Expanding crisp horizontal light streak
                const streakH = Math.max(1.5, (1.0 - u) * 5.0);
                ctx.fillStyle = "rgba(255,255,255," + ((1.0 - u) * 0.95) + ")";
                ctx.fillRect(0, ry + (cellSz - streakH) * 0.5, w, streakH);
            }
        }

        // 5. Crisp Glowing Line-Clear Micro-Sparks
        for (let k = 0; k < s.clearSparks.length; ++k) {
            const sp = s.clearSparks[k];
            const u = Math.min(1.0, sp.age / sp.life);
            const a = (1.0 - u) * (1.0 - u);
            if (a <= 0.02) continue;
            ctx.save();
            ctx.globalAlpha = a;
            ctx.fillStyle = sp.color;
            const sx = sp.x * cellSz;
            const sy = sp.y * cellSz;
            const r = sp.size * (1.0 - u * 0.4);
            ctx.beginPath();
            ctx.arc(sx, sy, r, 0, Math.PI * 2);
            ctx.fill();
            ctx.restore();
        }

        // 6. Floating Callouts (TETRIS!, T-SPIN DOUBLE, B2B, COMBO x4)
        for (let c = 0; c < s.callouts.length; ++c) {
            const cal = s.callouts[c];
            const u = Math.min(1.0, cal.age / cal.duration);
            const rise = u * 26.0;
            const alpha = u < 0.15 ? (u / 0.15) : Math.max(0.0, 1.0 - ((u - 0.15) / 0.85));
            if (alpha <= 0.01) continue;

            const cy = Math.max(26, Math.min(h - 24, cal.yRow * cellSz - rise));
            ctx.save();
            ctx.globalAlpha = alpha;
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";

            // Subtle dark halo for OLED readability over stack
            ctx.font = "bold 13px \"" + Theme.fontFamily + "\", sans-serif";
            ctx.fillStyle = "rgba(0,0,0,0.85)";
            ctx.fillText(cal.text, w * 0.5, cy + 1);
            ctx.fillStyle = cal.color;
            ctx.fillText(cal.text, w * 0.5, cy);

            if (cal.subtext && cal.subtext.length > 0) {
                ctx.font = "600 10px \"" + Theme.fontFamily + "\", sans-serif";
                ctx.fillStyle = "rgba(0,0,0,0.85)";
                ctx.fillText(cal.subtext, w * 0.5, cy + 15);
                ctx.fillStyle = "#F5F5F7";
                ctx.fillText(cal.subtext, w * 0.5, cy + 14);
            }
            ctx.restore();
        }
    }

    function _drawHoldPreview(ctx, w, h) {
        ctx.clearRect(0, 0, w, h);
        if (Engine.state.holdType !== "") {
            const alpha = Engine.state.holdUsed ? 0.36 : 1.0;
            _drawCenteredPiece(ctx, Engine.state.holdType, 0, 0, w, h, 13, alpha);
        }
    }

    function _drawNextPreview(ctx, w, h) {
        ctx.clearRect(0, 0, w, h);
        const nextList = Engine.getNextPieces(3);
        const slots = [
            { y: 6,   h: 52, cell: 14, alpha: 1.00 },
            { y: 68,  h: 48, cell: 12, alpha: 0.78 },
            { y: 126, h: 46, cell: 11, alpha: 0.56 }
        ];
        for (let i = 0; i < nextList.length && i < 3; ++i) {
            const sl = slots[i];
            _drawCenteredPiece(ctx, nextList[i], 0, sl.y, w, sl.h, sl.cell, sl.alpha);
        }
    }

    // =========================================================================
    // VSYNC FRAME LOOP (Strictly 0% CPU when paused, idle, gameover, or closed)
    // =========================================================================
    FrameAnimation {
        id: gameLoop
        running: tetrisIsland.isLoopRunning
        onTriggered: {
            const sfx = Engine.tick(frameTime);
            tetrisIsland._handlePostAction(sfx);
        }
    }

    Connections {
        target: ShellState
        function onIslandNeedsKeyboardChanged() {
            if (!tetrisIsland.detached && !ShellState.islandNeedsKeyboard && tetrisIsland.playFocused) {
                tetrisIsland.releaseFocus(true);
            }
        }
    }

    Component.onCompleted: {
        Engine.initIdleIfNeeded();
        _syncFromEngine();
        if (stage === "expanded") {
            acquireFocus();
        } else if (stage === "extended") {
            GameAudioService.ensureLoaded();
        }
        Qt.callLater(_requestAllRepaints);
    }

    onStageChanged: {
        _syncFromEngine();
        if (stage === "expanded") {
            acquireFocus();
        } else if (stage === "extended") {
            GameAudioService.ensureLoaded();
            releaseFocus(true);
        } else {
            releaseFocus(true);
        }
        Qt.callLater(_requestAllRepaints);
    }

    onVisibleChanged: {
        if (!visible) {
            releaseFocus(true);
        } else {
            _syncFromEngine();
            Qt.callLater(_requestAllRepaints);
        }
    }

    Component.onDestruction: {
        Engine.clearInputs();
        if (Engine.state.phase === "playing" || Engine.state.phase === "clearing") {
            GameAudioService.recordScore("tetris", Engine.state.score);
            Engine.setPaused(true);
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    // =========================================================================
    // WAYLAND-SAFE KEYBOARD FOCUS SCOPE
    // =========================================================================
    FocusScope {
        id: gameKeyScope
        anchors.fill: parent
        focus: tetrisIsland.playFocused

        Keys.onPressed: event => {
            if (tetrisIsland.stage !== "expanded") {
                return;
            }
            // Escape immediately pauses and releases keyboard focus
            if (event.key === Qt.Key_Escape) {
                tetrisIsland.releaseFocus(true);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_M && !event.isAutoRepeat) {
                GameAudioService.toggleMute();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_R && !event.isAutoRepeat) {
                tetrisIsland.startNewRun();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_P && !event.isAutoRepeat) {
                tetrisIsland.togglePause();
                event.accepted = true;
                return;
            }

            // Start / Resume / Restart on Space or Enter
            if ((event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                && !event.isAutoRepeat) {
                if (tetrisIsland.phase === "idle") {
                    tetrisIsland.startNewRun();
                    event.accepted = true;
                    return;
                }
                if (tetrisIsland.phase === "paused") {
                    tetrisIsland.togglePause();
                    event.accepted = true;
                    return;
                }
                if (tetrisIsland.phase === "gameover") {
                    if (Date.now() - Engine.state.gameOverAtMs >= 220) {
                        tetrisIsland.startNewRun();
                    }
                    event.accepted = true;
                    return;
                }
            }

            if (tetrisIsland.phase !== "playing" && tetrisIsland.phase !== "clearing") {
                return;
            }

            const sfx = [];
            if ((event.key === Qt.Key_Left || event.key === Qt.Key_A) && !event.isAutoRepeat) {
                Engine.setDirectionHeld(-1, true, sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Right || event.key === Qt.Key_D) && !event.isAutoRepeat) {
                Engine.setDirectionHeld(1, true, sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Down || event.key === Qt.Key_S) && !event.isAutoRepeat) {
                Engine.setSoftDropHeld(true, sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Up || event.key === Qt.Key_X || event.key === Qt.Key_W) && !event.isAutoRepeat) {
                Engine.rotate(1, sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if ((event.key === Qt.Key_Z || event.key === Qt.Key_Control) && !event.isAutoRepeat) {
                Engine.rotate(-1, sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if (event.key === Qt.Key_Space && !event.isAutoRepeat) {
                Engine.hardDrop(sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            } else if ((event.key === Qt.Key_C || event.key === Qt.Key_Shift) && !event.isAutoRepeat) {
                Engine.holdPiece(sfx);
                tetrisIsland._handlePostAction(sfx);
                event.accepted = true;
            }
        }

        Keys.onReleased: event => {
            if (event.isAutoRepeat) {
                return;
            }
            const sfx = [];
            if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                Engine.setDirectionHeld(-1, false, sfx);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                Engine.setDirectionHeld(1, false, sfx);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                Engine.setSoftDropHeld(false, sfx);
                event.accepted = true;
            }
        }

        // =====================================================================
        // STAGE 1: MINIMAL (32x32 Luminous Jewel T-Tetromino)
        // =====================================================================
        Item {
            id: minimalView
            visible: tetrisIsland.stage === "minimal"
            anchors.centerIn: parent
            width: Theme.islandMinimalSize
            height: Theme.islandMinimalSize

            Canvas {
                id: minimalCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative
                onPaint: tetrisIsland._drawMinimalIcon(getContext("2d"))
            }
        }

        // =====================================================================
        // STAGE 2: EXTENDED (Hover — 288x116 OLED Status & Quick-Resume Card)
        // =====================================================================
        Item {
            id: extendedView
            visible: tetrisIsland.stage === "extended"
            anchors.fill: parent

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                spacing: 16

                // Left: Compact 54x76 Miniature OLED Matrix Snapshot
                Rectangle {
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 76
                    Layout.alignment: Qt.AlignVCenter
                    radius: 8
                    color: "#000000"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.12)
                    clip: true
                    antialiasing: true

                    Canvas {
                        id: extendedMiniCanvas
                        anchors.fill: parent
                        anchors.margins: 1
                        renderStrategy: Canvas.Cooperative
                        onPaint: tetrisIsland._drawExtendedMiniMatrix(getContext("2d"), width, height)
                        onVisibleChanged: if (visible) requestPaint()
                    }
                }

                // Right: Crisp Apple HIG Status + High Score + Quick-Resume Cue
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Text {
                        text: "Tetris"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: "HI " + tetrisIsland.formatScore6(tetrisIsland.highScore)
                        color: "#AEAEB2"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        visible: tetrisIsland.hasActiveRun
                        text: "SCORE " + tetrisIsland.formatScore6(tetrisIsland.score)
                            + " · LVL " + (tetrisIsland.level < 10 ? "0" : "") + tetrisIsland.level
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: tetrisIsland.hasActiveRun ? "Click to Resume" : "Click to Play"
                        color: tetrisIsland.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                        Layout.topMargin: 2
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!tetrisIsland.detached) {
                        ShellState.setExpanded("tetris");
                    }
                }
            }
        }

        // =====================================================================
        // STAGE 3: EXPANDED / DETACHED (436x492 Full OLED Arcade Cabinet)
        // =====================================================================
        ColumnLayout {
            id: expandedView
            visible: tetrisIsland.stage === "expanded"
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 4
            anchors.bottomMargin: 8
            spacing: 10

            // Top micro-bar: "TETRIS" + live B2B / COMBO pill + Pause / Restart / Mute
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                spacing: 6

                Text {
                    text: "TETRIS"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.4
                    textFormat: Text.PlainText
                }

                // Live B2B pill indicator
                Rectangle {
                    visible: tetrisIsland.b2b && tetrisIsland.hasActiveRun
                    Layout.preferredHeight: 18
                    Layout.preferredWidth: b2bLabel.implicitWidth + 12
                    radius: 9
                    color: Qt.rgba(0.0, 0.94, 0.94, 0.16)
                    antialiasing: true

                    Text {
                        id: b2bLabel
                        anchors.centerIn: parent
                        text: "B2B"
                        color: "#00F0F0"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 0.6
                        textFormat: Text.PlainText
                    }
                }

                // Live Combo pill indicator
                Rectangle {
                    visible: tetrisIsland.combo >= 1 && tetrisIsland.hasActiveRun
                    Layout.preferredHeight: 18
                    Layout.preferredWidth: comboLabel.implicitWidth + 12
                    radius: 9
                    color: Qt.rgba(0.19, 0.82, 0.35, 0.18)
                    antialiasing: true

                    Text {
                        id: comboLabel
                        anchors.centerIn: parent
                        text: "COMBO ×" + tetrisIsland.combo
                        color: "#30D158"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                // Pause / Resume pill button (P)
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: pauseArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (pauseArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: pauseArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: (tetrisIsland.phase === "playing" || tetrisIsland.phase === "clearing") ? "\uf04c" : "\uf04b"
                        size: 10
                        color: "#F5F5F7"
                    }

                    MouseArea {
                        id: pauseArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            tetrisIsland.togglePause();
                            if (tetrisIsland.phase === "playing") {
                                tetrisIsland.acquireFocus();
                            }
                        }
                    }
                }

                // Restart pill button (R)
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: restartArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (restartArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: restartArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: "\uf01e"
                        size: 10
                        color: "#F5F5F7"
                    }

                    MouseArea {
                        id: restartArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: tetrisIsland.startNewRun()
                    }
                }

                // Mute pill button (M)
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: muteArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (muteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: muteArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: GameAudioService.muted ? "\uf6a9" : "\uf028"
                        size: 10
                        color: GameAudioService.muted ? "#8E8E93" : "#F5F5F7"
                    }

                    MouseArea {
                        id: muteArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            GameAudioService.toggleMute();
                            tetrisIsland.acquireFocus();
                        }
                    }
                }
            }

            // Balanced 3-Column Arcade Layout (Left 82 · Center 204x404 · Right 82)
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 404
                spacing: 12

                // -------------------------------------------------------------
                // LEFT COLUMN (width: 82): HOLD mini-box + Clean Tabular Stats
                // -------------------------------------------------------------
                ColumnLayout {
                    Layout.preferredWidth: 82
                    Layout.preferredHeight: 404
                    spacing: 16

                    // HOLD section
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: "HOLD"
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.0
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 68
                            Layout.preferredHeight: 54
                            radius: 10
                            color: "#000000"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, tetrisIsland.holdUsed ? 0.07 : 0.12)
                            antialiasing: true

                            Canvas {
                                id: holdCanvas
                                anchors.fill: parent
                                renderStrategy: Canvas.Cooperative
                                onPaint: tetrisIsland._drawHoldPreview(getContext("2d"), width, height)
                                onVisibleChanged: if (visible) requestPaint()
                            }
                        }
                    }

                    // Whisper-thin hairline divider (zero nested boxes)
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }

                    // Clean stacked tabular counters
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "SCORE"
                                color: "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                                textFormat: Text.PlainText
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: tetrisIsland.formatScore6(tetrisIsland.score)
                                color: "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "BEST"
                                color: "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                                textFormat: Text.PlainText
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: tetrisIsland.formatScore6(tetrisIsland.highScore)
                                color: "#00F0F0"
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "LEVEL"
                                color: "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                                textFormat: Text.PlainText
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: (tetrisIsland.level < 10 ? "0" : "") + String(tetrisIsland.level)
                                color: "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: "LINES"
                                color: "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.9
                                textFormat: Text.PlainText
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(tetrisIsland.lines)
                                color: "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }
                }

                // -------------------------------------------------------------
                // CENTER HERO (width: 204, height: 404): 10x20 OLED Matrix
                // -------------------------------------------------------------
                Item {
                    Layout.preferredWidth: 204
                    Layout.preferredHeight: 404

                    Rectangle {
                        id: wellFrame
                        x: 0
                        y: tetrisIsland.boardImpactY
                        width: 204
                        height: 404
                        radius: 10
                        color: "#000000"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.12)
                        clip: true
                        antialiasing: true

                        Canvas {
                            id: boardCanvas
                            x: 2
                            y: 2
                            width: 200
                            height: 400
                            renderStrategy: Canvas.Cooperative
                            onPaint: tetrisIsland._drawMainBoard(getContext("2d"), width, height)
                            onVisibleChanged: if (visible) requestPaint()
                        }

                        // Click to focus while playing
                        MouseArea {
                            anchors.fill: parent
                            visible: tetrisIsland.phase === "playing" || tetrisIsland.phase === "clearing"
                            onClicked: tetrisIsland.acquireFocus()
                        }

                        // Clean translucent Start / Paused / Game Over overlay
                        Rectangle {
                            id: stateOverlay
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 9
                            color: Qt.rgba(0, 0, 0, 0.74)
                            visible: tetrisIsland.phase === "idle"
                                || tetrisIsland.phase === "paused"
                                || tetrisIsland.phase === "gameover"
                            antialiasing: true

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 28
                                spacing: 10

                                // NEW BEST badge (Game Over only)
                                Rectangle {
                                    visible: tetrisIsland.phase === "gameover" && tetrisIsland.newBest
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredHeight: 20
                                    Layout.preferredWidth: newBestText.implicitWidth + 16
                                    radius: 10
                                    color: Qt.rgba(1.0, 0.84, 0.04, 0.18)
                                    antialiasing: true

                                    Text {
                                        id: newBestText
                                        anchors.centerIn: parent
                                        text: "NEW BEST"
                                        color: "#FFD60A"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 1.0
                                        textFormat: Text.PlainText
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (tetrisIsland.phase === "paused") return "Paused";
                                        if (tetrisIsland.phase === "gameover") return "Game Over";
                                        return "Tetris";
                                    }
                                    color: "#F5F5F7"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 20
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    visible: tetrisIsland.phase === "gameover"
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "SCORE  " + tetrisIsland.formatScore6(tetrisIsland.score)
                                    color: "#00F0F0"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }

                                // Solid Apple-style primary pill CTA
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 4
                                    Layout.preferredWidth: 118
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: overlayCtaArea.pressed
                                        ? Qt.rgba(0.0, 0.82, 0.82, 1.0)
                                        : (overlayCtaArea.containsMouse ? "#38F8F8" : "#00F0F0")
                                    scale: overlayCtaArea.pressed ? 0.94 : 1.0
                                    antialiasing: true

                                    Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: {
                                            if (tetrisIsland.phase === "paused") return "Resume";
                                            if (tetrisIsland.phase === "gameover") return "Restart";
                                            return "Play";
                                        }
                                        color: "#000000"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: overlayCtaArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (tetrisIsland.phase === "paused") {
                                                tetrisIsland.togglePause();
                                            } else {
                                                tetrisIsland.startNewRun();
                                            }
                                        }
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: {
                                        if (tetrisIsland.phase === "paused") return "Space or P to resume";
                                        if (tetrisIsland.phase === "gameover") return "Space to play again";
                                        return "Space or Click";
                                    }
                                    color: "#8E8E93"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (tetrisIsland.phase === "paused") {
                                        tetrisIsland.togglePause();
                                    } else {
                                        tetrisIsland.startNewRun();
                                    }
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------------
                // RIGHT COLUMN (width: 82): NEXT 3-Piece Preview Queue
                // -------------------------------------------------------------
                ColumnLayout {
                    Layout.preferredWidth: 82
                    Layout.preferredHeight: 404
                    spacing: 8

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "NEXT"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.0
                        textFormat: Text.PlainText
                    }

                    Canvas {
                        id: nextCanvas
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 74
                        Layout.preferredHeight: 180
                        renderStrategy: Canvas.Cooperative
                        onPaint: tetrisIsland._drawNextPreview(getContext("2d"), width, height)
                        onVisibleChanged: if (visible) requestPaint()
                    }

                    Item { Layout.fillHeight: true }
                }
            }

            // Subtle Bottom Controls Legend (10px, #6E6E73)
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: "←→ Move · ↑/Z Rotate · ↓ Soft · Space Drop · C Hold · P Pause"
                color: "#6E6E73"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.Medium
                textFormat: Text.PlainText
                elide: Text.ElideRight
            }
        }
    }
}
