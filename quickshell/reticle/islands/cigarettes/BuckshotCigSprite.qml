import QtQuick
import "../../core"

Item {
    id: sprite

    // Reusable Buckshot Roulette sprite modes: "cig" (burning cigarette) | "pack" (open flip-top pack)
    property string mode: "cig"
    property bool lit: true
    property bool animateSmoke: true
    property bool compact: false
    property real tiltAngle: 0.0

    // Pack depletion state (for mode === "pack")
    property int totalSlots: 10
    property int remainingCount: 6

    property real animPhase: 0.0

    implicitWidth: mode === "pack" ? 46 : 64
    implicitHeight: mode === "pack" ? 64 : 32

    onModeChanged: spriteCanvas.requestPaint()
    onLitChanged: spriteCanvas.requestPaint()
    onTotalSlotsChanged: spriteCanvas.requestPaint()
    onRemainingCountChanged: spriteCanvas.requestPaint()
    onTiltAngleChanged: spriteCanvas.requestPaint()
    onAnimPhaseChanged: spriteCanvas.requestPaint()
    onVisibleChanged: if (visible) spriteCanvas.requestPaint()
    onWidthChanged: spriteCanvas.requestPaint()
    onHeightChanged: spriteCanvas.requestPaint()

    Timer {
        id: smokeTimer
        interval: sprite.compact ? 150 : 52
        repeat: true
        running: sprite.visible && sprite.mode === "cig" && sprite.lit && sprite.animateSmoke
        onTriggered: {
            sprite.animPhase = (sprite.animPhase + (sprite.compact ? 0.24 : 0.11)) % (Math.PI * 200);
        }
    }

    Canvas {
        id: spriteCanvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 1 || h <= 1) {
                return;
            }
            ctx.clearRect(0, 0, w, h);
            ctx.lineJoin = "round";
            ctx.lineCap = "round";

            if (sprite.mode === "pack") {
                drawPack(ctx, w, h);
            } else {
                drawCigarette(ctx, w, h);
            }
        }

        function drawCigarette(ctx, w, h) {
            const pulse = 0.5 + 0.5 * Math.sin(sprite.animPhase * 1.45);
            const isSmall = sprite.compact || Math.min(w, h) <= 30;
            const rad = sprite.tiltAngle * Math.PI / 180.0;

            const cigLen = isSmall ? Math.min(w, h) * 0.72 : w * 0.80;
            const cigThick = isSmall ? Math.max(4.4, Math.min(w, h) * 0.18) : Math.max(6.5, h * 0.24);
            const halfLen = cigLen * 0.5;
            const halfT = cigThick * 0.5;

            const cx = w * 0.5;
            const cy = isSmall ? h * 0.60 : h * 0.68;

            // Compute ember world tip position so smoke wisps always curl straight upward
            const tipLocalX = halfLen - (isSmall ? 0.5 : 1.0);
            const tipWorldX = cx + Math.cos(rad) * tipLocalX;
            const tipWorldY = cy + Math.sin(rad) * tipLocalX;

            // 1. Slow curling translucent smoke wisps rising above the ember
            if (sprite.lit) {
                const wispCount = isSmall ? 2 : 3;
                for (let s = 0; s < wispCount; ++s) {
                    const phase = sprite.animPhase * (0.72 + s * 0.18) + s * 2.15;
                    const rise = isSmall ? (h * 0.38) : (h * 0.58);
                    const sway1 = Math.sin(phase) * (isSmall ? 2.6 : 5.2);
                    const sway2 = Math.cos(phase * 0.8 + 1.1) * (isSmall ? 3.2 : 6.4);
                    const startX = tipWorldX + (s - 1) * (isSmall ? 0.7 : 1.5);
                    const startY = tipWorldY - halfT * 0.7;

                    ctx.strokeStyle = s === 0
                        ? "rgba(230, 222, 200, 0.26)"
                        : (s === 1 ? "rgba(230, 222, 200, 0.17)" : "rgba(230, 222, 200, 0.11)");
                    ctx.lineWidth = isSmall ? (1.3 - s * 0.25) : (2.1 - s * 0.45);
                    ctx.beginPath();
                    ctx.moveTo(startX, startY);
                    ctx.bezierCurveTo(
                        startX + sway1,
                        startY - rise * 0.36,
                        startX - sway2 * 0.75,
                        startY - rise * 0.70,
                        startX + sway2 * 0.65,
                        startY - rise
                    );
                    ctx.stroke();
                }

                // Soft pulsing radial ember glow
                const glowR = cigThick * (1.25 + 0.45 * pulse);
                const glow = ctx.createRadialGradient(tipWorldX, tipWorldY, 0.5, tipWorldX, tipWorldY, glowR);
                glow.addColorStop(0.0, "rgba(255, 159, 10, " + (0.48 + 0.22 * pulse).toFixed(2) + ")");
                glow.addColorStop(0.45, "rgba(255, 87, 34, " + (0.28 + 0.16 * pulse).toFixed(2) + ")");
                glow.addColorStop(1.0, "rgba(255, 87, 34, 0.0)");
                ctx.fillStyle = glow;
                ctx.beginPath();
                ctx.arc(tipWorldX, tipWorldY, glowR, 0, Math.PI * 2);
                ctx.fill();
            }

            // 2. Cigarette body in rotated local frame
            ctx.save();
            ctx.translate(cx, cy);
            ctx.rotate(rad);

            const filterW = cigLen * 0.30;
            const ashW = cigLen * 0.10;
            const emberW = sprite.lit ? cigLen * 0.08 : 0;
            const paperW = cigLen - filterW - ashW - emberW;

            const x0 = -halfLen;
            const xFilterEnd = x0 + filterW;
            const xPaperEnd = xFilterEnd + paperW;
            const xAshEnd = xPaperEnd + ashW;

            // Toasted cork filter (#C2854C) with bottom shadow band
            ctx.fillStyle = "#C2854C";
            ctx.fillRect(x0, -halfT, filterW, cigThick);
            ctx.fillStyle = "#915E30";
            ctx.fillRect(x0, halfT * 0.25, filterW, halfT * 0.75);

            // Cork speckles
            if (!isSmall) {
                ctx.fillStyle = "#7A4B23";
                ctx.fillRect(x0 + filterW * 0.20, -halfT * 0.55, 1.4, 1.2);
                ctx.fillRect(x0 + filterW * 0.54, -halfT * 0.15, 1.6, 1.1);
                ctx.fillRect(x0 + filterW * 0.76, -halfT * 0.62, 1.3, 1.1);
                ctx.fillStyle = "#DFA46C";
                ctx.fillRect(x0 + filterW * 0.36, -halfT * 0.70, 1.5, 1.0);
                ctx.fillRect(x0 + filterW * 0.64, halfT * 0.10, 1.4, 1.0);
            }

            // Aged gold/tan filter band ring
            ctx.fillStyle = "#A97442";
            ctx.fillRect(xFilterEnd - 1.2, -halfT, 1.4, cigThick);

            // Weathered cream paper shaft (#E6DEC8) + lower paper shade (#BFB59B)
            ctx.fillStyle = "#E6DEC8";
            ctx.fillRect(xFilterEnd, -halfT, paperW, cigThick);
            ctx.fillStyle = "#BFB59B";
            ctx.fillRect(xFilterEnd, halfT * 0.30, paperW, halfT * 0.70);

            // Subtle gritty paper seam bands
            if (!isSmall) {
                ctx.fillStyle = "rgba(18, 16, 14, 0.10)";
                for (let rx = xFilterEnd + 4.5; rx < xPaperEnd - 2.0; rx += 5.5) {
                    ctx.fillRect(rx, -halfT, 0.8, cigThick);
                }
            }

            // Jagged charred ash collar (#3A3A3C)
            ctx.fillStyle = "#3A3A3C";
            ctx.beginPath();
            ctx.moveTo(xPaperEnd, -halfT);
            ctx.lineTo(xAshEnd, -halfT);
            ctx.lineTo(xAshEnd, halfT);
            ctx.lineTo(xPaperEnd, halfT);
            ctx.lineTo(xPaperEnd - 1.0, halfT * 0.35);
            ctx.lineTo(xPaperEnd + 0.8, -halfT * 0.20);
            ctx.closePath();
            ctx.fill();

            // Ash flecks
            ctx.fillStyle = "#636366";
            ctx.fillRect(xPaperEnd + 0.6, -halfT * 0.55, Math.max(1.0, ashW * 0.45), 1.3);

            // Live pulsing glowing ember tip (#FF5722 / #FF9F0A / #FFE082 core)
            if (sprite.lit) {
                ctx.fillStyle = "#FF5722";
                ctx.beginPath();
                ctx.moveTo(xAshEnd - 0.5, -halfT);
                ctx.lineTo(xAshEnd + emberW, -halfT * 0.82);
                ctx.lineTo(xAshEnd + emberW + 0.9, 0);
                ctx.lineTo(xAshEnd + emberW, halfT * 0.82);
                ctx.lineTo(xAshEnd - 0.5, halfT);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = pulse > 0.45 ? "#FF9F0A" : "#FF6B2B";
                ctx.beginPath();
                ctx.arc(xAshEnd + emberW * 0.55, 0, halfT * (0.58 + 0.14 * pulse), 0, Math.PI * 2);
                ctx.fill();

                ctx.fillStyle = "#FFE082";
                ctx.beginPath();
                ctx.arc(xAshEnd + emberW * 0.65, -halfT * 0.1, halfT * (0.26 + 0.12 * pulse), 0, Math.PI * 2);
                ctx.fill();
            }

            // Crisp gritty tabletop ink contour (#12100E)
            ctx.strokeStyle = "#12100E";
            ctx.lineWidth = isSmall ? 1.15 : 1.5;
            ctx.strokeRect(x0, -halfT, cigLen, cigThick);

            ctx.restore();
        }

        function drawPack(ctx, w, h) {
            const inkW = h >= 76 ? 1.8 : 1.35;
            const padX = Math.max(3.5, w * 0.11);
            const packW = w - padX * 2;
            const packLeft = padX;
            const packRight = packLeft + packW;

            const lidTopY = h * 0.05;
            const mouthY = h * 0.30;
            const packBotY = h * 0.94;
            const bodyH = packBotY - mouthY;

            // 1. Popped-open Buckshot flip-top lid (angled slightly back)
            const lidSkew = packW * 0.07;
            ctx.fillStyle = "#8C221A";
            ctx.beginPath();
            ctx.moveTo(packLeft + lidSkew, lidTopY);
            ctx.lineTo(packRight + lidSkew * 0.65, lidTopY + h * 0.02);
            ctx.lineTo(packRight, mouthY);
            ctx.lineTo(packLeft, mouthY);
            ctx.closePath();
            ctx.fill();

            // Lid distressed top highlight
            ctx.fillStyle = "#B83227";
            ctx.beginPath();
            ctx.moveTo(packLeft + lidSkew, lidTopY);
            ctx.lineTo(packRight + lidSkew * 0.65, lidTopY + h * 0.02);
            ctx.lineTo(packRight + lidSkew * 0.32, lidTopY + h * 0.08);
            ctx.lineTo(packLeft + lidSkew * 0.62, lidTopY + h * 0.07);
            ctx.closePath();
            ctx.fill();

            ctx.strokeStyle = "#12100E";
            ctx.lineWidth = inkW;
            ctx.beginPath();
            ctx.moveTo(packLeft + lidSkew, lidTopY);
            ctx.lineTo(packRight + lidSkew * 0.65, lidTopY + h * 0.02);
            ctx.lineTo(packRight, mouthY);
            ctx.lineTo(packLeft, mouthY);
            ctx.closePath();
            ctx.stroke();

            // 2. Dark recessed open pack cavity + metallic inner foil lip
            const cavityTop = mouthY - h * 0.04;
            ctx.fillStyle = "#181614";
            ctx.fillRect(packLeft + 2, cavityTop, packW - 4, h * 0.12);

            ctx.fillStyle = "#5B574F";
            ctx.fillRect(packLeft + 2.5, mouthY - h * 0.015, packW - 5, h * 0.035);

            // 3. Individual vertical cork-tipped cigarettes depleting one-by-one
            const total = Math.max(1, sprite.totalSlots);
            const rem = Math.max(0, Math.min(total, sprite.remainingCount));
            const visualSlots = Math.min(10, Math.max(5, total));
            const visibleCigs = total <= visualSlots
                ? rem
                : Math.round((rem / total) * visualSlots);

            const backCount = Math.floor(visualSlots / 2);
            const frontCount = visualSlots - backCount;
            const innerLeft = packLeft + 4.0;
            const innerW = Math.max(8.0, packW - 8.0);
            const cigW = Math.max(3.6, (innerW / Math.max(frontCount, 4)) * 0.84);
            const cigH = h * 0.17;

            // Back row (depletes after front row or left-to-right sequentially)
            for (let b = 0; b < backCount; ++b) {
                const slotIdx = frontCount + b;
                if (slotIdx >= visibleCigs) {
                    continue;
                }
                const bx = innerLeft + (b + 0.5) * (innerW / backCount) - cigW * 0.5;
                const by = mouthY - cigH * 1.12;
                ctx.fillStyle = "#9E6A3B";
                ctx.fillRect(bx, by, cigW, cigH);
                ctx.fillStyle = "#7D5028";
                ctx.fillRect(bx, by, cigW, 1.8);
                ctx.strokeStyle = "#12100E";
                ctx.lineWidth = 0.9;
                ctx.strokeRect(bx, by, cigW, cigH);
            }

            // Front row (sticks slightly higher, crisp toasted cork + cream edge)
            for (let f = 0; f < frontCount; ++f) {
                if (f >= visibleCigs) {
                    continue;
                }
                const fx = innerLeft + (f + 0.5) * (innerW / frontCount) - cigW * 0.5;
                const staggerY = (f % 2 === 1) ? -1.4 : 0.4;
                const fy = mouthY - cigH * 0.96 + staggerY;
                ctx.fillStyle = "#C2854C";
                ctx.fillRect(fx, fy, cigW, cigH * 0.72);
                ctx.fillStyle = "#E6DEC8";
                ctx.fillRect(fx, fy + cigH * 0.72, cigW, cigH * 0.34);
                ctx.fillStyle = "#DFA46C";
                ctx.fillRect(fx + 0.6, fy + 0.6, Math.max(1.0, cigW * 0.35), 1.6);
                ctx.strokeStyle = "#12100E";
                ctx.lineWidth = 0.95;
                ctx.strokeRect(fx, fy, cigW, cigH * 1.06);
            }

            // 4. Front hard pack body — iconic distressed Buckshot crimson & cream
            const cutDip = bodyH * 0.08;
            ctx.beginPath();
            ctx.moveTo(packLeft, mouthY);
            ctx.lineTo(packLeft + packW * 0.22, mouthY);
            ctx.lineTo(packLeft + packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.22, mouthY);
            ctx.lineTo(packRight, mouthY);
            ctx.lineTo(packRight, packBotY);
            ctx.lineTo(packLeft, packBotY);
            ctx.closePath();
            ctx.fillStyle = "#E6DEC8";
            ctx.fill();

            // Upper crimson Buckshot chevron header
            const redMidY = mouthY + bodyH * 0.38;
            ctx.beginPath();
            ctx.moveTo(packLeft, mouthY);
            ctx.lineTo(packLeft + packW * 0.22, mouthY);
            ctx.lineTo(packLeft + packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.22, mouthY);
            ctx.lineTo(packRight, mouthY);
            ctx.lineTo(packRight, redMidY);
            ctx.lineTo(packLeft + packW * 0.5, redMidY - bodyH * 0.14);
            ctx.lineTo(packLeft, redMidY);
            ctx.closePath();
            ctx.fillStyle = "#B83227";
            ctx.fill();

            // Lower crimson footer stripe
            const footH = bodyH * 0.15;
            ctx.fillStyle = "#B83227";
            ctx.fillRect(packLeft, packBotY - footH, packW, footH);

            // Gritty side bevel shadow (right edge) & highlight (left edge)
            ctx.fillStyle = "rgba(18, 16, 14, 0.26)";
            ctx.fillRect(packRight - packW * 0.15, mouthY, packW * 0.15, bodyH);
            ctx.fillStyle = "rgba(255, 255, 255, 0.12)";
            ctx.fillRect(packLeft + 1, mouthY + 1, Math.max(1.5, packW * 0.08), bodyH - 2);

            // Center Buckshot emblem diamond + stark dark label bars on weathered cream
            const emCx = packLeft + packW * 0.5;
            const emCy = mouthY + bodyH * 0.57;
            const dSize = Math.max(2.6, packW * 0.12);
            ctx.fillStyle = "#181614";
            ctx.beginPath();
            ctx.moveTo(emCx, emCy - dSize);
            ctx.lineTo(emCx + dSize * 0.9, emCy);
            ctx.lineTo(emCx, emCy + dSize);
            ctx.lineTo(emCx - dSize * 0.9, emCy);
            ctx.closePath();
            ctx.fill();

            ctx.fillStyle = "#B83227";
            ctx.beginPath();
            ctx.arc(emCx, emCy, dSize * 0.34, 0, Math.PI * 2);
            ctx.fill();

            // Bold distressed vintage label bars
            const barW = packW * 0.56;
            ctx.fillStyle = "#181614";
            ctx.fillRect(emCx - barW * 0.5, emCy + dSize + 2.8, barW, Math.max(1.5, h * 0.028));
            ctx.fillStyle = "rgba(24, 22, 20, 0.55)";
            ctx.fillRect(emCx - barW * 0.34, emCy + dSize + 2.8 + Math.max(2.6, h * 0.05), barW * 0.68, Math.max(1.1, h * 0.02));

            // Hard Buckshot dark ink outline around pack silhouette
            ctx.strokeStyle = "#12100E";
            ctx.lineWidth = inkW;
            ctx.beginPath();
            ctx.moveTo(packLeft, mouthY);
            ctx.lineTo(packLeft + packW * 0.22, mouthY);
            ctx.lineTo(packLeft + packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.30, mouthY + cutDip);
            ctx.lineTo(packRight - packW * 0.22, mouthY);
            ctx.lineTo(packRight, mouthY);
            ctx.lineTo(packRight, packBotY);
            ctx.lineTo(packLeft, packBotY);
            ctx.closePath();
            ctx.stroke();

            // Subtle aged bone outer rim gleam so pack reads crisply on #060806 CRT
            ctx.strokeStyle = "rgba(230, 222, 200, 0.16)";
            ctx.lineWidth = 0.8;
            ctx.strokeRect(packLeft + 0.5, mouthY + 0.5, packW - 1, bodyH - 1);
        }
    }
}
