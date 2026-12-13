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
    readonly property string configDir: configBaseDir + "/delta"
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
                console.warn("[Delta:Settings] Failed to create directory:", settings.configDir);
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
                console.warn("[Delta:Settings] settings.json load error:", FileViewError.toString(error));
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
        }
    }
}
