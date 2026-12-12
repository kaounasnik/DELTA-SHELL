import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: batteryIsland

    // Standard Delta Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.positive
    readonly property int pct: PowerService.percentage
    readonly property real pctNorm: PowerService.percentageNorm
    readonly property bool showBolt: PowerService.isCharging || PowerService.isPluggedIn
    readonly property string estimateText: PowerService.timeEstimateText
    readonly property string activeMode: PowerService.powerMode

    readonly property var powerModes: [
        { id: "STRADA", label: "STRADA" },
        { id: "SPORT", label: "SPORT" },
        { id: "CORSA", label: "CORSA" }
    ]

    // Tight, proportional stage sizing with zero dead air (works cleanly in Docked & DetachedHost)
    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return Math.ceil(expandedView.implicitHeight + 22);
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
    // STAGE 2: EXTENDED (Hover — 260x110)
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
            spacing: 12

            VectorBatteryIcon {
                level: batteryIsland.pctNorm
                showBolt: batteryIsland.showBolt
                accentColor: batteryIsland.accent
                bodyWidth: 34
                bodyHeight: 18
            }

            Text {
                text: batteryIsland.pct + "%"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.Bold
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Item { Layout.fillWidth: true }

            Text {
                text: batteryIsland.activeMode
                color: batteryIsland.accent
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 8
            radius: 4
            color: Theme.tileOffBg
            clip: true
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * batteryIsland.pctNorm)
                radius: 4
                color: batteryIsland.accent
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(200)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: batteryIsland.estimateText
            color: Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSm
            elide: Text.ElideRight
            textFormat: Text.PlainText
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
        spacing: 13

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
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: batteryIsland.estimateText
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // 2. Middle: chunky green charging progress bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            radius: 5
            color: Theme.tileOffBg
            clip: true
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * batteryIsland.pctNorm)
                radius: 5
                color: batteryIsland.accent
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(200)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // 3. Bottom: STRADA / SPORT / CORSA segmented toggle directly below bar
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: 19
                color: Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline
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
                            border.width: selected ? 1 : 0
                            border.color: selected
                                ? Theme.accentSurface(batteryIsland.accent, 0.72)
                                : "transparent"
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
