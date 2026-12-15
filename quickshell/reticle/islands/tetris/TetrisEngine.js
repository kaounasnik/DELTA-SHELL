.pragma library

// =============================================================================
// RETICLE SHELL — MODERN GUIDELINE TETRIS ENGINE (Shared Singleton JS Library)
// Pure JS/QML state shared seamlessly across minimal, extended, expanded, and
// detached instances so collapsing or detaching preserves your live run.
// =============================================================================

var COLS = 10;
var VISIBLE_ROWS = 20;
var BUFFER_ROWS = 2;
var TOTAL_ROWS = VISIBLE_ROWS + BUFFER_ROWS; // 22 rows (0..1 hidden, 2..21 visible)

var DAS_SEC = 0.145;
var ARR_SEC = 0.042;
var SOFT_DROP_INTERVAL = 0.040;
var LOCK_DELAY_SEC = 0.500;
var MAX_LOCK_RESETS = 15;
var CLEAR_ANIM_SEC = 0.140;

var PIECE_TYPES = ["I", "O", "T", "S", "Z", "J", "L"];

// Official Guideline OLED Jewel Palette
var COLORS = {
    I: "#00F0F0", // Electric Cyan
    O: "#FFD60A", // Gold
    T: "#BF5AF2", // Violet
    S: "#30D158", // Emerald
    Z: "#FF453A", // Crimson
    J: "#0A84FF", // Cobalt
    L: "#FF9F0A"  // Amber
};

// Canonical SRS rotation matrices (0=N, 1=E, 2=S, 3=W), +x right, +y down
var SHAPES = {
    I: [
        [[0, 1], [1, 1], [2, 1], [3, 1]],
        [[2, 0], [2, 1], [2, 2], [2, 3]],
        [[0, 2], [1, 2], [2, 2], [3, 2]],
        [[1, 0], [1, 1], [1, 2], [1, 3]]
    ],
    O: [
        [[1, 0], [2, 0], [1, 1], [2, 1]],
        [[1, 0], [2, 0], [1, 1], [2, 1]],
        [[1, 0], [2, 0], [1, 1], [2, 1]],
        [[1, 0], [2, 0], [1, 1], [2, 1]]
    ],
    T: [
        [[1, 0], [0, 1], [1, 1], [2, 1]],
        [[1, 0], [1, 1], [2, 1], [1, 2]],
        [[0, 1], [1, 1], [2, 1], [1, 2]],
        [[1, 0], [0, 1], [1, 1], [1, 2]]
    ],
    S: [
        [[1, 0], [2, 0], [0, 1], [1, 1]],
        [[1, 0], [1, 1], [2, 1], [2, 2]],
        [[1, 1], [2, 1], [0, 2], [1, 2]],
        [[0, 0], [0, 1], [1, 1], [1, 2]]
    ],
    Z: [
        [[0, 0], [1, 0], [1, 1], [2, 1]],
        [[2, 0], [1, 1], [2, 1], [1, 2]],
        [[0, 1], [1, 1], [1, 2], [2, 2]],
        [[1, 0], [0, 1], [1, 1], [0, 2]]
    ],
    J: [
        [[0, 0], [0, 1], [1, 1], [2, 1]],
        [[1, 0], [2, 0], [1, 1], [1, 2]],
        [[0, 1], [1, 1], [2, 1], [2, 2]],
        [[1, 0], [1, 1], [0, 2], [1, 2]]
    ],
    L: [
        [[2, 0], [0, 1], [1, 1], [2, 1]],
        [[1, 0], [1, 1], [1, 2], [2, 2]],
        [[0, 1], [1, 1], [2, 1], [0, 2]],
        [[0, 0], [1, 0], [1, 1], [1, 2]]
    ]
};

