import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../services"

PanelWindow {
    id: pillWindow

    property real pillProgress: 0.0
    property bool hovered: false
    property bool pressing: false

    readonly property bool wantVisible: TabletService.homePillVisible && !ShellState.screenLocked

    visible: wantVisible || pillAnim.running || pillProgress > 0.001
    color: "transparent"

    anchors.bottom: true
    margins.bottom: 6

    implicitWidth: 220
    implicitHeight: 34

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-home-pill"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    mask: Region {
        id: pillMask
        item: pillHitArea
    }

    NumberAnimation {
        id: pillAnim
        target: pillWindow
        property: "pillProgress"
    }

    function _syncVisibility() {
        pillAnim.stop();
        if (wantVisible) {
            pillAnim.to = 1.0;
            pillAnim.duration = Theme.scaledDuration(220);
            pillAnim.easing.type = Easing.OutExpo;
            pillAnim.start();
        } else {
            visualPill.dragX = 0;
            visualPill.dragY = 0;
            pressing = false;
            pillAnim.to = 0.0;
            pillAnim.duration = Theme.scaledDuration(130);
            pillAnim.easing.type = Easing.InCubic;
            pillAnim.start();
        }
    }

    onWantVisibleChanged: _syncVisibility()

    Component.onCompleted: {
        if (wantVisible) {
            pillProgress = 1.0;
        }
    }

    Item {
        id: pillHitArea
        anchors.centerIn: parent
        width: 176
        height: 28

        onXChanged: pillMask.changed()
        onYChanged: pillMask.changed()
        onWidthChanged: pillMask.changed()
        onHeightChanged: pillMask.changed()

        // GPU-composited inner pill only (PanelWindow geometry is never animated)
        Rectangle {
            id: visualPill
            anchors.centerIn: parent
            width: 132
            height: 5
            radius: height / 2
            antialiasing: true

            property real dragX: 0.0
            property real dragY: 0.0

            color: {
                if (pillWindow.pressing) return Theme.textPrimary;
                if (pillWindow.hovered) return Theme.isLight ? Qt.rgba(0.10, 0.10, 0.12, 0.88) : Qt.rgba(1, 1, 1, 0.88);
                return Theme.isLight ? Qt.rgba(0.12, 0.12, 0.14, 0.54) : Qt.rgba(1, 1, 1, 0.52);
            }
            border.width: 1
            border.color: Theme.isLight ? Qt.rgba(1, 1, 1, 0.35) : Qt.rgba(0, 0, 0, 0.45)

            opacity: pillWindow.pillProgress
            scale: (0.86 + 0.14 * pillWindow.pillProgress)
                * (pillWindow.pressing ? 1.08 : (pillWindow.hovered ? 1.04 : 1.0))
            transformOrigin: Item.Center
            transform: Translate {
                x: visualPill.dragX
                y: Math.round((1.0 - pillWindow.pillProgress) * 14.0) + visualPill.dragY
            }

            Behavior on color {
                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                NumberAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
            }
            Behavior on dragX {
                NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutExpo }
            }
            Behavior on dragY {
                NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutExpo }
            }
        }

        MouseArea {
            id: gestureArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor

            property real pressX: 0
            property real pressY: 0
            property bool triggered: false

            onEntered: pillWindow.hovered = true
            onExited: pillWindow.hovered = false

            onPressed: mouse => {
                pressX = mouse.x;
                pressY = mouse.y;
                triggered = false;
                pillWindow.pressing = true;
            }

            onPositionChanged: mouse => {
                if (!pressed) return;
                const dx = mouse.x - pressX;
                const dy = mouse.y - pressY;
                visualPill.dragX = Math.max(-14, Math.min(14, dx * 0.22));
                visualPill.dragY = Math.max(-12, Math.min(4, dy * 0.22));

                if (!triggered) {
                    if (dy < -36 && Math.abs(dy) > Math.abs(dx)) {
                        triggered = true;
                        ShellState.openLauncher("");
                    } else if (dx < -48 && Math.abs(dx) > Math.abs(dy)) {
                        triggered = true;
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "r+1" })');
                    } else if (dx > 48 && Math.abs(dx) > Math.abs(dy)) {
                        triggered = true;
                        Hyprland.dispatch('hl.dsp.focus({ workspace = "r-1" })');
                    }
                }
            }

            onReleased: mouse => {
                const dx = mouse.x - pressX;
                const dy = mouse.y - pressY;
                const dist = Math.hypot(dx, dy);
                pillWindow.pressing = false;
                visualPill.dragX = 0;
                visualPill.dragY = 0;

                if (!triggered && dist < 14) {
                    ShellState.toggleLauncher();
                }
            }

            onCanceled: {
                pillWindow.pressing = false;
                visualPill.dragX = 0;
                visualPill.dragY = 0;
                triggered = false;
            }
        }
    }
}
