import QtQuick
import "../core"

Item {
    id: graph

    property var samples: []
    property color accentColor: Theme.amber
    property int maxSamples: 45
    property real lineWidth: 2.0
    property bool showEndpointDot: true

    implicitWidth: 260
    implicitHeight: 68

    onSamplesChanged: canvas.requestPaint()
    onAccentColorChanged: canvas.requestPaint()
    onMaxSamplesChanged: canvas.requestPaint()
    onVisibleChanged: {
        if (visible) {
            canvas.requestPaint();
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

            const padX = 3;
            const padTop = 5;
            const padBottom = 4;
            const plotW = Math.max(1, w - padX * 2);
            const plotH = Math.max(1, h - padTop - padBottom);
            const plotRight = padX + plotW;
            const plotBottom = padTop + plotH;

            // Subtle horizontal grid hairlines at 25%, 50%, 75%
            ctx.save();
            ctx.strokeStyle = "rgba(255, 255, 255, 0.06)";
            ctx.lineWidth = 1;
            const levels = [0.25, 0.5, 0.75];
            for (let g = 0; g < levels.length; ++g) {
                const gy = Math.round(padTop + plotH * (1.0 - levels[g])) + 0.5;
                ctx.beginPath();
                ctx.moveTo(padX, gy);
                ctx.lineTo(plotRight, gy);
                ctx.stroke();
            }
            ctx.restore();

            const raw = graph.samples;
            if (!raw || raw.length === 0) {
                return;
            }

            const cap = Math.max(2, graph.maxSamples);
            const count = Math.min(raw.length, cap);
            const startIdx = raw.length - count;
            const stepX = plotW / (cap - 1);

            const pts = [];
            for (let i = 0; i < count; ++i) {
                const vRaw = Number(raw[startIdx + i]);
                const clamped = isNaN(vRaw) ? 0 : Math.max(0, Math.min(100, vRaw));
                const slotFromRight = (count - 1) - i;
                const px = plotRight - (slotFromRight * stepX);
                const py = padTop + plotH * (1.0 - clamped / 100.0);
                pts.push({ x: px, y: py });
            }

            const c = Qt.color(graph.accentColor);
            const r = Math.round(c.r * 255);
            const gr = Math.round(c.g * 255);
            const b = Math.round(c.b * 255);

            // Single-sample initial dot state
            if (pts.length === 1) {
                if (graph.showEndpointDot) {
                    ctx.beginPath();
                    ctx.arc(pts[0].x, pts[0].y, 2.5, 0, Math.PI * 2);
                    ctx.fillStyle = "rgba(" + r + "," + gr + "," + b + ",1.0)";
                    ctx.fill();
                }
                return;
            }

            // Build smooth monotonic-feeling midpoint quadratic path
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

            // Translucent vertical area fill beneath curve
            const grad = ctx.createLinearGradient(0, padTop, 0, plotBottom);
            grad.addColorStop(0.0, "rgba(" + r + "," + gr + "," + b + ",0.26)");
            grad.addColorStop(0.75, "rgba(" + r + "," + gr + "," + b + ",0.06)");
            grad.addColorStop(1.0, "rgba(" + r + "," + gr + "," + b + ",0.0)");

            ctx.save();
            ctx.beginPath();
            traceCurve(ctx);
            ctx.lineTo(pts[pts.length - 1].x, plotBottom);
            ctx.lineTo(pts[0].x, plotBottom);
            ctx.closePath();
            ctx.fillStyle = grad;
            ctx.fill();
            ctx.restore();

            // Crisp antialiased foreground curve stroke
            ctx.save();
            ctx.beginPath();
            traceCurve(ctx);
            ctx.strokeStyle = "rgba(" + r + "," + gr + "," + b + ",0.96)";
            ctx.lineWidth = graph.lineWidth;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.stroke();
            ctx.restore();

            // Live head dot at newest sample
            if (graph.showEndpointDot) {
                const head = pts[pts.length - 1];
                ctx.save();
                ctx.beginPath();
                ctx.arc(head.x, head.y, 4.2, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(" + r + "," + gr + "," + b + ",0.22)";
                ctx.fill();

                ctx.beginPath();
                ctx.arc(head.x, head.y, 2.2, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(" + r + "," + gr + "," + b + ",1.0)";
                ctx.fill();
                ctx.restore();
            }
        }
    }
}
