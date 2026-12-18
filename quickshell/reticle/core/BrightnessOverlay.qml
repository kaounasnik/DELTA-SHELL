import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

PanelWindow {
    id: brightnessWin

    property real openProgress: 0.0

    readonly property int pillWidth: Theme.islandExpandedWidth

    readonly property bool closingAnimRunning: !ShellState.brightnessOverlayOpen
        && (openAnim.running || openProgress > 0.001)

    // Strictly false when closed so we never hit the empty Region {} click-through trap
    visible: ShellState.brightnessOverlayOpen || closingAnimRunning
    color: "transparent"

    // Anchored top-center directly below the main Dynamic Island
    anchors.top: true
    margins.top: 52

    implicitWidth: pillWidth + 24
    implicitHeight: 380

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-brightness-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.brightnessOverlayOpen
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    mask: Region {
        id: overlayMask
        item: brightnessPill
    }

    HyprlandFocusGrab {
        id: brightnessGrab
        windows: [brightnessWin]
        active: ShellState.brightnessOverlayOpen
        onCleared: {
            if (ShellState.brightnessOverlayOpen) {
                ShellState.closeBrightnessOverlay();
            }
        }
    }

    // Defer brightness refresh probe until after the 180ms open animation completes
    Timer {
        id: refreshDelayTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (ShellState.brightnessOverlayOpen) {
                PowerService.refreshBrightness();
            }
        }
    }

    Component.onDestruction: refreshDelayTimer.stop()

    NumberAnimation {
        id: openAnim
        target: brightnessWin
        property: "openProgress"
    }

    Connections {
        target: ShellState
        function onBrightnessOverlayOpenChanged() {
            openAnim.stop();

            if (ShellState.brightnessOverlayOpen) {
                refreshDelayTimer.restart();

                openAnim.to = 1.0;
                openAnim.duration = Theme.scaledDuration(180);
                openAnim.easing.type = Easing.OutCubic;
                openAnim.start();

                Qt.callLater(() => {
                    if (ShellState.brightnessOverlayOpen) {
                        keyScope.forceActiveFocus();
                    }
                });
            } else {
                refreshDelayTimer.stop();
                openAnim.to = 0.0;
                openAnim.duration = Theme.scaledDuration(130);
                openAnim.easing.type = Easing.InCubic;
                openAnim.start();
            }
        }
    }

    // Concentric Apple HIG capsule pill: outerRadius (28) = sliderRadius (16) + padding (12)
    PillSurface {
        id: brightnessPill

        anchors.horizontalCenter: parent.horizontalCenter
        y: 4

        targetWidth: brightnessWin.pillWidth
        targetHeight: Math.min(352, Math.max(56, Math.ceil(brightnessControls.implicitHeight + 24)))
        targetRadius: 28
        hairlineColor: Qt.rgba(1, 1, 1, 0.10)
        springMotion: false

        opacity: brightnessWin.openProgress
        scale: 0.95 + 0.05 * brightnessWin.openProgress
        transformOrigin: Item.Top
        transform: Translate {
            y: Math.round(-12 * (1.0 - brightnessWin.openProgress))
        }

        onXChanged: overlayMask.changed()
        onWidthChanged: overlayMask.changed()
        onHeightChanged: overlayMask.changed()

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true

            Keys.onEscapePressed: event => {
                ShellState.closeBrightnessOverlay();
                event.accepted = true;
            }

            BrightnessControls {
                id: brightnessControls
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.topMargin: 12
                controlWidth: brightnessWin.pillWidth - 24
                showEmptyFallback: true
            }
        }
    }
}
