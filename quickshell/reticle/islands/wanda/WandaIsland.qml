import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: wandaIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property int dockedMinimalWidth: 32
    readonly property color accent: Theme.wandaOrange
    readonly property string displayedQuote: WandaService.quoteText.length > 0
        ? WandaService.quoteText
        : (WandaService.loading ? "Consulting Wanda the Fish…" : "Click to ask Wanda for wisdom.")
    readonly property string displayedAuthor: WandaService.quoteAuthor

    // Exact loop-free extended pill geometry:
    // extendedWidth (368) - outer margins (28) - dialog inner padding (28) = 312px text width
    readonly property int extendedWidth: 368
    readonly property int outerPad: 14
    readonly property int topBarHeight: 30
    readonly property int layoutSpacing: 10
    readonly property int dialogPadH: 14
    readonly property int dialogPadV: 12
    readonly property int quoteInnerWidth: extendedWidth - (outerPad * 2) - (dialogPadH * 2)
    readonly property int authorSpacing: 8

    // Measured directly from the real wrapped Text items (fixed width => zero binding loops)
    readonly property int measuredQuoteContentHeight: Math.ceil(quoteBodyText.implicitHeight)
        + (displayedAuthor.length > 0 ? (authorSpacing + Math.ceil(authorText.implicitHeight)) : 0)

    readonly property int preferredExtendedHeight: {
        // outer top/bottom (28) + topBar (30) + spacing (10) + dialog pad + border (26) + content + 2px descent buffer
        const chromeAndPadding = (outerPad * 2) + topBarHeight + layoutSpacing + (dialogPadV * 2) + 4;
        return Math.max(136, Math.min(320, chromeAndPadding + measuredQuoteContentHeight));
    }

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : extendedWidth
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : preferredExtendedHeight

    function onMinimalClick() {
        WandaService.nextQuote();
    }

    Component.onCompleted: {
        WandaService.ensureInitialQuote();
    }

    // Crisp vector copy / checkmark icon
    component CopyGlyph: Shape {
        id: copyIcon
        property bool checked: false
        property color iconColor: "#F5F5F7"
        implicitWidth: 14
        implicitHeight: 14
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: copyIcon.checked ? "transparent" : copyIcon.iconColor
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 5.2
            startY: 5.0
            PathLine { x: 11.2; y: 5.0 }
            PathQuad { x: 12.2; y: 6.0; controlX: 12.2; controlY: 5.0 }
            PathLine { x: 12.2; y: 11.6 }
            PathQuad { x: 11.2; y: 12.6; controlX: 12.2; controlY: 12.6 }
            PathLine { x: 5.2; y: 12.6 }
            PathQuad { x: 4.2; y: 11.6; controlX: 4.2; controlY: 12.6 }
            PathLine { x: 4.2; y: 6.0 }
            PathQuad { x: 5.2; y: 5.0; controlX: 4.2; controlY: 5.0 }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: copyIcon.checked ? "transparent" : copyIcon.iconColor
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 9.6
            startY: 3.0
            PathLine { x: 9.6; y: 2.6 }
            PathQuad { x: 8.6; y: 1.6; controlX: 9.6; controlY: 1.6 }
            PathLine { x: 2.8; y: 1.6 }
            PathQuad { x: 1.8; y: 2.6; controlX: 1.8; controlY: 1.6 }
            PathLine { x: 1.8; y: 8.4 }
            PathQuad { x: 2.8; y: 9.4; controlX: 1.8; controlY: 9.4 }
            PathLine { x: 3.1; y: 9.4 }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: copyIcon.checked ? Theme.positive : "transparent"
            strokeWidth: 2.0
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 2.5
            startY: 7.4
            PathLine { x: 5.8; y: 10.6 }
            PathLine { x: 11.8; y: 3.8 }
        }
    }

    // Crisp vector refresh / cycle arrow icon
    component RefreshGlyph: Shape {
        id: refreshIcon
        property color iconColor: "#F5F5F7"
        implicitWidth: 14
        implicitHeight: 14
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: refreshIcon.iconColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 7.0
                centerY: 7.0
                radiusX: 4.6
                radiusY: 4.6
                startAngle: -50
                sweepAngle: 292
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: refreshIcon.iconColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 9.8
            startY: 2.0
            PathLine { x: 10.4; y: 4.9 }
            PathLine { x: 7.5; y: 4.7 }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Idling Clownfish Sprite)
    // =========================================================================
    Item {
        id: minimalView
        visible: wandaIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        ClownfishSprite {
            anchors.centerIn: parent
            width: 24
            height: 24
            animated: minimalView.visible
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — Wanda Quote Dialog, pure #000000)
    // =========================================================================
    Item {
        id: extendedView
        visible: wandaIsland.stage !== "minimal"
        anchors.fill: parent

        onVisibleChanged: {
            if (visible) {
                WandaService.ensureInitialQuote();
                quoteFlickable.contentY = 0;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: wandaIsland.outerPad
            spacing: wandaIsland.layoutSpacing

            // Top Bar: Clownfish + Title/Subtitle on left; Copy & New Quote buttons on right
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: wandaIsland.topBarHeight
                spacing: 8

                ClownfishSprite {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    animated: extendedView.visible
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: "Wanda"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Free the Fish"
                        color: wandaIsland.accent
                        opacity: 0.85
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                // Compact Frosted Copy Button (morphs cleanly to inline "Copied" pill)
                Rectangle {
                    id: copyBtn
                    Layout.preferredWidth: WandaService.copied ? (copiedText.implicitWidth + 28) : 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: WandaService.copied
                        ? Theme.accentSurface(Theme.positive, 0.22)
                        : (copyArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                    scale: copyArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on Layout.preferredWidth {
                        NumberAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.scaledDuration(90)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 4

                        CopyGlyph {
                            anchors.verticalCenter: parent.verticalCenter
                            checked: WandaService.copied
                            iconColor: copyArea.containsMouse ? "#FFFFFF" : "#D1D1D6"
                        }

                        Text {
                            id: copiedText
                            visible: WandaService.copied
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Copied"
                            color: Theme.positive
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        id: copyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WandaService.copyQuote()
                    }
                }

                // Compact Frosted New Quote (↻) Button
                Rectangle {
                    id: refreshBtn
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    radius: 14
                    color: refreshArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                    scale: refreshArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.scaledDuration(90)
                            easing.type: Easing.OutCubic
                        }
                    }

                    RefreshGlyph {
                        id: refreshGlyph
                        anchors.centerIn: parent
                        iconColor: refreshArea.containsMouse ? wandaIsland.accent : "#F5F5F7"

                        RotationAnimation {
                            id: spinAnim
                            target: refreshGlyph
                            from: 0
                            to: 360
                            duration: Theme.scaledDuration(340)
                            easing.type: Easing.OutCubic
                        }
                    }

                    MouseArea {
                        id: refreshArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            spinAnim.restart();
                            WandaService.nextQuote();
                        }
                    }
                }
            }

            // Quote Dialog Surface (auto-sizing frosted speech surface + overflow-safe Flickable)
            Rectangle {
                id: quoteDialogBox
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: quoteBoxHover.hovered
                    ? Qt.rgba(1, 1, 1, 0.075)
                    : Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: Qt.rgba(1.0, 0.478, 0.161, 0.20)
                clip: true
                antialiasing: true

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(150)
                        easing.type: Easing.OutCubic
                    }
                }

                HoverHandler {
                    id: quoteBoxHover
                    cursorShape: Qt.PointingHandCursor
                }

                Flickable {
                    id: quoteFlickable
                    anchors.fill: parent
                    anchors.leftMargin: wandaIsland.dialogPadH
                    anchors.rightMargin: wandaIsland.dialogPadH
                    anchors.topMargin: wandaIsland.dialogPadV
                    anchors.bottomMargin: wandaIsland.dialogPadV
                    clip: true
                    contentWidth: width
                    contentHeight: quoteContent.implicitHeight
                    interactive: contentHeight > height + 1
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick

                    readonly property bool overflows: contentHeight > height + 1
                    readonly property bool canScrollUp: overflows && contentY > 2
                    readonly property bool canScrollDown: overflows && (contentY < contentHeight - height - 2)

                    // Quick tap cycles quote while vertical drag / wheel scrolls overflowing quotes cleanly
                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        gesturePolicy: TapHandler.ReleaseWithinBounds
                        onTapped: {
                            spinAnim.restart();
                            WandaService.nextQuote();
                        }
                    }

                    Column {
                        id: quoteContent
                        width: quoteFlickable.width > 0 ? quoteFlickable.width : wandaIsland.quoteInnerWidth
                        spacing: wandaIsland.authorSpacing

                        property real textReveal: 1.0
                        opacity: textReveal

                        Connections {
                            target: WandaService
                            function onQuoteRevisionChanged() {
                                quoteFlickable.contentY = 0;
                                quoteFadeAnim.restart();
                            }
                        }

                        NumberAnimation {
                            id: quoteFadeAnim
                            target: quoteContent
                            property: "textReveal"
                            from: 0.25
                            to: 1.0
                            duration: Theme.scaledDuration(220)
                            easing.type: Easing.OutCubic
                        }

                        // Full unwrapped/re-wrapped quote text — ZERO elide, ZERO maximumLineCount
                        Text {
                            id: quoteBodyText
                            width: quoteContent.width
                            text: wandaIsland.displayedQuote
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            lineHeight: 1.35
                            wrapMode: Text.Wrap
                            verticalAlignment: Text.AlignTop
                            textFormat: Text.PlainText
                        }

                        // Full author attribution — wraps cleanly if long, never elided
                        Text {
                            id: authorText
                            visible: wandaIsland.displayedAuthor.length > 0
                            width: quoteContent.width
                            text: "— " + wandaIsland.displayedAuthor
                            color: "#AEAEB2"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.italic: true
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignRight
                            textFormat: Text.PlainText
                        }
                    }
                }

                // Subtle top scroll-fade cue strictly when scrolled down inside an overflowing quote
                Rectangle {
                    visible: quoteFlickable.canScrollUp
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 1
                    height: 16
                    radius: 11
                    enabled: false
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#EB0D0D0E" }
                        GradientStop { position: 1.0; color: "#000D0D0E" }
                    }
                }

                // Subtle bottom scroll-fade cue strictly when a quote exceeds the 320px pill cap
                Rectangle {
                    visible: quoteFlickable.canScrollDown
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 1
                    height: 22
                    radius: 11
                    enabled: false
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#000D0D0E" }
                        GradientStop { position: 1.0; color: "#F20D0D0E" }
                    }
                }
            }
        }
    }
}
