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
    property string wallpaperTransition: "none"
    property bool dynamicThemeEnabled: true
    property string themeMode: "obsidian"
    property string manualAccent: "#0A84FF"
    property string uiFont: ""
    property string monoFont: ""
    property string screensaverStyle: "radar"

    // Phase 9: Power Management, Hypridle Timers, Screensaver Grace & Battery Charge Thresholds
    property var power: defaultPowerConfig()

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
        const rawTrans = String(settingsAdapter.wallpaperTransition || "none").trim().toLowerCase();
        const validTrans = ["none", "wipe", "grow", "fade", "outer", "any", "simple", "wave", "center", "left", "right", "top", "bottom"];
        settings.wallpaperTransition = (validTrans.indexOf(rawTrans) !== -1) ? rawTrans : "none";
        settings.dynamicThemeEnabled = settingsAdapter.dynamicThemeEnabled !== false;
        const rawMode = String(settingsAdapter.themeMode || "obsidian").trim().toLowerCase();
        settings.themeMode = (rawMode === "obsidian" || rawMode === "slate" || rawMode === "light")
            ? rawMode
            : "obsidian";
        const rawManualAcc = (typeof settingsAdapter.manualAccent === "string") ? settingsAdapter.manualAccent.trim() : "";
        settings.manualAccent = /^#[0-9A-Fa-f]{6}$/.test(rawManualAcc) ? rawManualAcc.toUpperCase() : "#0A84FF";
        settings.uiFont = (typeof settingsAdapter.uiFont === "string") ? settingsAdapter.uiFont.trim() : "";
        settings.monoFont = (typeof settingsAdapter.monoFont === "string") ? settingsAdapter.monoFont.trim() : "";
        const rawSaver = String(settingsAdapter.screensaverStyle || "radar").trim();
        settings.screensaverStyle = rawSaver.length > 0 ? rawSaver : "radar";

        // Phase 9 schema hydration (fresh installs inherit recommended defaults)
        settings.power = normalizePowerConfig(settingsAdapter.power);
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
        settingsAdapter.wallpaperTransition = settings.wallpaperTransition;
        settingsAdapter.dynamicThemeEnabled = settings.dynamicThemeEnabled;
        settingsAdapter.themeMode = settings.themeMode;
        settingsAdapter.manualAccent = settings.manualAccent;
        settingsAdapter.uiFont = settings.uiFont;
        settingsAdapter.monoFont = settings.monoFont;
        settingsAdapter.screensaverStyle = settings.screensaverStyle;
        settingsAdapter.power = normalizePowerConfig(settings.power);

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
            property string wallpaperTransition: "none"
            property bool dynamicThemeEnabled: true
            property string themeMode: "obsidian"
            property string manualAccent: "#0A84FF"
            property string uiFont: ""
            property string monoFont: ""
            property string screensaverStyle: "radar"
            property var power: ({})
        }
    }
}
