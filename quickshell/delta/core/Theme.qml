pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: theme

    // Layer 1: Monochrome Neutral Surfaces
    readonly property color bgPill: "#000000"
    readonly property color borderHairline: Qt.rgba(1, 1, 1, 0.12)
    readonly property color textPrimary: Qt.rgba(1, 1, 1, 0.95)
    readonly property color textMuted: Qt.rgba(1, 1, 1, 0.55)
    readonly property color tileOffBg: Qt.rgba(1, 1, 1, 0.06)
    readonly property color tileOffIcon: Qt.rgba(1, 1, 1, 0.35)

    // Layer 2: 8 OKLCH-Balanced Semantic Dark-Mode Accents
    readonly property color neutral: "#F5F5F7"
    readonly property color amber: "#FF9F0A"
    readonly property color critical: "#FF453A"
    readonly property color positive: "#30D158"
    readonly property color connectivity: "#0A84FF"
    readonly property color telemetry: "#64D2FF"
    readonly property color focus: "#BF5AF2"
    readonly property color security: "#5E5CE6"

    readonly property var accentPalette: ({
        neutral: neutral,
        amber: amber,
        critical: critical,
        positive: positive,
        connectivity: connectivity,
        telemetry: telemetry,
        focus: focus,
        security: security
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

    // Typography
    readonly property string fontFamily: "JetBrainsMono Nerd Font"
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

    // Geometry & Motion
    readonly property int minimalSize: 32
    readonly property int pillPadding: 6
    readonly property int slotSpacing: 6
    readonly property int radiusFull: 999
    readonly property int radiusExpanded: 24
    readonly property int animDuration: 260
    readonly property int animFast: 160
    readonly property int easingSmooth: Easing.OutCubic
    readonly property int easingSpring: Easing.OutBack
    readonly property real easingOvershoot: 0.6
}
