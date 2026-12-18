import QtQuick
import "../core"

Item {
    id: flux

    property real level: 1.0
    property real chargingWatts: 0.0
    property string chargingTier: "battery"
    property bool isCharging: false
    property bool compact: false
    property color batteryColor: Theme.positive

    readonly property bool isFast: chargingTier === "fast"
    readonly property bool isStandard: chargingTier === "standard"
    readonly property bool isTrickle: chargingTier === "trickle"
    readonly property bool isAcIdle: chargingTier === "ac_idle"
    readonly property bool isPlugged: chargingTier !== "battery"
    readonly property bool animateFlux: visible && isCharging && (isFast || isStandard || isTrickle)
        && width > 4 && height > 2

    // Smoothly interpolated fill fraction (renders cleanly even when static)
    property real visualLevel: Math.max(0.0, Math.min(1.0, level))
    property real phase: 0.0
    property real pulsePhase: 0.0

    // Flow velocity scales dynamically with live wattage (65W flows visibly faster than 30W)
    readonly property real _flowRate: {
        if (isFast) {
            return 1.35 + Math.min(2.35, Math.max(0.0, (chargingWatts - 30.0) / 35.0) * 1.25);
        }
        if (isStandard) {
            return 0.62 + Math.min(0.62, Math.max(0.0, (chargingWatts - 10.0) / 20.0) * 0.62);
        }
        if (isTrickle) {
            return 0.30 + Math.min(0.28, Math.max(0.0, chargingWatts / 10.0) * 0.28);
        }
        return 0.0;
    }

    implicitWidth: compact ? 228 : 288
    implicitHeight: compact ? 10 : 14

    Behavior on visualLevel {
        NumberAnimation {
            duration: Theme.scaledDuration(220)
            easing.type: Easing.OutCubic
        }
    }

    onLevelChanged: visualLevel = Math.max(0.0, Math.min(1.0, level))
    onVisualLevelChanged: if (visible) fluxCanvas.requestPaint()
    onChargingTierChanged: if (visible) fluxCanvas.requestPaint()
    onChargingWattsChanged: if (visible) fluxCanvas.requestPaint()
    onIsChargingChanged: if (visible) fluxCanvas.requestPaint()
    onBatteryColorChanged: if (visible) fluxCanvas.requestPaint()
    onWidthChanged: if (visible) fluxCanvas.requestPaint()
    onHeightChanged: if (visible) fluxCanvas.requestPaint()
    onVisibleChanged: {
        if (visible) {
            fluxCanvas.requestPaint();
        }
    }

    // Vsync-locked animation active strictly while visible & actively charging (0% CPU otherwise)
    FrameAnimation {
        id: fluxAnim
        running: flux.animateFlux
        onTriggered: {
            const dt = Math.min(0.05, Math.max(0.001, frameTime));
            flux.phase = (flux.phase + dt * flux._flowRate) % 1000.0;
            flux.pulsePhase = (flux.pulsePhase + dt * (flux.isFast ? 2.6 : 1.3)) % 1000.0;
            fluxCanvas.requestPaint();
        }
    }

    Canvas {
        id: fluxCanvas
        anchors.fill: parent
        antialiasing: true
        renderTarget: Canvas.Image

        function roundedRectPath(ctx, x, y, w, h, r) {
            const rr = Math.max(0, Math.min(r, w * 0.5, h * 0.5));
            ctx.beginPath();
            ctx.moveTo(x + rr, y);
            ctx.lineTo(x + w - rr, y);
            ctx.arcTo(x + w, y, x + w, y + rr, rr);
            ctx.lineTo(x + w, y + h - rr);
            ctx.arcTo(x + w, y + h, x + w - rr, y + h, rr);
            ctx.lineTo(x + rr, y + h);
            ctx.arcTo(x, y + h, x, y + h - rr, rr);
            ctx.lineTo(x, y + rr);
            ctx.arcTo(x, y, x + rr, y, rr);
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

            const r = h * 0.5;
            const lvl = Math.max(0.0, Math.min(1.0, flux.visualLevel));
            const minFill = lvl > 0.001 ? Math.max(h * 0.85, w * lvl) : 0;
            const fillW = Math.min(w, minFill);
            const phase = flux.phase;
            const pulse = 0.5 + 0.5 * Math.sin(flux.pulsePhase * Math.PI * 2.0);
            const isFast = flux.isFast;
            const isStandard = flux.isStandard;
            const isTrickle = flux.isTrickle;
            const isAcIdle = flux.isAcIdle;
            const isActive = flux.isCharging && (isFast || isStandard || isTrickle);

            // -----------------------------------------------------------------
            // 1. OUTER RECESSED OLED CONDUIT TRACK
            // -----------------------------------------------------------------
            ctx.save();
            roundedRectPath(ctx, 0, 0, w, h, r);
            ctx.clip();

            ctx.fillStyle = flux.isPlugged
                ? "rgba(255, 255, 255, 0.085)"
                : "rgba(255, 255, 255, 0.065)";
            ctx.fillRect(0, 0, w, h);

            // Subtle ambient plasma bleed & forward boundary ripple pings ahead of fill boundary during Fast Charge
            if (isFast && isActive && fillW > 0 && fillW < w - 2) {
                const bleedW = Math.min(w - fillW, flux.compact ? 22 : 34);
                const bleedGrad = ctx.createLinearGradient(fillW, 0, fillW + bleedW, 0);
                bleedGrad.addColorStop(0.0, "rgba(92, 252, 235, " + (0.24 + 0.12 * pulse).toFixed(3) + ")");
                bleedGrad.addColorStop(0.45, "rgba(48, 209, 88, " + (0.09 + 0.05 * pulse).toFixed(3) + ")");
                bleedGrad.addColorStop(1.0, "rgba(0, 0, 0, 0.0)");
                ctx.fillStyle = bleedGrad;
                ctx.fillRect(fillW, 0, bleedW, h);

                for (let fp = 0; fp < 2; ++fp) {
                    const fpt = (phase * 1.45 + fp * 0.5) % 1.0;
                    const fpr = (h * 0.30) + fpt * (flux.compact ? 11.0 : 17.0);
                    const fpAlpha = (1.0 - fpt) * (1.0 - fpt) * 0.42;
                    ctx.beginPath();
                    ctx.arc(fillW, h * 0.5, fpr, -Math.PI * 0.5, Math.PI * 0.5, false);
                    ctx.strokeStyle = "rgba(92, 252, 235, " + fpAlpha.toFixed(3) + ")";
                    ctx.lineWidth = 1.1;
                    ctx.stroke();
                }
            }

            // -----------------------------------------------------------------
            // 2. FILLED CHARGE CORE (CLIPPED TO LIVE FILL BOUNDARY)
            // -----------------------------------------------------------------
            if (fillW > 0.5) {
                ctx.save();
                roundedRectPath(ctx, 0, 0, fillW, h, r);
                ctx.clip();

                if (isFast && isActive) {
                    // Hyper-Flux Dual-Tone Emerald -> Electric Aqua Gradient
                    const grad = ctx.createLinearGradient(0, 0, Math.max(fillW, w * 0.45), 0);
                    grad.addColorStop(0.0, "#1EAD48");
                    grad.addColorStop(0.42, "#30D158");
                    grad.addColorStop(0.76, "#3CE9B4");
                    grad.addColorStop(1.0, "#5CFCEB");
                    ctx.fillStyle = grad;
                    ctx.fillRect(0, 0, fillW, h);

                    // Soft breathing plasma surge band
                    const surgeCenter = ((phase * 0.55) % 1.35) - 0.18;
                    const sx = surgeCenter * fillW;
                    const sw = Math.max(28, fillW * 0.36);
                    const surgeGrad = ctx.createLinearGradient(sx - sw, 0, sx + sw, 0);
                    surgeGrad.addColorStop(0.0, "rgba(92, 252, 235, 0.0)");
                    surgeGrad.addColorStop(0.5, "rgba(210, 255, 250, " + (0.22 + 0.12 * pulse).toFixed(3) + ")");
                    surgeGrad.addColorStop(1.0, "rgba(92, 252, 235, 0.0)");
                    ctx.fillStyle = surgeGrad;
                    ctx.fillRect(0, 0, fillW, h);

                    // Streaming Ionized Energy Chevrons accelerating into the fill boundary
                    const chevronCount = flux.compact ? 3 : 4;
                    const chevH = h * 0.32;
                    const chevW = Math.max(3.5, h * 0.34);
                    for (let i = 0; i < chevronCount; ++i) {
                        const rawT = (phase * 0.85 + i / chevronCount) % 1.0;
                        // Ease-in acceleration: pulses visibly accelerate from input into charge edge
                        const accelT = 0.35 * rawT + 0.65 * rawT * rawT;
                        const cx = -chevW + accelT * (fillW + chevW * 0.4);
                        const edgeFade = Math.sin(Math.min(1.0, rawT) * Math.PI);
                        const alpha = (0.28 + 0.58 * edgeFade) * (0.75 + 0.25 * rawT);

                        // Outer aqua bloom stroke
                        ctx.beginPath();
                        ctx.moveTo(cx - chevW, h * 0.5 - chevH);
                        ctx.lineTo(cx, h * 0.5);
                        ctx.lineTo(cx - chevW, h * 0.5 + chevH);
                        ctx.strokeStyle = "rgba(92, 252, 235, " + (alpha * 0.55).toFixed(3) + ")";
                        ctx.lineWidth = flux.compact ? 2.6 : 3.4;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.stroke();

                        // Crisp white ionized core chevron
                        ctx.beginPath();
                        ctx.moveTo(cx - chevW, h * 0.5 - chevH);
                        ctx.lineTo(cx, h * 0.5);
                        ctx.lineTo(cx - chevW, h * 0.5 + chevH);
                        ctx.strokeStyle = "rgba(255, 255, 255, " + Math.min(0.95, alpha).toFixed(3) + ")";
                        ctx.lineWidth = flux.compact ? 1.2 : 1.5;
                        ctx.stroke();
                    }

                    // Micro-Sparks / Ionized Energy Droplets streaming along staggered lanes
                    const sparkCount = flux.compact ? 4 : 6;
                    for (let s = 0; s < sparkCount; ++s) {
                        const lane = ((s * 0.6180339) % 1.0);
                        const speedMul = 1.05 + (s % 3) * 0.24;
                        const st = (phase * speedMul + s * 0.27) % 1.0;
                        const sxPos = (0.3 * st + 0.7 * st * st) * fillW;
                        const syPos = h * (0.22 + 0.56 * lane);
                        const sparkFade = Math.sin(st * Math.PI);
                        const tailLen = Math.max(4, (flux.compact ? 7 : 12) * (0.4 + 0.6 * st));

                        const tailGrad = ctx.createLinearGradient(sxPos - tailLen, syPos, sxPos + 1, syPos);
                        tailGrad.addColorStop(0.0, "rgba(92, 252, 235, 0.0)");
                        tailGrad.addColorStop(1.0, "rgba(255, 255, 255, " + (0.78 * sparkFade).toFixed(3) + ")");
                        ctx.strokeStyle = tailGrad;
                        ctx.lineWidth = flux.compact ? 1.2 : 1.6;
                        ctx.lineCap = "round";
                        ctx.beginPath();
                        ctx.moveTo(sxPos - tailLen, syPos);
                        ctx.lineTo(sxPos, syPos);
                        ctx.stroke();

                        ctx.fillStyle = "rgba(255, 255, 255, " + (0.92 * sparkFade).toFixed(3) + ")";
                        ctx.beginPath();
                        ctx.arc(sxPos, syPos, flux.compact ? 0.9 : 1.25, 0, Math.PI * 2);
                        ctx.fill();
                    }

                    // Live Fill-Boundary Radial Ripple Pings right at x = fillW
                    const pingCount = 2;
                    for (let p = 0; p < pingCount; ++p) {
                        const pt = (phase * 0.85 * 2.0 + p * 0.5) % 1.0;
                        const pr = (h * 0.25) + pt * (h * 1.15);
                        const pAlpha = (1.0 - pt) * (1.0 - pt) * 0.75;
                        ctx.beginPath();
                        ctx.arc(fillW - 1, h * 0.5, pr, Math.PI * 0.5, Math.PI * 1.5, false);
                        ctx.strokeStyle = "rgba(225, 255, 252, " + pAlpha.toFixed(3) + ")";
                        ctx.lineWidth = 1.4;
                        ctx.stroke();
                    }

                    // Crisp luminous boundary meniscus
                    const tipGrad = ctx.createLinearGradient(Math.max(0, fillW - 10), 0, fillW, 0);
                    tipGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.0)");
                    tipGrad.addColorStop(1.0, "rgba(255, 255, 255, " + (0.42 + 0.22 * pulse).toFixed(3) + ")");
                    ctx.fillStyle = tipGrad;
                    ctx.fillRect(Math.max(0, fillW - 10), 0, 10, h);
                } else if (isStandard && isActive) {
                    // Standard Charge: Apple Green with smooth traveling light wave
                    const grad = ctx.createLinearGradient(0, 0, fillW, 0);
                    grad.addColorStop(0.0, "#22B649");
                    grad.addColorStop(0.65, "#30D158");
                    grad.addColorStop(1.0, "#46E46F");
                    ctx.fillStyle = grad;
                    ctx.fillRect(0, 0, fillW, h);

                    const waveT = (phase * 0.75) % 1.35 - 0.18;
                    const wx = waveT * fillW;
                    const ww = Math.max(24, fillW * 0.34);
                    const waveGrad = ctx.createLinearGradient(wx - ww, 0, wx + ww, 0);
                    waveGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.0)");
                    waveGrad.addColorStop(0.5, "rgba(235, 255, 240, 0.36)");
                    waveGrad.addColorStop(1.0, "rgba(255, 255, 255, 0.0)");
                    ctx.fillStyle = waveGrad;
                    ctx.fillRect(0, 0, fillW, h);
                } else if (isTrickle && isActive) {
                    // Trickle Charge: Calm Apple Green rail with a gentle slow traveling wave
                    const grad = ctx.createLinearGradient(0, 0, fillW, 0);
                    grad.addColorStop(0.0, "#1EA342");
                    grad.addColorStop(0.60, "#30D158");
                    grad.addColorStop(1.0, "#3CE066");
                    ctx.fillStyle = grad;
                    ctx.fillRect(0, 0, fillW, h);

                    const waveT = (phase * 0.65) % 1.4 - 0.2;
                    const wx = waveT * fillW;
                    const ww = Math.max(22, fillW * 0.32);
                    const waveGrad = ctx.createLinearGradient(wx - ww, 0, wx + ww, 0);
                    waveGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.0)");
                    waveGrad.addColorStop(0.5, "rgba(235, 255, 240, 0.28)");
                    waveGrad.addColorStop(1.0, "rgba(255, 255, 255, 0.0)");
                    ctx.fillStyle = waveGrad;
                    ctx.fillRect(0, 0, fillW, h);
                } else if (isAcIdle) {
                    // Plugged In / AC Idle: Calm steady emerald glow (zero frantic motion)
                    const grad = ctx.createLinearGradient(0, 0, fillW, 0);
                    grad.addColorStop(0.0, "#1FB547");
                    grad.addColorStop(1.0, "#30D158");
                    ctx.fillStyle = grad;
                    ctx.fillRect(0, 0, fillW, h);
                } else {
                    // Unplugged on battery: crisp clean solid Apple Green bar
                    ctx.fillStyle = String(flux.batteryColor);
                    ctx.fillRect(0, 0, fillW, h);
                }

                // Subtle OLED top glass specular highlight when plugged in
                if (flux.isPlugged) {
                    const specGrad = ctx.createLinearGradient(0, 0, 0, h * 0.55);
                    specGrad.addColorStop(0.0, "rgba(255, 255, 255, 0.24)");
                    specGrad.addColorStop(1.0, "rgba(255, 255, 255, 0.0)");
                    ctx.fillStyle = specGrad;
                    ctx.fillRect(0, 0, fillW, h * 0.55);
                }

                ctx.restore();
            }

            // -----------------------------------------------------------------
            // 3. WHISPER-THIN NEUTRAL SPECULAR TRACK RIM (APPLE HIG — NO NEON BORDER)
            // -----------------------------------------------------------------
            ctx.restore();

            if (flux.isPlugged) {
                roundedRectPath(ctx, 0.5, 0.5, w - 1, h - 1, Math.max(1, r - 0.5));
                ctx.strokeStyle = "rgba(255, 255, 255, 0.08)";
                ctx.lineWidth = 1.0;
                ctx.stroke();
            }
        }
    }
}
