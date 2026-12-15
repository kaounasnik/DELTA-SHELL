import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtMultimedia
import "../core"

Item {
    id: playerRoot
    anchors.fill: parent

    property url sourceUrl: ""
    property bool active: false
    property bool muted: false
    property bool showControls: true
    signal loadFailed()

    readonly property bool isPlaying: mediaPlayer.playbackState === MediaPlayer.PlayingState
    readonly property bool isMuted: audioOut.muted
    readonly property int durationMs: Math.max(0, mediaPlayer.duration)
    readonly property int positionMs: Math.max(0, mediaPlayer.position)
    readonly property real progress: durationMs > 0 ? Math.max(0.0, Math.min(1.0, positionMs / durationMs)) : 0.0

    function formatClock(ms) {
        const totalSec = Math.max(0, Math.floor((ms || 0) / 1000));
        const mins = Math.floor(totalSec / 60);
        const secs = totalSec % 60;
        return mins + ":" + (secs < 10 ? "0" : "") + secs;
    }

    function syncPlayback() {
        if (!active || String(sourceUrl).length === 0) {
            mediaPlayer.stop();
            return;
        }
        if (mediaPlayer.source !== sourceUrl) {
            mediaPlayer.source = sourceUrl;
        }
        mediaPlayer.play();
    }

    onActiveChanged: syncPlayback()
    onSourceUrlChanged: syncPlayback()

    Component.onCompleted: syncPlayback()
    Component.onDestruction: {
        mediaPlayer.stop();
        mediaPlayer.source = "";
    }

    AudioOutput {
        id: audioOut
        muted: playerRoot.muted
        volume: playerRoot.muted ? 0.0 : 0.85
    }

    MediaPlayer {
        id: mediaPlayer
        audioOutput: audioOut
        videoOutput: videoSurface
        loops: MediaPlayer.Infinite

        onErrorOccurred: (error, errorString) => {
            console.warn("[Reticle:TrailerVideoPlayer] Media error:", error, errorString);
            playerRoot.loadFailed();
        }
    }

    VideoOutput {
        id: videoSurface
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
    }

    // Subtle click-to-toggle play/pause surface
    MouseArea {
        id: stageHoverArea
        anchors.fill: parent
        visible: playerRoot.showControls
        enabled: playerRoot.showControls
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (playerRoot.isPlaying) {
                mediaPlayer.pause();
            } else {
                mediaPlayer.play();
            }
        }
    }

    // Subtle bottom gradient scrim strictly behind the transport bar for contrast
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 68
        visible: playerRoot.showControls
        opacity: (stageHoverArea.containsMouse || transportHover.containsMouse || !playerRoot.isPlaying) ? 1.0 : 0.0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.72) }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(180); easing.type: Easing.OutCubic }
        }
    }

    // Floating translucent Apple-style bottom transport bar
    Rectangle {
        id: transportBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 12
        height: 36
        radius: 12
        color: Qt.rgba(12 / 255.0, 12 / 255.0, 15 / 255.0, 0.78)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
        antialiasing: true
        opacity: (stageHoverArea.containsMouse || transportHover.containsMouse || !playerRoot.isPlaying) ? 1.0 : 0.0
        visible: playerRoot.showControls && opacity > 0.01

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(180); easing.type: Easing.OutCubic }
        }

        MouseArea {
            id: transportHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 8
            spacing: 6

            // Play / Pause button (concentric radius 8 = 12 - 4)
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 8
                color: playArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.24)
                    : (playArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                scale: playArea.pressed ? 0.94 : 1.0
                antialiasing: true

                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Shape {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    // Play solid triangle
                    ShapePath {
                        fillColor: !playerRoot.isPlaying ? "#FFFFFF" : "transparent"
                        strokeColor: "transparent"
                        startX: 3.0; startY: 1.8
                        PathLine { x: 10.4; y: 6.0 }
                        PathLine { x: 3.0; y: 10.2 }
                        PathLine { x: 3.0; y: 1.8 }
                    }
                    // Pause twin bars
                    ShapePath {
                        fillColor: playerRoot.isPlaying ? "#FFFFFF" : "transparent"
                        strokeColor: "transparent"
                        startX: 2.2; startY: 2.0
                        PathLine { x: 4.8; y: 2.0 }
                        PathLine { x: 4.8; y: 10.0 }
                        PathLine { x: 2.2; y: 10.0 }
                        PathLine { x: 2.2; y: 2.0 }
                    }
                    ShapePath {
                        fillColor: playerRoot.isPlaying ? "#FFFFFF" : "transparent"
                        strokeColor: "transparent"
                        startX: 7.2; startY: 2.0
                        PathLine { x: 9.8; y: 2.0 }
                        PathLine { x: 9.8; y: 10.0 }
                        PathLine { x: 7.2; y: 10.0 }
                        PathLine { x: 7.2; y: 2.0 }
                    }
                }

                MouseArea {
                    id: playArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (playerRoot.isPlaying) {
                            mediaPlayer.pause();
                        } else {
                            mediaPlayer.play();
                        }
                    }
                }
            }

            // Replay button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 8
                color: replayArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.24)
                    : (replayArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06))
                scale: replayArea.pressed ? 0.94 : 1.0
                antialiasing: true

                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Shape {
                    anchors.centerIn: parent
                    width: 13
                    height: 13
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#F5F5F7"
                        strokeWidth: 1.55
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 6.5; centerY: 6.5
                            radiusX: 4.2; radiusY: 4.2
                            startAngle: -130
                            sweepAngle: 295
                        }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#F5F5F7"
                        strokeWidth: 1.55
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2.0; startY: 4.2
                        PathLine { x: 4.1; y: 4.8 }
                        PathLine { x: 4.6; y: 2.4 }
                    }
                }

                MouseArea {
                    id: replayArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        mediaPlayer.position = 0;
                        mediaPlayer.play();
                    }
                }
            }

            // Interactive timeline scrubber
            Item {
                id: scrubWrap
                Layout.fillWidth: true
                Layout.preferredHeight: 24

                readonly property real effectiveProgress: scrubArea.pressed
                    ? Math.max(0.0, Math.min(1.0, scrubArea.mouseX / Math.max(1, width)))
                    : playerRoot.progress

                Rectangle {
                    id: scrubTrack
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: scrubArea.containsMouse || scrubArea.pressed ? 5 : 3.5
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.22)
                    antialiasing: true

                    Behavior on height { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.max(0, Math.round(parent.width * scrubWrap.effectiveProgress))
                        radius: parent.radius
                        color: "#FFFFFF"
                        antialiasing: true
                    }
                }

                Rectangle {
                    visible: scrubArea.containsMouse || scrubArea.pressed
                    x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * scrubWrap.effectiveProgress - width / 2)))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: "#FFFFFF"
                    antialiasing: true
                }

                MouseArea {
                    id: scrubArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor

                    function seekAt(mx) {
                        if (playerRoot.durationMs <= 0) return;
                        const ratio = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)));
                        mediaPlayer.position = Math.round(ratio * playerRoot.durationMs);
                    }

                    onPressed: mouse => seekAt(mouse.x)
                    onPositionChanged: mouse => {
                        if (pressed) seekAt(mouse.x);
                    }
                }
            }

            // Tabular-numeral timestamp
            Text {
                text: playerRoot.formatClock(playerRoot.positionMs) + " / " + playerRoot.formatClock(playerRoot.durationMs)
                color: Qt.rgba(1, 1, 1, 0.76)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }

            // Mute / Unmute button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 8
                color: muteArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.24)
                    : (muteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06))
                scale: muteArea.pressed ? 0.94 : 1.0
                antialiasing: true

                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                Shape {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    // Speaker cone
                    ShapePath {
                        fillColor: playerRoot.isMuted ? Qt.rgba(1, 1, 1, 0.45) : "#F5F5F7"
                        strokeColor: "transparent"
                        startX: 1.5; startY: 5.0
                        PathLine { x: 4.2; y: 5.0 }
                        PathLine { x: 7.4; y: 2.3 }
                        PathLine { x: 7.4; y: 11.7 }
                        PathLine { x: 4.2; y: 9.0 }
                        PathLine { x: 1.5; y: 9.0 }
                        PathLine { x: 1.5; y: 5.0 }
                    }
                    // Wave arc when unmuted
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: !playerRoot.isMuted ? "#F5F5F7" : "transparent"
                        strokeWidth: 1.4
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 7.8; centerY: 7.0
                            radiusX: 3.4; radiusY: 3.4
                            startAngle: -45
                            sweepAngle: 90
                        }
                    }
                    // Slash when muted
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: playerRoot.isMuted ? Theme.critical : "transparent"
                        strokeWidth: 1.6
                        capStyle: ShapePath.RoundCap
                        startX: 9.4; startY: 4.8
                        PathLine { x: 12.6; y: 9.2 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: playerRoot.isMuted ? Theme.critical : "transparent"
                        strokeWidth: 1.6
                        capStyle: ShapePath.RoundCap
                        startX: 12.6; startY: 4.8
                        PathLine { x: 9.4; y: 9.2 }
                    }
                }

                MouseArea {
                    id: muteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioOut.muted = !audioOut.muted
                }
            }
        }
    }
}
