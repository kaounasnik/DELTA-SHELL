import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import "../../core"
import "../../components"
import "../../services"

Item {
    id: card

    required property string itemUid
    required property string islandId
    property string forcedStage: "extended"
    property real itemScale: 1.0
    property bool boardActive: false
    property bool editMode: true
    property Item canvasRef: null
    property var hostWindowRef: null
    property bool isTopMost: false

    signal dragStarted(string uid)
    signal dragEnded(string uid)
    signal moved(string uid, real newX, real newY, bool commit)
    signal resizeStarted(string uid)
    signal resizeEnded(string uid)
    signal scaleChangeRequested(string uid, real nextScale)
    signal stageChangeRequested(string uid, string nextStage)
    signal removeRequested(string uid)
    signal activated(string uid)

    readonly property var meta: IslandRegistry.get(islandId)
    readonly property var supportedStages: HomeProfilesService.supportedStagesFor(islandId)
    readonly property string resolvedStage: HomeProfilesService.normalizeStage(islandId, forcedStage)
    readonly property bool isActionOrToggle: meta !== null
        && (meta.controlCenterOnly === true || meta.islandType === "action" || meta.islandType === "toggle")
    readonly property bool isToggle: meta !== null && meta.islandType === "toggle"
    readonly property bool hasComponent: meta !== null && !isActionOrToggle && String(meta.componentUrl || "").length > 0
    readonly property bool canScale: !isActionOrToggle && (resolvedStage === "extended" || resolvedStage === "expanded")

    readonly property bool toggleActive: {
        if (islandId === "autorotate") return AutoRotateService.enabled;
        if (islandId === "tray") return ShellState.trayEnabled;
        if (islandId === "auto-hide-bar") return ShellState.autoHideBar;
        return false;
    }

    readonly property color accentColor: {
        if (islandLoader.active && islandLoader.item && islandLoader.item["dynamicAccent"] !== undefined) {
            return islandLoader.item.dynamicAccent;
        }
        if (islandId === "media") return MediaService.coverAccent;
        if (islandId === "weather" && WeatherService.hasData) return WeatherService.current.accentColor;
        return IslandRegistry.accentColor(islandId);
    }

    // Concentric padding per stage
    readonly property int padH: isActionOrToggle ? 0 : (resolvedStage === "expanded" ? 14 : (resolvedStage === "extended" ? 12 : 10))
    readonly property int padV: isActionOrToggle ? 0 : (resolvedStage === "expanded" ? 12 : (resolvedStage === "extended" ? 10 : 8))

    // Guarded island implicit dimensions (never dereferences .item unless active === true)
    readonly property int fallbackW: {
        if (isActionOrToggle) return 54;
        if (resolvedStage === "expanded") return Theme.islandExpandedWidth;
        if (resolvedStage === "extended") return Theme.islandExtendedWidth;
        return Math.max(Theme.islandMinimalSize, IslandRegistry.minimalWidthFor(islandId));
    }
    readonly property int fallbackH: {
        if (isActionOrToggle) return 54;
        if (resolvedStage === "expanded") return Theme.islandExpandedHeight;
        if (resolvedStage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    readonly property int contentW: {
        if (isActionOrToggle) return 54;
        if (islandLoader.active && islandLoader.item) {
            if (resolvedStage === "minimal") {
                if (typeof islandLoader.item.dockedMinimalWidth === "number" && islandLoader.item.dockedMinimalWidth > 0) {
                    return Math.ceil(islandLoader.item.dockedMinimalWidth);
                }
                if (islandId === "media") return MediaService.isSpotify ? 72 : Theme.islandMinimalSize;
                if (islandId === "timer") return TimerService.swMinimalWidth;
                if (islandId === "countdown") return TimerService.cdMinimalWidth;
            }
            const iw = Math.ceil(islandLoader.item.implicitWidth);
            if (iw > 0) return iw;
        }
        return fallbackW;
    }

    readonly property int contentH: {
        if (isActionOrToggle) return 54;
        if (islandLoader.active && islandLoader.item) {
            if (resolvedStage === "minimal") return Theme.islandMinimalSize;
            const ih = Math.ceil(islandLoader.item.implicitHeight);
            if (ih > 0) return ih;
        }
        return fallbackH;
    }

    readonly property int pillW: isActionOrToggle ? 54 : (contentW + padH * 2)
    readonly property int pillH: isActionOrToggle ? 54 : (contentH + padV * 2)

    readonly property int pillRadius: {
        if (isActionOrToggle || resolvedStage === "minimal") {
            return Math.round(pillH / 2);
        }
        if (resolvedStage === "extended"
            && (islandId === "pomodoro" || islandId === "voicerec" || islandId === "clock" || islandId === "iss")) {
            return Math.round(pillH / 2);
        }
        return resolvedStage === "expanded" ? 26 : 22;
    }

    property bool dragging: false
    property bool resizing: false
    property real liveScale: 1.0
    readonly property real effectiveScale: canScale
        ? HomeProfilesService.normalizeScale(resizing ? liveScale : itemScale, resolvedStage)
        : 1.0
    property real animatedScale: effectiveScale
    Behavior on animatedScale {
        enabled: !card.resizing && card.canScale
        NumberAnimation {
            id: scaleAnim
            duration: Theme.scaledDuration(220)
            easing.type: Easing.OutExpo
        }
    }

    readonly property int scaledPillW: Math.round(pillW * effectiveScale)
    readonly property int scaledPillH: Math.round(pillH * effectiveScale)
    readonly property int visualPillW: Math.round(pillW * animatedScale)
    readonly property int visualPillH: Math.round(pillH * animatedScale)
    readonly property int scaledPillRadius: Math.min(Math.round(visualPillH / 2), Math.round(pillRadius * animatedScale))
    readonly property bool isCustomScale: canScale && Math.abs(effectiveScale - 1.0) >= 0.005

    property bool hoveredAny: cardHover.hovered
        || (editMode && (toolbarHover.hovered || bridgeHover.hovered || resizeHandleHover.hovered || resizeArea.containsMouse))

    implicitWidth: visualPillW
    implicitHeight: visualPillH
    width: visualPillW
    height: visualPillH
    scale: (editMode && dragging) ? 1.02 : 1.0
    z: (editMode && (dragging || resizing)) ? 120 : (hoveredAny ? 80 : (isTopMost ? 40 : 10))

    Behavior on width {
        enabled: card.editMode && !card.dragging && !card.resizing && !scaleAnim.running
        NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutCubic }
    }
    Behavior on height {
        enabled: card.editMode && !card.dragging && !card.resizing && !scaleAnim.running
        NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
    }

    function triggerActionOrToggle() {
        if (islandId === "autorotate") {
            AutoRotateService.toggle();
            return;
        }
        if (islandId === "tray") {
            ShellState.toggleTray();
            return;
        }
        if (islandId === "auto-hide-bar") {
            ShellState.toggleAutoHideBar();
            return;
        }
        if (IslandRegistry.isAction(islandId)) {
            ShellState.triggerActionIsland(islandId);
            return;
        }
        if (resolvedStage === "minimal") {
            if (islandId === "dnd") {
                NotifService.toggleDnd();
                return;
            }
            if (islandId === "kbdlayout") {
                HyprlandService.cycleKeyboardLayout();
                return;
            }
            if (islandId === "airplane") {
                AirplaneService.toggle();
                return;
            }
            if (islandId === "idle-inhibitor") {
                IdleInhibitorService.toggle();
                return;
            }
            if (islandId === "bluetooth") {
                BluetoothService.openManager();
                return;
            }
            if (islandLoader.active && islandLoader.item && typeof islandLoader.item.onMinimalClick === "function") {
                islandLoader.item.onMinimalClick();
            }
        }
    }

    // =========================================================================
    // LIVE ISLAND LAZY LOADER (ZERO IDLE CPU WHEN SETTINGS CLOSED / OTHER TAB)
    // =========================================================================
    LazyLoader {
        id: islandLoader
        activeAsync: card.boardActive && card.hasComponent
        source: card.meta ? String(card.meta.componentUrl || "") : ""

        onActiveChanged: {
            if (active && item) {
                if (item["suppressLiveToast"] !== undefined) {
                    item.suppressLiveToast = true;
                }
                if (item["hostedInSettings"] !== undefined) {
                    item.hostedInSettings = true;
                }
                item.stage = card.resolvedStage;
                item.detached = true;
                item.windowRef = card.hostWindowRef;
                item.parent = islandMount;
                item.anchors.fill = islandMount;
            }
        }
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "stage"
        value: card.resolvedStage
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "detached"
        value: true
    }

    Binding {
        when: islandLoader.active
        target: islandLoader.active ? islandLoader.item : null
        property: "windowRef"
        value: card.hostWindowRef
    }

    Binding {
        when: islandLoader.active && islandLoader.item && islandLoader.item["hostedInSettings"] !== undefined
        target: (islandLoader.active && islandLoader.item && islandLoader.item["hostedInSettings"] !== undefined)
            ? islandLoader.item
            : null
        property: "hostedInSettings"
        value: true
    }

    // Listen for islands that request an in-place hosted stage change (e.g. Countdown, Flights, VoiceRec)
    Connections {
        target: (islandLoader.active && islandLoader.item && typeof islandLoader.item.hostedStageChangeRequested === "function")
            ? islandLoader.item
            : null
        ignoreUnknownSignals: true

        function onHostedStageChangeRequested(nextStage) {
            card.stageChangeRequested(card.itemUid, nextStage);
        }
    }

    // Non-stealing hover & press observers
    HoverHandler {
        id: cardHover
    }

    TapHandler {
        acceptedButtons: Qt.LeftButton
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onPressedChanged: {
            if (pressed) {
                card.activated(card.itemUid);
            }
        }
    }

    // =========================================================================
    // PURE #000000 DYNAMIC ISLAND PILL FRAME (1px rgba(255,255,255,0.12) RIM)
    // =========================================================================
    Rectangle {
        id: pillFrame
        anchors.fill: parent
        radius: card.scaledPillRadius
        color: {
            if (card.isToggle) {
                if (card.toggleActive) {
                    return actionDragArea.pressed
                        ? Qt.darker(Theme.toggleActiveBlue, 1.08)
                        : (actionDragArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.06) : Theme.toggleActiveBlue);
                }
                return actionDragArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.14)
                    : (actionDragArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "#000000");
            }
            return Theme.bgPill;
        }
        border.width: 1
        border.color: {
            if (card.editMode && (card.dragging || card.resizing)) return Theme.accentSurface(Theme.toggleActiveBlue, 0.85);
            if (card.hoveredAny) return card.editMode ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.18);
            if (card.isToggle && card.toggleActive) return Qt.rgba(1, 1, 1, 0.20);
            return card.editMode ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.10);
        }
        clip: true
        antialiasing: true

        Behavior on radius {
            enabled: !card.resizing && !scaleAnim.running
            NumberAnimation { duration: Theme.scaledDuration(220); easing.type: Easing.OutExpo }
        }
        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }

        // Background frame drag area for extended/expanded cards (editMode only; lets internal widgets win)
        MouseArea {
            id: frameDragArea
            visible: card.editMode && card.hasComponent && card.resolvedStage !== "minimal"
            enabled: !card.resizing
            anchors.fill: parent
            z: 0
            acceptedButtons: Qt.LeftButton
            cursorShape: card.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            preventStealing: card.dragging

            property real startCanvasX: 0
            property real startCanvasY: 0
            property real originCardX: 0
            property real originCardY: 0

            onPressed: mouse => {
                card.activated(card.itemUid);
                if (!card.canvasRef) return;
                const pt = frameDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                startCanvasX = pt.x;
                startCanvasY = pt.y;
                originCardX = card.x;
                originCardY = card.y;
            }

            onPositionChanged: mouse => {
                if (!(mouse.buttons & Qt.LeftButton) || !card.canvasRef) return;
                const pt = frameDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                const dx = pt.x - startCanvasX;
                const dy = pt.y - startCanvasY;
                if (!card.dragging && (Math.abs(dx) >= 5 || Math.abs(dy) >= 5)) {
                    card.dragging = true;
                    card.dragStarted(card.itemUid);
                }
                if (card.dragging) {
                    const nx = Math.max(12, Math.round(originCardX + dx));
                    const ny = Math.max(12, Math.round(originCardY + dy));
                    card.moved(card.itemUid, nx, ny, false);
                }
            }

            onReleased: {
                if (card.dragging) {
                    card.dragging = false;
                    const snapX = Math.max(12, Math.round(card.x / 8) * 8);
                    const snapY = Math.max(12, Math.round(card.y / 8) * 8);
                    card.moved(card.itemUid, snapX, snapY, true);
                    card.dragEnded(card.itemUid);
                }
            }

            onCanceled: {
                if (card.dragging) {
                    card.dragging = false;
                    card.dragEnded(card.itemUid);
                }
            }
        }

        // Standard island live mount (aspect-ratio-locked top-left-origin Scale transform)
        Item {
            id: scaledContentRoot
            visible: card.hasComponent
            x: 0
            y: 0
            width: card.pillW
            height: card.pillH
            z: 2

            transform: Scale {
                origin.x: 0
                origin.y: 0
                xScale: card.animatedScale
                yScale: card.animatedScale
            }

            Item {
                id: islandMount
                anchors.centerIn: parent
                width: card.contentW
                height: card.contentH

                // Quiet loading placeholder before LazyLoader finishes async compile
                IconGlyph {
                    visible: !islandLoader.active
                    anchors.centerIn: parent
                    glyph: card.meta ? card.meta.icon : ""
                    color: card.accentColor
                    size: 16
                    opacity: 0.65
                }
            }
        }

        // Action / Toggle minimal pill visuals (for controlCenterOnly, action, toggle islands)
        Item {
            visible: card.isActionOrToggle
            anchors.fill: parent
            z: 2

            PowerActionIcon {
                visible: card.islandId === "power"
                anchors.centerIn: parent
                kind: "poweroff"
                iconSize: 22
                strokeWidth: 1.9
                iconColor: Theme.critical
            }

            SunBrightnessIcon {
                visible: card.islandId === "brightness"
                anchors.centerIn: parent
                accentColor: Theme.brightnessSunIcon
            }

            ColorPickerIcon {
                visible: card.islandId === "colorpicker"
                anchors.centerIn: parent
                iconSize: 21
                strokeWidth: 1.9
                iconColor: Theme.neutral
            }

            QrCodeIcon {
                visible: card.islandId === "qr-scanner"
                anchors.centerIn: parent
                iconSize: 21
                iconColor: "#F5F5F7"
            }

            TextOcrIcon {
                visible: card.islandId === "text-extractor"
                anchors.centerIn: parent
                iconSize: 21
                iconColor: "#F5F5F7"
            }

            AutoRotateIcon {
                visible: card.islandId === "autorotate"
                anchors.centerIn: parent
                iconSize: 22
                strokeWidth: 2.0
                iconColor: card.toggleActive ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)
            }

            AutoHideBarIcon {
                visible: card.islandId === "auto-hide-bar"
                anchors.centerIn: parent
                iconSize: 22
                strokeWidth: 2.1
                active: card.toggleActive
                iconColor: card.toggleActive ? "#FFFFFF" : Theme.mutedGrey
            }

            IconGlyph {
                visible: card.islandId === "tray"
                anchors.centerIn: parent
                glyph: "\uf085"
                color: card.toggleActive ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)
                size: 20
            }
        }

        // Unified Drag-or-Click surface for Minimal pills & Action/Toggle pills
        MouseArea {
            id: actionDragArea
            visible: card.isActionOrToggle || card.resolvedStage === "minimal"
            anchors.fill: parent
            z: 5
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: (card.editMode && card.dragging) ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            preventStealing: card.editMode && card.dragging

            property real startCanvasX: 0
            property real startCanvasY: 0
            property real originCardX: 0
            property real originCardY: 0

            onPressed: mouse => {
                card.activated(card.itemUid);
                if (!card.editMode || !card.canvasRef) return;
                const pt = actionDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                startCanvasX = pt.x;
                startCanvasY = pt.y;
                originCardX = card.x;
                originCardY = card.y;
            }

            onPositionChanged: mouse => {
                if (!card.editMode || !(mouse.buttons & Qt.LeftButton) || !card.canvasRef) return;
                const pt = actionDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                const dx = pt.x - startCanvasX;
                const dy = pt.y - startCanvasY;
                if (!card.dragging && (Math.abs(dx) >= 6 || Math.abs(dy) >= 6)) {
                    card.dragging = true;
                    card.dragStarted(card.itemUid);
                }
                if (card.dragging) {
                    const nx = Math.max(12, Math.round(originCardX + dx));
                    const ny = Math.max(12, Math.round(originCardY + dy));
                    card.moved(card.itemUid, nx, ny, false);
                }
            }

            onReleased: mouse => {
                if (card.editMode && card.dragging) {
                    card.dragging = false;
                    const snapX = Math.max(12, Math.round(card.x / 8) * 8);
                    const snapY = Math.max(12, Math.round(card.y / 8) * 8);
                    card.moved(card.itemUid, snapX, snapY, true);
                    card.dragEnded(card.itemUid);
                    return;
                }
                if (mouse.x >= -4 && mouse.x <= width + 4 && mouse.y >= -4 && mouse.y <= height + 4) {
                    card.triggerActionOrToggle();
                }
            }

            onCanceled: {
                if (card.dragging) {
                    card.dragging = false;
                    card.dragEnded(card.itemUid);
                }
            }
        }
    }

    // Invisible hover bridge between pill edge and floating toolbar so hover never flickers (editMode only)
    Item {
        visible: card.editMode
        x: Math.min(0, hoverToolbar.x)
        y: hoverToolbar.placeBelow ? (card.height - 4) : (-12)
        width: Math.max(card.width, hoverToolbar.width)
        height: 16
        z: 19

        HoverHandler {
            id: bridgeHover
            enabled: card.editMode
        }
    }

    // =========================================================================
    // FLOATING APPLE HOVER TOOLBAR (DRAG HANDLE + STAGE M/E/X + REMOVE — EDIT MODE ONLY)
    // =========================================================================
    Rectangle {
        id: hoverToolbar

        // Keep toolbar above the pill when room exists; flip below if placed right at top edge
        readonly property bool placeBelow: card.y < 36
        x: Math.max(-card.x + 8, Math.round((card.width - width) * 0.5))
        y: placeBelow ? (card.height + 6) : (-height - 6)
        width: toolbarRow.implicitWidth + 12
        height: 26
        radius: 13
        z: 20
        visible: card.editMode && opacity > 0.01
        opacity: (card.editMode && (card.hoveredAny || card.dragging) && !card.resizing) ? 1.0 : 0.0
        color: Qt.rgba(22 / 255.0, 22 / 255.0, 28 / 255.0, 0.94)
        border.width: 1
        border.color: card.dragging
            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
            : Qt.rgba(1, 1, 1, 0.14)
        antialiasing: true

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }

        HoverHandler {
            id: toolbarHover
            enabled: card.editMode
        }

        RowLayout {
            id: toolbarRow
            anchors.centerIn: parent
            spacing: 4

            // Drag handle + Island title
            Item {
                Layout.preferredWidth: gripContent.implicitWidth + 6
                Layout.preferredHeight: 20

                Row {
                    id: gripContent
                    anchors.centerIn: parent
                    spacing: 4

                    // 6-dot tactile grip glyph
                    Grid {
                        anchors.verticalCenter: parent.verticalCenter
                        columns: 2
                        spacing: 2

                        Repeater {
                            model: 6
                            Rectangle {
                                width: 2
                                height: 2
                                radius: 1
                                color: gripDragArea.containsMouse || card.dragging
                                    ? "#FFFFFF"
                                    : Qt.rgba(1, 1, 1, 0.48)
                            }
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: card.meta ? card.meta.name : card.islandId
                        color: Qt.rgba(1, 1, 1, 0.86)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: gripDragArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: card.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    preventStealing: true

                    property real startCanvasX: 0
                    property real startCanvasY: 0
                    property real originCardX: 0
                    property real originCardY: 0

                    onPressed: mouse => {
                        card.activated(card.itemUid);
                        if (!card.canvasRef) return;
                        const pt = gripDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                        startCanvasX = pt.x;
                        startCanvasY = pt.y;
                        originCardX = card.x;
                        originCardY = card.y;
                        card.dragging = true;
                        card.dragStarted(card.itemUid);
                    }

                    onPositionChanged: mouse => {
                        if (!card.dragging || !card.canvasRef) return;
                        const pt = gripDragArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                        const nx = Math.max(12, Math.round(originCardX + (pt.x - startCanvasX)));
                        const ny = Math.max(12, Math.round(originCardY + (pt.y - startCanvasY)));
                        card.moved(card.itemUid, nx, ny, false);
                    }

                    onReleased: {
                        if (card.dragging) {
                            card.dragging = false;
                            const snapX = Math.max(12, Math.round(card.x / 8) * 8);
                            const snapY = Math.max(12, Math.round(card.y / 8) * 8);
                            card.moved(card.itemUid, snapX, snapY, true);
                            card.dragEnded(card.itemUid);
                        }
                    }

                    onCanceled: {
                        if (card.dragging) {
                            card.dragging = false;
                            card.dragEnded(card.itemUid);
                        }
                    }
                }
            }

            // Hairline separator when stage pills are shown
            Rectangle {
                visible: card.supportedStages.length > 1
                Layout.preferredWidth: 1
                Layout.preferredHeight: 12
                color: Qt.rgba(1, 1, 1, 0.14)
            }

            // Stage Switcher Pills (M / E / X — strictly filtered to supported stages)
            Row {
                visible: card.supportedStages.length > 1
                spacing: 2

                Repeater {
                    model: card.supportedStages

                    delegate: Rectangle {
                        id: stBtn
                        required property string modelData
                        readonly property bool active: card.resolvedStage === modelData
                        readonly property string shortLabel: modelData === "expanded"
                            ? "X"
                            : (modelData === "extended" ? "E" : "M")

                        width: 20
                        height: 18
                        radius: 9
                        color: active
                            ? Theme.toggleActiveBlue
                            : (stArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent")
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: stBtn.shortLabel
                            color: stBtn.active ? "#FFFFFF" : (stArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.62))
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: stArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                card.activated(card.itemUid);
                                card.stageChangeRequested(card.itemUid, stBtn.modelData);
                            }
                        }
                    }
                }
            }

            // Subtle 1:1 scale reset cue when scaled away from 100%
            Rectangle {
                visible: card.isCustomScale
                Layout.preferredWidth: 1
                Layout.preferredHeight: 12
                color: Qt.rgba(1, 1, 1, 0.14)
            }

            Rectangle {
                visible: card.isCustomScale
                Layout.preferredWidth: resetScaleTxt.implicitWidth + 10
                Layout.preferredHeight: 18
                radius: 9
                color: resetScaleArea.containsMouse ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.09)
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                }

                Text {
                    id: resetScaleTxt
                    anchors.centerIn: parent
                    text: "1:1"
                    color: resetScaleArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: resetScaleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        card.activated(card.itemUid);
                        card.scaleChangeRequested(card.itemUid, 1.0);
                    }
                }
            }

            // Hairline separator before remove button
            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 12
                color: Qt.rgba(1, 1, 1, 0.14)
            }

            // Remove tile button (×)
            Rectangle {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                radius: 9
                color: rmArea.containsMouse ? Theme.critical : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                }

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: rmArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.65)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: rmArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.removeRequested(card.itemUid)
                }
            }
        }
    }

    // =========================================================================
    // APPLE-HIG BOTTOM-RIGHT DIAGONAL RESIZE HANDLE (EDIT MODE + EXTENDED/EXPANDED)
    // =========================================================================
    Rectangle {
        id: resizeHandle
        visible: card.editMode && card.canScale && opacity > 0.01
        opacity: (card.editMode && card.canScale && !card.dragging && (card.hoveredAny || card.resizing)) ? 1.0 : 0.0
        x: card.width - width + 4
        y: card.height - height + 4
        width: 22
        height: 22
        radius: 11
        z: 22
        color: card.resizing
            ? Theme.toggleActiveBlue
            : (resizeArea.containsMouse
                ? Qt.rgba(44 / 255.0, 44 / 255.0, 50 / 255.0, 0.96)
                : Qt.rgba(28 / 255.0, 28 / 255.0, 32 / 255.0, 0.92))
        border.width: 1
        border.color: card.resizing
            ? Qt.rgba(1, 1, 1, 0.34)
            : (resizeArea.containsMouse ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(1, 1, 1, 0.22))
        scale: card.resizing ? 1.06 : (resizeArea.containsMouse ? 1.08 : 1.0)
        antialiasing: true

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }
        Behavior on border.color {
            ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }

        // Crisp SF-style vector double-headed diagonal resize arrow (⤢)
        Shape {
            anchors.centerIn: parent
            width: 12
            height: 12
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                strokeColor: (card.resizing || resizeArea.containsMouse) ? "#FFFFFF" : "#F5F5F7"
                strokeWidth: 1.65
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                // Main diagonal shaft (NW <-> SE)
                startX: 2.5
                startY: 2.5
                PathLine { x: 9.5; y: 9.5 }

                // Top-left arrowhead
                PathMove { x: 2.5; y: 6.1 }
                PathLine { x: 2.5; y: 2.5 }
                PathLine { x: 6.1; y: 2.5 }

                // Bottom-right arrowhead
                PathMove { x: 5.9; y: 9.5 }
                PathLine { x: 9.5; y: 9.5 }
                PathLine { x: 9.5; y: 5.9 }
            }
        }

        HoverHandler {
            id: resizeHandleHover
            enabled: card.editMode && card.canScale
        }

        MouseArea {
            id: resizeArea
            anchors.fill: parent
            anchors.margins: -3
            enabled: card.editMode && card.canScale
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.SizeFDiagCursor
            preventStealing: true

            property real startCanvasX: 0
            property real startCanvasY: 0
            property real startScale: 1.0
            property real baseW: 260
            property real baseH: 110

            onPressed: mouse => {
                card.activated(card.itemUid);
                if (!card.canvasRef) return;
                const pt = resizeArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                startCanvasX = pt.x;
                startCanvasY = pt.y;
                startScale = card.effectiveScale;
                baseW = Math.max(1, card.pillW);
                baseH = Math.max(1, card.pillH);
            }

            onPositionChanged: mouse => {
                if (!(mouse.buttons & Qt.LeftButton) || !card.canvasRef) return;
                const pt = resizeArea.mapToItem(card.canvasRef, mouse.x, mouse.y);
                const dx = pt.x - startCanvasX;
                const dy = pt.y - startCanvasY;
                if (!card.resizing && (Math.abs(dx) >= 2 || Math.abs(dy) >= 2)) {
                    card.liveScale = startScale;
                    card.resizing = true;
                    card.resizeStarted(card.itemUid);
                }
                if (card.resizing) {
                    const denom = Math.max(1, baseW * baseW + baseH * baseH);
                    const deltaScale = (dx * baseW + dy * baseH) / denom;
                    card.liveScale = HomeProfilesService.normalizeScale(startScale + deltaScale, card.resolvedStage);
                }
            }

            onReleased: {
                if (card.resizing) {
                    const finalScale = card.effectiveScale;
                    card.resizeEnded(card.itemUid);
                    card.scaleChangeRequested(card.itemUid, finalScale);
                    card.resizing = false;
                }
            }

            onDoubleClicked: {
                if (card.resizing) {
                    card.resizing = false;
                    card.resizeEnded(card.itemUid);
                }
                card.activated(card.itemUid);
                card.scaleChangeRequested(card.itemUid, 1.0);
            }

            onCanceled: {
                if (card.resizing) {
                    card.resizing = false;
                    card.resizeEnded(card.itemUid);
                }
            }
        }
    }

    // =========================================================================
    // LIVE FLOATING TABULAR SCALE PERCENTAGE BADGE (ACTIVE DRAG ONLY)
    // =========================================================================
    Rectangle {
        id: scaleBadge
        visible: card.editMode && opacity > 0.01
        opacity: (card.editMode && card.resizing) ? 1.0 : 0.0
        x: Math.max(4, resizeHandle.x - width - 6)
        y: resizeHandle.y + Math.round((resizeHandle.height - height) * 0.5)
        width: scaleBadgeTxt.implicitWidth + 14
        height: 22
        radius: 11
        z: 25
        color: Qt.rgba(22 / 255.0, 22 / 255.0, 28 / 255.0, 0.94)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.18)
        antialiasing: true

        Behavior on opacity {
            NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
        }

        Text {
            id: scaleBadgeTxt
            anchors.centerIn: parent
            text: Math.round(card.effectiveScale * 100) + "%"
            color: "#F5F5F7"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }
    }
}
