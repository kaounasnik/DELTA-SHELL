import QtQuick
import "../core"

// Built-in Reticle Screensaver: DedSec Data Rain
// Standard Contract: running, accentColor, isPreview
Item {
    id: root

    property bool running: false
    property color accentColor: Theme.accent
    property bool isPreview: false

    anchors.fill: parent

    Canvas {
        id: rainCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property real phase: 0.0

        FrameAnimation {
            running: root.running && root.visible
            onTriggered: {
                rainCanvas.phase += Math.min(0.05, frameTime);
                rainCanvas.requestPaint();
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

            // Pure OLED black base
            ctx.fillStyle = "#000000";
            ctx.fillRect(0, 0, w, h);

            const cols = root.isPreview ? 20 : Math.max(32, Math.min(80, Math.round(w / 28)));
            const colW = w / cols;
            const fontPx = root.isPreview ? 9 : Math.max(13, Math.min(20, Math.round(h / 56)));
            const rowStep = root.isPreview ? 11 : Math.round(fontPx * 1.35);
            const trailLen = root.isPreview ? 6 : 12;
            const speedScale = root.isPreview ? 1.0 : Math.max(1.5, h / 220.0);
            const glyphs = "0123456789ABCDEF";

            ctx.font = '600 ' + fontPx + 'px "' + Theme.monoFontFamily + '", monospace';
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";

            for (let c = 0; c < cols; ++c) {
                const speed = (22 + ((c * 19) % 28)) * speedScale;
                const offset = ((c * 53) % Math.max(140, Math.round(h)));
                const span = h + trailLen * rowStep + 20;
                const headY = ((t * speed + offset) % span) - rowStep;
                for (let j = 0; j < trailLen; ++j) {
                    const gy = headY - j * rowStep;
                    if (gy < -rowStep || gy > h + rowStep) continue;
                    const chIdx = (Math.floor(t * 6) + c * 7 + j * 3) % glyphs.length;
                    if (j === 0) {
                        ctx.fillStyle = "rgba(255,255,255,0.92)";
                    } else {
                        const alpha = Math.max(0.06, (1.0 - j / trailLen) * 0.68);
                        ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + alpha.toFixed(3) + ")";
                    }
                    ctx.fillText(glyphs.charAt(chIdx), (c + 0.5) * colW, gy);
                }
            }
        }
    }

    onAccentColorChanged: rainCanvas.requestPaint()
    onIsPreviewChanged: rainCanvas.requestPaint()
}
