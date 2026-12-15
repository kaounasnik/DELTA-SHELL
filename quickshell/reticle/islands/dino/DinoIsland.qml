import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: dinoIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.dinoSilver

    // Game state: "idle" | "playing" | "paused" | "gameover"
    property string gameState: "idle"
    property bool playFocused: false
    property int score: 0
    property int highScore: Math.max(GameAudioService.dinoHighScore, score)
    property int lastMilestone: 0
    property int flashScoreVal: 0
    property int flashTicks: 0
    property bool flashHidden: false
    property real gameOverLockUntil: 0

    // Input flags
    property bool jumpHeld: false
    property bool duckHeld: false

    // Physics & world state (canonical logical coordinate space: 520 x 162)
    readonly property real worldW: 520
    readonly property real worldH: 162
    readonly property real groundY: 138
    readonly property real dinoX: 44

    property real speed: 6.0
    property real distance: 0.0
    property real dinoY: 0.0        // height above ground (0 = on ground, positive = up)
    property real dinoVy: 0.0       // upward velocity (positive = rising)
    property bool onGround: true
    property real runAnimAccum: 0.0
    property int runFrame: 0
    property real groundOffset: 0.0
    property real invertBlend: 0.0  // 0.0 = OLED Dark, 1.0 = Classic Daylight
    property int moonPhase: 1       // 0..6 cycling phases
    property real moonX: 430.0
    property real starTwinkle: 0.0

    // World object arrays (JS arrays mutated inside tick)
    property var obstacles: []
    property var clouds: []
    property var pebbles: []
    property var stars: []

    readonly property bool isActiveStage: stage === "extended" || stage === "expanded"
    readonly property bool isLoopRunning: isActiveStage && visible && gameState === "playing"

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 540;
        if (stage === "extended") return 320;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 216;
        if (stage === "extended") return 112;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // CANONICAL PIXEL BITMAPS (1:1 CHROME T-REX RUNNER SILHOUETTES)
    // =========================================================================
    readonly property var spriteDinoStand: [
        "          ########  ",
        "         ########## ",
        "         ## ####### ",
        "         ########## ",
        "         ########## ",
        "         #####      ",
        "         ########   ",
        "        ######      ",
        "#      ########     ",
        "#     ##########    ",
        "##   ############   ",
        "### ########### #   ",
        "###############     ",
        " #############      ",
        "  ###########       ",
        "   #########        ",
        "    #######         ",
        "    ###  ##         ",
        "    ##   ##         ",
        "    ##   ##         ",
        "    ##   ##         ",
        "    ###  ###        "
    ]

    readonly property var spriteDinoRun1: [
        "          ########  ",
        "         ########## ",
        "         ## ####### ",
        "         ########## ",
        "         ########## ",
        "         #####      ",
        "         ########   ",
        "        ######      ",
        "#      ########     ",
        "#     ##########    ",
        "##   ############   ",
        "### ########### #   ",
        "###############     ",
        " #############      ",
        "  ###########       ",
        "   #########        ",
        "    #######         ",
        "    ###  ##         ",
        "    ##    ###       ",
        "    ##              ",
        "    ##              ",
        "    ###             "
    ]

    readonly property var spriteDinoRun2: [
        "          ########  ",
        "         ########## ",
        "         ## ####### ",
        "         ########## ",
        "         ########## ",
        "         #####      ",
        "         ########   ",
        "        ######      ",
        "#      ########     ",
        "#     ##########    ",
        "##   ############   ",
        "### ########### #   ",
        "###############     ",
        " #############      ",
        "  ###########       ",
        "   #########        ",
        "    #######         ",
        "    ###  ##         ",
        "     ### ##         ",
        "         ##         ",
        "         ##         ",
        "         ###        "
    ]

    readonly property var spriteDinoDead: [
        "          ########  ",
        "         #   ###### ",
        "         # # ###### ",
        "         #   ###### ",
        "         ########## ",
        "         #####      ",
        "         #####      ",
        "        #########   ",
        "#      ########     ",
        "#     ##########    ",
        "##   ############   ",
        "### ########### #   ",
        "###############     ",
        " #############      ",
        "  ###########       ",
        "   #########        ",
        "    #######         ",
        "    ###  ##         ",
        "    ##   ##         ",
        "    ##   ##         ",
        "    ##   ##         ",
        "    ###  ###        "
    ]

    readonly property var spriteDinoDuck1: [
        "                 ########  ",
        "                ########## ",
        "#     #################### ",
        "##  ###################### ",
        "########################## ",
        "######################     ",
        " ########################  ",
        "  ################         ",
        "   ##############          ",
        "    ######  ## #           ",
        "     ##     ##             ",
        "     ##      ###           ",
        "     ###                   "
    ]

    readonly property var spriteDinoDuck2: [
        "                 ########  ",
        "                ########## ",
        "#     #################### ",
        "##  ###################### ",
        "########################## ",
        "######################     ",
        " ########################  ",
        "  ################         ",
        "   ##############          ",
        "    ######  ## #           ",
        "      ###   ##             ",
        "            ##             ",
        "            ###            "
    ]

    readonly property var spritePtero1: [
        "       ##             ",
        "      ###             ",
        "     ####             ",
        "    #####             ",
        "  ########            ",
        " ###########          ",
        "    #############     ",
        "      ################",
        "        ############  ",
        "          ########    ",
        "                      ",
        "                      ",
        "                      ",
        "                      "
    ]

    readonly property var spritePtero2: [
        "                      ",
        "                      ",
        "                      ",
        "    ###               ",
        "  ######              ",
        " ###########          ",
        "    #############     ",
        "      ################",
        "       #############  ",
        "       ########       ",
        "       #####          ",
        "       ####           ",
        "       ###            ",
        "       ##             "
    ]

    readonly property var spriteCactusSmall: [
        "   ##   ",
        "  ####  ",
        "  ####  ",
        "  #### #",
        "# #### #",
        "# #### #",
        "# #### #",
        "# ######",
        "######  ",
        "  ####  ",
        "  ####  ",
        "  ####  ",
        "  ####  ",
        "  ####  ",
        "  ####  ",
        "  ####  "
    ]

    readonly property var spriteCactusLarge: [
        "    ###    ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        " # #####   ",
        "## ##### # ",
        "## ##### ##",
        "## ##### ##",
        "## ##### ##",
        "## ##### ##",
        "## ##### ##",
        "######## ##",
        " ####### ##",
        "   ########",
        "   ####### ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        "   #####   ",
        "   #####   "
    ]

    readonly property var spriteCloud: [
        "        ######         ",
        "      ##      ##       ",
        "    ##          ###    ",
        "  ##               ##  ",
        " #                   # ",
        "#######################"
    ]

    function formatScore5(val) {
        const n = Math.max(0, Math.min(99999, Math.floor(Number(val) || 0)));
        const s = String(n);
        return ("00000" + s).slice(-5);
    }

    function _initScenery() {
        const initClouds = [
            { x: 110, y: 34 },
            { x: 295, y: 24 },
            { x: 455, y: 42 }
        ];
        const initPebbles = [];
        for (let i = 0; i < 24; ++i) {
            initPebbles.push({
                x: i * 24 + ((i * 13) % 11),
                yOff: (i % 3 === 0) ? 4 : ((i % 3 === 1) ? 7 : 10),
                w: (i % 4 === 0) ? 6 : ((i % 2 === 0) ? 4 : 2),
                bump: (i % 7 === 0)
            });
        }
        const initStars = [
            { x: 64, y: 26, phase: 0.2 },
            { x: 158, y: 42, phase: 1.7 },
            { x: 248, y: 20, phase: 3.1 },
            { x: 344, y: 36, phase: 4.5 },
            { x: 478, y: 24, phase: 5.4 }
        ];
        clouds = initClouds;
        pebbles = initPebbles;
        stars = initStars;
    }

    function resetGame(autoStart) {
        score = 0;
        lastMilestone = 0;
        flashScoreVal = 0;
        flashTicks = 0;
        flashHidden = false;
        speed = 6.0;
        distance = 0.0;
        dinoY = 0.0;
        dinoVy = 0.0;
        onGround = true;
        runAnimAccum = 0.0;
        runFrame = 0;
        jumpHeld = false;
        duckHeld = false;
        invertBlend = 0.0;
        obstacles = [];
        _initScenery();
        gameState = autoStart ? "playing" : "idle";
        _requestRepaint();
    }

    function acquireFocus() {
        GameAudioService.ensureLoaded();
        playFocused = true;
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        Qt.callLater(() => {
            if (dinoIsland.isActiveStage && dinoIsland.playFocused) {
                gameKeyScope.forceActiveFocus();
            }
        });
    }

    function releaseFocus(shouldPause) {
        playFocused = false;
        jumpHeld = false;
        duckHeld = false;
        if (shouldPause && gameState === "playing") {
            gameState = "paused";
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
        _requestRepaint();
    }

    function triggerJumpOrStart() {
        GameAudioService.ensureLoaded();
        if (gameState === "idle") {
            resetGame(true);
            _doJump();
            return;
        }
        if (gameState === "paused") {
            gameState = "playing";
            _requestRepaint();
            return;
        }
        if (gameState === "gameover") {
            if (Date.now() >= gameOverLockUntil) {
                resetGame(true);
                _doJump();
            }
            return;
        }
        if (gameState === "playing" && onGround) {
            _doJump();
        }
    }

    function _doJump() {
        onGround = false;
        dinoVy = 11.4;
        GameAudioService.play("dino_jump");
    }

    function _requestRepaint() {
        if (stage === "expanded" && expandedCanvas.visible) {
            expandedCanvas.requestPaint();
        }
        if (stage === "extended" && extendedCanvas.visible) {
            extendedCanvas.requestPaint();
        }
    }

    function _spawnObstacle() {
        // Unlock pterodactyls at score 450
        const allowPtero = score >= 450;
        let kind = "small";
        const r = Math.random();
        if (allowPtero && r < 0.24) {
            kind = "ptero";
        } else if (score >= 120 && r < 0.62) {
            kind = "large";
        } else {
            kind = "small";
        }

        const obs = {
            kind: kind,
            x: worldW + 24,
            count: 1,
            y: 0,
            w: 16,
            h: 32,
            wingPhase: 0
        };

        if (kind === "ptero") {
            // 3 classic heights: low (jump), mid (duck or jump), high (run under)
            const heights = [16, 40, 62];
            const hChoice = heights[Math.floor(Math.random() * heights.length)];
            obs.w = 44;
            obs.h = 28;
            obs.y = groundY - hChoice - obs.h;
        } else if (kind === "large") {
            const maxCluster = speed > 8.5 ? 3 : 2;
            obs.count = 1 + Math.floor(Math.random() * maxCluster);
            obs.w = obs.count * 22 - (obs.count - 1) * 2;
            obs.h = 46;
            obs.y = groundY - obs.h + 2;
        } else {
            const maxCluster = speed > 7.5 ? 3 : 2;
            obs.count = 1 + Math.floor(Math.random() * maxCluster);
            obs.w = obs.count * 16 - (obs.count - 1) * 2;
            obs.h = 32;
            obs.y = groundY - obs.h + 2;
        }

        const next = obstacles.slice();
        next.push(obs);
        obstacles = next;
    }

    function _checkCollision() {
        // Multi-box forgiving Chromium collision feel
        const ducking = duckHeld && onGround;
        const dinoTop = groundY - (ducking ? 26 : 44) - dinoY;

        let dinoBoxes;
        if (ducking) {
            dinoBoxes = [
                { x: dinoX + 6, y: dinoTop + 4, w: 42, h: 18 }
            ];
        } else {
            dinoBoxes = [
                // Head box
                { x: dinoX + 20, y: dinoTop + 3, w: 16, h: 12 },
                // Torso box
                { x: dinoX + 6, y: dinoTop + 14, w: 22, h: 18 },
                // Legs box
                { x: dinoX + 10, y: dinoTop + 30, w: 13, h: 11 }
            ];
        }

        for (let i = 0; i < obstacles.length; ++i) {
            const o = obstacles[i];
            let oBox;
            if (o.kind === "ptero") {
                oBox = { x: o.x + 6, y: o.y + 6, w: o.w - 12, h: o.h - 12 };
            } else {
                oBox = { x: o.x + 4, y: o.y + 4, w: o.w - 8, h: o.h - 6 };
            }

            for (let b = 0; b < dinoBoxes.length; ++b) {
                const d = dinoBoxes[b];
                if (d.x < oBox.x + oBox.w
                    && d.x + d.w > oBox.x
                    && d.y < oBox.y + oBox.h
                    && d.y + d.h > oBox.y) {
                    return true;
                }
            }
        }
        return false;
    }

    function _tick(dtSec) {
        const dt = Math.min(0.05, Math.max(0.001, dtSec));
        const step = dt * 60.0;

        // Smooth speed acceleration (6.0 -> 13.0)
        speed = Math.min(13.0, speed + 0.0011 * step);
        distance += speed * step;

        const nextScore = Math.floor(distance * 0.025);
        if (nextScore !== score) {
            score = nextScore;
            if (score > highScore) {
                highScore = score;
            }
            const milestone = Math.floor(score / 100);
            if (milestone > lastMilestone && milestone > 0) {
                lastMilestone = milestone;
                flashScoreVal = milestone * 100;
                flashTicks = 8;
                flashHidden = true;
                milestoneFlashTimer.restart();
                GameAudioService.play("dino_score");
            }
        }

        // Day / Night inversion every 700 points
        const cycle = Math.floor(score / 700);
        const targetInvert = (cycle % 2 === 1) ? 1.0 : 0.0;
        if (Math.abs(invertBlend - targetInvert) > 0.005) {
            const dir = targetInvert > invertBlend ? 1 : -1;
            invertBlend = Math.max(0.0, Math.min(1.0, invertBlend + dir * dt * 2.1));
            if (targetInvert === 0.0 && invertBlend < 0.05) {
                moonPhase = (cycle / 2) % 7;
            }
        }

        // T-Rex vertical physics
        if (!onGround) {
            const grav = duckHeld ? 1.85 : 0.60;
            if (duckHeld && dinoVy > -6.5) {
                dinoVy = -6.5;
            }
            dinoY += dinoVy * step;
            dinoVy -= grav * step;
            if (dinoY <= 0.0) {
                dinoY = 0.0;
                dinoVy = 0.0;
                onGround = true;
            }
        }

        // Running leg animation cadence scales with speed
        runAnimAccum += dt * (8.5 + (speed - 6.0) * 0.7);
        if (runAnimAccum >= 1.0) {
            runAnimAccum -= 1.0;
            runFrame = (runFrame + 1) % 2;
        }

        // Scrolling ground & pebbles
        groundOffset = (groundOffset + speed * step) % 520;
        for (let i = 0; i < pebbles.length; ++i) {
            pebbles[i].x -= speed * step;
            if (pebbles[i].x < -12) {
                pebbles[i].x = worldW + 8 + Math.random() * 26;
                pebbles[i].w = Math.random() < 0.3 ? 6 : (Math.random() < 0.6 ? 3 : 2);
                pebbles[i].yOff = 3 + Math.floor(Math.random() * 9);
            }
        }

        // Parallax clouds
        for (let c = 0; c < clouds.length; ++c) {
            clouds[c].x -= speed * 0.20 * step;
            if (clouds[c].x < -60) {
                clouds[c].x = worldW + 20 + Math.random() * 140;
                clouds[c].y = 18 + Math.floor(Math.random() * 34);
            }
        }

        // Moon & stars drift in night phase
        moonX -= speed * 0.04 * step;
        if (moonX < -24) {
            moonX = worldW + 24;
        }
        starTwinkle += dt * 3.2;

        // Move obstacles & spawn new ones with authentic min-gap
        const nextObs = [];
        let rightmostX = -999;
        for (let o = 0; o < obstacles.length; ++o) {
            const item = obstacles[o];
            const moveSpd = item.kind === "ptero" ? speed * 1.12 : speed;
            item.x -= moveSpd * step;
            if (item.kind === "ptero") {
                item.wingPhase += dt * 6.5;
            }
            if (item.x + item.w > -20) {
                nextObs.push(item);
                if (item.x + item.w > rightmostX) {
                    rightmostX = item.x + item.w;
                }
            }
        }
        obstacles = nextObs;

        const minGap = 170 + speed * 17;
        const maxGap = minGap + 150;
        if (obstacles.length === 0) {
            if (distance > 180) {
                _spawnObstacle();
            }
        } else if (worldW - rightmostX > minGap) {
            const spawnProb = (worldW - rightmostX > maxGap) ? 1.0 : (0.045 * step);
            if (Math.random() < spawnProb) {
                _spawnObstacle();
            }
        }

        // Collision check
        if (_checkCollision()) {
            gameState = "gameover";
            gameOverLockUntil = Date.now() + 220;
            GameAudioService.play("dino_hit");
            GameAudioService.recordScore("dino", score);
        }

        _requestRepaint();
    }

    // =========================================================================
    // PIXEL-ART CANVAS RENDERER (imageSmoothingEnabled = false)
    // =========================================================================
    function _lerpColor(hexA, hexB, t) {
        const a = Qt.color(hexA);
        const b = Qt.color(hexB);
        return Qt.rgba(
            a.r + (b.r - a.r) * t,
            a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t,
            1.0
        );
    }

    function _drawBitmap(ctx, rows, x, y, px, color) {
        ctx.fillStyle = color;
        const ix = Math.round(x);
        const iy = Math.round(y);
        for (let r = 0; r < rows.length; ++r) {
            const line = rows[r];
            let runStart = -1;
            for (let c = 0; c <= line.length; ++c) {
                const on = c < line.length && line.charAt(c) === "#";
                if (on && runStart === -1) {
                    runStart = c;
                } else if (!on && runStart !== -1) {
                    ctx.fillRect(ix + runStart * px, iy + r * px, (c - runStart) * px, px);
                    runStart = -1;
                }
            }
        }
    }

    function _drawMoon(ctx, x, y, phase, fg, bg) {
        // Crisp 12x12 pixel moon with crescent cutout
        const ix = Math.round(x);
        const iy = Math.round(y);
        ctx.fillStyle = fg;
        ctx.fillRect(ix + 4, iy + 0, 4, 12);
        ctx.fillRect(ix + 2, iy + 2, 8, 8);
        ctx.fillRect(ix + 0, iy + 4, 12, 4);

        // Crescent phase cutout
        const cutOffsets = [-4, -2, 0, 99, 2, 4, 6];
        const off = cutOffsets[Math.abs(Math.floor(phase)) % cutOffsets.length];
        if (off !== 99) {
            ctx.fillStyle = bg;
            ctx.fillRect(ix + 4 + off, iy + 0, 4, 12);
            ctx.fillRect(ix + 2 + off, iy + 2, 8, 8);
            ctx.fillRect(ix + 0 + off, iy + 4, 12, 4);
        }
    }

    function _drawGameScene(ctx, w, h, compactMode) {
        ctx.imageSmoothingEnabled = false;

        const inv = invertBlend;
        const bgCol = _lerpColor("#0B0B0D", "#EFEFF4", inv);
        const fgCol = _lerpColor("#E5E5EA", "#3A3A3E", inv);
        const mutedCol = _lerpColor("#525258", "#B0B0B8", inv);
        const cloudCol = _lerpColor("#2C2C30", "#C8C8D0", inv);

        ctx.fillStyle = bgCol;
        ctx.fillRect(0, 0, w, h);

        ctx.save();
        const scaleX = w / worldW;
        const scaleY = h / worldH;
        const uniform = Math.min(scaleX, scaleY);
        const offX = Math.floor((w - worldW * uniform) * 0.5);
        const offY = Math.floor(h - worldH * uniform);
        ctx.translate(offX, offY);
        ctx.scale(uniform, uniform);

        // Stars & Moon during dark/night phase
        if (inv < 0.65 && (!compactMode || gameState === "playing")) {
            const nightAlpha = Math.max(0.0, (0.65 - inv) / 0.65) * 0.65;
            ctx.save();
            ctx.globalAlpha = nightAlpha;
            for (let s = 0; s < stars.length; ++s) {
                const st = stars[s];
                const tw = Math.sin(starTwinkle + st.phase);
                ctx.fillStyle = fgCol;
                const sx = Math.round(st.x);
                const sy = Math.round(st.y);
                if (tw > 0.2) {
                    ctx.fillRect(sx, sy - 2, 2, 6);
                    ctx.fillRect(sx - 2, sy, 6, 2);
                } else {
                    ctx.fillRect(sx, sy, 2, 2);
                }
            }
            _drawMoon(ctx, moonX, 20, moonPhase, fgCol, bgCol);
            ctx.restore();
        }

        // Slow-parallax pixel clouds
        for (let c = 0; c < clouds.length; ++c) {
            _drawBitmap(ctx, spriteCloud, clouds[c].x, clouds[c].y, 2, cloudCol);
        }

        // Bumpy scrolling horizon line + pebbles
        ctx.fillStyle = mutedCol;
        ctx.fillRect(0, groundY, worldW, 2);
        for (let p = 0; p < pebbles.length; ++p) {
            const pb = pebbles[p];
            const px = Math.round(pb.x);
            if (pb.bump) {
                ctx.fillStyle = bgCol;
                ctx.fillRect(px, groundY, 8, 2);
                ctx.fillStyle = mutedCol;
                ctx.fillRect(px, groundY - 2, 2, 2);
                ctx.fillRect(px + 2, groundY - 4, 4, 2);
                ctx.fillRect(px + 6, groundY - 2, 2, 2);
            } else {
                ctx.fillStyle = mutedCol;
                ctx.fillRect(px, groundY + pb.yOff, pb.w, 2);
            }
        }

        // Obstacles
        for (let o = 0; o < obstacles.length; ++o) {
            const obs = obstacles[o];
            if (obs.kind === "ptero") {
                const wingFrame = Math.floor(obs.wingPhase) % 2;
                _drawBitmap(ctx, wingFrame === 0 ? spritePtero1 : spritePtero2, obs.x, obs.y, 2, fgCol);
            } else if (obs.kind === "large") {
                for (let k = 0; k < obs.count; ++k) {
                    _drawBitmap(ctx, spriteCactusLarge, obs.x + k * 20, obs.y, 2, fgCol);
                }
            } else {
                for (let k = 0; k < obs.count; ++k) {
                    _drawBitmap(ctx, spriteCactusSmall, obs.x + k * 14, obs.y, 2, fgCol);
                }
            }
        }

        // T-Rex sprite
        const isDead = gameState === "gameover";
        const isDuck = !isDead && duckHeld && onGround && gameState === "playing";
        let dinoSprite;
        let dTop;
        if (isDead) {
            dinoSprite = spriteDinoDead;
            dTop = groundY - 44 - dinoY + 2;
        } else if (isDuck) {
            dinoSprite = runFrame === 0 ? spriteDinoDuck1 : spriteDinoDuck2;
            dTop = groundY - 26 - dinoY + 2;
        } else if (gameState === "idle" || !onGround) {
            dinoSprite = spriteDinoStand;
            dTop = groundY - 44 - dinoY + 2;
        } else {
            dinoSprite = runFrame === 0 ? spriteDinoRun1 : spriteDinoRun2;
            dTop = groundY - 44 - dinoY + 2;
        }
        _drawBitmap(ctx, dinoSprite, dinoX, dTop, 2, fgCol);

        // Authentic GAME OVER pixel banner + circular restart button
        if (isDead) {
            ctx.fillStyle = fgCol;
            ctx.font = "bold 16px \"" + Theme.fontFamily + "\", monospace";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText("G A M E   O V E R", worldW * 0.5, 52);

            // Circular restart arrow button
            const cx = worldW * 0.5;
            const cy = 88;
            ctx.fillStyle = mutedCol;
            ctx.fillRect(cx - 16, cy - 14, 32, 28);
            ctx.fillStyle = bgCol;
            ctx.fillRect(cx - 14, cy - 12, 28, 24);
            // Pixel circular arrow inside
            ctx.strokeStyle = fgCol;
            ctx.lineWidth = 3;
            ctx.beginPath();
            ctx.arc(cx, cy, 7, 0.35 * Math.PI, 1.85 * Math.PI);
            ctx.stroke();
            // Arrow head
            ctx.fillStyle = fgCol;
            ctx.beginPath();
            ctx.moveTo(cx + 9, cy - 4);
            ctx.lineTo(cx + 3, cy - 9);
            ctx.lineTo(cx + 3, cy - 1);
            ctx.closePath();
            ctx.fill();
        } else if (gameState === "paused") {
            ctx.fillStyle = fgCol;
            ctx.font = "bold 14px \"" + Theme.fontFamily + "\", monospace";
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText("P A U S E D", worldW * 0.5, 64);
            ctx.fillStyle = mutedCol;
            ctx.font = "11px \"" + Theme.fontFamily + "\", monospace";
            ctx.fillText("SPACE TO RESUME", worldW * 0.5, 86);
        }

        ctx.restore();
    }

    // =========================================================================
    // VSYNC GAME LOOP & LIFECYCLE SAFETY
    // =========================================================================
    FrameAnimation {
        id: gameLoop
        running: dinoIsland.isLoopRunning
        onTriggered: dinoIsland._tick(frameTime)
    }

    Timer {
        id: milestoneFlashTimer
        interval: 150
        repeat: true
        onTriggered: {
            if (dinoIsland.flashTicks <= 0) {
                dinoIsland.flashHidden = false;
                stop();
                return;
            }
            dinoIsland.flashHidden = !dinoIsland.flashHidden;
            dinoIsland.flashTicks -= 1;
        }
    }

    Connections {
        target: ShellState
        function onIslandNeedsKeyboardChanged() {
            if (!dinoIsland.detached && !ShellState.islandNeedsKeyboard && dinoIsland.playFocused) {
                dinoIsland.releaseFocus(true);
            }
        }
    }

    Component.onCompleted: {
        _initScenery();
        if (stage === "expanded") {
            acquireFocus();
        }
    }

    onStageChanged: {
        if (stage === "expanded") {
            acquireFocus();
        } else if (stage === "extended") {
            GameAudioService.ensureLoaded();
            if (gameState === "playing") {
                gameState = "paused";
            }
            releaseFocus(false);
        } else {
            releaseFocus(true);
        }
        Qt.callLater(_requestRepaint);
    }

    onVisibleChanged: {
        if (!visible) {
            releaseFocus(true);
        } else {
            Qt.callLater(_requestRepaint);
        }
    }

    Component.onDestruction: {
        milestoneFlashTimer.stop();
        if (gameState === "playing") {
            GameAudioService.recordScore("dino", score);
            gameState = "paused";
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    // =========================================================================
    // SHARED KEYBOARD FOCUS SCOPE (Wayland Keyboard Focus Safe)
    // =========================================================================
    FocusScope {
        id: gameKeyScope
        anchors.fill: parent
        focus: dinoIsland.playFocused

        Keys.onPressed: event => {
            if (!dinoIsland.isActiveStage) {
                return;
            }
            if (event.key === Qt.Key_Escape) {
                dinoIsland.releaseFocus(true);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (!event.isAutoRepeat) {
                    dinoIsland.jumpHeld = true;
                    dinoIsland.triggerJumpOrStart();
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                dinoIsland.duckHeld = true;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_M && !event.isAutoRepeat) {
                GameAudioService.toggleMute();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_P && !event.isAutoRepeat) {
                if (dinoIsland.gameState === "playing") {
                    dinoIsland.gameState = "paused";
                    dinoIsland._requestRepaint();
                } else if (dinoIsland.gameState === "paused") {
                    dinoIsland.gameState = "playing";
                }
                event.accepted = true;
                return;
            }
        }

        Keys.onReleased: event => {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                dinoIsland.jumpHeld = false;
                // Variable hop cutoff when released early
                if (dinoIsland.gameState === "playing" && !dinoIsland.onGround && dinoIsland.dinoVy > 5.2) {
                    dinoIsland.dinoVy = 5.2;
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                dinoIsland.duckHeld = false;
                event.accepted = true;
            }
        }

        // =====================================================================
        // STAGE 1: MINIMAL (32x32 Crisp Pixel T-Rex Silhouette in #E5E5EA)
        // =====================================================================
        Item {
            id: minimalView
            visible: dinoIsland.stage === "minimal"
            anchors.centerIn: parent
            width: Theme.islandMinimalSize
            height: Theme.islandMinimalSize

            Canvas {
                id: minimalCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.imageSmoothingEnabled = false;
                    // 20x22 pixel T-Rex centered cleanly at integer offset inside 32x32
                    dinoIsland._drawBitmap(ctx, dinoIsland.spriteDinoStand, 6, 5, 1, "#E5E5EA");
                }
            }
        }

        // =====================================================================
        // STAGE 2: EXTENDED (Hover — 320x112 Quick-Play / High Score Preview)
        // =====================================================================
        Item {
            id: extendedView
            visible: dinoIsland.stage === "extended"
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: 14
                color: "#0B0B0D"
                clip: true
                antialiasing: true

                Canvas {
                    id: extendedCanvas
                    anchors.fill: parent
                    renderStrategy: Canvas.Cooperative

                    onPaint: {
                        const ctx = getContext("2d");
                        dinoIsland._drawGameScene(ctx, width, height, true);
                    }
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                }

                // Top overlay bar inside extended card: HI score + quick expand button
                RowLayout {
                    z: 5
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.topMargin: 6
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        text: "HI " + dinoIsland.formatScore5(dinoIsland.highScore)
                            + (dinoIsland.gameState !== "idle" ? ("  " + dinoIsland.formatScore5(dinoIsland.score)) : "")
                        color: dinoIsland.invertBlend > 0.5 ? "#525258" : "#AEAEB2"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    // Subtle expand pill when docked
                    Rectangle {
                        visible: !dinoIsland.detached
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20
                        radius: 10
                        color: extExpandArea.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        IconGlyph {
                            anchors.centerIn: parent
                            glyph: "\uf065"
                            size: 9
                            color: "#F5F5F7"
                        }

                        MouseArea {
                            id: extExpandArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dinoIsland.releaseFocus(false);
                                ShellState.setExpanded("dino");
                            }
                        }
                    }
                }

                // Subtle idle prompt
                Text {
                    visible: dinoIsland.gameState === "idle"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 32
                    text: dinoIsland.playFocused ? "Press Space to Jump" : "Click or Press Space to Play"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                // Click-to-focus / inline jump surface
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        dinoIsland.acquireFocus();
                        dinoIsland.triggerJumpOrStart();
                    }
                }
            }
        }

        // =====================================================================
        // STAGE 3: EXPANDED / DETACHED (540x216 Full 1:1 Chrome Dino Arcade)
        // =====================================================================
        ColumnLayout {
            id: expandedView
            visible: dinoIsland.stage === "expanded"
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 2
            anchors.bottomMargin: 4
            spacing: 8

            // Header micro-bar: Mute toggle + retro HI 00000  00000 scoreboard
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                spacing: 8

                // Frosted Mute Toggle Pill
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: muteArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (muteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: muteArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
                    }

                    IconGlyph {
                        anchors.centerIn: parent
                        glyph: GameAudioService.muted ? "\uf6a9" : "\uf028"
                        size: 11
                        color: GameAudioService.muted ? "#8E8E93" : "#F5F5F7"
                    }

                    MouseArea {
                        id: muteArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            GameAudioService.toggleMute();
                            dinoIsland.acquireFocus();
                        }
                    }
                }

                // Subtle focus/state micro-indicator
                Text {
                    text: {
                        if (dinoIsland.gameState === "playing") return "SPACE / ↑ JUMP   ↓ DUCK";
                        if (dinoIsland.gameState === "paused") return "PAUSED · ESC TO RELEASE";
                        if (dinoIsland.gameState === "gameover") return "SPACE TO RESTART";
                        return "PRESS SPACE TO START";
                    }
                    color: "#636366"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                // Retro pixel-styled HI 00000  00000 scoreboard
                Row {
                    spacing: 12

                    Text {
                        text: "HI " + dinoIsland.formatScore5(dinoIsland.highScore)
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: dinoIsland.formatScore5(
                            dinoIsland.flashTicks > 0 ? dinoIsland.flashScoreVal : dinoIsland.score
                        )
                        color: "#F5F5F7"
                        opacity: dinoIsland.flashHidden ? 0.0 : 1.0
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }
            }

            // Concentric rounded 1:1 Dino Viewport (outer island remains pure #000000)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: dinoIsland._lerpColor("#0B0B0D", "#EFEFF4", dinoIsland.invertBlend)
                clip: true
                antialiasing: true

                Canvas {
                    id: expandedCanvas
                    anchors.fill: parent
                    renderStrategy: Canvas.Cooperative

                    onPaint: {
                        const ctx = getContext("2d");
                        dinoIsland._drawGameScene(ctx, width, height, false);
                    }
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        dinoIsland.acquireFocus();
                        dinoIsland.triggerJumpOrStart();
                    }
                }
            }
        }
    }
}
