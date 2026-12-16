import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: batteryIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property int pct: PowerService.percentage
    readonly property real pctNorm: PowerService.percentageNorm
    readonly property bool isPluggedIn: PowerService.isPluggedIn
    readonly property bool isCharging: PowerService.isCharging
    readonly property bool showBolt: isCharging || isPluggedIn
    readonly property string chargingTier: PowerService.chargingTier
    readonly property bool isFastCharge: chargingTier === "fast"
    readonly property string estimateText: PowerService.timeEstimateText
    readonly property string activeMode: PowerService.powerMode

    // Dynamic tier-aware accent (picked up by IslandChrome via dynamicAccent)
    readonly property color tierColor: {
        if (chargingTier === "fast") return "#5CFCEB";
        if (chargingTier === "standard") return Theme.positive;
        if (chargingTier === "trickle") return "#FFD60A";
        if (chargingTier === "ac_idle") return Theme.mutedGrey;
        return Theme.positive;
    }
    readonly property color dynamicAccent: isFastCharge ? "#5CFCEB" : Theme.positive
    readonly property color accent: dynamicAccent

    readonly property string tierBadgeLabel: {
        if (chargingTier === "fast") return "FAST CHARGE";
        if (chargingTier === "standard") return "CHARGING";
        if (chargingTier === "trickle") return "TRICKLE";
        if (chargingTier === "ac_idle") return PowerService.isFull ? "FULL" : "AC IDLE";
        return "";
    }

    readonly property color tierBadgeColor: {
        if (chargingTier === "ac_idle" && PowerService.isFull) return Theme.positive;
        return tierColor;
    }

    readonly property string extendedFooterLeft: {
        if (chargingTier === "ac_idle") {
            if (PowerService.adapterMaxWatts > 0.1) {
                return Math.round(PowerService.adapterMaxWatts) + "W PD · " + (PowerService.isFull ? "Full" : "AC Idle");
            }
            return PowerService.isFull ? "0.0 W · Full" : "Plugged In · AC";
        }
        return estimateText;
    }

    readonly property string extendedFooterRight: {
        if (!isPluggedIn) {
            return "";
        }
        if (PowerService.adapterMaxWatts > 0.1 && chargingTier !== "ac_idle") {
            return Math.round(PowerService.adapterMaxWatts) + "W PD";
        }
        return activeMode;
    }

    readonly property string heroTimeLeftValue: {
        if (PowerService.isFull) return "Full";
        if (isCharging && PowerService.batteryDev && Number(PowerService.batteryDev.timeToFull) > 0) {
            return PowerService.formatDuration(Number(PowerService.batteryDev.timeToFull));
        }
        if (chargingTier === "ac_idle") return "AC Hold";
        return "Est…";
    }

    // Zero idle polling: register for live 2s wattage refresh strictly while extended/expanded/hot is visible
    readonly property bool wantsLiveWatts: visible && (stage === "extended" || stage === "expanded")
    property bool _wattageRegistered: false

    function _syncWattageRegistration() {
        if (wantsLiveWatts && !_wattageRegistered) {
            _wattageRegistered = true;
            PowerService.registerWattageViewer();
        } else if (!wantsLiveWatts && _wattageRegistered) {
            _wattageRegistered = false;
            PowerService.unregisterWattageViewer();
        }
    }

    onWantsLiveWattsChanged: _syncWattageRegistration()
    Component.onCompleted: _syncWattageRegistration()
    Component.onDestruction: {
        if (_wattageRegistered) {
            _wattageRegistered = false;
            PowerService.unregisterWattageViewer();
        }
    }

    readonly property var powerModes: [
        { id: "STRADA", label: "STRADA" },
        { id: "SPORT", label: "SPORT" },
        { id: "CORSA", label: "CORSA" }
    ]

    // Tight, proportional stage sizing with zero dead air (works cleanly in Docked & DetachedHost)
    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return isPluggedIn ? 288 : Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return Math.ceil(expandedView.implicitHeight + 24);
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    // Reusable vector battery body + high-contrast white/black-outlined charging bolt at z: 10
    component VectorBatteryIcon: Item {
        id: batVec

        property real level: 1.0
        property bool showBolt: false
        property color accentColor: Theme.positive
        property real bodyWidth: 16
        property real bodyHeight: 9

        readonly property real capW: Math.max(1.6, bodyWidth * 0.11)
        readonly property real capH: bodyHeight * 0.44
        readonly property real strokeW: Math.max(1.2, bodyHeight * 0.13)

        implicitWidth: bodyWidth + capW + 1.5
        implicitHeight: Math.ceil(bodyHeight * 1.65)

        // Outer battery shell
        Rectangle {
            id: shell
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            z: 1
            width: batVec.bodyWidth
            height: batVec.bodyHeight
            radius: Math.max(2, batVec.bodyHeight * 0.24)
            color: "transparent"
            border.width: batVec.strokeW
            border.color: batVec.accentColor
            antialiasing: true

            // Dynamic charge fill
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: Math.max(1.8, batVec.strokeW + 0.6)
                width: Math.max(0, (parent.width - anchors.margins * 2) * Math.max(0, Math.min(1, batVec.level)))
                radius: Math.max(1, (height / 2) * 0.45)
                color: batVec.accentColor
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(180)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // Positive terminal nub
        Rectangle {
            anchors.left: shell.right
            anchors.leftMargin: 1
            anchors.verticalCenter: shell.verticalCenter
            z: 1
            width: batVec.capW
            height: batVec.capH
            radius: width / 2
            color: batVec.accentColor
            antialiasing: true
        }

        // High-contrast lightning bolt cutting cleanly through battery center at z: 10
        Shape {
            visible: batVec.showBolt
            anchors.centerIn: shell
            z: 10
            width: Math.max(10, batVec.bodyHeight * 1.32)
            height: Math.max(14, batVec.bodyHeight * 1.65)
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Crisp #000000 backing/outline so bolt slices unmistakably through green fill & dark bg
            ShapePath {
                fillColor: "#000000"
                strokeColor: "#000000"
                strokeWidth: Math.max(2.2, batVec.bodyHeight * 0.24)
                joinStyle: ShapePath.MiterJoin

                startX: width * 0.58; startY: height * 0.02
                PathLine { x: width * 0.14; y: height * 0.54 }
                PathLine { x: width * 0.48; y: height * 0.54 }
                PathLine { x: width * 0.36; y: height * 0.98 }
                PathLine { x: width * 0.86; y: height * 0.44 }
                PathLine { x: width * 0.52; y: height * 0.44 }
                PathLine { x: width * 0.58; y: height * 0.02 }
            }

            // Pure #FFFFFF foreground lightning bolt
            ShapePath {
                fillColor: "#FFFFFF"
                strokeColor: "transparent"
                strokeWidth: 0

                startX: width * 0.58; startY: height * 0.02
                PathLine { x: width * 0.14; y: height * 0.54 }
                PathLine { x: width * 0.48; y: height * 0.54 }
                PathLine { x: width * 0.36; y: height * 0.98 }
                PathLine { x: width * 0.86; y: height * 0.44 }
                PathLine { x: width * 0.52; y: height * 0.44 }
                PathLine { x: width * 0.58; y: height * 0.02 }
            }
        }
    }

    // Crisp vector double lightning bolt with breathing aqua-green halo (0% CPU when hidden)
    component DoubleBoltIcon: Item {
        id: dblBolt

        property bool animated: false
        property real iconSize: 13
        property real haloAlpha: 0.18

        implicitWidth: Math.ceil(iconSize * 1.25)
        implicitHeight: Math.ceil(iconSize)

        SequentialAnimation on haloAlpha {
            running: dblBolt.visible && dblBolt.animated
            loops: Animation.Infinite
            NumberAnimation {
                from: 0.10
                to: 0.30
                duration: 850
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                from: 0.30
                to: 0.10
                duration: 850
                easing.type: Easing.InOutSine
            }
        }

        // Subtle breathing aqua-green outer halo tucked cleanly around the vector mark
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 4
            height: parent.height + 4
            radius: height / 2
            color: Qt.rgba(92 / 255, 252 / 255, 235 / 255, dblBolt.haloAlpha)
            antialiasing: true
        }

        Shape {
            id: dblShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Trailing emerald-aqua bolt
            ShapePath {
                fillColor: "#30D158"
                strokeColor: "transparent"
                strokeWidth: 0

                startX: dblShape.width * 0.40; startY: dblShape.height * 0.04
                PathLine { x: dblShape.width * 0.04; y: dblShape.height * 0.54 }
                PathLine { x: dblShape.width * 0.28; y: dblShape.height * 0.54 }
                PathLine { x: dblShape.width * 0.18; y: dblShape.height * 0.96 }
                PathLine { x: dblShape.width * 0.56; y: dblShape.height * 0.44 }
                PathLine { x: dblShape.width * 0.33; y: dblShape.height * 0.44 }
                PathLine { x: dblShape.width * 0.40; y: dblShape.height * 0.04 }
            }

            // Leading electric-aqua / bright bolt
            ShapePath {
                fillColor: "#5CFCEB"
                strokeColor: "transparent"
                strokeWidth: 0

                startX: dblShape.width * 0.78; startY: dblShape.height * 0.02
                PathLine { x: dblShape.width * 0.40; y: dblShape.height * 0.54 }
                PathLine { x: dblShape.width * 0.65; y: dblShape.height * 0.54 }
                PathLine { x: dblShape.width * 0.54; y: dblShape.height * 0.98 }
                PathLine { x: dblShape.width * 0.96; y: dblShape.height * 0.44 }
                PathLine { x: dblShape.width * 0.71; y: dblShape.height * 0.44 }
                PathLine { x: dblShape.width * 0.78; y: dblShape.height * 0.02 }
            }
        }
    }

    // Crisp single SF-style vector bolt
    component SingleBoltIcon: Shape {
        id: sBolt
        property color boltColor: Theme.positive

        implicitWidth: 9
        implicitHeight: 12
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: sBolt.boltColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: sBolt.width * 0.60; startY: sBolt.height * 0.03
            PathLine { x: sBolt.width * 0.12; y: sBolt.height * 0.55 }
            PathLine { x: sBolt.width * 0.48; y: sBolt.height * 0.55 }
            PathLine { x: sBolt.width * 0.36; y: sBolt.height * 0.97 }
            PathLine { x: sBolt.width * 0.88; y: sBolt.height * 0.45 }
            PathLine { x: sBolt.width * 0.52; y: sBolt.height * 0.45 }
            PathLine { x: sBolt.width * 0.60; y: sBolt.height * 0.03 }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 RingProgress + Centered Vector Battery & Bolt)
    // =========================================================================
    Item {
        id: minimalView
        visible: batteryIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: batteryIsland.pctNorm
            accentColor: batteryIsland.accent
            strokeWidth: 2.4
        }

        VectorBatteryIcon {
            anchors.centerIn: parent
            level: batteryIsland.pctNorm
            showBolt: batteryIsland.showBolt
            accentColor: batteryIsland.accent
            bodyWidth: 14
            bodyHeight: 8.5
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover & Hot Plug-In Banner)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: batteryIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            VectorBatteryIcon {
                level: batteryIsland.pctNorm
                showBolt: batteryIsland.showBolt
                accentColor: batteryIsland.accent
                bodyWidth: 32
                bodyHeight: 17
            }

            Text {
                text: batteryIsland.pct + "%"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 21
                font.weight: Font.Bold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Item { Layout.fillWidth: true }

            // Unplugged: quiet active power profile badge
            Text {
                visible: !batteryIsland.isPluggedIn
                text: batteryIsland.activeMode
                color: batteryIsland.accent
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }

            // Plugged in: prominent tabular wattage + FAST double-bolt pill when >= 30 W
            RowLayout {
                visible: batteryIsland.isPluggedIn
                spacing: 6

                Text {
                    text: PowerService.chargingWattsText
                    color: batteryIsland.tierColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Rectangle {
                    visible: batteryIsland.isFastCharge
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: fastExtRow.implicitWidth + 14
                    radius: 10
                    color: Theme.accentSurface("#5CFCEB", 0.16)
                    antialiasing: true

                    RowLayout {
                        id: fastExtRow
                        anchors.centerIn: parent
                        spacing: 5

                        DoubleBoltIcon {
                            iconSize: 11
                            animated: batteryIsland.isFastCharge && extendedView.visible
                        }

                        Text {
                            text: "FAST"
                            color: "#5CFCEB"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }

        // Kinetic Plasma Conduit (replaces static bar seamlessly across all states)
        ChargingFluxVisual {
            Layout.fillWidth: true
            Layout.preferredHeight: batteryIsland.isPluggedIn ? 10 : 8
            compact: true
            level: batteryIsland.pctNorm
            chargingWatts: PowerService.chargingWatts
            chargingTier: batteryIsland.chargingTier
            isCharging: batteryIsland.isCharging
            batteryColor: Theme.positive
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: batteryIsland.extendedFooterLeft
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                visible: batteryIsland.extendedFooterRight.length > 0
                text: batteryIsland.extendedFooterRight
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Tight Vertical Rhythm — Zero Dead Space)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: batteryIsland.stage === "expanded"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        spacing: 12

        // 1. Top row: larger battery icon (with bolt) + bold percentage + status/time readout
        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            VectorBatteryIcon {
                level: batteryIsland.pctNorm
                showBolt: batteryIsland.showBolt
                accentColor: batteryIsland.accent
                bodyWidth: 42
                bodyHeight: 22
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: batteryIsland.pct + "%"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: batteryIsland.estimateText
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // 2A. Live Power Delivery Hero (strictly while plugged in; cleanly hidden on battery)
        ColumnLayout {
            visible: batteryIsland.isPluggedIn
            Layout.fillWidth: true
            spacing: 10

            // Single whisper-thin hairline separator (zero nested card boxes)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // Hero Wattage Readout + Tier Status Pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: PowerService.chargingWattsText
                    color: batteryIsland.tierColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: tierPillRow.implicitWidth + 16
                    radius: 12
                    color: Theme.accentSurface(batteryIsland.tierBadgeColor, 0.16)
                    antialiasing: true

                    RowLayout {
                        id: tierPillRow
                        anchors.centerIn: parent
                        spacing: 5

                        DoubleBoltIcon {
                            visible: batteryIsland.isFastCharge
                            iconSize: 12
                            animated: batteryIsland.isFastCharge && expandedView.visible
                        }

                        SingleBoltIcon {
                            visible: batteryIsland.chargingTier === "standard" || batteryIsland.chargingTier === "trickle"
                            boltColor: batteryIsland.tierBadgeColor
                        }

                        Rectangle {
                            visible: batteryIsland.chargingTier === "ac_idle"
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: batteryIsland.tierBadgeColor
                            antialiasing: true
                        }

                        Text {
                            text: batteryIsland.tierBadgeLabel
                            color: batteryIsland.tierBadgeColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            // Full-width Kinetic Plasma Conduit
            ChargingFluxVisual {
                Layout.fillWidth: true
                Layout.preferredHeight: 14
                compact: false
                level: batteryIsland.pctNorm
                chargingWatts: PowerService.chargingWatts
                chargingTier: batteryIsland.chargingTier
                isCharging: batteryIsland.isCharging
                batteryColor: Theme.positive
            }

            // Quiet Tabular Sub-Telemetry Row (zero inner boxes)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "VOLTAGE"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: PowerService.chargingVoltageV > 0.1
                            ? (PowerService.chargingVoltageV.toFixed(1) + " V")
                            : "—"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "CURRENT"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: PowerService.chargingCurrentA > 0.005
                            ? (PowerService.chargingCurrentA.toFixed(2) + " A")
                            : "—"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: PowerService.adapterMaxWatts > 0.1 ? "ADAPTER" : "TIME LEFT"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: PowerService.adapterMaxWatts > 0.1
                            ? (Math.round(PowerService.adapterMaxWatts) + " W PD")
                            : batteryIsland.heroTimeLeftValue
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // 2B. Unplugged clean progress bar (shown strictly when on battery)
        ChargingFluxVisual {
            visible: !batteryIsland.isPluggedIn
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            compact: true
            level: batteryIsland.pctNorm
            chargingWatts: 0.0
            chargingTier: "battery"
            isCharging: false
            batteryColor: Theme.positive
        }

        // 2C. ThinkPad / Sysfs Battery Charge Cap & 1-Click "Top Up to 100% Once"
        // Auto-hidden cleanly on desktops or hardware without charge_control_*_threshold
        ColumnLayout {
            visible: PowerService.supportsChargeThresholds
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                // Compact frosted cap badge (zero colored rim, tabular numerals)
                Rectangle {
                    id: capBadge
                    readonly property int displayedCap: PowerService.topUpOnceActive
                        ? 100
                        : (PowerService.chargeLimitEnabled
                            ? (PowerService.hwChargeEndThreshold > 0 && PowerService.hwChargeEndThreshold < 100
                                ? PowerService.hwChargeEndThreshold
                                : PowerService.chargeEndThreshold)
                            : 100)

                    Layout.preferredHeight: 28
                    Layout.preferredWidth: capBadgeTxt.implicitWidth + 16
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.08)
                    antialiasing: true

                    Text {
                        id: capBadgeTxt
                        anchors.centerIn: parent
                        text: "Cap: " + capBadge.displayedCap + "%"
                        color: PowerService.topUpOnceActive
                            ? Theme.textPrimary
                            : Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item { Layout.fillWidth: true }

                // 1-Click Top Up to 100% Once / Cancel pill (Apple HIG fill elevation)
                Rectangle {
                    id: topUpPill
                    readonly property bool armed: PowerService.topUpOnceActive
                    readonly property bool busy: PowerService.powerManagerBusy

                    Layout.preferredHeight: 28
                    Layout.preferredWidth: Math.min(200, topUpRow.implicitWidth + 20)
                    radius: 14
                    scale: topUpArea.pressed ? 0.94 : 1.0
                    opacity: busy ? 0.60 : (topUpArea.pressed ? 0.90 : 1.0)
                    color: {
                        if (armed) {
                            return topUpArea.containsMouse
                                ? Qt.lighter(Theme.toggleActiveBlue, 1.08)
                                : Theme.toggleActiveBlue;
                        }
                        return topUpArea.containsMouse
                            ? Qt.rgba(1, 1, 1, 0.18)
                            : Qt.rgba(1, 1, 1, 0.10);
                    }
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.scaledDuration(100)
                            easing.type: Easing.OutCubic
                        }
                    }

                    RowLayout {
                        id: topUpRow
                        anchors.centerIn: parent
                        spacing: 5

                        SingleBoltIcon {
                            boltColor: topUpPill.armed ? "#FFFFFF" : Theme.positive
                        }

                        Text {
                            text: topUpPill.armed ? "Topping Up (100%) · Cancel" : "Top Up to 100%"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: topUpPill.armed ? Font.DemiBold : Font.Medium
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        id: topUpArea
                        anchors.fill: parent
                        enabled: !topUpPill.busy
                        hoverEnabled: true
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (PowerService.topUpOnceActive) {
                                PowerService.cancelTopUpOnce();
                            } else {
                                PowerService.startTopUpOnce();
                            }
                        }
                    }
                }
            }
        }

        // 3. Bottom: STRADA / SPORT / CORSA segmented toggle
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 19
                color: Theme.tileOffBg
                antialiasing: true

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    Repeater {
                        model: batteryIsland.powerModes

                        delegate: Rectangle {
                            id: modeSegment

                            required property var modelData
                            readonly property bool isCorsa: modelData.id === "CORSA"
                            readonly property bool enabledMode: PowerService.hasPowerProfiles
                                && (!isCorsa || PowerService.hasPerformanceProfile)
                            readonly property bool selected: batteryIsland.activeMode === modelData.id

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: height / 2
                            antialiasing: true

                            color: {
                                if (selected) {
                                    return Theme.accentSurface(batteryIsland.accent, 0.24);
                                }
                                if (enabledMode && segArea.containsMouse) {
                                    return Qt.rgba(1, 1, 1, 0.08);
                                }
                                return "transparent";
                            }
                            opacity: enabledMode ? 1.0 : 0.35

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modeSegment.modelData.label
                                color: modeSegment.selected
                                    ? batteryIsland.accent
                                    : (modeSegment.enabledMode ? Theme.textMuted : Theme.tileOffIcon)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: modeSegment.selected ? Font.Bold : Font.Medium
                                font.letterSpacing: 0.6
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: segArea
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: modeSegment.enabledMode
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: PowerService.setPowerMode(modeSegment.modelData.id)
                            }
                        }
                    }
                }
            }

            Text {
                visible: !PowerService.hasPowerProfiles || !PowerService.hasPerformanceProfile
                Layout.fillWidth: true
                text: !PowerService.hasPowerProfiles
                    ? "Power profiles daemon inactive"
                    : "CORSA unavailable on current power source"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: 9
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }
    }
}
