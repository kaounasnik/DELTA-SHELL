import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: greeterRoot

    // =========================================================================
    // STATE & DISCOVERED METADATA
    // =========================================================================
    readonly property bool liveGreetd: Greetd.available
    property string activeScreenName: ""

    property var users: []
    property int selectedUserIndex: 0
    property var sessions: []
    property int selectedSessionIndex: 0

    property string wallpaperPath: ""
    property color accentColor: "#0A84FF"
    property color accentTextColor: "#FFFFFF"
    property color surfaceTintColor: "#07080B"

    property string passwordText: ""
    property string errorMessage: ""
    property string infoMessage: ""
    property bool authenticating: false
    property bool shaking: false
    property bool capsLockActive: false
    property string keyboardLayout: "US"
    property bool sessionDrawerOpen: false

    // Internal greetd handshake state
    property string _pendingPassword: ""
    property bool _awaitingResponse: false
    property bool _cancellingSession: false

    readonly property string _infoScriptPath: decodeURIComponent(
        Qt.resolvedUrl("scripts/greeter_info.py").toString().replace(/^file:\/\//, "")
    )
    readonly property url fallbackWallpaperUrl: Qt.resolvedUrl("assets/01-obsidian-reticle.png")
    readonly property url brandMarkUrl: Qt.resolvedUrl("assets/reticle-mark.png")

    readonly property string uiFontFamily: {
        const installed = Qt.fontFamilies();
        const preferred = ["SF Pro Display", "Inter", "Adwaita Sans", "Noto Sans"];
        for (let i = 0; i < preferred.length; ++i) {
            if (installed.indexOf(preferred[i]) !== -1) {
                return preferred[i];
            }
        }
        return "sans-serif";
    }

    readonly property var currentUser: {
        if (Array.isArray(users) && users.length > 0) {
            const idx = Math.max(0, Math.min(selectedUserIndex, users.length - 1));
            return users[idx];
        }
        return { username: "", fullName: "User", initial: "U" };
    }

    readonly property var currentSession: {
        if (Array.isArray(sessions) && sessions.length > 0) {
            const idx = Math.max(0, Math.min(selectedSessionIndex, sessions.length - 1));
            return sessions[idx];
        }
        return {
            id: "hyprland",
            name: "Hyprland",
            exec: "/usr/bin/start-hyprland",
            argv: ["/usr/bin/start-hyprland"],
            desktopName: "Hyprland"
        };
    }

    readonly property url effectiveWallpaperUrl: {
        if (wallpaperPath && wallpaperPath.length > 0) {
            const segments = wallpaperPath.split("/");
            for (let i = 0; i < segments.length; ++i) {
                segments[i] = encodeURIComponent(segments[i]);
            }
            return "file://" + segments.join("/");
        }
        return fallbackWallpaperUrl;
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

    // =========================================================================
    // SYSTEM CLOCK (NATIVE EVENT-DRIVEN — ZERO POLLING)
    // =========================================================================
    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    readonly property string timeHHMM: Qt.formatDateTime(sysClock.date, "HH:mm")
    readonly property string dateLong: Qt.formatDateTime(sysClock.date, "dddd, d MMMM")

    // =========================================================================
    // HELPERS & AUTHENTICATION STATE MACHINE
    // =========================================================================
    function isValidHex(raw) {
        return typeof raw === "string" && /^#[0-9A-Fa-f]{6}$/.test(raw.trim());
    }

    function selectUserByOffset(delta) {
        if (!Array.isArray(users) || users.length <= 1 || authenticating) {
            return;
        }
        const n = users.length;
        selectedUserIndex = (selectedUserIndex + delta + n) % n;
        errorMessage = "";
        infoMessage = "";
        passwordText = "";
        _pendingPassword = "";
        _awaitingResponse = false;
        if (liveGreetd && Greetd.state !== GreetdState.Inactive) {
            _cancellingSession = true;
            Greetd.cancelSession();
        }
        focusRequested();
    }

    function selectSession(idx) {
        if (!Array.isArray(sessions) || idx < 0 || idx >= sessions.length) {
            return;
        }
        selectedSessionIndex = idx;
        sessionDrawerOpen = false;
        focusRequested();
    }

    function refreshKeyboardAndCaps() {
        if (kbProc.running) {
            return;
        }
        kbProc.command = ["python3", _infoScriptPath, "--kb-only"];
        kbProc.running = true;
    }

    function cycleKeyboardLayout() {
        if (kbProc.running) {
            return;
        }
        kbProc.command = ["python3", _infoScriptPath, "--switch-kb"];
        kbProc.running = true;
        focusRequested();
    }

    function clearPendingFailure() {
        shakeSafetyTimer.stop();
        if (!shaking) {
            return;
        }
        shaking = false;
        passwordText = "";
        focusRequested();
    }

    function triggerFailure(msg) {
        authenticating = false;
        _pendingPassword = "";
        _awaitingResponse = false;
        errorMessage = (typeof msg === "string" && msg.trim().length > 0)
            ? msg.trim()
            : "Authentication failed";
        shaking = true;
        shakeSafetyTimer.restart();
        authFailed();
    }

    function launchSelectedSession() {
        const sess = currentSession;
        const argv = (sess && Array.isArray(sess.argv) && sess.argv.length > 0)
            ? sess.argv
            : ["/usr/bin/start-hyprland"];
        const desktop = (sess && sess.desktopName) ? String(sess.desktopName) : "Hyprland";
        const envVars = [
            "XDG_SESSION_TYPE=wayland",
            "XDG_CURRENT_DESKTOP=" + desktop,
            "XDG_SESSION_DESKTOP=" + desktop
        ];
        Greetd.launch(argv, envVars, true);
    }

    function submitPassword() {
        if (authenticating || shaking) {
            return;
        }
        const userObj = currentUser;
        if (!userObj || !userObj.username || userObj.username.length === 0) {
            triggerFailure("No login user found");
            return;
        }

        errorMessage = "";
        infoMessage = "";
        sessionDrawerOpen = false;

        if (!liveGreetd) {
            // Safe dry-run / preview mode when $GREETD_SOCK is unset
            authenticating = true;
            _pendingPassword = passwordText;
            previewAuthTimer.restart();
            return;
        }

        const candidate = passwordText;
        authenticating = true;
        _pendingPassword = candidate;

        if (Greetd.state === GreetdState.ReadyToLaunch) {
            launchSelectedSession();
            return;
        }

        if (Greetd.state === GreetdState.Authenticating && _awaitingResponse && Greetd.user === userObj.username) {
            _awaitingResponse = false;
            _pendingPassword = "";
            Greetd.respond(candidate);
            return;
        }

        if (Greetd.state !== GreetdState.Inactive) {
            _cancellingSession = true;
            Greetd.cancelSession();
            sessionRestartTimer.restart();
            return;
        }

        _cancellingSession = false;
        Greetd.createSession(userObj.username);
    }

    function runPowerAction(action) {
        if (authenticating) {
            return;
        }
        sessionDrawerOpen = false;
        if (!liveGreetd) {
            infoMessage = "Preview mode — " + action + " skipped";
            focusRequested();
            return;
        }
        if (powerProc.running) {
            return;
        }
        if (action === "suspend") {
            powerProc.command = ["systemctl", "suspend"];
        } else if (action === "reboot") {
            powerProc.command = ["systemctl", "reboot"];
        } else if (action === "poweroff") {
            powerProc.command = ["systemctl", "poweroff"];
        } else {
            return;
        }
        powerProc.running = true;
    }

    // =========================================================================
    // NATIVE GREETD IPC CONNECTIONS
    // =========================================================================
    Connections {
        target: Greetd

        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (greeterRoot._cancellingSession) {
                return;
            }
            if (error) {
                greeterRoot._cancellingSession = true;
                Greetd.cancelSession();
                greeterRoot.triggerFailure(message || "Authentication failed");
                return;
            }
            if (responseRequired) {
                if (greeterRoot._pendingPassword.length > 0 || greeterRoot.authenticating) {
                    const resp = greeterRoot._pendingPassword;
                    greeterRoot._pendingPassword = "";
                    greeterRoot._awaitingResponse = false;
                    Greetd.respond(resp);
                } else {
                    greeterRoot._awaitingResponse = true;
                    greeterRoot.authenticating = false;
                    if (message && message.trim().length > 0) {
                        greeterRoot.infoMessage = message.trim();
                    }
                    greeterRoot.focusRequested();
                }
            } else if (message && message.trim().length > 0) {
                greeterRoot.infoMessage = message.trim();
            }
        }

        function onReadyToLaunch() {
            greeterRoot._pendingPassword = "";
            greeterRoot._awaitingResponse = false;
            greeterRoot.launchSelectedSession();
        }

        function onLaunched() {
            greeterRoot.authenticating = false;
            greeterRoot.passwordText = "";
        }

        function onAuthFailure(message) {
            if (greeterRoot._cancellingSession) {
                greeterRoot._cancellingSession = false;
                return;
            }
            if (Greetd.state !== GreetdState.Inactive) {
                greeterRoot._cancellingSession = true;
                Greetd.cancelSession();
            }
            greeterRoot.triggerFailure(message || "Authentication failed");
        }

        function onError(err) {
            if (greeterRoot._cancellingSession) {
                greeterRoot._cancellingSession = false;
                return;
            }
            console.warn("[Reticle:Greeter] Greetd error:", err);
            if (Greetd.state !== GreetdState.Inactive) {
                greeterRoot._cancellingSession = true;
                Greetd.cancelSession();
            }
            greeterRoot.triggerFailure(err || "Authentication error");
        }
    }

    // =========================================================================
    // TIMERS & ONE-SHOT PROCESSES (CLEANED UP ON DESTRUCTION)
    // =========================================================================
    Timer {
        id: sessionRestartTimer
        interval: 60
        repeat: false
        onTriggered: {
            greeterRoot._cancellingSession = false;
            const u = greeterRoot.currentUser;
            if (greeterRoot.liveGreetd && u && u.username) {
                Greetd.createSession(u.username);
            }
        }
    }

    Timer {
        id: previewAuthTimer
        interval: 340
        repeat: false
        onTriggered: {
            const entered = greeterRoot._pendingPassword;
            greeterRoot._pendingPassword = "";
            if (entered === "fail" || entered.length === 0) {
                greeterRoot.triggerFailure("Authentication failed");
            } else {
                greeterRoot.authenticating = false;
                greeterRoot.passwordText = "";
                greeterRoot.infoMessage = "Preview mode — press Esc to close";
                greeterRoot.focusRequested();
            }
        }
    }

    Timer {
        id: shakeSafetyTimer
        interval: 420
        repeat: false
        onTriggered: greeterRoot.clearPendingFailure()
    }

    Timer {
        id: kbSyncTimer
        interval: 55
        repeat: false
        onTriggered: greeterRoot.refreshKeyboardAndCaps()
    }

    Process {
        id: initProc
        command: ["python3", greeterRoot._infoScriptPath]

        stdout: StdioCollector {
            id: initStdout
            onStreamFinished: {
                const raw = String(initStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (Array.isArray(data.users) && data.users.length > 0) {
                        greeterRoot.users = data.users;
                        const uidx = Number(data.defaultUserIndex || 0);
                        greeterRoot.selectedUserIndex = Math.max(0, Math.min(uidx, data.users.length - 1));
                    }
                    if (Array.isArray(data.sessions) && data.sessions.length > 0) {
                        greeterRoot.sessions = data.sessions;
                        const sidx = Number(data.defaultSessionIndex || 0);
                        greeterRoot.selectedSessionIndex = Math.max(0, Math.min(sidx, data.sessions.length - 1));
                    }
                    if (typeof data.wallpaper === "string" && data.wallpaper.length > 0) {
                        greeterRoot.wallpaperPath = data.wallpaper;
                    }
                    if (data.theme && typeof data.theme === "object") {
                        if (greeterRoot.isValidHex(data.theme.accent)) {
                            greeterRoot.accentColor = data.theme.accent.trim();
                        }
                        if (greeterRoot.isValidHex(data.theme.accentText)) {
                            greeterRoot.accentTextColor = data.theme.accentText.trim();
                        }
                        if (greeterRoot.isValidHex(data.theme.surfaceTint)) {
                            greeterRoot.surfaceTintColor = data.theme.surfaceTint.trim();
                        }
                    }
                    if (typeof data.keyboardLayout === "string" && data.keyboardLayout.length > 0) {
                        greeterRoot.keyboardLayout = data.keyboardLayout;
                    }
                    greeterRoot.capsLockActive = !!data.capsLock;
                } catch (e) {
                    console.warn("[Reticle:Greeter] Failed to parse discovery payload:", e);
                }
            }
        }
    }

    Process {
        id: kbProc

        stdout: StdioCollector {
            id: kbStdout
            onStreamFinished: {
                const raw = String(kbStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (typeof data.keyboardLayout === "string" && data.keyboardLayout.length > 0) {
                        greeterRoot.keyboardLayout = data.keyboardLayout;
                    }
                    if (typeof data.capsLock === "boolean") {
                        greeterRoot.capsLockActive = data.capsLock;
                    }
                } catch (e) {
                    // Ignore transient parse errors
                }
            }
        }
    }

    Process {
        id: powerProc
    }

    Component.onCompleted: {
        initProc.running = true;
    }

    Component.onDestruction: {
        sessionRestartTimer.stop();
        previewAuthTimer.stop();
        shakeSafetyTimer.stop();
        kbSyncTimer.stop();
        initProc.running = false;
        kbProc.running = false;
        powerProc.running = false;
    }

    // =========================================================================
    // FULLSCREEN MULTI-MONITOR GREETER SURFACES
    // =========================================================================
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: greeterWindow
            required property var modelData

            screen: modelData
            color: "#000000"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "reticle-greeter"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: isPrimaryScreen
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            readonly property bool isPrimaryScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return true;
                }
                const target = greeterRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            readonly property bool hasWallpaper: wallpaperImg.status === Image.Ready
            property real enterProgress: 0.0
            property string hoveredActionLabel: ""

            function scheduleFocus() {
                if (!isPrimaryScreen) {
                    return;
                }
                Qt.callLater(() => {
                    if (greeterWindow.isPrimaryScreen) {
                        rootFocusScope.forceActiveFocus();
                        passwordInput.forceActiveFocus();
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                });
                focusSafetyTimer.restart();
            }

            Component.onCompleted: {
                enterAnim.restart();
                scheduleFocus();
            }

            onIsPrimaryScreenChanged: {
                if (isPrimaryScreen) {
                    scheduleFocus();
                }
            }

            NumberAnimation {
                id: enterAnim
                target: greeterWindow
                property: "enterProgress"
                from: 0.0
                to: 1.0
                duration: 280
                easing.type: Easing.OutExpo
            }

            Timer {
                id: focusSafetyTimer
                interval: 80
                repeat: false
                onTriggered: {
                    if (greeterWindow.isPrimaryScreen) {
                        passwordInput.forceActiveFocus();
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                }
            }

            Connections {
                target: greeterRoot

                function onAuthFailed() {
                    if (greeterWindow.isPrimaryScreen) {
                        shakeAnim.restart();
                    }
                }

                function onFocusRequested() {
                    greeterWindow.scheduleFocus();
                }

                function onPasswordTextChanged() {
                    if (passwordInput.text !== greeterRoot.passwordText) {
                        passwordInput.text = greeterRoot.passwordText;
                        passwordInput.cursorPosition = passwordInput.text.length;
                    }
                }
            }

            // =================================================================
            // 1. FULLSCREEN BACKDROP (PURE #000000 + BLURRED WALLPAPER + SCRIM)
            // =================================================================
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                z: 0
            }

            Item {
                anchors.fill: parent
                clip: true
                z: 1

                Image {
                    id: wallpaperImg
                    anchors.fill: parent
                    source: greeterRoot.effectiveWallpaperUrl
                    asynchronous: true
                    cache: true
                    smooth: true
                    mipmap: true
                    fillMode: Image.PreserveAspectCrop
                    visible: false

                    onStatusChanged: {
                        if (status === Image.Error && source !== greeterRoot.fallbackWallpaperUrl) {
                            source = greeterRoot.fallbackWallpaperUrl;
                        }
                    }
                }

                MultiEffect {
                    anchors.fill: parent
                    scale: 1.05
                    transformOrigin: Item.Center
                    source: wallpaperImg
                    visible: greeterWindow.hasWallpaper
                    autoPaddingEnabled: false
                    blurEnabled: true
                    blur: 0.56
                    blurMax: 48
                    brightness: -0.06
                    saturation: 0.08
                    opacity: greeterWindow.enterProgress
                }
            }

            Rectangle {
                anchors.fill: parent
                z: 2
                opacity: greeterWindow.hasWallpaper ? greeterWindow.enterProgress : 0.0
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.36) }
                    GradientStop { position: 0.48; color: Qt.rgba(0, 0, 0, 0.24) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.52) }
                }
            }

            // =================================================================
            // 2. INTERACTIVE FOCUS LAYER
            // =================================================================
            FocusScope {
                id: rootFocusScope
                anchors.fill: parent
                focus: greeterWindow.isPrimaryScreen
                z: 10

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: {
                        if (greeterWindow.modelData && greeterWindow.modelData.name) {
                            greeterRoot.activeScreenName = greeterWindow.modelData.name;
                        }
                        if (greeterRoot.sessionDrawerOpen) {
                            greeterRoot.sessionDrawerOpen = false;
                        }
                        greeterWindow.scheduleFocus();
                    }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_CapsLock) {
                        greeterRoot.capsLockActive = !greeterRoot.capsLockActive;
                        kbSyncTimer.restart();
                    } else if (event.key === Qt.Key_Space && (event.modifiers & Qt.ControlModifier)) {
                        kbSyncTimer.restart();
                    } else if (event.key === Qt.Key_Escape) {
                        if (greeterRoot.sessionDrawerOpen) {
                            greeterRoot.sessionDrawerOpen = false;
                            event.accepted = true;
                        } else if (!greeterRoot.liveGreetd && greeterRoot.passwordText.length === 0) {
                            Qt.quit();
                            event.accepted = true;
                        }
                    }
                }

                // =============================================================
                // 3. UPPER-CENTER HEADER: Subtle RETICLE Emblem + Date + Clock
                // =============================================================
                Item {
                    id: clockBlock
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(greeterWindow.height * 0.11) - 12
                    width: clockColumn.implicitWidth + 32
                    height: clockColumn.implicitHeight + 24

                    opacity: greeterWindow.enterProgress
                    scale: 0.96 + (0.04 * greeterWindow.enterProgress)
                    transformOrigin: Item.Center

                    Column {
                        id: clockColumn
                        anchors.centerIn: parent
                        spacing: 4

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 8
                            opacity: 0.76

                            Image {
                                width: 18
                                height: 18
                                anchors.verticalCenter: parent.verticalCenter
                                source: greeterRoot.brandMarkUrl
                                smooth: true
                                mipmap: true
                                fillMode: Image.PreserveAspectFit
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "RETICLE"
                                color: Qt.rgba(1, 1, 1, 0.84)
                                font.family: greeterRoot.uiFontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.letterSpacing: 2.4
                                textFormat: Text.PlainText
                            }
                        }

                        Item { width: 1; height: 6 }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: greeterRoot.dateLong
                            color: Qt.rgba(1, 1, 1, 0.80)
                            font.family: greeterRoot.uiFontFamily
                            font.pixelSize: Math.round(Math.max(19, Math.min(24, greeterWindow.height * 0.022)))
                            font.weight: Font.Medium
                            font.letterSpacing: -0.2
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: greeterRoot.timeHHMM
                            color: Qt.rgba(1, 1, 1, 0.96)
                            font.family: greeterRoot.uiFontFamily
                            font.pixelSize: Math.round(Math.max(84, Math.min(122, greeterWindow.height * 0.114)))
                            font.weight: Font.DemiBold
                            font.letterSpacing: -3.2
                            font.features: ({ "tnum": 1 })
                            lineHeight: 0.96
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                        }
                    }

                    layer.enabled: greeterWindow.hasWallpaper
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.34)
                        shadowBlur: 0.45
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 3
                    }
                }

                // =============================================================
                // 4. FROSTED OBSIDIAN LOGIN CARD (Primary Screen)
                // Concentricity: card r=26, pad=20; input pill h=44 (r=22), pad=4, inner wells 36 (r=18)
                // =============================================================
                Item {
                    id: cardHost
                    visible: greeterWindow.isPrimaryScreen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: bottomStripHost.top
                    anchors.bottomMargin: Math.round(Math.max(36, greeterWindow.height * 0.065))
                    width: 344
                    height: loginCard.height

                    property real shakeOffset: 0.0

                    opacity: greeterWindow.enterProgress
                    scale: 0.94 + (0.06 * greeterWindow.enterProgress)
                    transformOrigin: Item.Center

                    SequentialAnimation {
                        id: shakeAnim

                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: -11; duration: 42; easing.type: Easing.OutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 10;  duration: 52; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: -7;  duration: 48; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 5;   duration: 44; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: -2;  duration: 38; easing.type: Easing.InOutQuad }
                        NumberAnimation { target: cardHost; property: "shakeOffset"; to: 0;   duration: 42; easing.type: Easing.OutCubic }

                        onFinished: greeterRoot.clearPendingFailure()
                    }

                    Rectangle {
                        id: loginCard
                        x: cardHost.shakeOffset
                        width: cardHost.width
                        height: cardCol.implicitHeight + 40
                        radius: 26
                        antialiasing: true

                        color: Qt.rgba(
                            Math.min(0.10, greeterRoot.surfaceTintColor.r * 0.7 + 0.03),
                            Math.min(0.10, greeterRoot.surfaceTintColor.g * 0.7 + 0.03),
                            Math.min(0.12, greeterRoot.surfaceTintColor.b * 0.7 + 0.04),
                            0.74
                        )
                        border.width: 1
                        border.color: greeterRoot.shaking
                            ? Qt.rgba(1.0, 0.27, 0.23, 0.55)
                            : Qt.rgba(1, 1, 1, 0.12)

                        Behavior on border.color {
                            ColorAnimation { duration: 160; easing.type: Easing.OutCubic }
                        }

                        MouseArea {
                            anchors.fill: parent
                            onPressed: passwordInput.forceActiveFocus()
                        }

                        Column {
                            id: cardCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 20
                            spacing: 14

                            // --- User Discovery Row (Dynamic, Zero Hardcoded Names) ---
                            Item {
                                width: parent.width
                                height: 48

                                // Previous user button (only when multiple users exist)
                                Rectangle {
                                    id: prevUserBtn
                                    visible: greeterRoot.users.length > 1
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: 28
                                    radius: 14
                                    antialiasing: true
                                    color: prevUserArea.pressed
                                        ? Qt.rgba(1, 1, 1, 0.22)
                                        : (prevUserArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                    scale: prevUserArea.pressed ? 0.94 : 1.0

                                    Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                    Shape {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: Qt.rgba(1, 1, 1, 0.85)
                                            strokeWidth: 1.8
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            startX: 7.5; startY: 2.5
                                            PathLine { x: 4.0; y: 6.0 }
                                            PathLine { x: 7.5; y: 9.5 }
                                        }
                                    }

                                    MouseArea {
                                        id: prevUserArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: greeterRoot.selectUserByOffset(-1)
                                    }
                                }

                                // Centered User Avatar + Display Name
                                Row {
                                    anchors.centerIn: parent
                                    spacing: 12

                                    Rectangle {
                                        width: 44
                                        height: 44
                                        radius: 22
                                        antialiasing: true
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Qt.rgba(1, 1, 1, 0.11)

                                        Text {
                                            anchors.centerIn: parent
                                            text: greeterRoot.currentUser.initial || "U"
                                            color: "#F5F5F7"
                                            font.family: greeterRoot.uiFontFamily
                                            font.pixelSize: 18
                                            font.weight: Font.DemiBold
                                            textFormat: Text.PlainText
                                        }
                                    }

                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 1

                                        Text {
                                            text: greeterRoot.currentUser.fullName || greeterRoot.currentUser.username || "User"
                                            color: "#F5F5F7"
                                            font.family: greeterRoot.uiFontFamily
                                            font.pixelSize: 15
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, greeterRoot.users.length > 1 ? 168 : 220)
                                            textFormat: Text.PlainText
                                        }

                                        Text {
                                            visible: greeterRoot.currentUser.username && greeterRoot.currentUser.username.length > 0
                                            text: "@" + greeterRoot.currentUser.username
                                            color: "#8E8E93"
                                            font.family: greeterRoot.uiFontFamily
                                            font.pixelSize: 12
                                            font.weight: Font.Normal
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }

                                // Next user button (only when multiple users exist)
                                Rectangle {
                                    id: nextUserBtn
                                    visible: greeterRoot.users.length > 1
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28
                                    height: 28
                                    radius: 14
                                    antialiasing: true
                                    color: nextUserArea.pressed
                                        ? Qt.rgba(1, 1, 1, 0.22)
                                        : (nextUserArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                    scale: nextUserArea.pressed ? 0.94 : 1.0

                                    Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                    Shape {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: Qt.rgba(1, 1, 1, 0.85)
                                            strokeWidth: 1.8
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            startX: 4.5; startY: 2.5
                                            PathLine { x: 8.0; y: 6.0 }
                                            PathLine { x: 4.5; y: 9.5 }
                                        }
                                    }

                                    MouseArea {
                                        id: nextUserArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: greeterRoot.selectUserByOffset(1)
                                    }
                                }
                            }

                            // --- Concentric Password Capsule (h=44, r=22, pad=4, inner wells 36x36 r=18) ---
                            Rectangle {
                                id: passwordPill
                                width: parent.width
                                height: 44
                                radius: 22
                                antialiasing: true
                                color: Qt.rgba(1, 1, 1, 0.11)
                                border.width: 1
                                border.color: greeterRoot.shaking
                                    ? Qt.rgba(1.0, 0.27, 0.23, 0.72)
                                    : (passwordInput.activeFocus ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.10))

                                Behavior on border.color {
                                    ColorAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onPressed: passwordInput.forceActiveFocus()
                                }

                                // Left concentric 36x36 Caps Lock indicator slot
                                Item {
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
                                        opacity: greeterRoot.capsLockActive ? 1.0 : 0.0
                                        scale: greeterRoot.capsLockActive ? 1.0 : 0.86

                                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                        Shape {
                                            anchors.centerIn: parent
                                            width: 12
                                            height: 12
                                            preferredRendererType: Shape.CurveRenderer
                                            antialiasing: true

                                            ShapePath {
                                                fillColor: "transparent"
                                                strokeColor: Qt.rgba(1, 1, 1, 0.92)
                                                strokeWidth: 1.5
                                                capStyle: ShapePath.RoundCap
                                                joinStyle: ShapePath.RoundJoin
                                                startX: 6.0; startY: 1.6
                                                PathLine { x: 10.2; y: 5.8 }
                                                PathLine { x: 8.1;  y: 5.8 }
                                                PathLine { x: 8.1;  y: 8.2 }
                                                PathLine { x: 3.9;  y: 8.2 }
                                                PathLine { x: 3.9;  y: 5.8 }
                                                PathLine { x: 1.8;  y: 5.8 }
                                                PathLine { x: 6.0;  y: 1.6 }
                                            }
                                            ShapePath {
                                                fillColor: "transparent"
                                                strokeColor: Qt.rgba(1, 1, 1, 0.92)
                                                strokeWidth: 1.5
                                                capStyle: ShapePath.RoundCap
                                                startX: 3.9; startY: 10.4
                                                PathLine { x: 8.1; y: 10.4 }
                                            }
                                        }
                                    }
                                }

                                // Quiet placeholder
                                Text {
                                    anchors.centerIn: parent
                                    visible: greeterRoot.passwordText.length === 0
                                    text: "Enter Password"
                                    color: Qt.rgba(1, 1, 1, 0.45)
                                    font.family: greeterRoot.uiFontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }

                                // Masked password input (auto-focused on boot)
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
                                    font.family: greeterRoot.uiFontFamily
                                    font.pixelSize: 15
                                    font.weight: Font.Medium
                                    font.letterSpacing: 1.2
                                    echoMode: TextInput.Password
                                    passwordCharacter: "•"
                                    passwordMaskDelay: 0
                                    cursorVisible: false
                                    readOnly: greeterRoot.authenticating
                                    clip: true
                                    focus: greeterWindow.isPrimaryScreen

                                    Component.onCompleted: {
                                        text = greeterRoot.passwordText;
                                    }

                                    onTextEdited: {
                                        if (greeterRoot.shaking) {
                                            shakeAnim.stop();
                                            cardHost.shakeOffset = 0.0;
                                            greeterRoot.shaking = false;
                                        }
                                        greeterRoot.errorMessage = "";
                                        greeterRoot.infoMessage = "";
                                        greeterRoot.passwordText = text;
                                    }

                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_CapsLock) {
                                            greeterRoot.capsLockActive = !greeterRoot.capsLockActive;
                                            kbSyncTimer.restart();
                                            return;
                                        }
                                        if (event.key === Qt.Key_Space && (event.modifiers & Qt.ControlModifier)) {
                                            kbSyncTimer.restart();
                                            return;
                                        }
                                        if (event.key === Qt.Key_Up && greeterRoot.users.length > 1) {
                                            greeterRoot.selectUserByOffset(-1);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Down && greeterRoot.users.length > 1) {
                                            greeterRoot.selectUserByOffset(1);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Escape) {
                                            if (greeterRoot.sessionDrawerOpen) {
                                                greeterRoot.sessionDrawerOpen = false;
                                                event.accepted = true;
                                                return;
                                            }
                                            if (greeterRoot.passwordText.length > 0) {
                                                greeterRoot.passwordText = "";
                                                greeterRoot.errorMessage = "";
                                                event.accepted = true;
                                                return;
                                            }
                                            if (!greeterRoot.liveGreetd) {
                                                Qt.quit();
                                                event.accepted = true;
                                                return;
                                            }
                                        }
                                        if (greeterRoot.shaking
                                            && event.key !== Qt.Key_Return
                                            && event.key !== Qt.Key_Enter
                                            && ((event.text && event.text.length > 0) || event.key === Qt.Key_Backspace)) {
                                            shakeAnim.stop();
                                            cardHost.shakeOffset = 0.0;
                                            greeterRoot.shaking = false;
                                            greeterRoot.errorMessage = "";
                                            greeterRoot.passwordText = "";
                                        }
                                    }

                                    Keys.onReturnPressed: event => {
                                        greeterRoot.submitPassword();
                                        event.accepted = true;
                                    }

                                    Keys.onEnterPressed: event => {
                                        greeterRoot.submitPassword();
                                        event.accepted = true;
                                    }
                                }

                                // Right concentric 36x36 circular submit button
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

                                    readonly property bool hasInput: greeterRoot.passwordText.length > 0
                                    readonly property bool canSubmit: !greeterRoot.authenticating && hasInput

                                    color: {
                                        if (!hasInput && !greeterRoot.authenticating) {
                                            return Qt.rgba(1, 1, 1, 0.09);
                                        }
                                        if (submitArea.pressed) {
                                            return Qt.darker(greeterRoot.accentColor, 1.12);
                                        }
                                        if (submitArea.containsMouse) {
                                            return Qt.lighter(greeterRoot.accentColor, 1.08);
                                        }
                                        return greeterRoot.accentColor;
                                    }

                                    scale: (canSubmit && submitArea.pressed) ? 0.94 : 1.0

                                    Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                    Shape {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        opacity: greeterRoot.authenticating
                                            ? 0.0
                                            : (submitBtn.hasInput ? 0.98 : 0.42)

                                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: submitBtn.hasInput ? greeterRoot.accentTextColor : "#FFFFFF"
                                            strokeWidth: 2.1
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            startX: 3.4; startY: 8.0
                                            PathLine { x: 12.2; y: 8.0 }
                                        }
                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: submitBtn.hasInput ? greeterRoot.accentTextColor : "#FFFFFF"
                                            strokeWidth: 2.1
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            startX: 8.4; startY: 4.2
                                            PathLine { x: 12.4; y: 8.0 }
                                            PathLine { x: 8.4;  y: 11.8 }
                                        }
                                    }

                                    Shape {
                                        id: authSpinner
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        visible: greeterRoot.authenticating

                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: greeterRoot.accentTextColor
                                            strokeWidth: 2.1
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
                                            running: authSpinner.visible
                                            from: 0
                                            to: 360
                                            duration: 780
                                            loops: Animation.Infinite
                                        }
                                    }

                                    MouseArea {
                                        id: submitArea
                                        anchors.fill: parent
                                        enabled: submitBtn.canSubmit
                                        hoverEnabled: true
                                        cursorShape: submitBtn.canSubmit ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: greeterRoot.submitPassword()
                                    }
                                }
                            }

                            // --- Status / Error / Keyboard Layout Footer Row ---
                            Item {
                                width: parent.width
                                height: 22

                                Text {
                                    anchors.left: parent.left
                                    anchors.right: kbBadge.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    font.family: greeterRoot.uiFontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                    color: greeterRoot.errorMessage.length > 0
                                        ? "#FF453A"
                                        : (greeterRoot.capsLockActive
                                            ? "#FF9F0A"
                                            : Qt.rgba(1, 1, 1, 0.56))
                                    text: {
                                        if (greeterRoot.errorMessage.length > 0) return greeterRoot.errorMessage;
                                        if (greeterRoot.infoMessage.length > 0) return greeterRoot.infoMessage;
                                        if (greeterRoot.capsLockActive) return "Caps Lock is on";
                                        if (!greeterRoot.liveGreetd) return "Preview mode (Esc to exit)";
                                        return "";
                                    }
                                }

                                // Live clickable keyboard layout badge
                                Rectangle {
                                    id: kbBadge
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(32, kbLabel.implicitWidth + 14)
                                    height: 22
                                    radius: 11
                                    antialiasing: true
                                    color: kbArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09)

                                    Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Text {
                                        id: kbLabel
                                        anchors.centerIn: parent
                                        text: greeterRoot.keyboardLayout
                                        color: Qt.rgba(1, 1, 1, 0.86)
                                        font.family: greeterRoot.uiFontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.4
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: kbArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: greeterRoot.cycleKeyboardLayout()
                                    }
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // 5. INLINE COLLAPSIBLE SESSION DRAWER (NO WAYLAND POPUPS)
                // =============================================================
                Rectangle {
                    id: sessionDrawer
                    visible: greeterWindow.isPrimaryScreen && opacity > 0.01
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: bottomStripHost.top
                    anchors.bottomMargin: 10
                    width: Math.max(228, sessionDrawerCol.implicitWidth + 16)
                    height: sessionDrawerCol.implicitHeight + 16
                    radius: 18
                    antialiasing: true
                    color: Qt.rgba(0.05, 0.05, 0.07, 0.90)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.12)

                    opacity: greeterRoot.sessionDrawerOpen ? 1.0 : 0.0
                    scale: greeterRoot.sessionDrawerOpen ? 1.0 : 0.94
                    transformOrigin: Item.Bottom

                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }

                    Column {
                        id: sessionDrawerCol
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4

                        Repeater {
                            model: greeterRoot.sessions

                            Rectangle {
                                required property var modelData
                                required property int index

                                readonly property bool isCurrent: index === greeterRoot.selectedSessionIndex

                                width: Math.max(212, sessRow.implicitWidth + 24)
                                height: 34
                                radius: 11
                                antialiasing: true
                                color: isCurrent
                                    ? Qt.rgba(1, 1, 1, 0.14)
                                    : (sessItemArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent")

                                Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                Row {
                                    id: sessRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    spacing: 10

                                    Rectangle {
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: isCurrent ? greeterRoot.accentColor : Qt.rgba(1, 1, 1, 0.22)
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.name || modelData.id
                                        color: isCurrent ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78)
                                        font.family: greeterRoot.uiFontFamily
                                        font.pixelSize: 13
                                        font.weight: isCurrent ? Font.DemiBold : Font.Medium
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    id: sessItemArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: greeterRoot.selectSession(index)
                                }
                            }
                        }
                    }
                }

                // =============================================================
                // 6. BOTTOM ACTION STRIP: Session Selector + Suspend / Reboot / Power Off
                // Concentricity: strip h=44 (r=22), pad=4, inner buttons 36 (r=18)
                // =============================================================
                Item {
                    id: bottomStripHost
                    visible: greeterWindow.isPrimaryScreen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 28
                    width: bottomStrip.width
                    height: 44

                    opacity: greeterWindow.enterProgress
                    scale: 0.96 + (0.04 * greeterWindow.enterProgress)
                    transformOrigin: Item.Center

                    // Quiet hover micro-label above the action buttons
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: bottomStrip.top
                        anchors.bottomMargin: 8
                        visible: !greeterRoot.sessionDrawerOpen
                        text: greeterWindow.hoveredActionLabel
                        color: Qt.rgba(1, 1, 1, 0.76)
                        font.family: greeterRoot.uiFontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                        opacity: greeterWindow.hoveredActionLabel.length > 0 ? 1.0 : 0.0

                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        id: bottomStrip
                        anchors.centerIn: parent
                        width: stripRow.implicitWidth + 8
                        height: 44
                        radius: 22
                        antialiasing: true
                        color: Qt.rgba(0.04, 0.04, 0.06, 0.76)
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.10)

                        Row {
                            id: stripRow
                            anchors.centerIn: parent
                            spacing: 6

                            // Session selector pill (h=36, r=18)
                            Rectangle {
                                id: sessionBtn
                                width: sessionBtnRow.implicitWidth + 24
                                height: 36
                                radius: 18
                                antialiasing: true
                                color: greeterRoot.sessionDrawerOpen
                                    ? Qt.rgba(1, 1, 1, 0.18)
                                    : (sessionBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                                scale: sessionBtnArea.pressed ? 0.96 : 1.0

                                Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                Row {
                                    id: sessionBtnRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: greeterRoot.accentColor
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: greeterRoot.currentSession.name || "Hyprland"
                                        color: "#F5F5F7"
                                        font.family: greeterRoot.uiFontFamily
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    Shape {
                                        width: 10
                                        height: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true
                                        rotation: greeterRoot.sessionDrawerOpen ? 180 : 0

                                        Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                        ShapePath {
                                            fillColor: "transparent"
                                            strokeColor: Qt.rgba(1, 1, 1, 0.72)
                                            strokeWidth: 1.6
                                            capStyle: ShapePath.RoundCap
                                            joinStyle: ShapePath.RoundJoin
                                            startX: 2.0; startY: 6.5
                                            PathLine { x: 5.0; y: 3.5 }
                                            PathLine { x: 8.0; y: 6.5 }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: sessionBtnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        greeterRoot.sessionDrawerOpen = !greeterRoot.sessionDrawerOpen;
                                    }
                                }
                            }

                            // Whisper-thin vertical separator
                            Rectangle {
                                width: 1
                                height: 20
                                anchors.verticalCenter: parent.verticalCenter
                                color: Qt.rgba(1, 1, 1, 0.10)
                            }

                            // Suspend (Sleep) 36x36 button
                            Rectangle {
                                width: 36
                                height: 36
                                radius: 18
                                antialiasing: true
                                color: suspendArea.pressed
                                    ? "#9E42CE"
                                    : (suspendArea.containsMouse ? "#BF5AF2" : Qt.rgba(1, 1, 1, 0.09))
                                scale: suspendArea.pressed ? 0.94 : (suspendArea.containsMouse ? 1.04 : 1.0)

                                Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                // Solid crescent moon silhouette (SF-Symbol style)
                                Shape {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: suspendArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
                                        strokeColor: "transparent"
                                        startX: 12.8; startY: 9.8
                                        PathCubic { x: 8.0; y: 14.0; control1X: 11.8; control1Y: 12.6; control2X: 9.8; control2Y: 14.0 }
                                        PathCubic { x: 2.2; y: 8.2;  control1X: 4.8;  control1Y: 14.0; control2X: 2.2; control2Y: 11.4 }
                                        PathCubic { x: 7.0; y: 2.4;  control1X: 2.2;  control1Y: 5.2;  control2X: 4.3; control2Y: 2.8 }
                                        PathCubic { x: 6.4; y: 6.8;  control1X: 5.8;  control1Y: 3.8;  control2X: 5.6; control2Y: 5.4 }
                                        PathCubic { x: 12.8; y: 9.8; control1X: 7.6;  control1Y: 9.2;  control2X: 10.4; control2Y: 10.4 }
                                    }
                                }

                                MouseArea {
                                    id: suspendArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: greeterWindow.hoveredActionLabel = "Suspend"
                                    onExited: if (greeterWindow.hoveredActionLabel === "Suspend") greeterWindow.hoveredActionLabel = ""
                                    onClicked: greeterRoot.runPowerAction("suspend")
                                }
                            }

                            // Reboot 36x36 button
                            Rectangle {
                                width: 36
                                height: 36
                                radius: 18
                                antialiasing: true
                                color: rebootArea.pressed
                                    ? "#D98608"
                                    : (rebootArea.containsMouse ? "#FF9F0A" : Qt.rgba(1, 1, 1, 0.09))
                                scale: rebootArea.pressed ? 0.94 : (rebootArea.containsMouse ? 1.04 : 1.0)

                                Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                Shape {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: rebootArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
                                        strokeWidth: 2.0
                                        capStyle: ShapePath.RoundCap
                                        PathAngleArc {
                                            centerX: 8.0
                                            centerY: 8.2
                                            radiusX: 4.8
                                            radiusY: 4.8
                                            startAngle: -55
                                            sweepAngle: 285
                                            moveToStart: true
                                        }
                                    }
                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: rebootArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
                                        strokeWidth: 2.0
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        startX: 10.6; startY: 2.4
                                        PathLine { x: 11.4; y: 5.3 }
                                        PathLine { x: 8.5;  y: 5.5 }
                                    }
                                }

                                MouseArea {
                                    id: rebootArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: greeterWindow.hoveredActionLabel = "Reboot"
                                    onExited: if (greeterWindow.hoveredActionLabel === "Reboot") greeterWindow.hoveredActionLabel = ""
                                    onClicked: greeterRoot.runPowerAction("reboot")
                                }
                            }

                            // Power Off 36x36 button
                            Rectangle {
                                width: 36
                                height: 36
                                radius: 18
                                antialiasing: true
                                color: powerOffArea.pressed
                                    ? "#D6362C"
                                    : (powerOffArea.containsMouse ? "#FF453A" : Qt.rgba(1, 1, 1, 0.09))
                                scale: powerOffArea.pressed ? 0.94 : (powerOffArea.containsMouse ? 1.04 : 1.0)

                                Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                                Shape {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: powerOffArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
                                        strokeWidth: 2.0
                                        capStyle: ShapePath.RoundCap
                                        PathAngleArc {
                                            centerX: 8.0
                                            centerY: 8.6
                                            radiusX: 4.8
                                            radiusY: 4.8
                                            startAngle: -52
                                            sweepAngle: 284
                                            moveToStart: true
                                        }
                                    }
                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: powerOffArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.86)
                                        strokeWidth: 2.0
                                        capStyle: ShapePath.RoundCap
                                        startX: 8.0; startY: 2.4
                                        PathLine { x: 8.0; y: 7.4 }
                                    }
                                }

                                MouseArea {
                                    id: powerOffArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: greeterWindow.hoveredActionLabel = "Power Off"
                                    onExited: if (greeterWindow.hoveredActionLabel === "Power Off") greeterWindow.hoveredActionLabel = ""
                                    onClicked: greeterRoot.runPowerAction("poweroff")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
