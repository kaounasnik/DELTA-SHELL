import QtQuick
import "../../core"

Item {
    id: sprite

    // Strictly 2 crisp states: true = Full (undrunk), false = Empty (drunk)
    property bool isFull: true
    property bool interactive: false
    property bool compact: false

    signal clicked()

    property real popScale: 1.0
    property bool _prevFull: isFull

    implicitWidth: 26
    implicitHeight: 33

    scale: popScale * (interactive && hoverArea.pressed ? 0.90 : (interactive && hoverArea.containsMouse ? 1.07 : 1.0))
    transformOrigin: Item.Center

    Behavior on scale {
        NumberAnimation {
            duration: Theme.scaledDuration(120)
            easing.type: Easing.OutCubic
        }
    }

    onIsFullChanged: {
        if (_prevFull && !isFull) {
            drinkPopAnim.restart();
        }
        _prevFull = isFull;
        if (visible && glassCanvas) {
            glassCanvas.requestPaint();
        }
    }

    onVisibleChanged: {
        if (visible && glassCanvas) {
            glassCanvas.requestPaint();
        }
    }
    onWidthChanged: if (visible && glassCanvas) glassCanvas.requestPaint()
    onHeightChanged: if (visible && glassCanvas) glassCanvas.requestPaint()

    Component.onCompleted: {
        _prevFull = isFull;
        const s = sprite;
        const c = glassCanvas;
        Qt.callLater(() => {
            if (s && s.visible && c) {
                c.requestPaint();
            }
        });
    }

    // Subtle tactile pop/bounce (1.0 -> 0.88 -> 1.04 -> 1.0, 180ms) on Full -> Empty
    SequentialAnimation {
        id: drinkPopAnim
        NumberAnimation {
            target: sprite
            property: "popScale"
            to: 0.88
            duration: Theme.scaledDuration(60)
            easing.type: Easing.OutQuad
        }
        NumberAnimation {
            target: sprite
            property: "popScale"
            to: 1.04
            duration: Theme.scaledDuration(65)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: sprite
            property: "popScale"
            to: 1.0
            duration: Theme.scaledDuration(55)
            easing.type: Easing.OutCubic
        }
    }

    Canvas {
        id: glassCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        onAvailableChanged: {
            if (available) {
                requestPaint();
            }
        }

        function traceEllipse(ctx, cx, cy, rx, ry, startAngle, endAngle, ccw) {
            if (rx <= 0.1 || ry <= 0.1) {
                return;
            }
            ctx.save();
            ctx.translate(cx, cy);
            ctx.scale(rx, ry);
            ctx.arc(0, 0, 1.0, startAngle, endAngle, ccw === true);
            ctx.restore();
        }

        function traceTumblerBody(ctx, cx, topHalfW, botHalfW, topY, botY, cornerR, baseCurve) {
            const topL = cx - topHalfW;
            const topR = cx + topHalfW;
            const botL = cx - botHalfW;
            const botR = cx + botHalfW;
            const cY = botY - cornerR;

            ctx.beginPath();
            ctx.moveTo(topL, topY);
            ctx.lineTo(botL, cY);
            ctx.quadraticCurveTo(botL, botY, botL + cornerR, botY + baseCurve * 0.25);
            ctx.quadraticCurveTo(cx, botY + baseCurve, botR - cornerR, botY + baseCurve * 0.25);
            ctx.quadraticCurveTo(botR, botY, botR, cY);
            ctx.lineTo(topR, topY);
            ctx.closePath();
        }

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 2 || h <= 2) {
                return;
            }

            ctx.clearRect(0, 0, w, h);
            ctx.lineJoin = "round";
            ctx.lineCap = "round";

            const full = sprite.isFull;
            const hovered = sprite.interactive && hoverArea.containsMouse;
            const isTiny = sprite.compact || h <= 22;
            const isHero = h >= 54;

            const lineW = isTiny ? 1.25 : (isHero ? 2.1 : 1.55);
            // Generous stroke inset so outlines never clip or look jagged on #000000
            const inset = lineW + 1.5;

            const availW = Math.max(5.0, w - inset * 2.0);
            const availH = Math.max(6.0, h - inset * 2.0);
            const targetAspect = 0.78;
            const tumblerH = Math.min(availH, availW / targetAspect);
            const tumblerW = tumblerH * targetAspect;

            const cx = w * 0.5;
            const topHalfW = tumblerW * 0.5;
            const botHalfW = topHalfW * 0.78;
            const rimRy = Math.max(1.2, topHalfW * 0.23);
            const baseCurve = Math.max(0.8, botHalfW * 0.16);

            const topY = (h - tumblerH) * 0.5 + rimRy;
            const botY = (h + tumblerH) * 0.5 - baseCurve;
            const bodyH = Math.max(5.0, botY - topY);
            const cornerR = Math.max(1.8, botHalfW * 0.36);

            const wallPad = Math.max(1.0, lineW * 0.85);
            const baseThick = Math.max(1.8, bodyH * 0.14);
            const innerBotY = botY - baseThick;

            function lerpHalfW(y) {
                const t = Math.max(0.0, Math.min(1.0, (y - topY) / bodyH));
                return topHalfW + (botHalfW - topHalfW) * t;
            }

            // -----------------------------------------------------------------
            // 1. CUTE TRANSLUCENT TUMBLER SHELL & THICK CURVED GLASS BASE
            // -----------------------------------------------------------------
            traceTumblerBody(ctx, cx, topHalfW, botHalfW, topY, botY, cornerR, baseCurve);
            ctx.fillStyle = full
                ? "rgba(216, 243, 255, 0.13)"
                : (hovered ? "rgba(186, 230, 253, 0.13)" : "rgba(186, 230, 253, 0.07)");
            ctx.fill();

            // Back half of elliptical top rim (soft depth)
            ctx.strokeStyle = full
                ? "rgba(216, 243, 255, 0.52)"
                : "rgba(186, 230, 253, 0.30)";
            ctx.lineWidth = Math.max(0.85, lineW * 0.72);
            ctx.beginPath();
            traceEllipse(ctx, cx, topY, topHalfW, rimRy, Math.PI, Math.PI * 2, false);
            ctx.stroke();

            // Thick cute curved glass base cushion
            ctx.save();
            traceTumblerBody(ctx, cx, topHalfW, botHalfW, topY, botY, cornerR, baseCurve);
            ctx.clip();
            ctx.fillStyle = full
                ? "rgba(216, 243, 255, 0.28)"
                : "rgba(186, 230, 253, 0.15)";
            ctx.fillRect(cx - topHalfW - 2, innerBotY, topHalfW * 2 + 4, baseThick + baseCurve + 4);
            ctx.restore();

            // -----------------------------------------------------------------
            // 2A. FULL STATE (isFull === true): ~82% CEL-SHADED COMIC WATER
            // -----------------------------------------------------------------
            if (full) {
                const waterTopY = topY + (innerBotY - topY) * 0.18;
                const innerTopHw = Math.max(2.0, topHalfW - wallPad);
                const innerBotHw = Math.max(1.8, botHalfW - wallPad);
                const innerCornerR = Math.max(1.2, cornerR * 0.72);

                ctx.save();
                // Clip water strictly inside inner glass walls above thick base
                traceTumblerBody(ctx, cx, innerTopHw, innerBotHw, topY, innerBotY, innerCornerR, baseCurve * 0.75);
                ctx.clip();

                // Main vibrant comic water body (#38BDF8)
                ctx.fillStyle = "#38BDF8";
                ctx.fillRect(cx - topHalfW - 2, waterTopY, topHalfW * 2 + 4, innerBotY - waterTopY + baseCurve + 4);

                // Soft rounded cel-shadow crescent on right side (#0284C7)
                const waterHwAtTop = Math.max(2.0, lerpHalfW(waterTopY) - wallPad);
                ctx.fillStyle = "#0284C7";
                ctx.beginPath();
                ctx.moveTo(cx + waterHwAtTop * 0.24, waterTopY - 2);
                ctx.quadraticCurveTo(
                    cx + waterHwAtTop * 0.56,
                    (waterTopY + innerBotY) * 0.54,
                    cx + innerBotHw * 0.08,
                    innerBotY + baseCurve + 2
                );
                ctx.lineTo(cx + topHalfW + 3, innerBotY + baseCurve + 2);
                ctx.lineTo(cx + topHalfW + 3, waterTopY - 2);
                ctx.closePath();
                ctx.fill();

                // Subtle deep-navy comic inner ink shadow strictly along right interior wall
                if (!isTiny) {
                    ctx.strokeStyle = "rgba(11, 37, 69, 0.55)";
                    ctx.lineWidth = isHero ? 2.0 : 1.15;
                    ctx.beginPath();
                    ctx.moveTo(cx + waterHwAtTop - 0.8, waterTopY + 2);
                    ctx.lineTo(cx + innerBotHw - 0.8, innerBotY - innerCornerR * 0.5);
                    ctx.stroke();
                }

                // Soft bottom luminous turquoise bounce above weighted base
                ctx.fillStyle = "rgba(186, 230, 253, 0.36)";
                ctx.beginPath();
                traceEllipse(ctx, cx - innerBotHw * 0.06, innerBotY - 0.8, innerBotHw * 0.72, Math.max(0.9, rimRy * 0.52), 0, Math.PI * 2, false);
                ctx.fill();

                // 2–3 cute tiny white circular bubbles floating inside
                const colH = Math.max(3.0, innerBotY - waterTopY);
                const bubbles = isTiny
                    ? [
                        { x: cx - innerBotHw * 0.18, y: waterTopY + colH * 0.58, r: 0.95 },
                        { x: cx + innerBotHw * 0.24, y: waterTopY + colH * 0.38, r: 0.75 }
                    ]
                    : (isHero
                        ? [
                            { x: cx - innerBotHw * 0.20, y: waterTopY + colH * 0.62, r: 2.9 },
                            { x: cx + innerBotHw * 0.14, y: waterTopY + colH * 0.36, r: 2.1 },
                            { x: cx + innerBotHw * 0.34, y: waterTopY + colH * 0.74, r: 1.6 }
                        ]
                        : [
                            { x: cx - innerBotHw * 0.18, y: waterTopY + colH * 0.60, r: 1.45 },
                            { x: cx + innerBotHw * 0.22, y: waterTopY + colH * 0.38, r: 1.05 }
                        ]);

                for (let b = 0; b < bubbles.length; ++b) {
                    const bub = bubbles[b];
                    ctx.fillStyle = isTiny ? "rgba(255, 255, 255, 0.92)" : "rgba(240, 249, 255, 0.90)";
                    ctx.beginPath();
                    ctx.arc(bub.x, bub.y, bub.r, 0, Math.PI * 2);
                    ctx.fill();

                    if (!isTiny) {
                        ctx.strokeStyle = "rgba(3, 105, 161, 0.65)";
                        ctx.lineWidth = isHero ? 1.0 : 0.7;
                        ctx.stroke();
                    }
                }

                // Glossy rounded top meniscus ellipse (#E0F2FE)
                const menRy = Math.max(1.1, waterHwAtTop * 0.23);
                ctx.fillStyle = "#E0F2FE";
                ctx.beginPath();
                traceEllipse(ctx, cx, waterTopY, waterHwAtTop, menRy, 0, Math.PI * 2, false);
                ctx.fill();

                // Subtle deep-navy comic inner ink arc on meniscus front edge
                if (!isTiny) {
                    ctx.strokeStyle = "rgba(3, 105, 161, 0.72)";
                    ctx.lineWidth = isHero ? 1.3 : 0.85;
                    ctx.beginPath();
                    traceEllipse(ctx, cx, waterTopY, waterHwAtTop, menRy, 0.05 * Math.PI, 0.95 * Math.PI, false);
                    ctx.stroke();
                }

                ctx.restore();
            } else {
                // -------------------------------------------------------------
                // 2B. EMPTY STATE (isFull === false): CUTE BOTTOM DROPLET GLEAM
                // -------------------------------------------------------------
                const innerBotHw = Math.max(1.8, botHalfW - wallPad);
                const puddleRy = Math.max(0.8, innerBotHw * 0.19);
                ctx.fillStyle = "rgba(186, 230, 253, 0.38)";
                ctx.beginPath();
                traceEllipse(ctx, cx, innerBotY - puddleRy * 0.35, innerBotHw * 0.64, puddleRy, 0, Math.PI * 2, false);
                ctx.fill();

                // Cute tiny white droplet catchlight sitting at inner bottom
                ctx.fillStyle = "rgba(255, 255, 255, 0.68)";
                ctx.beginPath();
                ctx.arc(
                    cx - innerBotHw * 0.24,
                    innerBotY - puddleRy * 0.45,
                    isTiny ? 0.65 : (isHero ? 1.8 : 0.95),
                    0,
                    Math.PI * 2
                );
                ctx.fill();
            }

            // -----------------------------------------------------------------
            // 3. BOLD CURVED GLOSSY WHITE COMICBOOK REFLECTION STREAK
            // -----------------------------------------------------------------
            const sheenStartY = topY + bodyH * 0.20;
            const sheenEndY = innerBotY - bodyH * 0.16;
            const sheenMidY = (sheenStartY + sheenEndY) * 0.5;
            const sheenInset = Math.max(1.8, topHalfW * 0.25);

            ctx.strokeStyle = full
                ? "rgba(255, 255, 255, 0.82)"
                : "rgba(255, 255, 255, 0.28)";
            ctx.lineWidth = isTiny ? 1.1 : (isHero ? 3.2 : 1.75);
            ctx.beginPath();
            ctx.moveTo(cx - lerpHalfW(sheenStartY) + sheenInset, sheenStartY);
            ctx.quadraticCurveTo(
                cx - lerpHalfW(sheenMidY) + sheenInset * 0.86,
                sheenMidY,
                cx - lerpHalfW(sheenEndY) + sheenInset * 0.95,
                sheenEndY
            );
            ctx.stroke();

            // Cute glossy comic dot right beneath the streak on Full medium/hero glasses
            if (full && !isTiny) {
                const dotY = innerBotY - bodyH * 0.05;
                ctx.fillStyle = "rgba(255, 255, 255, 0.82)";
                ctx.beginPath();
                ctx.arc(
                    cx - lerpHalfW(dotY) + sheenInset * 0.96,
                    dotY,
                    isHero ? 1.8 : 0.95,
                    0,
                    Math.PI * 2
                );
                ctx.fill();
            }

            // -----------------------------------------------------------------
            // 4. DARK-BACKGROUND-SAFE SOFT ICE-WHITE OUTER CONTOUR + INNER INK
            // -----------------------------------------------------------------
            // Subtle inner comic-ink rim underline on medium/hero Full glass
            if (full && !isTiny) {
                ctx.strokeStyle = "rgba(11, 37, 69, 0.50)";
                ctx.lineWidth = isHero ? 1.4 : 0.9;
                ctx.beginPath();
                traceEllipse(ctx, cx, topY + 0.8, topHalfW - 0.6, rimRy, 0.08 * Math.PI, 0.92 * Math.PI, false);
                ctx.stroke();
            }

            // Soft ice-white (#D8F3FF) when Full, muted pale-sky when Empty
            const outlineColor = full
                ? "#D8F3FF"
                : (hovered ? "rgba(186, 230, 253, 0.64)" : "rgba(186, 230, 253, 0.42)");

            ctx.strokeStyle = outlineColor;
            ctx.lineWidth = lineW;

            // Rounded tumbler side & bottom silhouette (open at top so rim draws cleanly)
            const topL = cx - topHalfW;
            const topR = cx + topHalfW;
            const botL = cx - botHalfW;
            const botR = cx + botHalfW;
            const cY = botY - cornerR;

            ctx.beginPath();
            ctx.moveTo(topL, topY);
            ctx.lineTo(botL, cY);
            ctx.quadraticCurveTo(botL, botY, botL + cornerR, botY + baseCurve * 0.25);
            ctx.quadraticCurveTo(cx, botY + baseCurve, botR - cornerR, botY + baseCurve * 0.25);
            ctx.quadraticCurveTo(botR, botY, botR, cY);
            ctx.lineTo(topR, topY);
            ctx.stroke();

            // Smooth elliptical top rim
            ctx.beginPath();
            traceEllipse(ctx, cx, topY, topHalfW, rimRy, 0, Math.PI * 2, false);
            ctx.stroke();
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        enabled: sprite.interactive
        hoverEnabled: sprite.interactive
        cursorShape: sprite.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

        onContainsMouseChanged: glassCanvas.requestPaint()
        onClicked: sprite.clicked()
    }
}
