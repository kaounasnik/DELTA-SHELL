import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: penIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property bool inProx: TabletService.stylusInProximity
    readonly property bool batAvail: TabletService.stylusBatteryAvailable
    readonly property int batStage: TabletService.stylusBatteryStage
    readonly property bool batCharging: TabletService.stylusBatteryCharging
    readonly property bool passthroughOn: TabletService.stylusPassthroughOverride

    readonly property color dynamicAccent: {
        if (passthroughOn) return Theme.amber;
        if (inProx) return Theme.toggleActiveBlue;
        if (batStage === 1) return Theme.critical;
        return Theme.positive;
    }

    readonly property string statusText: {
        if (inProx) return "In Proximity";
        if (batCharging) return "Charging";
        if (batAvail) return "Ready";
        return "Battery N/A";
    }

    readonly property color statusColor: {
        if (inProx) return Theme.toggleActiveBlue;
        if (batCharging || batStage >= 3) return Theme.positive;
        if (batStage === 2) return Theme.amber;
        if (batStage === 1) return Theme.critical;
        return Theme.textMuted;
    }

    function friendlyAction(act) {
        const a = String(act || "").toLowerCase();
        if (a === "radial_menu") return "Radial Menu";
        if (a === "right_click") return "Right Click";
        if (a === "middle_click") return "Middle Click";
        if (a === "undo") return "Undo";
        if (a === "redo") return "Redo";
        if (a === "screenshot_region") return "Screenshot";
        if (a === "toggle_osk") return "Keyboard";
        if (a === "open_launcher") return "Launcher";
        if (a === "open_controlcenter") return "Control Center";
        return "Pass-Through";
    }

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return 56;
    }

    implicitHeight: {
        if (stage === "expanded") return Math.ceil(expandedView.implicitHeight + 20);
        if (stage === "extended") return 88;
        return Theme.islandMinimalSize;
    }

    // Crisp SF-style angled Stylus vector glyph
    component StylusVectorGlyph: Shape {
        id: sg
        property real iconSize: 16
        property color glyphColor: Theme.textPrimary

        implicitWidth: iconSize
        implicitHeight: iconSize
        width: iconSize
        height: iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: sg.glyphColor
            strokeWidth: Math.max(1.6, sg.iconSize * 0.115)
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: sg.width * 0.74; startY: sg.height * 0.16
            PathLine { x: sg.width * 0.84; y: sg.height * 0.26 }
            PathLine { x: sg.width * 0.34; y: sg.height * 0.76 }
            PathLine { x: sg.width * 0.16; y: sg.height * 0.84 }
            PathLine { x: sg.width * 0.24; y: sg.height * 0.66 }
            PathLine { x: sg.width * 0.74; y: sg.height * 0.16 }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: sg.glyphColor
            strokeWidth: Math.max(1.3, sg.iconSize * 0.09)
            capStyle: ShapePath.RoundCap

            startX: sg.width * 0.61; startY: sg.height * 0.29
            PathLine { x: sg.width * 0.71; y: sg.height * 0.39 }
        }
    }

    component QuickTogglePill: Rectangle {
        id: qtPill
        property string label: ""
        property bool active: false
        signal triggered()

        Layout.fillWidth: true
        Layout.preferredHeight: 30
        radius: 15
        antialiasing: true
        scale: qtArea.pressed ? 0.94 : 1.0
        color: active
            ? (qtArea.pressed ? Qt.darker(Theme.toggleActiveBlue, 1.08) : (qtArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.06) : Theme.toggleActiveBlue))
            : (qtArea.pressed ? Qt.rgba(1, 1, 1, 0.16) : (qtArea.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.10)))

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(80); easing.type: Easing.OutCubic }
        }

        Text {
            anchors.centerIn: parent
            text: qtPill.label
            color: qtPill.active ? "#FFFFFF" : Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: qtPill.active ? Font.DemiBold : Font.Medium
            textFormat: Text.PlainText
        }

        MouseArea {
            id: qtArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: qtPill.triggered()
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (Stylus glyph + 5-stage battery icon, NO %)
    // =========================================================================
    Item {
        id: minimalView
        visible: penIsland.stage === "minimal"
        anchors.centerIn: parent
        width: 56
        height: Theme.islandMinimalSize

        Row {
            anchors.centerIn: parent
            spacing: 5

            StylusVectorGlyph {
                anchors.verticalCenter: parent.verticalCenter
                iconSize: 15
                glyphColor: penIsland.inProx
                    ? Theme.toggleActiveBlue
                    : (penIsland.passthroughOn ? Theme.amber : Theme.neutral)
            }

            PenBatteryIcon {
                anchors.verticalCenter: parent.verticalCenter
                stage: penIsland.batStage
                charging: penIsland.batCharging
                bodyWidth: 18
                bodyHeight: 10
            }
        }

        // Subtle proximity / pass-through indicator dot
        Rectangle {
            visible: penIsland.inProx || penIsland.passthroughOn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 3
            anchors.rightMargin: 3
            width: 6
            height: 6
            radius: 3
            color: penIsland.passthroughOn ? Theme.amber : Theme.toggleActiveBlue
            border.width: 1
            border.color: Theme.bgPill
            antialiasing: true
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Auto-Show — Device + 5-stage icon + shortcuts, NO %)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: penIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            StylusVectorGlyph {
                iconSize: 18
                glyphColor: penIsland.inProx ? Theme.toggleActiveBlue : Theme.textPrimary
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: "ThinkPad Pen"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: penIsland.passthroughOn ? "Pass-Through Active" : penIsland.statusText
                    color: penIsland.passthroughOn ? Theme.amber : penIsland.statusColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            PenBatteryIcon {
                stage: penIsland.batStage
                charging: penIsland.batCharging
                bodyWidth: 24
                bodyHeight: 13
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        Text {
            Layout.fillWidth: true
            text: "Lower: " + penIsland.friendlyAction(SettingsService.stylusLowerShort)
                + "  ·  Upper: " + penIsland.friendlyAction(SettingsService.stylusUpperShort)
            color: Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: 10
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Controls + Assigned Chips + Deep-Links)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: penIsland.stage === "expanded"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 10

        // Header: 5-stage battery icon + Status + Device name
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: penIsland.inProx
                    ? Theme.accentSurface(Theme.toggleActiveBlue, 0.20)
                    : Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                StylusVectorGlyph {
                    anchors.centerIn: parent
                    iconSize: 20
                    glyphColor: penIsland.inProx ? Theme.toggleActiveBlue : Theme.textPrimary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: penIsland.statusText
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontMd
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    PenBatteryIcon {
                        stage: penIsland.batStage
                        charging: penIsland.batCharging
                        bodyWidth: 26
                        bodyHeight: 14
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: penIsland.batAvail
                        ? TabletService.stylusDeviceName
                        : ("Battery N/A on AES pen · " + TabletService.stylusDeviceName)
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Quick Toggles: Pass-Through, Palm Rejection, Left-Handed
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            QuickTogglePill {
                label: "Pass-Through"
                active: penIsland.passthroughOn
                onTriggered: TabletService.toggleStylusPassthrough()
            }

            QuickTogglePill {
                label: "Palm Reject"
                active: SettingsService.stylusDisableTouchNearPen
                onTriggered: {
                    SettingsService.setStylusDisableTouchNearPen(!SettingsService.stylusDisableTouchNearPen);
                    TabletService.reloadStylusDaemon();
                }
            }

            QuickTogglePill {
                label: "Left-Handed"
                active: SettingsService.stylusLeftHanded
                onTriggered: {
                    SettingsService.setStylusLeftHanded(!SettingsService.stylusLeftHanded);
                    TabletService.applyStylusHyprlandSettings();
                }
            }
        }

        // Assigned action readout chips
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: 13
                color: Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 14
                    horizontalAlignment: Text.AlignHCenter
                    text: "Lower: " + penIsland.friendlyAction(SettingsService.stylusLowerShort)
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                radius: 13
                color: Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 14
                    horizontalAlignment: Text.AlignHCenter
                    text: "Upper: " + penIsland.friendlyAction(SettingsService.stylusUpperShort)
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        // Auto-show near screen toggle row
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Auto-Show When Pen Is Near"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: 10
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 22
                radius: 11
                color: SettingsService.penIslandAutoShow
                    ? Theme.toggleActiveBlue
                    : Qt.rgba(1, 1, 1, 0.14)
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                }

                Rectangle {
                    y: 3
                    x: SettingsService.penIslandAutoShow ? parent.width - width - 3 : 3
                    width: 16
                    height: 16
                    radius: 8
                    color: "#FFFFFF"
                    antialiasing: true

                    Behavior on x {
                        NumberAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: SettingsService.setPenIslandAutoShow(!SettingsService.penIslandAutoShow)
                }
            }
        }

        // Action buttons: Open Radial Menu & Open Pen Settings
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 15
                scale: radialBtnArea.pressed ? 0.95 : 1.0
                color: radialBtnArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.18)
                    : (radialBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.10))
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: "Open Radial Menu"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: radialBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.collapseAll();
                        TabletService.openStylusMenu();
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 15
                scale: settingsBtnArea.pressed ? 0.95 : 1.0
                color: settingsBtnArea.pressed
                    ? Qt.darker(Theme.toggleActiveBlue, 1.08)
                    : (settingsBtnArea.containsMouse ? Qt.lighter(Theme.toggleActiveBlue, 1.08) : Theme.toggleActiveBlue)
                antialiasing: true

                Text {
                    anchors.centerIn: parent
                    text: "Open Pen Settings"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: settingsBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ShellState.collapseAll();
                        SettingsService.openSettings("tablet-stylus");
                    }
                }
            }
        }
    }
}
