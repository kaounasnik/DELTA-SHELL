import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: fanIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property int dockedMinimalWidth: 32
    readonly property color accent: Theme.fanYellow
    readonly property color highAccent: Theme.amber
    readonly property color idleIconColor: "#B89F20"

    readonly property bool hasFans: FanService.hasFans
    readonly property int pct: FanService.primaryPercent
    readonly property int rpm: FanService.primaryRpm
    readonly property bool spinning: hasFans && rpm > 0
    readonly property bool highLoad: pct >= 75
    readonly property color liveAccent: highLoad ? highAccent : accent
    readonly property color liveGlyphColor: spinning ? liveAccent : idleIconColor
    readonly property bool multiFan: FanService.fans.length > 1

    readonly property int extendedWidth: 328
    readonly property int extendedHeight: {
        if (!hasFans || !multiFan) {
            return 136;
        }
        const extraRows = Math.ceil(FanService.fans.length / 2);
        return 118 + extraRows * 22;
    }

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : extendedWidth
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : extendedHeight

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Yellow RingProgress + Centered 20x20 FanGlyph)
    // =========================================================================
    Item {
        id: minimalView
        visible: fanIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: fanIsland.pct / 100.0
            accentColor: fanIsland.liveAccent
            trackColor: Qt.rgba(1.0, 0.839, 0.039, 0.18)
            strokeWidth: 2.0
        }

        FanGlyph {
            anchors.centerIn: parent
            iconSize: 20
            iconColor: fanIsland.liveGlyphColor
            spinning: minimalView.visible && fanIsland.spinning
            percent: fanIsland.pct

            Behavior on iconColor {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — Yellow Fan Telemetry Card, #000000)
    // =========================================================================
    Item {
        id: extendedView
        visible: fanIsland.stage !== "minimal"
        anchors.fill: parent

        // Clean fallback state when no fan hardware sensor is detected
        RowLayout {
            visible: !fanIsland.hasFans
            anchors.centerIn: parent
            spacing: 14

            Item {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44

                Rectangle {
                    anchors.fill: parent
                    radius: 22
                    color: Qt.rgba(1.0, 0.839, 0.039, 0.10)
                    antialiasing: true
                }

                FanGlyph {
                    anchors.centerIn: parent
                    iconSize: 24
                    iconColor: fanIsland.idleIconColor
                    spinning: false
                }
            }

            ColumnLayout {
                spacing: 2

                Text {
                    text: "No Fan Sensor Detected"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    text: "No hwmon or ACPI fan telemetry exposed"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    textFormat: Text.PlainText
                }
            }
        }

        // Main Telemetry Card
        ColumnLayout {
            visible: fanIsland.hasFans
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 10

            // Hero Split Row
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14

                // Left (64x64): 270° radial yellow arc gauge + centered spinning FanGlyph
                Item {
                    id: gaugeBox
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    Layout.alignment: Qt.AlignVCenter

                    property real animatedFraction: Math.max(0.0, Math.min(1.0, fanIsland.pct / 100.0))
                    Behavior on animatedFraction {
                        NumberAnimation {
                            duration: Theme.scaledDuration(220)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        // Track arc (270° open at bottom)
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: Qt.rgba(1.0, 0.839, 0.039, 0.16)
                            strokeWidth: 5.0
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: 32
                                centerY: 32
                                radiusX: 28
                                radiusY: 28
                                startAngle: 135
                                sweepAngle: 270
                            }
                        }

                        // Active luminous yellow -> amber sweep arc
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: gaugeBox.animatedFraction > 0.005 ? fanIsland.liveAccent : "transparent"
                            strokeWidth: 5.0
                            capStyle: ShapePath.RoundCap

                            PathAngleArc {
                                centerX: 32
                                centerY: 32
                                radiusX: 28
                                radiusY: 28
                                startAngle: 135
                                sweepAngle: Math.max(1.0, gaugeBox.animatedFraction * 270.0)
                            }
                        }
                    }

                    FanGlyph {
                        anchors.centerIn: parent
                        iconSize: 28
                        iconColor: fanIsland.liveGlyphColor
                        spinning: extendedView.visible && fanIsland.spinning
                        percent: fanIsland.pct

                        Behavior on iconColor {
                            ColorAnimation {
                                duration: Theme.scaledDuration(180)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // Right: Header + Hero % / RPM + Horizontal Usage Bar
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    // Top: "Cooling Fan" + subtle status pill
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "Cooling Fan"
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            Layout.preferredWidth: statusPillLabel.implicitWidth + 14
                            Layout.preferredHeight: 20
                            radius: 10
                            color: fanIsland.spinning
                                ? Theme.accentSurface(fanIsland.liveAccent, 0.18)
                                : Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            Text {
                                id: statusPillLabel
                                anchors.centerIn: parent
                                text: FanService.statusBadge
                                color: fanIsland.spinning ? fanIsland.liveAccent : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    // Center hero metric: Large crisp tabular % + RPM readout (or calm stopped state)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: fanIsland.pct + "%"
                            color: fanIsland.spinning ? fanIsland.liveAccent : fanIsland.idleIconColor
                            font.family: Theme.fontFamily
                            font.pixelSize: 28
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            renderType: Text.NativeRendering
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignBaseline
                            text: fanIsland.spinning
                                ? (FanService.formatRpm(fanIsland.rpm) + " RPM")
                                : "Fan Stopped · 0 RPM"
                            color: fanIsland.spinning ? "#AEAEB2" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: fanIsland.spinning ? 13 : 11
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    // Sleek horizontal yellow gradient usage bar
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Qt.rgba(1.0, 0.839, 0.039, 0.14)
                        clip: true
                        antialiasing: true

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: fanIsland.pct > 0
                                ? Math.max(6, Math.round(parent.width * (fanIsland.pct / 100.0)))
                                : 0
                            radius: 3
                            antialiasing: true

                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#FFD60A" }
                                GradientStop { position: 1.0; color: fanIsland.highLoad ? "#FF9F0A" : "#FFE047" }
                            }

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(220)
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }

            // Hairline divider (multi-fan only)
            Rectangle {
                visible: fanIsland.multiFan
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // Compact 2-column multi-fan readout strip
            GridLayout {
                visible: fanIsland.multiFan
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 4

                Repeater {
                    model: FanService.fans

                    delegate: RowLayout {
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: (modelData.label || ("FAN " + (index + 1))).toUpperCase() + ":"
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: FanService.formatRpm(modelData.rpm) + " RPM (" + modelData.percent + "%)"
                            color: modelData.rpm > 0 ? "#F5F5F7" : "#6E6E73"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }
}
