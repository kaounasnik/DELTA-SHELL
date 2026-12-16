import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pam
import "."
import "../components"
import "../services"

Scope {
    id: lockRoot

    property string activeScreenName: ""
    property string passwordText: ""
    property bool authenticating: false
    property bool shaking: false
    property bool capsLockActive: false
    readonly property bool screensaverMode: ShellState.lockScreensaverMode

    // Buffered response in case user submits before PamContext emits responseRequired
    property string _pendingResponse: ""
    property bool _hasPendingResponse: false
    property bool _abortingPam: false
    property bool _saverInputGuard: false

    readonly property string lockFontFamily: {
        const installed = Qt.fontFamilies();
        const preferred = ["SF Pro Display", "Inter", "Adwaita Sans", "Noto Sans"];
        for (let i = 0; i < preferred.length; ++i) {
            if (installed.indexOf(preferred[i]) !== -1) {
                return preferred[i];
            }
        }
        return Theme.fontFamily;
    }

    readonly property string wallpaperUrl: {
        const path = (typeof ShellState.currentWallpaper === "string")
            ? ShellState.currentWallpaper.trim()
            : "";
        return path.length > 0 ? ShellState.toFileUrl(path) : "";
    }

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

    signal authFailed()
    signal focusRequested()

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

    function refreshCapsLock() {
        if (!ShellState.screenLocked) {
            return;
        }
        if (capsProc.running) {
            return;
        }
        capsProc.running = true;
    }

    function startPamSession() {
        if (!ShellState.screenLocked || screensaverMode) {
            return;
        }
        if (!pam.active) {
            _abortingPam = false;
            const ok = pam.start();
            if (!ok) {
                console.warn("[Reticle:LockScreen] Failed to start PAM context.");
            }
        }
    }

    function restartPamSession() {
        if (!ShellState.screenLocked || screensaverMode) {
            return;
        }
        if (pam.active) {
            _abortingPam = true;
            pam.abort();
        }
        pamRestartTimer.restart();
    }

    function noteLockUiActivity() {
        if (ShellState.screenLocked && !screensaverMode && !authenticating) {
            lockUiIdleTimer.restart();
        }
    }

    function wakeFromScreensaver(initialChar, screenName) {
        if (!ShellState.screenLocked || !screensaverMode) {
            return;
        }
        if (typeof screenName === "string" && screenName.length > 0) {
            activeScreenName = screenName;
        }
        if (typeof initialChar === "string" && initialChar.length > 0) {
            passwordText = passwordText + initialChar;
        }
        saverGuardTimer.stop();
        _saverInputGuard = false;
        ShellState.lockScreensaverMode = false;
    }

    function returnToScreensaver(useKeyGuard) {
        if (!ShellState.screenLocked || screensaverMode || authenticating) {
            return;
        }
        lockUiIdleTimer.stop();
        pamRestartTimer.stop();
        shakeSafetyTimer.stop();
        shaking = false;
        passwordText = "";
        _pendingResponse = "";
        _hasPendingResponse = false;
        if (pam.active) {
            _abortingPam = true;
            pam.abort();
        }
        if (!ScreensaverService.hydrated || !Array.isArray(ScreensaverService.screensavers) || ScreensaverService.screensavers.length === 0) {
            ScreensaverService.scanScreensavers();
        }
        if (useKeyGuard === true) {
            _saverInputGuard = true;
            saverGuardTimer.restart();
        } else {
            saverGuardTimer.stop();
            _saverInputGuard = false;
        }
        ShellState.lockScreensaverMode = true;
    }

    function clearPendingFailure() {
        shakeSafetyTimer.stop();
        if (!shaking) {
            return;
        }
        shaking = false;
        passwordText = "";
        restartPamSession();
        noteLockUiActivity();
        focusRequested();
    }

    function handleAuthFailure() {
        authenticating = false;
        _hasPendingResponse = false;
        _pendingResponse = "";
        shaking = true;
        shakeSafetyTimer.restart();
        noteLockUiActivity();
        authFailed();
    }

    function submitPassword() {
        if (!ShellState.screenLocked || screensaverMode || authenticating || shaking || passwordText.length === 0) {
            return;
        }

        const candidate = passwordText;
        lockUiIdleTimer.stop();
        authenticating = true;
        shaking = false;

        if (pam.active && pam.responseRequired) {
            pam.respond(candidate);
            return;
        }

        _pendingResponse = candidate;
        _hasPendingResponse = true;

        if (!pam.active) {
            _abortingPam = false;
            const started = pam.start();
            if (!started) {
                console.warn("[Reticle:LockScreen] PamContext.start() returned false on submit.");
                handleAuthFailure();
            }
        }
    }

    onScreensaverModeChanged: {
        if (!ShellState.screenLocked) {
            lockUiIdleTimer.stop();
            saverGuardTimer.stop();
            _saverInputGuard = false;
            return;
        }
        if (screensaverMode) {
            lockUiIdleTimer.stop();
            if (!ScreensaverService.hydrated || !Array.isArray(ScreensaverService.screensavers) || ScreensaverService.screensavers.length === 0) {
                ScreensaverService.scanScreensavers();
            }
            focusRequested();
        } else {
            saverGuardTimer.stop();
            _saverInputGuard = false;
            refreshCapsLock();
            startPamSession();
            noteLockUiActivity();
            focusRequested();
        }
    }

    Component.onDestruction: {
        pamRestartTimer.stop();
        shakeSafetyTimer.stop();
        capsSyncTimer.stop();
        lockUiIdleTimer.stop();
        saverGuardTimer.stop();
        if (capsProc.running) {
            capsProc.running = false;
        }
        if (pam.active) {
            _abortingPam = true;
            pam.abort();
        }
    }

    Connections {
        target: ShellState

        function onScreenLockedChanged() {
            if (ShellState.screenLocked) {
                pamRestartTimer.stop();
                shakeSafetyTimer.stop();
                lockUiIdleTimer.stop();
                saverGuardTimer.stop();
                lockRoot._saverInputGuard = false;
                lockRoot._abortingPam = false;
                lockRoot.activeScreenName = lockRoot.resolveFocusedScreenName();
                lockRoot.passwordText = "";
                lockRoot._pendingResponse = "";
                lockRoot._hasPendingResponse = false;
                lockRoot.authenticating = false;
                lockRoot.shaking = false;
                if (lockRoot.screensaverMode) {
                    if (!ScreensaverService.hydrated || !Array.isArray(ScreensaverService.screensavers) || ScreensaverService.screensavers.length === 0) {
                        ScreensaverService.scanScreensavers();
                    }
                } else {
                    lockRoot.refreshCapsLock();
                    lockRoot.startPamSession();
                    lockRoot.noteLockUiActivity();
                }
            } else {
                pamRestartTimer.stop();
                shakeSafetyTimer.stop();
                capsSyncTimer.stop();
                lockUiIdleTimer.stop();
                saverGuardTimer.stop();
                if (capsProc.running) {
                    capsProc.running = false;
                }
                lockRoot._saverInputGuard = false;
                lockRoot.passwordText = "";
                lockRoot._pendingResponse = "";
                lockRoot._hasPendingResponse = false;
                lockRoot.authenticating = false;
                lockRoot.shaking = false;
                if (pam.active) {
                    lockRoot._abortingPam = true;
                    pam.abort();
                }
            }
        }
    }

    // Self-contained PAM session pointing to local quickshell/reticle/core/pam/reticle-lock
    PamContext {
        id: pam

        configDirectory: Quickshell.shellPath("core/pam")
        config: "reticle-lock"

        onPamMessage: {
            if (pam.responseRequired && lockRoot._hasPendingResponse) {
                const resp = lockRoot._pendingResponse;
                lockRoot._pendingResponse = "";
                lockRoot._hasPendingResponse = false;
                pam.respond(resp);
            }
        }

        onCompleted: result => {
            lockRoot._hasPendingResponse = false;
            lockRoot._pendingResponse = "";
            if (lockRoot._abortingPam) {
                lockRoot._abortingPam = false;
                return;
            }

            if (result === PamResult.Success) {
                lockRoot.authenticating = false;
                lockRoot.shaking = false;
                lockRoot.passwordText = "";
                ShellState.lockScreensaverMode = false;
                ShellState.screenLocked = false;
            } else if (ShellState.screenLocked && !lockRoot.screensaverMode) {
                lockRoot.handleAuthFailure();
            }
        }

        onError: err => {
            lockRoot._hasPendingResponse = false;
            lockRoot._pendingResponse = "";
            if (lockRoot._abortingPam) {
                lockRoot._abortingPam = false;
                return;
            }
            console.warn("[Reticle:LockScreen] PAM error:", PamError.toString(err));
            if (ShellState.screenLocked && !lockRoot.screensaverMode) {
                lockRoot.handleAuthFailure();
            }
        }
    }

    // Clean post-failure PAM restart (gives PAM context a tick to finish tearing down)
    Timer {
        id: pamRestartTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (ShellState.screenLocked && !lockRoot.screensaverMode && !pam.active) {
                lockRoot.startPamSession();
            }
        }
    }

    // Return smoothly to screensaver mode after 20s of password-prompt inactivity (prevents OLED burn-in)
    Timer {
        id: lockUiIdleTimer
        interval: 20000
        repeat: false
        onTriggered: {
            if (ShellState.screenLocked && !lockRoot.screensaverMode && !lockRoot.authenticating) {
                lockRoot.returnToScreensaver(false);
            }
        }
    }

    // Brief Esc key-repeat guard when returning to screensaverMode via Esc
    Timer {
        id: saverGuardTimer
        interval: 240
        repeat: false
        onTriggered: lockRoot._saverInputGuard = false
    }

    // Safety net ensures failure state always resets even if monitor changes mid-shake
    Timer {
        id: shakeSafetyTimer
        interval: Math.max(380, Theme.scaledDuration(320) + 120)
        repeat: false
        onTriggered: lockRoot.clearPendingFailure()
    }

    // Event-driven one-shot Caps Lock LED check (runs only on lock + Caps Lock key press)
    Timer {
        id: capsSyncTimer
        interval: 45
        repeat: false
        onTriggered: lockRoot.refreshCapsLock()
    }

    Process {
        id: capsProc
        command: [
            "sh", "-c",
            "for f in /sys/class/leds/*::capslock/brightness; do [ -r \"$f\" ] && [ \"$(cat \"$f\")\" = \"1\" ] && echo 1 && exit 0; done; echo 0"
        ]

        stdout: StdioCollector {
            id: capsStdout
            onStreamFinished: {
                lockRoot.capsLockActive = (capsStdout.text || "").trim() === "1";
            }
        }
    }

    // Wayland ext-session-lock-v1 lock creating one WlSessionLockSurface per monitor
    WlSessionLock {
        id: sessionLock
        locked: ShellState.screenLocked

        WlSessionLockSurface {
            id: lockSurface
            color: "#000000"

            readonly property bool isPrimaryScreen: {
                const screens = Quickshell.screens;
                if (!lockSurface.screen || !screens || screens.length === 0) {
                    return true;
                }
                const target = lockRoot.effectiveScreenName;
                if (target.length > 0) {
                    return lockSurface.screen.name === target;
                }
                return lockSurface.screen === screens[0];
            }

            readonly property bool hasWallpaper: wallpaperImg.status === Image.Ready

            property real enterProgress: 0.0
            property bool _hasLockUiAnchor: false
            property real _lockUiAnchorX: 0
            property real _lockUiAnchorY: 0

            function scheduleFocus() {
                if (!ShellState.screenLocked) {
                    return;
                }
                if (lockRoot.screensaverMode) {
                    Qt.callLater(() => {
                        if (ShellState.screenLocked && lockRoot.screensaverMode) {
                            saverWakeOverlay.forceActiveFocus();
                        }
                    });
                    focusSafetyTimer.restart();
                    return;
                }
                if (!isPrimaryScreen) {
                    return;
                }
                Qt.callLater(() => {
                    if (ShellState.screenLocked && !lockRoot.screensaverMode && lockSurface.isPrimaryScreen) {
                        rootFocusScope.forceActiveFocus();
                        passwordInput.forceActiveFocus();
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                });
                focusSafetyTimer.restart();
            }

            onIsPrimaryScreenChanged: {
                if (isPrimaryScreen) {
                    scheduleFocus();
                }
            }

            onVisibleChanged: {
                if (visible) {
                    _hasLockUiAnchor = false;
                    if (lockRoot.screensaverMode) {
                        enterAnim.stop();
                        exitToSaverAnim.stop();
                        enterProgress = 0.0;
                        saverWakeOverlay.resetAnchor();
                    } else {
                        exitToSaverAnim.stop();
                        enterAnim.restart();
                    }
                    scheduleFocus();
                }
            }

            Component.onCompleted: {
                _hasLockUiAnchor = false;
                if (lockRoot.screensaverMode) {
                    enterProgress = 0.0;
                    saverWakeOverlay.resetAnchor();
                } else {
                    enterAnim.restart();
                }
                scheduleFocus();
            }

            NumberAnimation {
                id: enterAnim
                target: lockSurface
                property: "enterProgress"
                from: 0.0
                to: 1.0
                duration: Theme.scaledDuration(260)
                easing.type: Easing.OutExpo
            }

            NumberAnimation {
                id: exitToSaverAnim
                target: lockSurface
                property: "enterProgress"
                to: 0.0
                duration: Theme.scaledDuration(180)
                easing.type: Easing.OutCubic
            }

            Timer {
                id: focusSafetyTimer
                interval: 60
                repeat: false
                onTriggered: {
                    if (!ShellState.screenLocked) {
                        return;
                    }
                    if (lockRoot.screensaverMode) {
                        saverWakeOverlay.forceActiveFocus();
                    } else if (lockSurface.isPrimaryScreen) {
                        passwordInput.forceActiveFocus();
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                }
            }

            Connections {
                target: lockRoot

                function onAuthFailed() {
                    if (lockSurface.isPrimaryScreen && !lockRoot.screensaverMode) {
                        shakeAnim.restart();
                    }
                }

                function onFocusRequested() {
                    lockSurface.scheduleFocus();
                }

                function onPasswordTextChanged() {
                    if (passwordInput.text !== lockRoot.passwordText) {
                        passwordInput.text = lockRoot.passwordText;
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                }

                function onScreensaverModeChanged() {
                    lockSurface._hasLockUiAnchor = false;
                    if (lockRoot.screensaverMode) {
                        enterAnim.stop();
                        exitToSaverAnim.restart();
                        saverWakeOverlay.resetAnchor();
                    } else {
                        exitToSaverAnim.stop();
                        enterAnim.restart();
                    }
                    lockSurface.scheduleFocus();
                }
            }

            // =================================================================
            // 1. FULLSCREEN BACKDROP: Wallpaper + Smooth Blur + Subtle Scrim
            // =================================================================
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                z: 0
            }

            // Clipped container + slight overscale on MultiEffect prevents edge bleed in blur
            Item {
                anchors.fill: parent
                clip: true
                z: 1

                Image {
                    id: wallpaperImg
                    anchors.fill: parent
                    source: lockRoot.wallpaperUrl
                    asynchronous: true
                    cache: true
                    smooth: true
                    mipmap: true
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }

                MultiEffect {
                    id: wallpaperBlur
                    anchors.fill: parent
                    scale: 1.05
                    transformOrigin: Item.Center
                    source: wallpaperImg
                    visible: lockSurface.hasWallpaper && !lockRoot.screensaverMode
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 0.58
                    blurMax: 48
                    brightness: -0.05
                    saturation: 0.08
                    opacity: lockSurface.enterProgress
                }
            }

            // Whisper-quiet vertical legibility scrim (macOS Sequoia lock balance)
            Rectangle {
                anchors.fill: parent
                z: 2
                visible: !lockRoot.screensaverMode
                opacity: lockSurface.hasWallpaper ? lockSurface.enterProgress : 0.0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.34) }
                    GradientStop { position: 0.48; color: Qt.rgba(0, 0, 0, 0.22) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.46) }
                }
            }

            // =================================================================
            // 2. INTERACTIVE LOCK LAYER (Keyboard Focus + Click-to-Focus)
            // =================================================================
            FocusScope {
                id: rootFocusScope
                anchors.fill: parent
                visible: !lockRoot.screensaverMode
                focus: !lockRoot.screensaverMode
                z: 10

                // Clicking or moving pointer on a monitor restores input focus and resets idle timeout
                MouseArea {
                    anchors.fill: parent
                    enabled: !lockRoot.screensaverMode
                    hoverEnabled: !lockRoot.screensaverMode
                    acceptedButtons: Qt.LeftButton
                    onPressed: {
                        if (lockSurface.screen && lockSurface.screen.name) {
                            lockRoot.activeScreenName = lockSurface.screen.name;
                        }
                        lockRoot.noteLockUiActivity();
                        lockSurface.scheduleFocus();
                    }
                    onWheel: {
                        lockRoot.noteLockUiActivity();
                    }
                    onPositionChanged: mouse => {
                        if (!lockSurface._hasLockUiAnchor) {
                            lockSurface._lockUiAnchorX = mouse.x;
                            lockSurface._lockUiAnchorY = mouse.y;
                            lockSurface._hasLockUiAnchor = true;
                            return;
                        }
                        const dx = mouse.x - lockSurface._lockUiAnchorX;
                        const dy = mouse.y - lockSurface._lockUiAnchorY;
                        if ((dx * dx + dy * dy) > (12 * 12)) {
                            lockSurface._lockUiAnchorX = mouse.x;
                            lockSurface._lockUiAnchorY = mouse.y;
                            lockRoot.noteLockUiActivity();
                        }
                    }
                }

                Keys.onPressed: event => {
                    lockRoot.noteLockUiActivity();
                    if (event.key === Qt.Key_CapsLock) {
                        lockRoot.capsLockActive = !lockRoot.capsLockActive;
                        capsSyncTimer.restart();
                    } else if (event.key === Qt.Key_Escape && lockRoot.passwordText.length === 0 && !lockRoot.authenticating && !lockRoot.shaking) {
                        lockRoot.returnToScreensaver(true);
                        event.accepted = true;
                    }
                }

                // =============================================================
                // 3. UPPER-CENTER DISPLAY: Date + Oversized Apple Clock
                // =============================================================
                Item {
                    id: clockBlock
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(lockSurface.height * 0.125) - 16
                    width: clockColumn.implicitWidth + 32
                    height: clockColumn.implicitHeight + 32

                    opacity: lockSurface.enterProgress
                    scale: 0.96 + (0.04 * lockSurface.enterProgress)
                    transformOrigin: Item.Center

                    Column {
                        id: clockColumn
                        anchors.centerIn: parent
                        spacing: 0

                        Text {
                            id: dateText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: SystemService.dateLong
                            color: Qt.rgba(1, 1, 1, 0.80)
                            font.family: lockRoot.lockFontFamily
                            font.pixelSize: Math.round(Math.max(19, Math.min(24, lockSurface.height * 0.022)))
                            font.weight: Font.Medium
                            font.letterSpacing: -0.2
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                        }

                        Text {
                            id: clockText
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: SystemService.timeHHMM
                            color: Qt.rgba(1, 1, 1, 0.95)
                            font.family: lockRoot.lockFontFamily
                            font.pixelSize: Math.round(Math.max(88, Math.min(126, lockSurface.height * 0.118)))
                            font.weight: Font.DemiBold
                            font.letterSpacing: -3.2
                            font.features: ({ "tnum": 1 })
                            lineHeight: 0.96
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                        }
                    }

                    // Soft optical separation shadow when rendered over bright wallpapers
                    layer.enabled: lockSurface.hasWallpaper
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.32)
                        shadowBlur: 0.45
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 3
                    }
                }

                // =============================================================
                // 4. LOWER-CENTER UNLOCK PILL (Primary / Focused Screen)
                // Concentricity: pill height 44 (r=22), padding 4, inner wells 36 (r=18)
                // =============================================================
                Item {
                    id: pillHost
                    visible: lockSurface.isPrimaryScreen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(Math.max(64, lockSurface.height * 0.10))
                    width: 248
                    height: 44

                    property real shakeOffset: 0.0

                    opacity: lockSurface.enterProgress
                    scale: 0.95 + (0.05 * lockSurface.enterProgress)
                    transformOrigin: Item.Center

                    SequentialAnimation {
                        id: shakeAnim

                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: -11
                            duration: Theme.scaledDuration(42)
                            easing.type: Easing.OutQuad
                        }
                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: 10
                            duration: Theme.scaledDuration(52)
                            easing.type: Easing.InOutQuad
                        }
                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: -7
                            duration: Theme.scaledDuration(48)
                            easing.type: Easing.InOutQuad
                        }
                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: 5
                            duration: Theme.scaledDuration(44)
                            easing.type: Easing.InOutQuad
                        }
                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: -2
                            duration: Theme.scaledDuration(38)
                            easing.type: Easing.InOutQuad
                        }
                        NumberAnimation {
                            target: pillHost
                            property: "shakeOffset"
                            to: 0
                            duration: Theme.scaledDuration(42)
                            easing.type: Easing.OutCubic
                        }

                        onFinished: {
                            lockRoot.clearPendingFailure();
                        }
                    }

                    Rectangle {
                        id: unlockPill
                        x: pillHost.shakeOffset
                        y: 0
                        width: pillHost.width
                        height: pillHost.height
                        radius: height / 2
                        antialiasing: true

                        color: Qt.rgba(1, 1, 1, 0.14)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.22)

                        // Keep clicks inside the pill focused on passwordInput
                        MouseArea {
                            anchors.fill: parent
                            onPressed: passwordInput.forceActiveFocus()
                        }

                        // Left concentric 36x36 slot: subtle Caps Lock indicator
                        Item {
                            id: capsSlot
                            anchors.left: parent.left
                            anchors.leftMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36
                            height: 36

                            Rectangle {
                                anchors.centerIn: parent
                                width: 24
                                height: 24
                                radius: 12
                                antialiasing: true
                                color: Qt.rgba(1, 1, 1, 0.16)
                                opacity: lockRoot.capsLockActive ? 1.0 : 0.0
                                scale: lockRoot.capsLockActive ? 1.0 : 0.86

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(140)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(160)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                // SF-Symbol style Caps Lock vector glyph (up-arrow + bar)
                                Shape {
                                    anchors.centerIn: parent
                                    width: 12
                                    height: 12
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Qt.rgba(1, 1, 1, 0.90)
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin

                                        startX: 6.0
                                        startY: 1.6
                                        PathLine { x: 10.2; y: 5.8 }
                                        PathLine { x: 8.1; y: 5.8 }
                                        PathLine { x: 8.1; y: 8.2 }
                                        PathLine { x: 3.9; y: 8.2 }
                                        PathLine { x: 3.9; y: 5.8 }
                                        PathLine { x: 1.8; y: 5.8 }
                                        PathLine { x: 6.0; y: 1.6 }
                                    }

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Qt.rgba(1, 1, 1, 0.90)
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap

                                        startX: 3.9
                                        startY: 10.4
                                        PathLine { x: 8.1; y: 10.4 }
                                    }
                                }
                            }
                        }

                        // Quiet placeholder when input is empty
                        Text {
                            anchors.centerIn: parent
                            visible: lockRoot.passwordText.length === 0
                            text: "Enter Password"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: lockRoot.lockFontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        // Centered dot-masked password input (symmetric 44px horizontal insets)
                        TextInput {
                            id: passwordInput
                            anchors.fill: parent
                            anchors.leftMargin: 44
                            anchors.rightMargin: 44
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            color: Qt.rgba(1, 1, 1, 0.96)
                            selectionColor: Qt.rgba(1, 1, 1, 0.25)
                            selectedTextColor: "#FFFFFF"
                            font.family: lockRoot.lockFontFamily
                            font.pixelSize: 15
                            font.weight: Font.Medium
                            font.letterSpacing: 1.2
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            passwordMaskDelay: 0
                            cursorVisible: false
                            readOnly: lockRoot.authenticating
                            clip: true
                            focus: lockSurface.isPrimaryScreen

                            Component.onCompleted: {
                                text = lockRoot.passwordText;
                            }

                            onTextEdited: {
                                lockRoot.noteLockUiActivity();
                                if (lockRoot.shaking) {
                                    shakeAnim.stop();
                                    pillHost.shakeOffset = 0.0;
                                    lockRoot.shaking = false;
                                    lockRoot.restartPamSession();
                                }
                                lockRoot.passwordText = text;
                            }

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_CapsLock) {
                                    lockRoot.capsLockActive = !lockRoot.capsLockActive;
                                    capsSyncTimer.restart();
                                    lockRoot.noteLockUiActivity();
                                    return;
                                }

                                if (event.key === Qt.Key_Escape) {
                                    if (lockRoot.passwordText.length === 0 && !lockRoot.authenticating && !lockRoot.shaking) {
                                        lockRoot.returnToScreensaver(true);
                                        event.accepted = true;
                                        return;
                                    }
                                    if (shakeAnim.running) {
                                        shakeAnim.stop();
                                        pillHost.shakeOffset = 0.0;
                                    }
                                    lockRoot.shaking = false;
                                    lockRoot.passwordText = "";
                                    lockRoot.noteLockUiActivity();
                                    event.accepted = true;
                                    return;
                                }

                                lockRoot.noteLockUiActivity();

                                // If user begins typing or backspacing during failure shake, clear immediately
                                if (lockRoot.shaking
                                    && event.key !== Qt.Key_Return
                                    && event.key !== Qt.Key_Enter
                                    && ((event.text && event.text.length > 0) || event.key === Qt.Key_Backspace)) {
                                    shakeAnim.stop();
                                    pillHost.shakeOffset = 0.0;
                                    lockRoot.shaking = false;
                                    lockRoot.passwordText = "";
                                    lockRoot.restartPamSession();
                                }
                            }

                            Keys.onReturnPressed: event => {
                                lockRoot.submitPassword();
                                event.accepted = true;
                            }

                            Keys.onEnterPressed: event => {
                                lockRoot.submitPassword();
                                event.accepted = true;
                            }
                        }

                        // Right concentric 36x36 circular submit button (r=18, outer r=22, pad=4)
                        Rectangle {
                            id: submitBtn
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36
                            height: 36
                            radius: 18
                            antialiasing: true
                            transformOrigin: Item.Center

                            readonly property bool hasInput: lockRoot.passwordText.length > 0
                            readonly property bool canSubmit: hasInput && !lockRoot.authenticating

                            color: {
                                if (!canSubmit) return Qt.rgba(1, 1, 1, 0.08);
                                if (submitArea.pressed) return Qt.rgba(1, 1, 1, 0.34);
                                if (submitArea.containsMouse) return Qt.rgba(1, 1, 1, 0.26);
                                return Qt.rgba(1, 1, 1, 0.18);
                            }

                            scale: (canSubmit && submitArea.pressed) ? 0.94 : 1.0

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.scaledDuration(140)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(90)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            // SF-Symbol style crisp right arrow (hidden while authenticating)
                            Shape {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true
                                opacity: lockRoot.authenticating
                                    ? 0.0
                                    : (submitBtn.hasInput ? 0.95 : 0.42)

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(140)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 2.0
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin

                                    startX: 3.4
                                    startY: 8.0
                                    PathLine { x: 12.2; y: 8.0 }
                                }

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: "#FFFFFF"
                                    strokeWidth: 2.0
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin

                                    startX: 8.4
                                    startY: 4.2
                                    PathLine { x: 12.4; y: 8.0 }
                                    PathLine { x: 8.4; y: 11.8 }
                                }
                            }

                            // Quiet verifying spinner arc (active strictly while authenticating)
                            Shape {
                                id: verifySpinner
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true
                                visible: lockRoot.authenticating

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: Qt.rgba(1, 1, 1, 0.88)
                                    strokeWidth: 2.0
                                    capStyle: ShapePath.RoundCap

                                    PathAngleArc {
                                        centerX: 8.0
                                        centerY: 8.0
                                        radiusX: 5.5
                                        radiusY: 5.5
                                        startAngle: -90
                                        sweepAngle: 240
                                        moveToStart: true
                                    }
                                }

                                RotationAnimation on rotation {
                                    running: verifySpinner.visible
                                    from: 0
                                    to: 360
                                    duration: 800
                                    loops: Animation.Infinite
                                }
                            }

                            MouseArea {
                                id: submitArea
                                anchors.fill: parent
                                enabled: submitBtn.canSubmit
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: submitBtn.canSubmit ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: lockRoot.submitPassword()
                            }
                        }
                    }
                }
            }

            // =================================================================
            // 5. SILENT LOCK SCREENSAVER LAYER (locked && screensaverMode)
            // Pure #000000 OLED canvas; zero HUD chrome; wakes strictly on input.
            // =================================================================
            FocusScope {
                id: saverWakeOverlay
                anchors.fill: parent
                z: 20
                visible: lockRoot.screensaverMode
                focus: lockRoot.screensaverMode

                property bool _hasAnchor: false
                property real _anchorX: 0
                property real _anchorY: 0

                function resetAnchor() {
                    _hasAnchor = false;
                    _anchorX = 0;
                    _anchorY = 0;
                }

                function _isPrintableWakeEvent(event) {
                    if (!event || !event.text || event.text.length === 0) {
                        return false;
                    }
                    if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
                        return false;
                    }
                    const k = event.key;
                    if (k === Qt.Key_Escape || k === Qt.Key_Return || k === Qt.Key_Enter
                        || k === Qt.Key_Tab || k === Qt.Key_Backtab
                        || k === Qt.Key_Backspace || k === Qt.Key_Delete) {
                        return false;
                    }
                    const code = event.text.charCodeAt(0);
                    return code >= 32 && code !== 127;
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                }

                ScreensaverHost {
                    id: lockSaverHost
                    anchors.fill: parent
                    screensaverItem: ScreensaverService.selectedScreensaver
                    running: ShellState.screenLocked && lockRoot.screensaverMode
                    isPreview: false
                    accentColor: Theme.systemAccent
                    reloadRevision: ScreensaverService.reloadRevision
                }

                Keys.onPressed: event => {
                    if (lockRoot._saverInputGuard && (event.isAutoRepeat || event.key === Qt.Key_Escape)) {
                        event.accepted = true;
                        return;
                    }
                    if (event.key === Qt.Key_CapsLock) {
                        lockRoot.capsLockActive = !lockRoot.capsLockActive;
                        capsSyncTimer.restart();
                    }
                    const passChar = saverWakeOverlay._isPrintableWakeEvent(event) ? event.text : "";
                    const screenName = (lockSurface.screen && lockSurface.screen.name) ? lockSurface.screen.name : "";
                    event.accepted = true;
                    lockRoot.wakeFromScreensaver(passChar, screenName);
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: saverWakeOverlay.visible
                    hoverEnabled: true
                    acceptedButtons: Qt.AllButtons
                    cursorShape: Qt.BlankCursor

                    onPressed: {
                        const screenName = (lockSurface.screen && lockSurface.screen.name) ? lockSurface.screen.name : "";
                        lockRoot.wakeFromScreensaver("", screenName);
                    }

                    onWheel: {
                        const screenName = (lockSurface.screen && lockSurface.screen.name) ? lockSurface.screen.name : "";
                        lockRoot.wakeFromScreensaver("", screenName);
                    }

                    onPositionChanged: mouse => {
                        if (!saverWakeOverlay._hasAnchor) {
                            saverWakeOverlay._anchorX = mouse.x;
                            saverWakeOverlay._anchorY = mouse.y;
                            saverWakeOverlay._hasAnchor = true;
                            return;
                        }
                        const dx = mouse.x - saverWakeOverlay._anchorX;
                        const dy = mouse.y - saverWakeOverlay._anchorY;
                        if ((dx * dx + dy * dy) > (12 * 12)) {
                            const screenName = (lockSurface.screen && lockSurface.screen.name) ? lockSurface.screen.name : "";
                            lockRoot.wakeFromScreensaver("", screenName);
                        }
                    }
                }
            }
        }
    }
}
