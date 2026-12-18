pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // PUBLIC REACTIVE STATE (PERSISTED VIA Settings / ~/.config/reticle/settings.json)
    // =========================================================================
    readonly property bool dynamicThemeEnabled: Settings.dynamicThemeEnabled
    readonly property string themeMode: (Settings.themeMode === "light") ? "light" : "dark"
    readonly property string manualAccent: Settings.manualAccent || "#0A84FF"

    // Live normalized palette: { source, wallpaper, dark: {...}, light: {...} }
    property var palette: ({})
    property string paletteSource: ""
    property bool extracting: false
    property string lastError: ""
    property bool hydrated: false

    readonly property var activeTokens: {
        const mode = (themeMode === "light") ? "light" : "dark";
        if (dynamicThemeEnabled && palette && palette[mode] && typeof palette[mode] === "object") {
            return palette[mode];
        }
        return _buildManualTokens(manualAccent, mode === "light");
    }

    readonly property string scriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/theme_apply.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string themeFilePath: Settings.configDir + "/theme.json"
    readonly property string paletteFilePath: Settings.configDir + "/theme_palette.json"

    property string _queuedWallpaper: ""
    property string _queuedAccentHex: ""
    property bool _queuedPropagateOnly: false
    property string _lastExtractedWallpaper: ""
    property bool _startupPropagated: false

    readonly property string _blackCanvasScript: [
        "cfg_dir=\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr\"",
        "if [ -f \"$cfg_dir/hyprland.lua\" ]; then",
        "  hyprctl --batch 'eval hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0, background_color = \"rgb(000000)\" } })' >/dev/null 2>&1 || true",
        "else",
        "  hyprctl --batch 'keyword misc:disable_hyprland_logo true ; keyword misc:disable_splash_rendering true ; keyword misc:force_default_wallpaper 0 ; keyword misc:background_color rgb(000000)' >/dev/null 2>&1 || true",
        "fi"
    ].join("\n")

    signal paletteUpdated(var paletteData)

    // =========================================================================
    // PUBLIC MUTATORS
    // =========================================================================
    function setDynamicThemeEnabled(enabled) {
        const next = !!enabled;
        if (Settings.dynamicThemeEnabled !== next) {
            Settings.dynamicThemeEnabled = next;
            Settings.save();
        }
        _pushToTheme();
        if (next && WallpaperService.isTouchGrid) {
            const tgHex = WallpaperService.touchGridThemeAccentHex;
            if (tgHex.length > 0) {
                _scheduleAccentHex(tgHex);
            } else {
                _schedulePropagateOnly();
            }
        } else if (next && WallpaperService.wallpaperPath.length > 0) {
            _scheduleExtract(WallpaperService.wallpaperPath, true);
        } else {
            _schedulePropagateOnly();
        }
        return next;
    }

    function setThemeMode(mode) {
        const cleaned = String(mode || "dark").trim().toLowerCase();
        const next = (cleaned === "light") ? "light" : "dark";
        if (Settings.themeMode !== next) {
            Settings.themeMode = next;
            Settings.save();
        }
        _pushToTheme();
        if (WallpaperService.isTouchGrid && dynamicThemeEnabled && WallpaperService.touchGridThemeAccentHex.length > 0) {
            _scheduleAccentHex(WallpaperService.touchGridThemeAccentHex);
            return next;
        }
        const wp = WallpaperService.stripFileScheme(WallpaperService.wallpaperPath);
        if (wp.length > 0 && !WallpaperService.isTouchGrid) {
            _scheduleExtract(wp, true);
        } else {
            _schedulePropagateOnly();
        }
        return next;
    }

    function setManualAccent(hexColor) {
        const cleaned = String(hexColor || "").trim().toUpperCase();
        if (!/^#[0-9A-F]{6}$/.test(cleaned)) {
            return false;
        }
        if (Settings.manualAccent !== cleaned) {
            Settings.manualAccent = cleaned;
            Settings.save();
        }
        _pushToTheme();
        if (!dynamicThemeEnabled) {
            _schedulePropagateOnly();
        }
        return true;
    }

    function extractForWallpaper(path) {
        const clean = WallpaperService.stripFileScheme(path || WallpaperService.wallpaperPath);
        if (clean.length === 0) {
            return false;
        }
        _scheduleExtract(clean, true);
        return true;
    }

    function reapply() {
        _pushToTheme();
        if (dynamicThemeEnabled && WallpaperService.isTouchGrid) {
            const tgHex = WallpaperService.touchGridThemeAccentHex;
            if (tgHex.length > 0) {
                _scheduleAccentHex(tgHex);
                return;
            }
        }
        if (dynamicThemeEnabled && !WallpaperService.isTouchGrid && WallpaperService.wallpaperPath.length > 0) {
            _scheduleExtract(WallpaperService.wallpaperPath, true);
        } else {
            _schedulePropagateOnly();
        }
    }

    function syncForAccentHex(hexColor) {
        const cleaned = String(hexColor || "").trim().toUpperCase();
        if (!/^#[0-9A-F]{6}$/.test(cleaned)) {
            return false;
        }
        _scheduleAccentHex(cleaned);
        return true;
    }

    // =========================================================================
    // INTERNAL HELPERS
    // =========================================================================
    function _buildManualTokens(accentHex, isLight) {
        const acc = /^#[0-9A-Fa-f]{6}$/.test(accentHex || "") ? accentHex.toUpperCase() : "#0A84FF";
        return {
            accent: acc,
            accentSoft: isLight ? "#E4ECFA" : "#16243A",
            accentText: isLight ? "#FFFFFF" : "#FFFFFF",
            surfaceTint: isLight ? "#F6F7FA" : "#07080B",
            borderActive: acc,
            borderInactive: isLight ? "#B6BAC4" : "#444854",
            surface: isLight ? "#F5F5F7" : "#0B0C10",
            surfaceContainer: isLight ? "#EAEAF0" : "#14161D",
            text: isLight ? "#14151A" : "#F5F5F7",
            textMuted: isLight ? "#5A5D68" : "#9A9CA6",
            terminalPalette: []
        };
    }

    function _pushToTheme() {
        Theme.applyDynamicPalette(activeTokens, dynamicThemeEnabled, themeMode, manualAccent);
    }

    function _applyBlackCompositorCanvas() {
        if (canvasProc.running) {
            return;
        }
        canvasProc.command = ["sh", "-c", _blackCanvasScript];
        canvasProc.running = true;
    }

    function _scheduleExtract(wallpaperPath, forceRun) {
        const clean = WallpaperService.stripFileScheme(wallpaperPath);
        if (clean.length === 0) {
            return;
        }
        if (!forceRun && clean === _lastExtractedWallpaper && palette && palette.dark) {
            return;
        }
        _queuedAccentHex = "";
        _queuedWallpaper = clean;
        _queuedPropagateOnly = false;
        extractDebounce.restart();
    }

    function _scheduleAccentHex(hexColor) {
        const cleaned = String(hexColor || "").trim().toUpperCase();
        if (!/^#[0-9A-F]{6}$/.test(cleaned)) {
            return;
        }
        _queuedWallpaper = "";
        _queuedAccentHex = cleaned;
        _queuedPropagateOnly = false;
        extractDebounce.restart();
    }

    function _schedulePropagateOnly() {
        _queuedPropagateOnly = true;
        extractDebounce.restart();
    }

    function _runPendingTask() {
        if (extractProc.running) {
            return;
        }

        if (_queuedAccentHex.length > 0) {
            const accentHex = _queuedAccentHex;
            _queuedAccentHex = "";
            _queuedWallpaper = "";
            _queuedPropagateOnly = false;
            extracting = true;
            lastError = "";
            extractProc.command = [
                "python3", scriptPath,
                "--mode", themeMode,
                "--dynamic", dynamicThemeEnabled ? "true" : "false",
                "--manual-accent", manualAccent,
                "--accent-hex", accentHex
            ];
            extractProc.running = true;
            return;
        }

        if (_queuedWallpaper.length > 0) {
            const target = _queuedWallpaper;
            _queuedWallpaper = "";
            _queuedPropagateOnly = false;
            extracting = true;
            lastError = "";
            extractProc.command = [
                "python3", scriptPath,
                "--mode", themeMode,
                "--wallpaper", target,
                "--dynamic", dynamicThemeEnabled ? "true" : "false",
                "--manual-accent", manualAccent
            ];
            extractProc.running = true;
            return;
        }

        if (_queuedPropagateOnly) {
            _queuedPropagateOnly = false;
            extracting = true;
            lastError = "";
            const wp = WallpaperService.stripFileScheme(WallpaperService.wallpaperPath);
            const cmd = [
                "python3", scriptPath,
                "--mode", themeMode,
                "--dynamic", dynamicThemeEnabled ? "true" : "false",
                "--manual-accent", manualAccent
            ];
            if (WallpaperService.isTouchGrid && dynamicThemeEnabled && WallpaperService.touchGridThemeAccentHex.length > 0) {
                cmd.push("--accent-hex");
                cmd.push(WallpaperService.touchGridThemeAccentHex);
            } else if (!WallpaperService.isTouchGrid && wp.length > 0) {
                cmd.push("--wallpaper");
                cmd.push(wp);
            }
            extractProc.command = cmd;
            extractProc.running = true;
        }
    }

    function _ingestPaletteJson(rawText) {
        const text = String(rawText || "").trim();
        if (text.length === 0) {
            return false;
        }
        try {
            const parsed = JSON.parse(text);
            if (parsed && typeof parsed === "object" && parsed.dark && typeof parsed.dark === "object") {
                palette = parsed;
                paletteSource = String(parsed.source || "");
                if (typeof parsed.wallpaper === "string" && parsed.wallpaper.length > 0) {
                    _lastExtractedWallpaper = parsed.wallpaper;
                }
                lastError = "";
                _pushToTheme();
                paletteUpdated(parsed);
                return true;
            }
            if (parsed && parsed.error) {
                lastError = String(parsed.error);
            }
        } catch (e) {
            lastError = "Failed to parse theme palette JSON";
            console.warn("[Reticle:ThemeEngine] JSON parse error:", e);
        }
        return false;
    }

    // =========================================================================
    // CONNECTIONS & CACHED PALETTE HYDRATION
    // =========================================================================
    Component.onCompleted: {
        _pushToTheme();
        startupIdleTimer.restart();
    }

    Connections {
        target: Settings

        function onHydratedChanged() {
            if (Settings.hydrated) {
                svc._pushToTheme();
                if (!svc._startupPropagated) {
                    startupIdleTimer.restart();
                }
            }
        }

        function onDynamicThemeEnabledChanged() {
            svc._pushToTheme();
        }

        function onThemeModeChanged() {
            svc._pushToTheme();
        }

        function onManualAccentChanged() {
            svc._pushToTheme();
        }
    }

    Connections {
        target: WallpaperService

        function onWallpaperPathChanged() {
            if (WallpaperService.isTouchGrid) {
                return;
            }
            const wp = WallpaperService.wallpaperPath;
            if (wp.length > 0) {
                // If cached palette already matches on initial startup hydration, defer background sync to idle
                if (!svc._startupPropagated && svc.hydrated && wp === svc._lastExtractedWallpaper && svc.palette && svc.palette.dark) {
                    startupIdleTimer.restart();
                    return;
                }
                svc._applyBlackCompositorCanvas();
                if (svc.dynamicThemeEnabled) {
                    svc._scheduleExtract(wp, true);
                } else {
                    svc._schedulePropagateOnly();
                }
            }
        }

        function onWallpaperModeChanged() {
            svc._applyBlackCompositorCanvas();
            if (WallpaperService.isTouchGrid) {
                if (svc.dynamicThemeEnabled && WallpaperService.touchGridThemeAccentHex.length > 0) {
                    svc._scheduleAccentHex(WallpaperService.touchGridThemeAccentHex);
                } else {
                    svc._schedulePropagateOnly();
                }
            } else {
                const wp = WallpaperService.wallpaperPath;
                if (svc.dynamicThemeEnabled && wp.length > 0) {
                    svc._scheduleExtract(wp, true);
                } else {
                    svc._schedulePropagateOnly();
                }
            }
        }

        function onTouchGridStyleIdChanged() {
            if (WallpaperService.isTouchGrid && svc.dynamicThemeEnabled) {
                const tgHex = WallpaperService.touchGridThemeAccentHex;
                if (tgHex.length > 0) {
                    svc._scheduleAccentHex(tgHex);
                }
            }
        }
    }

    FileView {
        id: cachedPaletteFile
        path: svc.themeFilePath
        blockLoading: false
        watchChanges: false

        onLoaded: {
            svc._ingestPaletteJson(cachedPaletteFile.text());
            svc.hydrated = true;
            startupIdleTimer.restart();
        }

        onLoadFailed: error => {
            if (cachedPaletteFile.path !== svc.paletteFilePath) {
                cachedPaletteFile.path = svc.paletteFilePath;
                return;
            }
            svc.hydrated = true;
            svc._pushToTheme();
            startupIdleTimer.restart();
        }
    }

    // Defer non-urgent theme_extract.py / hyprctl startup sync until shell is interactive
    Timer {
        id: startupIdleTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (svc._startupPropagated) {
                return;
            }
            svc._startupPropagated = true;
            svc._applyBlackCompositorCanvas();
            if (svc.dynamicThemeEnabled && WallpaperService.isTouchGrid) {
                const tgHex = WallpaperService.touchGridThemeAccentHex;
                if (tgHex.length > 0 && svc.paletteSource !== "touchgrid") {
                    svc._scheduleAccentHex(tgHex);
                } else if (!svc.palette || !svc.palette.dark) {
                    svc._schedulePropagateOnly();
                }
            } else if (svc.dynamicThemeEnabled && WallpaperService.wallpaperPath.length > 0
                && WallpaperService.wallpaperPath !== svc._lastExtractedWallpaper) {
                svc._scheduleExtract(WallpaperService.wallpaperPath, true);
            } else if (!svc.palette || !svc.palette.dark) {
                svc._schedulePropagateOnly();
            }
        }
    }

    Timer {
        id: extractDebounce
        interval: 120
        repeat: false
        onTriggered: svc._runPendingTask()
    }

    Process {
        id: extractProc

        stdout: StdioCollector {
            id: extractStdout
            onStreamFinished: {
                svc._ingestPaletteJson(extractStdout.text);
            }
        }

        stderr: StdioCollector {
            id: extractStderr
        }

        onExited: (exitCode, exitStatus) => {
            svc.extracting = false;
            if (exitCode !== 0 && svc.lastError.length === 0) {
                const err = String(extractStderr.text || "").trim();
                svc.lastError = err.length > 0 ? err : ("Theme extraction exited with code " + exitCode);
                console.warn("[Reticle:ThemeEngine]", svc.lastError);
            }
            // If another wallpaper/mode/style change arrived mid-extraction, run it now
            if (svc._queuedAccentHex.length > 0 || svc._queuedWallpaper.length > 0 || svc._queuedPropagateOnly) {
                extractDebounce.restart();
            }
        }
    }

    Process {
        id: canvasProc
    }

    Component.onDestruction: {
        startupIdleTimer.stop();
        extractDebounce.stop();
        extractProc.running = false;
        canvasProc.running = false;
    }
}
