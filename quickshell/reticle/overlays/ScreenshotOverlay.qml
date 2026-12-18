import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"
import "../services"

Scope {
    id: shotOverlayRoot

    property string activeScreenName: ""

    readonly property string effectiveScreenName: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        if (activeScreenName.length > 0) {
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i] && screens[i].name === activeScreenName) {
                    return activeScreenName;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    function resolveFocusedScreenName() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        const focused = Hyprland.focusedMonitor;
        if (focused && focused.name && focused.name.length > 0) {
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i] && screens[i].name === focused.name) {
                    return focused.name;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    Component.onCompleted: {
        activeScreenName = resolveFocusedScreenName();
    }

    Connections {
        target: ShellState
        function onScreenshotHudOpenChanged() {
            if (ShellState.screenshotHudOpen) {
                shotOverlayRoot.activeScreenName = shotOverlayRoot.resolveFocusedScreenName();
            }
        }
    }

    Connections {
        target: ScreenshotService
        function onPreviewOpenChanged() {
            if (ScreenshotService.previewOpen) {
                shotOverlayRoot.activeScreenName = shotOverlayRoot.resolveFocusedScreenName();
            }
        }
        function onCountdownActiveChanged() {
            if (ScreenshotService.countdownActive) {
                shotOverlayRoot.activeScreenName = shotOverlayRoot.resolveFocusedScreenName();
            }
        }
    }

    // -------------------------------------------------------------------------
    // 1. Caelestia-Style Top-Center Quick Capture Mode Picker HUD
    // -------------------------------------------------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: hudWin

            required property var modelData
            screen: modelData

            property real hudProgress: 0.0

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = shotOverlayRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            readonly property bool showHud: ShellState.screenshotHudOpen
            readonly property bool showCountdown: ScreenshotService.countdownActive && !showHud && isTargetScreen
            readonly property bool hudClosing: !showHud && (hudAnim.running || hudProgress > 0.001)

            // Strictly false when closed so clicks pass through and grim never sees the HUD
            visible: showHud || hudClosing || showCountdown
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "reticle-screenshot-hud"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (showHud && isTargetScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            // When only the countdown pill is visible, do not intercept screen clicks outside it
            mask: Region {
                item: hudWin.showCountdown ? countdownPill : fullMaskRect
            }

            Item {
                id: fullMaskRect
                anchors.fill: parent
            }

            NumberAnimation {
                id: hudAnim
                target: hudWin
                property: "hudProgress"
            }

            function _handleHudOpenChanged() {
                hudAnim.stop();
                if (ShellState.screenshotHudOpen) {
                    hudAnim.to = 1.0;
                    hudAnim.duration = Theme.scaledDuration(180);
                    hudAnim.easing.type = Easing.OutCubic;
                    hudAnim.start();
                    if (hudWin.isTargetScreen) {
                        Qt.callLater(() => {
                            if (ShellState.screenshotHudOpen && hudWin.isTargetScreen) {
                                hudKeyScope.forceActiveFocus();
                            }
                        });
                    }
                } else {
                    hudAnim.to = 0.0;
                    hudAnim.duration = Theme.scaledDuration(120);
                    hudAnim.easing.type = Easing.InCubic;
                    hudAnim.start();
                }
            }

            Component.onCompleted: {
                if (ShellState.screenshotHudOpen) {
                    _handleHudOpenChanged();
                }
            }

            Connections {
                target: ShellState
                function onScreenshotHudOpenChanged() {
                    hudWin._handleHudOpenChanged();
                }
            }

            FocusScope {
                id: hudKeyScope
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (!ShellState.screenshotHudOpen) {
                        return;
                    }
                    if (event.key === Qt.Key_Escape) {
                        ShellState.closeScreenshotHud();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_1 || event.key === Qt.Key_R) {
                        ScreenshotService.captureRegion();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_2 || event.key === Qt.Key_W) {
                        ScreenshotService.captureWindow(false);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_A) {
                        ScreenshotService.captureWindow(true);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_3 || event.key === Qt.Key_F) {
                        ScreenshotService.captureFull(false);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_D) {
                        ScreenshotService.cycleDelay();
                        event.accepted = true;
                    }
                }

                // Click-outside dismiss scrim (transparent so desktop remains crisp for framing)
                MouseArea {
                    anchors.fill: parent
                    enabled: hudWin.showHud
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: ShellState.closeScreenshotHud()
                }

                // Floating Top-Center Obsidian Mode Picker Capsule
                // Concentric geometry: inner button height 36 (r=18) + padding 8 -> capsule height 52 (r=26)
                Rectangle {
                    id: hudCapsule
                    visible: hudWin.isTargetScreen && (hudWin.showHud || hudWin.hudClosing)
                    anchors.top: parent.top
                    anchors.topMargin: 56
                    anchors.horizontalCenter: parent.horizontalCenter

                    width: hudRow.implicitWidth + 16
                    height: 52
                    radius: 26
                    color: Theme.shadeBg
                    border.width: 1
                    border.color: Theme.shadeBorder
                    antialiasing: true

                    opacity: hudWin.hudProgress
                    scale: 0.92 + 0.08 * hudWin.hudProgress
                    transformOrigin: Item.Top

                    MouseArea {
                        anchors.fill: parent
                        enabled: hudWin.showHud
                    }

                    Row {
                        id: hudRow
                        anchors.centerIn: parent
                        spacing: 6

                        // 1. Region Capture Pill
                        HudActionPill {
                            label: "Region"
                            kind: "region"
                            onActivated: ScreenshotService.captureRegion()
                        }

                        // 2. Window Capture Pill (Left-click: pick window, Right-click: active window)
                        HudActionPill {
                            label: "Window"
                            kind: "window"
                            onActivated: ScreenshotService.captureWindow(false)
                            onSecondaryActivated: ScreenshotService.captureWindow(true)
                        }

                        // 3. Full Screen Capture Pill (Left-click: focused monitor, Right-click: all monitors)
                        HudActionPill {
                            label: "Full Screen"
                            kind: "full"
                            onActivated: ScreenshotService.captureFull(false)
                            onSecondaryActivated: ScreenshotService.captureFull(true)
                        }

                        // Whisper-thin vertical divider
                        Item {
                            width: 5
                            height: 36

                            Rectangle {
                                anchors.centerIn: parent
                                width: 1
                                height: 20
                                color: Qt.rgba(1, 1, 1, 0.12)
                            }
                        }

                        // 4. Delay Toggle Pill (Off / 3s / 5s)
                        HudActionPill {
                            label: ScreenshotService.delaySeconds === 0
                                ? "Off"
                                : (ScreenshotService.delaySeconds + "s")
                            kind: "delay"
                            highlighted: ScreenshotService.delaySeconds > 0
                            tabular: true
                            onActivated: ScreenshotService.cycleDelay()
                        }
                    }
                }

                // Minimal Countdown Pill (vanishes 260ms BEFORE grim fires)
                Rectangle {
                    id: countdownPill
                    visible: hudWin.showCountdown
                    anchors.top: parent.top
                    anchors.topMargin: 56
                    anchors.horizontalCenter: parent.horizontalCenter

                    width: countdownRow.implicitWidth + 28
                    height: 44
                    radius: 22
                    color: Theme.shadeBg
                    border.width: 1
                    border.color: Theme.shadeBorder
                    antialiasing: true

                    Row {
                        id: countdownRow
                        anchors.centerIn: parent
                        spacing: 10

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: Theme.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Capturing in " + ScreenshotService.countdownRemaining + "s"
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ScreenshotService.cancelCountdown()
                    }
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // 2. Post-Capture Floating Preview Toast (Bottom-Right Corner, 6s auto-dismiss)
    // -------------------------------------------------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: previewWin

            required property var modelData
            screen: modelData

            property real previewProgress: 0.0
            property real remainingMs: 6000
            readonly property int dismissDurationMs: 6000

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = shotOverlayRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            readonly property bool previewClosing: !ScreenshotService.previewOpen
                && (previewAnim.running || previewProgress > 0.001)

            visible: isTargetScreen && (ScreenshotService.previewOpen || previewClosing)
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                bottom: true
                right: true
            }

            margins {
                bottom: 20
                right: 20
            }

            implicitWidth: 312
            implicitHeight: 244

            WlrLayershell.namespace: "reticle-screenshot-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            NumberAnimation {
                id: previewAnim
                target: previewWin
                property: "previewProgress"
            }

            // 6-second auto-dismiss timer that pauses cleanly while hovered (4Hz low-overhead tick)
            Timer {
                id: autoDismissTimer
                interval: 250
                repeat: true
                running: previewWin.visible
                    && previewWin.isTargetScreen
                    && ScreenshotService.previewOpen
                    && !cardHover.hovered
                onTriggered: {
                    previewWin.remainingMs = Math.max(0, previewWin.remainingMs - interval);
                    if (previewWin.remainingMs <= 0) {
                        ScreenshotService.dismissPreview();
                    }
                }
            }

            function _handlePreviewOpenChanged() {
                previewAnim.stop();
                if (ScreenshotService.previewOpen) {
                    previewWin.remainingMs = previewWin.dismissDurationMs;
                    previewAnim.to = 1.0;
                    previewAnim.duration = Theme.scaledDuration(180);
                    previewAnim.easing.type = Easing.OutCubic;
                    previewAnim.start();
                } else {
                    previewAnim.to = 0.0;
                    previewAnim.duration = Theme.scaledDuration(130);
                    previewAnim.easing.type = Easing.InCubic;
                    previewAnim.start();
                }
            }

            Component.onCompleted: {
                if (ScreenshotService.previewOpen) {
                    _handlePreviewOpenChanged();
                }
            }

            Connections {
                target: ScreenshotService

                function onPreviewOpenChanged() {
                    previewWin._handlePreviewOpenChanged();
                }

                function onLastCaptureRevisionChanged() {
                    if (ScreenshotService.previewOpen) {
                        previewWin.remainingMs = previewWin.dismissDurationMs;
                    }
                }
            }

            // Translucent Obsidian Corner Preview Card
            // Concentric: card radius 20, padding 12 -> inner thumbnail radius 10
            Rectangle {
                id: previewCard
                anchors.fill: parent
                radius: 20
                color: Theme.shadeBg
                border.width: 1
                border.color: Theme.shadeBorder
                antialiasing: true
                clip: true

                opacity: previewWin.previewProgress
                scale: 0.94 + 0.06 * previewWin.previewProgress
                transformOrigin: Item.BottomRight

                HoverHandler {
                    id: cardHover
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    // Rounded Screenshot Thumbnail Frame
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: Qt.rgba(1, 1, 1, 0.06)
                        }

                        Item {
                            id: shotThumbMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: previewWin.visible && shotThumbImg.status === Image.Ready
                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: "#FFFFFF"
                            }
                        }

                        Image {
                            id: shotThumbImg
                            anchors.fill: parent
                            visible: false
                            source: ScreenshotService.lastCaptureUrl
                            asynchronous: true
                            smooth: true
                            mipmap: true
                            cache: false
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 576
                            sourceSize.height: 360
                        }

                        MultiEffect {
                            anchors.fill: parent
                            visible: shotThumbImg.status === Image.Ready
                            source: shotThumbImg
                            maskEnabled: true
                            maskSource: shotThumbMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }

                        // Click thumbnail to open/annotate
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ScreenshotService.annotateLast()
                        }

                        // Subtle dark frosted resolution pill (top-left)
                        Rectangle {
                            visible: ScreenshotService.lastCaptureWidth > 0 && ScreenshotService.lastCaptureHeight > 0
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.margins: 8
                            width: resBadgeText.implicitWidth + 14
                            height: 22
                            radius: 11
                            color: Qt.rgba(0, 0, 0, 0.72)

                            Text {
                                id: resBadgeText
                                anchors.centerIn: parent
                                text: ScreenshotService.lastCaptureWidth + "×" + ScreenshotService.lastCaptureHeight
                                color: Qt.rgba(1, 1, 1, 0.92)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        // Subtle "Copied" badge (bottom-left)
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.margins: 8
                            width: copiedText.implicitWidth + 14
                            height: 20
                            radius: 10
                            color: Qt.rgba(0, 0, 0, 0.72)

                            Text {
                                id: copiedText
                                anchors.centerIn: parent
                                text: "Copied"
                                color: Theme.positive
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }
                        }

                        // Close X button (top-right)
                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 8
                            width: 24
                            height: 24
                            radius: 12
                            color: closePreviewArea.containsMouse
                                ? Qt.rgba(0, 0, 0, 0.88)
                                : Qt.rgba(0, 0, 0, 0.64)

                            Shape {
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    startX: 2; startY: 2
                                    PathLine { x: 8; y: 8 }
                                }
                                ShapePath {
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    startX: 8; startY: 2
                                    PathLine { x: 2; y: 8 }
                                }
                            }

                            MouseArea {
                                id: closePreviewArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ScreenshotService.dismissPreview()
                            }
                        }
                    }

                    // Quick Actions Row (Annotate, Open Folder, Copy Path, Delete)
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        spacing: 6

                        PreviewActionButton {
                            Layout.fillWidth: true
                            label: "Annotate"
                            kind: "annotate"
                            onActivated: ScreenshotService.annotateLast()
                        }

                        PreviewActionButton {
                            Layout.preferredWidth: 36
                            kind: "folder"
                            onActivated: ScreenshotService.openFolder()
                        }

                        PreviewActionButton {
                            Layout.preferredWidth: 36
                            kind: "copypath"
                            onActivated: ScreenshotService.copyPath()
                        }

                        PreviewActionButton {
                            Layout.preferredWidth: 36
                            kind: "delete"
                            destructive: true
                            onActivated: ScreenshotService.deleteLast()
                        }
                    }
                }

                // Whisper-thin auto-dismiss countdown progress strip along bottom edge
                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 2
                    width: parent.width * Math.max(0, Math.min(1, previewWin.remainingMs / previewWin.dismissDurationMs))
                    color: cardHover.hovered ? Qt.rgba(1, 1, 1, 0.32) : Theme.accent
                    opacity: 0.72
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // Root-level inline reusable components (per AGENTS.md QML invariant)
    // -------------------------------------------------------------------------
    component HudActionPill: Rectangle {
        id: pillBtn

        property string label: ""
        property string kind: "region"
        property bool highlighted: false
        property bool tabular: false

        signal activated()
        signal secondaryActivated()

        width: pillContent.implicitWidth + 24
        height: 36
        radius: 18
        antialiasing: true
        transformOrigin: Item.Center

        color: pillArea.pressed
            ? (highlighted ? Theme.accent : Qt.rgba(1, 1, 1, 0.22))
            : (highlighted
                ? Theme.accent
                : (pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)))
        scale: pillArea.pressed ? 0.95 : (pillArea.containsMouse ? 1.02 : 1.0)

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }

        Row {
            id: pillContent
            anchors.centerIn: parent
            spacing: 7

            // SF-style crisp vector icon for each capture mode
            Shape {
                id: hudIconShape
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                readonly property color fg: (pillBtn.highlighted || pillArea.containsMouse)
                    ? "#FFFFFF"
                    : Qt.rgba(0.95, 0.95, 0.97, 0.90)

                // Region viewfinder corners
                ShapePath {
                    strokeColor: pillBtn.kind === "region" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.9
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.2; startY: 5.5
                    PathLine { x: 2.2; y: 2.8 }
                    PathLine { x: 5.5; y: 2.8 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "region" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.9
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 10.5; startY: 2.8
                    PathLine { x: 13.8; y: 2.8 }
                    PathLine { x: 13.8; y: 5.5 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "region" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.9
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.2; startY: 10.5
                    PathLine { x: 2.2; y: 13.2 }
                    PathLine { x: 5.5; y: 13.2 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "region" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.9
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 10.5; startY: 13.2
                    PathLine { x: 13.8; y: 13.2 }
                    PathLine { x: 13.8; y: 10.5 }
                }

                // Window icon (rounded app frame + titlebar line)
                ShapePath {
                    strokeColor: pillBtn.kind === "window" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.2; startY: 3.0
                    PathLine { x: 13.8; y: 3.0 }
                    PathLine { x: 13.8; y: 13.0 }
                    PathLine { x: 2.2; y: 13.0 }
                    PathLine { x: 2.2; y: 3.0 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "window" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.6
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 2.5; startY: 6.2
                    PathLine { x: 13.5; y: 6.2 }
                }

                // Full screen monitor icon
                ShapePath {
                    strokeColor: pillBtn.kind === "full" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.0; startY: 2.6
                    PathLine { x: 14.0; y: 2.6 }
                    PathLine { x: 14.0; y: 11.0 }
                    PathLine { x: 2.0; y: 11.0 }
                    PathLine { x: 2.0; y: 2.6 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "full" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 5.5; startY: 13.6
                    PathLine { x: 10.5; y: 13.6 }
                }

                // Delay timer clock icon
                ShapePath {
                    strokeColor: pillBtn.kind === "delay" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: 8; centerY: 8.6
                        radiusX: 5.2; radiusY: 5.2
                        startAngle: 0; sweepAngle: 360
                    }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "delay" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 8.0; startY: 5.8
                    PathLine { x: 8.0; y: 8.8 }
                    PathLine { x: 10.2; y: 10.0 }
                }
                ShapePath {
                    strokeColor: pillBtn.kind === "delay" ? hudIconShape.fg : "transparent"
                    strokeWidth: 1.8
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 6.2; startY: 2.0
                    PathLine { x: 9.8; y: 2.0 }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pillBtn.label
                color: (pillBtn.highlighted || pillArea.containsMouse)
                    ? "#FFFFFF"
                    : Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: pillBtn.tabular ? ({ "tnum": 1 }) : ({})
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) {
                    pillBtn.secondaryActivated();
                } else {
                    pillBtn.activated();
                }
            }
        }
    }

    component PreviewActionButton: Rectangle {
        id: pBtn

        property string label: ""
        property string kind: "annotate"
        property bool destructive: false

        signal activated()

        Layout.preferredHeight: 34
        radius: 10
        antialiasing: true

        color: pBtnArea.pressed
            ? (destructive ? Theme.critical : Qt.rgba(1, 1, 1, 0.22))
            : (pBtnArea.containsMouse
                ? (destructive ? Theme.critical : Qt.rgba(1, 1, 1, 0.16))
                : Qt.rgba(1, 1, 1, 0.09))
        scale: pBtnArea.pressed ? 0.95 : 1.0

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
        }

        Row {
            anchors.centerIn: parent
            spacing: 6

            Shape {
                id: previewIconShape
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                readonly property color fg: (pBtn.destructive && pBtnArea.containsMouse)
                    ? "#FFFFFF"
                    : Qt.rgba(1, 1, 1, 0.90)

                // Annotate pencil icon
                ShapePath {
                    strokeColor: pBtn.kind === "annotate" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.6
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.5; startY: 11.5
                    PathLine { x: 4.5; y: 11.2 }
                    PathLine { x: 11.5; y: 4.2 }
                    PathLine { x: 9.8; y: 2.5 }
                    PathLine { x: 2.8; y: 9.5 }
                    PathLine { x: 2.5; y: 11.5 }
                }

                // Open folder icon
                ShapePath {
                    strokeColor: pBtn.kind === "folder" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.6
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 2.0; startY: 3.5
                    PathLine { x: 5.5; y: 3.5 }
                    PathLine { x: 7.0; y: 5.0 }
                    PathLine { x: 12.0; y: 5.0 }
                    PathLine { x: 12.0; y: 11.2 }
                    PathLine { x: 2.0; y: 11.2 }
                    PathLine { x: 2.0; y: 3.5 }
                }

                // Copy path overlapping sheets icon
                ShapePath {
                    strokeColor: pBtn.kind === "copypath" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 5.0; startY: 4.5
                    PathLine { x: 11.5; y: 4.5 }
                    PathLine { x: 11.5; y: 11.8 }
                    PathLine { x: 5.0; y: 11.8 }
                    PathLine { x: 5.0; y: 4.5 }
                }
                ShapePath {
                    strokeColor: pBtn.kind === "copypath" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 3.0; startY: 9.5
                    PathLine { x: 2.5; y: 9.5 }
                    PathLine { x: 2.5; y: 2.4 }
                    PathLine { x: 9.0; y: 2.4 }
                    PathLine { x: 9.0; y: 3.0 }
                }

                // Delete trash icon
                ShapePath {
                    strokeColor: pBtn.kind === "delete" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 2.6; startY: 4.0
                    PathLine { x: 11.4; y: 4.0 }
                }
                ShapePath {
                    strokeColor: pBtn.kind === "delete" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    startX: 5.2; startY: 2.3
                    PathLine { x: 8.8; y: 2.3 }
                }
                ShapePath {
                    strokeColor: pBtn.kind === "delete" ? previewIconShape.fg : "transparent"
                    strokeWidth: 1.5
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: 3.8; startY: 4.2
                    PathLine { x: 4.4; y: 11.6 }
                    PathLine { x: 9.6; y: 11.6 }
                    PathLine { x: 10.2; y: 4.2 }
                }
            }

            Text {
                visible: pBtn.label.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: pBtn.label
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: pBtnArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pBtn.activated()
        }
    }
}
