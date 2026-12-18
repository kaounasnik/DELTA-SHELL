pragma Singleton

import QtQuick
import Quickshell
import "."

Singleton {
    id: theme

    // Layer 1: Adaptive Monochrome Neutral Surfaces (Dark Obsidian / High-Contrast Light Frost)
    readonly property bool isLight: activeThemeMode === "light"

    readonly property color bgPill: isLight ? "#F5F6FA" : "#000000"
    readonly property color borderHairline: {
        if (isLight) {
            if (dynamicThemeActive && _dynamicBorderInactive.length > 0) {
                const c = Qt.color(_dynamicBorderInactive);
                return Qt.rgba(c.r, c.g, c.b, 0.34);
            }
            return Qt.rgba(0, 0, 0, 0.14);
        }
        if (dynamicThemeActive && _dynamicBorderInactive.length > 0) {
            const c = Qt.color(_dynamicBorderInactive);
            return Qt.rgba(c.r, c.g, c.b, 0.28);
        }
        return Qt.rgba(1, 1, 1, 0.12);
    }
    readonly property color textPrimary: isLight ? Qt.rgba(0.09, 0.09, 0.11, 0.96) : Qt.rgba(1, 1, 1, 0.95)
    readonly property color textMuted: isLight ? Qt.rgba(0.24, 0.26, 0.31, 0.74) : Qt.rgba(1, 1, 1, 0.55)
    readonly property color tileOffBg: isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.06)
    readonly property color tileOffIcon: isLight ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.35)

    // Dynamic Wallpaper Theme Engine reactive state (updated live by ThemeEngineService)
    property bool dynamicThemeActive: Settings.dynamicThemeEnabled
    property string activeThemeMode: (Settings.themeMode === "light") ? "light" : "dark"
    property string _dynamicAccent: ""
    property string _dynamicAccentSoft: ""
    property string _dynamicAccentText: ""
    property string _dynamicSurfaceTint: ""
    property string _dynamicSurface: ""
    property string _dynamicSurfaceContainer: ""
    property string _dynamicBorderActive: ""
    property string _dynamicBorderInactive: ""

    function applyDynamicPalette(tokens, enabled, mode, manualAccentHex) {
        dynamicThemeActive = !!enabled;
        activeThemeMode = (String(mode || "").trim().toLowerCase() === "light") ? "light" : "dark";
        if (tokens && typeof tokens === "object") {
            _dynamicAccent = (typeof tokens.accent === "string") ? tokens.accent.trim() : "";
            _dynamicAccentSoft = (typeof tokens.accentSoft === "string") ? tokens.accentSoft.trim() : "";
            _dynamicAccentText = (typeof tokens.accentText === "string") ? tokens.accentText.trim() : "";
            _dynamicSurfaceTint = (typeof tokens.surfaceTint === "string") ? tokens.surfaceTint.trim() : "";
            _dynamicSurface = (typeof tokens.surface === "string") ? tokens.surface.trim() : "";
            _dynamicSurfaceContainer = (typeof tokens.surfaceContainer === "string") ? tokens.surfaceContainer.trim() : "";
            _dynamicBorderActive = (typeof tokens.borderActive === "string") ? tokens.borderActive.trim() : "";
            _dynamicBorderInactive = (typeof tokens.borderInactive === "string") ? tokens.borderInactive.trim() : "";
        } else {
            _dynamicAccent = (typeof manualAccentHex === "string") ? manualAccentHex.trim() : "";
            _dynamicAccentSoft = "";
            _dynamicAccentText = "";
            _dynamicSurfaceTint = "";
            _dynamicSurface = "";
            _dynamicSurfaceContainer = "";
            _dynamicBorderActive = _dynamicAccent;
            _dynamicBorderInactive = "";
        }
    }

    // Translucent Frosted-Glass Control Shade & Launcher Tokens (live-bound to Settings + Dynamic Theme)
    readonly property color shadeBg: {
        if (isLight) {
            const alpha = Math.max(0.84, Settings.shadeOpacity);
            if (dynamicThemeActive && _dynamicSurfaceTint.length > 0) {
                const t = Qt.color(_dynamicSurfaceTint);
                return Qt.rgba(
                    Math.max(0.92, t.r),
                    Math.max(0.92, t.g),
                    Math.max(0.94, t.b),
                    alpha
                );
            }
            return Qt.rgba(0.96, 0.96, 0.98, alpha);
        }
        if (dynamicThemeActive && _dynamicSurfaceTint.length > 0) {
            const t = Qt.color(_dynamicSurfaceTint);
            return Qt.rgba(
                Math.min(0.14, t.r),
                Math.min(0.14, t.g),
                Math.min(0.17, t.b),
                Settings.shadeOpacity
            );
        }
        return Qt.rgba(0.05, 0.05, 0.07, Settings.shadeOpacity);
    }
    readonly property color shadeBorder: {
        if (isLight) {
            if (dynamicThemeActive && _dynamicBorderActive.length > 0) {
                const c = Qt.color(_dynamicBorderActive);
                return Qt.rgba(c.r * 0.45, c.g * 0.45, c.b * 0.45, 0.22);
            }
            return Qt.rgba(0, 0, 0, 0.14);
        }
        if (dynamicThemeActive && _dynamicBorderActive.length > 0) {
            const c = Qt.color(_dynamicBorderActive);
            return Qt.rgba(
                0.55 + c.r * 0.45,
                0.55 + c.g * 0.45,
                0.55 + c.b * 0.45,
                0.20
            );
        }
        return Qt.rgba(1, 1, 1, 0.14);
    }

    // Global User-Configurable System Accent (live-bound to ThemeEngineService + Settings)
    readonly property color systemAccent: {
        if (dynamicThemeActive && _dynamicAccent.length > 0) {
            return _dynamicAccent;
        }
        if (Settings.manualAccent && Settings.manualAccent.trim().length > 0) {
            return Settings.manualAccent.trim();
        }
        return (Settings.systemAccent && Settings.systemAccent.trim().length > 0)
            ? Settings.systemAccent.trim()
            : "#0A84FF";
    }
    readonly property color accent: systemAccent

    // Dedicated Dynamic Theme Tokens for surfaces, pills, and settings previews
    readonly property color dynamicAccent: systemAccent
    readonly property color dynamicAccentSoft: (_dynamicAccentSoft.length > 0)
        ? _dynamicAccentSoft
        : accentSurface(systemAccent, 0.18)
    readonly property color dynamicAccentText: (_dynamicAccentText.length > 0)
        ? _dynamicAccentText
        : "#FFFFFF"
    readonly property color dynamicSurfaceTint: (_dynamicSurfaceTint.length > 0)
        ? _dynamicSurfaceTint
        : (isLight ? "#F8F8FB" : "#0A0B0F")
    readonly property color dynamicSurface: (_dynamicSurface.length > 0)
        ? _dynamicSurface
        : (isLight ? "#F4F4F7" : "#121216")
    readonly property color dynamicSurfaceContainer: (_dynamicSurfaceContainer.length > 0)
        ? _dynamicSurfaceContainer
        : (isLight ? "#EAEBF0" : "#18181D")
    readonly property color dynamicBorderActive: (_dynamicBorderActive.length > 0)
        ? _dynamicBorderActive
        : systemAccent
    readonly property color dynamicBorderInactive: (_dynamicBorderInactive.length > 0)
        ? _dynamicBorderInactive
        : (isLight ? Qt.rgba(0, 0, 0, 0.14) : Qt.rgba(1, 1, 1, 0.14))

    // Dedicated Symbol-Only Icon Accent Tokens
    readonly property color brightnessSunIcon: "#FFB36B"
    readonly property color kbdBacklightIcon: "#82CFFF"

    // Layer 2: 8 OKLCH-Balanced Semantic Dark-Mode Accents (live-overridable via Settings)
    function resolveAccent(tokenName, defaultHex) {
        const overrides = Settings.accentOverrides;
        if (overrides && typeof overrides[tokenName] === "string") {
            const candidate = overrides[tokenName].trim();
            if (candidate.length > 0) {
                return candidate;
            }
        }
        return defaultHex;
    }

    readonly property color neutral: resolveAccent("neutral", isLight ? "#18181C" : "#F5F5F7")
    readonly property color amber: resolveAccent("amber", "#FF9F0A")
    readonly property color critical: resolveAccent("critical", "#FF453A")
    readonly property color positive: resolveAccent("positive", "#30D158")
    readonly property color connectivity: resolveAccent("connectivity", "#0A84FF")
    readonly property color toggleActiveBlue: connectivity
    readonly property color telemetry: resolveAccent("telemetry", "#64D2FF")
    readonly property color focus: resolveAccent("focus", "#BF5AF2")
    readonly property color security: resolveAccent("security", "#5E5CE6")
    readonly property color gpuGreen: resolveAccent("gpuGreen", "#76B900")
    readonly property color memoryIndigo: resolveAccent("memoryIndigo", "#7D7AFF")
    readonly property color diskTeal: resolveAccent("diskTeal", "#66D4CF")
    readonly property color airplaneOrange: resolveAccent("airplaneOrange", "#FFB340")
    readonly property color autoRotateBlue: toggleActiveBlue
    readonly property color timerOrange: resolveAccent("timerOrange", "#FFB340")
    readonly property color countdownBlue: resolveAccent("countdownBlue", "#5AC8FA")
    readonly property color githubGreen: resolveAccent("githubGreen", "#39D353")
    readonly property color mutedGrey: resolveAccent("mutedGrey", "#8E8E93")
    readonly property color btDeviceGrey: resolveAccent("btDeviceGrey", "#AEAEB2")
    readonly property color weatherBlue: resolveAccent("weatherBlue", "#5AC8FA")
    readonly property color issTurquoise: resolveAccent("issTurquoise", "#5CFCEB")
    readonly property color googleBlue: resolveAccent("googleBlue", "#4285F4")
    readonly property color packagePurple: resolveAccent("packagePurple", "#BF5AF2")
    readonly property color flightSkyBlue: resolveAccent("flightSkyBlue", "#5AC8FA")
    readonly property color cryptoOrange: resolveAccent("cryptoOrange", "#F7931A")
    readonly property color stocksGreen: resolveAccent("stocksGreen", "#30D158")
    readonly property color downloadYellow: resolveAccent("downloadYellow", "#FFD60A")
    readonly property color dinoSilver: resolveAccent("dinoSilver", "#E5E5EA")
    readonly property color pacmanYellow: resolveAccent("pacmanYellow", "#FFCC00")
    readonly property color tetrisCyan: resolveAccent("tetrisCyan", "#00F0F0")
    readonly property color waterBlue: resolveAccent("waterBlue", "#38BDF8")
    readonly property color buckshotRed: resolveAccent("buckshotRed", "#D9483B")
    readonly property color pomodoroRed: resolveAccent("pomodoroRed", "#FF3B30")
    readonly property color wandaOrange: resolveAccent("wandaOrange", "#FF7A29")
    readonly property color fanYellow: resolveAccent("fanYellow", "#FFD60A")
    readonly property color caffeineAmber: resolveAccent("caffeineAmber", "#FF9F0A")

    readonly property var accentPalette: ({
        neutral: neutral,
        amber: amber,
        critical: critical,
        positive: positive,
        connectivity: connectivity,
        toggleActiveBlue: toggleActiveBlue,
        telemetry: telemetry,
        focus: focus,
        security: security,
        gpuGreen: gpuGreen,
        memoryIndigo: memoryIndigo,
        diskTeal: diskTeal,
        airplaneOrange: airplaneOrange,
        autoRotateBlue: autoRotateBlue,
        timerOrange: timerOrange,
        countdownBlue: countdownBlue,
        githubGreen: githubGreen,
        mutedGrey: mutedGrey,
        btDeviceGrey: btDeviceGrey,
        weatherBlue: weatherBlue,
        issTurquoise: issTurquoise,
        googleBlue: googleBlue,
        packagePurple: packagePurple,
        flightSkyBlue: flightSkyBlue,
        cryptoOrange: cryptoOrange,
        stocksGreen: stocksGreen,
        downloadYellow: downloadYellow,
        dinoSilver: dinoSilver,
        pacmanYellow: pacmanYellow,
        tetrisCyan: tetrisCyan,
        waterBlue: waterBlue,
        buckshotRed: buckshotRed,
        pomodoroRed: pomodoroRed,
        wandaOrange: wandaOrange,
        fanYellow: fanYellow,
        caffeineAmber: caffeineAmber,
        systemAccent: systemAccent
    })

    // Layer 3 Helper: Translucent Accent Tint
    function accentSurface(accentColor, alpha) {
        const c = Qt.color(accentColor);
        const a = (alpha === undefined || alpha === null) ? 0.18 : alpha;
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function accentByToken(tokenName) {
        if (tokenName && accentPalette[tokenName] !== undefined) {
            return accentPalette[tokenName];
        }
        return neutral;
    }

    // Typography (live-bound to SettingsService / Settings uiFont & monoFont with built-in fallbacks)
    readonly property string defaultFontFamily: Settings.fontFamily || "JetBrainsMono Nerd Font"
    readonly property string defaultMonoFontFamily: "JetBrainsMono Nerd Font"
    readonly property string fontFamily: (Settings.uiFont && Settings.uiFont.trim().length > 0)
        ? Settings.uiFont.trim()
        : defaultFontFamily
    readonly property string monoFontFamily: (Settings.monoFont && Settings.monoFont.trim().length > 0)
        ? Settings.monoFont.trim()
        : defaultMonoFontFamily
    readonly property real textScale: {
        const ts = Settings.accessibility ? Number(Settings.accessibility.textScale) : 1.0;
        return (!isNaN(ts) && isFinite(ts) && ts >= 0.85 && ts <= 1.35) ? ts : 1.0;
    }
    readonly property bool focusRingEnabled: !!(Settings.accessibility && Settings.accessibility.focusRing === true)
    readonly property color focusRingColor: toggleActiveBlue

    function scaledFont(basePx) {
        return Math.max(9, Math.round(Number(basePx) * textScale));
    }

    readonly property int fontXs: scaledFont(10)
    readonly property int fontSm: scaledFont(12)
    readonly property int fontMd: scaledFont(14)
    readonly property int fontLg: scaledFont(18)
    readonly property var fontSize: ({
        xs: fontXs,
        sm: fontSm,
        md: fontMd,
        lg: fontLg
    })

    // Standardized Island Stage Dimensions (shared by all standard islands unless exempted)
    readonly property int islandMinimalSize: 32
    readonly property int islandExtendedWidth: 260
    readonly property int islandExtendedHeight: 110
    readonly property int islandExpandedWidth: 320
    readonly property int islandExpandedHeight: 192

    // Geometry & Motion (live-bound to Settings)
    function scaledDuration(baseMs) {
        if (Settings.reduceMotion) {
            return Math.min(30, Math.max(0, Math.round(baseMs * 0.12)));
        }
        return Math.max(0, Math.round(baseMs * Settings.animSpeed));
    }

    readonly property int minimalSize: islandMinimalSize
    readonly property int pillPadding: 5
    readonly property int slotSpacing: 6
    readonly property int radiusFull: 999
    readonly property int pillRadius: Settings.pillRadius
    readonly property int radiusExpanded: Settings.pillRadius
    readonly property int radiusShade: Math.max(16, Settings.pillRadius + 2)
    readonly property int windowRadius: Settings.windowRadius
    readonly property int windowBorderWidth: Settings.windowBorderWidth
    readonly property int animDuration: scaledDuration(260)
    readonly property int animFast: scaledDuration(160)
    readonly property int easingSmooth: Easing.OutCubic
    readonly property int easingSpring: Easing.OutBack
    readonly property real easingOvershoot: 0.6
}
