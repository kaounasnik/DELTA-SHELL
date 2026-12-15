import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../core"
import "../services"

// Renders assets/branding/reticle-wordmark.svg (or .png) crisply when present on disk;
// falls back seamlessly to a bespoke geometric Reticle optical crosshair + stark RETICLE logotype.
Item {
    id: brandLogo

    property int logoHeight: 28
    readonly property bool useAssetImage: CenterService.resolvedWordmarkUrl.length > 0 && wordmarkImg.status !== Image.Error

    implicitWidth: useAssetImage ? wordmarkImg.width : fallbackRow.implicitWidth
    implicitHeight: logoHeight

    Image {
        id: wordmarkImg
        visible: brandLogo.useAssetImage
        anchors.verticalCenter: parent.verticalCenter
        source: CenterService.resolvedWordmarkUrl
        height: brandLogo.logoHeight
        width: Math.round(brandLogo.logoHeight * 4.0)
        sourceSize.width: Math.round(brandLogo.logoHeight * 4.0 * 2)
        sourceSize.height: brandLogo.logoHeight * 2
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: false
    }

    Row {
        id: fallbackRow
        visible: !brandLogo.useAssetImage
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8

        // Bespoke geometric Reticle optical chevron + crosshair vector mark
        Shape {
            width: brandLogo.logoHeight - 2
            height: brandLogo.logoHeight - 2
            anchors.verticalCenter: parent.verticalCenter
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Outer calibrated optical ring
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.85)
                strokeWidth: 1.7
                PathAngleArc {
                    centerX: 13; centerY: 13
                    radiusX: 10; radiusY: 10
                    startAngle: 0; sweepAngle: 360
                }
            }
            // Precision crosshair ticks
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.88)
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                startX: 13; startY: 1.5
                PathLine { x: 13; y: 6.2 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.88)
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                startX: 13; startY: 19.8
                PathLine { x: 13; y: 24.5 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.88)
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                startX: 1.5; startY: 13
                PathLine { x: 6.2; y: 13 }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.88)
                strokeWidth: 1.6
                capStyle: ShapePath.RoundCap
                startX: 19.8; startY: 13
                PathLine { x: 24.5; y: 13 }
            }
            // Center optical chevron/dot
            ShapePath {
                fillColor: Theme.critical
                strokeColor: "transparent"
                PathAngleArc {
                    centerX: 13; centerY: 13
                    radiusX: 2.3; radiusY: 2.3
                    startAngle: 0; sweepAngle: 360
                }
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "RETICLE"
            color: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 16
            font.weight: Font.ExtraBold
            font.letterSpacing: 2.0
            textFormat: Text.PlainText
        }
    }
}
