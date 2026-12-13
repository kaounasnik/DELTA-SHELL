import QtQuick
import QtQuick.Shapes

Item {
    id: agyLogo

    property real iconSize: 20
    property url sourceUrl: Qt.resolvedUrl("../assets/antigravity.png")

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    Image {
        id: pngImage
        anchors.fill: parent
        source: agyLogo.sourceUrl
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        cache: true
        sourceSize.width: Math.max(48, Math.round(agyLogo.iconSize * 2))
        sourceSize.height: Math.max(48, Math.round(agyLogo.iconSize * 2))
        visible: status === Image.Ready
    }

    // Crisp Google-gradient geometric vector emblem fallback if PNG is unavailable
    Item {
        visible: pngImage.status !== Image.Ready
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: agyLogo.iconSize / 24.0
        transformOrigin: Item.Center

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                strokeColor: "transparent"
                strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 2
                    y1: 20
                    x2: 22
                    y2: 4
                    GradientStop { position: 0.0; color: "#4285F4" }
                    GradientStop { position: 0.34; color: "#34A853" }
                    GradientStop { position: 0.67; color: "#FBBC05" }
                    GradientStop { position: 1.0; color: "#EA4335" }
                }

                PathSvg {
                    path: "M 12.0 2.6 L 21.4 20.6 C 21.7 21.2 21.2 21.8 20.5 21.8 L 16.4 21.8 C 15.9 21.8 15.5 21.5 15.3 21.1 L 12.0 14.3 L 8.7 21.1 C 8.5 21.5 8.1 21.8 7.6 21.8 L 3.5 21.8 C 2.8 21.8 2.3 21.2 2.6 20.6 L 12.0 2.6 Z"
                }
            }
        }
    }
}
