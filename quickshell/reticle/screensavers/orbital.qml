import QtQuick
import "../core"

// Built-in Reticle Screensaver: Orbital HUD Clock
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
        id: orbitalCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property real phase: 0.0

        FrameAnimation {
            running: root.running && root.visible
            onTriggered: {
                orbitalCanvas.phase += Math.min(0.05, frameTime);
                orbitalCanvas.requestPaint();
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
            const sc = root.isPreview ? 1.0 : Math.max(1.4, Math.min(3.2, Math.min(w, h) / 360.0));

            // Pure OLED black base
            ctx.fillStyle = "#000000";
            ctx.fillRect(0, 0, w, h);

            const cx = w * 0.5;
            const cy = h * 0.5;

            // Central core ring
            const coreR = root.isPreview ? 22 : Math.round(Math.min(w, h) * 0.115);
            ctx.strokeStyle = "rgba(255,255,255,0.20)";
            ctx.lineWidth = 1.2 * sc;
            ctx.beginPath();
            ctx.arc(cx, cy, coreR, 0, Math.PI * 2);
            ctx.stroke();

            ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.10)";
            ctx.beginPath();
            ctx.arc(cx, cy, coreR - 2 * sc, 0, Math.PI * 2);
            ctx.fill();

            // Three inclined elliptical orbits with smooth satellite nodes
            const orbits = [
                { rx: w * 0.34, ry: h * 0.18, tilt: -0.26, speed: 0.72, phase0: 0.4 },
                { rx: w * 0.27, ry: h * 0.34, tilt: 0.42, speed: -0.54, phase0: 2.2 },
                { rx: w * 0.40, ry: h * 0.28, tilt: 0.14, speed: 0.38, phase0: 4.1 }
            ];

            for (let i = 0; i < orbits.length; ++i) {
                const o = orbits[i];
                ctx.save();
                ctx.translate(cx, cy);
                ctx.rotate(o.tilt);

                ctx.strokeStyle = i === 0
                    ? "rgba(" + r + "," + g + "," + b + ",0.36)"
                    : "rgba(255,255,255,0.13)";
                ctx.lineWidth = 1.0 * sc;
                ctx.beginPath();
                ctx.ellipse(0, 0, o.rx, o.ry, 0, 0, Math.PI * 2);
                ctx.stroke();

                const a = t * o.speed + o.phase0;
                const nx = Math.cos(a) * o.rx;
                const ny = Math.sin(a) * o.ry;

                ctx.fillStyle = "rgba(" + r + "," + g + "," + b + ",0.28)";
                ctx.beginPath();
                ctx.arc(nx, ny, 5.2 * sc, 0, Math.PI * 2);
                ctx.fill();

                ctx.fillStyle = i === 0 ? "#FFFFFF" : "rgba(" + r + "," + g + "," + b + ",0.95)";
                ctx.beginPath();
                ctx.arc(nx, ny, 2.4 * sc, 0, Math.PI * 2);
                ctx.fill();

                ctx.restore();
            }

            // Crisp tabular HUD clock centered in the orbital core
            const clockPx = root.isPreview ? 11 : Math.max(24, Math.round(coreR * 0.46));
            ctx.fillStyle = "rgba(255,255,255,0.92)";
            ctx.font = '600 ' + clockPx + 'px "' + Theme.monoFontFamily + '", monospace';
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(root.formattedTime(), cx, cy);
        }
    }

    onAccentColorChanged: orbitalCanvas.requestPaint()
    onIsPreviewChanged: orbitalCanvas.requestPaint()
}
