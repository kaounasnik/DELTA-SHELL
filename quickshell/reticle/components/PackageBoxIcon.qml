import QtQuick
import QtQuick.Shapes

Item {
    id: boxIcon

    property real iconSize: 18
    property color iconColor: "#FFFFFF"
    property color seamColor: "transparent"

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // Crisp Apple SF-Symbol style 3D isometric cardboard box (24x24 virtual artboard)
    // Distinct top flaps with diagonal tape gap + shaded left/right faces + front tape tab
    Item {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: boxIcon.iconSize / 24.0
        transformOrigin: Item.Center

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Top-left half of box lid (separated cleanly by tape seam)
            ShapePath {
                fillColor: boxIcon.iconColor
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg {
                    path: "M 12.0 2.6 L 16.0 4.85 L 7.65 9.55 L 3.85 7.4 C 3.45 7.18 3.45 6.62 3.85 6.4 L 11.15 2.6 C 11.42 2.45 11.73 2.45 12.0 2.6 Z"
                }
            }

            // Top-right half of box lid (crisp gap forms cardboard tape fold across top)
            ShapePath {
                fillColor: boxIcon.iconColor
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg {
                    path: "M 17.55 5.72 L 20.15 7.18 C 20.55 7.40 20.55 7.96 20.15 8.18 L 12.65 12.4 C 12.25 12.62 11.75 12.62 11.35 12.4 L 9.20 11.18 L 17.55 5.72 Z"
                }
            }

            // Left vertical face (subtle opacity step gives authentic 3D isometric depth)
            ShapePath {
                fillColor: Qt.rgba(boxIcon.iconColor.r, boxIcon.iconColor.g, boxIcon.iconColor.b, boxIcon.iconColor.a * 0.88)
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg {
                    path: "M 3.3 8.55 L 11.25 13.05 L 11.25 21.15 C 11.25 21.55 10.82 21.80 10.46 21.60 L 3.85 17.85 C 3.51 17.66 3.3 17.30 3.3 16.90 Z"
                }
            }

            // Right vertical face (deeper isometric shade + subtle shipping tape fold notch)
            ShapePath {
                fillColor: Qt.rgba(boxIcon.iconColor.r, boxIcon.iconColor.g, boxIcon.iconColor.b, boxIcon.iconColor.a * 0.72)
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg {
                    path: "M 20.7 8.55 L 20.7 16.90 C 20.7 17.30 20.49 17.66 20.15 17.85 L 13.54 21.60 C 13.18 21.80 12.75 21.55 12.75 21.15 L 12.75 13.05 L 15.25 11.64 L 15.25 14.15 L 17.25 13.02 L 17.25 10.50 Z"
                }
            }
        }
    }
}
