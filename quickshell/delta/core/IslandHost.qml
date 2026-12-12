import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

Scope {
    id: hostScope

    // Clicking anywhere outside an expanded docked or transient island collapses it cleanly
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
        active: ShellState.expandedId !== "" && windows.length > 0
        onCleared: {
            if (ShellState.expandedId !== "") {
                ShellState.collapseAll();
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
            readonly property bool hasExpandedIsland: ShellState.expandedId !== ""
            readonly property bool hasHotIsland: ShellState.hotIslandId !== ""

            // Transient island mounted temporarily when hot (or manually expanded from hot) without mutating dockedIds
            readonly property string transientIslandId: {
                if (ShellState.hotIslandId !== "" && !ShellState.isDocked(ShellState.hotIslandId)) {
                    return ShellState.hotIslandId;
                }
                if (ShellState.expandedId !== "" && !ShellState.isDocked(ShellState.expandedId)) {
                    return ShellState.expandedId;
                }
                return "";
            }
            readonly property bool isTransientBrightness: transientIslandId === "brightness"
            readonly property bool isTransientStandard: transientIslandId !== "" && !isTransientBrightness
            readonly property bool hasVisibleIslands: hasDockedIslands || transientIslandId !== ""
            readonly property bool shouldShowHost: !isFullscreen
                || hasHotIsland
                || (ShellState.expandedId !== "" && !ShellState.isDocked(ShellState.expandedId))

            readonly property int topGap: 4

            // Fixed exclusive zone strictly equal to topGap (4) + minimal pill height (32 + 5*2 = 42) = 46px.
            // NEVER bound to mainPill.height so tiled Hyprland windows stay cleanly below the top bar
            // while hovering/expanding islands overflows smoothly downward with zero window reflow.
            readonly property int fixedExclusiveZone: topGap + Theme.islandMinimalSize + Theme.pillPadding * 2

            property real revealProgress: 1.0
            property bool initialized: false
            property bool fullscreenHotOverlay: false
            readonly property bool hidingAnimRunning: !shouldShowHost
                && (revealAnim.running || revealProgress > 0.001)

            // Unmap completely once the slide-out completes so zero pointer events are stolen in fullscreen
            visible: shouldShowHost || hidingAnimRunning
            color: "transparent"
            anchors.top: true
            margins.top: 0

            // Generous static transparent Wayland surface envelope so morphing
            // never forces surface reallocation or compositor reflow.
            implicitWidth: 760
            implicitHeight: 460

            // Reserve fixed top screen space for the minimal bar only; stay 0 in fullscreen even during hot popups
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: isFullscreen ? 0 : fixedExclusiveZone

            WlrLayershell.namespace: "delta-island"
            // Sits on Top normally; promotes strictly to Overlay for transient hot popups over fullscreen apps
            WlrLayershell.layer: fullscreenHotOverlay ? WlrLayer.Overlay : WlrLayer.Top
            // Switches to OnDemand strictly while an expanded island needs text input (e.g. Wi-Fi PSK)
            WlrLayershell.keyboardFocus: (shouldShowHost && ShellState.islandNeedsKeyboard)
                ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None

            // Tight pointer mask covering strictly the centered pill + top-edge pull strip
            mask: Region {
                id: pillMask
                item: hitEnvelope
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
                revealProgress = shouldShowHost ? 1.0 : 0.0;
                fullscreenHotOverlay = isFullscreen && shouldShowHost;
                initialized = true;
            }

            onIsFullscreenChanged: {
                if (isFullscreen) {
                    ShellState.collapseAll();
                    if (!shouldShowHost) {
                        fullscreenHotOverlay = false;
                    }
                } else {
                    fullscreenHotOverlay = false;
                }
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
                    Qt.callLater(() => pillMask.changed());
                }
            }

            // Contiguous centered hit envelope (top-edge touch strip + live unified main pill)
            Item {
                id: hitEnvelope

                anchors.top: parent.top
                anchors.topMargin: Math.round(-(1.0 - hostWindow.revealProgress) * (Math.max(hostWindow.fixedExclusiveZone, Math.ceil(mainPill.height)) + 16))
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(96, mainPill.width)
                height: hostWindow.topGap + mainPill.height
                opacity: hostWindow.revealProgress
                enabled: hostWindow.shouldShowHost

                onXChanged: pillMask.changed()
                onYChanged: pillMask.changed()
                onWidthChanged: pillMask.changed()
                onHeightChanged: pillMask.changed()

                // Touch & pointer downward swipe (> 32px) opens Control Center
                DragHandler {
                    id: pullDownHandler
                    target: null
                    acceptedDevices: PointerDevice.AllDevices
                    xAxis.enabled: false
                    yAxis.enabled: true
                    dragThreshold: 6

                    property bool triggeredThisDrag: false

                    onActiveChanged: {
                        if (!active) {
                            triggeredThisDrag = false;
                        }
                    }

                    onCentroidChanged: {
                        if (!active || triggeredThisDrag || ShellState.controlCenterOpen || hostWindow.isFullscreen) {
                            return;
                        }
                        const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                        if (dy > 32) {
                            triggeredThisDrag = true;
                            ShellState.toggleControlCenter();
                        }
                    }
                }

                // Unified top-center Dynamic Island capsule (#000000)
                PillSurface {
                    id: mainPill

                    anchors.top: parent.top
                    anchors.topMargin: hostWindow.topGap
                    anchors.horizontalCenter: parent.horizontalCenter

                    targetWidth: pillRow.implicitWidth + Theme.pillPadding * 2
                    targetHeight: pillRow.implicitHeight + Theme.pillPadding * 2
                    targetRadius: {
                        if (hostWindow.hasExpandedIsland) return Theme.radiusExpanded;
                        if (hostWindow.isTransientBrightness) return 28;
                        return Theme.radiusFull;
                    }
                    springMotion: true

                    onWidthChanged: pillMask.changed()
                    onHeightChanged: pillMask.changed()

                    // Clicking the capsule background opens/closes Control Center
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!hostWindow.isFullscreen) {
                                ShellState.toggleControlCenter();
                            }
                        }
                    }

                    RowLayout {
                        id: pillRow
                        anchors.centerIn: parent
                        spacing: Theme.slotSpacing

                        // Permanent 5-dot paged Workspace Manager (always present, never an island)
                        WorkspaceDots {
                            id: workspaceDots
                        }

                        // Minimal vertical hairline divider when 1+ docked or transient islands are visible
                        Rectangle {
                            visible: hostWindow.hasVisibleIslands
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 16
                            color: Theme.borderHairline
                        }

                        // Active docked islands
                        Repeater {
                            model: ScriptModel {
                                values: ShellState.dockedIds
                            }

                            delegate: DockedIslandSlot {
                                required property string modelData
                                islandId: modelData
                                hostWindowRef: hostWindow
                            }
                        }

                        // Transient hot (or manually expanded from hot) standard island when NOT docked
                        Repeater {
                            model: ScriptModel {
                                values: hostWindow.isTransientStandard ? [hostWindow.transientIslandId] : []
                            }

                            delegate: DockedIslandSlot {
                                required property string modelData
                                islandId: modelData
                                hostWindowRef: hostWindow
                                transientSlot: true
                            }
                        }

                        // Transient promoted thick-capsule Hot Brightness view
                        Repeater {
                            model: hostWindow.isTransientBrightness ? 1 : 0

                            delegate: Item {
                                id: hotBrightnessSlot

                                readonly property string pauseKey: "hot-brightness:" + hostWindow.screenName
                                readonly property bool interacting: hotBrightHover.hovered || hotBrightnessControls.dragging

                                Layout.alignment: Qt.AlignVCenter
                                // 7px inner padding + 5px pillPadding = 12px concentric margin around 32px (r=16) sliders -> outer r=28
                                implicitWidth: hotBrightnessControls.implicitWidth + 14
                                implicitHeight: hotBrightnessControls.implicitHeight + 14

                                onInteractingChanged: {
                                    ShellState.setHotPauseSource(pauseKey, interacting);
                                }

                                Component.onDestruction: {
                                    ShellState.setHotPauseSource(pauseKey, false);
                                }

                                // Absorb background clicks inside the brightness hot slot so Control Center does not open
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                }

                                HoverHandler {
                                    id: hotBrightHover
                                }

                                BrightnessControls {
                                    id: hotBrightnessControls
                                    anchors.centerIn: parent
                                    controlWidth: Theme.islandExtendedWidth
                                    showEmptyFallback: true
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
