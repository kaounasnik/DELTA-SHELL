import QtQuick
import "../core"

// Built-in Reticle Screensaver: Pure #000000 OLED Standby (pixel-shifting clock)
// Standard Contract: running, accentColor, isPreview
Item {
    id: root

    property bool running: false
    property color accentColor: Theme.accent
    property bool isPreview: false

    anchors.fill: parent

    function formattedTime() {
        const d = new Date();
        return Settings.use24HourClock
            ? Qt.formatDateTime(d, "HH:mm")
            : Qt.formatDateTime(d, "h:mm");
    }

    Canvas {
        id: oledCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property real phase: 0.0

        FrameAnimation {
            running: root.running && root.visible
            onTriggered: {
                oledCanvas.phase += Math.min(0.05, frameTime);
                oledCanvas.requestPaint();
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

            // Pure pixel-off OLED black
            ctx.fillStyle = "#000000";
            ctx.fillRect(0, 0, w, h);

            // Gentle Lissajous anti-burn-in drift path
            const driftX = w * 0.5 + Math.sin(t * 0.28) * (w * 0.18);
            const driftY = h * 0.5 + Math.cos(t * 0.21) * (h * 0.16);
            const pulse = 0.28 + 0.14 * Math.sin(t * 1.4);

            const fontPx = root.isPreview ? 16 : Math.max(42, Math.min(96, Math.round(Math.min(w, h) * 0.085)));
            const dotOffset = root.isPreview ? 14 : Math.round(fontPx * 0.72);
            const dotRadius = root.isPreview ? 1.8 : Math.max(3.0, fontPx * 0.06);

            ctx.fillStyle = "rgba(255,255,255," + pulse.toFixed(3) + ")";
            ctx.font = '600 ' + fontPx + 'px "' + Theme.monoFontFamily + '", monospace';
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(root.formattedTime(), driftX, driftY);

            ctx.fillStyle = "rgba(" + r + "," + g + "," + b + "," + (pulse * 0.92).toFixed(3) + ")";
            ctx.beginPath();
            ctx.arc(driftX, driftY + dotOffset, dotRadius, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    onAccentColorChanged: oledCanvas.requestPaint()
    onIsPreviewChanged: oledCanvas.requestPaint()
}
