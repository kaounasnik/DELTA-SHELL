import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtMultimedia
import Qt5Compat.GraphicalEffects
import "../../core"
import "../../components"
import "../../services"

Item {
    id: videoIsland

    // Standard Delta Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.critical // #FF453A
    readonly property color idleCameraGreen: Theme.positive // #30D158
    readonly property bool isRecording: RecordingService.videoRecording
    readonly property bool isPaused: RecordingService.videoPaused
    readonly property bool isFinalizing: RecordingService.videoFinalizing
    readonly property bool isActivelyRecording: isRecording && !isPaused

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 420;
        if (stage === "extended") return 288;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 224;
        if (stage === "extended") return 60;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        if (stage === "expanded") {
            RecordingService.ensurePhotoDir();
        }
    }

    function toggleRecording() {
        if (RecordingService.videoFinalizing) {
            return;
        }
        if (RecordingService.videoRecording) {
            RecordingService.stopVideoRecording();
        } else {
            RecordingService.startVideoRecording();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Green Video Camera idle -> Breathing Red Circle)
    // =========================================================================
    Item {
        id: minimalView
        visible: videoIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: videoIsland.isRecording
                ? Theme.accentSurface(videoIsland.accent, 0.14)
                : Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            // Idle: crisp SF-Symbol solid video camera in light green (#30D158)
            VideoCameraIcon {
                anchors.centerIn: parent
                visible: !videoIsland.isRecording
                iconSize: 18
                iconColor: videoIsland.idleCameraGreen
            }

            // Recording: smooth breathing red circle (#FF453A); steady muted red when paused
            Rectangle {
                id: minimalRecDot
                anchors.centerIn: parent
                visible: videoIsland.isRecording
                width: 13
                height: 13
                radius: width / 2
                color: videoIsland.accent
                opacity: videoIsland.isPaused ? 0.52 : 1.0
                scale: videoIsland.isPaused ? 0.90 : 1.0
                antialiasing: true
                transformOrigin: Item.Center

                SequentialAnimation {
                    running: videoIsland.stage === "minimal" && videoIsland.isActivelyRecording
                    loops: Animation.Infinite
                    onRunningChanged: {
                        if (!running) {
                            minimalRecDot.opacity = videoIsland.isPaused ? 0.52 : 1.0;
                            minimalRecDot.scale = videoIsland.isPaused ? 0.90 : 1.0;
                        }
                    }

                    ParallelAnimation {
                        NumberAnimation {
                            target: minimalRecDot
                            property: "opacity"
                            from: 1.0
                            to: 0.38
                            duration: 780
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            target: minimalRecDot
                            property: "scale"
                            from: 1.0
                            to: 0.84
                            duration: 780
                            easing.type: Easing.InOutSine
                        }
                    }
                    ParallelAnimation {
                        NumberAnimation {
                            target: minimalRecDot
                            property: "opacity"
                            from: 0.38
                            to: 1.0
                            duration: 780
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            target: minimalRecDot
                            property: "scale"
                            from: 0.84
                            to: 1.0
                            duration: 780
                            easing.type: Easing.InOutSine
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 288x60 matching Voice Rec rhythm)
    // =========================================================================
    Item {
        id: extendedView
        visible: videoIsland.stage === "extended"
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 10
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 12

            // Left / Center: Breathing red dot + tabular timer over subtle SCREEN RECORDING label
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                Row {
                    spacing: 8

                    // Breathing red dot (pulses while recording, static/dim when idle or paused)
                    Rectangle {
                        id: extRecDot
                        anchors.verticalCenter: parent.verticalCenter
                        width: 10
                        height: 10
                        radius: 5
                        color: videoIsland.accent
                        opacity: videoIsland.isRecording
                            ? (videoIsland.isPaused ? 0.52 : 1.0)
                            : 0.36
                        scale: 1.0
                        antialiasing: true
                        transformOrigin: Item.Center

                        SequentialAnimation {
                            running: videoIsland.stage === "extended" && videoIsland.isActivelyRecording
                            loops: Animation.Infinite
                            onRunningChanged: {
                                if (!running) {
                                    extRecDot.opacity = videoIsland.isRecording
                                        ? (videoIsland.isPaused ? 0.52 : 1.0)
                                        : 0.36;
                                    extRecDot.scale = 1.0;
                                }
                            }

                            ParallelAnimation {
                                NumberAnimation {
                                    target: extRecDot
                                    property: "opacity"
                                    from: 1.0
                                    to: 0.34
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    target: extRecDot
                                    property: "scale"
                                    from: 1.0
                                    to: 0.84
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                            }
                            ParallelAnimation {
                                NumberAnimation {
                                    target: extRecDot
                                    property: "opacity"
                                    from: 0.34
                                    to: 1.0
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    target: extRecDot
                                    property: "scale"
                                    from: 0.84
                                    to: 1.0
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }
                    }

                    // Live tabular recording time counter
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: RecordingService.videoFormatted
                        color: videoIsland.isRecording ? "#F5F5F7" : "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.scaledDuration(160)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // Crisp subtle SCREEN RECORDING micro-label directly underneath
                Text {
                    text: videoIsland.isPaused ? "SCREEN RECORDING · PAUSED" : "SCREEN RECORDING"
                    color: videoIsland.isActivelyRecording ? "#F5F5F7" : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.7
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // Far Right: Matching red square inside white ring Capture / Stop button
            CaptureRingButton {
                Layout.alignment: Qt.AlignVCenter
                buttonSize: 40
                recording: videoIsland.isRecording
                disabled: videoIsland.isFinalizing
                onTriggered: videoIsland.toggleRecording()
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (420x224 — Live Camera Preview + Controls)
    // =========================================================================
    Item {
        id: expandedView
        visible: videoIsland.stage === "expanded"
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.topMargin: 6
            anchors.bottomMargin: 8
            spacing: 16

            // -----------------------------------------------------------------
            // LEFT PANE: Live Camera Preview (148x148) + Inline Camera Selector
            // Strictly loaded via Loader ONLY while stage === "expanded"
            // -----------------------------------------------------------------
            Loader {
                id: cameraPaneLoader
                Layout.preferredWidth: 156
                Layout.fillHeight: true
                active: videoIsland.stage === "expanded"
                sourceComponent: cameraPaneComponent
            }

            // -----------------------------------------------------------------
            // RIGHT PANE: 3-Button Action Row + Live Tabular Recording Timer
            // -----------------------------------------------------------------
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 18

                    // 3-Button Horizontal Action Row: Pause | Capture | Photo Shutter
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 14

                        // 1. Left — Pause / Resume Recording Button
                        FrostedActionButton {
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 44
                            enabled: videoIsland.isRecording && !videoIsland.isFinalizing
                            toggled: videoIsland.isPaused
                            toggledAccent: Theme.amber
                            onTriggered: RecordingService.toggleVideoPause()

                            // Pause twin bars when actively recording; Play triangle when paused
                            Row {
                                anchors.centerIn: parent
                                visible: !videoIsland.isPaused
                                spacing: 3.5

                                Rectangle {
                                    width: 3.6
                                    height: 14
                                    radius: 1.6
                                    color: "#F5F5F7"
                                    antialiasing: true
                                }
                                Rectangle {
                                    width: 3.6
                                    height: 14
                                    radius: 1.6
                                    color: "#F5F5F7"
                                    antialiasing: true
                                }
                            }

                            Shape {
                                visible: videoIsland.isPaused
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: 1
                                width: 16
                                height: 16
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    fillColor: "#FFFFFF"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.4
                                    joinStyle: ShapePath.RoundJoin
                                    capStyle: ShapePath.RoundCap

                                    startX: 3.2
                                    startY: 2.2
                                    PathLine { x: 13.4; y: 8.0 }
                                    PathLine { x: 3.2; y: 13.8 }
                                    PathLine { x: 3.2; y: 2.2 }
                                }
                            }
                        }

                        // 2. Middle — Prominent Red Square inside White Ring Capture Button
                        CaptureRingButton {
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 54
                            recording: videoIsland.isRecording
                            disabled: videoIsland.isFinalizing
                            onTriggered: videoIsland.toggleRecording()
                        }

                        // 3. Right — Photo Camera Shutter Button (works recording or idle)
                        FrostedActionButton {
                            id: shutterBtn
                            anchors.verticalCenter: parent.verticalCenter
                            buttonSize: 44
                            enabled: cameraPaneLoader.active
                                && cameraPaneLoader.item !== null
                                && cameraPaneLoader.item.canSnapPhoto
                            brightFrosted: true
                            onTriggered: {
                                if (cameraPaneLoader.active && cameraPaneLoader.item) {
                                    cameraPaneLoader.item.capturePhoto();
                                }
                            }

                            // SF-Symbol style Still Camera silhouette
                            Shape {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                // Camera body + top viewfinder hump
                                ShapePath {
                                    fillColor: "#FFFFFF"
                                    strokeColor: "transparent"
                                    strokeWidth: 0

                                    // Rounded camera body with integrated top trapezoid bump
                                    startX: 2.2
                                    startY: 7.4
                                    PathArc { x: 4.2; y: 5.4; radiusX: 2.0; radiusY: 2.0; direction: PathArc.Clockwise }
                                    PathLine { x: 6.4; y: 5.4 }
                                    PathLine { x: 7.5; y: 3.6 }
                                    PathLine { x: 12.5; y: 3.6 }
                                    PathLine { x: 13.6; y: 5.4 }
                                    PathLine { x: 15.8; y: 5.4 }
                                    PathArc { x: 17.8; y: 7.4; radiusX: 2.0; radiusY: 2.0; direction: PathArc.Clockwise }
                                    PathLine { x: 17.8; y: 14.8 }
                                    PathArc { x: 15.8; y: 16.8; radiusX: 2.0; radiusY: 2.0; direction: PathArc.Clockwise }
                                    PathLine { x: 4.2; y: 16.8 }
                                    PathArc { x: 2.2; y: 14.8; radiusX: 2.0; radiusY: 2.0; direction: PathArc.Clockwise }
                                    PathLine { x: 2.2; y: 7.4 }
                                }

                                // Lens ring cutout (pure dark well)
                                ShapePath {
                                    fillColor: "#0A0A0C"
                                    strokeColor: "transparent"
                                    strokeWidth: 0
                                    PathAngleArc {
                                        centerX: 10.0
                                        centerY: 11.1
                                        radiusX: 3.6
                                        radiusY: 3.6
                                        startAngle: 0
                                        sweepAngle: 360
                                        moveToStart: true
                                    }
                                }

                                // Inner lens glass
                                ShapePath {
                                    fillColor: "#FFFFFF"
                                    strokeColor: "transparent"
                                    strokeWidth: 0
                                    PathAngleArc {
                                        centerX: 10.0
                                        centerY: 11.1
                                        radiusX: 2.0
                                        radiusY: 2.0
                                        startAngle: 0
                                        sweepAngle: 360
                                        moveToStart: true
                                    }
                                }
                            }
                        }
                    }

                    // Live Tabular Recording Time Counter directly beneath the 3 buttons
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        Rectangle {
                            id: expRecDot
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: videoIsland.accent
                            opacity: videoIsland.isRecording
                                ? (videoIsland.isPaused ? 0.50 : 1.0)
                                : 0.30
                            antialiasing: true

                            SequentialAnimation {
                                running: videoIsland.stage === "expanded" && videoIsland.isActivelyRecording
                                loops: Animation.Infinite
                                onRunningChanged: {
                                    if (!running) {
                                        expRecDot.opacity = videoIsland.isRecording
                                            ? (videoIsland.isPaused ? 0.50 : 1.0)
                                            : 0.30;
                                    }
                                }

                                NumberAnimation {
                                    target: expRecDot
                                    property: "opacity"
                                    from: 1.0
                                    to: 0.32
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    target: expRecDot
                                    property: "opacity"
                                    from: 0.32
                                    to: 1.0
                                    duration: 780
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: RecordingService.videoFormatted
                            color: videoIsland.isRecording ? "#F5F5F7" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 22
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.scaledDuration(160)
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // CONDITIONAL CAMERA COMPONENT (INSTANTIATED STRICTLY WHILE EXPANDED)
    // =========================================================================
    Component {
        id: cameraPaneComponent

        Item {
            id: camPane

            property int selectedIndex: 0
            property bool drawerOpen: false
            property bool pendingPhotoCapture: false
            property string lastPhotoFileName: ""

            readonly property var cameras: mediaDevices.videoInputs
            readonly property int cameraCount: cameras ? cameras.length : 0
            readonly property bool hasCamera: cameraCount > 0
            readonly property int safeIndex: hasCamera
                ? Math.max(0, Math.min(cameraCount - 1, selectedIndex))
                : -1
            readonly property var activeCameraDevice: safeIndex >= 0
                ? cameras[safeIndex]
                : mediaDevices.defaultVideoInput
            readonly property string activeCameraLabel: {
                if (!hasCamera || !activeCameraDevice) {
                    return "No Camera";
                }
                const desc = String(activeCameraDevice.description || "").trim();
                return desc.length > 0 ? desc : ("Camera " + (safeIndex + 1));
            }
            readonly property bool canSnapPhoto: hasCamera && imgCapture.readyForCapture

            function syncDefaultCamera() {
                if (!hasCamera) {
                    selectedIndex = 0;
                    return;
                }
                const defDev = mediaDevices.defaultVideoInput;
                if (defDev && defDev.id) {
                    for (let i = 0; i < cameras.length; ++i) {
                        if (cameras[i] && cameras[i].id === defDev.id) {
                            selectedIndex = i;
                            return;
                        }
                    }
                }
                selectedIndex = 0;
            }

            function executePhotoCapture() {
                if (!canSnapPhoto) {
                    return;
                }
                const target = RecordingService.buildPhotoTarget();
                lastPhotoFileName = target.fileName;
                shutterFlashAnim.restart();
                imgCapture.captureToFile(target.path);
            }

            function capturePhoto() {
                if (!canSnapPhoto) {
                    return;
                }
                if (RecordingService.photoDirReady) {
                    executePhotoCapture();
                } else {
                    pendingPhotoCapture = true;
                    RecordingService.ensurePhotoDir();
                }
            }

            Component.onCompleted: {
                syncDefaultCamera();
                RecordingService.ensurePhotoDir();
            }

            Component.onDestruction: {
                cam.stop();
                cam.active = false;
            }

            Connections {
                target: RecordingService
                function onPhotoDirEnsured() {
                    if (camPane.pendingPhotoCapture) {
                        camPane.pendingPhotoCapture = false;
                        camPane.executePhotoCapture();
                    }
                }
            }

            MediaDevices {
                id: mediaDevices
                onVideoInputsChanged: {
                    if (camPane.selectedIndex >= mediaDevices.videoInputs.length) {
                        camPane.syncDefaultCamera();
                    }
                }
            }

            Camera {
                id: cam
                cameraDevice: camPane.activeCameraDevice
                active: camPane.hasCamera
            }

            ImageCapture {
                id: imgCapture
                onImageSaved: (requestId, filePath) => {
                    const idx = filePath.lastIndexOf("/");
                    const savedName = idx >= 0 ? filePath.slice(idx + 1) : (camPane.lastPhotoFileName || filePath);
                    RecordingService.notifyPhotoSaved(savedName);
                }
                onErrorOccurred: (requestId, error, message) => {
                    console.warn("[Delta:VideoRec] Photo capture error:", message);
                }
            }

            CaptureSession {
                camera: cam
                imageCapture: imgCapture
                videoOutput: videoOut
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                // Rounded-square Live Camera Preview (148x148, concentric radius 16)
                Item {
                    id: previewBox
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 148
                    Layout.preferredHeight: 148

                    // Dark neutral well behind live feed / fallback
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.06)
                        antialiasing: true
                    }

                    // Rounded-square alpha mask for VideoOutput
                    Rectangle {
                        id: previewMask
                        anchors.fill: parent
                        radius: 16
                        visible: false
                        layer.enabled: true
                        antialiasing: true
                    }

                    // Hardware-accelerated live camera stream clipped smoothly to rounded square
                    Item {
                        anchors.fill: parent
                        visible: camPane.hasCamera
                        layer.enabled: true
                        layer.smooth: true
                        layer.effect: OpacityMask {
                            maskSource: previewMask
                        }

                        VideoOutput {
                            id: videoOut
                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectCrop
                        }
                    }

                    // Clean fallback when no webcam is connected
                    Column {
                        anchors.centerIn: parent
                        visible: !camPane.hasCamera
                        spacing: 8

                        VideoCameraIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconSize: 26
                            iconColor: Qt.rgba(1, 1, 1, 0.30)
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No Camera Detected"
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }
                    }

                    // Crisp 120ms white shutter-flash feedback overlay
                    Rectangle {
                        id: shutterFlash
                        anchors.fill: parent
                        radius: 16
                        color: "#FFFFFF"
                        opacity: 0.0
                        antialiasing: true

                        SequentialAnimation {
                            id: shutterFlashAnim
                            PropertyAction { target: shutterFlash; property: "opacity"; value: 0.85 }
                            NumberAnimation {
                                target: shutterFlash
                                property: "opacity"
                                from: 0.85
                                to: 0.0
                                duration: 120
                                easing.type: Easing.OutQuad
                            }
                        }
                    }

                    // Wayland-safe inline collapsible camera picker drawer (slides up cleanly inside preview)
                    Rectangle {
                        id: cameraDrawer
                        z: 10
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 4
                        radius: 12
                        color: Qt.rgba(0.05, 0.05, 0.07, 0.94)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.14)
                        clip: true
                        antialiasing: true

                        readonly property int targetDrawerH: Math.min(126, camPane.cameraCount * 28 + 8)
                        height: camPane.drawerOpen && camPane.hasCamera ? targetDrawerH : 0
                        opacity: camPane.drawerOpen && camPane.hasCamera ? 1.0 : 0.0
                        visible: height > 1

                        Behavior on height {
                            NumberAnimation {
                                duration: Theme.scaledDuration(180)
                                easing.type: Easing.OutExpo
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.scaledDuration(140)
                                easing.type: Easing.OutCubic
                            }
                        }

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 4
                            contentWidth: width
                            contentHeight: camListCol.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Column {
                                id: camListCol
                                width: parent.width
                                spacing: 2

                                Repeater {
                                    model: camPane.cameras

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index

                                        readonly property bool selected: index === camPane.safeIndex
                                        readonly property string label: {
                                            const d = modelData && modelData.description ? String(modelData.description).trim() : "";
                                            return d.length > 0 ? d : ("Camera " + (index + 1));
                                        }

                                        width: camListCol.width
                                        height: 26
                                        radius: 8
                                        color: selected
                                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.24)
                                            : (camItemArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                                        antialiasing: true

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 6

                                            Rectangle {
                                                Layout.alignment: Qt.AlignVCenter
                                                width: 6
                                                height: 6
                                                radius: 3
                                                color: selected ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.24)
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                Layout.alignment: Qt.AlignVCenter
                                                text: label
                                                color: selected ? "#FFFFFF" : "#D1D1D6"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: selected ? Font.DemiBold : Font.Normal
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        MouseArea {
                                            id: camItemArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.LeftButton
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                camPane.selectedIndex = index;
                                                camPane.drawerOpen = false;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Inline Select Camera trigger pill directly underneath preview
                Rectangle {
                    id: cameraSelectorPill
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 148
                    Layout.preferredHeight: 28
                    radius: 14
                    antialiasing: true
                    color: {
                        if (!camPane.hasCamera) return Qt.rgba(1, 1, 1, 0.05);
                        if (camPane.drawerOpen) return Qt.rgba(1, 1, 1, 0.18);
                        if (selectorArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
                        return selectorArea.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.09);
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: camPane.activeCameraLabel
                            color: camPane.hasCamera ? "#F5F5F7" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        // Clean vector chevron (rotates smoothly when inline drawer opens)
                        Shape {
                            visible: camPane.hasCamera
                            Layout.alignment: Qt.AlignVCenter
                            width: 10
                            height: 10
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            rotation: camPane.drawerOpen ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(160)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(1, 1, 1, 0.72)
                                strokeWidth: 1.7
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                startX: 2.0
                                startY: 3.5
                                PathLine { x: 5.0; y: 6.8 }
                                PathLine { x: 8.0; y: 3.5 }
                            }
                        }
                    }

                    MouseArea {
                        id: selectorArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: camPane.hasCamera
                        acceptedButtons: Qt.LeftButton
                        cursorShape: camPane.hasCamera ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: camPane.drawerOpen = !camPane.drawerOpen
                    }
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE APPLE HIG BUTTON PRIMITIVES
    // =========================================================================
    component CaptureRingButton: Item {
        id: capBtn

        property int buttonSize: 40
        property bool recording: false
        property bool disabled: false

        signal triggered()

        implicitWidth: buttonSize
        implicitHeight: buttonSize
        width: buttonSize
        height: buttonSize

        opacity: disabled ? 0.45 : 1.0
        scale: (!disabled && capArea.pressed) ? 0.92 : ((!disabled && capArea.containsMouse) ? 1.04 : 1.0)
        transformOrigin: Item.Center

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(130)
                easing.type: Easing.OutCubic
            }
        }

        // Crisp outer white ring
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: (!capBtn.disabled && capArea.pressed)
                ? Qt.rgba(1, 1, 1, 0.10)
                : ((!capBtn.disabled && capArea.containsMouse) ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
            border.width: capBtn.buttonSize >= 50 ? 2.8 : 2.5
            border.color: (!capBtn.disabled && capArea.containsMouse) ? "#FFFFFF" : "#F5F5F7"
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(130)
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Prominent red rounded square inside the white ring
        Rectangle {
            anchors.centerIn: parent
            readonly property real readySide: Math.round(capBtn.buttonSize * 0.44)
            readonly property real activeSide: Math.round(capBtn.buttonSize * 0.37)

            width: capBtn.recording ? activeSide : readySide
            height: capBtn.recording ? activeSide : readySide
            radius: capBtn.recording ? Math.max(3.5, activeSide * 0.24) : Math.max(4.5, readySide * 0.28)
            color: (!capBtn.disabled && capArea.pressed)
                ? Qt.darker(Theme.critical, 1.12)
                : ((!capBtn.disabled && capArea.containsMouse) ? Qt.lighter(Theme.critical, 1.06) : Theme.critical)
            antialiasing: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutExpo
                }
            }
            Behavior on height {
                NumberAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutExpo
                }
            }
            Behavior on radius {
                NumberAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutExpo
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(120)
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            id: capArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: !capBtn.disabled
            acceptedButtons: Qt.LeftButton
            cursorShape: capBtn.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: capBtn.triggered()
        }
    }

    component FrostedActionButton: Rectangle {
        id: actBtn

        property int buttonSize: 44
        property bool toggled: false
        property color toggledAccent: Theme.amber
        property bool brightFrosted: false

        signal triggered()

        implicitWidth: buttonSize
        implicitHeight: buttonSize
        width: buttonSize
        height: buttonSize
        radius: buttonSize / 2
        antialiasing: true
        transformOrigin: Item.Center

        opacity: enabled ? 1.0 : 0.36
        scale: (enabled && actArea.pressed) ? 0.92 : ((enabled && actArea.containsMouse) ? 1.05 : 1.0)

        color: {
            if (toggled) {
                if (actArea.pressed) return Qt.darker(toggledAccent, 1.10);
                return actArea.containsMouse ? Qt.lighter(toggledAccent, 1.06) : toggledAccent;
            }
            const baseA = brightFrosted ? 0.14 : 0.10;
            const hoverA = brightFrosted ? 0.24 : 0.18;
            const pressA = brightFrosted ? 0.30 : 0.24;
            if (!enabled) return Qt.rgba(1, 1, 1, 0.08);
            if (actArea.pressed) return Qt.rgba(1, 1, 1, pressA);
            return actArea.containsMouse ? Qt.rgba(1, 1, 1, hoverA) : Qt.rgba(1, 1, 1, baseA);
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(150)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(130)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.scaledDuration(150)
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            id: actArea
            anchors.fill: parent
            hoverEnabled: true
            enabled: actBtn.enabled
            acceptedButtons: Qt.LeftButton
            cursorShape: actBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: actBtn.triggered()
        }
    }
}
