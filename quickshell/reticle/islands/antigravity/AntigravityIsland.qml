import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: agyIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.googleBlue
    readonly property color dynamicAccent: accent
    readonly property url logoUrl: Qt.resolvedUrl("../../assets/antigravity.png")
    readonly property bool hasData: AntigravityService.hasData
    readonly property bool isLoading: AntigravityService.loading
    readonly property int headlinePct: AntigravityService.primaryRemainingPct
    readonly property bool isCritical: hasData && headlinePct >= 0 && headlinePct < 15

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 356;
        if (stage === "extended") return 296;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 240;
        if (stage === "extended") return 124;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Antigravity PNG + subtle Google-gradient ring)
    // =========================================================================
    Item {
        id: minimalView
        visible: agyIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        // Smooth animated 4-color Google-gradient quota ring
        Canvas {
            id: googleRingCanvas
            anchors.fill: parent
            antialiasing: true
            renderTarget: Canvas.FramebufferObject
            renderStrategy: Canvas.Cooperative

            property real animatedFraction: agyIsland.hasData
                ? Math.max(0.0, Math.min(1.0, agyIsland.headlinePct / 100.0))
                : 0.0
            property bool criticalMode: agyIsland.isCritical

            Behavior on animatedFraction {
                NumberAnimation {
                    duration: Theme.scaledDuration(260)
                    easing.type: Easing.OutExpo
                }
            }

            onAnimatedFractionChanged: requestPaint()
            onCriticalModeChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            Component.onCompleted: requestPaint()

            function lerpColor(t) {
                if (criticalMode) {
                    return "#FF453A";
                }
                // 4-color Google Gradient: #4285F4 -> #EA4335 -> #FBBC05 -> #34A853
                const stops = [
                    [66, 133, 244],  // #4285F4 Google Blue
                    [234, 67, 53],   // #EA4335 Google Red
                    [251, 188, 5],   // #FBBC05 Google Yellow
                    [52, 168, 83],   // #34A853 Google Green
                    [66, 133, 244]   // Seamless wrap back to Blue
                ];
                const u = Math.max(0.0, Math.min(1.0, t)) * 4.0;
                const i = Math.min(3, Math.floor(u));
                const f = u - i;
                const a = stops[i];
                const b = stops[i + 1];
                const r = Math.round(a[0] + (b[0] - a[0]) * f);
                const g = Math.round(a[1] + (b[1] - a[1]) * f);
                const bl = Math.round(a[2] + (b[2] - a[2]) * f);
                return "rgb(" + r + "," + g + "," + bl + ")";
            }

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                if (w <= 4 || h <= 4) {
                    return;
                }
                ctx.clearRect(0, 0, w, h);

                const cx = w * 0.5;
                const cy = h * 0.5;
                const strokeW = 2.1;
                const radius = Math.min(w, h) * 0.5 - strokeW * 0.5 - 0.5;

                // Subtle neutral recessed ring track
                ctx.beginPath();
                ctx.arc(cx, cy, radius, 0, Math.PI * 2, false);
                ctx.strokeStyle = "rgba(255, 255, 255, 0.12)";
                ctx.lineWidth = strokeW;
                ctx.stroke();

                if (animatedFraction <= 0.005) {
                    return;
                }

                const startAngle = -Math.PI * 0.5;
                const totalSweep = Math.PI * 2.0 * Math.min(0.999, animatedFraction);
                const steps = Math.max(12, Math.round(56 * animatedFraction));
                const stepAngle = totalSweep / steps;

                ctx.lineWidth = strokeW;
                ctx.lineCap = "round";

                for (let s = 0; s < steps; ++s) {
                    const a0 = startAngle + s * stepAngle;
                    const a1 = a0 + stepAngle + 0.025;
                    const t = (s + 0.5) / 56.0;
                    ctx.beginPath();
                    ctx.arc(cx, cy, radius, a0, Math.min(startAngle + totalSweep, a1), false);
                    ctx.strokeStyle = lerpColor(t);
                    ctx.stroke();
                }
            }
        }

        // Optically centered 20x20 Antigravity PNG logo (with vector fallback)
        AntigravityLogo {
            anchors.centerIn: parent
            iconSize: 19
            sourceUrl: agyIsland.logoUrl
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 296x124, Logo Halo + Google Gradient Quota Bars)
    // =========================================================================
    RowLayout {
        id: extendedView
        visible: agyIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        // Left: Prominent 44x44 logo over quiet frosted halo
        Rectangle {
            Layout.preferredWidth: 58
            Layout.preferredHeight: 58
            Layout.alignment: Qt.AlignVCenter
            radius: 29
            color: Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            AntigravityLogo {
                anchors.centerIn: parent
                iconSize: 44
                sourceUrl: agyIsland.logoUrl
            }
        }

        // Right: Header + horizontal remaining token loading bars
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Header row: "Antigravity" + live refresh timestamp / spinner
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: "Antigravity"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                IconGlyph {
                    visible: agyIsland.isLoading
                    glyph: "\uf021"
                    color: agyIsland.accent
                    size: 10

                    RotationAnimator on rotation {
                        running: agyIsland.isLoading && agyIsland.stage === "extended"
                        from: 0
                        to: 360
                        duration: 950
                        loops: Animation.Infinite
                    }
                }

                Text {
                    visible: !agyIsland.isLoading
                    text: AntigravityService.lastUpdatedText
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            // Active window bars (e.g., 5h & Weekly)
            ColumnLayout {
                visible: agyIsland.hasData
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: AntigravityService.summaryQuotas

                    delegate: ColumnLayout {
                        required property var modelData
                        readonly property int pct: Math.max(0, Math.min(100, Number(modelData.remainingPct) || 0))
                        readonly property bool low: pct < 15

                        Layout.fillWidth: true
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: modelData.label || ""
                                color: "#D1D1D6"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            Text {
                                text: pct + "%"
                                color: low ? Theme.critical : "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        GoogleQuotaBar {
                            Layout.fillWidth: true
                            percentage: pct
                        }
                    }
                }
            }

            // Calm fallback when unauthenticated / loading / unavailable
            Item {
                visible: !agyIsland.hasData
                Layout.fillWidth: true
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    spacing: 3

                    Text {
                        Layout.fillWidth: true
                        text: {
                            if (agyIsland.isLoading) return "Checking quota...";
                            if (AntigravityService.status === "unauthenticated") return "Sign in required";
                            return "Quota unavailable";
                        }
                        color: "#D1D1D6"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: AntigravityService.status === "unauthenticated"
                            ? "Run 'agy login' to connect"
                            : "Click to inspect or retry"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            Item {
                visible: agyIsland.hasData
                Layout.fillHeight: true
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (356x240 — All Model Groups & Windows)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: agyIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 6
        anchors.bottomMargin: 10
        spacing: 10

        // Header: 36x36 logo + "Antigravity Quota" + status badge + manual Refresh button
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 22
                color: Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                AntigravityLogo {
                    anchors.centerIn: parent
                    iconSize: 34
                    sourceUrl: agyIsland.logoUrl
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: "Antigravity Quota"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.preferredWidth: statusBadgeText.implicitWidth + 12
                        Layout.preferredHeight: 16
                        radius: 8
                        color: {
                            if (agyIsland.hasData) {
                                return agyIsland.isCritical
                                    ? Theme.accentSurface(Theme.critical, 0.22)
                                    : Theme.accentSurface("#34A853", 0.20);
                            }
                            if (AntigravityService.status === "unauthenticated") {
                                return Theme.accentSurface("#FBBC05", 0.20);
                            }
                            return Qt.rgba(1, 1, 1, 0.08);
                        }
                        antialiasing: true

                        Text {
                            id: statusBadgeText
                            anchors.centerIn: parent
                            text: {
                                if (agyIsland.isLoading && !agyIsland.hasData) return "Syncing";
                                if (agyIsland.hasData) return agyIsland.isCritical ? "Low Quota" : "Live";
                                if (AntigravityService.status === "unauthenticated") return "Sign In";
                                return "Offline";
                            }
                            color: {
                                if (agyIsland.hasData) return agyIsland.isCritical ? Theme.critical : "#34A853";
                                if (AntigravityService.status === "unauthenticated") return "#FBBC05";
                                return "#8E8E93";
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: AntigravityService.lastUpdatedText
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            // Frosted circular manual Refresh button (Apple HIG fill elevation, zero colored border)
            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: refreshArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.14)
                    : (refreshArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                scale: refreshArea.pressed ? 0.94 : (refreshArea.containsMouse ? 1.04 : 1.0)
                antialiasing: true

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(150)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.scaledDuration(120)
                        easing.type: Easing.OutCubic
                    }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf021"
                    color: agyIsland.isLoading ? agyIsland.accent : "#F5F5F7"
                    size: 12

                    RotationAnimator on rotation {
                        running: agyIsland.isLoading && agyIsland.stage === "expanded"
                        from: 0
                        to: 360
                        duration: 950
                        loops: Animation.Infinite
                    }
                }

                MouseArea {
                    id: refreshArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AntigravityService.refresh()
                }
            }
        }

        // Whisper-thin hairline separator
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Scrollable list of all model-group & window quota bars
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ListView {
                id: quotaListView
                visible: agyIsland.hasData
                anchors.fill: parent
                anchors.rightMargin: contentHeight > height + 1 ? 6 : 0
                clip: true
                spacing: 12
                boundsBehavior: Flickable.StopAtBounds
                model: AntigravityService.quotas

                delegate: ColumnLayout {
                    required property var modelData
                    readonly property int pct: Math.max(0, Math.min(100, Number(modelData.remainingPct) || 0))
                    readonly property bool low: pct < 15
                    readonly property string resetText: {
                        const r = String(modelData.resetIn || "").trim();
                        if (r.length > 0) return "Resets in " + r;
                        if (pct >= 100) return "Full";
                        return "";
                    }

                    width: quotaListView.width
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: modelData.label || ""
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: pct + "% left"
                            color: low ? Theme.critical : "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    GoogleQuotaBar {
                        Layout.fillWidth: true
                        percentage: pct
                    }

                    RowLayout {
                        visible: resetText.length > 0
                        Layout.fillWidth: true

                        Item {
                            Layout.fillWidth: true
                        }

                        Text {
                            text: resetText
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // Minimal scroll thumb when list overflows
            Rectangle {
                visible: quotaListView.visible && quotaListView.contentHeight > quotaListView.height + 1
                anchors.right: parent.right
                width: 2
                radius: 1
                y: Math.round(quotaListView.visibleArea.yPosition * parent.height)
                height: Math.max(20, Math.round(quotaListView.visibleArea.heightRatio * parent.height))
                color: Qt.rgba(1, 1, 1, 0.24)
            }

            // Empty / Unauthenticated / Offline State
            ColumnLayout {
                visible: !agyIsland.hasData
                anchors.centerIn: parent
                width: Math.min(parent.width - 16, 260)
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: {
                        if (agyIsland.isLoading) return "Fetching Antigravity quota...";
                        if (AntigravityService.status === "unauthenticated") {
                            return "Run 'agy login' to connect";
                        }
                        return "Antigravity CLI unavailable";
                    }
                    color: "#D1D1D6"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Text {
                    visible: !agyIsland.isLoading
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: AntigravityService.status === "unauthenticated"
                        ? "Sign in via terminal, then tap refresh."
                        : "Verify 'agy' is installed on PATH and retry."
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    textFormat: Text.PlainText
                }

                Rectangle {
                    visible: !agyIsland.isLoading
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: retryLabel.implicitWidth + 24
                    Layout.preferredHeight: 28
                    radius: 14
                    color: retryArea.pressed
                        ? Qt.darker(agyIsland.accent, 1.1)
                        : (retryArea.containsMouse ? Qt.lighter(agyIsland.accent, 1.08) : agyIsland.accent)
                    scale: retryArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: retryLabel
                        anchors.centerIn: parent
                        text: "Retry"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: retryArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: AntigravityService.refresh()
                    }
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE GOOGLE GRADIENT HORIZONTAL QUOTA BAR (7px PILL TRACK)
    // =========================================================================
    component GoogleQuotaBar: Rectangle {
        id: barTrack

        property int percentage: 0
        readonly property real clampedFraction: Math.max(0.0, Math.min(1.0, percentage / 100.0))
        readonly property bool isLow: percentage < 15
        readonly property real fillWidth: clampedFraction <= 0.001
            ? 0
            : Math.max(barTrack.height, Math.round(barTrack.width * clampedFraction))

        Layout.preferredHeight: 7
        implicitHeight: 7
        radius: 3.5
        color: Qt.rgba(1, 1, 1, 0.10)
        antialiasing: true

        // Rounded horizontal 4-color Google gradient pill (#4285F4 -> #34A853 -> #FBBC05 -> #EA4335)
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: barTrack.fillWidth
            radius: barTrack.radius
            opacity: barTrack.isLow ? 0.0 : 1.0
            antialiasing: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(280)
                    easing.type: Easing.OutExpo
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.scaledDuration(200)
                    easing.type: Easing.OutCubic
                }
            }

            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "#4285F4" }
                GradientStop { position: 0.36; color: "#34A853" }
                GradientStop { position: 0.70; color: "#FBBC05" }
                GradientStop { position: 1.00; color: "#EA4335" }
            }
        }

        // Smooth critical shift (< 15%) to Apple Critical Red (#FF453A)
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: barTrack.fillWidth
            radius: barTrack.radius
            color: Theme.critical
            opacity: barTrack.isLow ? 1.0 : 0.0
            antialiasing: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(280)
                    easing.type: Easing.OutExpo
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.scaledDuration(200)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
}
