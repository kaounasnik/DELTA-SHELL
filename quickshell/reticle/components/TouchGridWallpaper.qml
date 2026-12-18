/*
 * TouchGridWallpaper.qml
 * Faithful QML / Qt 6 translation of TouchGrid & PieceMotion physics by Saivion Hayes.
 *
 * Copyright (c) Saivion Hayes
 *
 * MIT License with Commons Clause License Condition v1.0
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 *
 * "Commons Clause" License Condition v1.0
 *
 * The Software is provided to you by the Licensor under the License, as defined
 * below, subject to the following condition.
 *
 * Without limiting other conditions in the License, the grant of rights under
 * the License will not include, and the License does not grant to you, the right
 * to Sell the Software.
 *
 * For purposes of the foregoing, "Sell" means practicing any or all of the rights
 * granted to you under the License to provide to third parties, for a fee or other
 * consideration (including without limitation fees for hosting or consulting/support
 * services related to the Software), a product or service whose value derives,
 * entirely or substantially, from the functionality of the Software. Any license
 * notice or attribution required by the License must also include this Commons
 * Clause License Condition notice.
 */

import QtQuick
import "../core"
import "../services"

Item {
    id: root

    // =========================================================================
    // PUBLIC CONFIGURABLE PROPERTIES (MATCHING SWIFTUI TouchGrid DEFAULTS)
    // =========================================================================
    property real spacing: 26            // range 16..40
    property real dotSize: 4             // range 2..7
    property real radius: 130            // range 80..220
    property real baseOpacity: 0.18
    property bool ripplesEnabled: true
    property bool hoverReactive: true
    property bool reduceMotion: SettingsService.reduceMotion
    property string styleId: "standard"  // standard | sky | lilac | sage | butter | mono | dynamic

    // Automatic Dark / Light mode adaptation (overrideable for previews)
    property bool darkMode: ThemeEngineService.themeMode !== "light"
    property bool obsidianGround: false

    // Interaction & lifecycle gating (allows Settings preview to stay at 0% idle CPU)
    property bool interactive: true
    property bool activeWindow: true
    property bool preventPointerStealing: true

    signal pointerPressed(real x, real y)
    signal tapped(real x, real y)

    // =========================================================================
    // DERIVED GEOMETRY & COLOR TOKENS
    // =========================================================================
    readonly property real _spacing: Math.max(8, Math.min(64, Number(spacing) || 26))
    readonly property real _dotSize: Math.max(1.5, Math.min(12, Number(dotSize) || 4))
    readonly property real _radius: Math.max(32, Math.min(320, Number(radius) || 130))
    readonly property real _baseOpacity: Math.max(0.04, Math.min(0.85, Number(baseOpacity) || 0.18))

    readonly property color groundColor: darkMode
        ? (obsidianGround ? "#000000" : "#121212")
        : "#F3F2EE"
    readonly property color restingDotColor: darkMode ? "#FFFFFF" : "#121212"
    readonly property color highlightColor: {
        const sid = String(styleId || "standard").trim().toLowerCase();
        if (sid === "sky") return "#2E8BFF";
        if (sid === "lilac") return "#FF005C";
        if (sid === "sage") return "#00C4A7";
        if (sid === "butter") return "#FFC21A";
        if (sid === "mono") return darkMode ? "#FFFFFF" : "#121212";
        if (sid === "dynamic") return Theme.systemAccent;
        return "#FF0000";
    }

    readonly property int gridCols: width > 0 ? Math.max(1, Math.floor(width / _spacing)) : 0
    readonly property int gridRows: height > 0 ? Math.max(1, Math.floor(height / _spacing)) : 0
    readonly property real gridOffsetX: gridCols > 0 ? (width - (gridCols - 1) * _spacing) * 0.5 : 0
    readonly property real gridOffsetY: gridRows > 0 ? (height - (gridRows - 1) * _spacing) * 0.5 : 0

    // =========================================================================
    // PIECE MOTION ANALYTICAL CONSTANTS
    // =========================================================================
    readonly property real _twoPi: Math.PI * 2.0
    // Press swell: PieceMotion.tight (duration = 0.14, bounce = 0, critically damped)
    readonly property real _pressDuration: 0.14
    readonly property real _pressW0: (Math.PI * 2.0) / 0.14
    // Release spring: PieceMotion.expressive (duration = 0.48, bounce = 0.48, zeta = 0.52)
    readonly property real _relDuration: 0.48
    readonly property real _relZeta: 0.52
    readonly property real _relW0: (Math.PI * 2.0) / 0.48
    readonly property real _relWd: ((Math.PI * 2.0) / 0.48) * Math.sqrt(1.0 - 0.52 * 0.52)
    // Reduce-motion release: critically damped (duration = 0.25, bounce = 0)
    readonly property real _relRedDuration: 0.25
    readonly property real _relRedW0: (Math.PI * 2.0) / 0.25

    readonly property real _releaseSettleDuration: reduceMotion ? 0.52 : 1.20
    readonly property real _rippleDuration: 1.10
    readonly property real _bloomDuration: 0.45
    readonly property int _maxReleases: 4
    readonly property int _maxRipples: 3
    readonly property real _hoverPeakStrength: 0.52

    // =========================================================================
    // LIVE PHYSICS ENGINE STATE (ZERO PER-FRAME ALLOCATION WHERE POSSIBLE)
    // =========================================================================
    property bool isActive: false
    property var _activePointers: ({})      // map of pointerId -> { id, x, y, startX, startY, startTime, moved, vx, vy, lastX, lastY, lastTime, gain }
    property var _hoverState: null          // { x, y, startTime, vx, vy, lastX, lastY, lastTime, gain }
    property var _releases: []              // max 4: { x, y, driftX, driftY, startTime, from, v0, reduce }
    property var _ripples: []               // max 3: { x, y, startTime, isBloom }
    property double _nowSec: 0
    property bool _activeCanvasDirty: false
    property bool _forceFullClear: true
    property real _prevDirtyMinX: 0
    property real _prevDirtyMinY: 0
    property real _prevDirtyMaxX: 0
    property real _prevDirtyMaxY: 0
    property var _visitStamp: null
    property int _visitEpoch: 0

    clip: true

    // =========================================================================
    // ANALYTICAL PHYSICS FUNCTIONS
    // =========================================================================
    function _now() {
        return Date.now() * 0.001;
    }

    function _tanh(x) {
        if (typeof Math.tanh === "function") {
            return Math.tanh(x);
        }
        if (x > 20) return 1.0;
        if (x < -20) return -1.0;
        const e2x = Math.exp(2.0 * x);
        return (e2x - 1.0) / (e2x + 1.0);
    }

    function _pressLevel(t) {
        if (t <= 0) return 0.0;
        const wt = _pressW0 * t;
        return 1.0 - Math.exp(-wt) * (1.0 + wt);
    }

    function _pressSpeed(t) {
        if (t <= 0) return 0.0;
        const wt = _pressW0 * t;
        return _pressW0 * _pressW0 * t * Math.exp(-wt);
    }

    function _releaseLevel(rel, t) {
        if (t <= 0) return rel.from;
        if (rel.reduce) {
            const w0 = _relRedW0;
            return Math.exp(-w0 * t) * (rel.from + (rel.v0 + w0 * rel.from) * t);
        }
        const z = _relZeta;
        const w0 = _relW0;
        const wd = _relWd;
        const decay = Math.exp(-z * w0 * t);
        const a = rel.from;
        const b = (rel.v0 + z * w0 * rel.from) / wd;
        return decay * (a * Math.cos(wd * t) + b * Math.sin(wd * t));
    }

    function _hasActivePointers() {
        for (const k in _activePointers) {
            if (_activePointers.hasOwnProperty(k)) {
                return true;
            }
        }
        return false;
    }

    function _syncIsActive() {
        const alive = _hasActivePointers()
            || (_hoverState !== null)
            || (_releases.length > 0)
            || (_ripples.length > 0);
        if (isActive !== alive) {
            isActive = alive;
        }
    }

    function _ensureVisitBuffer() {
        const needed = gridCols * gridRows;
        if (needed <= 0) {
            _visitStamp = null;
            return;
        }
        if (!_visitStamp || _visitStamp.length !== needed) {
            _visitStamp = new Uint16Array(needed);
            _visitEpoch = 0;
        }
    }

    function _nextVisitEpoch() {
        _ensureVisitBuffer();
        if (!_visitStamp) return 0;
        _visitEpoch += 1;
        if (_visitEpoch >= 65500) {
            _visitStamp.fill(0);
            _visitEpoch = 1;
        }
        return _visitEpoch;
    }

    function _pushRelease(px, py, vx, vy, fromLevel, speedVal) {
        if (fromLevel <= 0.002) {
            return;
        }
        const red = root.reduceMotion;
        const dur = red ? _relRedDuration : _relDuration;
        const cap = (_twoPi / dur) * 1.5 * fromLevel;
        const v0 = Math.max(-cap, Math.min(cap, speedVal));

        // Momentum coasting (coastRate = 0.99, reach = radius * 0.5)
        let driftX = 0.0;
        let driftY = 0.0;
        if (!red) {
            const travelX = vx * 0.099;
            const travelY = vy * 0.099;
            const len = Math.hypot(travelX, travelY);
            const reach = _radius * 0.5;
            if (len > 0.5 && reach > 0.0) {
                const scale = (reach * _tanh(len / reach)) / len;
                driftX = travelX * scale;
                driftY = travelY * scale;
            }
        }

        const rel = {
            x: px,
            y: py,
            driftX: driftX,
            driftY: driftY,
            startTime: _now(),
            from: fromLevel,
            v0: v0,
            reduce: red
        };
        _releases.push(rel);
        while (_releases.length > _maxReleases) {
            _releases.shift();
        }
    }

    function _pushRipple(px, py) {
        if (!ripplesEnabled) {
            return;
        }
        _ripples.push({
            x: px,
            y: py,
            startTime: _now(),
            isBloom: root.reduceMotion
        });
        while (_ripples.length > _maxRipples) {
            _ripples.shift();
        }
    }

    // =========================================================================
    // POINTER & TOUCH LIFECYCLE HANDLERS
    // =========================================================================
    function _beginPointer(pid, px, py) {
        const now = _now();
        // Promote/replace any soft hover field immediately so there is no double lift
        if (_hoverState !== null) {
            hoverIdleTimer.stop();
            _hoverState = null;
        }
        _activePointers[pid] = {
            id: pid,
            x: px,
            y: py,
            startX: px,
            startY: py,
            startTime: now,
            moved: 0.0,
            vx: 0.0,
            vy: 0.0,
            lastX: px,
            lastY: py,
            lastTime: now,
            gain: 1.0
        };
        _nowSec = now;
        _syncIsActive();
        pointerPressed(px, py);
        if (activeWindow && visible && width > 0 && height > 0) {
            activeCanvas.requestPaint();
        }
    }

    function _movePointer(pid, px, py) {
        const p = _activePointers[pid];
        if (!p) {
            return;
        }
        const now = _now();
        const dt = now - p.lastTime;
        const dx = px - p.lastX;
        const dy = py - p.lastY;
        const distFromStart = Math.hypot(px - p.startX, py - p.startY);
        if (distFromStart > p.moved) {
            p.moved = distFromStart;
        }
        if (dt >= 0.004 && dt <= 0.12) {
            const instVx = dx / dt;
            const instVy = dy / dt;
            // Smooth recent pointer samples for silky momentum coasting
            p.vx = p.vx * 0.45 + instVx * 0.55;
            p.vy = p.vy * 0.45 + instVy * 0.55;
        } else if (dt > 0.12) {
            p.vx = 0.0;
            p.vy = 0.0;
        }
        p.x = px;
        p.y = py;
        p.lastX = px;
        p.lastY = py;
        p.lastTime = now;
        _nowSec = now;
    }

    function _endPointer(pid, px, py, allowTap) {
        const p = _activePointers[pid];
        if (!p) {
            return;
        }
        const now = _now();
        const held = Math.max(0.0, now - p.startTime);
        const endX = (px !== undefined && px !== null) ? px : p.x;
        const endY = (py !== undefined && py !== null) ? py : p.y;
        const finalDist = Math.hypot(endX - p.startX, endY - p.startY);
        const moved = Math.max(p.moved, finalDist);

        // Zero velocity if pointer paused before lift
        const staleDt = now - p.lastTime;
        const vx = staleDt > 0.08 ? 0.0 : p.vx;
        const vy = staleDt > 0.08 ? 0.0 : p.vy;

        const fromLevel = _pressLevel(held) * p.gain;
        const speedVal = _pressSpeed(held) * p.gain;

        delete _activePointers[pid];

        _pushRelease(endX, endY, vx, vy, fromLevel, speedVal);

        if (allowTap && moved < 8.0 && held < 0.30) {
            _pushRipple(endX, endY);
            tapped(endX, endY);
        }

        _nowSec = now;
        _syncIsActive();
        if (activeWindow && visible && width > 0 && height > 0) {
            activeCanvas.requestPaint();
        }
    }

    function _updateHover(px, py) {
        if (!hoverReactive || !interactive || !activeWindow || _hasActivePointers()) {
            return;
        }
        const now = _now();
        if (_hoverState === null) {
            _hoverState = {
                x: px,
                y: py,
                startTime: now,
                vx: 0.0,
                vy: 0.0,
                lastX: px,
                lastY: py,
                lastTime: now,
                gain: _hoverPeakStrength
            };
        } else {
            const dt = now - _hoverState.lastTime;
            if (dt >= 0.004 && dt <= 0.12) {
                const instVx = (px - _hoverState.lastX) / dt;
                const instVy = (py - _hoverState.lastY) / dt;
                _hoverState.vx = _hoverState.vx * 0.5 + instVx * 0.5;
                _hoverState.vy = _hoverState.vy * 0.5 + instVy * 0.5;
            } else if (dt > 0.12) {
                _hoverState.vx = 0.0;
                _hoverState.vy = 0.0;
            }
            _hoverState.x = px;
            _hoverState.y = py;
            _hoverState.lastX = px;
            _hoverState.lastY = py;
            _hoverState.lastTime = now;
        }
        hoverIdleTimer.restart();
        _nowSec = now;
        _syncIsActive();
    }

    function _releaseHover() {
        hoverIdleTimer.stop();
        if (_hoverState === null) {
            return;
        }
        const h = _hoverState;
        _hoverState = null;
        const now = _now();
        const held = Math.max(0.0, now - h.startTime);
        const staleDt = now - h.lastTime;
        const vx = staleDt > 0.08 ? 0.0 : h.vx * 0.55;
        const vy = staleDt > 0.08 ? 0.0 : h.vy * 0.55;
        const fromLevel = _pressLevel(held) * h.gain;
        const speedVal = _pressSpeed(held) * h.gain;
        _pushRelease(h.x, h.y, vx, vy, fromLevel, speedVal);
        _nowSec = now;
        _syncIsActive();
    }

    function _clearAllMotion() {
        hoverIdleTimer.stop();
        _activePointers = ({});
        _hoverState = null;
        _releases = [];
        _ripples = [];
        _forceFullClear = true;
        _syncIsActive();
        if (_activeCanvasDirty && width > 0 && height > 0) {
            activeCanvas.requestPaint();
        }
    }

    function _tickFrame() {
        const now = _now();
        _nowSec = now;

        // Purge settled releases so FrameAnimation pauses cleanly at 0% CPU
        for (let i = _releases.length - 1; i >= 0; --i) {
            const rel = _releases[i];
            const settleDur = rel.reduce ? 0.52 : 1.20;
            if ((now - rel.startTime) >= settleDur) {
                _releases.splice(i, 1);
            }
        }

        // Purge finished ripples / blooms
        for (let j = _ripples.length - 1; j >= 0; --j) {
            const rip = _ripples[j];
            const dur = rip.isBloom ? _bloomDuration : _rippleDuration;
            if ((now - rip.startTime) >= dur) {
                _ripples.splice(j, 1);
            }
        }

        _syncIsActive();

        if (width > 0 && height > 0) {
            if (isActive || _activeCanvasDirty) {
                activeCanvas.requestPaint();
            }
        }
    }

    function _repaintStatic() {
        _forceFullClear = true;
        if (width > 0 && height > 0) {
            staticGridCanvas.requestPaint();
            if (_activeCanvasDirty || isActive) {
                activeCanvas.requestPaint();
            }
        }
    }

    onWidthChanged: _repaintStatic()
    onHeightChanged: _repaintStatic()
    onSpacingChanged: _repaintStatic()
    onDotSizeChanged: _repaintStatic()
    onBaseOpacityChanged: _repaintStatic()
    onDarkModeChanged: _repaintStatic()
    onObsidianGroundChanged: _repaintStatic()
    onHighlightColorChanged: {
        if (isActive && width > 0 && height > 0) {
            activeCanvas.requestPaint();
        }
    }
    onHoverReactiveChanged: {
        if (!hoverReactive && _hoverState !== null) {
            _releaseHover();
        }
    }
    onActiveWindowChanged: {
        if (!activeWindow) {
            _clearAllMotion();
        }
    }

    Component.onCompleted: {
        _repaintStatic();
    }

    Component.onDestruction: {
        hoverIdleTimer.stop();
        _activePointers = ({});
        _hoverState = null;
        _releases = [];
        _ripples = [];
    }

    // =========================================================================
    // LAYER 0: SOLID GROUND SURFACE (#121212 dark / #000000 obsidian / #F3F2EE light)
    // =========================================================================
    Rectangle {
        anchors.fill: parent
        color: root.groundColor
    }

    // =========================================================================
    // LAYER 1: STATIC RESTING DOT GRID (RENDERED ONCE ON RESIZE / PARAM / THEME CHANGE)
    // =========================================================================
    Canvas {
        id: staticGridCanvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            if (!ctx || width <= 0 || height <= 0) {
                return;
            }
            ctx.clearRect(0, 0, width, height);

            const cols = root.gridCols;
            const rows = root.gridRows;
            if (cols <= 0 || rows <= 0) {
                return;
            }

            const sp = root._spacing;
            const r = root._dotSize * 0.5;
            const ox = root.gridOffsetX;
            const oy = root.gridOffsetY;
            const rc = root.restingDotColor;
            const twoPi = root._twoPi;

            ctx.fillStyle = "rgba("
                + Math.round(rc.r * 255) + ","
                + Math.round(rc.g * 255) + ","
                + Math.round(rc.b * 255) + ","
                + root._baseOpacity.toFixed(4) + ")";

            // Single batched path for the entire resting dot matrix (< 1ms)
            ctx.beginPath();
            for (let row = 0; row < rows; ++row) {
                const gy = oy + row * sp;
                for (let col = 0; col < cols; ++col) {
                    const gx = ox + col * sp;
                    ctx.moveTo(gx + r, gy);
                    ctx.arc(gx, gy, r, 0, twoPi);
                }
            }
            ctx.fill();
        }
    }

    // =========================================================================
    // LAYER 2: ACTIVE INTERACTION CANVAS (BOUNDING-BOX CULLED, 0% IDLE CPU)
    // =========================================================================
    Canvas {
        id: activeCanvas
        anchors.fill: parent
        renderTarget: Canvas.Image
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            if (!ctx || width <= 0 || height <= 0) {
                return;
            }

            // Clear previous dirty region (or full canvas on resize/clear)
            if (root._forceFullClear) {
                ctx.clearRect(0, 0, width, height);
                root._forceFullClear = false;
            } else if (root._activeCanvasDirty) {
                const cx = Math.max(0, Math.floor(root._prevDirtyMinX));
                const cy = Math.max(0, Math.floor(root._prevDirtyMinY));
                const cw = Math.min(width - cx, Math.ceil(root._prevDirtyMaxX) - cx);
                const ch = Math.min(height - cy, Math.ceil(root._prevDirtyMaxY) - cy);
                if (cw > 0 && ch > 0) {
                    ctx.clearRect(cx, cy, cw, ch);
                }
            }

            const now = root._nowSec > 0 ? root._nowSec : root._now();
            const cols = root.gridCols;
            const rows = root.gridRows;
            if (cols <= 0 || rows <= 0) {
                root._activeCanvasDirty = false;
                return;
            }

            const sp = root._spacing;
            const dSize = root._dotSize;
            const rad = root._radius;
            const invRad = 1.0 / rad;
            const baseOp = root._baseOpacity;
            const ox = root.gridOffsetX;
            const oy = root.gridOffsetY;
            const twoPi = root._twoPi;

            // Gather active field sources (presses + hover + coasting releases)
            const fields = [];
            const boxes = [];

            for (const pid in root._activePointers) {
                if (!root._activePointers.hasOwnProperty(pid)) continue;
                const p = root._activePointers[pid];
                const t = Math.max(0.0, now - p.startTime);
                const str = root._pressLevel(t) * p.gain;
                if (str > 0.001) {
                    fields.push({ x: p.x, y: p.y, strength: str });
                    boxes.push({ x: p.x, y: p.y, r: rad });
                }
            }

            if (root._hoverState !== null) {
                const h = root._hoverState;
                const t = Math.max(0.0, now - h.startTime);
                const str = root._pressLevel(t) * h.gain;
                if (str > 0.001) {
                    fields.push({ x: h.x, y: h.y, strength: str });
                    boxes.push({ x: h.x, y: h.y, r: rad });
                }
            }

            for (let i = 0; i < root._releases.length; ++i) {
                const rel = root._releases[i];
                const t = Math.max(0.0, now - rel.startTime);
                const settleDur = rel.reduce ? 0.52 : 1.20;
                if (t >= settleDur) continue;
                const str = root._releaseLevel(rel, t);
                if (Math.abs(str) < 0.0015) continue;
                const coast = 1.0 - Math.pow(0.99, t * 1000.0);
                const cx = rel.x + rel.driftX * coast;
                const cy = rel.y + rel.driftY * coast;
                fields.push({ x: cx, y: cy, strength: str });
                boxes.push({ x: cx, y: cy, r: rad });
            }

            // Gather active ripples & reduce-motion blooms
            const activeRipples = [];
            const rippleReach = rad * 2.4;
            const bloomReach = rad * 1.6;
            const invBloomReach = 1.0 / bloomReach;

            for (let j = 0; j < root._ripples.length; ++j) {
                const rip = root._ripples[j];
                const t = Math.max(0.0, now - rip.startTime);
                if (rip.isBloom) {
                    const p = t / root._bloomDuration;
                    if (p >= 1.0) continue;
                    const env = Math.min(p * 6.0, 1.0) * (1.0 - p) * (1.0 - p);
                    if (env <= 0.001) continue;
                    activeRipples.push({
                        x: rip.x,
                        y: rip.y,
                        isBloom: true,
                        envelope: env
                    });
                    boxes.push({ x: rip.x, y: rip.y, r: bloomReach });
                } else {
                    const p = t / root._rippleDuration;
                    if (p >= 1.0) continue;
                    const oneMinusP = 1.0 - p;
                    const eased = 1.0 - oneMinusP * oneMinusP * oneMinusP;
                    const front = eased * rippleReach;
                    const band = sp * (1.2 + eased * 2.0);
                    const invBand = 1.0 / band;
                    const maxBandR = front + band * 3.0;
                    activeRipples.push({
                        x: rip.x,
                        y: rip.y,
                        isBloom: false,
                        front: front,
                        band: band,
                        invBand: invBand,
                        fade: oneMinusP * 0.7
                    });
                    boxes.push({ x: rip.x, y: rip.y, r: maxBandR });
                }
            }

            if (boxes.length === 0) {
                root._activeCanvasDirty = false;
                return;
            }

            const gc = root.groundColor;
            const groundStyle = "rgb("
                + Math.round(gc.r * 255) + ","
                + Math.round(gc.g * 255) + ","
                + Math.round(gc.b * 255) + ")";

            const rc = root.restingDotColor;
            const restPrefix = "rgba("
                + Math.round(rc.r * 255) + ","
                + Math.round(rc.g * 255) + ","
                + Math.round(rc.b * 255) + ",";

            const hc = root.highlightColor;
            const hiPrefix = "rgba("
                + Math.round(hc.r * 255) + ","
                + Math.round(hc.g * 255) + ","
                + Math.round(hc.b * 255) + ",";

            const maskMinR = dSize * 0.5 + 1.5;
            const maxDotHalf = dSize * (1.0 + 2.2) * 0.5 + 3.0;

            const epoch = root._nextVisitEpoch();
            const visitBuf = root._visitStamp;
            const fieldCount = fields.length;
            const ripCount = activeRipples.length;

            let dirtyMinX = width;
            let dirtyMinY = height;
            let dirtyMaxX = 0;
            let dirtyMaxY = 0;
            let drewAny = false;

            // Iterate ONLY over (col, row) cells inside clamped bounding boxes of active fields/ripples
            for (let b = 0; b < boxes.length; ++b) {
                const box = boxes[b];
                const minCol = Math.max(0, Math.floor((box.x - box.r - ox) / sp));
                const maxCol = Math.min(cols - 1, Math.ceil((box.x + box.r - ox) / sp));
                const minRow = Math.max(0, Math.floor((box.y - box.r - oy) / sp));
                const maxRow = Math.min(rows - 1, Math.ceil((box.y + box.r - oy) / sp));

                if (minCol > maxCol || minRow > maxRow) {
                    continue;
                }

                for (let row = minRow; row <= maxRow; ++row) {
                    const gy = oy + row * sp;
                    const rowBase = row * cols;
                    for (let col = minCol; col <= maxCol; ++col) {
                        const cellIdx = rowBase + col;
                        if (visitBuf) {
                            if (visitBuf[cellIdx] === epoch) {
                                continue;
                            }
                            visitBuf[cellIdx] = epoch;
                        }

                        const gx = ox + col * sp;
                        let lift = 0.0;
                        let glow = 0.0;

                        // Active press, hover & release fields
                        for (let f = 0; f < fieldCount; ++f) {
                            const fld = fields[f];
                            const dx = gx - fld.x;
                            const dy = gy - fld.y;
                            const distSq = dx * dx + dy * dy;
                            if (distSq < rad * rad) {
                                const d = Math.sqrt(distSq);
                                const falloff = Math.max(0.0, 1.0 - d * invRad);
                                lift += falloff * falloff * (3.0 - 2.0 * falloff) * fld.strength;
                            }
                        }

                        // Ripples & reduce-motion blooms
                        for (let rIdx = 0; rIdx < ripCount; ++rIdx) {
                            const rp = activeRipples[rIdx];
                            const dx = gx - rp.x;
                            const dy = gy - rp.y;
                            const d = Math.sqrt(dx * dx + dy * dy);
                            if (rp.isBloom) {
                                if (d < bloomReach) {
                                    const falloff = Math.max(0.0, 1.0 - d * invBloomReach);
                                    glow += falloff * falloff * (3.0 - 2.0 * falloff) * rp.envelope * 0.8;
                                }
                            } else {
                                const delta = d - rp.front;
                                if (Math.abs(delta) < rp.band * 3.0) {
                                    const q = delta * rp.invBand;
                                    lift += Math.exp(-(q * q)) * rp.fade;
                                }
                            }
                        }

                        if (Math.abs(lift) < 0.002 && glow < 0.002) {
                            continue;
                        }

                        // Exact final dot math
                        if (lift < -0.12) lift = -0.12;
                        else if (lift > 1.0) lift = 1.0;

                        const s = dSize * (1.0 + lift * 2.2);
                        const dotR = s * 0.5;
                        const rise = Math.min(Math.max(lift, 0.0) + glow, 1.0);

                        // 1. Mask the static resting dot underneath so negative -0.12 dips shrink cleanly
                        const maskR = Math.max(maskMinR, dotR + 1.0);
                        ctx.fillStyle = groundStyle;
                        ctx.beginPath();
                        ctx.arc(gx, gy, maskR, 0, twoPi);
                        ctx.fill();

                        // 2. Draw faded resting dot
                        const restAlpha = baseOp * (1.0 - rise);
                        if (restAlpha > 0.004 && dotR > 0.1) {
                            ctx.fillStyle = restPrefix + restAlpha.toFixed(4) + ")";
                            ctx.beginPath();
                            ctx.arc(gx, gy, dotR, 0, twoPi);
                            ctx.fill();
                        }

                        // 3. Draw swelled highlight dot
                        if (rise > 0.01 && dotR > 0.1) {
                            const hiAlpha = Math.min(1.0, 0.25 + rise * 0.9);
                            ctx.fillStyle = hiPrefix + hiAlpha.toFixed(4) + ")";
                            ctx.beginPath();
                            ctx.arc(gx, gy, dotR, 0, twoPi);
                            ctx.fill();
                        }

                        drewAny = true;
                        const pad = Math.max(maskR + 1.5, maxDotHalf);
                        if (gx - pad < dirtyMinX) dirtyMinX = gx - pad;
                        if (gy - pad < dirtyMinY) dirtyMinY = gy - pad;
                        if (gx + pad > dirtyMaxX) dirtyMaxX = gx + pad;
                        if (gy + pad > dirtyMaxY) dirtyMaxY = gy + pad;
                    }
                }
            }

            root._activeCanvasDirty = drewAny;
            if (drewAny) {
                root._prevDirtyMinX = dirtyMinX;
                root._prevDirtyMinY = dirtyMinY;
                root._prevDirtyMaxX = dirtyMaxX;
                root._prevDirtyMaxY = dirtyMaxY;
            }
        }
    }

    // =========================================================================
    // VSYNC FRAME LOOP (PAUSES AT 0% CPU WHEN SETTLED)
    // =========================================================================
    FrameAnimation {
        id: frameAnim
        running: root.isActive && root.visible && root.activeWindow
        onTriggered: root._tickFrame()
    }

    // Smoothly releases soft hover field once cursor stops moving so CPU drops to 0%
    Timer {
        id: hoverIdleTimer
        interval: 280
        repeat: false
        onTriggered: root._releaseHover()
    }

    // =========================================================================
    // DUAL INPUT: WAYLAND MULTI-TOUCH + MOUSE CLICK/DRAG/HOVER
    // =========================================================================
    MouseArea {
        id: pointerArea
        anchors.fill: parent
        enabled: root.interactive && root.activeWindow
        hoverEnabled: root.hoverReactive
        acceptedButtons: Qt.LeftButton
        preventStealing: root.preventPointerStealing

        onPressed: mouse => {
            root._beginPointer("mouse", mouse.x, mouse.y);
        }

        onPositionChanged: mouse => {
            if (pressed) {
                root._movePointer("mouse", mouse.x, mouse.y);
            } else if (root.hoverReactive) {
                root._updateHover(mouse.x, mouse.y);
            }
        }

        onReleased: mouse => {
            root._endPointer("mouse", mouse.x, mouse.y, true);
        }

        onCanceled: {
            root._endPointer("mouse", null, null, false);
        }

        onExited: {
            root._releaseHover();
        }
    }

    MultiPointTouchArea {
        id: touchArea
        anchors.fill: parent
        enabled: root.interactive && root.activeWindow && root.preventPointerStealing
        mouseEnabled: false

        onPressed: touchPoints => {
            for (let i = 0; i < touchPoints.length; ++i) {
                const tp = touchPoints[i];
                root._beginPointer("touch-" + tp.pointId, tp.x, tp.y);
            }
        }

        onUpdated: touchPoints => {
            for (let i = 0; i < touchPoints.length; ++i) {
                const tp = touchPoints[i];
                root._movePointer("touch-" + tp.pointId, tp.x, tp.y);
            }
        }

        onReleased: touchPoints => {
            for (let i = 0; i < touchPoints.length; ++i) {
                const tp = touchPoints[i];
                root._endPointer("touch-" + tp.pointId, tp.x, tp.y, true);
            }
        }

        onCanceled: touchPoints => {
            for (let i = 0; i < touchPoints.length; ++i) {
                const tp = touchPoints[i];
                root._endPointer("touch-" + tp.pointId, tp.x, tp.y, false);
            }
        }
    }
}
