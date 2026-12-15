import QtQuick
import QtQuick.Layouts
import "../core"
import "../services"

// Crash-proof 16:9 Obsidian Trailer Stage.
// Dynamically instantiates TrailerVideoPlayer.qml via Qt.createComponent ONLY when
// assets/branding/trailer.mp4 exists AND the Center window is open on Overview.
// Falls back cleanly to a vsync-smooth Optical HUD Standby Canvas (0% idle CPU when closed).
Rectangle {
    id: stage

    property bool active: false
    readonly property bool trailerAvailable: CenterService.trailerExists && CenterService.resolvedTrailerUrl.length > 0
    readonly property bool shouldMountVideo: active && trailerAvailable && !videoUnavailable

    property bool videoUnavailable: false
    property var _videoComponent: null
    property var _videoInstance: null
    readonly property bool videoActive: _videoInstance !== null
    readonly property bool standbyCanvasActive: active && visible && !videoActive

    radius: 14
    color: "#000000"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.12)
    clip: true
    antialiasing: true

    function _destroyVideo() {
        if (_videoInstance) {
            _videoInstance.active = false;
            _videoInstance.destroy();
            _videoInstance = null;
        }
    }

    function _syncVideoLoader() {
        if (!shouldMountVideo) {
            _destroyVideo();
            return;
        }
        if (_videoInstance) {
            _videoInstance.sourceUrl = CenterService.resolvedTrailerUrl;
            _videoInstance.active = true;
            return;
        }
        if (!_videoComponent) {
            _videoComponent = Qt.createComponent(Qt.resolvedUrl("TrailerVideoPlayer.qml"));
        }
        if (_videoComponent.status === Component.Error) {
            console.warn("[Reticle:TrailerStage] QtMultimedia unavailable; using standby HUD:", _videoComponent.errorString());
            videoUnavailable = true;
            return;
        }
        if (_videoComponent.status === Component.Ready) {
            const obj = _videoComponent.createObject(videoHost, {
                "sourceUrl": CenterService.resolvedTrailerUrl,
                "active": true
            });
            if (!obj) {
                videoUnavailable = true;
                return;
            }
            obj.loadFailed.connect(() => {
                stage.videoUnavailable = true;
                stage._destroyVideo();
            });
            _videoInstance = obj;
        }
    }

    onShouldMountVideoChanged: _syncVideoLoader()
    onActiveChanged: {
        if (active) {
            // Re-allow video mount attempt if user drops trailer.mp4 later
            if (trailerAvailable && videoUnavailable) {
                videoUnavailable = false;
            }
            _syncVideoLoader();
        } else {
            _destroyVideo();
        }
    }

    Connections {
        target: CenterService
        function onTrailerExistsChanged() {
            if (CenterService.trailerExists) {
                stage.videoUnavailable = false;
            }
            stage._syncVideoLoader();
        }
        function onTrailerPathChanged() {
            stage._syncVideoLoader();
        }
    }

    Component.onCompleted: _syncVideoLoader()
    Component.onDestruction: _destroyVideo()

    // Dynamic video player host (empty when standby)
    Item {
        id: videoHost
        anchors.fill: parent
        visible: stage.videoActive
    }

    // =========================================================================
    // RETICLE OPTICAL HUD STANDBY CANVAS (VSYNC-SMOOTH, 0% CPU WHEN CLOSED)
    // =========================================================================
    Canvas {
        id: hudCanvas
        anchors.fill: parent
        visible: !stage.videoActive
        renderStrategy: Canvas.Cooperative
        antialiasing: true

        property real elapsed: 0.0

        FrameAnimation {
            running: stage.standbyCanvasActive
            onTriggered: {
                hudCanvas.elapsed += Math.min(0.05, frameTime);
                hudCanvas.requestPaint();
            }
        }

        onWidthChanged: if (visible) requestPaint()
        onHeightChanged: if (visible) requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 2 || h <= 2) return;

            ctx.clearRect(0, 0, w, h);

            // Deep obsidian optical chamber gradient
            const cx = w * 0.5;
            const cy = h * 0.47;
            const maxR = Math.min(w, h) * 0.44;
            const bgGrad = ctx.createRadialGradient(cx, cy, maxR * 0.08, cx, cy, Math.max(w, h) * 0.65);
            bgGrad.addColorStop(0.0, "#121318");
            bgGrad.addColorStop(0.55, "#07070A");
            bgGrad.addColorStop(1.0, "#000000");
            ctx.fillStyle = bgGrad;
            ctx.fillRect(0, 0, w, h);

            const t = elapsed;

            // Precision hairlines (horizontal & vertical optical stadia)
            ctx.strokeStyle = "rgba(255, 255, 255, 0.065)";
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(28, cy);
            ctx.lineTo(cx - maxR * 0.28, cy);
            ctx.moveTo(cx + maxR * 0.28, cy);
            ctx.lineTo(w - 28, cy);
            ctx.moveTo(cx, 24);
            ctx.lineTo(cx, cy - maxR * 0.28);
            ctx.moveTo(cx, cy + maxR * 0.28);
            ctx.lineTo(cx, h - 54);
            ctx.stroke();

            // Fine horizontal rangefinder stadia notches
            ctx.strokeStyle = "rgba(255, 255, 255, 0.14)";
            const stadiaStep = maxR * 0.18;
            for (let i = 2; i <= 5; ++i) {
                const dx = i * stadiaStep;
                const tickH = (i % 2 === 0) ? 5 : 3;
                if (cx - dx > 34) {
                    ctx.beginPath();
                    ctx.moveTo(cx - dx, cy - tickH);
                    ctx.lineTo(cx - dx, cy + tickH);
                    ctx.stroke();
                }
                if (cx + dx < w - 34) {
                    ctx.beginPath();
                    ctx.moveTo(cx + dx, cy - tickH);
                    ctx.lineTo(cx + dx, cy + tickH);
                    ctx.stroke();
                }
            }

            // Concentric rangefinder rings
            const rOuter = maxR * 0.96;
            const rMid = maxR * 0.68;
            const rInner = maxR * 0.36;

            ctx.strokeStyle = "rgba(255, 255, 255, 0.085)";
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.arc(cx, cy, rOuter, 0, Math.PI * 2);
            ctx.stroke();

            ctx.strokeStyle = "rgba(255, 255, 255, 0.11)";
            ctx.beginPath();
            ctx.arc(cx, cy, rMid, 0, Math.PI * 2);
            ctx.stroke();

            ctx.strokeStyle = "rgba(255, 255, 255, 0.07)";
            ctx.beginPath();
            ctx.arc(cx, cy, rInner, 0, Math.PI * 2);
            ctx.stroke();

            // Slowly rotating outer calibrated degree ticks (72 ticks, every 6th major)
            ctx.save();
            ctx.translate(cx, cy);
            ctx.rotate(t * 0.11);
            for (let k = 0; k < 72; ++k) {
                const a = (k / 72.0) * Math.PI * 2;
                const major = (k % 6 === 0);
                const len = major ? 7.5 : 3.5;
                ctx.strokeStyle = major ? "rgba(255, 255, 255, 0.28)" : "rgba(255, 255, 255, 0.10)";
                ctx.lineWidth = major ? 1.2 : 0.85;
                ctx.beginPath();
                ctx.moveTo(Math.cos(a) * (rOuter - len), Math.sin(a) * (rOuter - len));
                ctx.lineTo(Math.cos(a) * rOuter, Math.sin(a) * rOuter);
                ctx.stroke();
            }
            ctx.restore();

            // Counter-rotating mid optical range arcs
            ctx.save();
            ctx.translate(cx, cy);
            ctx.rotate(-t * 0.22);
            ctx.strokeStyle = "rgba(255, 255, 255, 0.24)";
            ctx.lineWidth = 1.4;
            for (let q = 0; q < 4; ++q) {
                const base = q * (Math.PI * 0.5) + 0.22;
                ctx.beginPath();
                ctx.arc(0, 0, rMid, base, base + 0.42);
                ctx.stroke();
            }
            ctx.restore();

            // Subtle telemetry radar sweep arc (quiet translucent silver-white sweep)
            const sweepAngle = (t * 0.75) % (Math.PI * 2);
            const sweepSpan = 0.72;
            const steps = 16;
            for (let s = 0; s < steps; ++s) {
                const frac = s / steps;
                const a0 = sweepAngle - sweepSpan * (1.0 - frac);
                const a1 = sweepAngle - sweepSpan * (1.0 - (s + 1) / steps);
                ctx.fillStyle = "rgba(255, 255, 255, " + (frac * 0.045).toFixed(4) + ")";
                ctx.beginPath();
                ctx.moveTo(cx, cy);
                ctx.arc(cx, cy, rOuter - 2, a0, a1);
                ctx.closePath();
                ctx.fill();
            }
            ctx.strokeStyle = "rgba(255, 255, 255, 0.28)";
            ctx.lineWidth = 1.1;
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.lineTo(cx + Math.cos(sweepAngle) * (rOuter - 2), cy + Math.sin(sweepAngle) * (rOuter - 2));
            ctx.stroke();

            // Center precision Reticle chevron + stadia crosshair emblem
            const pulse = 0.84 + 0.16 * Math.sin(t * 2.4);
            const emScale = Math.max(0.7, Math.min(1.05, maxR / 145.0));
            ctx.save();
            ctx.translate(cx, cy);
            ctx.scale(emScale, emScale);

            // Precision chevron (inspired by Reticle brand mark)
            ctx.fillStyle = "rgba(255, 59, 48, " + (0.86 * pulse).toFixed(3) + ")";
            ctx.beginPath();
            ctx.moveTo(0, -24);
            ctx.lineTo(22, 5);
            ctx.lineTo(12, 5);
            ctx.lineTo(0, -10.5);
            ctx.lineTo(-12, 5);
            ctx.lineTo(-22, 5);
            ctx.closePath();
            ctx.fill();

            // Lower optical stadia cross
            ctx.fillStyle = "rgba(255, 59, 48, " + (0.72 * pulse).toFixed(3) + ")";
            ctx.fillRect(-1.5, 7, 3, 28);
            ctx.fillRect(-15, 19.5, 30, 2.4);
            ctx.restore();

            // Corner optical viewfinder L-brackets
            const pad = 16;
            const bLen = 12;
            ctx.strokeStyle = "rgba(255, 255, 255, 0.20)";
            ctx.lineWidth = 1.25;
            ctx.beginPath();
            // Top-left
            ctx.moveTo(pad, pad + bLen); ctx.lineTo(pad, pad); ctx.lineTo(pad + bLen, pad);
            // Top-right
            ctx.moveTo(w - pad - bLen, pad); ctx.lineTo(w - pad, pad); ctx.lineTo(w - pad, pad + bLen);
            // Bottom-left
            ctx.moveTo(pad, h - pad - bLen); ctx.lineTo(pad, h - pad); ctx.lineTo(pad + bLen, h - pad);
            // Bottom-right
            ctx.moveTo(w - pad - bLen, h - pad); ctx.lineTo(w - pad, h - pad); ctx.lineTo(w - pad, h - pad - bLen);
            ctx.stroke();
        }
    }

    // Quiet top-left optical telemetry readout in standby mode
    Row {
        visible: !stage.videoActive
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.topMargin: 14
        anchors.leftMargin: 28
        spacing: 8

        Text {
            text: "OPTICS 16:9"
            color: Qt.rgba(1, 1, 1, 0.36)
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Medium
            font.letterSpacing: 0.8
            textFormat: Text.PlainText
        }
    }

    // Quiet top-right azimuth telemetry readout in standby mode
    Text {
        visible: !stage.videoActive
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 14
        anchors.rightMargin: 28
        text: {
            const deg = Math.round((hudCanvas.elapsed * 43) % 360);
            const padded = (deg < 10 ? "00" : (deg < 100 ? "0" : "")) + deg;
            return "AZM " + padded + "°";
        }
        color: Qt.rgba(1, 1, 1, 0.36)
        font.family: Theme.fontFamily
        font.pixelSize: 10
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        textFormat: Text.PlainText
    }

    // Sleek bottom Standby status pill
    Rectangle {
        visible: !stage.videoActive
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 14
        width: standbyRow.implicitWidth + 22
        height: 28
        radius: 14
        color: Qt.rgba(18 / 255.0, 18 / 255.0, 22 / 255.0, 0.82)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
        antialiasing: true

        Row {
            id: standbyRow
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: Theme.critical
                antialiasing: true
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: stage.videoUnavailable
                    ? "TRAILER STANDBY · QtMultimedia unavailable"
                    : "TRAILER STANDBY · Drop trailer.mp4 in assets/branding/"
                color: Qt.rgba(1, 1, 1, 0.80)
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }
        }
    }
}
