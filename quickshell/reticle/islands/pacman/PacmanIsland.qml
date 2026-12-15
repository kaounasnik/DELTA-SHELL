import QtQuick
import "."
import "../../core"
import "../../services"

Item {
    id: pacmanIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.pacmanYellow
    readonly property bool isPlayStage: stage === "extended" || stage === "expanded"

    // Stage 1 minimal Blinky idling GIF state (active strictly while stage === "minimal" && visible)
    property int minimalSkirtFrame: 0
    property int minimalGlanceStep: 0
    property int minimalTickCount: 0

    // Glance cycle: left -> right -> down -> left (matches classic arcade idling GIF)
    readonly property var glanceSequence: ["left", "right", "down", "left"]

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 380;
        if (stage === "extended") return 320;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 456;
        if (stage === "extended") return 390;
        return Theme.islandMinimalSize;
    }

    // Crisp 18x18 pixel-art Blinky Ghost body (Frame A & Frame B scalloped bottom skirt)
    readonly property var ghostBodyA: [
        "      ######      ",
        "    ##########    ",
        "   ############   ",
        "  ##############  ",
        "  ##############  ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ####  ####  #### ",
        " ###   ####   ### ",
        " ##     ##     ## "
    ]

    readonly property var ghostBodyB: [
        "      ######      ",
        "    ##########    ",
        "   ############   ",
        "  ##############  ",
        "  ##############  ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        " ################ ",
        "  ####  ##  ####  ",
        "  #####    #####  ",
        "   ###      ###   "
    ]

    function _drawMinimalGhost(ctx) {
        ctx.clearRect(0, 0, minimalCanvas.width, minimalCanvas.height);
        ctx.imageSmoothingEnabled = false;

        // 18x18 pixel Blinky centered cleanly at integer offset (7, 7) inside 32x32
        const ox = 7;
        const oy = 7;
        const rows = minimalSkirtFrame === 0 ? ghostBodyA : ghostBodyB;

        ctx.fillStyle = "#FF0000";
        for (let r = 0; r < rows.length; ++r) {
            const line = rows[r];
            let runStart = -1;
            for (let c = 0; c <= line.length; ++c) {
                const on = c < line.length && line.charAt(c) === "#";
                if (on && runStart === -1) {
                    runStart = c;
                } else if (!on && runStart !== -1) {
                    ctx.fillRect(ox + runStart, oy + r, c - runStart, 1);
                    runStart = -1;
                }
            }
        }

        // Crisp white sclera (4x5 pixel ovals) + royal blue 2x2 pupils glancing left -> right -> down -> left
        const dir = glanceSequence[minimalGlanceStep % glanceSequence.length];
        let eyeShiftX = 0;
        let eyeShiftY = 0;
        let pupOffX = 0;
        let pupOffY = 1;

        if (dir === "left") {
            eyeShiftX = -1;
            pupOffX = 0;
            pupOffY = 2;
        } else if (dir === "right") {
            eyeShiftX = 1;
            pupOffX = 2;
            pupOffY = 2;
        } else if (dir === "down") {
            eyeShiftY = 1;
            pupOffX = 1;
            pupOffY = 3;
        }

        const leftEyeX = ox + 4 + eyeShiftX;
        const rightEyeX = ox + 10 + eyeShiftX;
        const eyeY = oy + 5 + eyeShiftY;

        ctx.fillStyle = "#FFFFFF";
        // Left eye sclera (rounded 4x5 pixel block)
        ctx.fillRect(leftEyeX + 1, eyeY, 2, 5);
        ctx.fillRect(leftEyeX, eyeY + 1, 4, 3);
        // Right eye sclera (rounded 4x5 pixel block)
        ctx.fillRect(rightEyeX + 1, eyeY, 2, 5);
        ctx.fillRect(rightEyeX, eyeY + 1, 4, 3);

        // Crisp royal blue pixel pupils (#2121DE)
        ctx.fillStyle = "#2121DE";
        ctx.fillRect(leftEyeX + pupOffX, eyeY + pupOffY, 2, 2);
        ctx.fillRect(rightEyeX + pupOffX, eyeY + pupOffY, 2, 2);
    }

    // 220ms retro idling loop — strictly active ONLY in minimal stage while visible
    Timer {
        id: minimalIdleTimer
        interval: 220
        repeat: true
        running: pacmanIsland.stage === "minimal" && pacmanIsland.visible
        onTriggered: {
            pacmanIsland.minimalSkirtFrame = (pacmanIsland.minimalSkirtFrame + 1) % 2;
            pacmanIsland.minimalTickCount += 1;
            // Shift eye glance every ~7 frames (~1.54s)
            if (pacmanIsland.minimalTickCount % 7 === 0) {
                pacmanIsland.minimalGlanceStep = (pacmanIsland.minimalGlanceStep + 1) % pacmanIsland.glanceSequence.length;
            }
            minimalCanvas.requestPaint();
        }
    }

    onStageChanged: {
        if (stage === "expanded") {
            pacmanGame.acquireFocus();
        } else if (stage === "extended") {
            GameAudioService.ensureLoaded();
            pacmanGame.releaseFocus(false);
            pacmanGame.pauseIfPlaying();
        } else {
            pacmanGame.releaseFocus(true);
            Qt.callLater(() => minimalCanvas.requestPaint());
        }
    }

    onVisibleChanged: {
        if (!visible) {
            pacmanGame.releaseFocus(true);
        } else if (stage === "minimal") {
            Qt.callLater(() => minimalCanvas.requestPaint());
        }
    }

    Component.onCompleted: {
        if (stage === "expanded") {
            pacmanGame.acquireFocus();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Red Blinky Ghost Idling GIF Animation)
    // =========================================================================
    Item {
        id: minimalView
        visible: pacmanIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Canvas {
            id: minimalCanvas
            anchors.fill: parent
            renderStrategy: Canvas.Cooperative
            onPaint: pacmanIsland._drawMinimalGhost(getContext("2d"))
        }
    }

    // =========================================================================
    // STAGE 2 (EXTENDED) & STAGE 3 (EXPANDED / DETACHED) — SHARED 1:1 ENGINE
    // =========================================================================
    PacmanGame {
        id: pacmanGame
        visible: pacmanIsland.isPlayStage
        anchors.fill: parent
        compact: pacmanIsland.stage === "extended"
        activeStage: pacmanIsland.isPlayStage
        detached: pacmanIsland.detached
        showExpandButton: pacmanIsland.stage === "extended" && !pacmanIsland.detached
        onRequestExpand: ShellState.setExpanded("pacman")
    }
}
