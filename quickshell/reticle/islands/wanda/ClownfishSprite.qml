import QtQuick

Item {
    id: sprite

    property bool animated: true
    property bool muted: false

    // 8-step idling phase: 4-frame tail wag & vertical bob + gentle periodic bubble drift
    property int phase: 0

    implicitWidth: 24
    implicitHeight: 24

    Timer {
        id: animTimer
        interval: 180
        repeat: true
        running: sprite.visible && sprite.animated
        onTriggered: {
            sprite.phase = (sprite.phase + 1) % 8;
            fishCanvas.requestPaint();
        }
    }

    Component.onDestruction: {
        animTimer.stop();
    }

    onVisibleChanged: {
        if (visible) {
            fishCanvas.requestPaint();
        }
    }

    onMutedChanged: fishCanvas.requestPaint()

    Canvas {
        id: fishCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        onAvailableChanged: if (available) requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0) {
                return;
            }

            ctx.clearRect(0, 0, w, h);
            ctx.save();

            // Generous inset padding inside a 48x48 virtual coordinate system so strokes/bubbles never clip
            const scale = Math.min(w, h) / 48.0;
            const ox = (w - 48.0 * scale) * 0.5;
            const oy = (h - 48.0 * scale) * 0.5;
            ctx.translate(ox, oy);
            ctx.scale(scale, scale);

            const f = sprite.phase % 4;
            // Gentle vertical bob (~1.2–1.5 virtual units) & 4-frame fanning tail swing
            const bobOffsets = [0.0, -1.35, 0.0, 1.35];
            const tailSwings = [-2.2, 0.0, 2.2, 0.0];
            const finSwings = [-0.14, 0.0, 0.16, 0.0];

            const bobY = sprite.animated ? bobOffsets[f] : 0.0;
            const tailDy = sprite.animated ? tailSwings[f] : 0.0;
            const pecRot = sprite.animated ? finSwings[f] : 0.0;

            const orangeMain = sprite.muted ? "#9E6444" : "#FF6B1A";
            const orangeHighlight = sprite.muted ? "#B37756" : "#FF8538";
            const orangeDeep = sprite.muted ? "#7D4C32" : "#DC4D08";
            const stripeWhite = sprite.muted ? "#D1D1D6" : "#FFFFFF";
            const inkTrim = "#1A1A1E";

            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            ctx.save();
            ctx.translate(0, bobY);

            // 1. Fanning caudal (tail) fin on the left
            ctx.beginPath();
            ctx.moveTo(15.0, 25.0);
            ctx.quadraticCurveTo(9.5, 19.0 + tailDy * 0.85, 6.2, 16.5 + tailDy);
            ctx.quadraticCurveTo(5.0, 25.0 + tailDy * 0.45, 6.4, 33.4 + tailDy);
            ctx.quadraticCurveTo(9.8, 30.8 + tailDy * 0.85, 15.0, 25.0);
            ctx.closePath();
            ctx.fillStyle = orangeMain;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.6;
            ctx.stroke();

            // Subtle tail-tip highlight
            ctx.beginPath();
            ctx.moveTo(7.4, 18.4 + tailDy * 0.9);
            ctx.quadraticCurveTo(6.6, 25.0 + tailDy * 0.45, 7.6, 31.4 + tailDy * 0.9);
            ctx.strokeStyle = orangeHighlight;
            ctx.lineWidth = 1.1;
            ctx.stroke();

            // 2. Rounded two-lobe dorsal fin on top
            ctx.beginPath();
            ctx.moveTo(18.0, 17.5);
            ctx.bezierCurveTo(19.5, 11.2, 24.5, 11.2, 26.2, 15.6);
            ctx.bezierCurveTo(28.2, 11.8, 33.4, 12.6, 34.4, 17.6);
            ctx.closePath();
            ctx.fillStyle = orangeMain;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.6;
            ctx.stroke();

            // 3. Lower ventral / anal fin
            ctx.beginPath();
            ctx.moveTo(19.2, 32.0);
            ctx.bezierCurveTo(19.6, 37.2, 24.8, 37.8, 26.8, 33.0);
            ctx.closePath();
            ctx.fillStyle = orangeDeep;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.5;
            ctx.stroke();

            // Helper path for plump clownfish body silhouette (facing right)
            function traceBodyPath() {
                ctx.beginPath();
                ctx.moveTo(13.2, 25.0);
                ctx.bezierCurveTo(14.5, 16.0, 24.0, 13.8, 32.6, 15.6);
                ctx.bezierCurveTo(38.8, 16.9, 41.8, 20.8, 41.8, 25.0);
                ctx.bezierCurveTo(41.8, 29.2, 38.4, 33.2, 32.0, 34.2);
                ctx.bezierCurveTo(23.6, 35.5, 14.5, 33.6, 13.2, 25.0);
                ctx.closePath();
            }

            // 4. Body base fill + cel shading + classic 3 vertical white clownfish stripes (clipped inside body)
            ctx.save();
            traceBodyPath();
            ctx.clip();

            // Bright clownfish orange base
            ctx.fillStyle = orangeMain;
            ctx.fillRect(10, 12, 34, 26);

            // Soft upper back highlight
            ctx.fillStyle = orangeHighlight;
            ctx.beginPath();
            ctx.ellipse(27.5, 18.2, 11.5, 4.2, -0.05, 0, Math.PI * 2);
            ctx.fill();

            // Warm deeper lower belly contour
            ctx.fillStyle = orangeDeep;
            ctx.beginPath();
            ctx.ellipse(27.0, 33.4, 13.0, 3.6, 0, 0, Math.PI * 2);
            ctx.fill();

            // Stripe 1: Head white band behind eye with crisp dark ink trim
            ctx.beginPath();
            ctx.moveTo(31.4, 13.5);
            ctx.quadraticCurveTo(33.4, 25.0, 31.4, 36.5);
            ctx.lineTo(35.0, 36.5);
            ctx.quadraticCurveTo(36.8, 25.0, 35.0, 13.5);
            ctx.closePath();
            ctx.fillStyle = stripeWhite;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.45;
            ctx.stroke();

            // Stripe 2: Bold mid-body saddle white stripe
            ctx.beginPath();
            ctx.moveTo(22.2, 13.2);
            ctx.quadraticCurveTo(24.6, 24.8, 22.0, 36.8);
            ctx.lineTo(26.6, 36.8);
            ctx.quadraticCurveTo(28.8, 24.8, 26.4, 13.2);
            ctx.closePath();
            ctx.fillStyle = stripeWhite;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.45;
            ctx.stroke();

            // Stripe 3: Tail peduncle white band
            ctx.beginPath();
            ctx.moveTo(14.8, 17.5);
            ctx.quadraticCurveTo(16.2, 25.0, 14.8, 32.5);
            ctx.lineTo(17.7, 32.5);
            ctx.quadraticCurveTo(19.0, 25.0, 17.7, 17.5);
            ctx.closePath();
            ctx.fillStyle = stripeWhite;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.35;
            ctx.stroke();

            ctx.restore();

            // 5. Crisp dark ink body outline
            traceBodyPath();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.7;
            ctx.stroke();

            // 6. Paddling rounded pectoral fin
            ctx.save();
            ctx.translate(29.0, 28.0);
            ctx.rotate(pecRot);
            ctx.beginPath();
            ctx.moveTo(0.0, 0.0);
            ctx.bezierCurveTo(-4.8, 1.4, -5.6, 6.2, -1.6, 6.6);
            ctx.bezierCurveTo(1.6, 6.9, 2.8, 2.6, 0.0, 0.0);
            ctx.closePath();
            ctx.fillStyle = orangeHighlight;
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.45;
            ctx.stroke();
            ctx.restore();

            // 7. Bright expressive eye
            ctx.beginPath();
            ctx.arc(36.8, 22.4, 2.85, 0, Math.PI * 2);
            ctx.fillStyle = "#FFFFFF";
            ctx.fill();
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.25;
            ctx.stroke();

            ctx.beginPath();
            ctx.arc(37.45, 22.35, 1.55, 0, Math.PI * 2);
            ctx.fillStyle = "#111114";
            ctx.fill();

            // Glossy eye specular dot
            ctx.beginPath();
            ctx.arc(36.85, 21.65, 0.65, 0, Math.PI * 2);
            ctx.fillStyle = "#FFFFFF";
            ctx.fill();

            // 8. Cute Wanda smile
            ctx.beginPath();
            ctx.moveTo(41.2, 26.8);
            ctx.quadraticCurveTo(39.4, 28.1, 38.0, 27.3);
            ctx.strokeStyle = inkTrim;
            ctx.lineWidth = 1.35;
            ctx.stroke();

            ctx.restore();

            // 9. Occasional translucent cyan-white bubble drifting up from mouth (phases 2..6)
            if (sprite.animated && !sprite.muted && sprite.phase >= 2 && sprite.phase <= 6) {
                const step = sprite.phase - 2; // 0..4
                const bx = 43.2 + (step % 2 === 0 ? -0.35 : 0.45);
                const by = 21.8 - step * 3.6;
                const br = 1.35 + step * 0.22;
                const alpha = step === 4 ? 0.35 : (step === 0 ? 0.62 : 0.78);

                ctx.beginPath();
                ctx.arc(bx, by, br, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(186, 230, 253, " + (alpha * 0.48).toFixed(2) + ")";
                ctx.fill();
                ctx.strokeStyle = "rgba(186, 230, 253, " + alpha.toFixed(2) + ")";
                ctx.lineWidth = 1.05;
                ctx.stroke();

                // Tiny bubble glint
                ctx.beginPath();
                ctx.arc(bx - br * 0.32, by - br * 0.32, Math.max(0.35, br * 0.24), 0, Math.PI * 2);
                ctx.fillStyle = "rgba(255, 255, 255, " + alpha.toFixed(2) + ")";
                ctx.fill();
            }

            ctx.restore();
        }
    }
}
