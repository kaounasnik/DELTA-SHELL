pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: settings

    readonly property string homeDir: Quickshell.env("HOME") || ""
    readonly property string configBaseDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        return (xdg && xdg.length > 0) ? xdg : (homeDir + "/.config");
    }
    readonly property string configDir: configBaseDir + "/reticle"
    readonly property string configFilePath: configDir + "/settings.json"

    // Reactive live-editable schema properties (with safe built-in defaults)
    property string fontFamily: "JetBrainsMono Nerd Font"
    property string systemAccent: "#F5F5F7"
    property real shadeOpacity: 0.72
    property int pillRadius: 26
    property int windowRadius: 12
    property int windowBorderWidth: 2
    property real animSpeed: 1.0
    property string wallpaperDir: "~/Pictures/Wallpapers"
    property var accentOverrides: ({})
    property string selectedGridApp: ""

    // Phase 5: Reticle Settings App persistent schema
    property real windowOpacity: 0.86
    property real uiScale: 1.0
    property real lastConfirmedScale: 1.0
    property real pendingScale: 0.0
    property double pendingConfirmDeadlineMs: 0
    property bool use24HourClock: true
    property bool showClockSeconds: false
    property string dateFormat: "dmy"
    property string unitSystem: "metric"
    property string tempUnit: "C"
    property string windUnit: "km/h"
    property var defaultApps: ({})
    property string activeHomeProfileId: "default"
    property bool autoHideBar: false

    // Phase 6: Reticle Shell Center persistent schema
    property bool launchWelcomeOnStartup: true
    property string githubUrl: "https://github.com/kaounasnik/reticle-shell"
    property string instagramUrl: "https://instagram.com/"
    property string contactEmail: ""

    // Phase 7: Wallpaper Engine, Dynamic Theme Engine, Fonts & Screensaver persistent schema
    property string wallpaperPath: ""
    property string wallpaperMode: "image"
    property string wallpaperTransition: "none"
    property bool dynamicThemeEnabled: true
    property string themeMode: "dark"
    property string manualAccent: "#0A84FF"
    property string uiFont: ""
    property string monoFont: ""
    property string screensaverStyle: "radar"

    // Interactive TouchGrid live wallpaper & Accessibility persistent schema
    property bool reduceMotion: false
    property string touchGridStyleId: "standard"
    property int touchGridSpacing: 26
    property real touchGridDotSize: 4.0
    property int touchGridRadius: 130
    property real touchGridBaseOpacity: 0.18
    property bool touchGridRipplesEnabled: true
    property bool touchGridHoverReactive: true

    // Phase 10 Batch 1: 2-in-1 Tablet Mode, Auto-Rotate, Home Pill & OSK persistent schema
    property bool tabletModeManual: false
    property bool rotationLocked: false
    property string autoRotatePolicy: "tablet_only"
    property bool invertRotation: false
    property string tabletWindowMode: "keep"
    property string homePillMode: "tablet_only"
    property string oskLayout: "en"
    property real oskPosX: -1.0
    property real oskPosY: -1.0

    // Phase 10 Batch 2 & Patch Pass: iPad Touch Gestures, Auto-OSK & ThinkPad Stylus persistent schema
    property bool autoOskEnabled: true
    property bool touchGesturesEnabled: true
    property string touchGestureSensitivity: "balanced"
    property string touchTopRightAction: "controlcenter"
    property string touchTopLeftAction: "notifications"
    property string touchTopCenterAction: "none"
    property string touchBottomAction: "launcher"
    property string touchSideEdgeAction: "none"
    property string touchThreeFingerSwipe: "workspace"
    property string touchThreeFingerVertical: "fullscreen_float"
    property string touchThreeFingerHoldDrag: "move_tile"
    property string touchFourFingerSwipe: "move_workspace"
    property string touchFourFingerUp: "scratchpad"
    property string touchFourFingerDown: "close_window"
    property string touchTwoFingerPinch: "none"
    property string stylusHardwareProfile: "thinkpad_aes_rubber"
    property bool stylusHasTailEraser: false
    property int stylusLowerKeyCode: 0
    property int stylusUpperKeyCode: 0
    property bool penIslandAutoShow: false
    property string stylusLowerShort: "right_click"
    property string stylusLowerLong: "passthrough"
    property string stylusUpperShort: "radial_menu"
    property string stylusUpperLong: "screenshot_region"
    property bool stylusLeftHanded: false
    property bool stylusDisableTouchNearPen: true
    property bool stylusMapToInternal: true
    property var stylusPassthroughApps: ["krita", "org.xournalpp.xournalpp", "com.github.flxzt.rnote", "blender", "gimp"]
    property bool stylusDiagnosticActive: false

    // Phase 9: Power Management, Hypridle Timers, Screensaver Grace & Battery Charge Thresholds
    property var power: defaultPowerConfig()

    // Mainstream Settings Overhaul: Input, Displays & Accessibility persistent schema
    property var input: defaultInputConfig()
    property var displays: defaultDisplaysConfig()
    property var accessibility: defaultAccessibilityConfig()

    function defaultInputConfig() {
        return {
            naturalScroll: true,
            tapToClick: true,
            disableWhileTyping: true,
            touchpadSensitivity: 0.0,
            touchpadScrollFactor: 1.0,
            swipe3FingerWorkspace: true,
            mouseSensitivity: 0.0,
            accelProfile: "flat",
            leftHanded: false,
            middleClickPaste: false,
            kbLayout: "us,gr",
            kbSwitchShortcut: "grp:alt_shift_toggle",
            capsLockBehavior: "default",
            repeatRate: 25,
            repeatDelay: 600,
            numlockByDefault: false
        };
    }

    function normalizeInputConfig(raw) {
        const out = defaultInputConfig();
        if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
            return out;
        }
        if (typeof raw.naturalScroll === "boolean") out.naturalScroll = raw.naturalScroll;
        if (typeof raw.tapToClick === "boolean") out.tapToClick = raw.tapToClick;
        if (typeof raw.disableWhileTyping === "boolean") out.disableWhileTyping = raw.disableWhileTyping;
        if (typeof raw.swipe3FingerWorkspace === "boolean") out.swipe3FingerWorkspace = raw.swipe3FingerWorkspace;
        if (typeof raw.leftHanded === "boolean") out.leftHanded = raw.leftHanded;
        if (typeof raw.middleClickPaste === "boolean") out.middleClickPaste = raw.middleClickPaste;
        if (typeof raw.numlockByDefault === "boolean") out.numlockByDefault = raw.numlockByDefault;
        out.touchpadSensitivity = Math.round(clampNumber(raw.touchpadSensitivity, -1.0, 1.0, out.touchpadSensitivity) * 100) / 100;
        out.touchpadScrollFactor = Math.round(clampNumber(raw.touchpadScrollFactor, 0.3, 2.0, out.touchpadScrollFactor) * 100) / 100;
        out.mouseSensitivity = Math.round(clampNumber(raw.mouseSensitivity, -1.0, 1.0, out.mouseSensitivity) * 100) / 100;
        const ap = String(raw.accelProfile || out.accelProfile).trim().toLowerCase();
        out.accelProfile = (ap === "adaptive" || ap === "flat") ? ap : "flat";
        const kl = String(raw.kbLayout || out.kbLayout).trim();
        if (kl.length > 0) out.kbLayout = kl;
        const ks = String(raw.kbSwitchShortcut !== undefined ? raw.kbSwitchShortcut : out.kbSwitchShortcut).trim();
        out.kbSwitchShortcut = (ks === "grp:win_space_toggle") ? "grp:alt_shift_toggle" : ks;
        const cb = String(raw.capsLockBehavior || out.capsLockBehavior).trim().toLowerCase();
        out.capsLockBehavior = (cb === "default" || cb === "escape" || cb === "ctrl" || cb === "swap_esc") ? cb : "default";
        out.repeatRate = Math.round(clampNumber(raw.repeatRate, 15, 60, out.repeatRate));
        out.repeatDelay = Math.round(clampNumber(raw.repeatDelay, 150, 600, out.repeatDelay));
        return out;
    }

    function defaultDisplaysConfig() {
        return {
            monitors: ({}),
            vrrMode: 0,
            nightLightEnabled: false,
            nightLightKelvin: 4200
        };
    }

    function normalizeDisplaysConfig(raw) {
        const out = defaultDisplaysConfig();
        if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
            return out;
        }
        if (raw.monitors && typeof raw.monitors === "object" && !Array.isArray(raw.monitors)) {
            out.monitors = Object.assign({}, raw.monitors);
        }
        out.vrrMode = Math.round(clampNumber(raw.vrrMode, 0, 2, out.vrrMode));
        if (typeof raw.nightLightEnabled === "boolean") out.nightLightEnabled = raw.nightLightEnabled;
        out.nightLightKelvin = Math.round(clampNumber(raw.nightLightKelvin, 2500, 6000, out.nightLightKelvin));
        return out;
    }

    function defaultAccessibilityConfig() {
        return {
            textScale: 1.0,
            cursorSize: 24,
            cursorTheme: "",
            highContrastBorders: false,
            focusRing: false
        };
    }

    function normalizeAccessibilityConfig(raw) {
        const out = defaultAccessibilityConfig();
        if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
            return out;
        }
        out.textScale = Math.round(clampNumber(raw.textScale, 0.85, 1.35, out.textScale) * 100) / 100;
        out.cursorSize = Math.round(clampNumber(raw.cursorSize, 18, 48, out.cursorSize));
        if (typeof raw.cursorTheme === "string") out.cursorTheme = raw.cursorTheme.trim();
        if (typeof raw.highContrastBorders === "boolean") out.highContrastBorders = raw.highContrastBorders;
        if (typeof raw.focusRing === "boolean") out.focusRing = raw.focusRing;
        return out;
    }

    function defaultPowerConfig() {
        return {
            powerManagementEnabled: true,
            ac: {
                dimSeconds: 300,
                screensaverSeconds: 600,
                lockSeconds: 660,
                suspendSeconds: 0
            },
            battery: {
                dimSeconds: 180,
                screensaverSeconds: 300,
                lockSeconds: 360,
                suspendSeconds: 900
            },
            screensaverGraceEnabled: true,
            screensaverGraceSeconds: 20,
            lockBeforeSuspend: true,
            inhibitOnAC: false,
            inhibitFullscreen: true,
            inhibitAudio: true,
            chargeLimitEnabled: true,
            chargeStartThreshold: 75,
            chargeEndThreshold: 80,
            topUpOnceActive: false,
            topUpSavedStart: 75,
            topUpSavedEnd: 80
        };
    }

    function normalizePowerConfig(raw) {
        const def = defaultPowerConfig();
        if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
            return def;
        }
        const out = defaultPowerConfig();

        if (typeof raw.powerManagementEnabled === "boolean") out.powerManagementEnabled = raw.powerManagementEnabled;
        if (typeof raw.screensaverGraceEnabled === "boolean") out.screensaverGraceEnabled = raw.screensaverGraceEnabled;
        if (typeof raw.lockBeforeSuspend === "boolean") out.lockBeforeSuspend = raw.lockBeforeSuspend;
        if (typeof raw.inhibitOnAC === "boolean") out.inhibitOnAC = raw.inhibitOnAC;
        if (typeof raw.inhibitFullscreen === "boolean") out.inhibitFullscreen = raw.inhibitFullscreen;
        if (typeof raw.inhibitAudio === "boolean") out.inhibitAudio = raw.inhibitAudio;
        if (typeof raw.chargeLimitEnabled === "boolean") out.chargeLimitEnabled = raw.chargeLimitEnabled;
        if (typeof raw.topUpOnceActive === "boolean") out.topUpOnceActive = raw.topUpOnceActive;

        out.screensaverGraceSeconds = Math.round(clampNumber(raw.screensaverGraceSeconds, 5, 300, def.screensaverGraceSeconds));

        let endVal = Math.round(clampNumber(raw.chargeEndThreshold, 50, 100, def.chargeEndThreshold));
        let startVal = Math.round(clampNumber(raw.chargeStartThreshold, 40, 95, def.chargeStartThreshold));
        if (startVal >= endVal) {
            startVal = Math.max(40, endVal - 5);
        }
        out.chargeStartThreshold = startVal;
        out.chargeEndThreshold = endVal;

        let savedEnd = Math.round(clampNumber(raw.topUpSavedEnd, 50, 100, endVal));
        let savedStart = Math.round(clampNumber(raw.topUpSavedStart, 0, 95, startVal));
        if (savedStart >= savedEnd) {
            savedStart = Math.max(0, savedEnd - 5);
        }
        out.topUpSavedStart = savedStart;
        out.topUpSavedEnd = savedEnd;

        const buckets = ["ac", "battery"];
        const timerKeys = ["dimSeconds", "screensaverSeconds", "lockSeconds", "suspendSeconds"];
        for (let b = 0; b < buckets.length; ++b) {
            const bk = buckets[b];
            const srcBucket = (raw[bk] && typeof raw[bk] === "object" && !Array.isArray(raw[bk])) ? raw[bk] : null;
            if (srcBucket) {
                for (let t = 0; t < timerKeys.length; ++t) {
                    const tk = timerKeys[t];
                    if (srcBucket[tk] !== undefined && srcBucket[tk] !== null) {
                        out[bk][tk] = Math.round(clampNumber(srcBucket[tk], 0, 86400, def[bk][tk]));
                    }
                }
            }
        }
        return out;
    }

    // Resolved absolute path expanding ~ or $HOME cleanly
    readonly property string resolvedWallpaperDir: resolvePath(wallpaperDir)

    property bool hydrated: false
    property bool dirEnsured: false
    property bool ignoreFileEvents: false

    readonly property var opacityCycleSteps: [0.55, 0.72, 0.90]

    function resolvePath(rawPath) {
        if (!rawPath || typeof rawPath !== "string") {
            return homeDir + "/Pictures/Wallpapers";
        }
        const trimmed = rawPath.trim();
        if (trimmed.length === 0) {
            return homeDir + "/Pictures/Wallpapers";
        }
        if (trimmed === "~") {
            return homeDir;
        }
        if (trimmed.indexOf("~/") === 0) {
            return homeDir + trimmed.slice(1);
        }
        if (trimmed.indexOf("$HOME") === 0) {
            return homeDir + trimmed.slice(5);
        }
        return trimmed;
    }

    function clampNumber(value, minVal, maxVal, fallback) {
        const n = Number(value);
        if (isNaN(n)) {
            return fallback;
        }
        return Math.max(minVal, Math.min(maxVal, n));
    }

    function snapUiScale(value, fallback) {
        const n = Number(value);
        if (isNaN(n) || !isFinite(n)) {
            return (fallback !== undefined) ? fallback : 1.0;
        }
        const clamped = Math.max(0.85, Math.min(1.60, n));
        const snapped = Math.round(clamped * 20.0) / 20.0;
        return Number(snapped.toFixed(2));
    }

    function applyFromAdapter() {
        const ff = (typeof settingsAdapter.fontFamily === "string" && settingsAdapter.fontFamily.trim().length > 0)
            ? settingsAdapter.fontFamily.trim()
            : "JetBrainsMono Nerd Font";
        const sa = (typeof settingsAdapter.systemAccent === "string" && settingsAdapter.systemAccent.trim().length > 0)
            ? settingsAdapter.systemAccent.trim()
            : "#F5F5F7";

        settings.fontFamily = ff;
        settings.systemAccent = sa;
        settings.shadeOpacity = clampNumber(settingsAdapter.shadeOpacity, 0.15, 1.0, 0.72);
        settings.pillRadius = Math.round(clampNumber(settingsAdapter.pillRadius, 8, 40, 26));
        settings.windowRadius = Math.round(clampNumber(settingsAdapter.windowRadius, 0, 32, 12));
        settings.windowBorderWidth = Math.round(clampNumber(settingsAdapter.windowBorderWidth, 0, 8, 2));
        settings.animSpeed = clampNumber(settingsAdapter.animSpeed, 0.1, 4.0, 1.0);
        settings.wallpaperDir = (typeof settingsAdapter.wallpaperDir === "string" && settingsAdapter.wallpaperDir.trim().length > 0)
            ? settingsAdapter.wallpaperDir.trim()
            : "~/Pictures/Wallpapers";

        const rawOverrides = settingsAdapter.accentOverrides;
        if (rawOverrides && typeof rawOverrides === "object" && !Array.isArray(rawOverrides)) {
            settings.accentOverrides = Object.assign({}, rawOverrides);
        } else {
            settings.accentOverrides = ({});
        }

        settings.selectedGridApp = (typeof settingsAdapter.selectedGridApp === "string")
            ? settingsAdapter.selectedGridApp.trim()
            : "";

        // Phase 5 schema hydration
        settings.windowOpacity = clampNumber(settingsAdapter.windowOpacity, 0.55, 1.0, 0.86);
        settings.uiScale = snapUiScale(settingsAdapter.uiScale, 1.0);
        settings.lastConfirmedScale = snapUiScale(settingsAdapter.lastConfirmedScale, settings.uiScale);
        const rawPending = Number(settingsAdapter.pendingScale);
        settings.pendingScale = (!isNaN(rawPending) && isFinite(rawPending) && rawPending >= 0.85 && rawPending <= 1.60)
            ? snapUiScale(rawPending, 0.0)
            : 0.0;
        const rawDeadline = Number(settingsAdapter.pendingConfirmDeadlineMs);
        settings.pendingConfirmDeadlineMs = (!isNaN(rawDeadline) && isFinite(rawDeadline) && rawDeadline > 0)
            ? rawDeadline
            : 0;
        settings.use24HourClock = settingsAdapter.use24HourClock !== false;
        settings.showClockSeconds = settingsAdapter.showClockSeconds === true;

        const rawDateFmt = String(settingsAdapter.dateFormat || "dmy").trim();
        settings.dateFormat = (rawDateFmt === "dmy" || rawDateFmt === "mdy" || rawDateFmt === "iso")
            ? rawDateFmt
            : "dmy";

        const rawUnitSys = String(settingsAdapter.unitSystem || "metric").trim();
        settings.unitSystem = (rawUnitSys === "metric" || rawUnitSys === "imperial")
            ? rawUnitSys
            : "metric";

        const rawTemp = String(settingsAdapter.tempUnit || "C").trim().toUpperCase();
        settings.tempUnit = (rawTemp === "C" || rawTemp === "F") ? rawTemp : "C";

        const rawWind = String(settingsAdapter.windUnit || "km/h").trim();
        settings.windUnit = (rawWind === "km/h" || rawWind === "m/s" || rawWind === "mph")
            ? rawWind
            : "km/h";

        const rawApps = settingsAdapter.defaultApps;
        if (rawApps && typeof rawApps === "object" && !Array.isArray(rawApps)) {
            settings.defaultApps = Object.assign({}, rawApps);
        } else {
            settings.defaultApps = ({});
        }

        const rawProfile = String(settingsAdapter.activeHomeProfileId || "default").trim();
        settings.activeHomeProfileId = rawProfile.length > 0 ? rawProfile : "default";
        settings.autoHideBar = settingsAdapter.autoHideBar === true;

        // Phase 6 schema hydration (missing launchWelcomeOnStartup defaults to true on fresh installs)
        settings.launchWelcomeOnStartup = settingsAdapter.launchWelcomeOnStartup !== false;
        const rawGithub = (typeof settingsAdapter.githubUrl === "string") ? settingsAdapter.githubUrl.trim() : "";
        settings.githubUrl = rawGithub.length > 0 ? rawGithub : "https://github.com/kaounasnik/reticle-shell";
        const rawIg = (typeof settingsAdapter.instagramUrl === "string") ? settingsAdapter.instagramUrl.trim() : "";
        settings.instagramUrl = rawIg.length > 0 ? rawIg : "https://instagram.com/";
        settings.contactEmail = (typeof settingsAdapter.contactEmail === "string")
            ? settingsAdapter.contactEmail.trim()
            : "";

        // Phase 7 schema hydration
        settings.wallpaperPath = (typeof settingsAdapter.wallpaperPath === "string")
            ? settingsAdapter.wallpaperPath.trim()
            : "";
        const rawWpMode = String(settingsAdapter.wallpaperMode || "image").trim().toLowerCase();
        settings.wallpaperMode = (rawWpMode === "touchgrid") ? "touchgrid" : "image";
        const rawTrans = String(settingsAdapter.wallpaperTransition || "none").trim().toLowerCase();
        const validTrans = ["none", "wipe", "grow", "fade", "outer", "any", "simple", "wave", "center", "left", "right", "top", "bottom"];
        settings.wallpaperTransition = (validTrans.indexOf(rawTrans) !== -1) ? rawTrans : "none";
        settings.dynamicThemeEnabled = settingsAdapter.dynamicThemeEnabled !== false;
        const rawMode = String(settingsAdapter.themeMode || "dark").trim().toLowerCase();
        settings.themeMode = (rawMode === "light") ? "light" : "dark";
        const rawManualAcc = (typeof settingsAdapter.manualAccent === "string") ? settingsAdapter.manualAccent.trim() : "";
        settings.manualAccent = /^#[0-9A-Fa-f]{6}$/.test(rawManualAcc) ? rawManualAcc.toUpperCase() : "#0A84FF";
        settings.uiFont = (typeof settingsAdapter.uiFont === "string") ? settingsAdapter.uiFont.trim() : "";
        settings.monoFont = (typeof settingsAdapter.monoFont === "string") ? settingsAdapter.monoFont.trim() : "";
        const rawSaver = String(settingsAdapter.screensaverStyle || "radar").trim();
        settings.screensaverStyle = rawSaver.length > 0 ? rawSaver : "radar";

        // Interactive TouchGrid & Accessibility hydration
        settings.reduceMotion = settingsAdapter.reduceMotion === true;
        const rawTgStyle = String(settingsAdapter.touchGridStyleId || "standard").trim().toLowerCase();
        const validTgStyles = ["standard", "sky", "lilac", "sage", "butter", "mono", "dynamic"];
        settings.touchGridStyleId = (validTgStyles.indexOf(rawTgStyle) !== -1) ? rawTgStyle : "standard";
        settings.touchGridSpacing = Math.round(clampNumber(settingsAdapter.touchGridSpacing, 16, 40, 26));
        settings.touchGridDotSize = Math.round(clampNumber(settingsAdapter.touchGridDotSize, 2, 7, 4.0) * 2.0) / 2.0;
        settings.touchGridRadius = Math.round(clampNumber(settingsAdapter.touchGridRadius, 80, 220, 130));
        settings.touchGridBaseOpacity = Math.round(clampNumber(settingsAdapter.touchGridBaseOpacity, 0.05, 0.60, 0.18) * 100.0) / 100.0;
        settings.touchGridRipplesEnabled = settingsAdapter.touchGridRipplesEnabled !== false;
        settings.touchGridHoverReactive = settingsAdapter.touchGridHoverReactive !== false;

        // Phase 10 Batch 1 hydration
        settings.tabletModeManual = settingsAdapter.tabletModeManual === true;
        settings.rotationLocked = settingsAdapter.rotationLocked === true;
        const rawArPol = String(settingsAdapter.autoRotatePolicy || "tablet_only").trim().toLowerCase();
        settings.autoRotatePolicy = (rawArPol === "tablet_only" || rawArPol === "always" || rawArPol === "locked")
            ? rawArPol
            : "tablet_only";
        settings.invertRotation = settingsAdapter.invertRotation === true;
        const rawWinMode = String(settingsAdapter.tabletWindowMode || "keep").trim().toLowerCase();
        settings.tabletWindowMode = (rawWinMode === "maximize") ? "maximize" : "keep";
        const rawPillMode = String(settingsAdapter.homePillMode || "tablet_only").trim().toLowerCase();
        settings.homePillMode = (rawPillMode === "always" || rawPillMode === "off" || rawPillMode === "tablet_only")
            ? rawPillMode
            : "tablet_only";
        const rawOskLang = String(settingsAdapter.oskLayout || "en").trim().toLowerCase();
        settings.oskLayout = (rawOskLang === "gr") ? "gr" : "en";
        const rawOskX = Number(settingsAdapter.oskPosX);
        settings.oskPosX = (!isNaN(rawOskX) && isFinite(rawOskX) && rawOskX >= 0.0 && rawOskX <= 1.0)
            ? rawOskX
            : -1.0;
        const rawOskY = Number(settingsAdapter.oskPosY);
        settings.oskPosY = (!isNaN(rawOskY) && isFinite(rawOskY) && rawOskY >= 0.0 && rawOskY <= 1.0)
            ? rawOskY
            : -1.0;

        // Phase 10 Batch 2 & Patch Pass hydration
        settings.autoOskEnabled = settingsAdapter.autoOskEnabled !== false;
        settings.touchGesturesEnabled = settingsAdapter.touchGesturesEnabled !== false;
        const rawSens = String(settingsAdapter.touchGestureSensitivity || "balanced").trim().toLowerCase();
        settings.touchGestureSensitivity = (rawSens === "low" || rawSens === "balanced" || rawSens === "high")
            ? rawSens
            : "balanced";

        const validTouchActions = [
            "controlcenter", "notifications", "launcher", "osk", "clipboard",
            "screenshot_region", "radial_menu", "workspace", "maximize_dismiss",
            "fullscreen_float", "fullscreen", "float_toggle", "move_tile",
            "move_workspace", "scratchpad", "close_window", "dismiss_overlay",
            "toggle_split", "back", "none"
        ];
        function normTouchAction(rawVal, defVal) {
            const v = String(rawVal || defVal).trim().toLowerCase();
            return (validTouchActions.indexOf(v) !== -1) ? v : defVal;
        }
        settings.touchTopRightAction = normTouchAction(settingsAdapter.touchTopRightAction, "controlcenter");
        settings.touchTopLeftAction = normTouchAction(settingsAdapter.touchTopLeftAction, "notifications");
        settings.touchTopCenterAction = normTouchAction(settingsAdapter.touchTopCenterAction, "none");
        settings.touchBottomAction = normTouchAction(settingsAdapter.touchBottomAction, "launcher");
        settings.touchSideEdgeAction = normTouchAction(settingsAdapter.touchSideEdgeAction, "none");
        settings.touchThreeFingerSwipe = normTouchAction(settingsAdapter.touchThreeFingerSwipe, "workspace");
        settings.touchThreeFingerVertical = normTouchAction(settingsAdapter.touchThreeFingerVertical, "fullscreen_float");
        settings.touchThreeFingerHoldDrag = normTouchAction(settingsAdapter.touchThreeFingerHoldDrag, "move_tile");
        settings.touchFourFingerSwipe = normTouchAction(settingsAdapter.touchFourFingerSwipe, "move_workspace");
        settings.touchFourFingerUp = normTouchAction(settingsAdapter.touchFourFingerUp, "scratchpad");
        settings.touchFourFingerDown = normTouchAction(settingsAdapter.touchFourFingerDown, "close_window");
        settings.touchTwoFingerPinch = normTouchAction(settingsAdapter.touchTwoFingerPinch, "none");

        const rawHwProfile = String(settingsAdapter.stylusHardwareProfile || "thinkpad_aes_rubber").trim().toLowerCase();
        settings.stylusHardwareProfile = (rawHwProfile === "standard") ? "standard" : "thinkpad_aes_rubber";
        settings.stylusHasTailEraser = settingsAdapter.stylusHasTailEraser === true;
        settings.stylusLowerKeyCode = Math.round(clampNumber(settingsAdapter.stylusLowerKeyCode, 0, 767, 0));
        settings.stylusUpperKeyCode = Math.round(clampNumber(settingsAdapter.stylusUpperKeyCode, 0, 767, 0));
        settings.penIslandAutoShow = settingsAdapter.penIslandAutoShow === true;

        const validStylusActions = ["radial_menu", "right_click", "middle_click", "undo", "redo", "screenshot_region", "toggle_osk", "open_launcher", "open_controlcenter", "passthrough"];
        function normStylusAction(rawVal, defVal) {
            const v = String(rawVal || defVal).trim().toLowerCase();
            return (validStylusActions.indexOf(v) !== -1) ? v : defVal;
        }
        settings.stylusLowerShort = normStylusAction(settingsAdapter.stylusLowerShort, "right_click");
        settings.stylusLowerLong = normStylusAction(settingsAdapter.stylusLowerLong, "passthrough");
        settings.stylusUpperShort = normStylusAction(settingsAdapter.stylusUpperShort, "radial_menu");
        settings.stylusUpperLong = normStylusAction(settingsAdapter.stylusUpperLong, "screenshot_region");
        settings.stylusLeftHanded = settingsAdapter.stylusLeftHanded === true;
        settings.stylusDisableTouchNearPen = settingsAdapter.stylusDisableTouchNearPen !== false;
        settings.stylusMapToInternal = settingsAdapter.stylusMapToInternal !== false;
        if (Array.isArray(settingsAdapter.stylusPassthroughApps)) {
            const seenApps = ({});
            const cleanedApps = [];
            for (let a = 0; a < settingsAdapter.stylusPassthroughApps.length; ++a) {
                const appId = String(settingsAdapter.stylusPassthroughApps[a] || "").trim();
                const key = appId.toLowerCase();
                if (appId.length > 0 && !seenApps[key]) {
                    seenApps[key] = true;
                    cleanedApps.push(appId);
                }
            }
            settings.stylusPassthroughApps = cleanedApps;
        } else {
            settings.stylusPassthroughApps = ["krita", "org.xournalpp.xournalpp", "com.github.flxzt.rnote", "blender", "gimp"];
        }
        settings.stylusDiagnosticActive = settingsAdapter.stylusDiagnosticActive === true;

        // Phase 9 schema hydration (fresh installs inherit recommended defaults)
        settings.power = normalizePowerConfig(settingsAdapter.power);

        // Mainstream Settings Overhaul hydration
        settings.input = normalizeInputConfig(settingsAdapter.input);
        settings.displays = normalizeDisplaysConfig(settingsAdapter.displays);
        settings.accessibility = normalizeAccessibilityConfig(settingsAdapter.accessibility);
    }

    function nextShadeOpacity() {
        for (let i = 0; i < opacityCycleSteps.length; ++i) {
            if (Math.abs(shadeOpacity - opacityCycleSteps[i]) < 0.03) {
                return opacityCycleSteps[(i + 1) % opacityCycleSteps.length];
            }
        }
        return opacityCycleSteps[1];
    }

    function cycleShadeOpacity() {
        shadeOpacity = nextShadeOpacity();
        save();
        return shadeOpacity;
    }

    function setAccentOverride(tokenName, hexColor) {
        const next = Object.assign({}, accentOverrides);
        if (!hexColor || String(hexColor).trim().length === 0) {
            delete next[tokenName];
        } else {
            next[tokenName] = String(hexColor).trim();
        }
        accentOverrides = next;
        save();
    }

    function setSelectedGridApp(appName) {
        const next = (typeof appName === "string") ? appName.trim() : "";
        if (selectedGridApp === next) {
            return;
        }
        selectedGridApp = next;
        save();
    }

    function save() {
        settingsAdapter.fontFamily = settings.fontFamily;
        settingsAdapter.systemAccent = settings.systemAccent;
        settingsAdapter.shadeOpacity = settings.shadeOpacity;
        settingsAdapter.pillRadius = settings.pillRadius;
        settingsAdapter.windowRadius = settings.windowRadius;
        settingsAdapter.windowBorderWidth = settings.windowBorderWidth;
        settingsAdapter.animSpeed = settings.animSpeed;
        settingsAdapter.wallpaperDir = settings.wallpaperDir;
        settingsAdapter.accentOverrides = Object.assign({}, settings.accentOverrides || ({}));
        settingsAdapter.selectedGridApp = settings.selectedGridApp;
        settingsAdapter.windowOpacity = settings.windowOpacity;
        settingsAdapter.uiScale = settings.uiScale;
        settingsAdapter.lastConfirmedScale = settings.lastConfirmedScale;
        settingsAdapter.pendingScale = settings.pendingScale;
        settingsAdapter.pendingConfirmDeadlineMs = settings.pendingConfirmDeadlineMs;
        settingsAdapter.use24HourClock = settings.use24HourClock;
        settingsAdapter.showClockSeconds = settings.showClockSeconds;
        settingsAdapter.dateFormat = settings.dateFormat;
        settingsAdapter.unitSystem = settings.unitSystem;
        settingsAdapter.tempUnit = settings.tempUnit;
        settingsAdapter.windUnit = settings.windUnit;
        settingsAdapter.defaultApps = Object.assign({}, settings.defaultApps || ({}));
        settingsAdapter.activeHomeProfileId = settings.activeHomeProfileId;
        settingsAdapter.autoHideBar = settings.autoHideBar;
        settingsAdapter.launchWelcomeOnStartup = settings.launchWelcomeOnStartup;
        settingsAdapter.githubUrl = settings.githubUrl;
        settingsAdapter.instagramUrl = settings.instagramUrl;
        settingsAdapter.contactEmail = settings.contactEmail;
        settingsAdapter.wallpaperPath = settings.wallpaperPath;
        settingsAdapter.wallpaperMode = settings.wallpaperMode;
        settingsAdapter.wallpaperTransition = settings.wallpaperTransition;
        settingsAdapter.dynamicThemeEnabled = settings.dynamicThemeEnabled;
        settingsAdapter.themeMode = settings.themeMode;
        settingsAdapter.manualAccent = settings.manualAccent;
        settingsAdapter.uiFont = settings.uiFont;
        settingsAdapter.monoFont = settings.monoFont;
        settingsAdapter.screensaverStyle = settings.screensaverStyle;
        settingsAdapter.reduceMotion = settings.reduceMotion;
        settingsAdapter.touchGridStyleId = settings.touchGridStyleId;
        settingsAdapter.touchGridSpacing = settings.touchGridSpacing;
        settingsAdapter.touchGridDotSize = settings.touchGridDotSize;
        settingsAdapter.touchGridRadius = settings.touchGridRadius;
        settingsAdapter.touchGridBaseOpacity = settings.touchGridBaseOpacity;
        settingsAdapter.touchGridRipplesEnabled = settings.touchGridRipplesEnabled;
        settingsAdapter.touchGridHoverReactive = settings.touchGridHoverReactive;
        settingsAdapter.tabletModeManual = settings.tabletModeManual;
        settingsAdapter.rotationLocked = settings.rotationLocked;
        settingsAdapter.autoRotatePolicy = settings.autoRotatePolicy;
        settingsAdapter.invertRotation = settings.invertRotation;
        settingsAdapter.tabletWindowMode = settings.tabletWindowMode;
        settingsAdapter.homePillMode = settings.homePillMode;
        settingsAdapter.oskLayout = settings.oskLayout;
        settingsAdapter.oskPosX = settings.oskPosX;
        settingsAdapter.oskPosY = settings.oskPosY;
        settingsAdapter.autoOskEnabled = settings.autoOskEnabled;
        settingsAdapter.touchGesturesEnabled = settings.touchGesturesEnabled;
        settingsAdapter.touchGestureSensitivity = settings.touchGestureSensitivity;
        settingsAdapter.touchTopRightAction = settings.touchTopRightAction;
        settingsAdapter.touchTopLeftAction = settings.touchTopLeftAction;
        settingsAdapter.touchTopCenterAction = settings.touchTopCenterAction;
        settingsAdapter.touchBottomAction = settings.touchBottomAction;
        settingsAdapter.touchSideEdgeAction = settings.touchSideEdgeAction;
        settingsAdapter.touchThreeFingerSwipe = settings.touchThreeFingerSwipe;
        settingsAdapter.touchThreeFingerVertical = settings.touchThreeFingerVertical;
        settingsAdapter.touchThreeFingerHoldDrag = settings.touchThreeFingerHoldDrag;
        settingsAdapter.touchFourFingerSwipe = settings.touchFourFingerSwipe;
        settingsAdapter.touchFourFingerUp = settings.touchFourFingerUp;
        settingsAdapter.touchFourFingerDown = settings.touchFourFingerDown;
        settingsAdapter.touchTwoFingerPinch = settings.touchTwoFingerPinch;
        settingsAdapter.stylusHardwareProfile = settings.stylusHardwareProfile;
        settingsAdapter.stylusHasTailEraser = settings.stylusHasTailEraser;
        settingsAdapter.stylusLowerKeyCode = settings.stylusLowerKeyCode;
        settingsAdapter.stylusUpperKeyCode = settings.stylusUpperKeyCode;
        settingsAdapter.penIslandAutoShow = settings.penIslandAutoShow;
        settingsAdapter.stylusLowerShort = settings.stylusLowerShort;
        settingsAdapter.stylusLowerLong = settings.stylusLowerLong;
        settingsAdapter.stylusUpperShort = settings.stylusUpperShort;
        settingsAdapter.stylusUpperLong = settings.stylusUpperLong;
        settingsAdapter.stylusLeftHanded = settings.stylusLeftHanded;
        settingsAdapter.stylusDisableTouchNearPen = settings.stylusDisableTouchNearPen;
        settingsAdapter.stylusMapToInternal = settings.stylusMapToInternal;
        settingsAdapter.stylusPassthroughApps = Array.isArray(settings.stylusPassthroughApps) ? settings.stylusPassthroughApps.slice() : [];
        settingsAdapter.stylusDiagnosticActive = settings.stylusDiagnosticActive;
        settingsAdapter.power = normalizePowerConfig(settings.power);
        settingsAdapter.input = normalizeInputConfig(settings.input);
        settingsAdapter.displays = normalizeDisplaysConfig(settings.displays);
        settingsAdapter.accessibility = normalizeAccessibilityConfig(settings.accessibility);

        settings.ignoreFileEvents = true;
        ignoreResetTimer.restart();

        if (settings.dirEnsured) {
            settingsFile.writeAdapter();
        } else if (!ensureDirProc.running) {
            ensureDirProc.running = true;
        }
    }

    Timer {
        id: ignoreResetTimer
        interval: 300
        repeat: false
        onTriggered: settings.ignoreFileEvents = false
    }

    Process {
        id: ensureDirProc
        command: ["mkdir", "-p", settings.configDir]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                settings.dirEnsured = true;
                settingsFile.writeAdapter();
            } else {
                console.warn("[Reticle:Settings] Failed to create directory:", settings.configDir);
            }
        }
    }

    FileView {
        id: settingsFile
        path: settings.configFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: true

        onFileChanged: {
            if (!settings.ignoreFileEvents) {
                settingsFile.reload();
            }
        }

        onLoaded: {
            settings.dirEnsured = true;
            settings.applyFromAdapter();
            settings.hydrated = true;
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Settings] settings.json load error:", FileViewError.toString(error));
            }
            settings.hydrated = true;
        }

        JsonAdapter {
            id: settingsAdapter
            property string fontFamily: "JetBrainsMono Nerd Font"
            property string systemAccent: "#F5F5F7"
            property real shadeOpacity: 0.72
            property int pillRadius: 26
            property int windowRadius: 12
            property int windowBorderWidth: 2
            property real animSpeed: 1.0
            property string wallpaperDir: "~/Pictures/Wallpapers"
            property var accentOverrides: ({})
            property string selectedGridApp: ""
            property real windowOpacity: 0.86
            property real uiScale: 1.0
            property real lastConfirmedScale: 1.0
            property real pendingScale: 0.0
            property double pendingConfirmDeadlineMs: 0
            property bool use24HourClock: true
            property bool showClockSeconds: false
            property string dateFormat: "dmy"
            property string unitSystem: "metric"
            property string tempUnit: "C"
            property string windUnit: "km/h"
            property var defaultApps: ({})
            property string activeHomeProfileId: "default"
            property bool autoHideBar: false
            property bool launchWelcomeOnStartup: true
            property string githubUrl: "https://github.com/kaounasnik/reticle-shell"
            property string instagramUrl: "https://instagram.com/"
            property string contactEmail: ""
            property string wallpaperPath: ""
            property string wallpaperMode: "image"
            property string wallpaperTransition: "none"
            property bool dynamicThemeEnabled: true
            property string themeMode: "dark"
            property string manualAccent: "#0A84FF"
            property string uiFont: ""
            property string monoFont: ""
            property string screensaverStyle: "radar"
            property bool reduceMotion: false
            property string touchGridStyleId: "standard"
            property int touchGridSpacing: 26
            property real touchGridDotSize: 4.0
            property int touchGridRadius: 130
            property real touchGridBaseOpacity: 0.18
            property bool touchGridRipplesEnabled: true
            property bool touchGridHoverReactive: true
            property bool tabletModeManual: false
            property bool rotationLocked: false
            property string autoRotatePolicy: "tablet_only"
            property bool invertRotation: false
            property string tabletWindowMode: "keep"
            property string homePillMode: "tablet_only"
            property string oskLayout: "en"
            property real oskPosX: -1.0
            property real oskPosY: -1.0
            property bool autoOskEnabled: true
            property bool touchGesturesEnabled: true
            property string touchGestureSensitivity: "balanced"
            property string touchTopRightAction: "controlcenter"
            property string touchTopLeftAction: "notifications"
            property string touchTopCenterAction: "none"
            property string touchBottomAction: "launcher"
            property string touchSideEdgeAction: "none"
            property string touchThreeFingerSwipe: "workspace"
            property string touchThreeFingerVertical: "fullscreen_float"
            property string touchThreeFingerHoldDrag: "move_tile"
            property string touchFourFingerSwipe: "move_workspace"
            property string touchFourFingerUp: "scratchpad"
            property string touchFourFingerDown: "close_window"
            property string touchTwoFingerPinch: "none"
            property string stylusHardwareProfile: "thinkpad_aes_rubber"
            property bool stylusHasTailEraser: false
            property int stylusLowerKeyCode: 0
            property int stylusUpperKeyCode: 0
            property bool penIslandAutoShow: false
            property string stylusLowerShort: "right_click"
            property string stylusLowerLong: "passthrough"
            property string stylusUpperShort: "radial_menu"
            property string stylusUpperLong: "screenshot_region"
            property bool stylusLeftHanded: false
            property bool stylusDisableTouchNearPen: true
            property bool stylusMapToInternal: true
            property var stylusPassthroughApps: ["krita", "org.xournalpp.xournalpp", "com.github.flxzt.rnote", "blender", "gimp"]
            property bool stylusDiagnosticActive: false
            property var power: ({})
            property var input: ({})
            property var displays: ({})
            property var accessibility: ({})
        }
    }
}
