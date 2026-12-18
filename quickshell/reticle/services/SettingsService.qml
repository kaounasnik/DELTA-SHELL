pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // 1. PERSISTENT CONFIG (BACKED BY ~/.config/reticle/settings.json VIA Settings)
    // =========================================================================
    readonly property real windowOpacity: Settings.windowOpacity
    readonly property real uiScale: Settings.uiScale
    readonly property real lastConfirmedScale: Settings.lastConfirmedScale
    readonly property real pendingScale: Settings.pendingScale
    readonly property double pendingConfirmDeadlineMs: Settings.pendingConfirmDeadlineMs
    readonly property real activeUiScale: {
        const raw = Quickshell.env("QT_SCALE_FACTOR");
        if (!raw || String(raw).trim().length === 0) {
            return 1.0;
        }
        const n = Number(String(raw).trim());
        if (isNaN(n) || !isFinite(n) || n < 0.85 || n > 1.60) {
            return 1.0;
        }
        return Settings.snapUiScale(n, 1.0);
    }
    readonly property bool use24HourClock: Settings.use24HourClock
    readonly property bool showClockSeconds: Settings.showClockSeconds
    readonly property string dateFormat: Settings.dateFormat
    readonly property string unitSystem: Settings.unitSystem
    readonly property string tempUnit: Settings.tempUnit
    readonly property string windUnit: Settings.windUnit
    readonly property var defaultApps: Settings.defaultApps
    readonly property string activeHomeProfileId: Settings.activeHomeProfileId
    readonly property bool autoHideBar: Settings.autoHideBar
    readonly property bool launchWelcomeOnStartup: Settings.launchWelcomeOnStartup
    readonly property string githubUrl: Settings.githubUrl
    readonly property string instagramUrl: Settings.instagramUrl
    readonly property string contactEmail: Settings.contactEmail
    readonly property string uiFont: Settings.uiFont
    readonly property string monoFont: Settings.monoFont
    readonly property string screensaverStyle: Settings.screensaverStyle
    readonly property bool reduceMotion: Settings.reduceMotion
    readonly property var inputConfig: Settings.input
    readonly property var displaysConfig: Settings.displays
    readonly property var accessibilityConfig: Settings.accessibility
    readonly property real textScale: Theme.textScale
    readonly property bool focusRing: !!(Settings.accessibility && Settings.accessibility.focusRing === true)
    readonly property bool highContrastBorders: !!(Settings.accessibility && Settings.accessibility.highContrastBorders === true)
    readonly property string themeMode: ThemeEngineService.themeMode
    readonly property bool tabletModeManual: Settings.tabletModeManual
    readonly property bool rotationLocked: Settings.rotationLocked
    readonly property string autoRotatePolicy: Settings.autoRotatePolicy
    readonly property bool invertRotation: Settings.invertRotation
    readonly property string tabletWindowMode: Settings.tabletWindowMode
    readonly property string homePillMode: Settings.homePillMode
    readonly property string oskLayout: Settings.oskLayout
    readonly property real oskPosX: Settings.oskPosX
    readonly property real oskPosY: Settings.oskPosY
    readonly property bool autoOskEnabled: Settings.autoOskEnabled
    readonly property bool touchGesturesEnabled: Settings.touchGesturesEnabled
    readonly property string touchGestureSensitivity: Settings.touchGestureSensitivity
    readonly property string touchTopRightAction: Settings.touchTopRightAction
    readonly property string touchTopLeftAction: Settings.touchTopLeftAction
    readonly property string touchTopCenterAction: Settings.touchTopCenterAction
    readonly property string touchBottomAction: Settings.touchBottomAction
    readonly property string touchSideEdgeAction: Settings.touchSideEdgeAction
    readonly property string touchThreeFingerSwipe: Settings.touchThreeFingerSwipe
    readonly property string touchThreeFingerVertical: Settings.touchThreeFingerVertical
    readonly property string touchThreeFingerHoldDrag: Settings.touchThreeFingerHoldDrag
    readonly property string touchFourFingerSwipe: Settings.touchFourFingerSwipe
    readonly property string touchFourFingerUp: Settings.touchFourFingerUp
    readonly property string touchFourFingerDown: Settings.touchFourFingerDown
    readonly property string touchTwoFingerPinch: Settings.touchTwoFingerPinch
    readonly property string stylusHardwareProfile: Settings.stylusHardwareProfile
    readonly property bool stylusHasTailEraser: Settings.stylusHasTailEraser
    readonly property int stylusLowerKeyCode: Settings.stylusLowerKeyCode
    readonly property int stylusUpperKeyCode: Settings.stylusUpperKeyCode
    readonly property bool penIslandAutoShow: Settings.penIslandAutoShow
    readonly property string stylusLowerShort: Settings.stylusLowerShort
    readonly property string stylusLowerLong: Settings.stylusLowerLong
    readonly property string stylusUpperShort: Settings.stylusUpperShort
    readonly property string stylusUpperLong: Settings.stylusUpperLong
    readonly property bool stylusLeftHanded: Settings.stylusLeftHanded
    readonly property bool stylusDisableTouchNearPen: Settings.stylusDisableTouchNearPen
    readonly property bool stylusMapToInternal: Settings.stylusMapToInternal
    readonly property var stylusPassthroughApps: Settings.stylusPassthroughApps
    readonly property bool stylusDiagnosticActive: Settings.stylusDiagnosticActive

    // =========================================================================
    // 2. WINDOW LIFECYCLE & NAVIGATION STATE
    // =========================================================================
    property bool windowOpen: false
    property string activeCategoryId: "about"
    property string highlightedSettingKey: ""

    // =========================================================================
    // 3. LIVE TELEMETRY & BACKEND STATE (ON-DEMAND, ZERO BACKGROUND POLLING)
    // =========================================================================
    property string hostname: "Device"
    property var systemAbout: null
    property bool aboutLoading: false
    property string aboutError: ""

    property var wifiStatus: ({
        connected: false,
        interface: "",
        ssid: "",
        bssid: "--",
        security: "--",
        band: "--",
        freqMhz: 0,
        channel: 0,
        linkRate: "--",
        signal: 0,
        ipv4: "--",
        ipv4Cidr: "--",
        gateway: "--",
        dns: "--",
        ipv6: "--",
        mac: "--",
        mtu: "--",
        metered: "Unknown",
        profileName: "",
        profileUuid: ""
    })
    property var savedWifiNetworks: []
    property bool wifiDetailsLoading: false
    property bool wifiActionBusy: false
    property string wifiActionStatus: ""
    property string wifiActionError: ""

    property var defaultAppCategories: ({
        browser: [],
        terminal: [],
        fileManager: [],
        editor: [],
        audioMixer: [],
        imageViewer: [],
        videoPlayer: [],
        audioPlayer: [],
        pdfViewer: []
    })
    property var resolvedDefaultApps: ({})
    property bool defaultAppsLoading: false
    property string defaultAppsError: ""

    property string timezone: ""
    property bool ntpSynchronized: false
    property bool timezoneLoading: false

    // Global Shell UI Scale confirmation & monitor telemetry state
    property bool scaleConfirmPending: false
    property int scaleConfirmSecondsLeft: 0
    property real scaleConfirmProgress: 1.0
    property bool scaleReloadInProgress: false
    property real monitorScale: 1.0
    property string monitorName: ""
    property string monitorResolution: ""
    property bool monitorInfoLoaded: false
    property bool monitorInfoLoading: false

    // System-wide font discovery & application state (on-demand via font_manager.py)
    property var availableSansFonts: []
    property var availableMonoFonts: []
    property bool fontsLoading: false
    property bool fontsApplying: false
    property string fontsError: ""
    property var _queuedFontPayload: null

    property string _pendingOpenCategory: ""

    readonly property string launcherScriptPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/.local/bin/reticle-shell-launch") : "reticle-shell-launch";
    }
    readonly property string fallbackLauncherScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../../../scripts/reticle-shell-launch").toString().replace(/^file:\/\//, "")
    )
    readonly property string aboutScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/system_about.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string wifiScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/wifi_details.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string defaultAppsScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/default_apps.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string fontManagerScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/font_manager.py").toString().replace(/^file:\/\//, "")
    )

    // =========================================================================
    // CONFIG MUTATORS (PERSIST IMMEDIATELY TO ~/.config/reticle/settings.json)
    // =========================================================================
    function setWindowOpacity(val) {
        const clamped = Math.max(0.55, Math.min(1.0, Math.round(Number(val) * 100) / 100));
        if (isNaN(clamped) || Math.abs(Settings.windowOpacity - clamped) < 0.001) {
            return;
        }
        Settings.windowOpacity = clamped;
        Settings.save();
    }

    function setUse24HourClock(val) {
        const next = !!val;
        if (Settings.use24HourClock === next) {
            return;
        }
        Settings.use24HourClock = next;
        Settings.save();
    }

    function setShowClockSeconds(val) {
        const next = !!val;
        if (Settings.showClockSeconds === next) {
            return;
        }
        Settings.showClockSeconds = next;
        Settings.save();
    }

    function setDateFormat(fmt) {
        const next = String(fmt || "dmy").trim();
        if (next !== "dmy" && next !== "mdy" && next !== "iso") {
            return;
        }
        if (Settings.dateFormat === next) {
            return;
        }
        Settings.dateFormat = next;
        Settings.save();
    }

    function setUnitSystem(sys) {
        const next = String(sys || "metric").trim();
        if (next !== "metric" && next !== "imperial") {
            return;
        }
        Settings.unitSystem = next;
        if (next === "imperial") {
            Settings.tempUnit = "F";
            Settings.windUnit = "mph";
        } else {
            Settings.tempUnit = "C";
            Settings.windUnit = "km/h";
        }
        Settings.save();
    }

    function setTempUnit(unit) {
        const next = String(unit || "C").trim().toUpperCase();
        if (next !== "C" && next !== "F") {
            return;
        }
        if (Settings.tempUnit === next) {
            return;
        }
        Settings.tempUnit = next;
        Settings.save();
    }

    function setWindUnit(unit) {
        const next = String(unit || "km/h").trim();
        if (next !== "km/h" && next !== "m/s" && next !== "mph") {
            return;
        }
        if (Settings.windUnit === next) {
            return;
        }
        Settings.windUnit = next;
        Settings.save();
    }

    function setActiveHomeProfileId(profileId) {
        const next = String(profileId || "default").trim() || "default";
        if (Settings.activeHomeProfileId === next) {
            return;
        }
        Settings.activeHomeProfileId = next;
        Settings.save();
    }

    function setAutoHideBar(val) {
        const next = !!val;
        if (Settings.autoHideBar === next) {
            return;
        }
        Settings.autoHideBar = next;
        Settings.save();
    }

    function toggleAutoHideBar() {
        setAutoHideBar(!Settings.autoHideBar);
        return Settings.autoHideBar;
    }

    function setLaunchWelcomeOnStartup(val) {
        const next = !!val;
        if (Settings.launchWelcomeOnStartup === next) {
            return;
        }
        Settings.launchWelcomeOnStartup = next;
        Settings.save();
    }

    function setGithubUrl(url) {
        const next = String(url || "").trim() || "https://github.com/kaounasnik/reticle-shell";
        if (Settings.githubUrl === next) {
            return;
        }
        Settings.githubUrl = next;
        Settings.save();
    }

    function setInstagramUrl(url) {
        const next = String(url || "").trim() || "https://instagram.com/";
        if (Settings.instagramUrl === next) {
            return;
        }
        Settings.instagramUrl = next;
        Settings.save();
    }

    function setContactEmail(email) {
        const next = String(email || "").trim();
        if (Settings.contactEmail === next) {
            return;
        }
        Settings.contactEmail = next;
        Settings.save();
    }

    function setThemeMode(mode) {
        return ThemeEngineService.setThemeMode(mode);
    }

    function setScreensaverStyle(style) {
        const cleaned = String(style || "radar").trim();
        const next = cleaned.length > 0 ? cleaned : "radar";
        if (Settings.screensaverStyle === next) {
            return next;
        }
        Settings.screensaverStyle = next;
        Settings.save();
        return next;
    }

    function setReduceMotion(val) {
        const next = !!val;
        if (Settings.reduceMotion === next) {
            return next;
        }
        Settings.reduceMotion = next;
        Settings.save();
        return next;
    }

    function setAccessibilityOption(key, value) {
        const k = String(key || "").trim();
        if (k.length === 0) {
            return;
        }
        if (k === "reduceMotion") {
            setReduceMotion(value);
            return;
        }
        const next = Object.assign({}, Settings.accessibility || Settings.defaultAccessibilityConfig());
        next[k] = value;
        Settings.accessibility = Settings.normalizeAccessibilityConfig(next);
        Settings.save();
    }

    function setInputConfig(obj) {
        if (!obj || typeof obj !== "object") {
            return;
        }
        const next = Object.assign({}, Settings.input || Settings.defaultInputConfig(), obj);
        Settings.input = Settings.normalizeInputConfig(next);
        Settings.save();
    }

    function setDisplaysConfig(obj) {
        if (!obj || typeof obj !== "object") {
            return;
        }
        const next = Object.assign({}, Settings.displays || Settings.defaultDisplaysConfig(), obj);
        Settings.displays = Settings.normalizeDisplaysConfig(next);
        Settings.save();
    }

    function setTabletModeManual(val) {
        const next = !!val;
        if (Settings.tabletModeManual === next) {
            return next;
        }
        Settings.tabletModeManual = next;
        Settings.save();
        return next;
    }

    function setRotationLocked(val) {
        const next = !!val;
        if (Settings.rotationLocked === next) {
            return next;
        }
        Settings.rotationLocked = next;
        Settings.save();
        return next;
    }

    function setAutoRotatePolicy(policy) {
        const p = String(policy || "tablet_only").trim().toLowerCase();
        const next = (p === "tablet_only" || p === "always" || p === "locked") ? p : "tablet_only";
        if (Settings.autoRotatePolicy === next) {
            return next;
        }
        Settings.autoRotatePolicy = next;
        Settings.save();
        return next;
    }

    function setInvertRotation(val) {
        const next = !!val;
        if (Settings.invertRotation === next) {
            return next;
        }
        Settings.invertRotation = next;
        Settings.save();
        return next;
    }

    function setTabletWindowMode(mode) {
        const m = String(mode || "keep").trim().toLowerCase();
        const next = (m === "maximize") ? "maximize" : "keep";
        if (Settings.tabletWindowMode === next) {
            return next;
        }
        Settings.tabletWindowMode = next;
        Settings.save();
        return next;
    }

    function setHomePillMode(mode) {
        const m = String(mode || "tablet_only").trim().toLowerCase();
        const next = (m === "always" || m === "off" || m === "tablet_only") ? m : "tablet_only";
        if (Settings.homePillMode === next) {
            return next;
        }
        Settings.homePillMode = next;
        Settings.save();
        return next;
    }

    function setOskLayout(lang) {
        const l = String(lang || "en").trim().toLowerCase();
        const next = (l === "gr") ? "gr" : "en";
        if (Settings.oskLayout === next) {
            return next;
        }
        Settings.oskLayout = next;
        Settings.save();
        return next;
    }

    function setOskPosition(fx, fy) {
        const nx = Math.max(0.0, Math.min(1.0, Math.round(Number(fx) * 1000) / 1000));
        const ny = Math.max(0.0, Math.min(1.0, Math.round(Number(fy) * 1000) / 1000));
        if (isNaN(nx) || isNaN(ny)) {
            return;
        }
        if (Math.abs(Settings.oskPosX - nx) < 0.001 && Math.abs(Settings.oskPosY - ny) < 0.001) {
            return;
        }
        Settings.oskPosX = nx;
        Settings.oskPosY = ny;
        Settings.save();
    }

    function resetOskPosition() {
        if (Settings.oskPosX < 0 && Settings.oskPosY < 0) {
            return;
        }
        Settings.oskPosX = -1.0;
        Settings.oskPosY = -1.0;
        Settings.save();
    }

    function setTouchGesturesEnabled(val) {
        const next = !!val;
        if (Settings.touchGesturesEnabled === next) {
            return next;
        }
        Settings.touchGesturesEnabled = next;
        Settings.save();
        return next;
    }

    function setTouchGestureSensitivity(val) {
        const s = String(val || "balanced").trim().toLowerCase();
        const next = (s === "low" || s === "balanced" || s === "high") ? s : "balanced";
        if (Settings.touchGestureSensitivity === next) {
            return next;
        }
        Settings.touchGestureSensitivity = next;
        Settings.save();
        return next;
    }

    function setAutoOskEnabled(val) {
        const next = !!val;
        if (Settings.autoOskEnabled === next) {
            return next;
        }
        Settings.autoOskEnabled = next;
        Settings.save();
        return next;
    }

    function _setTouchAction(propName, val, fallback) {
        const valid = [
            "controlcenter", "notifications", "launcher", "osk", "clipboard",
            "screenshot_region", "radial_menu", "workspace", "maximize_dismiss",
            "fullscreen_float", "fullscreen", "float_toggle", "move_tile",
            "move_workspace", "scratchpad", "close_window", "dismiss_overlay",
            "toggle_split", "back", "none"
        ];
        const v = String(val || fallback).trim().toLowerCase();
        const next = (valid.indexOf(v) !== -1) ? v : fallback;
        if (Settings[propName] === next) {
            return next;
        }
        Settings[propName] = next;
        Settings.save();
        return next;
    }

    function setTouchTopRightAction(val) {
        return _setTouchAction("touchTopRightAction", val, "controlcenter");
    }

    function setTouchTopLeftAction(val) {
        return _setTouchAction("touchTopLeftAction", val, "notifications");
    }

    function setTouchTopCenterAction(val) {
        return _setTouchAction("touchTopCenterAction", val, "none");
    }

    function setTouchBottomAction(val) {
        return _setTouchAction("touchBottomAction", val, "launcher");
    }

    function setTouchSideEdgeAction(val) {
        return _setTouchAction("touchSideEdgeAction", val, "none");
    }

    function setTouchThreeFingerSwipe(val) {
        return _setTouchAction("touchThreeFingerSwipe", val, "workspace");
    }

    function setTouchThreeFingerVertical(val) {
        return _setTouchAction("touchThreeFingerVertical", val, "fullscreen_float");
    }

    function setTouchThreeFingerHoldDrag(val) {
        return _setTouchAction("touchThreeFingerHoldDrag", val, "move_tile");
    }

    function setTouchFourFingerSwipe(val) {
        return _setTouchAction("touchFourFingerSwipe", val, "move_workspace");
    }

    function setTouchFourFingerUp(val) {
        return _setTouchAction("touchFourFingerUp", val, "scratchpad");
    }

    function setTouchFourFingerDown(val) {
        return _setTouchAction("touchFourFingerDown", val, "close_window");
    }

    function setTouchTwoFingerPinch(val) {
        return _setTouchAction("touchTwoFingerPinch", val, "none");
    }

    function setStylusHardwareProfile(val) {
        const p = String(val || "thinkpad_aes_rubber").trim().toLowerCase();
        const next = (p === "standard") ? "standard" : "thinkpad_aes_rubber";
        if (Settings.stylusHardwareProfile === next) {
            return next;
        }
        Settings.stylusHardwareProfile = next;
        Settings.save();
        return next;
    }

    function setStylusHasTailEraser(val) {
        const next = !!val;
        if (Settings.stylusHasTailEraser === next) {
            return next;
        }
        Settings.stylusHasTailEraser = next;
        Settings.save();
        return next;
    }

    function setStylusLowerKeyCode(val) {
        const next = Math.max(0, Math.min(767, Math.round(Number(val) || 0)));
        if (Settings.stylusLowerKeyCode === next) {
            return next;
        }
        Settings.stylusLowerKeyCode = next;
        Settings.save();
        return next;
    }

    function setStylusUpperKeyCode(val) {
        const next = Math.max(0, Math.min(767, Math.round(Number(val) || 0)));
        if (Settings.stylusUpperKeyCode === next) {
            return next;
        }
        Settings.stylusUpperKeyCode = next;
        Settings.save();
        return next;
    }

    function setPenIslandAutoShow(val) {
        const next = !!val;
        if (Settings.penIslandAutoShow === next) {
            return next;
        }
        Settings.penIslandAutoShow = next;
        Settings.save();
        return next;
    }

    function _setStylusAction(propName, val, fallback) {
        const valid = ["radial_menu", "right_click", "middle_click", "undo", "redo", "screenshot_region", "toggle_osk", "open_launcher", "open_controlcenter", "passthrough"];
        const v = String(val || fallback).trim().toLowerCase();
        const next = (valid.indexOf(v) !== -1) ? v : fallback;
        if (Settings[propName] === next) {
            return next;
        }
        Settings[propName] = next;
        Settings.save();
        return next;
    }

    function setStylusLowerShort(val) {
        return _setStylusAction("stylusLowerShort", val, "right_click");
    }

    function setStylusLowerLong(val) {
        return _setStylusAction("stylusLowerLong", val, "passthrough");
    }

    function setStylusUpperShort(val) {
        return _setStylusAction("stylusUpperShort", val, "radial_menu");
    }

    function setStylusUpperLong(val) {
        return _setStylusAction("stylusUpperLong", val, "screenshot_region");
    }

    function setStylusLeftHanded(val) {
        const next = !!val;
        if (Settings.stylusLeftHanded === next) {
            return next;
        }
        Settings.stylusLeftHanded = next;
        Settings.save();
        return next;
    }

    function setStylusDisableTouchNearPen(val) {
        const next = !!val;
        if (Settings.stylusDisableTouchNearPen === next) {
            return next;
        }
        Settings.stylusDisableTouchNearPen = next;
        Settings.save();
        return next;
    }

    function setStylusMapToInternal(val) {
        const next = !!val;
        if (Settings.stylusMapToInternal === next) {
            return next;
        }
        Settings.stylusMapToInternal = next;
        Settings.save();
        return next;
    }

    function setStylusPassthroughApps(appsList) {
        const cleaned = [];
        const seen = ({});
        if (Array.isArray(appsList)) {
            for (let i = 0; i < appsList.length; ++i) {
                const s = String(appsList[i] || "").trim();
                const k = s.toLowerCase();
                if (s.length > 0 && !seen[k]) {
                    seen[k] = true;
                    cleaned.push(s);
                }
            }
        }
        Settings.stylusPassthroughApps = cleaned;
        Settings.save();
        return cleaned;
    }

    function setStylusDiagnosticActive(val) {
        const next = !!val;
        if (Settings.stylusDiagnosticActive === next) {
            return next;
        }
        Settings.stylusDiagnosticActive = next;
        Settings.save();
        return next;
    }

    function refreshFonts() {
        if (fontListProc.running) {
            return;
        }
        fontsLoading = true;
        fontsError = "";
        fontListProc.command = ["python3", fontManagerScriptPath, "list"];
        fontListProc.running = true;
    }

    function setFonts(nextUiFont, nextMonoFont) {
        const ui = (nextUiFont !== undefined && nextUiFont !== null) ? String(nextUiFont).trim() : Settings.uiFont;
        const mono = (nextMonoFont !== undefined && nextMonoFont !== null) ? String(nextMonoFont).trim() : Settings.monoFont;

        if (Settings.uiFont !== ui || Settings.monoFont !== mono) {
            Settings.uiFont = ui;
            Settings.monoFont = mono;
            Settings.save();
        }

        const payload = { uiFont: ui, monoFont: mono };
        if (fontApplyProc.running) {
            _queuedFontPayload = payload;
            return;
        }
        _runFontApply(payload);
    }

    function _runFontApply(payload) {
        fontsApplying = true;
        fontsError = "";
        fontApplyProc.command = ["python3", fontManagerScriptPath, "apply", JSON.stringify(payload)];
        fontApplyProc.running = true;
    }

    // =========================================================================
    // GLOBAL SHELL UI SCALE (QT_SCALE_FACTOR + 10-SECOND SAFETY CONFIRMATION)
    // =========================================================================
    function formatScaleEnvValue(scaleVal) {
        const snapped = Settings.snapUiScale(scaleVal, 1.0);
        const fixed = snapped.toFixed(2);
        return fixed.endsWith("0") ? fixed.slice(0, -1) : fixed;
    }

    function _launchReloadWithScale(scaleVal, reopenSettings) {
        const scaleStr = formatScaleEnvValue(scaleVal);
        const reopenFlag = reopenSettings ? "--reopen-settings" : "";
        Quickshell.execDetached([
            "sh", "-c",
            "L=\"$1\"; [ -x \"$L\" ] || L=\"$2\"; if [ -n \"$4\" ]; then exec \"$L\" --write-scale \"$3\" --reload \"$4\" --category appearance; else exec \"$L\" --write-scale \"$3\" --reload; fi",
            "_",
            launcherScriptPath,
            fallbackLauncherScriptPath,
            scaleStr,
            reopenFlag
        ]);
    }

    function applyUiScale(targetScale, reopenSettings) {
        if (scaleReloadInProgress) {
            return;
        }
        const nextScale = Settings.snapUiScale(targetScale, 1.0);
        const shouldReopen = (reopenSettings === undefined) ? true : !!reopenSettings;
        const baseConfirmed = scaleConfirmPending
            ? Settings.snapUiScale(Settings.lastConfirmedScale, 1.0)
            : activeUiScale;

        scaleReloadInProgress = true;
        scaleConfirmTimer.stop();

        Settings.uiScale = nextScale;
        Settings.lastConfirmedScale = baseConfirmed;

        if (Math.abs(nextScale - baseConfirmed) >= 0.005) {
            Settings.pendingScale = nextScale;
            Settings.pendingConfirmDeadlineMs = Date.now() + 12000;
        } else {
            Settings.pendingScale = 0.0;
            Settings.pendingConfirmDeadlineMs = 0;
            scaleConfirmPending = false;
            scaleConfirmSecondsLeft = 0;
            scaleConfirmProgress = 1.0;
        }
        Settings.save();

        _launchReloadWithScale(nextScale, shouldReopen);
    }

    function confirmPendingUiScale() {
        scaleConfirmTimer.stop();
        scaleConfirmPending = false;
        scaleConfirmSecondsLeft = 0;
        scaleConfirmProgress = 1.0;

        const confirmed = activeUiScale;
        Settings.uiScale = confirmed;
        Settings.lastConfirmedScale = confirmed;
        Settings.pendingScale = 0.0;
        Settings.pendingConfirmDeadlineMs = 0;
        Settings.save();

        const scaleStr = formatScaleEnvValue(confirmed);
        Quickshell.execDetached([
            "sh", "-c",
            "L=\"$1\"; [ -x \"$L\" ] || L=\"$2\"; [ -x \"$L\" ] && exec \"$L\" --write-scale \"$3\" --write-only",
            "_",
            launcherScriptPath,
            fallbackLauncherScriptPath,
            scaleStr
        ]);
    }

    function revertPendingUiScale(reopenSettings) {
        if (scaleReloadInProgress) {
            return;
        }
        scaleReloadInProgress = true;
        scaleConfirmTimer.stop();
        scaleConfirmPending = false;
        scaleConfirmSecondsLeft = 0;
        scaleConfirmProgress = 0.0;

        const shouldReopen = (reopenSettings === undefined) ? windowOpen : !!reopenSettings;
        const restoreScale = Settings.snapUiScale(Settings.lastConfirmedScale, 1.0);

        Settings.uiScale = restoreScale;
        Settings.pendingScale = 0.0;
        Settings.pendingConfirmDeadlineMs = 0;
        Settings.save();

        _launchReloadWithScale(restoreScale, shouldReopen);
    }

    function _reconcilePendingScale() {
        if (!Settings.hydrated || scaleReloadInProgress) {
            return;
        }
        const pScale = Settings.pendingScale;
        const deadline = Settings.pendingConfirmDeadlineMs;
        if (pScale <= 0 || deadline <= 0) {
            scaleConfirmPending = false;
            scaleConfirmSecondsLeft = 0;
            scaleConfirmProgress = 1.0;
            scaleConfirmTimer.stop();
            return;
        }

        // Guard against reload loops if launched manually without reticle-shell-launch
        if (Math.abs(activeUiScale - pScale) >= 0.015) {
            Settings.pendingScale = 0.0;
            Settings.pendingConfirmDeadlineMs = 0;
            Settings.save();
            scaleConfirmPending = false;
            scaleConfirmSecondsLeft = 0;
            scaleConfirmProgress = 1.0;
            scaleConfirmTimer.stop();
            return;
        }

        const remainingMs = deadline - Date.now();
        if (remainingMs <= 0) {
            revertPendingUiScale(windowOpen);
            return;
        }

        scaleConfirmPending = true;
        scaleConfirmSecondsLeft = Math.max(1, Math.min(10, Math.ceil(remainingMs / 1000.0)));
        scaleConfirmProgress = Math.max(0.0, Math.min(1.0, remainingMs / 10000.0));
        if (!scaleConfirmTimer.running) {
            scaleConfirmTimer.start();
        }
    }

    function refreshMonitorInfo() {
        if (monitorScaleProc.running) {
            return;
        }
        monitorInfoLoading = true;
        monitorScaleProc.command = ["hyprctl", "monitors", "-j"];
        monitorScaleProc.running = true;
    }

    // =========================================================================
    // LIVE SHELL FORMATTING HELPERS (CLOCK & WEATHER)
    // =========================================================================
    function formatTime(dateObj, forceSeconds) {
        const d = dateObj || new Date();
        const incSec = (forceSeconds === undefined || forceSeconds === null)
            ? showClockSeconds
            : !!forceSeconds;
        if (use24HourClock) {
            return Qt.formatDateTime(d, incSec ? "HH:mm:ss" : "HH:mm");
        }
        return Qt.formatDateTime(d, incSec ? "h:mm:ss AP" : "h:mm AP");
    }

    function formatDate(dateObj) {
        const d = dateObj || new Date();
        if (dateFormat === "mdy") {
            return Qt.formatDateTime(d, "MM/dd/yyyy");
        }
        if (dateFormat === "iso") {
            return Qt.formatDateTime(d, "yyyy-MM-dd");
        }
        return Qt.formatDateTime(d, "dd/MM/yyyy");
    }

    function formatHourLabel(rawHourStr) {
        const s = String(rawHourStr || "");
        if (s === "Now" || s.length < 5 || use24HourClock) {
            return s;
        }
        const h = parseInt(s.slice(0, 2), 10);
        if (!isFinite(h)) {
            return s;
        }
        const suffix = h >= 12 ? "PM" : "AM";
        const h12 = (h % 12 === 0) ? 12 : (h % 12);
        return h12 + " " + suffix;
    }

    function convertTemp(tempC) {
        const c = Number(tempC);
        if (!isFinite(c)) {
            return 0;
        }
        if (tempUnit === "F") {
            return Math.round((c * 9.0 / 5.0) + 32.0);
        }
        return Math.round(c);
    }

    function formatTemp(tempC, includeUnit) {
        const val = convertTemp(tempC);
        return includeUnit ? (val + "°" + tempUnit) : (val + "°");
    }

    function formatWind(kmh) {
        const v = Number(kmh);
        if (!isFinite(v)) {
            return "-- " + windUnit;
        }
        if (windUnit === "mph") {
            return Math.round(v * 0.621371) + " mph";
        }
        if (windUnit === "m/s") {
            return (v / 3.6).toFixed(1) + " m/s";
        }
        return Math.round(v) + " km/h";
    }

    // =========================================================================
    // WINDOW LIFECYCLE & NAVIGATION
    // =========================================================================
    function _normalizeCategory(categoryId) {
        const c = String(categoryId || "").trim().toLowerCase();
        if (c === "appearance" || c === "scale" || c === "display-scale" || c === "wallpaper" || c === "theme" || c === "fonts" || c === "screensaver") {
            return "appearance";
        }
        if (c === "displays" || c === "display" || c === "monitors" || c === "monitor" || c === "nightlight" || c === "night-light") {
            return "displays";
        }
        if (c === "accessibility" || c === "a11y" || c === "cursor" || c === "motion") {
            return "accessibility";
        }
        if (c === "input" || c === "trackpad" || c === "touchpad" || c === "mouse" || c === "pointer" || c === "keyboard") {
            return "input";
        }
        if (c === "tablet-stylus" || c === "tablet" || c === "stylus" || c === "pen" || c === "touch" || c === "gestures" || c === "osk" || c === "wacom" || c === "ipad" || c === "rotate" || c === "rotation" || c === "radial") {
            return "tablet-stylus";
        }
        if (c === "audio-defaults" || c === "audio" || c === "sound" || c === "default-apps" || c === "defaults") {
            return "audio-defaults";
        }
        if (c === "system" || c === "system-about" || c === "hardware" || c === "backup") {
            return "about";
        }
        if (c === "keybinds" || c === "hotkeys" || c === "keybindings" || c === "keymap") {
            return "keybinds";
        }
        if (c === "shortcuts" || c === "desktop" || c === "desktop-creator" || c === "apps") {
            return "app-shortcuts";
        }
        if (c === "power" || c === "battery" || c === "sleep" || c === "idle" || c === "energy" || c === "power-management") {
            return "power";
        }
        if (c === "about" || c === "wifi" || c === "bluetooth" || c === "islands" || c === "appearance" || c === "displays" || c === "accessibility" || c === "input" || c === "tablet-stylus" || c === "audio-defaults" || c === "power" || c === "app-shortcuts" || c === "keybinds" || c === "language-region") {
            return c;
        }
        return "";
    }

    function openSettings(categoryId) {
        if (ShellState.screenLocked) {
            return false;
        }
        const norm = _normalizeCategory(categoryId);
        if (norm.length > 0) {
            activeCategoryId = norm;
        }

        const hadOverlay = ShellState.controlCenterOpen
            || ShellState.launcherOpen
            || ShellState.wallpaperCarouselOpen
            || ShellState.powerOverlayOpen
            || ShellState.brightnessOverlayOpen;

        if (hadOverlay) {
            ShellState.closeAllOverlays();
        }

        if (windowOpen) {
            focusWindowTimer.restart();
            _onCategoryActivated(activeCategoryId);
            return true;
        }

        if (hadOverlay) {
            // Wait briefly for Control Center's HyprlandFocusGrab to fully release
            _pendingOpenCategory = activeCategoryId;
            openDelayTimer.restart();
        } else {
            _openNow();
        }
        return true;
    }

    function openCategory(categoryId) {
        return openSettings(categoryId);
    }

    function _openNow() {
        windowOpen = true;
        focusWindowTimer.restart();
        refreshSystemAbout();
        _onCategoryActivated(activeCategoryId);
    }

    function closeSettings() {
        openDelayTimer.stop();
        focusWindowTimer.stop();
        highlightClearTimer.stop();
        highlightedSettingKey = "";
        if (windowOpen) {
            windowOpen = false;
        }
        NetworkService.stopWifiScan();
    }

    function toggleSettings() {
        if (windowOpen) {
            closeSettings();
            return false;
        }
        return openSettings("");
    }

    function selectCategory(categoryId) {
        const norm = _normalizeCategory(categoryId);
        if (norm.length === 0) {
            return;
        }
        activeCategoryId = norm;
        _onCategoryActivated(norm);
    }

    function jumpToSetting(categoryId, settingKey) {
        const norm = _normalizeCategory(categoryId);
        if (norm.length > 0) {
            activeCategoryId = norm;
            _onCategoryActivated(norm);
        }
        highlightedSettingKey = "";
        const key = String(settingKey || "").trim();
        if (key.length > 0) {
            Qt.callLater(() => {
                svc.highlightedSettingKey = key;
                highlightClearTimer.restart();
            });
        }
    }

    function _onCategoryActivated(catId) {
        if (catId === "wifi") {
            NetworkService.refreshWifiStats();
            NetworkService.startWifiScan();
            refreshWifiDetails();
        } else {
            NetworkService.stopWifiScan();
        }

        if (catId === "about") {
            refreshSystemAbout();
        } else if (catId === "bluetooth") {
            openBlueman();
        } else if (catId === "appearance") {
            refreshMonitorInfo();
            WallpaperService.ensureCatalogReady();
            ScreensaverService.scanScreensavers();
            if (availableSansFonts.length === 0 && availableMonoFonts.length === 0) {
                refreshFonts();
            }
        } else if (catId === "power") {
            PowerService.refreshPowerManagerStatus();
            ScreensaverService.scanScreensavers();
        } else if (catId === "default-apps" || catId === "audio-defaults") {
            refreshDefaultApps();
        } else if (catId === "app-shortcuts") {
            DesktopShortcutsService.refresh();
        } else if (catId === "language-region") {
            refreshTimezone();
            KeyboardLayoutService.refresh();
        }
    }

    function focusSettingsWindow() {
        Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "title:^Reticle Settings$"]);
    }

    function openBlueman() {
        // Focus existing blueman-manager if running; otherwise spawn detached without blocking Quickshell
        Quickshell.execDetached([
            "sh", "-c",
            "if pgrep -x blueman-manager >/dev/null 2>&1; then hyprctl dispatch focuswindow 'class:blueman-manager' >/dev/null 2>&1 || true; else command -v blueman-manager >/dev/null 2>&1 && setsid -f blueman-manager </dev/null >/dev/null 2>&1; fi"
        ]);
    }

    function copyToClipboard(text) {
        const payload = String(text || "");
        if (payload.length === 0) {
            return;
        }
        // Redirect all streams so wl-copy background selection holder never hangs Quickshell
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy >/dev/null 2>&1",
            "_",
            payload
        ]);
    }

    // =========================================================================
    // BACKEND TRIGGERS
    // =========================================================================
    function refreshSystemAbout() {
        if (aboutProc.running) {
            return;
        }
        aboutLoading = true;
        aboutError = "";
        aboutProc.command = ["python3", aboutScriptPath];
        aboutProc.running = true;
    }

    function refreshWifiDetails() {
        if (wifiDetailsProc.running) {
            return;
        }
        wifiDetailsLoading = true;
        wifiDetailsProc.command = ["python3", wifiScriptPath, "all"];
        wifiDetailsProc.running = true;
    }

    function forgetSavedWifi(uuid) {
        const u = String(uuid || "").trim();
        if (u.length === 0 || wifiActionProc.running) {
            return;
        }
        wifiActionBusy = true;
        wifiActionError = "";
        wifiActionStatus = "";
        wifiActionProc.command = ["python3", wifiScriptPath, "forget", u];
        wifiActionProc.running = true;
    }

    function setSavedWifiAutoconnect(uuid, enabled) {
        const u = String(uuid || "").trim();
        if (u.length === 0 || wifiActionProc.running) {
            return;
        }
        wifiActionBusy = true;
        wifiActionError = "";
        wifiActionStatus = "";
        wifiActionProc.command = ["python3", wifiScriptPath, "autoconnect", u, enabled ? "yes" : "no"];
        wifiActionProc.running = true;
    }

    function connectHiddenWifi(ssid, password) {
        const s = String(ssid || "").trim();
        if (s.length === 0 || wifiActionProc.running) {
            return;
        }
        wifiActionBusy = true;
        wifiActionError = "";
        wifiActionStatus = "Connecting to " + s + "...";
        wifiActionProc.command = ["python3", wifiScriptPath, "connect-hidden", s, String(password || "")];
        wifiActionProc.running = true;
    }

    function refreshDefaultApps() {
        if (defaultAppsListProc.running) {
            return;
        }
        defaultAppsLoading = true;
        defaultAppsError = "";
        defaultAppsListProc.command = ["python3", defaultAppsScriptPath, "list"];
        defaultAppsListProc.running = true;
    }

    function setDefaultApp(category, desktopId) {
        const c = String(category || "").trim();
        const id = String(desktopId || "").trim();
        if (c.length === 0 || id.length === 0) {
            return;
        }
        // Optimistically update in-memory map for crisp instant feedback
        const bucket = defaultAppCategories[c] || [];
        for (let i = 0; i < bucket.length; ++i) {
            if (bucket[i].id === id) {
                const nextResolved = Object.assign({}, resolvedDefaultApps);
                nextResolved[c] = {
                    id: bucket[i].id,
                    name: bucket[i].name,
                    exec: bucket[i].exec
                };
                resolvedDefaultApps = nextResolved;
                break;
            }
        }
        defaultAppsSetProc.running = false;
        defaultAppsSetProc.command = ["python3", defaultAppsScriptPath, "set", c, id];
        defaultAppsSetProc.running = true;
    }

    function refreshTimezone() {
        if (timezoneProc.running) {
            return;
        }
        timezoneLoading = true;
        timezoneProc.command = ["timedatectl", "show", "-p", "Timezone", "-p", "NTPSynchronized"];
        timezoneProc.running = true;
    }

    // =========================================================================
    // HOOKS & TIMERS
    // =========================================================================
    Component.onCompleted: {
        if (Settings.hydrated) {
            _reconcilePendingScale();
        }
    }

    Connections {
        target: Settings

        function onHydratedChanged() {
            if (Settings.hydrated) {
                svc._reconcilePendingScale();
            }
        }
    }

    Timer {
        id: scaleConfirmTimer
        interval: 200
        repeat: true
        onTriggered: {
            if (!svc.scaleConfirmPending || svc.scaleReloadInProgress) {
                stop();
                return;
            }
            const remainingMs = Settings.pendingConfirmDeadlineMs - Date.now();
            if (remainingMs <= 0) {
                stop();
                svc.revertPendingUiScale(svc.windowOpen);
                return;
            }
            svc.scaleConfirmSecondsLeft = Math.max(1, Math.min(10, Math.ceil(remainingMs / 1000.0)));
            svc.scaleConfirmProgress = Math.max(0.0, Math.min(1.0, remainingMs / 10000.0));
        }
    }

    Connections {
        target: ShellState

        function onSettingsOpenRequested(categoryId) {
            svc.openSettings(categoryId);
        }

        function onScreenLockedChanged() {
            if (ShellState.screenLocked && svc.windowOpen) {
                svc.closeSettings();
            }
        }
    }

    Connections {
        target: NetworkService

        function onWifiConnectedChanged() {
            if (svc.windowOpen && svc.activeCategoryId === "wifi") {
                wifiRefreshDebounce.restart();
            }
        }

        function onWifiSsidChanged() {
            if (svc.windowOpen && svc.activeCategoryId === "wifi") {
                wifiRefreshDebounce.restart();
            }
        }
    }

    Timer {
        id: openDelayTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!ShellState.screenLocked) {
                svc._openNow();
            }
        }
    }

    Timer {
        id: focusWindowTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (svc.windowOpen) {
                svc.focusSettingsWindow();
            }
        }
    }

    Timer {
        id: highlightClearTimer
        interval: 2200
        repeat: false
        onTriggered: svc.highlightedSettingKey = ""
    }

    Timer {
        id: wifiRefreshDebounce
        interval: 600
        repeat: false
        onTriggered: svc.refreshWifiDetails()
    }

    // Fast zero-process hostname read at startup so sidebar immediately reads "About <Host>"
    FileView {
        id: hostnameFile
        path: "/etc/hostname"
        blockLoading: false
        watchChanges: false
        onLoaded: {
            const raw = String(hostnameFile.text() || "").trim();
            if (raw.length > 0) {
                svc.hostname = raw.split(/\s+/)[0];
            }
        }
    }

    // =========================================================================
    // PROCESSES (ALL CLEANED UP IN Component.onDestruction)
    // =========================================================================
    Process {
        id: aboutProc

        stdout: StdioCollector {
            id: aboutStdout
            onStreamFinished: {
                const raw = String(aboutStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    svc.systemAbout = parsed;
                    if (parsed.hostname && String(parsed.hostname).trim().length > 0) {
                        svc.hostname = String(parsed.hostname).trim();
                    }
                    svc.aboutError = "";
                } catch (e) {
                    svc.aboutError = "Failed to parse system telemetry";
                    console.warn("[Reticle:SettingsService] about parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.aboutLoading = false;
            if (exitCode !== 0 && !svc.systemAbout) {
                svc.aboutError = "Unable to read system telemetry";
            }
        }
    }

    Process {
        id: wifiDetailsProc

        stdout: StdioCollector {
            id: wifiDetailsStdout
            onStreamFinished: {
                const raw = String(wifiDetailsStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed.status) {
                        svc.wifiStatus = parsed.status;
                    }
                    if (Array.isArray(parsed.saved)) {
                        svc.savedWifiNetworks = parsed.saved;
                    }
                } catch (e) {
                    console.warn("[Reticle:SettingsService] wifi details parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.wifiDetailsLoading = false;
        }
    }

    Process {
        id: wifiActionProc

        stdout: StdioCollector {
            id: wifiActionStdout
            onStreamFinished: {
                const raw = String(wifiActionStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed.ok) {
                        svc.wifiActionError = "";
                        svc.wifiActionStatus = parsed.message ? String(parsed.message) : "";
                    } else {
                        svc.wifiActionStatus = "";
                        svc.wifiActionError = String(parsed.error || "Network action failed");
                    }
                } catch (e) {
                    svc.wifiActionError = "Unexpected response from nmcli";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.wifiActionBusy = false;
            wifiRefreshDebounce.restart();
            NetworkService.refreshWifiStats();
        }
    }

    Process {
        id: defaultAppsListProc

        stdout: StdioCollector {
            id: defaultAppsStdout
            onStreamFinished: {
                const raw = String(defaultAppsStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed.categories) {
                        svc.defaultAppCategories = parsed.categories;
                    }
                    if (parsed.defaults) {
                        svc.resolvedDefaultApps = parsed.defaults;
                    }
                    svc.defaultAppsError = "";
                } catch (e) {
                    svc.defaultAppsError = "Failed to scan installed applications";
                    console.warn("[Reticle:SettingsService] default apps parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.defaultAppsLoading = false;
        }
    }

    Process {
        id: defaultAppsSetProc

        stdout: StdioCollector {
            id: defaultAppsSetStdout
            onStreamFinished: {
                const raw = String(defaultAppsSetStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed.ok && parsed.category && parsed.entry) {
                        const nextResolved = Object.assign({}, svc.resolvedDefaultApps);
                        nextResolved[parsed.category] = parsed.entry;
                        svc.resolvedDefaultApps = nextResolved;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: timezoneProc

        stdout: StdioCollector {
            id: timezoneStdout
            onStreamFinished: {
                const lines = String(timezoneStdout.text || "").split("\n");
                for (let i = 0; i < lines.length; ++i) {
                    const line = lines[i].trim();
                    if (line.indexOf("Timezone=") === 0) {
                        svc.timezone = line.slice(9).trim();
                    } else if (line.indexOf("NTPSynchronized=") === 0) {
                        svc.ntpSynchronized = line.slice(16).trim().toLowerCase() === "yes";
                    }
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.timezoneLoading = false;
        }
    }

    Process {
        id: monitorScaleProc

        stdout: StdioCollector {
            id: monitorScaleStdout
            onStreamFinished: {
                const raw = String(monitorScaleStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const list = JSON.parse(raw);
                    if (Array.isArray(list) && list.length > 0) {
                        let chosen = null;
                        for (let i = 0; i < list.length; ++i) {
                            if (list[i] && list[i].focused && !list[i].disabled) {
                                chosen = list[i];
                                break;
                            }
                        }
                        if (!chosen) {
                            for (let i = 0; i < list.length; ++i) {
                                if (list[i] && !list[i].disabled) {
                                    chosen = list[i];
                                    break;
                                }
                            }
                        }
                        if (chosen) {
                            const sc = Number(chosen.scale);
                            svc.monitorScale = (!isNaN(sc) && isFinite(sc) && sc > 0) ? sc : 1.0;
                            svc.monitorName = String(chosen.name || "");
                            if (chosen.width && chosen.height) {
                                svc.monitorResolution = String(chosen.width) + "×" + String(chosen.height);
                            }
                            svc.monitorInfoLoaded = true;
                        }
                    }
                } catch (e) {
                    console.warn("[Reticle:SettingsService] hyprctl monitors parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.monitorInfoLoading = false;
        }
    }

    Process {
        id: fontListProc

        stdout: StdioCollector {
            id: fontListStdout
            onStreamFinished: {
                const raw = String(fontListStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (Array.isArray(parsed.sans)) {
                        svc.availableSansFonts = parsed.sans;
                    }
                    if (Array.isArray(parsed.monospace)) {
                        svc.availableMonoFonts = parsed.monospace;
                    }
                    svc.fontsError = "";
                } catch (e) {
                    svc.fontsError = "Failed to enumerate system fonts";
                    console.warn("[Reticle:SettingsService] font list parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.fontsLoading = false;
            if (exitCode !== 0 && svc.fontsError.length === 0) {
                svc.fontsError = "Unable to query fontconfig";
            }
        }
    }

    Process {
        id: fontApplyProc

        stdout: StdioCollector {
            id: fontApplyStdout
            onStreamFinished: {
                const raw = String(fontApplyStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === false && parsed.error) {
                        svc.fontsError = String(parsed.error);
                    } else {
                        svc.fontsError = "";
                    }
                } catch (e) {}
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.fontsApplying = false;
            if (svc._queuedFontPayload) {
                const nextPayload = svc._queuedFontPayload;
                svc._queuedFontPayload = null;
                svc._runFontApply(nextPayload);
            }
        }
    }

    Component.onDestruction: {
        openDelayTimer.stop();
        focusWindowTimer.stop();
        highlightClearTimer.stop();
        wifiRefreshDebounce.stop();
        scaleConfirmTimer.stop();
        aboutProc.running = false;
        wifiDetailsProc.running = false;
        wifiActionProc.running = false;
        defaultAppsListProc.running = false;
        defaultAppsSetProc.running = false;
        timezoneProc.running = false;
        monitorScaleProc.running = false;
        fontListProc.running = false;
        fontApplyProc.running = false;
    }
}
