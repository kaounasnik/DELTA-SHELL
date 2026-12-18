import QtQuick
import Quickshell
import Quickshell.Wayland
import "../core"
import "../components"
import "../services"

// Phase 9: Full-screen multi-monitor unlocked Screensaver Overlay.
// - 0% idle CPU when inactive (PanelWindow visible: false, ScreensaverHost running: false)
// - Covers every monitor on WlrLayer.Overlay with solid #000000 OLED backdrop
// - Strictly unlocked: any keypress, click, wheel, touch, or pointer movement > 12px dismisses
//   cleanly back to the desktop with zero password prompt
// - Session locking is governed exclusively by hypridle -> lockSilent (in LockScreen.qml)
Scope {
    id: saverRoot

    readonly property bool active: ScreensaverService.overlayActive && !ShellState.screenLocked

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: saverWin

            required property var modelData
            screen: modelData

            visible: saverRoot.active
            color: "#000000"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "reticle-screensaver"
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property bool _inputArmed: false
            property bool _hasAnchor: false
            property real _anchorX: 0
            property real _anchorY: 0
            property real _fadeAlpha: 0.0

            function _syncVisibleState() {
                if (visible) {
                    _inputArmed = false;
                    _hasAnchor = false;
                    _anchorX = 0;
                    _anchorY = 0;
                    _fadeAlpha = 0.0;
                    armTimer.restart();
                    fadeInAnim.restart();
                    Qt.callLater(() => {
                        if (saverWin.visible) {
                            keyScope.forceActiveFocus();
                        }
                    });
                } else {
                    armTimer.stop();
                    fadeInAnim.stop();
                    _inputArmed = false;
                    _hasAnchor = false;
                    _fadeAlpha = 0.0;
                }
            }

            onVisibleChanged: _syncVisibleState()
            Component.onCompleted: {
                if (visible) {
                    _syncVisibleState();
                }
            }
            Component.onDestruction: {
                armTimer.stop();
                fadeInAnim.stop();
            }

            // Brief arming delay so the click/key that invoked Preview/Start doesn't immediately dismiss
            Timer {
                id: armTimer
                interval: 320
                repeat: false
                onTriggered: {
                    if (saverWin.visible) {
                        saverWin._inputArmed = true;
                        keyScope.forceActiveFocus();
                    }
                }
            }

            NumberAnimation {
                id: fadeInAnim
                target: saverWin
                property: "_fadeAlpha"
                from: 0.0
                to: 1.0
                duration: Theme.scaledDuration(240)
                easing.type: Easing.OutExpo
            }

            // Solid pure #000000 OLED backdrop
            Rectangle {
                anchors.fill: parent
                color: "#000000"
            }

            FocusScope {
                id: keyScope
                anchors.fill: parent
                focus: saverWin.visible
                opacity: saverWin._fadeAlpha

                Keys.onPressed: event => {
                    if (!saverWin._inputArmed) {
                        event.accepted = true;
                        return;
                    }
                    event.accepted = true;
                    ScreensaverService.stopScreensaver();
                }

                // Active screensaver plugin host (strictly 0% CPU when saverWin.visible === false)
                ScreensaverHost {
                    id: fullHost
                    anchors.fill: parent
                    screensaverItem: ScreensaverService.selectedScreensaver
                    running: saverWin.visible
                    isPreview: false
                    accentColor: Theme.systemAccent
                    reloadRevision: ScreensaverService.reloadRevision
                }

                // Pointer / touch wake capture with 12px movement deadzone to ignore desk vibration
                MouseArea {
                    anchors.fill: parent
                    enabled: saverWin.visible
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                    cursorShape: Qt.BlankCursor

                    onPressed: {
                        if (saverWin._inputArmed) {
                            ScreensaverService.stopScreensaver();
                        }
                    }

                    onWheel: {
                        if (saverWin._inputArmed) {
                            ScreensaverService.stopScreensaver();
                        }
                    }

                    onPositionChanged: mouse => {
                        if (!saverWin._inputArmed) {
                            return;
                        }
                        if (!saverWin._hasAnchor) {
                            saverWin._anchorX = mouse.x;
                            saverWin._anchorY = mouse.y;
                            saverWin._hasAnchor = true;
                            return;
                        }
                        const dx = mouse.x - saverWin._anchorX;
                        const dy = mouse.y - saverWin._anchorY;
                        if ((dx * dx + dy * dy) > (12 * 12)) {
                            ScreensaverService.stopScreensaver();
                        }
                    }
                }
            }
        }
    }
}
