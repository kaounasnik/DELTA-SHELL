import QtQuick

Item {
    id: tomato

    implicitWidth: 24
    implicitHeight: 24

    onVisibleChanged: {
        if (visible) {
            tomatoCanvas.requestPaint();
        }
    }
    onWidthChanged: tomatoCanvas.requestPaint()
    onHeightChanged: tomatoCanvas.requestPaint()

    Component.onCompleted: {
        Qt.callLater(() => tomatoCanvas.requestPaint());
    }

    Canvas {
        id: tomatoCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true
        smooth: true

        onAvailableChanged: {
            if (available) {
                requestPaint();
            }
        }

        function traceTomatoBody(ctx, cx, rx, bodyTop, bodyBot, s) {
            const bodyH = bodyBot - bodyTop;
            const dimpleY = bodyTop + s * 0.055;
            const eqY = bodyTop + bodyH * 0.43;

            ctx.beginPath();
            ctx.moveTo(cx, dimpleY);
            // Right plump shoulder
            ctx.bezierCurveTo(
                cx + rx * 0.34, bodyTop - s * 0.045,
                cx + rx * 1.03, bodyTop + bodyH * 0.05,
                cx + rx, eqY
            );
            // Right lower cheek to rounded base
            ctx.bezierCurveTo(
                cx + rx * 0.98, bodyTop + bodyH * 0.85,
                cx + rx * 0.48, bodyBot + s * 0.01,
                cx, bodyBot
            );
            // Left lower cheek
            ctx.bezierCurveTo(
                cx - rx * 0.48, bodyBot + s * 0.01,
                cx - rx * 0.98, bodyTop + bodyH * 0.85,
                cx - rx, eqY
            );
            // Left plump shoulder back to top dimple
            ctx.bezierCurveTo(
                cx - rx * 1.03, bodyTop + bodyH * 0.05,
                cx - rx * 0.34, bodyTop - s * 0.045,
                cx, dimpleY
            );
            ctx.closePath();
        }

        function drawPointedLeaf(ctx, ox, oy, tipX, tipY, ctrlSpread, fillStyle) {
            const dx = tipX - ox;
            const dy = tipY - oy;
            const len = Math.sqrt(dx * dx + dy * dy);
            if (len < 0.5) {
                return;
            }
            const nx = -dy / len;
            const ny = dx / len;
            const midX = ox + dx * 0.46;
            const midY = oy + dy * 0.46;

            ctx.fillStyle = fillStyle;
            ctx.beginPath();
            ctx.moveTo(ox, oy);
            ctx.quadraticCurveTo(midX + nx * ctrlSpread, midY + ny * ctrlSpread, tipX, tipY);
            ctx.quadraticCurveTo(midX - nx * ctrlSpread, midY - ny * ctrlSpread, ox, oy);
            ctx.closePath();
            ctx.fill();
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 4 || h <= 4) {
                return;
            }

            ctx.clearRect(0, 0, w, h);
            ctx.lineJoin = "round";
            ctx.lineCap = "round";

            // Generous 1.5px inset padding so strokes/leaves/stem never clip at 18px..48px
            const inset = 1.5;
            const availW = Math.max(4.0, w - inset * 2.0);
            const availH = Math.max(4.0, h - inset * 2.0);
            const s = Math.min(availW, availH);

            const cx = w * 0.5;
            const cy = h * 0.5;
            const rx = s * 0.475;
            const bodyTop = cy - s * 0.255;
            const bodyBot = cy + s * 0.475;
            const bodyH = bodyBot - bodyTop;
            const calyxY = bodyTop + s * 0.072;

            // -----------------------------------------------------------------
            // 1. PLUMP TOMATO BODY WITH WARM RADIAL GRADIENT
            // -----------------------------------------------------------------
            traceTomatoBody(ctx, cx, rx, bodyTop, bodyBot, s);
            const grad = ctx.createRadialGradient(
                cx - rx * 0.30,
                bodyTop + bodyH * 0.30,
                s * 0.04,
                cx + rx * 0.14,
                bodyTop + bodyH * 0.56,
                s * 0.72
            );
            grad.addColorStop(0.0, "#FF564B");
            grad.addColorStop(0.36, "#F0342A");
            grad.addColorStop(0.78, "#DA261D");
            grad.addColorStop(1.0, "#C61F18");
            ctx.fillStyle = grad;
            ctx.fill();

            // Subtle warm shadow under calyx so leaves sit naturally in the dimple
            ctx.save();
            traceTomatoBody(ctx, cx, rx, bodyTop, bodyBot, s);
            ctx.clip();

            ctx.fillStyle = "rgba(130, 14, 10, 0.26)";
            ctx.beginPath();
            ctx.save();
            ctx.translate(cx, calyxY + s * 0.035);
            ctx.scale(rx * 0.48, s * 0.095);
            ctx.arc(0, 0, 1.0, 0, Math.PI * 2, false);
            ctx.restore();
            ctx.fill();

            // -----------------------------------------------------------------
            // 2. SOFT GLOSSY HIGHLIGHT SHEEN ON UPPER-LEFT SHOULDER
            // -----------------------------------------------------------------
            ctx.save();
            ctx.translate(cx - rx * 0.42, bodyTop + bodyH * 0.31);
            ctx.rotate(-0.56);
            ctx.fillStyle = "rgba(255, 255, 255, 0.28)";
            ctx.beginPath();
            ctx.scale(rx * 0.24, bodyH * 0.14);
            ctx.arc(0, 0, 1.0, 0, Math.PI * 2, false);
            ctx.fill();
            ctx.restore();

            // Tiny secondary specular catchlight below primary sheen (on medium/large icons)
            if (s >= 19) {
                ctx.fillStyle = "rgba(255, 255, 255, 0.20)";
                ctx.beginPath();
                ctx.arc(
                    cx - rx * 0.56,
                    bodyTop + bodyH * 0.49,
                    Math.max(0.75, s * 0.038),
                    0,
                    Math.PI * 2
                );
                ctx.fill();
            }

            ctx.restore();

            // -----------------------------------------------------------------
            // 3. CRISP LEAFY GREEN CALYX / CROWN (5 POINTED LEAVES)
            // -----------------------------------------------------------------
            // Back/outer left & right leaves (#4CAF50)
            drawPointedLeaf(
                ctx,
                cx - s * 0.02, calyxY,
                cx - rx * 0.62, calyxY + s * 0.035,
                s * 0.078,
                "#4CAF50"
            );
            drawPointedLeaf(
                ctx,
                cx + s * 0.02, calyxY,
                cx + rx * 0.62, calyxY + s * 0.035,
                s * 0.078,
                "#4CAF50"
            );

            // Upper-left & upper-right lifted crown leaves (#5BC236)
            drawPointedLeaf(
                ctx,
                cx - s * 0.01, calyxY,
                cx - rx * 0.42, calyxY - s * 0.145,
                s * 0.072,
                "#5BC236"
            );
            drawPointedLeaf(
                ctx,
                cx + s * 0.01, calyxY,
                cx + rx * 0.42, calyxY - s * 0.145,
                s * 0.072,
                "#5BC236"
            );

            // Center-front leaf draping cleanly over the top dimple (#62CC3B)
            drawPointedLeaf(
                ctx,
                cx, calyxY - s * 0.01,
                cx, calyxY + s * 0.185,
                s * 0.075,
                "#62CC3B"
            );

            // -----------------------------------------------------------------
            // 4. TINY DARK GREEN CENTER STEM NUB
            // -----------------------------------------------------------------
            ctx.strokeStyle = "#2E7D32";
            ctx.lineWidth = Math.max(1.3, s * 0.088);
            ctx.beginPath();
            ctx.moveTo(cx, calyxY + s * 0.01);
            ctx.quadraticCurveTo(
                cx - s * 0.01, calyxY - s * 0.14,
                cx + s * 0.035, cy - s * 0.455
            );
            ctx.stroke();

            // Subtle crisp stem base knot
            ctx.fillStyle = "#388E3C";
            ctx.beginPath();
            ctx.arc(cx, calyxY, Math.max(0.9, s * 0.055), 0, Math.PI * 2);
            ctx.fill();
        }
    }
}
