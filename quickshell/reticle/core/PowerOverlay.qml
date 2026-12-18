import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

Scope {
    id: powerRoot

    property string activeScreenName: ""

    readonly property int wellDiameter: 56
    readonly property int wellSpacing: 12
    readonly property int pillPadding: 12

    readonly property var powerActions: [
        {
            id: "poweroff",
            label: "Power Off",
            accentToken: "critical",
            run: function() { SystemService.powerOff(); }
        },
        {
            id: "reboot",
            label: "Restart",
            accentToken: "positive",
            run: function() { SystemService.reboot(); }
        },
        {
            id: "suspend",
            label: "Sleep",
            accentToken: "focus",
            run: function() { SystemService.suspend(); }
        },
        {
            id: "lock",
            label: "Lock",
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

    // Single-pass half-blur privacy scrim + centered concentric #000000 power capsule
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: powerWin

            required property var modelData
            screen: modelData

            property real enterProgress: 0.0
            property int hoveredIndex: -1
            property int focusedIndex: -1
            property string lastActiveLabel: ""

            readonly property int activeIndex: hoveredIndex >= 0 ? hoveredIndex : focusedIndex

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

            readonly property bool closingAnimRunning: !ShellState.powerOverlayOpen
                && (openAnim.running || enterProgress > 0.001)

            // Strictly false when closed; keyboard focus releases immediately on close
            visible: ShellState.powerOverlayOpen || closingAnimRunning
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "reticle-power-overlay"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (ShellState.powerOverlayOpen && isTargetScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            onActiveIndexChanged: {
                if (activeIndex >= 0 && activeIndex < powerRoot.powerActions.length) {
                    lastActiveLabel = powerRoot.powerActions[activeIndex].label;
                }
            }

            function triggerAction(idx) {
                if (!ShellState.powerOverlayOpen) {
                    return;
                }
                if (idx < 0 || idx >= powerRoot.powerActions.length) {
                    return;
                }
                const action = powerRoot.powerActions[idx];
                ShellState.closePowerOverlay();
                action.run();
            }

            NumberAnimation {
                id: openAnim
                target: powerWin
                property: "enterProgress"
            }

            function _handleOpenStateChanged() {
                openAnim.stop();

                if (ShellState.powerOverlayOpen) {
                    powerWin.hoveredIndex = -1;
                    powerWin.focusedIndex = -1;

                    openAnim.to = 1.0;
                    openAnim.duration = Theme.scaledDuration(180);
                    openAnim.easing.type = Easing.OutCubic;
                    openAnim.start();

                    if (powerWin.isTargetScreen) {
                        Qt.callLater(() => {
                            if (ShellState.powerOverlayOpen && powerWin.isTargetScreen) {
                                rootScope.forceActiveFocus();
                            }
                        });
                    }
                } else {
                    powerWin.hoveredIndex = -1;
                    powerWin.focusedIndex = -1;

                    openAnim.to = 0.0;
                    openAnim.duration = Theme.scaledDuration(130);
                    openAnim.easing.type = Easing.InCubic;
                    openAnim.start();
                }
            }

            Component.onCompleted: {
                if (ShellState.powerOverlayOpen) {
                    _handleOpenStateChanged();
                }
            }

            Connections {
                target: ShellState
                function onPowerOverlayOpenChanged() {
                    powerWin._handleOpenStateChanged();
                }
            }

            FocusScope {
                id: rootScope
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (!ShellState.powerOverlayOpen) {
                        return;
                    }

                    const count = powerRoot.powerActions.length;

                    if (event.key === Qt.Key_Escape) {
                        ShellState.closePowerOverlay();
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                        powerWin.hoveredIndex = -1;
                        powerWin.focusedIndex = (powerWin.focusedIndex < 0)
                            ? 0
                            : (powerWin.focusedIndex + 1) % count;
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                        powerWin.hoveredIndex = -1;
                        powerWin.focusedIndex = (powerWin.focusedIndex < 0)
                            ? (count - 1)
                            : (powerWin.focusedIndex - 1 + count) % count;
                        event.accepted = true;
                        return;
                    }

                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        if (powerWin.activeIndex >= 0) {
                            powerWin.triggerAction(powerWin.activeIndex);
                        }
                        event.accepted = true;
                    }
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
                    enabled: ShellState.powerOverlayOpen
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: ShellState.closePowerOverlay()
                }

                // z: 10 — Centered pure #000000 concentric pill container
                // outerRadius (40) = wellRadius (28) + pillPadding (12)
                Rectangle {
                    id: powerPill
                    visible: powerWin.isTargetScreen
                    anchors.centerIn: parent
                    z: 10

                    width: (powerRoot.powerActions.length * powerRoot.wellDiameter)
                        + ((powerRoot.powerActions.length - 1) * powerRoot.wellSpacing)
                        + (2 * powerRoot.pillPadding)
                    height: powerRoot.wellDiameter + (2 * powerRoot.pillPadding)
                    radius: height / 2

                    color: Theme.bgPill
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.10)
                    antialiasing: true

                    opacity: powerWin.enterProgress
                    scale: 0.92 + 0.08 * powerWin.enterProgress
                    transformOrigin: Item.Center

                    // Prevent interior pill background clicks from hitting scrim dismiss
                    MouseArea {
                        anchors.fill: parent
                        enabled: ShellState.powerOverlayOpen
                    }

                    Row {
                        id: actionsRow
                        anchors.centerIn: parent
                        spacing: powerRoot.wellSpacing

                        Repeater {
                            model: powerRoot.powerActions

                            delegate: Rectangle {
                                id: actionWell

                                required property var modelData
                                required property int index

                                readonly property color accent: Theme.accentByToken(modelData.accentToken)
                                readonly property bool isHighlighted: powerWin.activeIndex === index
                                readonly property bool isPressed: btnArea.pressed

                                width: powerRoot.wellDiameter
                                height: powerRoot.wellDiameter
                                radius: width / 2
                                antialiasing: true
                                transformOrigin: Item.Center

                                // Quiet frosted well at rest, solid Apple semantic fill on hover/focus
                                color: (isPressed || isHighlighted) ? accent : Qt.rgba(1, 1, 1, 0.10)
                                border.width: 0
                                opacity: isPressed ? 0.88 : 1.0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(90)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                states: [
                                    State {
                                        name: "pressed"
                                        when: actionWell.isPressed
                                        PropertyChanges {
                                            actionWell.scale: 0.94
                                        }
                                    },
                                    State {
                                        name: "highlighted"
                                        when: actionWell.isHighlighted
                                        PropertyChanges {
                                            actionWell.scale: 1.04
                                        }
                                    }
                                ]

                                transitions: [
                                    Transition {
                                        to: "pressed"
                                        NumberAnimation {
                                            property: "scale"
                                            duration: Theme.scaledDuration(65)
                                            easing.type: Easing.OutQuad
                                        }
                                    },
                                    Transition {
                                        from: "*"
                                        to: "*"
                                        NumberAnimation {
                                            property: "scale"
                                            duration: Theme.scaledDuration(210)
                                            easing.type: Easing.OutExpo
                                        }
                                    }
                                ]

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.scaledDuration(150)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                PowerActionIcon {
                                    anchors.centerIn: parent
                                    kind: actionWell.modelData.id
                                    iconSize: 24
                                    strokeWidth: 2.4
                                    iconColor: (actionWell.isHighlighted || actionWell.isPressed)
                                        ? "#FFFFFF"
                                        : Qt.rgba(0.96, 0.96, 0.97, 0.92)

                                    Behavior on iconColor {
                                        ColorAnimation {
                                            duration: Theme.scaledDuration(150)
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }

                                MouseArea {
                                    id: btnArea
                                    anchors.fill: parent
                                    enabled: ShellState.powerOverlayOpen
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: Qt.PointingHandCursor

                                    onEntered: {
                                        powerWin.hoveredIndex = actionWell.index;
                                        powerWin.focusedIndex = -1;
                                    }

                                    onExited: {
                                        if (powerWin.hoveredIndex === actionWell.index) {
                                            powerWin.hoveredIndex = -1;
                                        }
                                    }

                                    onClicked: powerWin.triggerAction(actionWell.index)
                                }
                            }
                        }
                    }
                }

                // Quiet progressive disclosure: reveals only the active action label below the pill
                Item {
                    visible: powerWin.isTargetScreen
                    z: 10
                    anchors.top: powerPill.bottom
                    anchors.topMargin: powerWin.activeIndex < 0 ? 16 : 12
                    anchors.horizontalCenter: powerPill.horizontalCenter
                    width: activeActionLabel.implicitWidth
                    height: activeActionLabel.implicitHeight
                    opacity: powerWin.enterProgress

                    Behavior on anchors.topMargin {
                        NumberAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Text {
                        id: activeActionLabel
                        anchors.centerIn: parent
                        text: powerWin.lastActiveLabel
                        color: Qt.rgba(1, 1, 1, 0.86)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                        opacity: powerWin.activeIndex >= 0 ? 1.0 : 0.0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.scaledDuration(150)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }
    }
}
