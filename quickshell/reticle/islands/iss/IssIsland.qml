import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: issIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: "#5CFCEB"
    readonly property color dynamicAccent: accent
    readonly property bool isOverhead: IssService.isOverhead
    readonly property bool hasPass: IssService.hasPass
    readonly property real curveT: IssService.issCurveT

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 356;
        if (stage === "extended") return 220;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 178;
        if (stage === "extended") return 42;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Green dot + hair-thin white ring + 3-dot ISS)
    // =========================================================================
    Item {
        id: minimalView
        visible: issIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: issIsland.isOverhead
                ? Theme.accentSurface(issIsland.accent, 0.16)
                : "transparent"
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(220)
                    easing.type: Easing.OutCubic
                }
            }

            IssIcon {
                anchors.centerIn: parent
                mode: "orbit"
                iconSize: 30
                earthColor: Theme.positive
                ringColor: issIsland.isOverhead ? issIsland.accent : "#FFFFFF"
                sideDotColor: "#8E8E93"
                orbitAngleDeg: 38.0
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (220x42 — Sleek Compact Horizontal Pill)
    //   Left: crisp white ||●|| ISS glyph
    //   Center: pure #000000 negative space
    //   Right: luminous #5CFCEB compact ETA ("15m" / "1h 15m" / "NOW")
    // =========================================================================
    Item {
        id: extendedView
        visible: issIsland.stage === "extended"
        anchors.fill: parent

        IssIcon {
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            mode: "glyph"
            iconSize: 18
            glyphColor: "#FFFFFF"
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: IssService.compactEtaText
            color: issIsland.accent
            font.family: Theme.fontFamily
            font.pixelSize: 17
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (356x178 — 1:1 Orbital Arc & Radar Cone)
    // =========================================================================
    Item {
        id: expandedView
        visible: issIsland.stage === "expanded"
        anchors.fill: parent

        // Top Header Row: Title Case "ISS Flyover" (left) | luminous aqua ETA (right)
        Item {
            id: headerRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 6
            height: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "ISS Flyover"
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: IssService.expandedEtaText
                color: issIsland.accent
                font.family: Theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }

        // Main Orbital Graphic (lower ~78% of card, zero footer text)
        Item {
            id: orbitStage
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: headerRow.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: 4

            // True circular arc geometry passing through (marginX, yEnd), (cx, yTop), (W-marginX, yEnd)
            readonly property real marginX: 28.0
            readonly property real cx: width * 0.5
            readonly property real halfChord: Math.max(40.0, cx - marginX)
            readonly property real yTop: 40.0
            readonly property real yEnd: Math.max(yTop + 34.0, height - 18.0)
            readonly property real sag: Math.max(24.0, yEnd - yTop)
            readonly property real arcRadius: (halfChord * halfChord + sag * sag) / (2.0 * sag)
            readonly property real cy: yTop + arcRadius
            readonly property real halfAlpha: Math.asin(Math.max(-1.0, Math.min(1.0, halfChord / arcRadius)))

            readonly property real highlightStart: 0.32
            readonly property real highlightEnd: 0.68
            readonly property real issFloatOffset: 24.0

            function thetaFor(t) {
                const clamped = Math.max(0.0, Math.min(1.0, Number(t) || 0.0));
                return -Math.PI * 0.5 - halfAlpha + clamped * (2.0 * halfAlpha);
            }

            function arcX(t) {
                return cx + arcRadius * Math.cos(thetaFor(t));
            }

            function arcY(t) {
                return cy + arcRadius * Math.sin(thetaFor(t));
            }

            function issFloatX(t) {
                const th = thetaFor(t);
                return cx + (arcRadius + issFloatOffset) * Math.cos(th);
            }

            function issFloatY(t) {
                const th = thetaFor(t);
                return cy + (arcRadius + issFloatOffset) * Math.sin(th);
            }

            function tangentDeg(t) {
                return (thetaFor(t) + Math.PI * 0.5) * (180.0 / Math.PI);
            }

            // Static high-craft antialiased Canvas: radar cone + base arc + glowing aqua crest
            Canvas {
                id: orbitCanvas
                anchors.fill: parent
                antialiasing: true
                renderTarget: Canvas.FramebufferObject
                renderStrategy: Canvas.Cooperative

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    if (w <= 8 || h <= 8) {
                        return;
                    }
                    ctx.clearRect(0, 0, w, h);

                    const cx = orbitStage.cx;
                    const cy = orbitStage.cy;
                    const r = orbitStage.arcRadius;
                    const thMin = orbitStage.thetaFor(0.0);
                    const thMax = orbitStage.thetaFor(1.0);
                    const thHiStart = orbitStage.thetaFor(orbitStage.highlightStart);
                    const thHiEnd = orbitStage.thetaFor(orbitStage.highlightEnd);

                    // 1. Conical Radar Shadow (inverted rounded triangle directly beneath #5CFCEB crest)
                    const xL = cx + r * Math.cos(thHiStart);
                    const yL = cy + r * Math.sin(thHiStart);
                    const apexY = Math.max(orbitStage.yTop + 44.0, h - 8.0);

                    ctx.save();
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, thHiStart, thHiEnd, false);
                    ctx.arcTo(cx, apexY, xL, yL, 14.0);
                    ctx.lineTo(xL, yL);
                    ctx.closePath();

                    const coneGrad = ctx.createLinearGradient(cx, orbitStage.yTop, cx, apexY);
                    coneGrad.addColorStop(0.0, "rgba(92, 252, 235, 0.24)");
                    coneGrad.addColorStop(0.55, "rgba(64, 172, 174, 0.22)");
                    coneGrad.addColorStop(1.0, "rgba(38, 92, 114, 0.26)");
                    ctx.fillStyle = coneGrad;
                    ctx.fill();
                    ctx.restore();

                    // 2. Base Orbital Arc: thick 15px round-cap deep slate-navy blue (#284264)
                    ctx.save();
                    ctx.strokeStyle = "#284264";
                    ctx.lineWidth = 15.0;
                    ctx.lineCap = "round";
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, thMin, thMax, false);
                    ctx.stroke();
                    ctx.restore();

                    // 3. Soft Outer Glow around the #5CFCEB Overhead Crest (t = 0.32..0.68)
                    ctx.save();
                    ctx.lineCap = "round";

                    ctx.strokeStyle = "rgba(92, 252, 235, 0.14)";
                    ctx.lineWidth = 28.0;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, thHiStart, thHiEnd, false);
                    ctx.stroke();

                    ctx.strokeStyle = "rgba(92, 252, 235, 0.24)";
                    ctx.lineWidth = 23.0;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, thHiStart, thHiEnd, false);
                    ctx.stroke();

                    // 4. Luminous Aqua-Turquoise Highlighted Overhead Crest (19px round pill caps)
                    ctx.strokeStyle = "#5CFCEB";
                    ctx.lineWidth = 19.0;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, thHiStart, thHiEnd, false);
                    ctx.stroke();
                    ctx.restore();
                }
            }

            // 5. Glowing Pure White Tracking Dot centered directly ON the arc at issCurveT
            Item {
                id: trackingDot
                width: 24
                height: 24
                x: orbitStage.arcX(issIsland.curveT) - width * 0.5
                y: orbitStage.arcY(issIsland.curveT) - height * 0.5

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.scaledDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: Theme.scaledDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }

                // Soft subtle white halo
                Rectangle {
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    radius: 11
                    color: Qt.rgba(1, 1, 1, 0.18)
                    antialiasing: true
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.30)
                    antialiasing: true
                }

                // Crisp 12px pure white center tracking dot
                Rectangle {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    radius: 6
                    color: "#FFFFFF"
                    antialiasing: true
                }
            }

            // 6. Tangent-Tilted White ||●|| ISS Icon Floating Radially Above the Arc
            Item {
                id: floatingIss
                width: 30
                height: 18
                x: orbitStage.issFloatX(issIsland.curveT) - width * 0.5
                y: orbitStage.issFloatY(issIsland.curveT) - height * 0.5
                rotation: orbitStage.tangentDeg(issIsland.curveT)
                transformOrigin: Item.Center

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.scaledDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: Theme.scaledDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on rotation {
                    NumberAnimation {
                        duration: Theme.scaledDuration(320)
                        easing.type: Easing.OutCubic
                    }
                }

                IssIcon {
                    anchors.centerIn: parent
                    mode: "glyph"
                    iconSize: 14
                    glyphColor: "#FFFFFF"
                }
            }
        }
    }
}
