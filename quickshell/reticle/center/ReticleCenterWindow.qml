import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import "../core"
import "../components"
import "../services"
import "../settings/components"

FloatingWindow {
    id: centerWin

    visible: CenterService.windowOpen
    title: "Reticle Shell Center"
    color: "transparent"

    implicitWidth: 880
    implicitHeight: 680
    minimumSize: Qt.size(740, 560)

    onClosed: CenterService.closeCenter()

    readonly property var tabOptions: [
        { value: "overview", label: "Overview" },
        { value: "keybinds", label: "Keybinds" },
        { value: "readme", label: "README" },
        { value: "hardware", label: "Hardware" }
    ]

    onVisibleChanged: {
        if (visible) {
            bodyFlick.contentY = 0;
            Qt.callLater(() => rootFocusScope.forceActiveFocus());
        }
    }

    Component.onCompleted: {
        if (visible) {
            bodyFlick.contentY = 0;
            Qt.callLater(() => rootFocusScope.forceActiveFocus());
        }
    }

    Connections {
        target: CenterService
        function onActiveTabChanged() {
            bodyFlick.contentY = 0;
        }
    }

    // Inline Action Card component for the 2x2 Frosted Action Grid (strict Apple HIG elevation)
    component CenterActionCard: Rectangle {
        id: actionCard

        property string title: ""
        property string subtitle: ""
        property string iconKind: "settings" // "settings" | "update" | "islands" | "readme"
        property color badgeColor: Theme.toggleActiveBlue
        property string statusTag: ""
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredHeight: 72
        radius: 12
        color: cardArea.pressed
            ? Qt.rgba(1, 1, 1, 0.14)
            : (cardArea.containsMouse ? Qt.rgba(1, 1, 1, 0.105) : Qt.rgba(1, 1, 1, 0.06))
        border.width: 1
        border.color: cardArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
        scale: cardArea.pressed ? 0.985 : 1.0
        antialiasing: true

        Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            // Concentric semantic icon squircle
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 10
                color: Theme.accentSurface(actionCard.badgeColor, cardArea.containsMouse ? 0.28 : 0.20)
                antialiasing: true

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic } }

                SettingsGearIcon {
                    visible: actionCard.iconKind === "settings"
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: "#FFFFFF"
                }

                // System Update (pacman arrow-into-box / refresh-download glyph)
                Shape {
                    visible: actionCard.iconKind === "update"
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 2.0
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 10.0; startY: 3.0
                        PathLine { x: 10.0; y: 12.8 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 2.0
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 6.2; startY: 9.2
                        PathLine { x: 10.0; y: 13.0 }
                        PathLine { x: 13.8; y: 9.2 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.9
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 4.0; startY: 14.2
                        PathLine { x: 4.0; y: 16.4 }
                        PathLine { x: 16.0; y: 16.4 }
                        PathLine { x: 16.0; y: 14.2 }
                    }
                }

                // Islands Studio (capsule + modular pills glyph)
                Shape {
                    visible: actionCard.iconKind === "islands"
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "#FFFFFF"
                        strokeColor: "transparent"
                        startX: 3.0; startY: 4.5
                        PathLine { x: 17.0; y: 4.5 }
                        PathArc { x: 17.0; y: 9.5; radiusX: 2.5; radiusY: 2.5 }
                        PathLine { x: 3.0; y: 9.5 }
                        PathArc { x: 3.0; y: 4.5; radiusX: 2.5; radiusY: 2.5 }
                    }
                    ShapePath {
                        fillColor: Qt.rgba(1, 1, 1, 0.72)
                        strokeColor: "transparent"
                        startX: 3.5; startY: 12.0
                        PathLine { x: 9.0; y: 12.0 }
                        PathArc { x: 9.0; y: 16.0; radiusX: 2.0; radiusY: 2.0 }
                        PathLine { x: 3.5; y: 16.0 }
                        PathArc { x: 3.5; y: 12.0; radiusX: 2.0; radiusY: 2.0 }
                    }
                    ShapePath {
                        fillColor: Qt.rgba(1, 1, 1, 0.72)
                        strokeColor: "transparent"
                        startX: 12.0; startY: 12.0
                        PathLine { x: 16.5; y: 12.0 }
                        PathArc { x: 16.5; y: 16.0; radiusX: 2.0; radiusY: 2.0 }
                        PathLine { x: 12.0; y: 16.0 }
                        PathArc { x: 12.0; y: 12.0; radiusX: 2.0; radiusY: 2.0 }
                    }
                }

                // Field Manual / README (crisp book/document lines glyph)
                Shape {
                    visible: actionCard.iconKind === "readme"
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.8
                        joinStyle: ShapePath.RoundJoin
                        startX: 4.5; startY: 3.0
                        PathLine { x: 13.0; y: 3.0 }
                        PathLine { x: 16.0; y: 6.0 }
                        PathLine { x: 16.0; y: 17.0 }
                        PathLine { x: 4.5; y: 17.0 }
                        PathLine { x: 4.5; y: 3.0 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.6
                        capStyle: ShapePath.RoundCap
                        startX: 7.4; startY: 9.0
                        PathLine { x: 13.2; y: 9.0 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: "#FFFFFF"
                        strokeWidth: 1.6
                        capStyle: ShapePath.RoundCap
                        startX: 7.4; startY: 12.6
                        PathLine { x: 12.0; y: 12.6 }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: actionCard.title
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        visible: actionCard.statusTag.length > 0
                        Layout.preferredWidth: statusLbl.implicitWidth + 12
                        Layout.preferredHeight: 18
                        radius: 9
                        color: Theme.accentSurface(Theme.positive, 0.22)
                        antialiasing: true

                        Text {
                            id: statusLbl
                            anchors.centerIn: parent
                            text: actionCard.statusTag
                            color: Theme.positive
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                Text {
                    Layout.fillWidth: true
                    text: actionCard.subtitle
                    color: Qt.rgba(1, 1, 1, 0.56)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    lineHeight: 1.25
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Text {
                text: "›"
                color: cardArea.containsMouse ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.34)
                font.family: Theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Medium
                textFormat: Text.PlainText

                Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: cardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actionCard.triggered()
        }
    }

    // Inline Hardware Capability Tile (Hardware Tab)
    component HardwareCapTile: Rectangle {
        id: capTile

        property string title: ""
        property string value: ""
        property string detail: ""
        property bool detected: false

        Layout.fillWidth: true
        Layout.preferredHeight: 74
        radius: 12
        color: Qt.rgba(1, 1, 1, 0.055)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.07)
        antialiasing: true

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 7

                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: capTile.detected ? Theme.positive : Qt.rgba(1, 1, 1, 0.28)
                    antialiasing: true
                }

                Text {
                    Layout.fillWidth: true
                    text: capTile.title
                    color: Qt.rgba(1, 1, 1, 0.58)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Text {
                Layout.fillWidth: true
                text: capTile.value
                color: capTile.detected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.50)
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                visible: capTile.detail.length > 0
                text: capTile.detail
                color: Qt.rgba(1, 1, 1, 0.42)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }
    }

    // Outer translucent rounded obsidian glass shell (native Hyprland blur shines through)
    Rectangle {
        id: windowShell
        anchors.fill: parent
        radius: 16
        color: Qt.rgba(12 / 255.0, 12 / 255.0, 16 / 255.0, SettingsService.windowOpacity)
        clip: true
        antialiasing: true

        FocusScope {
            id: rootFocusScope
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    CenterService.closeCenter();
                    event.accepted = true;
                    return;
                }
                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_1) {
                    CenterService.selectTab("overview");
                    event.accepted = true;
                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_2) {
                    CenterService.selectTab("keybinds");
                    event.accepted = true;
                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_3) {
                    CenterService.selectTab("readme");
                    event.accepted = true;
                } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_4) {
                    CenterService.selectTab("hardware");
                    event.accepted = true;
                }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // =============================================================
                // 1. HEADER BAR
                // =============================================================
                Rectangle {
                    id: headerBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 58
                    color: Qt.rgba(20 / 255.0, 20 / 255.0, 25 / 255.0, Math.min(0.95, SettingsService.windowOpacity + 0.04))

                    // Left: Reticle wordmark/mark + by KAOUNASNIK badge + v0.7 badge
                    RowLayout {
                        id: headerLeft
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7

                        ReticleBrandLogo {
                            Layout.alignment: Qt.AlignVCenter
                            logoHeight: 22
                        }

                        // by KAOUNASNIK metallic/blue accent pill badge
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: authorTxt.implicitWidth + 12
                            Layout.preferredHeight: 20
                            radius: 10
                            color: Theme.accentSurface(Theme.connectivity, 0.16)
                            antialiasing: true

                            Text {
                                id: authorTxt
                                anchors.centerIn: parent
                                text: "by KAOUNASNIK"
                                color: "#82CFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.3
                                textFormat: Text.PlainText
                            }
                        }

                        // Version pill badge (hides cleanly below 800px to keep center tabs unobstructed)
                        Rectangle {
                            visible: headerBar.width >= 800
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: verTxt.implicitWidth + 12
                            Layout.preferredHeight: 20
                            radius: 10
                            color: Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            Text {
                                id: verTxt
                                anchors.centerIn: parent
                                text: CenterService.appVersion
                                color: Qt.rgba(1, 1, 1, 0.62)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    // Center: Apple-style segmented tab switcher (Overview · Keybinds · README · Hardware)
                    SettingsSegmentedControl {
                        id: tabSwitcher
                        anchors.centerIn: parent
                        options: centerWin.tabOptions
                        currentValue: CenterService.activeTab
                        segmentMinWidth: 66
                        onSelected: value => CenterService.selectTab(value)
                    }

                    // Right: Detected hardware badge + macOS close button
                    RowLayout {
                        id: headerRight
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        // Detected hardware profile badge (clickable -> jumps to Hardware tab)
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: Math.min(184, hwBadgeRow.implicitWidth + 16)
                            Layout.preferredHeight: 24
                            radius: 12
                            color: hwBadgeArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

                            RowLayout {
                                id: hwBadgeRow
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 14)
                                spacing: 6

                                Rectangle {
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: CenterService.hardwareSummary.formFactor === "2-in-1"
                                        ? Theme.telemetry
                                        : (CenterService.hardwareSummary.formFactor === "laptop" ? Theme.positive : Theme.neutral)
                                    antialiasing: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: CenterService.hardwareSummary.profileBadge || "Reticle Host"
                                    color: Qt.rgba(1, 1, 1, 0.82)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                id: hwBadgeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: CenterService.selectTab("hardware")
                            }
                        }

                        // macOS-inspired close button (×)
                        Rectangle {
                            id: closeBtn
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            radius: 9
                            color: closeArea.pressed
                                ? Qt.darker("#FF5F57", 1.15)
                                : (closeArea.containsMouse ? "#FF5F57" : Qt.rgba(1, 1, 1, 0.14))
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                            }

                            Shape {
                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                opacity: closeArea.containsMouse ? 0.96 : 0.70
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: closeArea.containsMouse ? "#4D0000" : "#FFFFFF"
                                    strokeWidth: 1.5
                                    capStyle: ShapePath.RoundCap
                                    startX: 1.4; startY: 1.4
                                    PathLine { x: 6.6; y: 6.6 }
                                }
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: closeArea.containsMouse ? "#4D0000" : "#FFFFFF"
                                    strokeWidth: 1.5
                                    capStyle: ShapePath.RoundCap
                                    startX: 6.6; startY: 1.4
                                    PathLine { x: 1.4; y: 6.6 }
                                }
                            }

                            MouseArea {
                                id: closeArea
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: CenterService.closeCenter()
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }
                }

                // =============================================================
                // 2. MAIN SCROLLABLE BODY
                // =============================================================
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Flickable {
                        id: bodyFlick
                        anchors.fill: parent
                        contentWidth: width
                        contentHeight: Math.max(height, pageContainer.implicitHeight + 40)
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Item {
                            id: pageContainer
                            width: Math.min(740, Math.max(320, bodyFlick.width - 48))
                            x: Math.round((bodyFlick.width - width) * 0.5)
                            y: 20
                            implicitHeight: {
                                if (CenterService.activeTab === "keybinds") return keybindsTabCol.implicitHeight;
                                if (CenterService.activeTab === "readme") return readmeTabCol.implicitHeight;
                                if (CenterService.activeTab === "hardware") return hardwareTabCol.implicitHeight;
                                return overviewTabCol.implicitHeight;
                            }
                            height: implicitHeight

                            // =================================================
                            // TAB 1: OVERVIEW
                            // =================================================
                            ColumnLayout {
                                id: overviewTabCol
                                visible: CenterService.activeTab === "overview"
                                width: parent.width
                                spacing: 14

                                // Hero 16:9 Trailer Stage (centered, max-width 680px, balanced above-the-fold)
                                TrailerStage {
                                    id: heroStage
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: Math.min(
                                        680,
                                        overviewTabCol.width,
                                        Math.max(460, Math.round((bodyFlick.height - 238) * 16.0 / 9.0))
                                    )
                                    Layout.preferredHeight: Math.round(Layout.preferredWidth * 9.0 / 16.0)
                                    active: CenterService.windowOpen && CenterService.activeTab === "overview"
                                }

                                // Centered Row of Social & Repo Link Pills
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Row {
                                        id: socialRow
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 10

                                        // 1. GitHub Pill
                                        Rectangle {
                                            width: ghRow.implicitWidth + 24
                                            height: 32
                                            radius: 16
                                            color: ghArea.pressed
                                                ? Qt.rgba(1, 1, 1, 0.18)
                                                : (ghArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                                            scale: ghArea.pressed ? 0.96 : 1.0
                                            antialiasing: true

                                            Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                            Row {
                                                id: ghRow
                                                anchors.centerIn: parent
                                                spacing: 7

                                                // Crisp GitHub mark (simplified vector octocat/branch silhouette)
                                                Shape {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 14
                                                    height: 14
                                                    preferredRendererType: Shape.CurveRenderer
                                                    antialiasing: true

                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: "#F5F5F7"
                                                        strokeWidth: 1.55
                                                        capStyle: ShapePath.RoundCap
                                                        PathAngleArc {
                                                            centerX: 4.0; centerY: 3.6
                                                            radiusX: 1.8; radiusY: 1.8
                                                            startAngle: 0; sweepAngle: 360
                                                        }
                                                    }
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: "#F5F5F7"
                                                        strokeWidth: 1.55
                                                        capStyle: ShapePath.RoundCap
                                                        PathAngleArc {
                                                            centerX: 10.5; centerY: 4.5
                                                            radiusX: 1.8; radiusY: 1.8
                                                            startAngle: 0; sweepAngle: 360
                                                        }
                                                    }
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: "#F5F5F7"
                                                        strokeWidth: 1.55
                                                        capStyle: ShapePath.RoundCap
                                                        PathAngleArc {
                                                            centerX: 4.0; centerY: 10.8
                                                            radiusX: 1.8; radiusY: 1.8
                                                            startAngle: 0; sweepAngle: 360
                                                        }
                                                    }
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: "#F5F5F7"
                                                        strokeWidth: 1.5
                                                        capStyle: ShapePath.RoundCap
                                                        startX: 4.0; startY: 5.4
                                                        PathLine { x: 4.0; y: 9.0 }
                                                    }
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: "#F5F5F7"
                                                        strokeWidth: 1.5
                                                        capStyle: ShapePath.RoundCap
                                                        startX: 10.5; startY: 6.3
                                                        PathQuad { x: 4.4; y: 9.2; controlX: 10.2; controlY: 9.2 }
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "GitHub"
                                                    color: "#FFFFFF"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                    textFormat: Text.PlainText
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "kaounasnik/reticle-shell"
                                                    color: Qt.rgba(1, 1, 1, 0.54)
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 11
                                                    textFormat: Text.PlainText
                                                }
                                            }

                                            MouseArea {
                                                id: ghArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: CenterService.openUrl(CenterService.githubUrl)
                                            }
                                        }

                                        // 2. Instagram Pill + Copy-Link Micro-Button
                                        Rectangle {
                                            width: igRow.implicitWidth + 18
                                            height: 32
                                            radius: 16
                                            color: igMainArea.pressed
                                                ? Qt.rgba(1, 1, 1, 0.18)
                                                : ((igMainArea.containsMouse || igCopyArea.containsMouse) ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                                            scale: igMainArea.pressed ? 0.96 : 1.0
                                            antialiasing: true

                                            Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                            Row {
                                                id: igRow
                                                anchors.centerIn: parent
                                                spacing: 7

                                                // Clickable Instagram label + vector icon
                                                Item {
                                                    width: igOpenRow.implicitWidth
                                                    height: 24
                                                    anchors.verticalCenter: parent.verticalCenter

                                                    Row {
                                                        id: igOpenRow
                                                        anchors.centerIn: parent
                                                        spacing: 6

                                                        Shape {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 14
                                                            height: 14
                                                            preferredRendererType: Shape.CurveRenderer
                                                            antialiasing: true

                                                            ShapePath {
                                                                fillColor: "transparent"
                                                                strokeColor: "#F5F5F7"
                                                                strokeWidth: 1.45
                                                                startX: 4.0; startY: 1.8
                                                                PathLine { x: 10.0; y: 1.8 }
                                                                PathQuad { x: 12.2; y: 4.0; controlX: 12.2; controlY: 1.8 }
                                                                PathLine { x: 12.2; y: 10.0 }
                                                                PathQuad { x: 10.0; y: 12.2; controlX: 12.2; controlY: 12.2 }
                                                                PathLine { x: 4.0; y: 12.2 }
                                                                PathQuad { x: 1.8; y: 10.0; controlX: 1.8; controlY: 12.2 }
                                                                PathLine { x: 1.8; y: 4.0 }
                                                                PathQuad { x: 4.0; y: 1.8; controlX: 1.8; controlY: 1.8 }
                                                            }
                                                            ShapePath {
                                                                fillColor: "transparent"
                                                                strokeColor: "#F5F5F7"
                                                                strokeWidth: 1.4
                                                                PathAngleArc {
                                                                    centerX: 7.0; centerY: 7.0
                                                                    radiusX: 2.3; radiusY: 2.3
                                                                    startAngle: 0; sweepAngle: 360
                                                                }
                                                            }
                                                            ShapePath {
                                                                fillColor: "#F5F5F7"
                                                                strokeColor: "transparent"
                                                                PathAngleArc {
                                                                    centerX: 10.0; centerY: 4.0
                                                                    radiusX: 0.8; radiusY: 0.8
                                                                    startAngle: 0; sweepAngle: 360
                                                                }
                                                            }
                                                        }

                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: "Instagram"
                                                            color: "#FFFFFF"
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 12
                                                            font.weight: Font.DemiBold
                                                            textFormat: Text.PlainText
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: igMainArea
                                                        anchors.fill: parent
                                                        anchors.margins: -4
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: CenterService.openUrl(CenterService.instagramUrl)
                                                    }
                                                }

                                                // Subtle vertical divider
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 1
                                                    height: 14
                                                    color: Qt.rgba(1, 1, 1, 0.14)
                                                }

                                                // Quick Copy-Link micro-button (concentric radius 10)
                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: igCopyTxt.implicitWidth + 12
                                                    height: 20
                                                    radius: 10
                                                    color: CenterService.instagramCopied
                                                        ? Theme.accentSurface(Theme.positive, 0.26)
                                                        : (igCopyArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                                    antialiasing: true

                                                    Text {
                                                        id: igCopyTxt
                                                        anchors.centerIn: parent
                                                        text: CenterService.instagramCopied ? "Copied" : "Copy"
                                                        color: CenterService.instagramCopied ? Theme.positive : Qt.rgba(1, 1, 1, 0.78)
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                        textFormat: Text.PlainText
                                                    }

                                                    MouseArea {
                                                        id: igCopyArea
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: CenterService.copyInstagramUrl()
                                                    }
                                                }
                                            }
                                        }

                                        // 3. Email Pill (copies address + mailto, or shows inline hint)
                                        Rectangle {
                                            width: mailRow.implicitWidth + 24
                                            height: 32
                                            radius: 16
                                            color: CenterService.emailFeedback.length > 0 && !CenterService.emailFeedbackIsHint
                                                ? Theme.accentSurface(Theme.positive, 0.24)
                                                : (mailArea.pressed
                                                    ? Qt.rgba(1, 1, 1, 0.18)
                                                    : (mailArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)))
                                            scale: mailArea.pressed ? 0.96 : 1.0
                                            antialiasing: true

                                            Behavior on color { ColorAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                            Row {
                                                id: mailRow
                                                anchors.centerIn: parent
                                                spacing: 7

                                                Shape {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 14
                                                    height: 14
                                                    preferredRendererType: Shape.CurveRenderer
                                                    antialiasing: true

                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: (CenterService.emailFeedback.length > 0 && !CenterService.emailFeedbackIsHint)
                                                            ? Theme.positive
                                                            : "#F5F5F7"
                                                        strokeWidth: 1.45
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 1.8; startY: 3.2
                                                        PathLine { x: 12.2; y: 3.2 }
                                                        PathLine { x: 12.2; y: 10.8 }
                                                        PathLine { x: 1.8; y: 10.8 }
                                                        PathLine { x: 1.8; y: 3.2 }
                                                    }
                                                    ShapePath {
                                                        fillColor: "transparent"
                                                        strokeColor: (CenterService.emailFeedback.length > 0 && !CenterService.emailFeedbackIsHint)
                                                            ? Theme.positive
                                                            : "#F5F5F7"
                                                        strokeWidth: 1.4
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 2.2; startY: 3.8
                                                        PathLine { x: 7.0; y: 7.6 }
                                                        PathLine { x: 11.8; y: 3.8 }
                                                    }
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: (CenterService.emailFeedback.length > 0 && !CenterService.emailFeedbackIsHint)
                                                        ? CenterService.emailFeedback
                                                        : "Email"
                                                    color: (CenterService.emailFeedback.length > 0 && !CenterService.emailFeedbackIsHint)
                                                        ? Theme.positive
                                                        : "#FFFFFF"
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 12
                                                    font.weight: Font.DemiBold
                                                    textFormat: Text.PlainText
                                                }
                                            }

                                            MouseArea {
                                                id: mailArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: CenterService.triggerEmail()
                                            }
                                        }
                                    }

                                    // Subtle inline hint strictly when contactEmail is empty and user clicks Email
                                    Text {
                                        visible: CenterService.emailFeedback.length > 0 && CenterService.emailFeedbackIsHint
                                        Layout.alignment: Qt.AlignHCenter
                                        text: CenterService.emailFeedback
                                        color: Qt.rgba(1, 1, 1, 0.56)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }
                                }

                                // 2x2 Frosted Action Grid (aligned with Hero Stage width)
                                GridLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: Math.min(680, overviewTabCol.width)
                                    columns: 2
                                    columnSpacing: 12
                                    rowSpacing: 12

                                    CenterActionCard {
                                        title: "Reticle Settings"
                                        subtitle: "Configure islands, home profiles, Wi-Fi, shortcuts & scale"
                                        iconKind: "settings"
                                        badgeColor: Theme.toggleActiveBlue
                                        onTriggered: SettingsService.openSettings("")
                                    }

                                    CenterActionCard {
                                        title: "System Update"
                                        subtitle: "Run sudo pacman -Syu interactively in your terminal"
                                        iconKind: "update"
                                        badgeColor: Theme.positive
                                        statusTag: CenterService.updateLaunched ? "Launched" : ""
                                        onTriggered: CenterService.runSystemUpdate()
                                    }

                                    CenterActionCard {
                                        title: "Islands Studio"
                                        subtitle: "Customize Home dashboard profiles and live island layouts"
                                        iconKind: "islands"
                                        badgeColor: Theme.focus
                                        onTriggered: SettingsService.openCategory("islands")
                                    }

                                    CenterActionCard {
                                        title: "Field Manual (README)"
                                        subtitle: "Read Reticle Shell documentation, IPC & setup notes"
                                        iconKind: "readme"
                                        badgeColor: Theme.telemetry
                                        onTriggered: CenterService.selectTab("readme")
                                    }
                                }
                            }

                            // =================================================
                            // TAB 2: KEYBINDS REFERENCE
                            // =================================================
                            ColumnLayout {
                                id: keybindsTabCol
                                visible: CenterService.activeTab === "keybinds"
                                width: parent.width
                                spacing: 12

                                KeybindsReferenceView {
                                    Layout.fillWidth: true
                                    showOpenConfigButton: true
                                }
                            }

                            // =================================================
                            // TAB 3: README VIEWER
                            // =================================================
                            ColumnLayout {
                                id: readmeTabCol
                                visible: CenterService.activeTab === "readme"
                                width: parent.width
                                spacing: 12

                                // Subtle README header bar (path + Reload button)
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 42
                                    radius: 11
                                    color: Qt.rgba(1, 1, 1, 0.055)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.07)
                                    antialiasing: true

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        Text {
                                            Layout.fillWidth: true
                                            text: CenterService.readmePath
                                            color: Qt.rgba(1, 1, 1, 0.68)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideMiddle
                                            textFormat: Text.PlainText
                                        }

                                        Rectangle {
                                            visible: !CenterService.readmeFound
                                            Layout.preferredWidth: fallbackTag.implicitWidth + 12
                                            Layout.preferredHeight: 20
                                            radius: 10
                                            color: Qt.rgba(1, 1, 1, 0.08)
                                            antialiasing: true

                                            Text {
                                                id: fallbackTag
                                                anchors.centerIn: parent
                                                text: "Built-in Preview"
                                                color: Qt.rgba(1, 1, 1, 0.56)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                font.weight: Font.Medium
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        SettingsPillButton {
                                            label: CenterService.readmeLoading ? "Reloading..." : "Reload"
                                            onTriggered: CenterService.reloadReadme()
                                        }
                                    }
                                }

                                // Frosted Markdown reading surface
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: mdViewer.implicitHeight + 36
                                    radius: 14
                                    color: Qt.rgba(1, 1, 1, 0.045)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.07)
                                    antialiasing: true

                                    MarkdownViewer {
                                        id: mdViewer
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 18
                                        markdownText: CenterService.readmeContent.length > 0
                                            ? CenterService.readmeContent
                                            : CenterService.fallbackReadmeContent
                                    }
                                }
                            }

                            // =================================================
                            // TAB 3: HARDWARE PROFILE
                            // =================================================
                            ColumnLayout {
                                id: hardwareTabCol
                                visible: CenterService.activeTab === "hardware"
                                width: parent.width
                                spacing: 14

                                // Hardware identity header card
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 74
                                    radius: 13
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.08)
                                    antialiasing: true

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        spacing: 12

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 3

                                            Text {
                                                Layout.fillWidth: true
                                                text: CenterService.hardwareSummary.model || "Linux Host"
                                                color: "#FFFFFF"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 15
                                                font.weight: Font.Bold
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: (CenterService.hardwareSummary.osName || "CachyOS")
                                                    + (CenterService.hardwareSummary.kernel ? ("  ·  Linux " + CenterService.hardwareSummary.kernel) : "")
                                                    + (CenterService.hardwareSummary.displayResolution ? ("  ·  " + CenterService.hardwareSummary.displayResolution) : "")
                                                color: Qt.rgba(1, 1, 1, 0.56)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: profilePillTxt.implicitWidth + 18
                                            Layout.preferredHeight: 26
                                            radius: 13
                                            color: Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                                            antialiasing: true

                                            Text {
                                                id: profilePillTxt
                                                anchors.centerIn: parent
                                                text: CenterService.hardwareSummary.profileBadge || "Reticle Host"
                                                color: "#FFFFFF"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }
                                }

                                // 2x3 Hardware Capabilities Grid
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 10
                                    rowSpacing: 10

                                    HardwareCapTile {
                                        title: "Battery"
                                        detected: !!CenterService.hardwareSummary.hasBattery
                                        value: detected
                                            ? ((CenterService.hardwareSummary.batteryCapacity >= 0
                                                ? (CenterService.hardwareSummary.batteryCapacity + "% · ")
                                                : "") + (CenterService.hardwareSummary.batteryStatus || "Present"))
                                            : "AC Workstation"
                                        detail: detected
                                            ? (CenterService.hardwareSummary.batteryName || "BAT0")
                                            : "No internal battery detected"
                                    }

                                    HardwareCapTile {
                                        title: "Display Scale"
                                        detected: true
                                        value: Math.round(SettingsService.activeUiScale * 100) + "% Shell · "
                                            + Number(CenterService.hardwareSummary.monitorScale || 1.0).toFixed(2).replace(/\.00$/, ".0") + "× Monitor"
                                        detail: (CenterService.hardwareSummary.displayName || "Primary")
                                            + (CenterService.hardwareSummary.displayResolution ? (" · " + CenterService.hardwareSummary.displayResolution) : "")
                                    }

                                    HardwareCapTile {
                                        title: "Touchscreen"
                                        detected: !!CenterService.hardwareSummary.hasTouchscreen
                                        value: detected ? "Detected" : "Not Detected"
                                        detail: detected
                                            ? (CenterService.hardwareSummary.touchscreenDevice || "Direct touch input")
                                            : "Standard pointer workflow"
                                    }

                                    HardwareCapTile {
                                        title: "Wacom Digitizer"
                                        detected: !!CenterService.hardwareSummary.hasWacom
                                        value: detected ? "Detected" : "Not Detected"
                                        detail: detected
                                            ? (CenterService.hardwareSummary.wacomDevice || "Stylus pen input")
                                            : "No active stylus digitizer"
                                    }

                                    HardwareCapTile {
                                        title: "Tablet Mode Switch"
                                        detected: !!CenterService.hardwareSummary.hasTabletSwitch
                                        value: detected ? "SW_TABLET_MODE" : "Not Present"
                                        detail: detected
                                            ? (CenterService.hardwareSummary.tabletSwitchDevice || "Convertible hinge sensor")
                                            : "Clamshell / fixed chassis"
                                    }

                                    HardwareCapTile {
                                        title: "Keyboard Backlight"
                                        detected: !!CenterService.hardwareSummary.hasKbdBacklight
                                        value: detected ? "Hardware Synced" : "Not Present"
                                        detail: detected
                                            ? (CenterService.hardwareSummary.kbdBacklightDevice || "kbd_backlight")
                                            : "No ACPI backlight LED"
                                    }
                                }

                                // Tailored Quick-Start Tips (single clean frosted container with 1px hairlines)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Text {
                                        Layout.leftMargin: 4
                                        text: "Tailored Quick-Start Tips"
                                        color: Qt.rgba(1, 1, 1, 0.56)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: tipsCol.implicitHeight + 8
                                        radius: 13
                                        color: Qt.rgba(1, 1, 1, 0.05)
                                        border.width: 1
                                        border.color: Qt.rgba(1, 1, 1, 0.07)
                                        antialiasing: true

                                        ColumnLayout {
                                            id: tipsCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.topMargin: 4
                                            spacing: 0

                                            Repeater {
                                                model: CenterService.hardwareSummary.tips || []

                                                delegate: ColumnLayout {
                                                    id: tipRow
                                                    required property var modelData
                                                    required property int index

                                                    Layout.fillWidth: true
                                                    spacing: 0

                                                    Rectangle {
                                                        visible: tipRow.index > 0
                                                        Layout.fillWidth: true
                                                        Layout.leftMargin: 14
                                                        Layout.rightMargin: 14
                                                        Layout.preferredHeight: 1
                                                        color: Qt.rgba(1, 1, 1, 0.07)
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        Layout.leftMargin: 14
                                                        Layout.rightMargin: 14
                                                        Layout.topMargin: 10
                                                        Layout.bottomMargin: 10
                                                        spacing: 2

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(tipRow.modelData.title || "")
                                                            color: "#FFFFFF"
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 12
                                                            font.weight: Font.DemiBold
                                                            textFormat: Text.PlainText
                                                        }

                                                        Text {
                                                            Layout.fillWidth: true
                                                            text: String(tipRow.modelData.detail || "")
                                                            color: Qt.rgba(1, 1, 1, 0.58)
                                                            font.family: Theme.fontFamily
                                                            font.pixelSize: 11
                                                            lineHeight: 1.35
                                                            wrapMode: Text.WordWrap
                                                            textFormat: Text.PlainText
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Thin Apple-style overlay scrollbar
                    Rectangle {
                        visible: bodyFlick.contentHeight > bodyFlick.height + 2
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        width: 4
                        radius: 2
                        y: Math.max(4, Math.round(bodyFlick.visibleArea.yPosition * (bodyFlick.height - 8)) + 4)
                        height: Math.max(30, Math.round(bodyFlick.visibleArea.heightRatio * (bodyFlick.height - 8)))
                        color: Qt.rgba(1, 1, 1, 0.24)
                        antialiasing: true
                    }
                }

                // =============================================================
                // 3. STICKY TRANSLUCENT FOOTER BAR
                // =============================================================
                Rectangle {
                    id: footerBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    color: Qt.rgba(18 / 255.0, 18 / 255.0, 22 / 255.0, Math.min(0.96, SettingsService.windowOpacity + 0.06))

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        spacing: 12

                        SettingsToggle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 22
                            checked: CenterService.launchWelcomeOnStartup
                            onToggled: nextVal => CenterService.setLaunchWelcomeOnStartup(nextVal)
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: "Launch on Startup"
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Automatically open Reticle Shell Center on login"
                                color: Qt.rgba(1, 1, 1, 0.50)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        SettingsPillButton {
                            Layout.alignment: Qt.AlignVCenter
                            label: "Close"
                            primary: true
                            onTriggered: CenterService.closeCenter()
                        }
                    }
                }
            }
        }

        // Crisp 1px rgba(255,255,255,0.12) outer specular window rim
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            z: 999
            antialiasing: true
        }
    }
}
