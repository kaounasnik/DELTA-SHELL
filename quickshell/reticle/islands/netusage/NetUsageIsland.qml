import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: netUsageIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.telemetry
    readonly property bool downActive: TelemetryService.netDownActive
    readonly property bool upActive: TelemetryService.netUpActive
    readonly property string downText: TelemetryService.netDownText
    readonly property string upText: TelemetryService.netUpText
    readonly property real downLevel: TelemetryService.netDownLevel
    readonly property real upLevel: TelemetryService.netUpLevel
    readonly property string ifaceName: TelemetryService.netInterface
    readonly property string sessionDown: TelemetryService.netSessionDown
    readonly property string sessionUp: TelemetryService.netSessionUp

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : Theme.islandExtendedWidth
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : 116

    // Crisp SF-style directional traffic arrow vector
    component TrafficArrowIcon: Item {
        id: arrowRoot

        property bool pointingUp: false
        property color iconColor: Theme.telemetry
        property real iconWidth: 10
        property real iconHeight: 14

        implicitWidth: iconWidth
        implicitHeight: iconHeight

        Shape {
            id: arrowShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            readonly property real w: width
            readonly property real h: height
            readonly property real strokeW: Math.max(1.6, Math.min(w, h) * 0.17)

            ShapePath {
                fillColor: "transparent"
                strokeColor: arrowRoot.iconColor
                strokeWidth: arrowShape.strokeW
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                // Vertical shaft
                startX: arrowShape.w * 0.5
                startY: arrowRoot.pointingUp ? (arrowShape.h * 0.86) : (arrowShape.h * 0.14)
                PathLine {
                    x: arrowShape.w * 0.5
                    y: arrowRoot.pointingUp ? (arrowShape.h * 0.16) : (arrowShape.h * 0.84)
                }

                // Chevron head
                PathMove {
                    x: arrowShape.w * 0.16
                    y: arrowRoot.pointingUp ? (arrowShape.h * 0.45) : (arrowShape.h * 0.55)
                }
                PathLine {
                    x: arrowShape.w * 0.5
                    y: arrowRoot.pointingUp ? (arrowShape.h * 0.14) : (arrowShape.h * 0.86)
                }
                PathLine {
                    x: arrowShape.w * 0.84
                    y: arrowRoot.pointingUp ? (arrowShape.h * 0.45) : (arrowShape.h * 0.55)
                }
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Side-by-Side Up/Down Arrows Brightening Independently)
    // =========================================================================
    Item {
        id: minimalView
        visible: netUsageIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: (netUsageIsland.downActive || netUsageIsland.upActive)
                ? Theme.accentSurface(netUsageIsland.accent, 0.12)
                : Theme.tileOffBg
            antialiasing: true

            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: 2

            TrafficArrowIcon {
                pointingUp: false
                iconWidth: 9
                iconHeight: 14
                iconColor: netUsageIsland.downActive
                    ? netUsageIsland.accent
                    : Qt.rgba(1, 1, 1, 0.36)

                Behavior on iconColor {
                    ColorAnimation { duration: Theme.animFast }
                }
            }

            TrafficArrowIcon {
                pointingUp: true
                iconWidth: 9
                iconHeight: 14
                iconColor: netUsageIsland.upActive
                    ? netUsageIsland.accent
                    : Qt.rgba(1, 1, 1, 0.36)

                Behavior on iconColor {
                    ColorAnimation { duration: Theme.animFast }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 260x116 Dual-Telemetry Layout)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: netUsageIsland.stage !== "minimal"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 13
        anchors.bottomMargin: 12
        spacing: 8

        // Download telemetry row
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                Layout.alignment: Qt.AlignVCenter
                radius: 7
                color: netUsageIsland.downActive
                    ? Theme.accentSurface(netUsageIsland.accent, 0.18)
                    : Theme.tileOffBg
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                TrafficArrowIcon {
                    anchors.centerIn: parent
                    pointingUp: false
                    iconWidth: 10
                    iconHeight: 13
                    iconColor: netUsageIsland.downActive ? netUsageIsland.accent : Theme.textMuted

                    Behavior on iconColor {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 82
                text: netUsageIsland.downText
                color: netUsageIsland.downActive ? Theme.textPrimary : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontMd
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                Layout.alignment: Qt.AlignVCenter
                radius: 2.5
                color: Theme.tileOffBg
                clip: true
                antialiasing: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * netUsageIsland.downLevel)
                    radius: 2.5
                    color: netUsageIsland.accent
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.scaledDuration(220)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }

        // Upload telemetry row
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                Layout.alignment: Qt.AlignVCenter
                radius: 7
                color: netUsageIsland.upActive
                    ? Theme.accentSurface(netUsageIsland.accent, 0.18)
                    : Theme.tileOffBg
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                TrafficArrowIcon {
                    anchors.centerIn: parent
                    pointingUp: true
                    iconWidth: 10
                    iconHeight: 13
                    iconColor: netUsageIsland.upActive ? netUsageIsland.accent : Theme.textMuted

                    Behavior on iconColor {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 82
                text: netUsageIsland.upText
                color: netUsageIsland.upActive ? Theme.textPrimary : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontMd
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 5
                Layout.alignment: Qt.AlignVCenter
                radius: 2.5
                color: Theme.tileOffBg
                clip: true
                antialiasing: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * netUsageIsland.upLevel)
                    radius: 2.5
                    color: Qt.rgba(netUsageIsland.accent.r, netUsageIsland.accent.g, netUsageIsland.accent.b, 0.78)
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.scaledDuration(220)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Interface & session transfer totals footer
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: netUsageIsland.ifaceName
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                text: "↓ " + netUsageIsland.sessionDown
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }

            Text {
                text: "↑ " + netUsageIsland.sessionUp
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }
    }
}
