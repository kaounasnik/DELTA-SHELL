pragma Singleton

import QtQuick
import Quickshell
import "."

Singleton {
    id: theme

    // Layer 1: Monochrome Neutral Surfaces
    readonly property color bgPill: "#000000"
    readonly property color borderHairline: Qt.rgba(1, 1, 1, 0.12)
    readonly property color textPrimary: Qt.rgba(1, 1, 1, 0.95)
    readonly property color textMuted: Qt.rgba(1, 1, 1, 0.55)
    readonly property color tileOffBg: Qt.rgba(1, 1, 1, 0.06)
    readonly property color tileOffIcon: Qt.rgba(1, 1, 1, 0.35)

    // Translucent Frosted-Glass Control Shade & Launcher Tokens (live-bound to Settings)
    readonly property color shadeBg: Qt.rgba(0.05, 0.05, 0.07, Settings.shadeOpacity)
    readonly property color shadeBorder: Qt.rgba(1, 1, 1, 0.14)

    // Global User-Configurable System Accent (live-bound to Settings)
    readonly property color systemAccent: (Settings.systemAccent && Settings.systemAccent.trim().length > 0)
        ? Settings.systemAccent.trim()
        : "#F5F5F7"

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

    readonly property color neutral: resolveAccent("neutral", "#F5F5F7")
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

    // Typography (live-bound to Settings)
    readonly property string fontFamily: Settings.fontFamily || "JetBrainsMono Nerd Font"
    readonly property int fontXs: 10
    readonly property int fontSm: 12
    readonly property int fontMd: 14
    readonly property int fontLg: 18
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
