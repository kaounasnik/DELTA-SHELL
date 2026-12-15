import QtQuick
import "../core"

// Built-in Reticle Screensaver: Tactical Radar Sweep
// Standard Contract: running, accentColor, isPreview
Item {
    id: root

    property bool running: false
    property color accentColor: Theme.accent
    property bool isPreview: false

    anchors.fill: parent

    Canvas {
        id: radarCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property real phase: 0.0

        FrameAnimation {
            running: root.running && root.visible
            onTriggered: {
                radarCanvas.phase += Math.min(0.05, frameTime);
                radarCanvas.requestPaint();
            }
        }

        onWidthChanged: if (width > 0 && height > 0) requestPaint()
        onHeightChanged: if (width > 0 && height > 0) requestPaint()
        Component.onCompleted: if (width > 0 && height > 0) requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0) return;

            const acc = root.accentColor;
            const r = Math.round(acc.r * 255);
            const g = Math.round(acc.g * 255);
            const b = Math.round(acc.b * 255);
            const t = phase;
            const sc = root.isPreview ? 1.0 : Math.max(1.2, Math.min(2.6, Math.min(w, h) / 420.0));

            // Pure OLED black base
            ctx.fillStyle = "#000000";
            ctx.fillRect(0, 0, w, h);

            const cx = w * 0.5;
            const cy = h * 0.5;
            const maxR = Math.min(w, h) * 0.42;

            // Concentric range rings
            ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.18)";
            ctx.lineWidth = 1.0 * sc;
            for (let i = 1; i <= 3; ++i) {
                ctx.beginPath();
                ctx.arc(cx, cy, maxR * (i / 3.0), 0, Math.PI * 2);
                ctx.stroke();
            }

            // Crosshair axes
            const axisPad = 8 * sc;
            ctx.strokeStyle = "rgba(255,255,255,0.08)";
            ctx.lineWidth = 1.0 * sc;
            ctx.beginPath();
            ctx.moveTo(cx - maxR - axisPad, cy);
            ctx.lineTo(cx + maxR + axisPad, cy);
            ctx.moveTo(cx, cy - maxR - axisPad);
            ctx.lineTo(cx, cy + maxR + axisPad);
            ctx.stroke();

            // Sweeping wedge trail
            const angle = (t * 1.15) % (Math.PI * 2);
            const slices = root.isPreview ? 14 : 24;
            const arcSpan = 0.72;
            for (let s = 0; s < slices; ++s) {
                const a0 = angle - (s + 1) * (arcSpan / slices);
                const a1 = angle - s * (arcSpan / slices);
                const alpha = (1.0 - s / slices) * 0.28;
                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + alpha.toFixed(3) + ")";
                ctx.beginPath();
                ctx.moveTo(cx, cy);
                ctx.arc(cx, cy, maxR, a0, a1);
                ctx.closePath();
                ctx.fill();
            }

            // Leading beam
            ctx.strokeStyle = "rgba(" + r + "," + g + "," + b + ",0.92)";
            ctx.lineWidth = 1.6 * sc;
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.lineTo(cx + Math.cos(angle) * maxR, cy + Math.sin(angle) * maxR);
            ctx.stroke();

            // Subtle target blips synced to sweep angle
            const blips = [
                { a: 0.9, d: 0.62 },
                { a: 2.7, d: 0.44 },
                { a: 4.5, d: 0.78 }
            ];
            for (let k = 0; k < blips.length; ++k) {
                let diff = angle - blips[k].a;
                while (diff < 0) diff += Math.PI * 2;
                const fade = Math.max(0.0, 1.0 - diff / 2.6);
                if (fade > 0.02) {
                    const bx = cx + Math.cos(blips[k].a) * maxR * blips[k].d;
                    const by = cy + Math.sin(blips[k].a) * maxR * blips[k].d;
                    ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + (fade * 0.95).toFixed(3) + ")";
                    ctx.beginPath();
                    ctx.arc(bx, by, 2.3 * sc, 0, Math.PI * 2);
                    ctx.fill();
                }
            }

            // Center reticle dot
            ctx.fillStyle = "rgba(255,255,255,0.85)";
            ctx.beginPath();
            ctx.arc(cx, cy, 2.0 * sc, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    onAccentColorChanged: radarCanvas.requestPaint()
    onIsPreviewChanged: radarCanvas.requestPaint()
}
