pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // REACTIVE 2-IN-1 TABLET, ROTATION & OSK STATE
    // =========================================================================
    property bool hardwareTabletMode: false
    readonly property bool tabletModeManual: Settings.tabletModeManual
    readonly property bool tabletMode: hardwareTabletMode || tabletModeManual

    readonly property bool rotationLocked: Settings.rotationLocked
    readonly property string autoRotatePolicy: Settings.autoRotatePolicy
    readonly property bool autoRotateActive: !rotationLocked
        && (autoRotatePolicy === "always" || (autoRotatePolicy === "tablet_only" && tabletMode))
    readonly property bool invertRotation: Settings.invertRotation
    readonly property string tabletWindowMode: Settings.tabletWindowMode
    readonly property string homePillMode: Settings.homePillMode
    readonly property bool homePillVisible: homePillMode === "always"
        || (homePillMode === "tablet_only" && tabletMode)
    readonly property string oskLayout: Settings.oskLayout

    property string orientation: "normal"
    property int transform: 0
    property bool hasAccelerometer: false
    property bool evdevAvailable: false
    property string panelName: ""
    property string evdevWarning: ""

    property bool oskVisible: false
    property var oskWindowRef: null
    property bool uinputWritable: true
    property string uinputError: ""
    property string wvkbdBin: ""

    // Phase 10 Batch 2 & Patch Pass: Stylus radial menu, proximity, battery, gesture lock & OSK focus backend
    property bool stylusMenuOpen: false
    property real stylusMenuX: -1
    property real stylusMenuY: -1
    property bool stylusPassthroughOverride: false
    readonly property bool stylusDiagnosticActive: Settings.stylusDiagnosticActive
    property string stylusDeviceName: "wacom-hid-5308-pen"
    property bool stylusInProximity: false
    property bool stylusBatteryAvailable: false
    property int stylusBatteryPct: -1
    property int stylusBatteryStage: 0
    property bool stylusBatteryCharging: false
    property string stylusBatteryStatus: "Unavailable"
    property bool gestureActive: false
    property string oskFocusBackend: ""
    property double _lastBottomSwipeMs: 0
    property double _oskSuppressAutoUntilMs: 0
    property bool _stylusMenuOpenAtCursorPending: false

    // Finger-friendly ergonomic metrics when in tablet mode
    readonly property real touchScale: tabletMode ? 1.18 : 1.0
    readonly property int touchPadding: tabletMode ? 12 : 8

    property int _restartDelayMs: 2000
    property bool _shuttingDown: false

    readonly property string daemonScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/reticle_tablet_daemon.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string touchDaemonScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/reticle_touch_daemon.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string stylusDaemonScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/reticle_stylus_daemon.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string oskFocusDaemonScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/reticle_osk_focus_daemon.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string inputManagerScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/input_manager.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string runtimeDirPath: {
        const rd = Quickshell.env("XDG_RUNTIME_DIR");
        return (rd && rd.length > 0) ? rd : "/run/user/1000";
    }

    // =========================================================================
    // PUBLIC ACTIONS (CALLED BY CONTROL CENTER, IPC, SETTINGS & OVERLAYS)
    // =========================================================================
    function setTabletModeManual(val) {
        const next = SettingsService.setTabletModeManual(val);
        _sendDaemonCmd({ cmd: "set_tablet", value: next });
        return tabletMode;
    }

    function toggleTabletMode() {
        const target = !tabletMode;
        SettingsService.setTabletModeManual(target);
        _sendDaemonCmd({ cmd: "set_tablet", value: target });
        return tabletMode;
    }

    function setRotationLocked(val) {
        const next = SettingsService.setRotationLocked(val);
        _sendDaemonCmd({ cmd: "set_lock", value: next });
        return rotationLocked;
    }

    function toggleRotationLock() {
        return setRotationLocked(!rotationLocked);
    }

    function setAutoRotatePolicy(policy) {
        const next = SettingsService.setAutoRotatePolicy(policy);
        _sendDaemonCmd({ cmd: "set_policy", value: next });
        return next;
    }

    function setInvertRotation(val) {
        const next = SettingsService.setInvertRotation(val);
        _sendDaemonCmd({ cmd: "invert", value: next });
        return next;
    }

    function setTabletWindowMode(mode) {
        const next = SettingsService.setTabletWindowMode(mode);
        if (next === "maximize" && tabletMode) {
            _ensureActiveWindowMaximized();
        }
        return next;
    }

    function setHomePillMode(mode) {
        return SettingsService.setHomePillMode(mode);
    }

    function setOskLayout(lang) {
        const next = SettingsService.setOskLayout(lang);
        const idx = (next === "gr") ? "1" : "0";
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", idx]);
        return next;
    }

    function rotateTo(t) {
        const clamped = Math.max(0, Math.min(3, Math.floor(Number(t) || 0)));
        _sendDaemonCmd({ cmd: "rotate", value: clamped });
        return true;
    }

    function showOsk() {
        if (ShellState.screenLocked) {
            return false;
        }
        if (wvkbdBin.length > 0) {
            _ensureWvkbdRunning(true);
            oskVisible = true;
            return true;
        }
        oskVisible = true;
        return true;
    }

    function showOskAuto() {
        if (ShellState.screenLocked) {
            return false;
        }
        if (!tabletMode || !Settings.autoOskEnabled) {
            return false;
        }
        if (Date.now() < _oskSuppressAutoUntilMs) {
            return false;
        }
        return showOsk();
    }

    function hideOsk(suppressAuto) {
        if (suppressAuto !== false) {
            _oskSuppressAutoUntilMs = Date.now() + 650;
        }
        if (wvkbdBin.length > 0 && wvkbdProc.running) {
            Quickshell.execDetached(["pkill", "-USR1", "-x", _wvkbdName()]);
        }
        oskVisible = false;
    }

    function toggleOsk() {
        if (oskVisible) {
            hideOsk(true);
            return false;
        }
        return showOsk();
    }

    function setUinputStatus(writable, errText) {
        uinputWritable = !!writable;
        uinputError = String(errText || "");
    }

    function openStylusMenuAt(x, y) {
        if (ShellState.screenLocked) {
            return false;
        }
        if (ShellState.controlCenterOpen) ShellState.controlCenterOpen = false;
        if (ShellState.launcherOpen) ShellState.closeLauncher();
        if (ShellState.wallpaperCarouselOpen) ShellState.closeWallpaperCarousel();
        if (ShellState.powerOverlayOpen) ShellState.closePowerOverlay();
        stylusMenuX = isFinite(Number(x)) ? Number(x) : -1;
        stylusMenuY = isFinite(Number(y)) ? Number(y) : -1;
        stylusMenuOpen = true;
        return true;
    }

    function openStylusMenu() {
        if (ShellState.screenLocked) {
            return false;
        }
        if (cursorPosProc.running) {
            _stylusMenuOpenAtCursorPending = true;
            return true;
        }
        _stylusMenuOpenAtCursorPending = true;
        cursorPosProc.command = ["hyprctl", "cursorpos", "-j"];
        cursorPosProc.running = true;
        return true;
    }

    function closeStylusMenu() {
        _stylusMenuOpenAtCursorPending = false;
        stylusMenuOpen = false;
    }

    function toggleStylusMenu() {
        if (stylusMenuOpen) {
            closeStylusMenu();
            return false;
        }
        return openStylusMenu();
    }

    function toggleStylusMenuAt(x, y) {
        if (stylusMenuOpen) {
            closeStylusMenu();
            return false;
        }
        return openStylusMenuAt(x, y);
    }

    function injectStylusAction(action) {
        const act = String(action || "").trim();
        if (act.length === 0) return false;
        Quickshell.execDetached(["python3", stylusDaemonScriptPath, "--inject", act]);
        return true;
    }

    function toggleStylusPassthrough() {
        stylusPassthroughOverride = !stylusPassthroughOverride;
        Quickshell.execDetached(["python3", stylusDaemonScriptPath, "--toggle-passthrough"]);
        return stylusPassthroughOverride;
    }

    function setStylusDiagnostic(active) {
        const next = SettingsService.setStylusDiagnosticActive(!!active);
        Quickshell.execDetached(["python3", stylusDaemonScriptPath, "--set-diagnostic", next ? "true" : "false"]);
        return next;
    }

    function setStylusCalibrating(active) {
        Quickshell.execDetached(["python3", stylusDaemonScriptPath, "--set-calibrating", active ? "true" : "false"]);
        return !!active;
    }

    function reloadTouchDaemon() {
        Quickshell.execDetached(["python3", touchDaemonScriptPath, "--reload-config"]);
        return true;
    }

    function reloadStylusDaemon() {
        Quickshell.execDetached(["python3", stylusDaemonScriptPath, "--reload-config"]);
        return true;
    }

    function reloadOskFocusDaemon() {
        Quickshell.execDetached(["python3", oskFocusDaemonScriptPath, "--reload-config"]);
        return true;
    }

    function canTriggerBottomSwipe() {
        return (Date.now() - _lastBottomSwipeMs) >= 400;
    }

    function markBottomSwipeTriggered() {
        _lastBottomSwipeMs = Date.now();
        const tsSec = (_lastBottomSwipeMs / 1000.0).toFixed(3);
        const path = runtimeDirPath + "/reticle-bottom-swipe.ts";
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\"", "_", tsSec, path]);
    }

    function applyStylusHyprlandSettings() {
        Quickshell.execDetached(["python3", inputManagerScriptPath, "write-lua"]);
        const devName = stylusDeviceName || "wacom-hid-5308-pen";
        const safeDev = devName.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
        const outField = Settings.stylusMapToInternal
            ? ('output = "' + (panelName || "eDP-1").replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"')
            : 'output = ""';
        const lhField = Settings.stylusLeftHanded ? "left_handed = true" : "left_handed = false";
        Quickshell.execDetached(["hyprctl", "eval", 'hl.device({ name = "' + safeDev + '", ' + outField + ', ' + lhField + ' })']);
        reloadStylusDaemon();
        return true;
    }

    // =========================================================================
    // INTERNAL DAEMON & WVKBD BRIDGE
    // =========================================================================
    function _wvkbdName() {
        const slash = wvkbdBin.lastIndexOf("/");
        return slash >= 0 ? wvkbdBin.slice(slash + 1) : wvkbdBin;
    }

    function _colorHex(c, fallback) {
        const s = String(c || "").replace("#", "").trim();
        return /^[0-9A-Fa-f]{6}$/.test(s) ? s : fallback;
    }

    function _ensureWvkbdRunning(showNow) {
        if (wvkbdBin.length === 0) return;
        if (!wvkbdProc.running) {
            const bg = _colorHex(Theme.bgPill, "000000");
            const fg = _colorHex(Theme.dynamicSurfaceContainer, "1c1c22");
            const press = _colorHex(Theme.systemAccent, "0a84ff");
            const text = Theme.isLight ? "121216" : "f5f5f7";
            const args = [wvkbdBin, "--bg", bg, "--fg", fg, "--press", press, "--text", text];
            if (!showNow) {
                args.push("--hidden");
            }
            wvkbdProc.command = args;
            wvkbdProc.running = true;
        } else if (showNow) {
            Quickshell.execDetached(["pkill", "-USR2", "-x", _wvkbdName()]);
        }
    }

    function _sendDaemonCmd(payload) {
        if (daemonProc.running) {
            daemonProc.write(JSON.stringify(payload) + "\n");
            return;
        }
        // Fallback one-shot CLI update if daemon is restarting
        const op = payload.cmd;
        const val = payload.value;
        if (op === "set_lock") {
            Quickshell.execDetached(["python3", daemonScriptPath, "--set-lock", val ? "true" : "false"]);
        } else if (op === "set_policy") {
            Quickshell.execDetached(["python3", daemonScriptPath, "--set-policy", String(val)]);
        } else if (op === "set_tablet") {
            Quickshell.execDetached(["python3", daemonScriptPath, "--set-tablet", val ? "true" : "false"]);
        } else if (op === "invert") {
            Quickshell.execDetached(["python3", daemonScriptPath, "--invert", val ? "true" : "false"]);
        } else if (op === "rotate") {
            Quickshell.execDetached(["python3", daemonScriptPath, "--rotate", String(val)]);
        }
    }

    function _syncPersistedToDaemon() {
        if (!Settings.hydrated || !daemonProc.running) return;
        _sendDaemonCmd({ cmd: "set_tablet", value: Settings.tabletModeManual });
        _sendDaemonCmd({ cmd: "set_lock", value: Settings.rotationLocked });
        _sendDaemonCmd({ cmd: "set_policy", value: Settings.autoRotatePolicy });
        _sendDaemonCmd({ cmd: "invert", value: Settings.invertRotation });
    }

    function _handleDaemonLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.length === 0) return;
        try {
            const msg = JSON.parse(line);
            if (!msg || typeof msg !== "object") return;
            const ev = msg.event || "";
            if (ev === "state") {
                _restartDelayMs = 2000;
                hardwareTabletMode = msg.hardwareTabletMode === true;
                if (typeof msg.orientation === "string" && msg.orientation.length > 0) {
                    orientation = msg.orientation;
                }
                if (typeof msg.transform === "number") {
                    transform = msg.transform;
                }
                hasAccelerometer = msg.hasAccelerometer === true;
                evdevAvailable = msg.evdevAvailable === true;
                if (typeof msg.panelName === "string") {
                    panelName = msg.panelName;
                }
            } else if (ev === "tablet_mode") {
                hardwareTabletMode = msg.active === true;
            } else if (ev === "orientation") {
                if (typeof msg.orientation === "string") {
                    orientation = msg.orientation;
                }
                if (typeof msg.transform === "number") {
                    transform = msg.transform;
                }
            } else if (ev === "warning") {
                if (typeof msg.message === "string") {
                    evdevWarning = msg.message;
                }
            }
        } catch (e) {
            console.warn("[Reticle:TabletService] failed to parse daemon line:", line, e);
        }
    }

    function _ensureActiveWindowMaximized() {
        if (!tabletMode || tabletWindowMode !== "maximize" || activeWinProc.running) {
            return;
        }
        activeWinProc.command = ["hyprctl", "activewindow", "-j"];
        activeWinProc.running = true;
    }

    onTabletModeChanged: {
        if (tabletMode && tabletWindowMode === "maximize") {
            _ensureActiveWindowMaximized();
        }
        reloadOskFocusDaemon();
    }

    Connections {
        target: Settings
        function onHydratedChanged() {
            if (Settings.hydrated) {
                svc._syncPersistedToDaemon();
            }
        }
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked && svc.oskVisible) {
                svc.hideOsk(false);
            }
            if (ShellState.screenLocked && ShellState.penAutoDocked) {
                penAutoHideTimer.stop();
                ShellState.hidePenAutoMinimal();
            }
        }
        function onExpandedIdChanged() {
            if (ShellState.expandedId === "pen") {
                penAutoHideTimer.stop();
                Quickshell.execDetached(["python3", svc.stylusDaemonScriptPath, "--refresh-battery"]);
            } else if (ShellState.penAutoDocked && !svc.stylusInProximity) {
                penAutoHideTimer.restart();
            }
        }
    }

    Connections {
        target: Settings
        function onPenIslandAutoShowChanged() {
            if (!Settings.penIslandAutoShow && ShellState.penAutoDocked) {
                penAutoHideTimer.stop();
                ShellState.hidePenAutoMinimal();
            }
        }
    }

    Timer {
        id: penAutoHideTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (!svc.stylusInProximity
                && ShellState.penAutoDocked
                && ShellState.expandedId !== "pen"
                && ShellState.stagedExtendedId !== "pen") {
                ShellState.hidePenAutoMinimal();
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event && event.name === "openwindow" && svc.tabletMode && svc.tabletWindowMode === "maximize") {
                maximizeDelayTimer.restart();
            }
        }
    }

    Timer {
        id: maximizeDelayTimer
        interval: 90
        repeat: false
        onTriggered: svc._ensureActiveWindowMaximized()
    }

    Timer {
        id: daemonRestartTimer
        interval: svc._restartDelayMs
        repeat: false
        onTriggered: {
            if (!svc._shuttingDown && !daemonProc.running) {
                svc._restartDelayMs = Math.min(15000, svc._restartDelayMs * 2);
                daemonProc.running = true;
            }
        }
    }

    Process {
        id: wvkbdProbeProc
        command: ["sh", "-c", "command -v wvkbd-mobintl || command -v wvkbd-deskintl || command -v wvkbd || true"]
        stdout: StdioCollector {
            id: wvkbdProbeOut
            onStreamFinished: {
                svc.wvkbdBin = String(wvkbdProbeOut.text || "").trim().split("\n")[0].trim();
            }
        }
    }

    Process {
        id: wvkbdProc
        onExited: {
            svc.oskVisible = false;
        }
    }

    Process {
        id: activeWinProc
        stdout: StdioCollector {
            id: activeWinOut
            onStreamFinished: {
                const raw = String(activeWinOut.text || "").trim();
                if (raw.length === 0 || raw === "{}") return;
                try {
                    const win = JSON.parse(raw);
                    if (win && win.address && Number(win.fullscreen || 0) === 0) {
                        Hyprland.dispatch('hl.dsp.window.fullscreen({ mode = 1 })');
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: cursorPosProc
        stdout: StdioCollector {
            id: cursorPosOut
            onStreamFinished: {
                if (!svc._stylusMenuOpenAtCursorPending) return;
                svc._stylusMenuOpenAtCursorPending = false;
                let cx = -1;
                let cy = -1;
                try {
                    const parsed = JSON.parse(String(cursorPosOut.text || "").trim() || "{}");
                    if (typeof parsed.x === "number") cx = parsed.x;
                    if (typeof parsed.y === "number") cy = parsed.y;
                } catch (e) {}
                svc.openStylusMenuAt(cx, cy);
            }
        }
        onExited: (exitCode, _exitStatus) => {
            if (exitCode !== 0 && svc._stylusMenuOpenAtCursorPending) {
                svc._stylusMenuOpenAtCursorPending = false;
                svc.openStylusMenuAt(-1, -1);
            }
        }
    }

    Process {
        id: daemonProc
        stdinEnabled: true
        command: ["python3", "-u", svc.daemonScriptPath, "--daemon", "--replace"]

        stdout: SplitParser {
            onRead: line => svc._handleDaemonLine(line)
        }

        stderr: SplitParser {
            onRead: line => {
                const msg = String(line || "").trim();
                if (msg.length > 0) {
                    console.warn("[Reticle:TabletDaemon]", msg);
                }
            }
        }

        onStarted: {
            if (Settings.hydrated) {
                svc._syncPersistedToDaemon();
            }
        }

        onExited: {
            if (!svc._shuttingDown) {
                daemonRestartTimer.restart();
            }
        }
    }

    function _ingestStylusState(rawText) {
        const txt = String(rawText || "").trim();
        if (txt.length === 0) return;
        try {
            const st = JSON.parse(txt);
            if (!st || typeof st !== "object") return;
            const prevProx = stylusInProximity;
            const nextProx = st.inProximity === true;
            stylusInProximity = nextProx;
            if (typeof st.deviceName === "string" && st.deviceName.length > 0) {
                stylusDeviceName = st.deviceName;
            }
            if (st.passthroughActive !== undefined) {
                stylusPassthroughOverride = st.passthroughActive === true;
            }
            if (st.batteryAvailable !== undefined) {
                stylusBatteryAvailable = st.batteryAvailable === true;
            }
            if (typeof st.batteryPct === "number") {
                stylusBatteryPct = Math.round(st.batteryPct);
            }
            if (typeof st.batteryStage === "number") {
                stylusBatteryStage = Math.max(0, Math.min(5, Math.round(st.batteryStage)));
            }
            if (st.batteryCharging !== undefined) {
                stylusBatteryCharging = st.batteryCharging === true;
            }
            if (typeof st.batteryStatus === "string" && st.batteryStatus.length > 0) {
                stylusBatteryStatus = st.batteryStatus;
            }
            if (nextProx) {
                penAutoHideTimer.stop();
                if (Settings.penIslandAutoShow && !ShellState.isDocked("pen") && !ShellState.isDetached("pen")) {
                    ShellState.showPenAutoMinimal();
                }
            } else if (prevProx && ShellState.penAutoDocked) {
                penAutoHideTimer.restart();
            }
        } catch (e) {}
    }

    function _ingestOskFocusState(rawText) {
        const txt = String(rawText || "").trim();
        if (txt.length === 0) return;
        try {
            const st = JSON.parse(txt);
            if (st && typeof st.backend === "string") {
                oskFocusBackend = st.backend;
            }
        } catch (e) {}
    }

    FileView {
        id: stylusStateFile
        path: svc.runtimeDirPath + "/reticle-stylus-state.json"
        blockLoading: false
        watchChanges: true
        onFileChanged: stylusStateFile.reload()
        onLoaded: svc._ingestStylusState(stylusStateFile.text())
    }

    function _clearGestureActive() {
        gestureActiveTimeoutTimer.stop();
        svc.gestureActive = false;
    }

    function _ingestGestureActive(rawText) {
        const txt = String(rawText || "").trim();
        const parts = txt.length > 0 ? txt.split(/\s+/) : [];
        if (parts.length === 0 || parts[0] !== "1") {
            svc._clearGestureActive();
            return;
        }
        let remainingMs = 600;
        if (parts.length >= 2) {
            const tsMs = Number(parts[1]);
            if (isFinite(tsMs) && tsMs > 0) {
                const ageMs = Date.now() - tsMs;
                if (ageMs >= 600) {
                    svc._clearGestureActive();
                    return;
                }
                remainingMs = Math.max(50, Math.min(600, Math.round(600 - Math.max(0, ageMs))));
            }
        }
        svc.gestureActive = true;
        gestureActiveTimeoutTimer.interval = remainingMs;
        gestureActiveTimeoutTimer.restart();
    }

    Timer {
        id: gestureActiveTimeoutTimer
        interval: 600
        repeat: false
        onTriggered: svc.gestureActive = false
    }

    FileView {
        id: gestureActiveFile
        path: svc.runtimeDirPath + "/reticle-gesture-active"
        blockLoading: false
        printErrors: false
        watchChanges: true
        onFileChanged: gestureActiveFile.reload()
        onLoaded: svc._ingestGestureActive(gestureActiveFile.text())
        onLoadFailed: svc._clearGestureActive()
    }

    FileView {
        id: oskFocusStateFile
        path: svc.runtimeDirPath + "/reticle-osk-focus-state.json"
        blockLoading: false
        watchChanges: true
        onFileChanged: oskFocusStateFile.reload()
        onLoaded: svc._ingestOskFocusState(oskFocusStateFile.text())
    }

    Component.onCompleted: {
        wvkbdProbeProc.running = true;
        daemonProc.running = true;
    }

    Component.onDestruction: {
        _shuttingDown = true;
        daemonRestartTimer.stop();
        maximizeDelayTimer.stop();
        penAutoHideTimer.stop();
        gestureActiveTimeoutTimer.stop();
        wvkbdProbeProc.running = false;
        activeWinProc.running = false;
        cursorPosProc.running = false;
        wvkbdProc.running = false;
        daemonProc.running = false;
    }
}
