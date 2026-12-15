import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: downloadsIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.downloadYellow // #FFD60A
    readonly property color yellowTrack: Qt.rgba(1.0, 0.839, 0.039, 0.20)
    readonly property color badgeFill: Qt.rgba(1.0, 0.839, 0.039, 0.14)
    readonly property color badgeBorder: Qt.rgba(1.0, 0.839, 0.039, 0.30)

    readonly property var dl: DownloadService.activeDownload
    readonly property bool isCompleting: DownloadService.completing && !DownloadService.hasActiveDownloads
    readonly property bool hasItem: dl !== null
    readonly property real itemProgress: hasItem ? Number(dl.progress) : 0.0
    readonly property bool itemIndeterminate: hasItem && !isCompleting && itemProgress < 0.0
    readonly property real aggProgress: DownloadService.aggregateProgress
    readonly property bool minimalIndeterminate: DownloadService.hasActiveDownloads && !isCompleting && aggProgress < 0.0

    // Explicit deterministic preferred dimensions per stage for IslandHost & DetachedHost
    implicitWidth: stage === "extended" ? 356 : Theme.islandMinimalSize
    implicitHeight: stage === "extended" ? 76 : Theme.islandMinimalSize

    function formatBadgePixelSize(fmt) {
        const len = String(fmt || "").length;
        if (len >= 4) return 10;
        if (len === 3) return 11;
        return 12;
    }

    function sizeSummaryText() {
        if (!hasItem) {
            return "No active downloads";
        }
        const cur = Number(dl.downloadedBytes) || 0;
        const tot = Number(dl.totalBytes) || 0;
        if (isCompleting) {
            return tot > 0
                ? ("Completed · " + DownloadService.formatBytes(tot))
                : "Download completed";
        }
        if (tot > 0) {
            return DownloadService.formatBytes(cur) + " / " + DownloadService.formatBytes(tot);
        }
        return DownloadService.formatBytes(cur);
    }

    function rateAndPercentText() {
        if (!hasItem) {
            return "";
        }
        if (isCompleting) {
            return "100%";
        }
        const parts = [];
        const speed = Number(dl.speedBps) || 0;
        if (speed > 0) {
            parts.push(DownloadService.formatBytes(speed) + "/s");
        }
        if (!itemIndeterminate && itemProgress >= 0.0) {
            parts.push(Math.round(Math.max(0.0, Math.min(1.0, itemProgress)) * 100) + "%");
        }
        return parts.join(" · ");
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Yellow Progress Ring + Crisp Downward Arrow)
    // =========================================================================
    Item {
        id: minimalView
        visible: downloadsIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            id: minimalRing
            anchors.fill: parent
            value: downloadsIsland.minimalIndeterminate
                ? 0.0
                : (downloadsIsland.isCompleting
                    ? 1.0
                    : Math.max(0.0, Math.min(1.0, downloadsIsland.aggProgress)))
            accentColor: downloadsIsland.accent
            trackColor: downloadsIsland.yellowTrack
            strokeWidth: 2.5
        }

        // Smooth orbiting yellow arc strictly while indeterminate & visible
        Shape {
            id: indeterminateOrbit
            visible: downloadsIsland.minimalIndeterminate && minimalView.visible
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true
            transformOrigin: Item.Center

            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 1150
                loops: Animation.Infinite
                running: indeterminateOrbit.visible
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: downloadsIsland.accent
                strokeWidth: 2.5
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 16
                    centerY: 16
                    radiusX: 14.75
                    radiusY: 14.75
                    startAngle: -90
                    sweepAngle: 105
                }
            }
        }

        // Optically centered SF-style downward arrow (QtQuick.Shapes)
        Shape {
            id: minimalArrow
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            property color arrowColor: downloadsIsland.isCompleting
                ? "#FFFFFF"
                : downloadsIsland.accent

            Behavior on arrowColor {
                ColorAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutCubic
                }
            }

            // Vertical stem
            ShapePath {
                fillColor: "transparent"
                strokeColor: minimalArrow.arrowColor
                strokeWidth: 2.1
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 7.0
                startY: 2.2
                PathLine { x: 7.0; y: 11.2 }
            }

            // Downward chevron head
            ShapePath {
                fillColor: "transparent"
                strokeColor: minimalArrow.arrowColor
                strokeWidth: 2.1
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 3.3
                startY: 7.8
                PathLine { x: 7.0; y: 11.6 }
                PathLine { x: 10.7; y: 7.8 }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 356x76 Pure #000000 Single-Row Layout)
    // =========================================================================
    Item {
        id: extendedView
        visible: downloadsIsland.stage !== "minimal"
        anchors.fill: parent

        // Scroll wheel cycles through concurrent downloads seamlessly
        WheelHandler {
            enabled: DownloadService.activeCount > 1
            onWheel: event => {
                if (event.angleDelta.y > 0) {
                    DownloadService.selectPrev();
                } else if (event.angleDelta.y < 0) {
                    DownloadService.selectNext();
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 12

            // 1. Far Left — File Format Badge (44 x 44)
            Rectangle {
                id: formatBadge
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 10
                color: downloadsIsland.badgeFill
                border.width: 1
                border.color: downloadsIsland.badgeBorder
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 6
                    horizontalAlignment: Text.AlignHCenter
                    text: downloadsIsland.hasItem ? downloadsIsland.dl.fileFormat : "DL"
                    color: downloadsIsland.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: downloadsIsland.formatBadgePixelSize(text)
                    font.weight: Font.Bold
                    font.letterSpacing: 0.3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            // 2. Center — Clean File Name, Progress Bar & Live Size/Speed Counter
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 5

                // Top Line: File Name + Optional Multi-Download Index Pill
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: downloadsIsland.hasItem ? downloadsIsland.dl.fileName : "Downloads"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideMiddle
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }

                    // Compact cycle pill when 2+ concurrent downloads are active
                    Rectangle {
                        id: pagerPill
                        visible: DownloadService.activeCount > 1
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 18
                        Layout.preferredWidth: Math.max(30, pagerLabel.implicitWidth + 12)
                        radius: 9
                        color: pagerArea.pressed
                            ? Qt.rgba(1, 1, 1, 0.22)
                            : (pagerArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.scaledDuration(140)
                                easing.type: Easing.OutCubic
                            }
                        }

                        Text {
                            id: pagerLabel
                            anchors.centerIn: parent
                            text: (DownloadService.selectedIndex + 1) + "/" + DownloadService.activeCount
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: pagerArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    DownloadService.selectPrev();
                                } else {
                                    DownloadService.selectNext();
                                }
                            }
                        }
                    }
                }

                // Middle: Crisp Yellow Capsule Progress Bar
                Item {
                    id: progressTrackWrap
                    Layout.fillWidth: true
                    Layout.preferredHeight: 4
                    visible: downloadsIsland.hasItem

                    Rectangle {
                        id: progressTrack
                        anchors.fill: parent
                        radius: 2
                        color: downloadsIsland.yellowTrack
                        clip: true
                        antialiasing: true

                        // Determinate fill
                        Rectangle {
                            id: determinateFill
                            visible: !downloadsIsland.itemIndeterminate
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: 2
                            color: downloadsIsland.accent
                            width: Math.max(
                                (downloadsIsland.isCompleting || downloadsIsland.itemProgress > 0.005) ? 4 : 0,
                                Math.round(parent.width * (downloadsIsland.isCompleting
                                    ? 1.0
                                    : Math.max(0.0, Math.min(1.0, downloadsIsland.itemProgress))))
                            )
                            antialiasing: true

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(180)
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }

                        // Indeterminate sliding pill
                        Rectangle {
                            id: indeterminateSlider
                            visible: downloadsIsland.itemIndeterminate && extendedView.visible
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.max(36, Math.round(parent.width * 0.34))
                            radius: 2
                            color: downloadsIsland.accent
                            antialiasing: true

                            property real slidePhase: 0.0
                            x: Math.round((parent.width - width) * slidePhase)

                            SequentialAnimation on slidePhase {
                                running: indeterminateSlider.visible
                                loops: Animation.Infinite
                                NumberAnimation {
                                    from: 0.0
                                    to: 1.0
                                    duration: 950
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    from: 1.0
                                    to: 0.0
                                    duration: 950
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }
                    }
                }

                // Bottom Line: Tabular Size Counter (Left) + Speed & % (Right)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: downloadsIsland.sizeSummaryText()
                        color: downloadsIsland.isCompleting ? "#F5F5F7" : "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }

                    Text {
                        visible: text.length > 0
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        text: downloadsIsland.rateAndPercentText()
                        color: downloadsIsland.isCompleting ? downloadsIsland.accent : "#C7C7CC"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                }
            }

            // 3. Far Right — Apple HIG Frosted Abort Button (or Checkmark on Completion)
            Item {
                id: actionButtonWrap
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                visible: downloadsIsland.hasItem

                scale: abortArea.pressed ? 0.94 : (abortArea.containsMouse ? 1.04 : 1.0)
                transformOrigin: Item.Center

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.scaledDuration(140)
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: actionWell
                    anchors.fill: parent
                    radius: width / 2
                    color: {
                        if (downloadsIsland.isCompleting) {
                            return downloadsIsland.badgeFill;
                        }
                        if (abortArea.pressed) {
                            return Qt.darker(Theme.critical, 1.12);
                        }
                        if (abortArea.containsMouse) {
                            return Theme.critical;
                        }
                        return Qt.rgba(1, 1, 1, 0.10);
                    }
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }

                    // Crisp X glyph (Abort)
                    Shape {
                        id: abortGlyph
                        visible: !downloadsIsland.isCompleting
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        readonly property color xColor: abortArea.containsMouse ? "#FFFFFF" : "#F5F5F7"

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: abortGlyph.xColor
                            strokeWidth: 2.1
                            capStyle: ShapePath.RoundCap

                            startX: 2.2
                            startY: 2.2
                            PathLine { x: 9.8; y: 9.8 }
                        }

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: abortGlyph.xColor
                            strokeWidth: 2.1
                            capStyle: ShapePath.RoundCap

                            startX: 9.8
                            startY: 2.2
                            PathLine { x: 2.2; y: 9.8 }
                        }
                    }

                    // Crisp Checkmark glyph (Completion Hold)
                    Shape {
                        visible: downloadsIsland.isCompleting
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: downloadsIsland.accent
                            strokeWidth: 2.2
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            startX: 2.5
                            startY: 7.4
                            PathLine { x: 5.8; y: 10.6 }
                            PathLine { x: 11.5; y: 3.8 }
                        }
                    }
                }

                MouseArea {
                    id: abortArea
                    anchors.fill: parent
                    enabled: downloadsIsland.hasItem && !downloadsIsland.isCompleting
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: DownloadService.abortDownload(downloadsIsland.dl)
                }
            }
        }
    }
}
