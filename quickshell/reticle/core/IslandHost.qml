import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "."
import "../components"
import "../services"
import "../islands/tray"

Scope {
    id: hostScope

    // Shared active System Tray context menu state (at most one menu open across screens)
    property var activeTrayItem: null
    property string activeTrayScreen: ""
    property real activeTrayAnchorX: 0

    function openTrayMenu(item, anchorX, screenName) {
        if (!item || !item.hasMenu) {
            return;
        }
        if (activeTrayItem === item && activeTrayScreen === screenName) {
            closeTrayMenu();
            return;
        }
        ShellState.collapseAll();
        activeTrayScreen = screenName || "";
        activeTrayAnchorX = anchorX;
        activeTrayItem = item;
    }

    function closeTrayMenu() {
        if (activeTrayItem !== null) {
            activeTrayItem = null;
            activeTrayScreen = "";
        }
    }

    Connections {
        target: ShellState
        function onExpandedIdChanged() {
            if (ShellState.expandedId !== "") hostScope.closeTrayMenu();
        }
        function onControlCenterOpenChanged() {
            if (ShellState.controlCenterOpen) hostScope.closeTrayMenu();
        }
        function onLauncherOpenChanged() {
            if (ShellState.launcherOpen) hostScope.closeTrayMenu();
        }
        function onPowerOverlayOpenChanged() {
            if (ShellState.powerOverlayOpen) hostScope.closeTrayMenu();
        }
        function onBrightnessOverlayOpenChanged() {
            if (ShellState.brightnessOverlayOpen) hostScope.closeTrayMenu();
        }
        function onScreenLockedChanged() {
            if (ShellState.screenLocked) hostScope.closeTrayMenu();
        }
        function onTrayEnabledChanged() {
            if (!ShellState.trayEnabled) hostScope.closeTrayMenu();
        }
    }

    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            if (hostScope.activeTrayItem !== null) {
                const vals = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : [];
                if (vals.indexOf(hostScope.activeTrayItem) === -1) {
                    hostScope.closeTrayMenu();
                }
            }
        }
    }

    // Clicking anywhere outside an expanded docked island or open tray menu collapses it cleanly
    HyprlandFocusGrab {
        id: expandGrab
        windows: {
            const list = [];
            const inst = screenVariants.instances;
            for (let i = 0; i < inst.length; ++i) {
                const win = inst[i];
                if (win && win.visible) {
                    list.push(win);
                }
            }
            return list;
        }
        active: (ShellState.expandedId !== ""
            || ShellState.stagedExtendedId !== ""
            || ShellState.islandNeedsKeyboard
            || hostScope.activeTrayItem !== null) && windows.length > 0
        onCleared: {
            if (ShellState.expandedId !== "") {
                ShellState.collapseAll();
            }
            if (ShellState.stagedExtendedId !== "") {
                ShellState.clearStagedExtended();
            }
            if (ShellState.islandNeedsKeyboard) {
                ShellState.islandNeedsKeyboard = false;
            }
            if (hostScope.activeTrayItem !== null) {
                hostScope.closeTrayMenu();
            }
        }
    }

    Variants {
        id: screenVariants
        model: Quickshell.screens

        PanelWindow {
            id: hostWindow

            required property var modelData
            screen: modelData

            readonly property string screenName: modelData ? modelData.name : ""
            readonly property bool isFullscreen: HyprlandService.isScreenFullscreen(screenName)
            readonly property bool hasDockedIslands: ShellState.dockedIds.length > 0
            readonly property bool showTrayStrip: ShellState.trayEnabled && trayStrip.hasItems
            readonly property bool trayMenuOpenHere: hostScope.activeTrayItem !== null
                && (hostScope.activeTrayScreen === "" || hostScope.activeTrayScreen === screenName)
            readonly property bool hasExpandedIsland: ShellState.expandedId !== "" || ShellState.stagedExtendedId !== ""
            readonly property bool hasHotIsland: ShellState.hotIslandId !== ""
            readonly property bool showScaleConfirmPill: SettingsService.scaleConfirmPending && !SettingsService.windowOpen
            readonly property bool autoHideEnabled: SettingsService.autoHideBar
            readonly property bool exclusiveModalOpen: ShellState.screenLocked
                || ShellState.polkitOpen
                || ShellState.powerOverlayOpen
                || ShellState.brightnessOverlayOpen
                || ShellState.launcherOpen
                || ShellState.wallpaperCarouselOpen
            readonly property bool showTopEdgeSensor: autoHideEnabled && !isFullscreen && !exclusiveModalOpen
            readonly property bool showTopCapsule: !isFullscreen
            readonly property bool shouldShowHost: !isFullscreen || hasHotIsland || hasExpandedIsland || showScaleConfirmPill

            // Strict constant-height top bar geometry (6px top gap + 40px capsule = 46px exclusive zone)
            readonly property int topGap: 6
            readonly property int capsuleHeight: 40
            readonly property int capsulePadH: 4
            readonly property int stageGap: 6
            readonly property int fixedExclusiveZone: topGap + capsuleHeight
            readonly property int barVisualHeight: topGap + capsuleHeight
            readonly property int topEdgeSensorHeight: 4
            readonly property int screenClampMargin: 12

            // Capped top capsule width for 15+ docked islands
            readonly property int effectiveScreenWidth: width > 0 ? width : (screen ? screen.width : 1920)
            readonly property int maxCapsuleWidth: Math.max(240, effectiveScreenWidth - 32)

            // Reactive slot layout metrics inside the horizontal strip
            readonly property var stripMetrics: {
                const ids = ShellState.dockedIds || [];
                const _spotifyDep = MediaService.isSpotify;
                const _timerDep = TimerService.swMinimalWidth;
                const _countdownDep = TimerService.cdMinimalWidth;
                const _flightDep = FlightService.minimalWidth;
                const _cryptoDep = CryptoService.minimalWidth;
                const _stockDep = StockService.minimalWidth;
                const positions = ({});
                let cursorX = 0;
                for (let i = 0; i < ids.length; ++i) {
                    const id = ids[i];
                    const w = slotWidthFor(id);
                    positions[id] = { x: cursorX, width: w, index: i };
                    cursorX += w + (i + 1 < ids.length ? Theme.slotSpacing : 0);
                }
                return { positions: positions, totalWidth: cursorX };
            }
            readonly property real stripNaturalWidth: stripMetrics.totalWidth
            readonly property real chromeLeftWidth: capsulePadH * 2
                + workspaceDots.implicitWidth
                + (hasDockedIslands ? (Theme.slotSpacing * 2 + 1) : 0)
            readonly property real traySectionWidth: showTrayStrip
                ? (Theme.slotSpacing * 2 + 1 + trayStrip.implicitWidth)
                : 0
            readonly property real maxStripWidth: Math.max(
                Theme.islandMinimalSize,
                maxCapsuleWidth - chromeLeftWidth - traySectionWidth
            )
            readonly property real visibleStripWidth: hasDockedIslands ? Math.min(stripNaturalWidth, maxStripWidth) : 0
            readonly property bool stripOverflows: hasDockedIslands && stripNaturalWidth > maxStripWidth + 0.5
            readonly property real maxStripScrollX: Math.max(0, stripNaturalWidth - visibleStripWidth)
            readonly property real targetCapsuleWidth: Math.min(
                maxCapsuleWidth,
                Math.ceil(chromeLeftWidth + visibleStripWidth + traySectionWidth)
            )
            readonly property int topEdgeSensorWidth: Math.min(
                effectiveScreenWidth,
                Math.max(420, Math.ceil(targetCapsuleWidth) + 120)
            )

            // Decoupled Floating Stage resolution (strictly suppressed during drag-to-reorder, touch gestures, or open tray menu)
            readonly property string desiredStageId: {
                if (ShellState.reorderingId !== "" || hostScope.activeTrayItem !== null) {
                    return "";
                }
                if (ShellState.expandedId !== "") {
                    return ShellState.expandedId;
                }
                if (ShellState.stagedExtendedId !== ""
                    && ShellState.isDocked(ShellState.stagedExtendedId)
                    && IslandRegistry.supportsStage(ShellState.stagedExtendedId, "extended")) {
                    return ShellState.stagedExtendedId;
                }
                if (ShellState.hotIslandId !== "") {
                    return ShellState.hotIslandId;
                }
                if (!TabletService.gestureActive
                    && !hostWindow.verticalSwipeSuppressed
                    && !pullDownHandler.active
                    && !topGapPullHandler.active
                    && ShellState.hoveredId !== ""
                    && ShellState.isDocked(ShellState.hoveredId)
                    && IslandRegistry.supportsStage(ShellState.hoveredId, "extended")) {
                    return ShellState.hoveredId;
                }
                return "";
            }

            readonly property string desiredStageMode: {
                if (desiredStageId === "") {
                    return "";
                }
                if (ShellState.expandedId === desiredStageId) {
                    return "expanded";
                }
                if (ShellState.stagedExtendedId === desiredStageId) {
                    return "extended";
                }
                if (ShellState.hotIslandId === desiredStageId) {
                    if (desiredStageId === "brightness") {
                        return "brightness";
                    }
                    if (desiredStageId === "notifications") {
                        return "toast";
                    }
                    if (IslandRegistry.supportsStage(desiredStageId, "extended")) {
                        return "extended";
                    }
                }
                return "extended";
            }

            readonly property bool stageOpen: desiredStageId !== ""
            property string renderedStageId: ""
            property string renderedStageMode: ""
            property real stageReveal: 0.0
            property bool stageMorphReady: false

            readonly property bool stageVisible: stageOpen || stageRevealAnim.running || stageReveal > 0.001
            readonly property bool stageIsBrightness: renderedStageMode === "brightness" && renderedStageId === "brightness"
            readonly property string stageStandardId: (renderedStageId !== "" && !stageIsBrightness) ? renderedStageId : ""
            readonly property string stageEffectiveIslandStage: {
                if (renderedStageMode === "expanded") return "expanded";
                if (renderedStageMode === "toast") return "toast";
                return "extended";
            }

            // Purely reactive 3-zone HoverHandler tracking across minimal strip -> bridge -> floating stage
            readonly property bool stageChildDragging: floatingStageCard.activeStandardDragging
                || (stageIsBrightness && hotBrightnessControls.dragging)
            readonly property string hotPauseKey: "host:" + (screenName.length > 0 ? screenName : "default")
            readonly property string dragPauseKey: "drag:" + (screenName.length > 0 ? screenName : "default")
            readonly property bool hotInteracting: hasHotIsland
                && (bridgeHover.hovered
                    || floatingCardHover.hovered
                    || stageChildDragging
                    || (minimalStripHover.hovered && ShellState.hoveredId === ShellState.hotIslandId))
            readonly property bool pointerInsideHoverSystem: minimalStripHover.hovered
                || bridgeHover.hovered
                || floatingCardHover.hovered
                || ShellState.hotIslandPaused
                || ShellState.islandNeedsKeyboard
            readonly property bool isHoverOwnerScreen: ShellState.hoveredScreen === ""
                || ShellState.hoveredScreen === screenName
            readonly property bool shouldCollapseHover: isHoverOwnerScreen
                && ShellState.hoveredId !== ""
                && ShellState.expandedId === ""
                && !pointerInsideHoverSystem

            // Auto-Hide smart reveal & hold state (strictly GPU-animated, zero exclusiveZone changes on hover)
            readonly property bool autoHideHoldActive: !autoHideEnabled
                || isFullscreen
                || topEdgeSensorHover.hovered
                || topGapHover.hovered
                || topCapsuleHover.hovered
                || minimalStripHover.hovered
                || bridgeHover.hovered
                || floatingCardHover.hovered
                || pullDownHandler.active
                || topGapPullHandler.active
                || stageChildDragging
                || trayMenuOpenHere
                || showScaleConfirmPill
                || ShellState.controlCenterOpen
                || ShellState.hotIslandId !== ""
                || ShellState.expandedId !== ""
                || ShellState.stagedExtendedId !== ""
                || ShellState.reorderingId !== ""
                || ShellState.islandNeedsKeyboard
                || (ShellState.hoveredId !== "" && isHoverOwnerScreen)

            property bool barRevealed: true
            property real autoHideProgress: 1.0
            readonly property bool barInteractive: !autoHideEnabled || barRevealed

            // Fullscreen / host slide animation state & touch-drag suppression
            property real revealProgress: 1.0
            property bool initialized: false
            property bool fullscreenHotOverlay: false
            property bool verticalSwipeSuppressed: false
            readonly property bool hidingAnimRunning: !shouldShowHost
                && (revealAnim.running || revealProgress > 0.001)

            function suppressVerticalSwipe() {
                verticalSwipeSuppressed = true;
                collapseTimer.stop();
                if (ShellState.hoveredId !== "") {
                    ShellState.setHovered("");
                }
                swipeSuppressResetTimer.restart();
            }

            function handleTopPullCentroid(handler) {
                if (!handler.active
                    || handler.triggeredThisDrag
                    || ShellState.reorderingId !== ""
                    || ShellState.controlCenterOpen
                    || hostWindow.isFullscreen) {
                    return;
                }
                const dx = handler.centroid.scenePosition.x - handler.centroid.scenePressPosition.x;
                const dy = handler.centroid.scenePosition.y - handler.centroid.scenePressPosition.y;
                if (dy > 10 && Math.abs(dy) > Math.abs(dx)) {
                    hostWindow.suppressVerticalSwipe();
                }
                if (dy > 40 && Math.abs(dy) > 1.35 * Math.abs(dx)) {
                    const isTouch = handler.centroid.device
                        && handler.centroid.device.type === PointerDevice.TouchScreen;
                    handler.triggeredThisDrag = true;
                    // Touch top-edge swipes are handled exclusively by reticle_touch_daemon.py
                    if (!isTouch) {
                        ShellState.toggleControlCenter();
                    }
                }
            }

            Connections {
                target: TabletService
                function onGestureActiveChanged() {
                    if (TabletService.gestureActive) {
                        collapseTimer.stop();
                        if (ShellState.hoveredId !== "") {
                            ShellState.setHovered("");
                        }
                    }
                }
            }

            Timer {
                id: swipeSuppressResetTimer
                interval: 240
                repeat: false
                onTriggered: hostWindow.verticalSwipeSuppressed = false
            }

            // Unmap completely once hidden so zero pointer events are stolen in fullscreen
            visible: shouldShowHost || hidingAnimRunning
            color: "transparent"

            anchors.top: true
            anchors.left: true
            anchors.right: true
            margins.top: 0

            // Generous full-width transparent envelope so floating stage never clips on any monitor edge
            implicitWidth: screen ? screen.width : 1920
            implicitHeight: 620

            // Fixed exclusive zone strictly equal to minimal bar height (46px); permanently 0 in fullscreen or Auto-Hide mode
            exclusionMode: (isFullscreen || autoHideEnabled) ? ExclusionMode.Ignore : ExclusionMode.Normal
            exclusiveZone: (isFullscreen || autoHideEnabled) ? 0 : fixedExclusiveZone

            WlrLayershell.namespace: "reticle-island"
            WlrLayershell.layer: (fullscreenHotOverlay || autoHideEnabled) ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.keyboardFocus: (shouldShowHost && (ShellState.islandNeedsKeyboard || trayMenuOpenHere))
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None

            // Native Wayland zwp_idle_inhibit_manager_v1 hookup for Caffeine / Idle Inhibitor
            IdleInhibitor {
                id: waylandIdleInhibitor
                window: hostWindow
                enabled: IdleInhibitorService.active
            }

            // Exact click-through mask unioning ONLY the 4px Auto-Hide top sensor, active minimal capsule, hover bridge, floating stage, and active tray menu
            mask: Region {
                id: hostMask

                Region {
                    x: hostWindow.showTopEdgeSensor ? Math.floor(topEdgeSensor.x) : 0
                    y: 0
                    width: hostWindow.showTopEdgeSensor ? Math.ceil(topEdgeSensor.width) : 0
                    height: hostWindow.showTopEdgeSensor ? Math.ceil(topEdgeSensor.height) : 0
                }

                Region {
                    x: (hostWindow.showTopCapsule && hostWindow.barInteractive) ? Math.floor(topHitEnvelope.x) : 0
                    y: (hostWindow.showTopCapsule && hostWindow.barInteractive) ? Math.floor(topHitEnvelope.y) : 0
                    width: (hostWindow.showTopCapsule && hostWindow.barInteractive) ? Math.ceil(topHitEnvelope.width) : 0
                    height: (hostWindow.showTopCapsule && hostWindow.barInteractive) ? Math.ceil(topHitEnvelope.height) : 0
                }

                Region {
                    x: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.stageOpen) ? Math.floor(hoverBridge.x) : 0
                    y: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.stageOpen) ? Math.floor(hoverBridge.y) : 0
                    width: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.stageOpen) ? Math.ceil(hoverBridge.width) : 0
                    height: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.stageOpen) ? Math.ceil(hoverBridge.height) : 0
                }

                Region {
                    x: hostWindow.stageOpen ? Math.floor(floatingStageCard.x) : 0
                    y: hostWindow.stageOpen ? Math.floor(floatingStageCard.y) : 0
                    width: hostWindow.stageOpen ? Math.ceil(floatingStageCard.width) : 0
                    height: hostWindow.stageOpen ? Math.ceil(floatingStageCard.height) : 0
                }

                Region {
                    x: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.trayMenuOpenHere) ? Math.floor(trayContextMenu.x) : 0
                    y: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.trayMenuOpenHere) ? Math.floor(trayContextMenu.y) : 0
                    width: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.trayMenuOpenHere) ? Math.ceil(trayContextMenu.width) : 0
                    height: (hostWindow.showTopCapsule && hostWindow.barInteractive && hostWindow.trayMenuOpenHere) ? Math.ceil(trayContextMenu.height) : 0
                }

                Region {
                    x: hostWindow.showScaleConfirmPill ? Math.floor(scaleConfirmPill.x) : 0
                    y: hostWindow.showScaleConfirmPill ? Math.floor(scaleConfirmPill.y) : 0
                    width: hostWindow.showScaleConfirmPill ? Math.ceil(scaleConfirmPill.width) : 0
                    height: hostWindow.showScaleConfirmPill ? Math.ceil(scaleConfirmPill.height) : 0
                }
            }

            // =================================================================
            // HELPERS: SLOT METRICS, MODEL SYNC, REORDERING, HOVER BRIDGE
            // =================================================================
            function slotWidthFor(id) {
                if (id === "media") {
                    return MediaService.isSpotify ? 72 : Theme.islandMinimalSize;
                }
                if (id === "timer") {
                    return TimerService.swMinimalWidth;
                }
                if (id === "countdown") {
                    return TimerService.cdMinimalWidth;
                }
                if (id === "flights") {
                    return FlightService.minimalWidth;
                }
                if (id === "crypto") {
                    return CryptoService.minimalWidth;
                }
                if (id === "stocks") {
                    return StockService.minimalWidth;
                }
                return IslandRegistry.minimalWidthFor(id);
            }

            function slotXForId(id) {
                const info = stripMetrics.positions[id];
                return info ? info.x : 0;
            }

            function clampDragX(rawX, slotW) {
                const maxX = Math.max(0, stripNaturalWidth - slotW);
                return Math.max(0, Math.min(maxX, rawX));
            }

            function syncDockedSlotsModel() {
                const live = ShellState.dockedIds || [];
                for (let i = dockedSlotsModel.count - 1; i >= 0; --i) {
                    const entryId = dockedSlotsModel.get(i).slotId;
                    if (live.indexOf(entryId) === -1) {
                        dockedSlotsModel.remove(i, 1);
                    }
                }
                for (let j = 0; j < live.length; ++j) {
                    const id = live[j];
                    let exists = false;
                    for (let k = 0; k < dockedSlotsModel.count; ++k) {
                        if (dockedSlotsModel.get(k).slotId === id) {
                            exists = true;
                            break;
                        }
                    }
                    if (!exists) {
                        dockedSlotsModel.append({ slotId: id });
                    }
                }
            }

            function scrollStripTo(targetX, animate) {
                const clamped = Math.max(0, Math.min(maxStripScrollX, targetX));
                stripScrollAnim.stop();
                if (animate) {
                    stripScrollAnim.to = clamped;
                    stripScrollAnim.start();
                } else {
                    islandStripFlickable.contentX = clamped;
                }
            }

            function beginSlotReorder(id) {
                collapseTimer.stop();
                ShellState.beginReorder(id);
            }

            function updateSlotReorder(id, dragX, slotW) {
                const ids = ShellState.dockedIds || [];
                const curIdx = ids.indexOf(id);
                if (curIdx === -1) {
                    return;
                }

                // Gentle auto-scroll when dragging near left/right edges of an overflowing strip
                if (stripOverflows) {
                    const viewLeft = islandStripFlickable.contentX;
                    const viewRight = viewLeft + islandStripFlickable.width;
                    if (dragX < viewLeft + 22 && viewLeft > 0) {
                        scrollStripTo(viewLeft - 14, false);
                    } else if (dragX + slotW > viewRight - 22 && viewLeft < maxStripScrollX) {
                        scrollStripTo(viewLeft + 14, false);
                    }
                }

                const dragCenter = dragX + slotW * 0.5;
                let targetIdx = curIdx;

                // Walk right across any sibling midpoints crossed
                while (targetIdx < ids.length - 1) {
                    const rightId = ids[targetIdx + 1];
                    const rightInfo = stripMetrics.positions[rightId];
                    if (!rightInfo) {
                        break;
                    }
                    const rightMid = rightInfo.x + rightInfo.width * 0.5;
                    if (dragCenter > rightMid) {
                        targetIdx += 1;
                    } else {
                        break;
                    }
                }

                // Walk left across any sibling midpoints crossed
                while (targetIdx > 0 && targetIdx === curIdx) {
                    const leftId = ids[targetIdx - 1];
                    const leftInfo = stripMetrics.positions[leftId];
                    if (!leftInfo) {
                        break;
                    }
                    const leftMid = leftInfo.x + leftInfo.width * 0.5;
                    if (dragCenter < leftMid) {
                        targetIdx -= 1;
                    } else {
                        break;
                    }
                }

                if (targetIdx !== curIdx) {
                    ShellState.reorderIsland(id, targetIdx, true);
                }
            }

            function endSlotReorder(id) {
                ShellState.endReorder(id);
            }

            function notifySlotHoverEnter(id) {
                if (TabletService.gestureActive
                    || hostWindow.verticalSwipeSuppressed
                    || ShellState.reorderingId !== ""
                    || ShellState.expandedId !== ""
                    || ShellState.stagedExtendedId !== ""
                    || hostScope.activeTrayItem !== null) {
                    return;
                }
                if (!IslandRegistry.supportsStage(id, "extended")) {
                    if (ShellState.hoveredId !== "") {
                        ShellState.setHovered("");
                    }
                    return;
                }
                collapseTimer.stop();
                ShellState.setHovered(id, screenName);
            }

            function fallbackStageSize(id, mode) {
                if (mode === "toast") {
                    return { w: 260, h: 44 };
                }
                if (id === "clock") {
                    return mode === "expanded" ? { w: 212, h: 68 } : { w: 176, h: 54 };
                }
                if (id === "media") {
                    return mode === "expanded" ? { w: 540, h: 244 } : { w: 336, h: 132 };
                }
                if (id === "netusage") {
                    return { w: Theme.islandExtendedWidth, h: 116 };
                }
                if (id === "countdown" && mode === "expanded") {
                    return { w: Theme.islandExpandedWidth, h: 180 };
                }
                if (id === "voicerec") {
                    return { w: 288, h: 60 };
                }
                if (id === "videorec") {
                    return mode === "expanded" ? { w: 420, h: 224 } : { w: 288, h: 60 };
                }
                if (id === "prodgrid") {
                    return mode === "expanded" ? { w: 430, h: 210 } : { w: 264, h: 102 };
                }
                if (id === "prodspider") {
                    return { w: 268, h: 252 };
                }
                if (id === "btdevices") {
                    if (ShellState.hotIslandId === "btdevices" && mode !== "expanded") {
                        return { w: 290, h: 72 };
                    }
                    return mode === "expanded" ? { w: Theme.islandExpandedWidth, h: 240 } : { w: 280, h: 104 };
                }
                if (id === "weather") {
                    return mode === "expanded" ? { w: 368, h: 316 } : { w: 360, h: 154 };
                }
                if (id === "iss") {
                    return mode === "expanded" ? { w: 356, h: 178 } : { w: 220, h: 42 };
                }
                if (id === "antigravity") {
                    return mode === "expanded" ? { w: 356, h: 240 } : { w: 296, h: 124 };
                }
                if (id === "packages") {
                    return mode === "expanded" ? { w: 380, h: 334 } : { w: 336, h: 122 };
                }
                if (id === "flights") {
                    return mode === "expanded" ? { w: 428, h: 490 } : { w: 356, h: 126 };
                }
                if (id === "crypto") {
                    return mode === "expanded" ? { w: 420, h: 404 } : { w: 348, h: 176 };
                }
                if (id === "stocks") {
                    return mode === "expanded" ? { w: 420, h: 412 } : { w: 348, h: 186 };
                }
                if (id === "dino") {
                    return mode === "expanded" ? { w: 540, h: 216 } : { w: 320, h: 112 };
                }
                if (id === "pacman") {
                    return mode === "expanded" ? { w: 380, h: 456 } : { w: 320, h: 390 };
                }
                if (id === "tetris") {
                    return mode === "expanded" ? { w: 436, h: 492 } : { w: 288, h: 116 };
                }
                if (id === "water") {
                    if (ShellState.hotIslandId === "water" && mode !== "expanded" && WaterService.reminderDue) {
                        return { w: 312, h: 74 };
                    }
                    return mode === "expanded" ? { w: 400, h: 376 } : { w: 344, h: 122 };
                }
                if (id === "cigarettes") {
                    return mode === "expanded" ? { w: 400, h: 384 } : { w: 344, h: 124 };
                }
                if (id === "pomodoro") {
                    return mode === "expanded" ? { w: 364, h: 332 } : { w: 296, h: 84 };
                }
                if (id === "wanda") {
                    return { w: 368, h: 154 };
                }
                if (id === "fan") {
                    return { w: 328, h: 136 };
                }
                if (id === "idle-inhibitor") {
                    return { w: 316, h: 136 };
                }
                if (id === "pen") {
                    return mode === "expanded" ? { w: 320, h: 256 } : { w: 260, h: 88 };
                }
                if (id === "battery") {
                    return mode === "expanded"
                        ? { w: Theme.islandExpandedWidth, h: PowerService.isPluggedIn ? 256 : 170 }
                        : { w: PowerService.isPluggedIn ? 288 : Theme.islandExtendedWidth, h: Theme.islandExtendedHeight };
                }
                return mode === "expanded"
                    ? { w: Theme.islandExpandedWidth, h: Theme.islandExpandedHeight }
                    : { w: Theme.islandExtendedWidth, h: Theme.islandExtendedHeight };
            }

            function syncStagePresentation() {
                if (desiredStageId !== "") {
                    const wasClosed = !stageVisible || renderedStageId === "" || stageReveal < 0.05;
                    renderedStageId = desiredStageId;
                    renderedStageMode = desiredStageMode;

                    if (wasClosed) {
                        stageMorphReady = false;
                        Qt.callLater(() => {
                            if (hostWindow.stageOpen) {
                                hostWindow.stageMorphReady = true;
                            }
                        });
                    }

                    stageRevealAnim.stop();
                    stageRevealAnim.to = 1.0;
                    stageRevealAnim.duration = Theme.scaledDuration(200);
                    stageRevealAnim.easing.type = Easing.OutExpo;
                    stageRevealAnim.start();
                } else {
                    stageMorphReady = false;
                    stageRevealAnim.stop();
                    if (stageReveal > 0.001) {
                        stageRevealAnim.to = 0.0;
                        stageRevealAnim.duration = Theme.scaledDuration(130);
                        stageRevealAnim.easing.type = Easing.InCubic;
                        stageRevealAnim.start();
                    } else {
                        renderedStageId = "";
                        renderedStageMode = "";
                    }
                }
                Qt.callLater(() => hostMask.changed());
            }

            // =================================================================
            // LIFECYCLE, TIMERS & ANIMATIONS
            // =================================================================
            Connections {
                target: ShellState
                function onDockedIdsChanged() {
                    hostWindow.syncDockedSlotsModel();
                }
                function onHoveredIdChanged() {
                    if (hostWindow.shouldCollapseHover) {
                        collapseTimer.restart();
                    } else if (ShellState.hoveredId === "") {
                        collapseTimer.stop();
                    }
                }
            }

            ListModel {
                id: dockedSlotsModel
            }

            Timer {
                id: collapseTimer
                interval: 180
                repeat: false
                onTriggered: {
                    if (!hostWindow.pointerInsideHoverSystem
                        && ShellState.expandedId === ""
                        && ShellState.hoveredId !== ""
                        && hostWindow.isHoverOwnerScreen) {
                        ShellState.setHovered("");
                    }
                }
            }

            Timer {
                id: autoHideGraceTimer
                interval: 380
                repeat: false
                onTriggered: {
                    if (hostWindow.autoHideEnabled && !hostWindow.autoHideHoldActive) {
                        hostWindow.barRevealed = false;
                    }
                }
            }

            NumberAnimation {
                id: autoHideAnim
                target: hostWindow
                property: "autoHideProgress"
            }

            NumberAnimation {
                id: stripScrollAnim
                target: islandStripFlickable
                property: "contentX"
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                id: stageRevealAnim
                target: hostWindow
                property: "stageReveal"
                onFinished: {
                    if (!hostWindow.stageOpen && hostWindow.stageReveal <= 0.001) {
                        hostWindow.renderedStageId = "";
                        hostWindow.renderedStageMode = "";
                        hostWindow.stageMorphReady = false;
                        hostMask.changed();
                    }
                }
            }

            NumberAnimation {
                id: revealAnim
                target: hostWindow
                property: "revealProgress"
                onFinished: {
                    if (!hostWindow.shouldShowHost && hostWindow.revealProgress <= 0.001) {
                        hostWindow.fullscreenHotOverlay = false;
                    }
                }
            }

            Component.onCompleted: {
                syncDockedSlotsModel();
                revealProgress = shouldShowHost ? 1.0 : 0.0;
                fullscreenHotOverlay = isFullscreen && shouldShowHost;
                const initialRevealed = !autoHideEnabled || autoHideHoldActive;
                barRevealed = initialRevealed;
                autoHideProgress = initialRevealed ? 1.0 : 0.0;
                if (desiredStageId !== "") {
                    renderedStageId = desiredStageId;
                    renderedStageMode = desiredStageMode;
                    stageReveal = 1.0;
                    stageMorphReady = true;
                }
                initialized = true;
                Qt.callLater(() => hostMask.changed());
            }

            Component.onDestruction: {
                autoHideGraceTimer.stop();
                autoHideAnim.stop();
                ShellState.setHotPauseSource(hotPauseKey, false);
                ShellState.setHotPauseSource(dragPauseKey, false);
            }

            onAutoHideEnabledChanged: {
                if (!autoHideEnabled) {
                    autoHideGraceTimer.stop();
                    barRevealed = true;
                } else if (!autoHideHoldActive) {
                    autoHideGraceTimer.stop();
                    barRevealed = false;
                }
                Qt.callLater(() => hostMask.changed());
            }

            onAutoHideHoldActiveChanged: {
                if (!initialized) {
                    barRevealed = !autoHideEnabled || autoHideHoldActive;
                    autoHideProgress = barRevealed ? 1.0 : 0.0;
                    return;
                }
                if (autoHideHoldActive) {
                    autoHideGraceTimer.stop();
                    barRevealed = true;
                } else if (autoHideEnabled) {
                    autoHideGraceTimer.restart();
                }
            }

            onBarRevealedChanged: {
                if (!initialized) {
                    autoHideProgress = barRevealed ? 1.0 : 0.0;
                    return;
                }
                autoHideAnim.stop();
                if (barRevealed) {
                    autoHideAnim.to = 1.0;
                    autoHideAnim.duration = Theme.scaledDuration(240);
                    autoHideAnim.easing.type = Easing.OutExpo;
                    autoHideAnim.start();
                } else {
                    autoHideAnim.to = 0.0;
                    autoHideAnim.duration = Theme.scaledDuration(210);
                    autoHideAnim.easing.type = Easing.InOutCubic;
                    autoHideAnim.start();
                }
                Qt.callLater(() => hostMask.changed());
            }

            onShowTopEdgeSensorChanged: {
                Qt.callLater(() => hostMask.changed());
            }

            onBarInteractiveChanged: {
                Qt.callLater(() => hostMask.changed());
            }

            onShouldCollapseHoverChanged: {
                if (shouldCollapseHover) {
                    collapseTimer.restart();
                } else {
                    collapseTimer.stop();
                }
            }

            onDesiredStageIdChanged: {
                if (initialized) {
                    syncStagePresentation();
                }
            }

            onDesiredStageModeChanged: {
                if (initialized && desiredStageId !== "") {
                    renderedStageMode = desiredStageMode;
                    Qt.callLater(() => hostMask.changed());
                }
            }

            onStageChildDraggingChanged: {
                ShellState.setHotPauseSource(dragPauseKey, stageChildDragging);
            }

            onHotInteractingChanged: {
                ShellState.setHotPauseSource(hotPauseKey, hotInteracting);
            }

            onMaxStripScrollXChanged: {
                if (islandStripFlickable.contentX > maxStripScrollX) {
                    scrollStripTo(maxStripScrollX, false);
                }
            }

            onIsFullscreenChanged: {
                if (isFullscreen) {
                    ShellState.collapseAll();
                    hostScope.closeTrayMenu();
                    if (!shouldShowHost) {
                        fullscreenHotOverlay = false;
                    }
                } else {
                    fullscreenHotOverlay = false;
                }
                Qt.callLater(() => hostMask.changed());
            }

            onTrayMenuOpenHereChanged: {
                Qt.callLater(() => hostMask.changed());
            }

            onShowScaleConfirmPillChanged: {
                Qt.callLater(() => hostMask.changed());
            }

            onShouldShowHostChanged: {
                if (!initialized) {
                    revealProgress = shouldShowHost ? 1.0 : 0.0;
                    fullscreenHotOverlay = isFullscreen && shouldShowHost;
                    return;
                }
                revealAnim.stop();
                if (shouldShowHost) {
                    if (isFullscreen) {
                        fullscreenHotOverlay = true;
                    }
                    revealAnim.to = 1.0;
                    revealAnim.duration = Theme.scaledDuration(isFullscreen ? 210 : 220);
                    revealAnim.easing.type = isFullscreen ? Easing.OutExpo : Easing.OutCubic;
                    revealAnim.start();
                } else {
                    revealAnim.to = 0.0;
                    revealAnim.duration = Theme.scaledDuration(150);
                    revealAnim.easing.type = Easing.InCubic;
                    revealAnim.start();
                }
            }

            onVisibleChanged: {
                if (visible) {
                    Qt.callLater(() => hostMask.changed());
                }
            }

            // =================================================================
            // ROOT REVEAL CONTAINER (FULL MONITOR WIDTH x 540px)
            // =================================================================
            Item {
                id: hostRoot
                anchors.fill: parent
                opacity: hostWindow.revealProgress
                enabled: hostWindow.shouldShowHost

                readonly property real slideOffsetY: Math.round(
                    -(1.0 - hostWindow.revealProgress) * (hostWindow.fixedExclusiveZone + 18)
                )

                // -------------------------------------------------------------
                // 0. AUTO-HIDE 4px TOP-EDGE HOVER SENSOR & WHISPER HAIRLINE CUE
                // -------------------------------------------------------------
                Item {
                    id: topEdgeSensor
                    visible: hostWindow.showTopEdgeSensor
                    x: Math.round((parent.width - width) * 0.5)
                    y: 0
                    width: hostWindow.topEdgeSensorWidth
                    height: hostWindow.topEdgeSensorHeight

                    onXChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()

                    HoverHandler {
                        id: topEdgeSensorHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                        acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                    }
                }

                Rectangle {
                    id: topEdgeHint
                    visible: hostWindow.showTopEdgeSensor && opacity > 0.005
                    anchors.top: parent.top
                    anchors.topMargin: 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 2
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.16)
                    opacity: hostWindow.showTopEdgeSensor
                        ? Math.max(0.0, 1.0 - hostWindow.autoHideProgress * 1.4)
                        : 0.0
                    enabled: false
                    antialiasing: true
                }

                // -------------------------------------------------------------
                // 1. CONSTANT-HEIGHT MINIMAL TOP CAPSULE (40px, FULL PILL)
                // -------------------------------------------------------------
                Item {
                    id: topHitEnvelope
                    visible: hostWindow.showTopCapsule && hostWindow.barInteractive
                    enabled: hostWindow.barInteractive
                    x: topCapsule.x
                    y: hostRoot.slideOffsetY
                    width: Math.max(96, topCapsule.width)
                    height: hostWindow.topGap + topCapsule.height

                    onXChanged: hostMask.changed()
                    onYChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()
                    onHeightChanged: hostMask.changed()

                    HoverHandler {
                        id: topGapHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                        acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                    }

                    DragHandler {
                        id: topGapPullHandler
                        target: null
                        enabled: ShellState.reorderingId === ""
                        acceptedDevices: PointerDevice.AllDevices
                        xAxis.enabled: false
                        yAxis.enabled: true
                        dragThreshold: 10

                        property bool triggeredThisDrag: false

                        onActiveChanged: {
                            if (!active) {
                                triggeredThisDrag = false;
                                swipeSuppressResetTimer.restart();
                            }
                        }

                        onCentroidChanged: hostWindow.handleTopPullCentroid(topGapPullHandler)
                    }
                }

                Rectangle {
                    id: topCapsule
                    visible: hostWindow.showTopCapsule
                    enabled: hostWindow.barInteractive

                    width: hostWindow.targetCapsuleWidth
                    height: hostWindow.capsuleHeight
                    x: Math.round((parent.width - width) * 0.5)
                    y: hostRoot.slideOffsetY + hostWindow.topGap
                    radius: height / 2
                    color: Theme.bgPill
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.09)
                    clip: true
                    antialiasing: true

                    // GPU-composited Auto-Hide slide + fade (zero layout or exclusiveZone thrashing)
                    opacity: hostWindow.autoHideEnabled ? hostWindow.autoHideProgress : 1.0
                    transform: Translate {
                        id: hideSlide
                        y: hostWindow.autoHideEnabled
                            ? -(1.0 - hostWindow.autoHideProgress) * (hostWindow.barVisualHeight + 14)
                            : 0
                    }

                    HoverHandler {
                        id: topCapsuleHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                        acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                    }

                    // Downward pull (> 40px pointer only; touch suppresses island flashes while touch daemon owns edge actions)
                    DragHandler {
                        id: pullDownHandler
                        target: null
                        enabled: ShellState.reorderingId === ""
                        acceptedDevices: PointerDevice.AllDevices
                        xAxis.enabled: false
                        yAxis.enabled: true
                        dragThreshold: 10

                        property bool triggeredThisDrag: false

                        onActiveChanged: {
                            if (!active) {
                                triggeredThisDrag = false;
                                swipeSuppressResetTimer.restart();
                            }
                        }

                        onCentroidChanged: hostWindow.handleTopPullCentroid(pullDownHandler)
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.scaledDuration(200)
                            easing.type: Easing.OutExpo
                        }
                    }

                    onXChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()

                    // Stationary tap/click on empty capsule background opens/closes Control Center
                    TapHandler {
                        id: capsuleBgTap
                        acceptedButtons: Qt.LeftButton
                        acceptedDevices: PointerDevice.AllDevices
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: eventPoint => {
                            const isTouch = eventPoint.device && eventPoint.device.type === PointerDevice.TouchScreen;
                            const dist = Math.hypot(
                                eventPoint.position.x - eventPoint.pressPosition.x,
                                eventPoint.position.y - eventPoint.pressPosition.y
                            );
                            if (dist <= 10
                                && !hostWindow.isFullscreen
                                && ShellState.reorderingId === ""
                                && (!isTouch || !TabletService.gestureActive)
                                && !hostWindow.verticalSwipeSuppressed
                                && !pullDownHandler.active
                                && !topGapPullHandler.active) {
                                ShellState.toggleControlCenter();
                            }
                        }
                    }

                    // Permanent 5-dot paged Workspace Manager anchored cleanly on the left
                    WorkspaceDots {
                        id: workspaceDots
                        anchors.left: parent.left
                        anchors.leftMargin: hostWindow.capsulePadH
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    // Minimal vertical hairline divider when 1+ docked islands are present
                    Rectangle {
                        id: capsuleDivider
                        visible: hostWindow.hasDockedIslands
                        anchors.left: workspaceDots.right
                        anchors.leftMargin: Theme.slotSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 16
                        color: Theme.borderHairline
                    }

                    // Clipped horizontal Flickable strip for reorderable docked islands (15+ island overflow safe)
                    Item {
                        id: islandStripContainer
                        visible: hostWindow.hasDockedIslands
                        anchors.left: capsuleDivider.right
                        anchors.leftMargin: Theme.slotSpacing
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: hostWindow.visibleStripWidth

                        // Zone 1 HoverHandler: tracks non-touch pointer across docked minimal icons without MouseArea theft
                        HoverHandler {
                            id: minimalStripHover
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                            acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                        }

                        // Smooth horizontal scrolling via Shift+Wheel (always) or standard wheel over non-wheel icons
                        WheelHandler {
                            id: stripWheelHandler
                            enabled: hostWindow.stripOverflows
                            acceptedDevices: PointerDevice.AllDevices
                            onWheel: event => {
                                const useX = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y);
                                const delta = useX ? event.angleDelta.x : event.angleDelta.y;
                                if (delta === 0) {
                                    return;
                                }
                                hostWindow.scrollStripTo(islandStripFlickable.contentX - delta * 0.65, true);
                                event.accepted = true;
                            }
                        }

                        Flickable {
                            id: islandStripFlickable
                            anchors.fill: parent
                            contentWidth: hostWindow.stripNaturalWidth
                            contentHeight: height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            flickableDirection: Flickable.HorizontalFlick
                            interactive: false

                            Item {
                                id: islandStripContent
                                width: hostWindow.stripNaturalWidth
                                height: islandStripFlickable.height

                                Repeater {
                                    id: dockedRepeater
                                    model: dockedSlotsModel

                                    delegate: DockedIslandSlot {
                                        required property string slotId
                                        islandId: slotId
                                        hostWindowRef: hostWindow
                                        stripContentRef: islandStripContent
                                        y: Math.round((islandStripContent.height - height) * 0.5)
                                        targetSlotX: hostWindow.slotXForId(slotId)
                                        stageHighlighted: hostWindow.stageOpen && hostWindow.renderedStageId === slotId
                                    }
                                }
                            }
                        }

                        // Subtle OLED left edge-fade cue when strip can scroll left
                        Rectangle {
                            z: 20
                            visible: hostWindow.stripOverflows && islandStripFlickable.contentX > 1
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 1
                            anchors.bottomMargin: 1
                            width: 22
                            enabled: false
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#F2000000" }
                                GradientStop { position: 1.0; color: "#00000000" }
                            }
                        }

                        // Subtle OLED right edge-fade cue when strip can scroll right
                        Rectangle {
                            z: 20
                            visible: hostWindow.stripOverflows && islandStripFlickable.contentX < hostWindow.maxStripScrollX - 1
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 1
                            anchors.bottomMargin: 1
                            width: 22
                            enabled: false
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#00000000" }
                                GradientStop { position: 1.0; color: "#F2000000" }
                            }
                        }
                    }

                    // Whisper-thin hairline divider separating islands from native System Tray apps
                    Rectangle {
                        id: trayDivider
                        visible: hostWindow.showTrayStrip
                        anchors.left: hostWindow.hasDockedIslands ? islandStripContainer.right : workspaceDots.right
                        anchors.leftMargin: Theme.slotSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 16
                        color: Theme.borderHairline
                    }

                    // Native Quickshell System Services / Tray strip (minimal capsule only, no extended/expanded stages)
                    SystemTrayStrip {
                        id: trayStrip
                        visible: hostWindow.showTrayStrip
                        anchors.left: trayDivider.right
                        anchors.leftMargin: Theme.slotSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        activeMenuItem: hostWindow.trayMenuOpenHere ? hostScope.activeTrayItem : null

                        onMenuRequested: (trayItem, anchorItem) => {
                            let centerX = topCapsule.x + topCapsule.width * 0.5;
                            if (anchorItem) {
                                const mapped = anchorItem.mapToItem(hostRoot, anchorItem.width * 0.5, 0);
                                centerX = mapped.x;
                            }
                            hostScope.openTrayMenu(trayItem, centerX, hostWindow.screenName);
                        }

                        onMenuCloseRequested: hostScope.closeTrayMenu()
                    }
                }

                // -------------------------------------------------------------
                // 2. ZERO-FLICKER 6px INVISIBLE POINTER BRIDGE
                // -------------------------------------------------------------
                Item {
                    id: hoverBridge
                    visible: hostWindow.showTopCapsule && hostWindow.stageOpen

                    readonly property bool hasSlotAnchor: hostWindow.stageOpen
                        && hostWindow.renderedStageId !== ""
                        && hostWindow.stripMetrics.positions[hostWindow.renderedStageId] !== undefined

                    y: topCapsule.y + topCapsule.height
                    height: hostWindow.stageGap
                    x: {
                        const cardLeft = floatingStageCard.x;
                        const info = hasSlotAnchor ? hostWindow.stripMetrics.positions[hostWindow.renderedStageId] : null;
                        if (info) {
                            const slotLeft = topCapsule.x + islandStripContainer.x + info.x - islandStripFlickable.contentX;
                            return Math.max(hostWindow.screenClampMargin, Math.floor(Math.min(cardLeft, slotLeft)));
                        }
                        return Math.floor(cardLeft);
                    }
                    width: {
                        const cardRight = floatingStageCard.x + floatingStageCard.width;
                        let rightEdge = cardRight;
                        const info = hasSlotAnchor ? hostWindow.stripMetrics.positions[hostWindow.renderedStageId] : null;
                        if (info) {
                            const slotRight = topCapsule.x + islandStripContainer.x + info.x + info.width - islandStripFlickable.contentX;
                            rightEdge = Math.max(cardRight, slotRight);
                        }
                        return Math.max(1, Math.min(hostWindow.effectiveScreenWidth - hostWindow.screenClampMargin, Math.ceil(rightEdge)) - x);
                    }

                    onXChanged: hostMask.changed()
                    onYChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()
                    onHeightChanged: hostMask.changed()

                    // Zone 2 HoverHandler: bridges top minimal strip and floating card seamlessly
                    HoverHandler {
                        id: bridgeHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                        acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                    }
                }

                // -------------------------------------------------------------
                // 3. DEDICATED ANCHORED FLOATING STAGE CARD (#000000 OLED PILL)
                // -------------------------------------------------------------
                Rectangle {
                    id: floatingStageCard

                    // Reactive metrics written by the active standard island delegate
                    property real activeStandardW: 0
                    property real activeStandardH: 0
                    property bool activeStandardDragging: false
                    property color activeStandardAccent: Theme.neutral

                    // Frozen geometry snapshots so fade-out never jumps or collapses while closing
                    property real latchedW: 272
                    property real latchedH: 122
                    property real latchedX: Math.round((hostWindow.effectiveScreenWidth - 272) * 0.5)
                    property real latchedRadius: 26

                    readonly property var stageMeta: hostWindow.stageStandardId !== ""
                        ? IslandRegistry.get(hostWindow.stageStandardId)
                        : null

                    readonly property bool isExpandedMode: hostWindow.renderedStageMode === "expanded"
                    readonly property bool isToastMode: hostWindow.renderedStageMode === "toast"
                    readonly property bool isBrightnessMode: hostWindow.stageIsBrightness

                    readonly property real liveContentW: {
                        if (isBrightnessMode) {
                            return hotBrightnessControls.implicitWidth;
                        }
                        if (activeStandardW > 1) {
                            return activeStandardW;
                        }
                        return hostWindow.fallbackStageSize(hostWindow.renderedStageId, hostWindow.renderedStageMode).w;
                    }

                    readonly property real liveContentH: {
                        if (isBrightnessMode) {
                            return hotBrightnessControls.implicitHeight;
                        }
                        if (activeStandardH > 1) {
                            return activeStandardH;
                        }
                        return hostWindow.fallbackStageSize(hostWindow.renderedStageId, hostWindow.renderedStageMode).h;
                    }

                    readonly property bool isPomodoroPill: hostWindow.renderedStageId === "pomodoro" && !isExpandedMode
                    readonly property int padH: isPomodoroPill ? 0 : (isBrightnessMode ? 12 : (isExpandedMode ? 12 : 6))
                    readonly property int padTop: isPomodoroPill ? 0 : (isBrightnessMode ? 12 : (isExpandedMode ? 10 : 6))
                    readonly property int padBottom: isPomodoroPill ? 0 : (isBrightnessMode ? 12 : (isExpandedMode ? 12 : 6))
                    readonly property int chromeOverheadH: isExpandedMode ? (stageExpandedChrome.implicitHeight + 8) : 0

                    readonly property real liveTargetW: Math.min(
                        hostWindow.effectiveScreenWidth - hostWindow.screenClampMargin * 2,
                        Math.ceil(Math.max(
                            isExpandedMode ? stageExpandedChrome.implicitWidth : 0,
                            liveContentW
                        ) + padH * 2)
                    )

                    readonly property real liveTargetH: Math.ceil(
                        liveContentH + chromeOverheadH + padTop + padBottom
                    )

                    readonly property real liveTargetRadius: {
                        if (isBrightnessMode) return 28;
                        if (isToastMode) return Math.min(28, liveTargetH * 0.5);
                        if (hostWindow.renderedStageId === "iss") {
                            return isExpandedMode ? 28 : liveTargetH * 0.5;
                        }
                        if (hostWindow.renderedStageId === "btdevices"
                            && ShellState.hotIslandId === "btdevices"
                            && !isExpandedMode) {
                            return liveTargetH * 0.5;
                        }
                        if (hostWindow.renderedStageId === "water"
                            && ShellState.hotIslandId === "water"
                            && !isExpandedMode
                            && WaterService.reminderDue) {
                            return liveTargetH * 0.5;
                        }
                        if (hostWindow.renderedStageId === "pomodoro" && !isExpandedMode) {
                            return liveTargetH * 0.5;
                        }
                        return Math.min(Math.max(24, Math.min(28, Theme.radiusExpanded)), liveTargetH * 0.5);
                    }

                    readonly property bool anchoredToDockedSlot: hostWindow.showTopCapsule
                        && hostWindow.renderedStageId !== ""
                        && hostWindow.stripMetrics.positions[hostWindow.renderedStageId] !== undefined

                    readonly property real anchorCenterX: {
                        const info = anchoredToDockedSlot ? hostWindow.stripMetrics.positions[hostWindow.renderedStageId] : null;
                        if (info) {
                            const localCenter = info.x + info.width * 0.5 - islandStripFlickable.contentX;
                            const clampedLocal = Math.max(
                                info.width * 0.5,
                                Math.min(Math.max(info.width * 0.5, islandStripFlickable.width - info.width * 0.5), localCenter)
                            );
                            return topCapsule.x + islandStripContainer.x + clampedLocal;
                        }
                        return hostWindow.effectiveScreenWidth * 0.5;
                    }

                    readonly property real liveTargetX: Math.round(
                        Math.max(
                            hostWindow.screenClampMargin,
                            Math.min(
                                Math.max(hostWindow.screenClampMargin, hostWindow.effectiveScreenWidth - liveTargetW - hostWindow.screenClampMargin),
                                anchorCenterX - liveTargetW * 0.5
                            )
                        )
                    )

                    function latchGeometry() {
                        if (!hostWindow.stageOpen) {
                            return;
                        }
                        latchedW = liveTargetW;
                        latchedH = liveTargetH;
                        latchedX = liveTargetX;
                        latchedRadius = liveTargetRadius;
                    }

                    onLiveTargetWChanged: latchGeometry()
                    onLiveTargetHChanged: latchGeometry()
                    onLiveTargetXChanged: latchGeometry()
                    onLiveTargetRadiusChanged: latchGeometry()

                    Connections {
                        target: hostWindow
                        function onStageOpenChanged() {
                            if (hostWindow.stageOpen) {
                                floatingStageCard.latchGeometry();
                            }
                        }
                    }

                    visible: hostWindow.stageVisible && hostWindow.renderedStageId !== ""
                    x: latchedX
                    y: hostRoot.slideOffsetY + (hostWindow.showTopCapsule
                        ? (hostWindow.topGap + hostWindow.capsuleHeight + hostWindow.stageGap)
                        : hostWindow.topGap)
                    width: Math.max(1, latchedW)
                    height: Math.max(1, latchedH)
                    radius: Math.min(latchedRadius, Math.min(width, height) * 0.5)

                    color: Theme.bgPill
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.09)
                    clip: true
                    antialiasing: true

                    opacity: hostWindow.stageReveal
                    scale: 0.95 + 0.05 * hostWindow.stageReveal
                    transformOrigin: Item.Top
                    transform: Translate {
                        y: Math.round(-6 * (1.0 - hostWindow.stageReveal))
                    }

                    // Keep horizontal anchor slide silky without per-frame layout re-computation on width/height
                    Behavior on x {
                        enabled: hostWindow.stageMorphReady
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }

                    onXChanged: hostMask.changed()
                    onYChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()
                    onHeightChanged: hostMask.changed()

                    // Zone 3 HoverHandler: reliably resets on Wayland when pointer leaves PanelWindow.mask
                    HoverHandler {
                        id: floatingCardHover
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                        acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                    }

                    // Background click surface behind controls: expands extended 3-stage cards, absorbs other clicks
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: (hostWindow.renderedStageMode === "extended"
                            && IslandRegistry.supportsStage(hostWindow.renderedStageId, "expanded"))
                            ? Qt.PointingHandCursor
                            : Qt.ArrowCursor
                        onClicked: {
                            if (hostWindow.renderedStageMode === "extended"
                                && IslandRegistry.supportsStage(hostWindow.renderedStageId, "expanded")) {
                                ShellState.setExpanded(hostWindow.renderedStageId);
                            }
                        }
                    }

                    // Standard island content container (Extended, Expanded with IslandChrome, or Notification Toast)
                    ColumnLayout {
                        id: standardStageLayout
                        visible: !floatingStageCard.isBrightnessMode
                        anchors.fill: parent
                        anchors.leftMargin: floatingStageCard.padH
                        anchors.rightMargin: floatingStageCard.padH
                        anchors.topMargin: floatingStageCard.padTop
                        anchors.bottomMargin: floatingStageCard.padBottom
                        spacing: floatingStageCard.isExpandedMode ? 8 : 0

                        IslandChrome {
                            id: stageExpandedChrome
                            visible: floatingStageCard.isExpandedMode && hostWindow.stageStandardId !== ""
                            Layout.fillWidth: true
                            islandId: hostWindow.stageStandardId
                            title: floatingStageCard.stageMeta ? floatingStageCard.stageMeta.name : hostWindow.stageStandardId
                            icon: floatingStageCard.stageMeta ? floatingStageCard.stageMeta.icon : ""
                            accentColor: floatingStageCard.activeStandardAccent
                            detached: false
                            stage: "expanded"
                            windowRef: hostWindow
                            opacity: (hostWindow.stageStandardId === "iss" && !stageChromeHover.hovered) ? 0.24 : 1.0
                            onCollapseRequested: ShellState.setExpanded("")

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(180)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            HoverHandler {
                                id: stageChromeHover
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus
                                acceptedPointerTypes: PointerDevice.Generic | PointerDevice.Finger | PointerDevice.Cursor | PointerDevice.Pen
                            }
                        }

                        Item {
                            id: standardStageMount
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Repeater {
                                id: stageRepeater
                                model: ScriptModel {
                                    values: hostWindow.stageStandardId !== "" ? [hostWindow.stageStandardId] : []
                                }

                                delegate: Item {
                                    id: stageDelegate

                                    required property string modelData
                                    readonly property var meta: IslandRegistry.get(modelData)
                                    readonly property real loadedW: stageIslandLoader.active
                                        ? Math.max(Theme.islandMinimalSize, stageIslandLoader.item.implicitWidth)
                                        : hostWindow.fallbackStageSize(modelData, hostWindow.renderedStageMode).w
                                    readonly property real loadedH: stageIslandLoader.active
                                        ? Math.max(Theme.islandMinimalSize, stageIslandLoader.item.implicitHeight)
                                        : hostWindow.fallbackStageSize(modelData, hostWindow.renderedStageMode).h
                                    readonly property bool childDragging: (stageIslandLoader.active
                                        && stageIslandLoader.item
                                        && stageIslandLoader.item["dragging"] === true) ? true : false
                                    readonly property color resolvedAccent: (stageIslandLoader.active
                                        && stageIslandLoader.item
                                        && stageIslandLoader.item["dynamicAccent"] !== undefined)
                                        ? stageIslandLoader.item.dynamicAccent
                                        : (modelData === "media"
                                            ? MediaService.coverAccent
                                            : (modelData === "weather"
                                                ? WeatherService.current.accentColor
                                                : IslandRegistry.accentColor(modelData)))

                                    anchors.fill: parent
                                    opacity: stageIslandLoader.active ? 1.0 : 0.0

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.scaledDuration(140)
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Binding {
                                        target: floatingStageCard
                                        property: "activeStandardW"
                                        value: stageDelegate.loadedW
                                    }

                                    Binding {
                                        target: floatingStageCard
                                        property: "activeStandardH"
                                        value: stageDelegate.loadedH
                                    }

                                    Binding {
                                        target: floatingStageCard
                                        property: "activeStandardDragging"
                                        value: stageDelegate.childDragging
                                    }

                                    Binding {
                                        target: floatingStageCard
                                        property: "activeStandardAccent"
                                        value: stageDelegate.resolvedAccent
                                    }

                                    LazyLoader {
                                        id: stageIslandLoader
                                        activeAsync: stageDelegate.meta !== null && stageDelegate.meta.componentUrl.length > 0
                                        source: stageDelegate.meta ? stageDelegate.meta.componentUrl : ""

                                        onActiveChanged: {
                                            if (active && item) {
                                                if (item["suppressLiveToast"] !== undefined) {
                                                    item.suppressLiveToast = false;
                                                }
                                                item.stage = hostWindow.stageEffectiveIslandStage;
                                                item.detached = false;
                                                item.windowRef = hostWindow;
                                                item.parent = stageDelegate;
                                                item.anchors.fill = stageDelegate;
                                            }
                                        }
                                    }

                                    Binding {
                                        when: stageIslandLoader.active
                                        target: stageIslandLoader.active ? stageIslandLoader.item : null
                                        property: "stage"
                                        value: hostWindow.stageEffectiveIslandStage
                                    }

                                    Binding {
                                        when: stageIslandLoader.active
                                        target: stageIslandLoader.active ? stageIslandLoader.item : null
                                        property: "detached"
                                        value: false
                                    }

                                    Binding {
                                        when: stageIslandLoader.active
                                        target: stageIslandLoader.active ? stageIslandLoader.item : null
                                        property: "windowRef"
                                        value: hostWindow
                                    }
                                }
                            }
                        }
                    }

                    // Transient Hot Brightness controls rendered inside the floating stage
                    BrightnessControls {
                        id: hotBrightnessControls
                        visible: floatingStageCard.isBrightnessMode
                        anchors.centerIn: parent
                        controlWidth: Theme.islandExtendedWidth
                        showEmptyFallback: true
                    }
                }

                // -------------------------------------------------------------
                // 4. NATIVE WAYLAND SYSTEM TRAY CONTEXT MENU (#000000 OLED PILL)
                // -------------------------------------------------------------
                TrayContextMenu {
                    id: trayContextMenu
                    z: 40
                    open: hostWindow.showTopCapsule && hostWindow.trayMenuOpenHere
                    visible: open
                    trayItem: hostWindow.trayMenuOpenHere ? hostScope.activeTrayItem : null

                    x: Math.round(
                        Math.max(
                            hostWindow.screenClampMargin,
                            Math.min(
                                Math.max(hostWindow.screenClampMargin, hostWindow.effectiveScreenWidth - width - hostWindow.screenClampMargin),
                                hostScope.activeTrayAnchorX - width * 0.5
                            )
                        )
                    )
                    y: hostRoot.slideOffsetY + hostWindow.topGap + hostWindow.capsuleHeight + hostWindow.stageGap

                    opacity: open ? 1.0 : 0.0
                    scale: open ? 1.0 : 0.94
                    transformOrigin: Item.Top

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutExpo
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.scaledDuration(180)
                            easing.type: Easing.OutExpo
                        }
                    }

                    onXChanged: hostMask.changed()
                    onYChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()
                    onHeightChanged: hostMask.changed()
                    onCloseRequested: hostScope.closeTrayMenu()
                }

                // -------------------------------------------------------------
                // 5. TOP-BAR SCALE CONFIRMATION PILL (WHEN SETTINGS IS CLOSED)
                // -------------------------------------------------------------
                Rectangle {
                    id: scaleConfirmPill
                    z: 50
                    visible: hostWindow.showScaleConfirmPill

                    // Concentric OLED capsule: 28px pills + 6px pad = 40px height, radius 20 = 14 + 6
                    width: Math.min(hostWindow.effectiveScreenWidth - 24, scalePillRow.implicitWidth + 20)
                    height: 40
                    x: Math.round((parent.width - width) * 0.5)
                    y: hostWindow.stageVisible
                        ? (floatingStageCard.y + floatingStageCard.height + 8)
                        : (hostRoot.slideOffsetY + (hostWindow.showTopCapsule
                            ? (hostWindow.topGap + hostWindow.capsuleHeight + hostWindow.stageGap + 2)
                            : hostWindow.topGap))
                    radius: height / 2
                    color: Theme.bgPill
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)
                    antialiasing: true

                    onVisibleChanged: hostMask.changed()
                    onXChanged: hostMask.changed()
                    onYChanged: hostMask.changed()
                    onWidthChanged: hostMask.changed()
                    onHeightChanged: hostMask.changed()

                    Row {
                        id: scalePillRow
                        anchors.centerIn: parent
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7
                            height: 7
                            radius: 3.5
                            color: Theme.toggleActiveBlue
                            antialiasing: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Keep " + Math.round(SettingsService.activeUiScale * 100) + "% Shell Scale?"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Reverting in " + SettingsService.scaleConfirmSecondsLeft + "s..."
                            color: Qt.rgba(1, 1, 1, 0.58)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        // Revert Now subtle frosted pill (height 28, radius 14)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: revertPillTxt.implicitWidth + 18
                            height: 28
                            radius: 14
                            scale: revertPillArea.pressed ? 0.95 : 1.0
                            color: revertPillArea.pressed
                                ? Qt.rgba(1, 1, 1, 0.22)
                                : (revertPillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: revertPillTxt
                                anchors.centerIn: parent
                                text: "Revert Now"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: revertPillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SettingsService.revertPendingUiScale(false)
                            }
                        }

                        // Keep Scale solid Apple blue pill (height 28, radius 14)
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: keepPillTxt.implicitWidth + 18
                            height: 28
                            radius: 14
                            scale: keepPillArea.pressed ? 0.95 : 1.0
                            color: keepPillArea.pressed
                                ? Qt.darker(Theme.toggleActiveBlue, 1.10)
                                : (keepPillArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue)
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: keepPillTxt
                                anchors.centerIn: parent
                                text: "Keep Scale"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: keepPillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SettingsService.confirmPendingUiScale()
                            }
                        }
                    }
                }
            }
        }
    }
}