// Official SRS Wall-Kick Tables converted to screen coordinates (+x right, +y down)
var KICKS_JLSTZ = {
    "0>1": [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
    "1>0": [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
    "1>2": [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
    "2>1": [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
    "2>3": [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]],
    "3>2": [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
    "3>0": [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
    "0>3": [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]]
};

var KICKS_I = {
    "0>1": [[0, 0], [-2, 0], [1, 0], [-2, 1], [1, -2]],
    "1>0": [[0, 0], [2, 0], [-1, 0], [2, -1], [-1, 2]],
    "1>2": [[0, 0], [-1, 0], [2, 0], [-1, -2], [2, 1]],
    "2>1": [[0, 0], [1, 0], [-2, 0], [1, 2], [-2, -1]],
    "2>3": [[0, 0], [2, 0], [-1, 0], [2, -1], [-1, 2]],
    "3>2": [[0, 0], [-2, 0], [1, 0], [-2, 1], [1, -2]],
    "3>0": [[0, 0], [1, 0], [-2, 0], [1, 2], [-2, -1]],
    "0>3": [[0, 0], [-1, 0], [2, 0], [-1, -2], [2, 1]]
};

// Clean showcase matrix (exact 10 cols x 20 rows, well-formed jewel tetromino stack)
var IDLE_SHOWCASE = [
    "..........",
    "..........",
    "..........",
    "..........",
    "..........",
    "..........",
    "..........",
    "..........",
    "....I.....",
    "....I.....",
    "....I.....",
    "....I.....",
    "..........",
    "..........",
    ".......L..",
    "..T..LLL..",
    ".TTT..OO.S",
    "J..ZZ.OOSS",
    "JJJ.ZZ.TS.",
    "IIIIJJTTSS"
];

function _emptyBoard() {
    var b = [];
    for (var r = 0; r < TOTAL_ROWS; ++r) {
        var row = [];
        for (var c = 0; c < COLS; ++c) {
            row.push("");
        }
        b.push(row);
    }
    return b;
}

function _shuffleBag() {
    var bag = PIECE_TYPES.slice();
    for (var i = bag.length - 1; i > 0; --i) {
        var j = Math.floor(Math.random() * (i + 1));
        var tmp = bag[i];
        bag[i] = bag[j];
        bag[j] = tmp;
    }
    return bag;
}

// Persistent shared session state across island stage transitions
var state = {
    phase: "idle", // "idle" | "playing" | "clearing" | "paused" | "gameover"
    board: _emptyBoard(),
    queue: [],
    active: null, // { type, rot, x, y }
    holdType: "",
    holdUsed: false,

    score: 0,
    level: 1,
    lines: 0,
    combo: -1,
    b2b: false,
    newBest: false,
    gameOverAtMs: 0,

    // Movement & lock timers
    gravityTimer: 0.0,
    softDropTimer: 0.0,
    lockTimer: 0.0,
    lockResets: 0,
    lowestRow: -99,
    lastActionWasRotate: false,
    lastKickIndex: 0,

    // DAS / ARR input state
    leftHeld: false,
    rightHeld: false,
    softDropHeld: false,
    horizDir: 0,
    dasTimer: 0.0,
    arrTimer: 0.0,

    // Kinetic VFX state
    clearingRows: [],
    clearAnimTimer: 0.0,
    pendingClearMeta: null,
    hardDropBeams: [],
    boardImpactY: 0.0,
    boardImpactTimer: 0.0,
    clearSparks: [],
    callouts: []
};

function _ensureQueue() {
    while (state.queue.length < 7) {
        var nextBag = _shuffleBag();
        for (var i = 0; i < nextBag.length; ++i) {
            state.queue.push(nextBag[i]);
        }
    }
}

function gravityIntervalForLevel(lvl) {
    var clamped = Math.max(1, Math.min(20, lvl));
    return Math.max(0.050, 0.800 * Math.pow(0.82, clamped - 1));
}

function getCells(type, rot, x, y) {
    var offsets = SHAPES[type][((rot % 4) + 4) % 4];
    var out = [];
    for (var i = 0; i < 4; ++i) {
        out.push([x + offsets[i][0], y + offsets[i][1]]);
    }
    return out;
}

function canPlace(type, rot, x, y) {
    var cells = getCells(type, rot, x, y);
    for (var i = 0; i < 4; ++i) {
        var cx = cells[i][0];
        var cy = cells[i][1];
        if (cx < 0 || cx >= COLS || cy >= TOTAL_ROWS) {
            return false;
        }
        if (cy >= 0 && state.board[cy][cx] !== "") {
            return false;
        }
    }
    return true;
}

function getGhostY() {
    if (!state.active) {
        return 0;
    }
    var p = state.active;
    var gy = p.y;
    while (canPlace(p.type, p.rot, p.x, gy + 1)) {
        gy += 1;
    }
    return gy;
}

function isGrounded() {
    if (!state.active) {
        return false;
    }
    var p = state.active;
    return !canPlace(p.type, p.rot, p.x, p.y + 1);
}

function _pushCallout(text, subtext, color, yRow) {
    state.callouts.push({
        text: text,
        subtext: subtext || "",
        color: color || "#00F0F0",
        age: 0.0,
        duration: 0.900,
        yRow: (yRow !== undefined && yRow !== null) ? yRow : 9.0
    });
    if (state.callouts.length > 4) {
        state.callouts.shift();
    }
}

function _spawnPiece(type, sfxEvents) {
    // Guideline spawn: centered at x=3; attempt immediate drop into visible top row (y=1), fallback y=0
    var spawnX = 3;
    var spawnY = 1;
    if (!canPlace(type, 0, spawnX, spawnY)) {
        spawnY = 0;
        if (!canPlace(type, 0, spawnX, spawnY)) {
            // Block Out -> Game Over
            state.active = { type: type, rot: 0, x: spawnX, y: spawnY };
            state.phase = "gameover";
            state.gameOverAtMs = Date.now();
            clearInputs();
            sfxEvents.push("tetris_gameover");
            return false;
        }
    }
    state.active = { type: type, rot: 0, x: spawnX, y: spawnY };
    state.gravityTimer = 0.0;
    state.softDropTimer = 0.0;
    state.lockTimer = 0.0;
    state.lockResets = 0;
    state.lowestRow = spawnY;
    state.lastActionWasRotate = false;
    state.lastKickIndex = 0;
    return true;
}

function _spawnNextFromQueue(sfxEvents) {
    _ensureQueue();
    var nextType = state.queue.shift();
    _ensureQueue();
    state.holdUsed = false;
    return _spawnPiece(nextType, sfxEvents);
}

function clearInputs() {
    state.leftHeld = false;
    state.rightHeld = false;
    state.softDropHeld = false;
    state.horizDir = 0;
    state.dasTimer = 0.0;
    state.arrTimer = 0.0;
}

function initIdleIfNeeded() {
    if (state.queue.length < 3) {
        _ensureQueue();
    }
}

function startNewGame() {
    var sfx = [];
    state.board = _emptyBoard();
    state.queue = [];
    _ensureQueue();
    state.holdType = "";
    state.holdUsed = false;
    state.score = 0;
    state.level = 1;
    state.lines = 0;
    state.combo = -1;
    state.b2b = false;
    state.newBest = false;
    state.clearingRows = [];
    state.clearAnimTimer = 0.0;
    state.pendingClearMeta = null;
    state.hardDropBeams = [];
    state.boardImpactY = 0.0;
    state.boardImpactTimer = 0.0;
    state.clearSparks = [];
    state.callouts = [];
    clearInputs();
    state.phase = "playing";
    _spawnNextFromQueue(sfx);
    return sfx;
}

function setPaused(paused) {
    if (paused && (state.phase === "playing" || state.phase === "clearing")) {
        clearInputs();
        state.phase = "paused";
        return true;
    }
    if (!paused && state.phase === "paused") {
        clearInputs();
        state.phase = state.clearingRows.length > 0 ? "clearing" : "playing";
        return true;
    }
    return false;
}

function _onMoveOrRotateSuccess() {
    if (!state.active) {
        return;
    }
    if (state.active.y > state.lowestRow) {
        state.lowestRow = state.active.y;
        state.lockResets = 0;
        state.lockTimer = 0.0;
    } else if (state.lockTimer > 0.0 || isGrounded()) {
        if (state.lockResets < MAX_LOCK_RESETS) {
            state.lockTimer = 0.0;
            state.lockResets += 1;
        }
    }
}

function moveHorizontal(dir, sfxEvents) {
    if (state.phase !== "playing" || !state.active) {
        return false;
    }
    var p = state.active;
    if (canPlace(p.type, p.rot, p.x + dir, p.y)) {
        p.x += dir;
        state.lastActionWasRotate = false;
        _onMoveOrRotateSuccess();
        if (sfxEvents) {
            sfxEvents.push("tetris_move");
        }
        return true;
    }
    return false;
}

function rotate(delta, sfxEvents) {
    if (state.phase !== "playing" || !state.active) {
        return false;
    }
    var p = state.active;
    if (p.type === "O") {
        // O piece rotates in-place silently (subtle feedback allowed)
        p.rot = (p.rot + delta + 4) % 4;
        state.lastActionWasRotate = true;
        state.lastKickIndex = 0;
        if (sfxEvents) {
            sfxEvents.push("tetris_rotate");
        }
        return true;
    }

    var fromRot = p.rot;
    var toRot = (fromRot + delta + 4) % 4;
    var key = fromRot + ">" + toRot;
    var table = (p.type === "I") ? KICKS_I[key] : KICKS_JLSTZ[key];
    if (!table) {
        table = [[0, 0]];
    }

    for (var i = 0; i < table.length; ++i) {
        var dx = table[i][0];
        var dy = table[i][1];
        if (canPlace(p.type, toRot, p.x + dx, p.y + dy)) {
            p.x += dx;
            p.y += dy;
            p.rot = toRot;
            state.lastActionWasRotate = true;
            state.lastKickIndex = i;
            _onMoveOrRotateSuccess();
            if (sfxEvents) {
                sfxEvents.push("tetris_rotate");
            }
            return true;
        }
    }
    return false;
}

function holdPiece(sfxEvents) {
    if (state.phase !== "playing" || !state.active || state.holdUsed) {
        return false;
    }
    var currentType = state.active.type;
    state.holdUsed = true;
    if (state.holdType === "") {
        state.holdType = currentType;
        _ensureQueue();
        var nextType = state.queue.shift();
        _ensureQueue();
        _spawnPiece(nextType, sfxEvents);
    } else {
        var swapped = state.holdType;
        state.holdType = currentType;
        _spawnPiece(swapped, sfxEvents);
    }
    if (sfxEvents) {
        sfxEvents.push("tetris_hold");
    }
    return true;
}

function _detectTSpin(p) {
    if (p.type !== "T" || !state.lastActionWasRotate) {
        return "none";
    }
    var cx = p.x + 1;
    var cy = p.y + 1;
    var corners = [
        [cx - 1, cy - 1], // 0: TL
        [cx + 1, cy - 1], // 1: TR
        [cx + 1, cy + 1], // 2: BR
        [cx - 1, cy + 1]  // 3: BL
    ];

    function occupied(pt) {
        var x = pt[0];
        var y = pt[1];
        if (x < 0 || x >= COLS || y >= TOTAL_ROWS) {
            return true;
        }
        if (y < 0) {
            return false;
        }
        return state.board[y][x] !== "";
    }

    var occ = [
        occupied(corners[0]),
        occupied(corners[1]),
        occupied(corners[2]),
        occupied(corners[3])
    ];
    var totalOcc = (occ[0] ? 1 : 0) + (occ[1] ? 1 : 0) + (occ[2] ? 1 : 0) + (occ[3] ? 1 : 0);
    if (totalOcc < 3) {
        return "none";
    }

    // Front two corners adjacent to the T's pointing stem
    var frontA = p.rot;
    var frontB = (p.rot + 1) % 4;
    if ((occ[frontA] && occ[frontB]) || state.lastKickIndex === 4) {
        return "full";
    }
    return "mini";
}

function _spawnClearSparks(rowIndices) {
    for (var i = 0; i < rowIndices.length; ++i) {
        var r = rowIndices[i];
        var visRow = r - BUFFER_ROWS;
        for (var c = 0; c < COLS; ++c) {
            var cellType = state.board[r][c];
            var col = COLORS[cellType] || "#00F0F0";
            for (var k = 0; k < 2; ++k) {
                var ang = (Math.random() - 0.5) * Math.PI * 1.4;
                var spd = 2.6 + Math.random() * 5.2;
                state.clearSparks.push({
                    x: c + 0.5 + (Math.random() - 0.5) * 0.6,
                    y: visRow + 0.5 + (Math.random() - 0.5) * 0.4,
                    vx: Math.cos(ang) * spd * (Math.random() < 0.5 ? -1 : 1),
                    vy: -1.4 - Math.random() * 3.2,
                    color: (k === 0) ? col : "#FFFFFF",
                    size: 1.6 + Math.random() * 1.6,
                    age: 0.0,
                    life: 0.34 + Math.random() * 0.22
                });
            }
        }
    }
}

function _lockActivePiece(fromHardDrop, sfxEvents) {
    var p = state.active;
    if (!p) {
        return;
    }

    var tSpinKind = _detectTSpin(p);
    var cells = getCells(p.type, p.rot, p.x, p.y);
    var allAboveVisible = true;
    var sumVisY = 0;
    for (var i = 0; i < 4; ++i) {
        var cx = cells[i][0];
        var cy = cells[i][1];
        if (cy >= BUFFER_ROWS) {
            allAboveVisible = false;
        }
        sumVisY += (cy - BUFFER_ROWS);
        if (cy >= 0 && cy < TOTAL_ROWS && cx >= 0 && cx < COLS) {
            state.board[cy][cx] = p.type;
        }
    }
    var avgVisY = Math.max(2.5, Math.min(16.5, sumVisY / 4.0));
    state.active = null;

    // Lock Out check (entire piece locked completely above visible matrix)
    if (allAboveVisible) {
        state.phase = "gameover";
        state.gameOverAtMs = Date.now();
        clearInputs();
        sfxEvents.push("tetris_gameover");
        return;
    }

    // Identify full rows
    var fullRows = [];
    for (var r = 0; r < TOTAL_ROWS; ++r) {
        var full = true;
        for (var c = 0; c < COLS; ++c) {
            if (state.board[r][c] === "") {
                full = false;
                break;
            }
        }
        if (full) {
            fullRows.push(r);
        }
    }

    var count = fullRows.length;
    var prevLevel = state.level;

    if (count === 0) {
        state.combo = -1;
        // 0-line T-Spin bonus (does not break B2B)
        if (tSpinKind === "full") {
            state.score += 400 * state.level;
            _pushCallout("T-SPIN", "+" + (400 * state.level), COLORS.T, avgVisY);
            sfxEvents.push("tetris_tetris");
        } else if (tSpinKind === "mini") {
            state.score += 100 * state.level;
            _pushCallout("T-SPIN MINI", "+" + (100 * state.level), COLORS.T, avgVisY);
            sfxEvents.push(fromHardDrop ? "tetris_harddrop" : "tetris_lock");
        } else {
            sfxEvents.push(fromHardDrop ? "tetris_harddrop" : "tetris_lock");
        }
        _spawnNextFromQueue(sfxEvents);
        return;
    }

    // Scoring for 1..4 line clears + T-Spin + B2B + Combo
    state.combo += 1;
    var basePts = 0;
    var difficult = false;
    var label = "";
    var accent = "#00F0F0";

    if (tSpinKind === "full") {
        difficult = true;
        accent = COLORS.T;
        if (count === 1) { basePts = 800; label = "T-SPIN SINGLE"; }
        else if (count === 2) { basePts = 1200; label = "T-SPIN DOUBLE"; }
        else { basePts = 1600; label = "T-SPIN TRIPLE"; }
    } else if (tSpinKind === "mini") {
        difficult = true;
        accent = COLORS.T;
        if (count === 1) { basePts = 200; label = "T-SPIN MINI"; }
        else { basePts = 400; label = "T-SPIN MINI DOUBLE"; }
    } else {
        if (count === 1) { basePts = 100; label = ""; accent = "#F5F5F7"; }
        else if (count === 2) { basePts = 300; label = "DOUBLE"; accent = "#64D2FF"; }
        else if (count === 3) { basePts = 500; label = "TRIPLE"; accent = "#FFD60A"; }
        else { basePts = 800; label = "TETRIS!"; accent = COLORS.I; difficult = true; }
    }

    var b2bTriggered = false;
    if (difficult) {
        if (state.b2b) {
            basePts = Math.round(basePts * 1.5);
            b2bTriggered = true;
        }
        state.b2b = true;
    } else {
        state.b2b = false;
    }

    var clearPts = basePts * state.level;
    var comboPts = (state.combo >= 1) ? (50 * state.combo * state.level) : 0;
    state.score += clearPts + comboPts;
    state.lines += count;
    state.level = Math.floor(state.lines / 10) + 1;

    var leveledUp = state.level > prevLevel;

    // Build crisp callouts
    var subParts = [];
    if (b2bTriggered) subParts.push("B2B 1.5×");
    if (state.combo >= 1) subParts.push("COMBO ×" + state.combo);
    if (label.length > 0) {
        _pushCallout(label, subParts.join(" · "), accent, avgVisY);
    } else if (state.combo >= 1) {
        _pushCallout("COMBO ×" + state.combo, "+" + comboPts, "#30D158", avgVisY);
    }

    if (leveledUp) {
        _pushCallout("LEVEL " + state.level, "", "#FFD60A", Math.max(2.5, avgVisY - 2.0));
    }

    // Play heroic SFX
    if (fromHardDrop) {
        sfxEvents.push("tetris_harddrop");
    }
    if (count === 4 || tSpinKind !== "none") {
        sfxEvents.push("tetris_tetris");
    } else {
        sfxEvents.push("tetris_clear");
    }
    if (leveledUp) {
        sfxEvents.push("tetris_levelup");
    }

    // Trigger 140ms line-clear flash + sparks before collapsing stack
    state.clearingRows = fullRows;
    state.clearAnimTimer = 0.0;
    state.phase = "clearing";
    _spawnClearSparks(fullRows);
}

function _collapseClearedRows(sfxEvents) {
    if (state.clearingRows.length > 0) {
        var clearSet = {};
        for (var i = 0; i < state.clearingRows.length; ++i) {
            clearSet[state.clearingRows[i]] = true;
        }
        var nextBoard = [];
        for (var r = 0; r < TOTAL_ROWS; ++r) {
            if (!clearSet[r]) {
                nextBoard.push(state.board[r]);
            }
        }
        while (nextBoard.length < TOTAL_ROWS) {
            var emptyRow = [];
            for (var c = 0; c < COLS; ++c) {
                emptyRow.push("");
            }
            nextBoard.unshift(emptyRow);
        }
        state.board = nextBoard;
        state.clearingRows = [];
        state.clearAnimTimer = 0.0;
    }

    state.phase = "playing";
    _spawnNextFromQueue(sfxEvents);
}

function hardDrop(sfxEvents) {
    if (state.phase !== "playing" || !state.active) {
        return false;
    }
    var p = state.active;
    var startY = p.y;
    var gy = getGhostY();
    var dist = gy - startY;

    // Compute horizontal bounds of the active piece for the OLED light beam
    var cells = getCells(p.type, p.rot, p.x, startY);
    var minX = COLS;
    var maxX = -1;
    var minCellY = TOTAL_ROWS;
    var maxCellYEnd = -1;
    for (var i = 0; i < 4; ++i) {
        if (cells[i][0] < minX) minX = cells[i][0];
        if (cells[i][0] > maxX) maxX = cells[i][0];
        if (cells[i][1] < minCellY) minCellY = cells[i][1];
        if (cells[i][1] + dist > maxCellYEnd) maxCellYEnd = cells[i][1] + dist;
    }

    if (dist > 0) {
        state.score += dist * 2;
        state.hardDropBeams.push({
            x: minX,
            widthCols: (maxX - minX + 1),
            yStart: Math.max(0, minCellY - BUFFER_ROWS),
            yEnd: Math.max(0, maxCellYEnd - BUFFER_ROWS + 1),
            color: COLORS[p.type],
            age: 0.0,
            duration: 0.180
        });
        if (state.hardDropBeams.length > 4) {
            state.hardDropBeams.shift();
        }
    }

    // Crisp 2px downward board micro-impact spring (80ms)
    state.boardImpactY = 2.0;
    state.boardImpactTimer = 0.080;

    p.y = gy;
    if (dist > 0) {
        state.lastActionWasRotate = false;
    }
    _lockActivePiece(true, sfxEvents);
    return true;
}

function softDropStep(sfxEvents) {
    if (state.phase !== "playing" || !state.active) {
        return false;
    }
    var p = state.active;
    if (canPlace(p.type, p.rot, p.x, p.y + 1)) {
        p.y += 1;
        state.score += 1;
        state.gravityTimer = 0.0;
        state.lastActionWasRotate = false;
        if (p.y > state.lowestRow) {
            state.lowestRow = p.y;
            state.lockResets = 0;
            state.lockTimer = 0.0;
        }
        return true;
    }
    return false;
}

function setDirectionHeld(dir, held, sfxEvents) {
    if (dir < 0) {
        state.leftHeld = held;
    } else if (dir > 0) {
        state.rightHeld = held;
    }

    if (held) {
        state.horizDir = dir;
        state.dasTimer = 0.0;
        state.arrTimer = 0.0;
        moveHorizontal(dir, sfxEvents);
    } else {
        if (dir < 0 && state.rightHeld) {
            state.horizDir = 1;
            state.dasTimer = 0.0;
            state.arrTimer = 0.0;
        } else if (dir > 0 && state.leftHeld) {
            state.horizDir = -1;
            state.dasTimer = 0.0;
            state.arrTimer = 0.0;
        } else if (state.horizDir === dir) {
            state.horizDir = 0;
            state.dasTimer = 0.0;
            state.arrTimer = 0.0;
        }
    }
}

function setSoftDropHeld(held, sfxEvents) {
    var wasHeld = state.softDropHeld;
    state.softDropHeld = held;
    if (held && !wasHeld) {
        state.softDropTimer = 0.0;
        softDropStep(sfxEvents);
    }
}

function _tickVfx(dt) {
    // Hard-drop light beams (fade out over 180ms)
    var nextBeams = [];
    for (var b = 0; b < state.hardDropBeams.length; ++b) {
        var bm = state.hardDropBeams[b];
        bm.age += dt;
        if (bm.age < bm.duration) {
            nextBeams.push(bm);
        }
    }
    state.hardDropBeams = nextBeams;

    // Downward board micro-impact spring (80ms)
    if (state.boardImpactTimer > 0.0) {
        state.boardImpactTimer = Math.max(0.0, state.boardImpactTimer - dt);
        var u = state.boardImpactTimer / 0.080;
        // Quick impact down then snappy spring return
        state.boardImpactY = 2.0 * Math.sin(u * Math.PI * 0.5);
    } else {
        state.boardImpactY = 0.0;
    }

    // Glowing line-clear micro-sparks
    var nextSparks = [];
    for (var s = 0; s < state.clearSparks.length; ++s) {
        var sp = state.clearSparks[s];
        sp.age += dt;
        if (sp.age < sp.life) {
            sp.x += sp.vx * dt;
            sp.y += sp.vy * dt;
            sp.vy += 12.0 * dt;
            nextSparks.push(sp);
        }
    }
    state.clearSparks = nextSparks;

    // Floating typography callouts (900ms)
    var nextCallouts = [];
    for (var c = 0; c < state.callouts.length; ++c) {
        var cal = state.callouts[c];
        cal.age += dt;
        if (cal.age < cal.duration) {
            nextCallouts.push(cal);
        }
    }
    state.callouts = nextCallouts;
}

function tick(dtSec) {
    var dt = Math.min(0.05, Math.max(0.001, dtSec));
    var sfx = [];

    _tickVfx(dt);

    if (state.phase === "clearing") {
        state.clearAnimTimer += dt;
        if (state.clearAnimTimer >= CLEAR_ANIM_SEC) {
            _collapseClearedRows(sfx);
        }
        return sfx;
    }

    if (state.phase !== "playing" || !state.active) {
        return sfx;
    }

    // 1. Horizontal DAS / ARR
    if (state.horizDir !== 0) {
        state.dasTimer += dt;
        if (state.dasTimer >= DAS_SEC) {
            state.arrTimer += dt;
            var guard = 0;
            while (state.arrTimer >= ARR_SEC && guard < 10) {
                state.arrTimer -= ARR_SEC;
                guard += 1;
                if (!moveHorizontal(state.horizDir, sfx)) {
                    break;
                }
            }
        }
    }

    // 2. Soft drop OR natural gravity
    var p = state.active;
    var gravInt = gravityIntervalForLevel(state.level);
    if (state.softDropHeld) {
        var effInt = Math.min(SOFT_DROP_INTERVAL, gravInt);
        state.softDropTimer += dt;
        var sGuard = 0;
        while (state.softDropTimer >= effInt && sGuard < 6) {
            state.softDropTimer -= effInt;
            sGuard += 1;
            if (!softDropStep(sfx)) {
                break;
            }
        }
    } else {
        state.gravityTimer += dt;
        var gGuard = 0;
        while (state.gravityTimer >= gravInt && gGuard < 6) {
            state.gravityTimer -= gravInt;
            gGuard += 1;
            if (canPlace(p.type, p.rot, p.x, p.y + 1)) {
                p.y += 1;
                state.lastActionWasRotate = false;
                if (p.y > state.lowestRow) {
                    state.lowestRow = p.y;
                    state.lockResets = 0;
                    state.lockTimer = 0.0;
                }
            } else {
                break;
            }
        }
    }

    // 3. Guideline 500ms Lock Delay (with 15-move reset cap)
    if (state.active && isGrounded()) {
        state.lockTimer += dt;
        if (state.lockTimer >= LOCK_DELAY_SEC) {
            _lockActivePiece(false, sfx);
        }
    } else {
        state.lockTimer = 0.0;
    }

    return sfx;
}

function getNextPieces(count) {
    _ensureQueue();
    var out = [];
    for (var i = 0; i < count && i < state.queue.length; ++i) {
        out.push(state.queue[i]);
    }
    return out;
}

function hasActiveRun() {
    return state.phase === "playing" || state.phase === "paused" || state.phase === "clearing";
}
