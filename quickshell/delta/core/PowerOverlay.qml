import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

Scope {
    id: powerRoot

    property string activeScreenName: ""

    readonly property var powerActions: [
        {
            id: "poweroff",
            label: "Power Off",
            glyph: "\uf011",
            accentToken: "critical",
            run: function() { SystemService.powerOff(); }
        },
        {
            id: "reboot",
            label: "Restart",
            glyph: "\uf021",
            accentToken: "positive",
            run: function() { SystemService.reboot(); }
        },
        {
            id: "suspend",
            label: "Sleep",
            glyph: "\uf186",
            accentToken: "focus",
            run: function() { SystemService.suspend(); }
        },
        {
            id: "lock",
            label: "Lock",
            glyph: "\uf023",
            accentToken: "telemetry",
            run: function() { SystemService.lock(); }
        }
    ]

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
        function onPowerOverlayOpenChanged() {
            if (ShellState.powerOverlayOpen) {
                powerRoot.activeScreenName = powerRoot.resolveFocusedScreenName();
            }
        }
    }

    // Single-pass half-blur privacy scrim + centered #000000 power pill (matches PolkitOverlay)
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: powerWin

            required property var modelData
            screen: modelData

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = powerRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            // Immediately unmaps when closed (zero lockout risk)
            visible: ShellState.powerOverlayOpen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "delta-power-overlay"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (ShellState.powerOverlayOpen && isTargetScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            property real enterProgress: 0.0

            NumberAnimation {
                id: enterAnim
                target: powerWin
                property: "enterProgress"
                from: 0.0
                to: 1.0
                duration: Theme.scaledDuration(170)
                easing.type: Easing.OutCubic
            }

            onVisibleChanged: {
                if (visible) {
                    enterAnim.restart();
                    if (isTargetScreen) {
                        Qt.callLater(() => {
                            if (ShellState.powerOverlayOpen && powerWin.isTargetScreen) {
                                rootScope.forceActiveFocus();
                            }
                        });
                    }
                } else {
                    enterAnim.stop();
                    enterProgress = 0.0;
                }
            }

            FocusScope {
                id: rootScope
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: event => {
                    ShellState.closePowerOverlay();
                    event.accepted = true;
                }

                // z: 0 — Flat translucent privacy scrim over single compositor blur pass
                Rectangle {
                    anchors.fill: parent
                    z: 0
                    color: Qt.rgba(0.02, 0.02, 0.03, 0.50)
                    opacity: powerWin.enterProgress
                }

                // z: 1 — Click anywhere outside the pill dismisses cleanly
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: ShellState.closePowerOverlay()
                }

                // z: 10 — Centered pure #000000 full-pill container with 4 semantic circle buttons
                Rectangle {
                    id: powerPill
                    visible: powerWin.isTargetScreen
                    anchors.centerIn: parent
                    z: 10

                    implicitWidth: actionsRow.implicitWidth + 56
                    implicitHeight: actionsRow.implicitHeight + 36
                    width: implicitWidth
                    height: implicitHeight
                    radius: height / 2

                    color: Theme.bgPill
                    border.width: 1
                    border.color: Theme.borderHairline
                    antialiasing: true

                    opacity: powerWin.enterProgress
                    scale: 0.94 + 0.06 * powerWin.enterProgress
                    transformOrigin: Item.Center

                    // Prevent interior pill background clicks from hitting scrim dismiss
                    MouseArea {
                        anchors.fill: parent
                    }

                    Row {
                        id: actionsRow
                        anchors.centerIn: parent
                        spacing: 24

                        Repeater {
                            model: powerRoot.powerActions

                            delegate: Item {
                                id: actionSlot

                                required property var modelData
                                readonly property color accent: Theme.accentByToken(modelData.accentToken)

                                width: 72
                                height: 80

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 9

                                    Rectangle {
                                        id: circleBtn
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 56
                                        height: 56
                                        radius: 28
                                        antialiasing: true

                                        color: btnArea.containsMouse
                                            ? Theme.accentSurface(actionSlot.accent, 0.24)
                                            : Theme.accentSurface(actionSlot.accent, 0.14)
                                        border.width: 1
                                        border.color: btnArea.containsMouse
                                            ? actionSlot.accent
                                            : Theme.accentSurface(actionSlot.accent, 0.55)

                                        scale: btnArea.pressed ? 0.93 : (btnArea.containsMouse ? 1.08 : 1.0)

                                        Behavior on scale {
                                            NumberAnimation {
                                                duration: Theme.scaledDuration(140)
                                                easing.type: Easing.OutCubic
                                            }
                                        }

                                        Behavior on color {
                                            ColorAnimation { duration: Theme.animFast }
                                        }

                                        Behavior on border.color {
                                            ColorAnimation { duration: Theme.animFast }
                                        }

                                        IconGlyph {
                                            anchors.centerIn: parent
                                            glyph: actionSlot.modelData.glyph
                                            color: actionSlot.accent
                                            size: 20
                                        }
                                    }

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: actionSlot.modelData.label
                                        color: btnArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        font.weight: btnArea.containsMouse ? Font.Medium : Font.Normal
                                        textFormat: Text.PlainText

                                        Behavior on color {
                                            ColorAnimation { duration: Theme.animFast }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: btnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        ShellState.closePowerOverlay();
                                        actionSlot.modelData.run();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
