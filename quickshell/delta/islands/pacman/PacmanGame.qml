import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: gameRoot

    // Layout & host integration
    property bool compact: false
    property bool activeStage: false
    property bool detached: false
    property bool showExpandButton: false
    property bool playFocused: false

    signal requestExpand()

    // Exact integer tile size: 10px in extended (280x310), 12px in expanded (336x372)
    readonly property int tilePx: compact ? 10 : 12
    readonly property int cols: 28
    readonly property int rows: 31
    readonly property int boardW: cols * tilePx
    readonly property int boardH: rows * tilePx

    // Game phase: "attract" | "ready" | "playing" | "eatpause" | "dying" | "levelclear" | "paused" | "gameover"
    property string phase: "attract"
    property int score: 0
    property int highScore: Math.max(GameAudioService.pacmanHighScore, score)
    property int level: 1
    property int lives: 3
    property bool extraLifeAwarded: false
    property int dotsRemaining: 244
    property int dotsEatenLevel: 0
    property int ghostCombo: 0
    property real phaseTimer: 0.0
    property real frightTimer: 0.0
    property real frightMax: 7.0
    property real waveTimer: 0.0
    property int waveIndex: 0
    property bool scatterMode: true
    property real animClock: 0.0
    property bool wakaToggle: false
    property bool mazeFlashWhite: false
    property int flashToggleCount: 0

    // Canonical board landmarks derived from the 28x31 maze array:
    // Row 12: "######.## ###--### ##.######" -> pink gate at cols 13..14 (midpoint x = 14.0)
    // Row 11: open corridor directly above the gate (y = 11.5)
    // Row 14: warp tunnel row (open at cols 0 and 27, y = 14.5) & ghost-house interior center
    readonly property int tunnelRow: 14
    readonly property int doorRow: 12
    readonly property int corridorRow: doorRow - 1
    readonly property real doorX: 14.0
    readonly property real houseCenterY: 14.5

    // Maze & entity state (exact tile-center contract: tile (c, r) has center (c + 0.5, r + 0.5))
    property var grid: []
    property var pac: ({
        x: 14.0, y: 23.5, dir: 2, queuedDir: 2, moving: false, mouthPhase: 0.0
    })
    property var ghosts: []
    property var activeFruit: null
    property var collectedFruits: []
    property var scorePopups: []
    property bool fruitSpawned70: false
    property bool fruitSpawned170: false

    // Directions: 0=Right, 1=Down, 2=Left, 3=Up
    readonly property var dirDx: [1, 0, -1, 0]
    readonly property var dirDy: [0, 1, 0, -1]

    readonly property var fruitCatalog: [
        { id: "cherry",     pts: 100,  color: "#FF3B30" },
        { id: "strawberry", pts: 300,  color: "#FF2D55" },
        { id: "peach",      pts: 500,  color: "#FF9F0A" },
        { id: "apple",      pts: 700,  color: "#FF453A" },
        { id: "melon",      pts: 1000, color: "#30D158" },
        { id: "galaxian",   pts: 2000, color: "#FFCC00" },
        { id: "bell",       pts: 3000, color: "#FFD60A" },
        { id: "key",        pts: 5000, color: "#64D2FF" }
    ]

    // Canonical 28 x 31 Namco Pac-Man Maze (exact 240 dots + 4 power pellets)
    readonly property var mazeTemplate: [
        "############################",
        "#............##............#",
        "#.####.#####.##.#####.####.#",
        "#o####.#####.##.#####.####o#",
        "#.####.#####.##.#####.####.#",
        "#..........................#",
        "#.####.##.########.##.####.#",
        "#.####.##.########.##.####.#",
        "#......##....##....##......#",
        "######.##### ## #####.######",
        "######.##### ## #####.######",
        "######.##          ##.######",
        "######.## ###--### ##.######",
        "######.## #      # ##.######",
        "TTTTTT.   #      #   .TTTTTT",
        "######.## #      # ##.######",
        "######.## ######## ##.######",
        "######.##          ##.######",
        "######.## ######## ##.######",
        "######.## ######## ##.######",
        "#............##............#",
        "#.####.#####.##.#####.####.#",
        "#.####.#####.##.#####.####.#",
        "#o..##.......  .......##..o#",
        "###.##.##.########.##.##.###",
        "###.##.##.########.##.##.###",
        "#......##....##....##......#",
        "#.##########.##.##########.#",
        "#.##########.##.##########.#",
        "#..........................#",
        "############################"
    ]

    readonly property bool isLoopRunning: activeStage && visible && (
        phase === "ready"
        || phase === "playing"
        || phase === "eatpause"
        || phase === "dying"
        || phase === "levelclear"
    )

    // =========================================================================
    // FOCUS & LIFECYCLE SAFETY
    // =========================================================================
    function acquireFocus() {
        GameAudioService.ensureLoaded();
        playFocused = true;
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        Qt.callLater(() => {
            if (gameRoot.activeStage && gameRoot.playFocused) {
                pacKeyScope.forceActiveFocus();
            }
        });
    }

    function releaseFocus(shouldPause) {
        playFocused = false;
        if (shouldPause && (phase === "playing" || phase === "ready")) {
            phase = "paused";
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
        entityCanvas.requestPaint();
    }

    function pauseIfPlaying() {
        if (phase === "playing" || phase === "ready") {
            phase = "paused";
            entityCanvas.requestPaint();
        }
    }

    // =========================================================================
    // MAZE & GAME STATE HELPERS
    // =========================================================================
    function _fruitForLevel(lvl) {
        const idx = Math.min(fruitCatalog.length - 1, Math.max(0, lvl - 1));
        return fruitCatalog[idx];
    }

    function _loadMaze() {
        const g = [];
        let count = 0;
        for (let r = 0; r < rows; ++r) {
            const rowArr = [];
            const line = mazeTemplate[r];
            for (let c = 0; c < cols; ++c) {
                const ch = line.charAt(c);
                rowArr.push(ch);
                if (ch === "." || ch === "o") {
                    count += 1;
                }
            }
            g.push(rowArr);
        }
        grid = g;
        dotsRemaining = count;
        dotsEatenLevel = 0;
        fruitSpawned70 = false;
        fruitSpawned170 = false;
        activeFruit = null;
        mazeFlashWhite = false;
        mazeCanvas.requestPaint();
    }

    function _resetPositions() {
        pac = {
            x: 14.0,
            y: 23.5,
            dir: 2,
            queuedDir: 2,
            moving: false,
            mouthPhase: 0.25
        };

        // Dedicated Ghost-House State Machine:
        // "in_house" -> "exiting" -> "active" (or "frightened"), and "eaten" -> "entering" -> "exiting" -> "active"
        // Distinct scatter corners ensure all 4 ghosts split up immediately out of the gate.
        ghosts = [
            {
                name: "blinky",
                color: "#FF0000",
                x: doorX,
                y: corridorRow + 0.5,
                dir: 2,
                state: "active",
                scatterX: 25, scatterY: -2,
                releaseDots: -1,
                releaseTimer: 0.0,
                frightOnExit: false
            },
            {
                name: "pinky",
                color: "#FFB8FF",
                x: doorX,
                y: houseCenterY,
                dir: 3,
                state: "in_house",
                scatterX: 2, scatterY: -2,
                releaseDots: -1,
                releaseTimer: 0.5,
                frightOnExit: false
            },
            {
                name: "inky",
                color: "#00FFFF",
                x: 12.0,
                y: houseCenterY,
                dir: 3,
                state: "in_house",
                scatterX: 27, scatterY: 32,
                releaseDots: Math.max(10, 30 - (level - 1) * 5),
                releaseTimer: Math.max(2.0, 4.0 - (level - 1) * 0.4),
                frightOnExit: false
            },
            {
                name: "clyde",
                color: "#FFB852",
                x: 16.0,
                y: houseCenterY,
                dir: 3,
                state: "in_house",
                scatterX: 0, scatterY: 32,
                releaseDots: Math.max(20, 60 - (level - 1) * 8),
                releaseTimer: Math.max(4.0, 8.0 - (level - 1) * 0.6),
                frightOnExit: false
            }
        ];

        frightTimer = 0.0;
        ghostCombo = 0;
        waveIndex = 0;
        waveTimer = 0.0;
        scatterMode = true;
        scorePopups = [];
    }

    function initAttract() {
        score = 0;
        level = 1;
        lives = 3;
        extraLifeAwarded = false;
        collectedFruits = [];
        _loadMaze();
        _resetPositions();
        phase = "attract";
        entityCanvas.requestPaint();
    }

    function startNewGame() {
        GameAudioService.ensureLoaded();
        score = 0;
        level = 1;
        lives = 3;
        extraLifeAwarded = false;
        collectedFruits = [];
        _loadMaze();
        _resetPositions();
        phase = "ready";
        phaseTimer = 2.55;
        GameAudioService.play("pac_start");
        entityCanvas.requestPaint();
    }

    function _startNextLevel() {
        level += 1;
        _loadMaze();
        _resetPositions();
        phase = "ready";
        phaseTimer = 1.65;
        entityCanvas.requestPaint();
    }

    function _addScore(pts) {
        score += pts;
        if (score > highScore) {
            highScore = score;
        }
        if (!extraLifeAwarded && score >= 10000) {
            extraLifeAwarded = true;
            lives = Math.min(5, lives + 1);
            GameAudioService.play("pac_fruit");
        }
    }

    function _tileAt(c, r) {
        if (r < 0 || r >= rows) {
            return "#";
        }
        let wc = c;
        if (r === tunnelRow) {
            wc = ((c % cols) + cols) % cols;
        } else if (c < 0 || c >= cols) {
            return "#";
        }
        return grid[r][wc];
    }

    function _isWallForPac(c, r) {
        const t = _tileAt(c, r);
        return t === "#" || t === "-";
    }

    function _isWallForGhost(c, r, ghostState) {
        const t = _tileAt(c, r);
        if (t === "#") {
            return true;
        }
        if (t === "-" && ghostState !== "eaten" && ghostState !== "exiting" && ghostState !== "entering") {
            return true;
        }
        return false;
    }

    function _inTunnel(x, y) {
        const r = Math.floor(y);
        return r === tunnelRow && (x < 6.0 || x >= 22.0);
    }

    function _wrapTunnelX(x) {
        let nx = x;
        while (nx < 0.0) nx += cols;
        while (nx >= cols) nx -= cols;
        return nx;
    }

    function _opposite(d) {
        return (d + 2) % 4;
    }

    function _spawnPopup(tx, ty, text, color) {
        scorePopups.push({
            x: tx,
            y: ty,
            text: String(text),
            color: color || "#64D2FF",
            ttl: 0.95
        });
    }

    // =========================================================================
    // PHYSICS & CLASSIC GHOST AI TICK
    // =========================================================================
    function _updateWaveSchedule(dt) {
        if (frightTimer > 0) {
            frightTimer -= dt;
            if (frightTimer <= 0) {
                frightTimer = 0;
                ghostCombo = 0;
                for (let i = 0; i < ghosts.length; ++i) {
                    ghosts[i].frightOnExit = false;
                    if (ghosts[i].state === "frightened") {
                        ghosts[i].state = "active";
                    }
                }
            }
            return;
        }

        const fastScale = Math.max(0.55, 1.0 - (level - 1) * 0.08);
        const schedule = [
            7.0 * fastScale, 20.0,
            7.0 * fastScale, 20.0,
            5.0 * fastScale, 20.0,
            5.0 * fastScale, 999999.0
        ];
        waveTimer += dt;
        if (waveIndex < schedule.length - 1 && waveTimer >= schedule[waveIndex]) {
            waveTimer = 0;
            waveIndex += 1;
            scatterMode = (waveIndex % 2 === 0);
            // Authentic Namco rule: active ghosts immediately reverse on scatter/chase switch
            for (let i = 0; i < ghosts.length; ++i) {
                if (ghosts[i].state === "active") {
                    ghosts[i].dir = _opposite(ghosts[i].dir);
                }
            }
        }
    }

    function _movePacMan(dt) {
        const baseSpeed = Math.min(9.6, 7.6 + (level - 1) * 0.25);
        const spd = frightTimer > 0 ? baseSpeed * 1.04 : baseSpeed;
        const dist = spd * dt;

        // Immediate 180-degree reversal
        if (pac.queuedDir === _opposite(pac.dir)) {
            pac.dir = pac.queuedDir;
        }

        const tc = Math.floor(pac.x);
        const tr = Math.floor(pac.y);
        const cx = tc + 0.5;
        const cy = tr + 0.5;
        const nearCenter = Math.abs(pac.x - cx) <= 0.34 && Math.abs(pac.y - cy) <= 0.34;

        // Smooth buffered cornering at exact tile centers (col + 0.5, row + 0.5)
        if (pac.queuedDir !== pac.dir && nearCenter) {
            const nc = tc + dirDx[pac.queuedDir];
            const nr = tr + dirDy[pac.queuedDir];
            if (!_isWallForPac(nc, nr)) {
                pac.x = cx;
                pac.y = cy;
                pac.dir = pac.queuedDir;
            }
        }

        // Advance along current direction with perpendicular axis locked to tile center
        const dx = dirDx[pac.dir];
        const dy = dirDy[pac.dir];
        const curC = Math.floor(pac.x);
        const curR = Math.floor(pac.y);
        const curCx = curC + 0.5;
        const curCy = curR + 0.5;

        if (dx !== 0) {
            pac.y = curCy;
        } else {
            pac.x = curCx;
        }

        const nextX = pac.x + dx * dist;
        const nextY = pac.y + dy * dist;
        const blocked = _isWallForPac(curC + dx, curR + dy);

        if (blocked) {
            if ((dx > 0 && nextX >= curCx) || (dx < 0 && nextX <= curCx)) {
                pac.x = curCx;
                pac.moving = false;
            } else if ((dy > 0 && nextY >= curCy) || (dy < 0 && nextY <= curCy)) {
                pac.y = curCy;
                pac.moving = false;
            } else {
                pac.x = nextX;
                pac.y = nextY;
                pac.moving = true;
            }
        } else {
            pac.x = nextX;
            pac.y = nextY;
            pac.moving = true;
        }

        // Warp tunnel wrap-around when crossing left/right edges on tunnelRow
        if (Math.floor(pac.y) === tunnelRow && (pac.x < 0.0 || pac.x >= cols)) {
            pac.x = _wrapTunnelX(pac.x);
            pac.y = tunnelRow + 0.5;
        }

        if (pac.moving) {
            pac.mouthPhase = (pac.mouthPhase + dt * 11.5) % 1.0;
        }

        // Dot / Power Pellet consumption
        const pc = Math.floor(pac.x);
        const pr = Math.floor(pac.y);
        if (pr >= 0 && pr < rows && pc >= 0 && pc < cols) {
            const cell = grid[pr][pc];
            if (cell === "." || cell === "o") {
                grid[pr][pc] = " ";
                dotsRemaining -= 1;
                dotsEatenLevel += 1;

                if (cell === ".") {
                    _addScore(10);
                    wakaToggle = !wakaToggle;
                    GameAudioService.play(wakaToggle ? "pac_waka1" : "pac_waka2");
                } else {
                    _addScore(50);
                    ghostCombo = 0;
                    frightMax = Math.max(1.6, 7.0 - (level - 1) * 0.65);
                    frightTimer = frightMax;
                    for (let i = 0; i < ghosts.length; ++i) {
                        const gh = ghosts[i];
                        if (gh.state === "active" || gh.state === "frightened") {
                            gh.state = "frightened";
                            gh.dir = _opposite(gh.dir);
                        } else if (gh.state === "in_house" || gh.state === "exiting") {
                            gh.frightOnExit = true;
                        }
                    }
                    GameAudioService.play("pac_power");
                }

                // Bonus fruit triggers at 70 and 170 dots eaten
                if (!fruitSpawned70 && dotsEatenLevel >= 70) {
                    fruitSpawned70 = true;
                    const f = _fruitForLevel(level);
                    activeFruit = { id: f.id, pts: f.pts, color: f.color, ttl: 9.5 };
                } else if (!fruitSpawned170 && dotsEatenLevel >= 170) {
                    fruitSpawned170 = true;
                    const f = _fruitForLevel(level);
                    activeFruit = { id: f.id, pts: f.pts, color: f.color, ttl: 9.5 };
                }

                // Level clear!
                if (dotsRemaining <= 0) {
                    phase = "levelclear";
                    phaseTimer = 1.85;
                    flashToggleCount = 0;
                    mazeFlashWhite = false;
                    GameAudioService.play("pac_level");
                    GameAudioService.recordScore("pacman", score);
                }
            }
        }

        // Bonus fruit pickup at (14.0, 17.5)
        if (activeFruit) {
            activeFruit.ttl -= dt;
            if (activeFruit.ttl <= 0) {
                activeFruit = null;
            } else {
                const fdx = pac.x - 14.0;
                const fdy = pac.y - 17.5;
                if (fdx * fdx + fdy * fdy < 0.65) {
                    _addScore(activeFruit.pts);
                    _spawnPopup(14.0, 17.5, activeFruit.pts, "#FFB8FF");
                    const nextCollected = collectedFruits.slice();
                    nextCollected.push(activeFruit.id);
                    if (nextCollected.length > 7) {
                        nextCollected.shift();
                    }
                    collectedFruits = nextCollected;
                    activeFruit = null;
                    GameAudioService.play("pac_fruit");
                }
            }
        }
    }

    function _ghostTargetFor(g) {
        if (g.state === "eaten") {
            return { x: Math.floor(doorX), y: corridorRow };
        }
        if (scatterMode) {
            return { x: g.scatterX, y: g.scatterY };
        }

        const pc = Math.floor(pac.x);
        const pr = Math.floor(pac.y);
        const pdx = dirDx[pac.dir];
        const pdy = dirDy[pac.dir];

        if (g.name === "blinky") {
            return { x: pc, y: pr };
        }
        if (g.name === "pinky") {
            return { x: pc + pdx * 4, y: pr + pdy * 4 };
        }
        if (g.name === "inky") {
            const blinky = ghosts[0];
            const bc = Math.floor(blinky.x);
            const br = Math.floor(blinky.y);
            const pivotX = pc + pdx * 2;
            const pivotY = pr + pdy * 2;
            return {
                x: pivotX + (pivotX - bc),
                y: pivotY + (pivotY - br)
            };
        }
        // Clyde: chase when > 8 tiles away, scatter to bottom-left corner when closer
        const distSq = (g.x - pac.x) * (g.x - pac.x) + (g.y - pac.y) * (g.y - pac.y);
        if (distSq > 64.0) {
            return { x: pc, y: pr };
        }
        return { x: g.scatterX, y: g.scatterY };
    }

    function _chooseGhostDir(g, col, row) {
        const rev = _opposite(g.dir);
        // Canonical arcade tie-breaking order: UP (3), LEFT (2), DOWN (1), RIGHT (0)
        const order = [3, 2, 1, 0];
        const validDirs = [];

        for (let k = 0; k < 4; ++k) {
            const d = order[k];
            if (d === rev) {
                continue;
            }
            const nc = col + dirDx[d];
            const nr = row + dirDy[d];
            if (!_isWallForGhost(nc, nr, g.state)) {
                validDirs.push(d);
            }
        }

        if (validDirs.length > 0) {
            if (validDirs.length === 1) {
                return validDirs[0];
            }
            if (g.state === "frightened") {
                return validDirs[Math.floor(Math.random() * validDirs.length)];
            }
            const target = _ghostTargetFor(g);
            let bestDir = validDirs[0];
            let bestDist = 1e12;
            for (let k = 0; k < validDirs.length; ++k) {
                const d = validDirs[k];
                const nx = col + dirDx[d];
                const ny = row + dirDy[d];
                const ddx = nx - target.x;
                const ddy = ny - target.y;
                const dSq = ddx * ddx + ddy * ddy;
                if (dSq < bestDist) {
                    bestDist = dSq;
                    bestDir = d;
                }
            }
            return bestDir;
        }

        // Zero-freeze failsafe: allow reversing first, then any open cardinal neighbor
        const revC = col + dirDx[rev];
        const revR = row + dirDy[rev];
        if (!_isWallForGhost(revC, revR, g.state)) {
            return rev;
        }
        for (let k = 0; k < 4; ++k) {
            const d = order[k];
            if (!_isWallForGhost(col + dirDx[d], row + dirDy[d], g.state)) {
                return d;
            }
        }
        return g.dir;
    }

    function _stepGhostAlongGrid(g, totalDist) {
        let remaining = totalDist;
        const eps = 1e-5;
        let guard = 0;

        while (remaining > eps && guard < 8) {
            guard += 1;

            let dx = dirDx[g.dir];
            let dy = dirDy[g.dir];

            // Wrap tunnel coordinates cleanly only when crossing left/right edges
            if (Math.floor(g.y) === tunnelRow && (g.x < 0.0 || g.x >= cols)) {
                g.x = _wrapTunnelX(g.x);
                g.y = tunnelRow + 0.5;
            }

            const curCol = Math.floor(g.x);
            const curRow = Math.floor(g.y);
            const curCx = curCol + 0.5;
            const curCy = curRow + 0.5;

            if (g.state === "eaten" && curRow === corridorRow && (curCol === 13 || curCol === 14) && Math.abs(g.y - curCy) <= eps) {
                g.state = "entering";
                g.dir = 1;
                break;
            }

            // If sitting on a tile center and immediate tile ahead is blocked (e.g. post-reverse),
            // pick a valid direction immediately before advancing.
            if (Math.abs(g.x - curCx) <= eps && Math.abs(g.y - curCy) <= eps) {
                if (_isWallForGhost(curCol + dx, curRow + dy, g.state)) {
                    g.x = curCx;
                    g.y = curCy;
                    g.dir = _chooseGhostDir(g, curCol, curRow);
                    dx = dirDx[g.dir];
                    dy = dirDy[g.dir];
                }
            }

            // Compute exact distance along (dx, dy) to the upcoming tile center (col + 0.5, row + 0.5)
            let targetCx = curCx;
            let targetCy = curCy;
            let distToCenter = 0.0;

            if (dx > 0) {
                targetCx = (g.x < curCx - eps) ? curCx : (curCol + 1.5);
                targetCy = curCy;
                distToCenter = targetCx - g.x;
            } else if (dx < 0) {
                targetCx = (g.x > curCx + eps) ? curCx : (curCol - 0.5);
                targetCy = curCy;
                distToCenter = g.x - targetCx;
            } else if (dy > 0) {
                targetCx = curCx;
                targetCy = (g.y < curCy - eps) ? curCy : (curRow + 1.5);
                distToCenter = targetCy - g.y;
            } else {
                targetCx = curCx;
                targetCy = (g.y > curCy + eps) ? curCy : (curRow - 0.5);
                distToCenter = g.y - targetCy;
            }

            if (remaining < distToCenter - eps) {
                g.x += dx * remaining;
                g.y += dy * remaining;
                // Lock perpendicular coordinate cleanly to tile center
                if (dx !== 0) {
                    g.y = Math.floor(g.y) + 0.5;
                } else {
                    g.x = Math.floor(g.x) + 0.5;
                }
                if (Math.floor(g.y) === tunnelRow && (g.x < 0.0 || g.x >= cols)) {
                    g.x = _wrapTunnelX(g.x);
                    g.y = tunnelRow + 0.5;
                }
                break;
            }

            // Cross & snap strictly onto the upcoming tile center
            g.x = targetCx;
            g.y = targetCy;
            remaining -= Math.max(0.0, distToCenter);

            if (Math.floor(g.y) === tunnelRow && (g.x < 0.0 || g.x >= cols)) {
                g.x = _wrapTunnelX(g.x);
                g.y = tunnelRow + 0.5;
            }

            const snapCol = Math.floor(g.x);
            const snapRow = Math.floor(g.y);

            // Eaten eyes reached tile center directly above the ghost-house pink gate -> enter house
            if (g.state === "eaten" && snapRow === corridorRow && (snapCol === 13 || snapCol === 14)) {
                g.state = "entering";
                g.dir = 1;
                break;
            }

            // Pick next direction at this tile center and continue loop with leftover remaining distance
            g.dir = _chooseGhostDir(g, snapCol, snapRow);
        }
    }

    function _moveGhosts(dt) {
        const baseGhostSpd = Math.min(9.2, 6.95 + (level - 1) * 0.27);
        const exitSpeed = 4.2;
        const enterSpeed = 11.0;
        const exitTargetY = corridorRow + 0.5;

        for (let i = 0; i < ghosts.length; ++i) {
            const g = ghosts[i];

            // 1. Inside ghost house: gentle bobbing until staggered release timer or dot count
            if (g.state === "in_house") {
                g.releaseTimer -= dt;
                g.y = houseCenterY + Math.sin(animClock * 6.0 + i * 1.4) * 0.26;
                g.dir = Math.cos(animClock * 6.0 + i * 1.4) >= 0 ? 1 : 3;
                const dotTrigger = (g.releaseDots > 0 && dotsEatenLevel >= g.releaseDots);
                if (g.releaseTimer <= 0.0 || dotTrigger) {
                    g.y = houseCenterY;
                    g.state = "exiting";
                }
                continue;
            }

            // 2. Smooth exit through pink gate (bypasses wall checks, snaps cleanly onto corridor tile center)
            if (g.state === "exiting") {
                const step = exitSpeed * dt;
                if (Math.abs(g.x - doorX) > 1e-4) {
                    const sign = doorX > g.x ? 1 : -1;
                    g.dir = sign > 0 ? 0 : 2;
                    g.x += sign * Math.min(step, Math.abs(doorX - g.x));
                    g.y = houseCenterY;
                } else {
                    g.x = doorX;
                    g.dir = 3;
                    g.y = Math.max(exitTargetY, g.y - step);
                    if (g.y <= exitTargetY + 1e-4) {
                        // Snap cleanly onto nearest walkable corridor tile center above the gate
                        g.x = 13.5;
                        g.y = exitTargetY;
                        g.dir = 2;
                        g.state = (frightTimer > 0 && g.frightOnExit) ? "frightened" : "active";
                        g.frightOnExit = false;
                    }
                }
                continue;
            }

            // 3. Eaten eyes gliding smoothly down through the pink gate into the house to respawn
            if (g.state === "entering") {
                const step = enterSpeed * dt;
                if (Math.abs(g.x - doorX) > 1e-4) {
                    const sign = doorX > g.x ? 1 : -1;
                    g.dir = sign > 0 ? 0 : 2;
                    g.x += sign * Math.min(step, Math.abs(doorX - g.x));
                    g.y = exitTargetY;
                } else {
                    g.x = doorX;
                    g.dir = 1;
                    g.y = Math.min(houseCenterY, g.y + step);
                    if (g.y >= houseCenterY - 1e-4) {
                        g.y = houseCenterY;
                        g.frightOnExit = false;
                        g.state = "exiting";
                        g.dir = 3;
                    }
                }
                continue;
            }

            // 4. Active, Frightened, or Eaten ghosts: deterministic tile-center stepper
            // Zero ghost-vs-ghost blocking — ghosts pass cleanly through one another.
            let spd = baseGhostSpd;
            if (g.state === "eaten") {
                spd = baseGhostSpd * 2.05;
            } else if (g.state === "frightened") {
                spd = baseGhostSpd * 0.56;
            } else if (_inTunnel(g.x, g.y)) {
                spd = baseGhostSpd * 0.55;
            } else if (g.name === "blinky") {
                if (dotsRemaining <= 10) spd *= 1.11;
                else if (dotsRemaining <= 20) spd *= 1.06;
            }

            _stepGhostAlongGrid(g, spd * dt);
        }
    }

    function _checkGhostCollisions() {
        for (let i = 0; i < ghosts.length; ++i) {
            const g = ghosts[i];
            if (g.state !== "active" && g.state !== "frightened") {
                continue;
            }
            const dx = g.x - pac.x;
            const dy = g.y - pac.y;
            if (dx * dx + dy * dy < 0.48) {
                if (g.state === "frightened") {
                    g.state = "eaten";
                    g.frightOnExit = false;
                    ghostCombo += 1;
                    const pts = 200 * Math.pow(2, Math.min(3, ghostCombo - 1));
                    _addScore(pts);
                    _spawnPopup(g.x, g.y, pts, "#64D2FF");
                    GameAudioService.play("pac_eat_ghost");
                    phase = "eatpause";
                    phaseTimer = 0.36;
                    return;
                } else {
                    phase = "dying";
                    phaseTimer = 1.32;
                    GameAudioService.play("pac_death");
                    GameAudioService.recordScore("pacman", score);
                    return;
                }
            }
        }
    }

    function _tick(dtSec) {
        const dt = Math.min(0.05, Math.max(0.001, dtSec));
        animClock += dt;

        // Update floating score popups
        if (scorePopups.length > 0) {
            const alive = [];
            for (let i = 0; i < scorePopups.length; ++i) {
                scorePopups[i].ttl -= dt;
                if (scorePopups[i].ttl > 0) {
                    alive.push(scorePopups[i]);
                }
            }
            scorePopups = alive;
        }

        if (phase === "ready") {
            phaseTimer -= dt;
            if (phaseTimer <= 0) {
                phase = "playing";
            }
            entityCanvas.requestPaint();
            return;
        }

        if (phase === "eatpause") {
            phaseTimer -= dt;
            if (phaseTimer <= 0) {
                phase = "playing";
            }
            entityCanvas.requestPaint();
            return;
        }

        if (phase === "dying") {
            phaseTimer -= dt;
            if (phaseTimer <= 0) {
                lives -= 1;
                if (lives <= 0) {
                    phase = "gameover";
                    GameAudioService.recordScore("pacman", score);
                } else {
                    _resetPositions();
                    phase = "ready";
                    phaseTimer = 1.45;
                }
            }
            entityCanvas.requestPaint();
            return;
        }

        if (phase === "levelclear") {
            phaseTimer -= dt;
            const stepIdx = Math.floor((1.85 - phaseTimer) / 0.22);
            if (stepIdx !== flashToggleCount) {
                flashToggleCount = stepIdx;
                mazeFlashWhite = (stepIdx % 2 === 1);
                mazeCanvas.requestPaint();
            }
            if (phaseTimer <= 0) {
                _startNextLevel();
            }
            entityCanvas.requestPaint();
            return;
        }

        if (phase === "playing") {
            _updateWaveSchedule(dt);
            _movePacMan(dt);
            if (phase === "playing") {
                _moveGhosts(dt);
                _checkGhostCollisions();
            }
            entityCanvas.requestPaint();
        }
    }

    // =========================================================================
    // MAZE RENDERER (Double-Stroke Rounded Royal Arcade Blue #2121DE)
    // =========================================================================
    function _isWallCell(c, r) {
        if (r < 0 || r >= rows || c < 0 || c >= cols) return true;
        return mazeTemplate[r].charAt(c) === "#";
    }

    function _drawMaze(ctx) {
        const w = mazeCanvas.width;
        const h = mazeCanvas.height;
        const ts = tilePx;

        ctx.fillStyle = "#000000";
        ctx.fillRect(0, 0, w, h);

        const wallColor = mazeFlashWhite ? "#FFFFFF" : "#2121DE";
        const strokeW = Math.max(1.5, ts * 0.19);
        const pad = Math.max(2, Math.floor(ts * 0.24));

        // Subtle filled dark-blue core on outer border / walls for crisp arcade double-stroke contrast
        ctx.strokeStyle = wallColor;
        ctx.lineWidth = strokeW;
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        // Draw crisp wall edge segments wherever a wall borders a walkable corridor
        for (let r = 0; r < rows; ++r) {
            for (let c = 0; c < cols; ++c) {
                if (!_isWallCell(c, r)) {
                    continue;
                }
                const nOpen = r > 0 && !_isWallCell(c, r - 1);
                const sOpen = r < rows - 1 && !_isWallCell(c, r + 1);
                const wOpen = c > 0 && !_isWallCell(c - 1, r);
                const eOpen = c < cols - 1 && !_isWallCell(c + 1, r);

                const x0 = c * ts;
                const y0 = r * ts;
                const x1 = x0 + ts;
                const y1 = y0 + ts;

                // Top corridor-facing wall edge
                if (nOpen) {
                    const lx = wOpen ? (x0 + pad) : x0;
                    const rx = eOpen ? (x1 - pad) : x1;
                    ctx.beginPath();
                    ctx.moveTo(lx, y0 + pad);
                    ctx.lineTo(rx, y0 + pad);
                    ctx.stroke();
                }
                // Bottom corridor-facing wall edge
                if (sOpen) {
                    const lx = wOpen ? (x0 + pad) : x0;
                    const rx = eOpen ? (x1 - pad) : x1;
                    ctx.beginPath();
                    ctx.moveTo(lx, y1 - pad);
                    ctx.lineTo(rx, y1 - pad);
                    ctx.stroke();
                }
                // Left corridor-facing wall edge
                if (wOpen) {
                    const ty = nOpen ? (y0 + pad) : y0;
                    const by = sOpen ? (y1 - pad) : y1;
                    ctx.beginPath();
                    ctx.moveTo(x0 + pad, ty);
                    ctx.lineTo(x0 + pad, by);
                    ctx.stroke();
                }
                // Right corridor-facing wall edge
                if (eOpen) {
                    const ty = nOpen ? (y0 + pad) : y0;
                    const by = sOpen ? (y1 - pad) : y1;
                    ctx.beginPath();
                    ctx.moveTo(x1 - pad, ty);
                    ctx.lineTo(x1 - pad, by);
                    ctx.stroke();
                }

                // Rounded outer corner arcs where two perpendicular edges meet
                if (nOpen && wOpen) {
                    ctx.beginPath();
                    ctx.arc(x0 + pad, y0 + pad, 0.5, Math.PI, Math.PI * 1.5);
                    ctx.stroke();
                }

                // Inner concave corner connectors (diagonal open, both adjacent walls)
                const nwOpen = r > 0 && c > 0 && !_isWallCell(c - 1, r - 1);
                const neOpen = r > 0 && c < cols - 1 && !_isWallCell(c + 1, r - 1);
                const swOpen = r < rows - 1 && c > 0 && !_isWallCell(c - 1, r + 1);
                const seOpen = r < rows - 1 && c < cols - 1 && !_isWallCell(c + 1, r + 1);

                if (nwOpen && !nOpen && !wOpen) {
                    ctx.beginPath();
                    ctx.moveTo(x0, y0 + pad);
                    ctx.quadraticCurveTo(x0 + pad, y0 + pad, x0 + pad, y0);
                    ctx.stroke();
                }
                if (neOpen && !nOpen && !eOpen) {
                    ctx.beginPath();
                    ctx.moveTo(x1, y0 + pad);
                    ctx.quadraticCurveTo(x1 - pad, y0 + pad, x1 - pad, y0);
                    ctx.stroke();
                }
                if (swOpen && !sOpen && !wOpen) {
                    ctx.beginPath();
                    ctx.moveTo(x0, y1 - pad);
                    ctx.quadraticCurveTo(x0 + pad, y1 - pad, x0 + pad, y1);
                    ctx.stroke();
                }
                if (seOpen && !sOpen && !eOpen) {
                    ctx.beginPath();
                    ctx.moveTo(x1, y1 - pad);
                    ctx.quadraticCurveTo(x1 - pad, y1 - pad, x1 - pad, y1);
                    ctx.stroke();
                }
            }
        }

        // Authentic outer arcade double-line cabinet perimeter (broken at row 14 warp tunnel)
        ctx.strokeStyle = wallColor;
        ctx.lineWidth = Math.max(1.2, ts * 0.14);
        const m = 1.2;
        const tunnelTop = 14 * ts - 1;
        const tunnelBot = 15 * ts + 1;
        ctx.beginPath();
        // Top + upper-left + upper-right down to warp tunnel
        ctx.moveTo(m, tunnelTop);
        ctx.lineTo(m, m + 4);
        ctx.quadraticCurveTo(m, m, m + 4, m);
        ctx.lineTo(w - m - 4, m);
        ctx.quadraticCurveTo(w - m, m, w - m, m + 4);
        ctx.lineTo(w - m, tunnelTop);
        ctx.stroke();

        ctx.beginPath();
        // Lower-left + bottom + lower-right from warp tunnel
        ctx.moveTo(m, tunnelBot);
        ctx.lineTo(m, h - m - 4);
        ctx.quadraticCurveTo(m, h - m, m + 4, h - m);
        ctx.lineTo(w - m - 4, h - m);
        ctx.quadraticCurveTo(w - m, h - m, w - m, h - m - 4);
        ctx.lineTo(w - m, tunnelBot);
        ctx.stroke();

        // Pink ghost-house door (#FFB8FF) at row 12 cols 13..14
        ctx.fillStyle = "#FFB8FF";
        ctx.fillRect(13 * ts, 12 * ts + Math.floor(ts * 0.35), ts * 2, Math.max(2, Math.round(ts * 0.28)));
    }

    // =========================================================================
    // ENTITY RENDERER (Dots, Fruit, Pac-Man, 4 Classic Pixel Ghosts, Popups)
    // =========================================================================
    function _drawFruitIcon(ctx, fruitId, cx, cy, sz) {
        ctx.save();
        ctx.translate(cx, cy);
        const r = sz * 0.42;
        if (fruitId === "cherry") {
            ctx.strokeStyle = "#30D158";
            ctx.lineWidth = 1.5;
            ctx.beginPath();
            ctx.moveTo(-r * 0.4, 0);
            ctx.quadraticCurveTo(0, -r * 1.1, r * 0.4, -r * 0.9);
            ctx.moveTo(r * 0.45, r * 0.2);
            ctx.quadraticCurveTo(r * 0.35, -r * 0.5, r * 0.4, -r * 0.9);
            ctx.stroke();
            ctx.fillStyle = "#FF2D20";
            ctx.beginPath();
            ctx.arc(-r * 0.42, r * 0.35, r * 0.52, 0, Math.PI * 2);
            ctx.arc(r * 0.45, r * 0.45, r * 0.52, 0, Math.PI * 2);
            ctx.fill();
            ctx.fillStyle = "#FFFFFF";
            ctx.fillRect(-r * 0.62, r * 0.18, 1.5, 1.5);
            ctx.fillRect(r * 0.25, r * 0.28, 1.5, 1.5);
        } else if (fruitId === "strawberry") {
            ctx.fillStyle = "#FF2D55";
            ctx.beginPath();
            ctx.moveTo(0, r);
            ctx.quadraticCurveTo(-r * 0.95, 0, -r * 0.65, -r * 0.55);
            ctx.lineTo(r * 0.65, -r * 0.55);
            ctx.quadraticCurveTo(r * 0.95, 0, 0, r);
            ctx.fill();
            ctx.fillStyle = "#30D158";
            ctx.fillRect(-r * 0.6, -r * 0.85, r * 1.2, r * 0.35);
            ctx.fillStyle = "#FFFFFF";
            ctx.fillRect(-r * 0.3, -r * 0.1, 1.4, 1.4);
            ctx.fillRect(r * 0.2, 0, 1.4, 1.4);
            ctx.fillRect(-r * 0.05, r * 0.4, 1.4, 1.4);
        } else if (fruitId === "peach" || fruitId === "apple") {
            ctx.fillStyle = fruitId === "peach" ? "#FF9F0A" : "#FF3B30";
            ctx.beginPath();
            ctx.arc(0, r * 0.1, r * 0.85, 0, Math.PI * 2);
            ctx.fill();
            ctx.fillStyle = "#30D158";
            ctx.fillRect(0, -r * 0.95, r * 0.55, r * 0.35);
        } else if (fruitId === "melon") {
            ctx.fillStyle = "#30D158";
            ctx.beginPath();
            ctx.arc(0, 0, r * 0.9, 0, Math.PI * 2);
            ctx.fill();
            ctx.strokeStyle = "#124E22";
            ctx.lineWidth = 1.2;
            ctx.beginPath();
            ctx.arc(0, 0, r * 0.5, 0, Math.PI * 2);
            ctx.stroke();
        } else if (fruitId === "galaxian") {
            ctx.fillStyle = "#FFCC00";
            ctx.beginPath();
            ctx.moveTo(0, -r);
            ctx.lineTo(r * 0.95, r * 0.7);
            ctx.lineTo(0, r * 0.3);
            ctx.lineTo(-r * 0.95, r * 0.7);
            ctx.closePath();
            ctx.fill();
            ctx.fillStyle = "#FF3B30";
            ctx.fillRect(-r * 0.35, -r * 0.25, r * 0.7, r * 0.4);
        } else if (fruitId === "bell") {
            ctx.fillStyle = "#FFD60A";
            ctx.beginPath();
            ctx.arc(0, -r * 0.1, r * 0.72, Math.PI, 0);
            ctx.lineTo(r * 0.85, r * 0.65);
            ctx.lineTo(-r * 0.85, r * 0.65);
            ctx.closePath();
            ctx.fill();
            ctx.fillStyle = "#64D2FF";
            ctx.fillRect(-r * 0.22, r * 0.65, r * 0.44, r * 0.25);
        } else {
            // Key
            ctx.fillStyle = "#64D2FF";
            ctx.beginPath();
            ctx.arc(0, -r * 0.5, r * 0.45, 0, Math.PI * 2);
            ctx.fill();
            ctx.fillStyle = "#F5F5F7";
            ctx.fillRect(-1.5, -r * 0.1, 3, r * 1.05);
            ctx.fillRect(1.5, r * 0.45, r * 0.4, 2);
            ctx.fillRect(1.5, r * 0.78, r * 0.4, 2);
        }
        ctx.restore();
    }

    function _drawGhost(ctx, g, ts) {
        const cx = g.x * ts;
        const cy = g.y * ts;
        const r = ts * 0.62;
        const skirtFrame = Math.floor(animClock * 7.5) % 2;

        const isFright = g.state === "frightened" || ((g.state === "in_house" || g.state === "exiting") && g.frightOnExit && frightTimer > 0);
        const isEaten = g.state === "eaten" || g.state === "entering";
        const flashing = isFright && frightTimer <= 2.0 && (Math.floor(animClock * 9.0) % 2 === 0);

        if (!isEaten) {
            ctx.fillStyle = isFright ? (flashing ? "#FFFFFF" : "#2121DE") : g.color;
            ctx.beginPath();
            // Rounded classic arcade dome top
            ctx.arc(cx, cy - r * 0.12, r, Math.PI, 0, false);
            ctx.lineTo(cx + r, cy + r * 0.88);

            // Animated 2-frame scalloped bottom skirt
            const waves = 3;
            const segW = (r * 2) / waves;
            const baseY = cy + r * 0.88;
            const notchY = cy + r * 0.50;
            for (let i = waves - 1; i >= 0; --i) {
                const rx = cx - r + (i + 1) * segW;
                const lx = cx - r + i * segW;
                const mx = (lx + rx) * 0.5;
                if (skirtFrame === 0) {
                    ctx.lineTo(mx, notchY);
                    ctx.lineTo(lx, baseY);
                } else {
                    ctx.lineTo(rx - segW * 0.25, baseY);
                    ctx.lineTo(mx, notchY);
                    ctx.lineTo(lx + segW * 0.25, baseY);
                    ctx.lineTo(lx, notchY + (baseY - notchY) * 0.4);
                }
            }
            ctx.closePath();
            ctx.fill();
        }

        if (isFright) {
            // Classic frightened eyes + wavy pixel mouth
            const faceCol = flashing ? "#FF0000" : "#FFB8AE";
            ctx.fillStyle = faceCol;
            const eyeSz = Math.max(2, Math.round(r * 0.28));
            ctx.fillRect(Math.round(cx - r * 0.44), Math.round(cy - r * 0.26), eyeSz, eyeSz);
            ctx.fillRect(Math.round(cx + r * 0.16), Math.round(cy - r * 0.26), eyeSz, eyeSz);

            ctx.strokeStyle = faceCol;
            ctx.lineWidth = Math.max(1.2, r * 0.16);
            ctx.beginPath();
            const mw = r * 1.1;
            const my = cy + r * 0.34;
            ctx.moveTo(cx - mw * 0.5, my);
            for (let s = 1; s <= 4; ++s) {
                ctx.lineTo(cx - mw * 0.5 + (mw * s) / 4, my + (s % 2 === 1 ? -r * 0.16 : r * 0.14));
            }
            ctx.stroke();
        } else {
            // Directional white sclera + royal blue pupils
            const lookX = dirDx[g.dir] * r * 0.22;
            const lookY = dirDy[g.dir] * r * 0.20;
            const eyeRx = r * 0.28;
            const eyeRy = r * 0.36;
            const eyeY = cy - r * 0.18 + lookY * 0.4;

            ctx.fillStyle = "#FFFFFF";
            ctx.save();
            ctx.translate(cx - r * 0.34 + lookX * 0.35, eyeY);
            ctx.scale(eyeRx, eyeRy);
            ctx.beginPath();
            ctx.arc(0, 0, 1, 0, Math.PI * 2);
            ctx.fill();
            ctx.restore();

            ctx.save();
            ctx.translate(cx + r * 0.34 + lookX * 0.35, eyeY);
            ctx.scale(eyeRx, eyeRy);
            ctx.beginPath();
            ctx.arc(0, 0, 1, 0, Math.PI * 2);
            ctx.fill();
            ctx.restore();

            ctx.fillStyle = "#2121DE";
            const pupR = r * 0.17;
            ctx.beginPath();
            ctx.arc(cx - r * 0.34 + lookX, eyeY + lookY * 0.75, pupR, 0, Math.PI * 2);
            ctx.arc(cx + r * 0.34 + lookX, eyeY + lookY * 0.75, pupR, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    function _drawEntities(ctx) {
        const w = entityCanvas.width;
        const h = entityCanvas.height;
        const ts = tilePx;

        ctx.clearRect(0, 0, w, h);

        // 1. Remaining Dots (#FFB8AE) & Blinking Power Pellets
        const blinkOn = Math.floor(animClock * 4.5) % 2 === 0;
        const dotSz = Math.max(2, Math.round(ts * 0.22));
        const dotOff = Math.floor((ts - dotSz) * 0.5);
        const pelletR = ts * 0.34;

        ctx.fillStyle = "#FFB8AE";
        for (let r = 0; r < rows; ++r) {
            const row = grid[r];
            if (!row) continue;
            for (let c = 0; c < cols; ++c) {
                const ch = row[c];
                if (ch === ".") {
                    ctx.fillRect(c * ts + dotOff, r * ts + dotOff, dotSz, dotSz);
                } else if (ch === "o" && (blinkOn || phase === "attract" || phase === "ready")) {
                    ctx.beginPath();
                    ctx.arc((c + 0.5) * ts, (r + 0.5) * ts, pelletR, 0, Math.PI * 2);
                    ctx.fill();
                }
            }
        }

        // 2. Active Bonus Fruit below ghost house (13.5, 17)
        if (activeFruit) {
            _drawFruitIcon(ctx, activeFruit.id, 14.0 * ts, 17.5 * ts, ts * 1.35);
        }

        // 3. Pac-Man (directional chomp OR authentic radial slice-away death)
        const px = pac.x * ts;
        const py = pac.y * ts;
        const pacR = ts * 0.62;

        if (phase === "dying") {
            const progress = Math.max(0.0, Math.min(1.0, (1.32 - phaseTimer) / 1.05));
            if (progress < 0.94) {
                const slice = progress * Math.PI;
                ctx.fillStyle = "#FFCC00";
                ctx.beginPath();
                ctx.moveTo(px, py);
                ctx.arc(px, py, pacR, -Math.PI * 0.5 + slice, Math.PI * 1.5 - slice, false);
                ctx.closePath();
                ctx.fill();
            } else {
                // Iconic final starburst pop
                ctx.strokeStyle = "#FFCC00";
                ctx.lineWidth = 1.5;
                for (let k = 0; k < 8; ++k) {
                    const ang = (k * Math.PI) / 4;
                    ctx.beginPath();
                    ctx.moveTo(px + Math.cos(ang) * pacR * 0.35, py + Math.sin(ang) * pacR * 0.35);
                    ctx.lineTo(px + Math.cos(ang) * pacR * 0.95, py + Math.sin(ang) * pacR * 0.95);
                    ctx.stroke();
                }
            }
        } else if (phase !== "gameover") {
            const dirAngles = [0, Math.PI * 0.5, Math.PI, Math.PI * 1.5];
            const facing = dirAngles[pac.dir] || 0;
            const mouthOpen = (phase === "playing" && pac.moving)
                ? (0.04 + Math.abs(Math.sin(pac.mouthPhase * Math.PI)) * 0.34) * Math.PI
                : 0.18 * Math.PI;

            ctx.fillStyle = "#FFCC00";
            ctx.beginPath();
            ctx.moveTo(px, py);
            ctx.arc(px, py, pacR, facing + mouthOpen, facing + Math.PI * 2 - mouthOpen, false);
            ctx.closePath();
            ctx.fill();
        }

        // 4. All 4 Classic Ghosts in fixed deterministic order (Clyde -> Inky -> Pinky -> Blinky)
        //    so overlapping paths never z-fight or flicker (hidden during death burst / level clear)
        if (phase !== "dying" && phase !== "levelclear") {
            const drawOrder = [3, 2, 1, 0];
            for (let k = 0; k < drawOrder.length; ++k) {
                const g = ghosts[drawOrder[k]];
                if (g) {
                    _drawGhost(ctx, g, ts);
                }
            }
        }

        // 5. Floating arcade score popups (200 / 400 / 800 / 1600 / fruit)
        for (let p = 0; p < scorePopups.length; ++p) {
            const pop = scorePopups[p];
            ctx.fillStyle = pop.color;
            ctx.font = "bold " + Math.max(9, Math.round(ts * 0.92)) + "px \"" + Theme.fontFamily + "\", monospace";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(pop.text, pop.x * ts, pop.y * ts);
        }

        // 6. Iconic Arcade Prompts centered below the ghost house (row 17.5)
        const bannerX = 14.0 * ts;
        const bannerY = 17.5 * ts;
        const fontPx = compact ? 10 : 12;
        ctx.textAlign = "center";
        ctx.textBaseline = "middle";

        if (phase === "ready") {
            ctx.fillStyle = "#FFCC00";
            ctx.font = "bold " + fontPx + "px \"" + Theme.fontFamily + "\", monospace";
            ctx.fillText("READY!", bannerX, bannerY);
        } else if (phase === "gameover") {
            ctx.fillStyle = "#FF3B30";
            ctx.font = "bold " + fontPx + "px \"" + Theme.fontFamily + "\", monospace";
            ctx.fillText("GAME  OVER", bannerX, bannerY);
        } else if (phase === "paused") {
            ctx.fillStyle = "#FFFFFF";
            ctx.font = "bold " + fontPx + "px \"" + Theme.fontFamily + "\", monospace";
            ctx.fillText("PAUSED", bannerX, bannerY);
        } else if (phase === "attract") {
            ctx.fillStyle = "#FFCC00";
            ctx.font = "bold " + (fontPx - 1) + "px \"" + Theme.fontFamily + "\", monospace";
            ctx.fillText(playFocused ? "PRESS ARROWS" : "CLICK TO PLAY", bannerX, bannerY);
        }
    }

    // =========================================================================
    // VSYNC LOOP & LIFECYCLE HOOKS
    // =========================================================================
    FrameAnimation {
        running: gameRoot.isLoopRunning
        onTriggered: gameRoot._tick(frameTime)
    }

    Connections {
        target: ShellState
        function onIslandNeedsKeyboardChanged() {
            if (!gameRoot.detached && !ShellState.islandNeedsKeyboard && gameRoot.playFocused) {
                gameRoot.releaseFocus(true);
            }
        }
    }

    Component.onCompleted: {
        initAttract();
    }

    Component.onDestruction: {
        if (phase === "playing" || phase === "ready") {
            GameAudioService.recordScore("pacman", score);
            phase = "paused";
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    // =========================================================================
    // KEYBOARD FOCUS SCOPE & ARCADE CABINET LAYOUT
    // =========================================================================
    FocusScope {
        id: pacKeyScope
        anchors.fill: parent
        focus: gameRoot.playFocused

        Keys.onPressed: event => {
            if (!gameRoot.activeStage) {
                return;
            }
            if (event.key === Qt.Key_Escape) {
                gameRoot.releaseFocus(true);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_M && !event.isAutoRepeat) {
                GameAudioService.toggleMute();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_R && !event.isAutoRepeat) {
                gameRoot.startNewGame();
                event.accepted = true;
                return;
            }
            if ((event.key === Qt.Key_P || event.key === Qt.Key_Space) && !event.isAutoRepeat) {
                if (gameRoot.phase === "attract" || gameRoot.phase === "gameover") {
                    gameRoot.startNewGame();
                } else if (gameRoot.phase === "playing") {
                    gameRoot.phase = "paused";
                    entityCanvas.requestPaint();
                } else if (gameRoot.phase === "paused") {
                    gameRoot.phase = "playing";
                }
                event.accepted = true;
                return;
            }

            let nextDir = -1;
            if (event.key === Qt.Key_Right || event.key === Qt.Key_D) nextDir = 0;
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) nextDir = 1;
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) nextDir = 2;
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) nextDir = 3;

            if (nextDir !== -1) {
                if (gameRoot.phase === "attract" || gameRoot.phase === "gameover") {
                    gameRoot.startNewGame();
                    gameRoot.pac.queuedDir = nextDir;
                } else if (gameRoot.phase === "paused") {
                    gameRoot.pac.queuedDir = nextDir;
                    gameRoot.phase = "playing";
                } else {
                    gameRoot.pac.queuedDir = nextDir;
                }
                event.accepted = true;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: gameRoot.compact ? 8 : 10
            anchors.rightMargin: gameRoot.compact ? 8 : 10
            anchors.topMargin: gameRoot.compact ? 6 : 2
            anchors.bottomMargin: gameRoot.compact ? 6 : 4
            spacing: gameRoot.compact ? 5 : 6

            // -----------------------------------------------------------------
            // TOP ARCADE HUD: 1UP · HIGH SCORE · LVL · MUTE (+ EXPAND)
            // -----------------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: gameRoot.compact ? 28 : 30
                spacing: 8

                ColumnLayout {
                    spacing: 0
                    Text {
                        text: "1UP"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }
                    Text {
                        text: String(gameRoot.score)
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: gameRoot.compact ? 11 : 12
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 0
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "HIGH SCORE"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: String(gameRoot.highScore)
                        color: "#FFCC00"
                        font.family: Theme.fontFamily
                        font.pixelSize: gameRoot.compact ? 11 : 12
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                ColumnLayout {
                    spacing: 0
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: "LVL"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: (gameRoot.level < 10 ? "0" : "") + gameRoot.level
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: gameRoot.compact ? 11 : 12
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                // Mute Pill
                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: pacMuteArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (pacMuteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: pacMuteArea.pressed ? 0.94 : 1.0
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
                        id: pacMuteArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            GameAudioService.toggleMute();
                            gameRoot.acquireFocus();
                        }
                    }
                }

                // Optional Expand Pill (shown in docked extended quick-play)
                Rectangle {
                    visible: gameRoot.showExpandButton && !gameRoot.detached
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: 12
                    color: pacExpArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                    antialiasing: true

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: "\uf065"
                        size: 10
                        color: "#F5F5F7"
                    }

                    MouseArea {
                        id: pacExpArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            gameRoot.releaseFocus(false);
                            gameRoot.requestExpand();
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // CENTER: EXACT-INTEGER 28 x 31 CLASSIC MAZE VIEWPORT
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rectangle {
                    id: boardFrame
                    anchors.centerIn: parent
                    width: gameRoot.boardW
                    height: gameRoot.boardH
                    color: "#000000"
                    clip: true

                    Canvas {
                        id: mazeCanvas
                        anchors.fill: parent
                        renderStrategy: Canvas.Cooperative
                        onPaint: gameRoot._drawMaze(getContext("2d"))
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                    }

                    Canvas {
                        id: entityCanvas
                        anchors.fill: parent
                        renderStrategy: Canvas.Cooperative
                        onPaint: gameRoot._drawEntities(getContext("2d"))
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            gameRoot.acquireFocus();
                            if (gameRoot.phase === "attract" || gameRoot.phase === "gameover") {
                                gameRoot.startNewGame();
                            } else if (gameRoot.phase === "paused") {
                                gameRoot.phase = "playing";
                            }
                        }
                    }
                }
            }

            // -----------------------------------------------------------------
            // BOTTOM ARCADE HUD: LIFE ICONS (LEFT) + COLLECTED FRUITS (RIGHT)
            // -----------------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 20
                spacing: 6

                // Remaining Pac-Man life icons
                Canvas {
                    id: livesCanvas
                    Layout.preferredWidth: 100
                    Layout.preferredHeight: 18
                    renderStrategy: Canvas.Cooperative

                    property int lifeCount: Math.max(0, gameRoot.lives - 1)
                    onLifeCountChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = "#FFCC00";
                        const r = 6.5;
                        for (let i = 0; i < Math.min(5, lifeCount); ++i) {
                            const cx = 8 + i * 17;
                            const cy = 9;
                            ctx.beginPath();
                            ctx.moveTo(cx, cy);
                            ctx.arc(cx, cy, r, Math.PI + 0.45, Math.PI * 3 - 0.45, false);
                            ctx.closePath();
                            ctx.fill();
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Collected bonus fruit icons (right-aligned)
                Canvas {
                    id: fruitTrayCanvas
                    Layout.preferredWidth: 132
                    Layout.preferredHeight: 18
                    renderStrategy: Canvas.Cooperative

                    property var fruits: gameRoot.collectedFruits
                    property int currentLvl: gameRoot.level
                    onFruitsChanged: requestPaint()
                    onCurrentLvlChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const list = (fruits && fruits.length > 0)
                            ? fruits
                            : [gameRoot._fruitForLevel(currentLvl).id];
                        const count = Math.min(7, list.length);
                        for (let i = 0; i < count; ++i) {
                            const fId = list[list.length - 1 - i];
                            const cx = width - 9 - i * 17;
                            gameRoot._drawFruitIcon(ctx, fId, cx, 9, 14);
                        }
                    }
                }
            }
        }
    }
}
