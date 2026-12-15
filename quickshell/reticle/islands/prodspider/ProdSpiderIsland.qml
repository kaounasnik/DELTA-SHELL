import QtQuick
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: prodSpider

    // Standard Reticle Island Contract (2-stage: minimal, extended; hasExpanded: false)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.githubGreen // #39D353
    readonly property var axes: ProductivityService.spiderChartData
    readonly property int total24hSec: ProductivityService.spiderTotal24hSeconds
    readonly property bool hasData: total24hSec > 0

    // Deterministic stage sizing for IslandHost & DetachedHost
    implicitWidth: stage === "extended" ? 268 : Theme.islandMinimalSize
    implicitHeight: stage === "extended" ? 252 : Theme.islandMinimalSize

    // Hexagonal spiderweb geometry constants
    readonly property real cx: 134
    readonly property real cy: 130
    readonly property real outerR: 58

    // Unit direction vectors for the 6 hexagon vertices (starting at Top -90 deg, clockwise by 60 deg)
    readonly property var dirX: [0.0, 0.8660254, 0.8660254, 0.0, -0.8660254, -0.8660254]
    readonly property var dirY: [-1.0, -0.5, 0.5, 1.0, 0.5, -0.5]

    // Smoothly animated normalized magnitudes [0..1] for each of the 6 vertices
    readonly property real targetN0: (axes && axes.length > 0) ? (axes[0].normalized || 0.0) : 0.0
    readonly property real targetN1: (axes && axes.length > 1) ? (axes[1].normalized || 0.0) : 0.0
    readonly property real targetN2: (axes && axes.length > 2) ? (axes[2].normalized || 0.0) : 0.0
    readonly property real targetN3: (axes && axes.length > 3) ? (axes[3].normalized || 0.0) : 0.0
    readonly property real targetN4: (axes && axes.length > 4) ? (axes[4].normalized || 0.0) : 0.0
    readonly property real targetN5: (axes && axes.length > 5) ? (axes[5].normalized || 0.0) : 0.0

    property real animN0: targetN0
    property real animN1: targetN1
    property real animN2: targetN2
    property real animN3: targetN3
    property real animN4: targetN4
    property real animN5: targetN5

    Behavior on animN0 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }
    Behavior on animN1 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }
    Behavior on animN2 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }
    Behavior on animN3 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }
    Behavior on animN4 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }
    Behavior on animN5 { NumberAnimation { duration: Theme.scaledDuration(240); easing.type: Easing.OutExpo } }

    function vertexX(idx, norm) {
        return cx + dirX[idx] * outerR * norm;
    }

    function vertexY(idx, norm) {
        return cy + dirY[idx] * outerR * norm;
    }

    function animNormAt(idx) {
        if (idx === 0) return animN0;
        if (idx === 1) return animN1;
        if (idx === 2) return animN2;
        if (idx === 3) return animN3;
        if (idx === 4) return animN4;
        return animN5;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Crisp Green Spiderweb Vector Icon)
    // =========================================================================
    Item {
        id: minimalView
        visible: prodSpider.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            SpiderWebIcon {
                anchors.centerIn: parent
                iconSize: 28
                strokeWidth: 1.4
                iconColor: prodSpider.accent
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (268x252 — 6-Sided Hexagonal Focus Radar Chart)
    // =========================================================================
    Item {
        id: extendedView
        visible: prodSpider.stage === "extended"
        anchors.fill: parent

        // Quiet top-left 24h scope readout
        Text {
            x: 10
            y: 6
            text: prodSpider.hasData
                ? ("24H · " + ProductivityService.formatDuration(prodSpider.total24hSec))
                : "24H"
            color: "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }

        // Vector Hexagonal Spiderweb Grid (4 concentric rings + 6 radial spokes)
        Shape {
            id: webGridShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Ring 1: 25%
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                joinStyle: ShapePath.RoundJoin

                startX: prodSpider.vertexX(0, 0.25); startY: prodSpider.vertexY(0, 0.25)
                PathLine { x: prodSpider.vertexX(1, 0.25); y: prodSpider.vertexY(1, 0.25) }
                PathLine { x: prodSpider.vertexX(2, 0.25); y: prodSpider.vertexY(2, 0.25) }
                PathLine { x: prodSpider.vertexX(3, 0.25); y: prodSpider.vertexY(3, 0.25) }
                PathLine { x: prodSpider.vertexX(4, 0.25); y: prodSpider.vertexY(4, 0.25) }
                PathLine { x: prodSpider.vertexX(5, 0.25); y: prodSpider.vertexY(5, 0.25) }
                PathLine { x: prodSpider.vertexX(0, 0.25); y: prodSpider.vertexY(0, 0.25) }
            }

            // Ring 2: 50%
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                joinStyle: ShapePath.RoundJoin

                startX: prodSpider.vertexX(0, 0.50); startY: prodSpider.vertexY(0, 0.50)
                PathLine { x: prodSpider.vertexX(1, 0.50); y: prodSpider.vertexY(1, 0.50) }
                PathLine { x: prodSpider.vertexX(2, 0.50); y: prodSpider.vertexY(2, 0.50) }
                PathLine { x: prodSpider.vertexX(3, 0.50); y: prodSpider.vertexY(3, 0.50) }
                PathLine { x: prodSpider.vertexX(4, 0.50); y: prodSpider.vertexY(4, 0.50) }
                PathLine { x: prodSpider.vertexX(5, 0.50); y: prodSpider.vertexY(5, 0.50) }
                PathLine { x: prodSpider.vertexX(0, 0.50); y: prodSpider.vertexY(0, 0.50) }
            }

            // Ring 3: 75%
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                joinStyle: ShapePath.RoundJoin

                startX: prodSpider.vertexX(0, 0.75); startY: prodSpider.vertexY(0, 0.75)
                PathLine { x: prodSpider.vertexX(1, 0.75); y: prodSpider.vertexY(1, 0.75) }
                PathLine { x: prodSpider.vertexX(2, 0.75); y: prodSpider.vertexY(2, 0.75) }
                PathLine { x: prodSpider.vertexX(3, 0.75); y: prodSpider.vertexY(3, 0.75) }
                PathLine { x: prodSpider.vertexX(4, 0.75); y: prodSpider.vertexY(4, 0.75) }
                PathLine { x: prodSpider.vertexX(5, 0.75); y: prodSpider.vertexY(5, 0.75) }
                PathLine { x: prodSpider.vertexX(0, 0.75); y: prodSpider.vertexY(0, 0.75) }
            }

            // Ring 4: 100% outer perimeter
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.12)
                strokeWidth: 1.0
                joinStyle: ShapePath.RoundJoin

                startX: prodSpider.vertexX(0, 1.0); startY: prodSpider.vertexY(0, 1.0)
                PathLine { x: prodSpider.vertexX(1, 1.0); y: prodSpider.vertexY(1, 1.0) }
                PathLine { x: prodSpider.vertexX(2, 1.0); y: prodSpider.vertexY(2, 1.0) }
                PathLine { x: prodSpider.vertexX(3, 1.0); y: prodSpider.vertexY(3, 1.0) }
                PathLine { x: prodSpider.vertexX(4, 1.0); y: prodSpider.vertexY(4, 1.0) }
                PathLine { x: prodSpider.vertexX(5, 1.0); y: prodSpider.vertexY(5, 1.0) }
                PathLine { x: prodSpider.vertexX(0, 1.0); y: prodSpider.vertexY(0, 1.0) }
            }

            // 3 diameter spokes (6 radial rays from center to all 6 vertices)
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                startX: prodSpider.vertexX(0, 1.0); startY: prodSpider.vertexY(0, 1.0)
                PathLine { x: prodSpider.vertexX(3, 1.0); y: prodSpider.vertexY(3, 1.0) }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                startX: prodSpider.vertexX(1, 1.0); startY: prodSpider.vertexY(1, 1.0)
                PathLine { x: prodSpider.vertexX(4, 1.0); y: prodSpider.vertexY(4, 1.0) }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.rgba(1, 1, 1, 0.09)
                strokeWidth: 1.0
                startX: prodSpider.vertexX(2, 1.0); startY: prodSpider.vertexY(2, 1.0)
                PathLine { x: prodSpider.vertexX(5, 1.0); y: prodSpider.vertexY(5, 1.0) }
            }
        }

        // Dynamic Translucent Green Data Polygon + Crisp #39D353 2px Perimeter
        Shape {
            id: dataPolygonShape
            anchors.fill: parent
            visible: prodSpider.hasData
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: Theme.accentSurface(prodSpider.accent, 0.24)
                strokeColor: prodSpider.accent
                strokeWidth: 2.0
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                startX: prodSpider.vertexX(0, prodSpider.animN0)
                startY: prodSpider.vertexY(0, prodSpider.animN0)
                PathLine { x: prodSpider.vertexX(1, prodSpider.animN1); y: prodSpider.vertexY(1, prodSpider.animN1) }
                PathLine { x: prodSpider.vertexX(2, prodSpider.animN2); y: prodSpider.vertexY(2, prodSpider.animN2) }
                PathLine { x: prodSpider.vertexX(3, prodSpider.animN3); y: prodSpider.vertexY(3, prodSpider.animN3) }
                PathLine { x: prodSpider.vertexX(4, prodSpider.animN4); y: prodSpider.vertexY(4, prodSpider.animN4) }
                PathLine { x: prodSpider.vertexX(5, prodSpider.animN5); y: prodSpider.vertexY(5, prodSpider.animN5) }
                PathLine { x: prodSpider.vertexX(0, prodSpider.animN0); y: prodSpider.vertexY(0, prodSpider.animN0) }
            }
        }

        // Crisp #39D353 Vertex Dots plotted on active axes
        Repeater {
            model: 6

            delegate: Rectangle {
                required property int index
                readonly property var axisItem: (prodSpider.axes && index < prodSpider.axes.length)
                    ? prodSpider.axes[index]
                    : null
                readonly property real normVal: prodSpider.animNormAt(index)

                visible: prodSpider.hasData && axisItem !== null && (axisItem.seconds || 0) > 0
                width: 6
                height: 6
                radius: 3
                x: Math.round(prodSpider.vertexX(index, normVal) - width * 0.5)
                y: Math.round(prodSpider.vertexY(index, normVal) - height * 0.5)
                color: prodSpider.accent
                border.width: 1
                border.color: "#000000"
                antialiasing: true
            }
        }

        // Subtle center dot
        Rectangle {
            x: Math.round(prodSpider.cx - 2)
            y: Math.round(prodSpider.cy - 2)
            width: 4
            height: 4
            radius: 2
            color: prodSpider.hasData ? Theme.accentSurface(prodSpider.accent, 0.55) : Qt.rgba(1, 1, 1, 0.16)
            antialiasing: true
        }

        // Non-overlapping labels positioned cleanly outside all 6 vertices
        Repeater {
            model: prodSpider.axes

            delegate: Item {
                required property var modelData
                required property int index

                readonly property bool isActive: !modelData.isPlaceholder && (modelData.seconds || 0) > 0
                readonly property int alignMode: {
                    if (index === 0 || index === 3) return Text.AlignHCenter;
                    if (index === 1 || index === 2) return Text.AlignLeft;
                    return Text.AlignRight;
                }
                readonly property real sideW: Math.floor(prodSpider.cx - prodSpider.outerR * 0.8660254 - 14)

                width: (index === 0 || index === 3) ? 116 : sideW
                height: 28

                x: {
                    if (index === 0 || index === 3) return Math.round(prodSpider.cx - width * 0.5);
                    if (index === 1 || index === 2) return Math.round(prodSpider.cx + prodSpider.outerR * 0.8660254 + 8);
                    return 6;
                }

                y: {
                    if (index === 0) return Math.round(prodSpider.cy - prodSpider.outerR - 34);
                    if (index === 3) return Math.round(prodSpider.cy + prodSpider.outerR + 8);
                    if (index === 1 || index === 5) return Math.round(prodSpider.cy - prodSpider.outerR * 0.5 - 15);
                    return Math.round(prodSpider.cy + prodSpider.outerR * 0.5 - 12);
                }

                Column {
                    width: parent.width
                    spacing: 1

                    Text {
                        width: parent.width
                        text: modelData.label || "--"
                        color: isActive ? "#F5F5F7" : "#636366"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: isActive ? Font.DemiBold : Font.Medium
                        horizontalAlignment: alignMode
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        width: parent.width
                        text: isActive
                            ? ProductivityService.formatDuration(modelData.seconds)
                            : "--"
                        color: isActive ? prodSpider.accent : "#525258"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        horizontalAlignment: alignMode
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
