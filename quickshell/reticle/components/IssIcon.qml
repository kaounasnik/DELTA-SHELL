import QtQuick
import QtQuick.Shapes

Item {
    id: issIcon

    // "orbit" (green Earth + hair-thin white ring + 3-dot miniature ISS)
    // "glyph" (white center dot flanked by 2 parallel vertical bars on each side: || • ||)
    property string mode: "glyph"
    property real iconSize: 22
    property color glyphColor: "#FFFFFF"
    property color earthColor: "#30D158"
    property color ringColor: "#FFFFFF"
    property color sideDotColor: "#8E8E93"
    property real orbitAngleDeg: 38.0
    property bool activeTint: true

    implicitWidth: mode === "glyph" ? Math.round(iconSize * (28.0 / 15.0)) : iconSize
    implicitHeight: iconSize
    width: implicitWidth
    height: implicitHeight

    // =========================================================================
    // MODE 1: MINIMAL ORBIT ICON (32x32 virtual artboard)
    //   - Centered green dot (~10px)
    //   - Surrounded by hair-thin white ring (~22px, 1px stroke)
    //   - Sitting directly on the ring: small white dot with smaller grey dot
    //     tightly on each side
    // =========================================================================
    Item {
        visible: issIcon.mode === "orbit"
        anchors.centerIn: parent
        width: 32
        height: 32
        scale: issIcon.iconSize / 32.0
        transformOrigin: Item.Center

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Centered green Earth dot (~10px diameter -> r = 5.0)
            ShapePath {
                fillColor: issIcon.activeTint ? issIcon.earthColor : "#5E5E63"
                strokeColor: "transparent"
                strokeWidth: 0
                PathSvg { path: "M 16.0 11.0 A 5.0 5.0 0 1 0 16.0 21.0 A 5.0 5.0 0 1 0 16.0 11.0 Z" }
            }

            // Hair-thin white orbit ring (~22px diameter -> r = 11.0, 1px stroke)
            ShapePath {
                fillColor: "transparent"
                strokeColor: issIcon.activeTint ? issIcon.ringColor : Qt.rgba(1, 1, 1, 0.35)
                strokeWidth: 1.05
                PathSvg { path: "M 16.0 5.0 A 11.0 11.0 0 1 0 16.0 27.0 A 11.0 11.0 0 1 0 16.0 5.0 Z" }
            }
        }

        // Miniature 3-dot ISS sitting directly on the white orbit ring
        Item {
            anchors.fill: parent
            rotation: issIcon.orbitAngleDeg
            transformOrigin: Item.Center

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // Crisp OLED cutout behind the 3-dot satellite so dots separate cleanly from ring
                ShapePath {
                    fillColor: "#000000"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 11.2 3.1 L 20.8 3.1 C 21.8 3.1 22.5 4.0 22.5 5.1 C 22.5 6.2 21.8 7.1 20.8 7.1 L 11.2 7.1 C 10.2 7.1 9.5 6.2 9.5 5.1 C 9.5 4.0 10.2 3.1 11.2 3.1 Z" }
                }

                // Left smaller grey dot tightly beside center dot
                ShapePath {
                    fillColor: issIcon.activeTint ? issIcon.sideDotColor : Qt.rgba(1, 1, 1, 0.28)
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 12.6 4.05 A 1.25 1.25 0 1 0 12.6 6.55 A 1.25 1.25 0 1 0 12.6 4.05 Z" }
                }

                // Right smaller grey dot tightly beside center dot
                ShapePath {
                    fillColor: issIcon.activeTint ? issIcon.sideDotColor : Qt.rgba(1, 1, 1, 0.28)
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 19.4 4.05 A 1.25 1.25 0 1 0 19.4 6.55 A 1.25 1.25 0 1 0 19.4 4.05 Z" }
                }

                // Small white center ISS dot directly on the ring (r = 1.9 at (16, 5))
                ShapePath {
                    fillColor: issIcon.activeTint ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.45)
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 16.0 3.1 A 1.9 1.9 0 1 0 16.0 6.9 A 1.9 1.9 0 1 0 16.0 3.1 Z" }
                }
            }
        }
    }

    // =========================================================================
    // MODE 2: EXTENDED / CURVE ISS GLYPH (||●|| on 28x15 virtual artboard)
    //   - Solid circular center dot (d = 10px at 1x)
    //   - 2 thick rounded-cap vertical pill bars closely flanking each side
    //     (barWidth = 2.6px, barHeight = 15px, tight ~1.8-2px gaps)
    // =========================================================================
    Item {
        visible: issIcon.mode === "glyph"
        anchors.centerIn: parent
        width: 28
        height: 15
        scale: issIcon.iconSize / 15.0
        transformOrigin: Item.Center

        // Outer-left pill bar
        Rectangle {
            x: 0.0
            y: 0.0
            width: 2.6
            height: 15.0
            radius: width * 0.5
            color: issIcon.glyphColor
            antialiasing: true
        }

        // Inner-left pill bar
        Rectangle {
            x: 4.4
            y: 0.0
            width: 2.6
            height: 15.0
            radius: width * 0.5
            color: issIcon.glyphColor
            antialiasing: true
        }

        // Solid circular center module dot (d = 10px)
        Rectangle {
            x: 9.0
            y: 2.5
            width: 10.0
            height: 10.0
            radius: width * 0.5
            color: issIcon.glyphColor
            antialiasing: true
        }

        // Inner-right pill bar
        Rectangle {
            x: 21.0
            y: 0.0
            width: 2.6
            height: 15.0
            radius: width * 0.5
            color: issIcon.glyphColor
            antialiasing: true
        }

        // Outer-right pill bar
        Rectangle {
            x: 25.4
            y: 0.0
            width: 2.6
            height: 15.0
            radius: width * 0.5
            color: issIcon.glyphColor
            antialiasing: true
        }
    }
}
