import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "."
import "../components"
import "../services"

Scope {
    id: overlayRoot

    property string promptScreenName: ""

    // Bulletproof monitor resolution: prefers Hyprland.focusedMonitor if present in
    // Quickshell.screens, otherwise falls back to Quickshell.screens[0].
    readonly property string effectivePromptScreenName: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        if (promptScreenName.length > 0) {
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i] && screens[i].name === promptScreenName) {
                    return promptScreenName;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    function resolvePromptScreenName() {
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
        promptScreenName = resolvePromptScreenName();
    }

    Connections {
        target: PolkitService
        function onIsActiveChanged() {
            if (PolkitService.isActive) {
                overlayRoot.promptScreenName = overlayRoot.resolvePromptScreenName();
            }
        }
    }

    // Single WlrLayer.Overlay PanelWindow per monitor:
    // Flat crimson scrim (z: 0) + crisp Hyprland-tile auth window (z: 10).
    // Single compositor blur pass applies cleanly behind this surface only.
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: promptWin

            required property var modelData
            screen: modelData

            readonly property bool isPromptScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = overlayRoot.effectivePromptScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            // Immediately unmaps when inactive (zero lockout risk)
            visible: PolkitService.isActive
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "reticle-polkit-prompt"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (PolkitService.isActive && isPromptScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            property real enterProgress: 0.0

            NumberAnimation {
                id: enterAnim
                target: promptWin
                property: "enterProgress"
                from: 0.0
                to: 1.0
                duration: Theme.scaledDuration(160)
                easing.type: Easing.OutCubic
            }

            function scheduleInputFocus() {
                if (!PolkitService.isActive || !promptWin.isPromptScreen) {
                    return;
                }
                Qt.callLater(() => {
                    if (PolkitService.isActive && promptWin.isPromptScreen) {
                        rootFocusScope.forceActiveFocus();
                        passwordInput.forceActiveFocus();
                    }
                });
                focusSafetyTimer.restart();
            }

            Timer {
                id: focusSafetyTimer
                interval: 45
                repeat: false
                onTriggered: {
                    if (PolkitService.isActive && promptWin.isPromptScreen) {
                        passwordInput.forceActiveFocus();
                    }
                }
            }

            onVisibleChanged: {
                if (visible) {
                    enterAnim.restart();
                    if (isPromptScreen) {
                        passwordInput.text = "";
                        cardHost.shakeOffset = 0;
                        scheduleInputFocus();
                    }
                } else {
                    enterAnim.stop();
                    focusSafetyTimer.stop();
                    enterProgress = 0.0;
                    passwordInput.text = "";
                    cardHost.shakeOffset = 0;
                }
            }

            Connections {
                target: PolkitService

                function onIsActiveChanged() {
                    if (PolkitService.isActive && promptWin.isPromptScreen) {
                        passwordInput.text = "";
                        cardHost.shakeOffset = 0;
                        promptWin.scheduleInputFocus();
                    }
                }

                function onReadyForInput() {
                    if (PolkitService.isActive && promptWin.isPromptScreen) {
                        promptWin.scheduleInputFocus();
                    }
                }

                function onAuthFailed(reason) {
                    if (!promptWin.isPromptScreen) {
                        return;
                    }
                    passwordInput.text = "";
                    shakeAnim.restart();
                    promptWin.scheduleInputFocus();
                }
            }

            // Root FocusScope ensures Escape always cancels even if TextInput loses focus
            FocusScope {
                id: rootFocusScope
                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: event => {
                    PolkitService.cancel();
                    event.accepted = true;
                }

                // z: 0 — Flat, light crimson scrim over single compositor blur pass
                Rectangle {
                    id: scrimFill
                    anchors.fill: parent
                    z: 0
                    color: Qt.rgba(0.03, 0.0, 0.005, 0.52)
                    opacity: promptWin.enterProgress
                }

                // z: 1 — Clicking anywhere outside the frame on the scrim cancels cleanly
                MouseArea {
                    id: scrimCancelArea
                    anchors.fill: parent
                    z: 1
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: PolkitService.cancel()
                }

                // z: 10 — Utilitarian Hyprland-tile auth frame (active monitor only)
                Item {
                    id: cardHost
                    visible: promptWin.isPromptScreen
                    anchors.centerIn: parent
                    z: 10
                    width: 320
                    height: promptWindow.implicitHeight

                    property real shakeOffset: 0

                    readonly property bool showStatusLine: PolkitService.authenticating
                        || PolkitService.errorMessage.length > 0

                    function submitCurrentPassword() {
                        if (PolkitService.authenticating || !PolkitService.isResponseRequired) {
                            return;
                        }
                        PolkitService.submit(passwordInput.text);
                    }

                    SequentialAnimation {
                        id: shakeAnim
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: -10; duration: 40; easing.type: Easing.OutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 10; duration: 50; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: -7; duration: 45; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 5; duration: 40; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 0; duration: 40; easing.type: Easing.OutQuad }
                    }

                    Rectangle {
                        id: promptWindow

                        x: cardHost.shakeOffset
                        y: Math.round(8 * (1.0 - promptWin.enterProgress))
                        width: cardHost.width
                        implicitHeight: tileLayout.implicitHeight + 44
                        height: implicitHeight

                        color: Theme.bgPill
                        radius: Theme.windowRadius
                        border.width: Theme.windowBorderWidth
                        border.color: Theme.critical
                        clip: true
                        antialiasing: true

                        opacity: promptWin.enterProgress
                        scale: 0.97 + 0.03 * promptWin.enterProgress
                        transformOrigin: Item.Center

                        // Prevent interior clicks from reaching scrimCancelArea and keep input focused
                        MouseArea {
                            anchors.fill: parent
                            onPressed: passwordInput.forceActiveFocus()
                        }

                        ColumnLayout {
                            id: tileLayout
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 22
                            anchors.rightMargin: 22
                            spacing: 12

                            // 1. Bare padlock glyph (no container, no background)
                            IconGlyph {
                                Layout.alignment: Qt.AlignHCenter
                                glyph: "\uf023"
                                color: Theme.critical
                                size: 26
                                opacity: PolkitService.authenticating ? 0.55 : 1.0

                                Behavior on opacity {
                                    NumberAnimation { duration: Theme.animFast }
                                }
                            }

                            // 2. Compact single-line muted action label
                            Text {
                                Layout.fillWidth: true
                                text: PolkitService.message
                                color: Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSm
                                horizontalAlignment: Text.AlignHCenter
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            // 3. Clean password input box (unconditionally masked, no reveal toggle)
                            Rectangle {
                                id: inputFrame
                                Layout.fillWidth: true
                                Layout.topMargin: 2
                                implicitHeight: 38
                                radius: Math.max(4, Theme.windowRadius - 4)
                                color: "#0E0E11"
                                opacity: PolkitService.authenticating ? 0.6 : 1.0
                                border.width: 1
                                border.color: (passwordInput.activeFocus || PolkitService.errorMessage.length > 0)
                                    ? Theme.critical
                                    : Theme.borderHairline

                                Behavior on border.color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: passwordInput.text.length === 0
                                    text: PolkitService.inputPrompt
                                    color: Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSm
                                    textFormat: Text.PlainText
                                }

                                TextInput {
                                    id: passwordInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    horizontalAlignment: TextInput.AlignHCenter
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.textPrimary
                                    selectionColor: Theme.accentSurface(Theme.critical, 0.35)
                                    selectedTextColor: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSm
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    passwordMaskDelay: 0
                                    readOnly: PolkitService.authenticating || !PolkitService.isResponseRequired
                                    clip: true

                                    Keys.onEscapePressed: event => {
                                        PolkitService.cancel();
                                        event.accepted = true;
                                    }

                                    Keys.onReturnPressed: event => {
                                        cardHost.submitCurrentPassword();
                                        event.accepted = true;
                                    }

                                    Keys.onEnterPressed: event => {
                                        cardHost.submitCurrentPassword();
                                        event.accepted = true;
                                    }
                                }
                            }

                            // 4. Conditional single-line status (verifying or error only; zero clutter when idle)
                            Text {
                                visible: cardHost.showStatusLine
                                Layout.fillWidth: true
                                text: PolkitService.authenticating
                                    ? "Verifying..."
                                    : PolkitService.errorMessage
                                color: Theme.critical
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                horizontalAlignment: Text.AlignHCenter
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
