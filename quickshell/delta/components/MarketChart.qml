import QtQuick
import "../core"

Item {
    id: chart

    // Public configuration
    property var series: []
    property real referencePrice: 0
    property bool positive: true
    property bool sparklineOnly: false
    property string currencySymbol: "$"

    // Read-only live scrub outputs (driven by HoverHandler + MouseArea when !sparklineOnly)
    property bool _scrubbing: false
    property real _scrubPrice: 0
    property real _scrubTimeMs: 0
    property int _scrubIndex: -1

    readonly property bool scrubbing: !sparklineOnly && _scrubbing
    readonly property real scrubPrice: _scrubPrice
    readonly property real scrubTimeMs: _scrubTimeMs
    readonly property int scrubIndex: _scrubIndex
    readonly property bool dragging: !sparklineOnly && scrubArea.pressed

    readonly property color accentColor: positive ? Theme.positive : Theme.critical

    // Computed price extrema for canvas + subtle high/low micro-labels
    readonly property var _bounds: {
        const arr = series;
        if (!arr || arr.length === 0) {
            return { valid: false, minP: 0, maxP: 0, plotMin: 0, plotMax: 1 };
        }
        let minP = Number.POSITIVE_INFINITY;
        let maxP = Number.NEGATIVE_INFINITY;
        for (let i = 0; i < arr.length; ++i) {
            const pt = arr[i];
            if (!pt) continue;
            const p = Number(pt.p);
            if (!isFinite(p)) continue;
            if (p < minP) minP = p;
            if (p > maxP) maxP = p;
        }
        if (!isFinite(minP) || !isFinite(maxP)) {
            return { valid: false, minP: 0, maxP: 0, plotMin: 0, plotMax: 1 };
        }
        let plotMin = minP;
        let plotMax = maxP;
        if (!sparklineOnly && referencePrice > 0 && isFinite(referencePrice)) {
            if (referencePrice < plotMin) plotMin = referencePrice;
            if (referencePrice > plotMax) plotMax = referencePrice;
        }
        const span = plotMax - plotMin;
        if (span <= 1e-12) {
            const pad = Math.max(Math.abs(plotMax) * 0.01, 0.01);
            plotMin -= pad;
            plotMax += pad;
        } else {
            const pad = span * (sparklineOnly ? 0.10 : 0.08);
            plotMin -= pad;
            plotMax += pad;
        }
        return { valid: true, minP: minP, maxP: maxP, plotMin: plotMin, plotMax: plotMax };
    }

    implicitWidth: sparklineOnly ? 64 : 384
    implicitHeight: sparklineOnly ? 24 : 152

    function _formatAxisPrice(val) {
        if (!isFinite(val) || val <= 0) {
            return "";
        }
        let digits = 2;
        if (val >= 10000) digits = 0;
        else if (val >= 1000) digits = 1;
        else if (val >= 1) digits = 2;
        else if (val >= 0.01) digits = 4;
        else digits = 6;
        const fixed = val.toFixed(digits);
        const parts = fixed.split(".");
        parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",");
        return chart.currencySymbol + (parts.length > 1 ? (parts[0] + "." + parts[1]) : parts[0]);
    }

    function _updateScrubAtX(mouseX) {
        if (sparklineOnly || !series || series.length === 0 || width <= 2) {
            _clearScrub();
            return;
        }
        const padLeft = 2;
        const padRight = 2;
        const plotW = Math.max(1, width - padLeft - padRight);
        const frac = Math.max(0.0, Math.min(1.0, (mouseX - padLeft) / plotW));
        const idx = series.length === 1 ? 0 : Math.round(frac * (series.length - 1));
        const clamped = Math.max(0, Math.min(series.length - 1, idx));
        const pt = series[clamped];
        if (!pt || !isFinite(Number(pt.p))) {
            return;
        }
        const changed = !_scrubbing || _scrubIndex !== clamped;
        _scrubbing = true;
        _scrubIndex = clamped;
        _scrubPrice = Number(pt.p);
        _scrubTimeMs = Number(pt.t) || 0;
        if (changed) {
            canvas.requestPaint();
        }
    }

    function _clearScrub() {
        if (_scrubbing || _scrubIndex !== -1) {
            _scrubbing = false;
            _scrubIndex = -1;
            _scrubPrice = 0;
            _scrubTimeMs = 0;
            canvas.requestPaint();
        }
    }

    onSeriesChanged: {
        if (_scrubbing) {
            if (!series || series.length === 0) {
                _clearScrub();
            } else if (_scrubIndex >= series.length) {
                _scrubIndex = series.length - 1;
                const pt = series[_scrubIndex];
                if (pt) {
                    _scrubPrice = Number(pt.p) || 0;
                    _scrubTimeMs = Number(pt.t) || 0;
                }
            }
        }
        canvas.requestPaint();
    }
    onReferencePriceChanged: canvas.requestPaint()
    onPositiveChanged: canvas.requestPaint()
    onSparklineOnlyChanged: {
        if (sparklineOnly) {
            _clearScrub();
        }
        canvas.requestPaint();
    }
    onVisibleChanged: {
        if (visible) {
            canvas.requestPaint();
        } else if (_scrubbing) {
            _clearScrub();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Threaded

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const w = width;
            const h = height;
            if (w <= 2 || h <= 2) {
                return;
            }

            const ctx = getContext("2d");
            ctx.reset();
            ctx.clearRect(0, 0, w, h);

            const bnd = chart._bounds;
            const raw = chart.series;
            if (!bnd.valid || !raw || raw.length === 0) {
                if (!chart.sparklineOnly) {
                    ctx.save();
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
                    ctx.lineWidth = 1;
                    ctx.setLineDash([3, 4]);
                    ctx.beginPath();
                    ctx.moveTo(2, Math.round(h * 0.5) + 0.5);
                    ctx.lineTo(w - 2, Math.round(h * 0.5) + 0.5);
                    ctx.stroke();
                    ctx.restore();
                }
                return;
            }

            const padLeft = chart.sparklineOnly ? 1 : 2;
            const padRight = chart.sparklineOnly ? 1 : 2;
            const padTop = chart.sparklineOnly ? 2 : 14;
            const padBottom = chart.sparklineOnly ? 2 : 14;
            const plotW = Math.max(1, w - padLeft - padRight);
            const plotH = Math.max(1, h - padTop - padBottom);
            const plotBottom = padTop + plotH;

            const span = Math.max(1e-12, bnd.plotMax - bnd.plotMin);
            function yForPrice(p) {
                const norm = (p - bnd.plotMin) / span;
                return padTop + plotH * (1.0 - Math.max(0.0, Math.min(1.0, norm)));
            }

            const pts = [];
            const denom = Math.max(1, raw.length - 1);
            for (let i = 0; i < raw.length; ++i) {
                const item = raw[i];
                if (!item) continue;
                const p = Number(item.p);
                if (!isFinite(p)) continue;
                const px = raw.length === 1 ? (padLeft + plotW * 0.5) : (padLeft + (i / denom) * plotW);
                const py = yForPrice(p);
                pts.push({ x: px, y: py, idx: i });
            }
            if (pts.length === 0) {
                return;
            }

            const c = Qt.color(chart.accentColor);
            const cr = Math.round(c.r * 255);
            const cg = Math.round(c.g * 255);
            const cb = Math.round(c.b * 255);

            // 1. Dashed horizontal reference baseline (full interactive mode only)
            if (!chart.sparklineOnly && chart.referencePrice > 0 && isFinite(chart.referencePrice)) {
                const refY = Math.round(yForPrice(chart.referencePrice)) + 0.5;
                if (refY >= padTop - 4 && refY <= plotBottom + 4) {
                    ctx.save();
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.14)";
                    ctx.lineWidth = 1;
                    ctx.setLineDash([3, 4]);
                    ctx.beginPath();
                    ctx.moveTo(padLeft, refY);
                    ctx.lineTo(w - padRight, refY);
                    ctx.stroke();
                    ctx.restore();
                }
            }

            if (pts.length === 1) {
                ctx.save();
                ctx.beginPath();
                ctx.arc(pts[0].x, pts[0].y, chart.sparklineOnly ? 1.8 : 3.0, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(" + cr + "," + cg + "," + cb + ",1.0)";
                ctx.fill();
                ctx.restore();
                return;
            }

            function traceCurve(context) {
                context.moveTo(pts[0].x, pts[0].y);
                if (pts.length === 2) {
                    context.lineTo(pts[1].x, pts[1].y);
                    return;
                }
                for (let i = 1; i < pts.length - 1; ++i) {
                    const midX = (pts[i].x + pts[i + 1].x) * 0.5;
                    const midY = (pts[i].y + pts[i + 1].y) * 0.5;
                    context.quadraticCurveTo(pts[i].x, pts[i].y, midX, midY);
                }
                const last = pts[pts.length - 1];
                context.lineTo(last.x, last.y);
            }

            // 2. Translucent vertical gradient wash beneath curve
            const topAlpha = chart.sparklineOnly ? 0.20 : 0.24;
            const midAlpha = chart.sparklineOnly ? 0.05 : 0.07;
            const grad = ctx.createLinearGradient(0, padTop, 0, plotBottom);
            grad.addColorStop(0.0, "rgba(" + cr + "," + cg + "," + cb + "," + topAlpha + ")");
            grad.addColorStop(0.70, "rgba(" + cr + "," + cg + "," + cb + "," + midAlpha + ")");
            grad.addColorStop(1.0, "rgba(" + cr + "," + cg + "," + cb + ",0.0)");

            ctx.save();
            ctx.beginPath();
            traceCurve(ctx);
            ctx.lineTo(pts[pts.length - 1].x, plotBottom);
            ctx.lineTo(pts[0].x, plotBottom);
            ctx.closePath();
            ctx.fillStyle = grad;
            ctx.fill();
            ctx.restore();

            // 3. Crisp antialiased curve stroke
            ctx.save();
            ctx.beginPath();
            traceCurve(ctx);
            ctx.strokeStyle = "rgba(" + cr + "," + cg + "," + cb + ",0.98)";
            ctx.lineWidth = chart.sparklineOnly ? 1.8 : 2.0;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.stroke();
            ctx.restore();

            // 4. Apple Stocks live scrubbing vertical hairline + glowing accent dot
            if (chart.scrubbing && chart.scrubIndex >= 0) {
                let targetPt = null;
                for (let j = 0; j < pts.length; ++j) {
                    if (pts[j].idx === chart.scrubIndex) {
                        targetPt = pts[j];
                        break;
                    }
                }
                if (!targetPt) {
                    const fallbackIdx = Math.max(0, Math.min(pts.length - 1, chart.scrubIndex));
                    targetPt = pts[fallbackIdx];
                }
                if (targetPt) {
                    const lineX = Math.round(targetPt.x) + 0.5;
                    ctx.save();
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.36)";
                    ctx.lineWidth = 1;
                    ctx.beginPath();
                    ctx.moveTo(lineX, 4);
                    ctx.lineTo(lineX, h - 4);
                    ctx.stroke();

                    // Soft outer glow halo
                    ctx.beginPath();
                    ctx.arc(targetPt.x, targetPt.y, 7.5, 0, Math.PI * 2);
                    ctx.fillStyle = "rgba(" + cr + "," + cg + "," + cb + ",0.28)";
                    ctx.fill();

                    // Solid accent dot
                    ctx.beginPath();
                    ctx.arc(targetPt.x, targetPt.y, 3.8, 0, Math.PI * 2);
                    ctx.fillStyle = "rgba(" + cr + "," + cg + "," + cb + ",1.0)";
                    ctx.fill();

                    // Crisp white core specular dot
                    ctx.beginPath();
                    ctx.arc(targetPt.x, targetPt.y, 1.5, 0, Math.PI * 2);
                    ctx.fillStyle = "#FFFFFF";
                    ctx.fill();
                    ctx.restore();
                }
            }
        }
    }

    // Subtle high/low micro-labels tucked at top-right & bottom-right (full mode only)
    Text {
        visible: !chart.sparklineOnly && chart._bounds.valid
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.rightMargin: 2
        text: chart._bounds.valid ? chart._formatAxisPrice(chart._bounds.maxP) : ""
        color: "#8E8E93"
        opacity: chart.scrubbing ? 0.45 : 0.80
        font.family: Theme.fontFamily
        font.pixelSize: 9
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        textFormat: Text.PlainText

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }
    }

    Text {
        visible: !chart.sparklineOnly && chart._bounds.valid
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: 1
        anchors.rightMargin: 2
        text: chart._bounds.valid ? chart._formatAxisPrice(chart._bounds.minP) : ""
        color: "#8E8E93"
        opacity: chart.scrubbing ? 0.45 : 0.80
        font.family: Theme.fontFamily
        font.pixelSize: 9
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        textFormat: Text.PlainText

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }
    }

    // HoverHandler + MouseArea pair for silky Apple-Stocks live pointer scrubbing
    HoverHandler {
        id: scrubHover
        enabled: !chart.sparklineOnly
        onPointChanged: {
            if (hovered) {
                chart._updateScrubAtX(point.position.x);
            }
        }
        onHoveredChanged: {
            if (hovered) {
                chart._updateScrubAtX(point.position.x);
            } else if (!scrubArea.pressed) {
                chart._clearScrub();
            }
        }
    }

    MouseArea {
        id: scrubArea
        anchors.fill: parent
        enabled: !chart.sparklineOnly
        hoverEnabled: !chart.sparklineOnly
        preventStealing: true
        acceptedButtons: Qt.LeftButton
        cursorShape: chart.sparklineOnly ? Qt.ArrowCursor : Qt.CrossCursor

        onPressed: mouse => chart._updateScrubAtX(mouse.x)
        onPositionChanged: mouse => {
            if (containsMouse || pressed) {
                chart._updateScrubAtX(mouse.x);
            }
        }
        onReleased: {
            if (!containsMouse && !scrubHover.hovered) {
                chart._clearScrub();
            }
        }
        onExited: {
            if (!pressed) {
                chart._clearScrub();
            }
        }
        onCanceled: chart._clearScrub()
    }
}
