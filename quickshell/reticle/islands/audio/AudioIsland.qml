import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: audioIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Mutually exclusive inline dropdown state: "", "output", or "input"
    property string openDropdown: ""
    property real minimalWheelAccum: 0
    readonly property bool dragging: extOutSlider.dragging
        || extInSlider.dragging
        || expOutSlider.dragging
        || expInSlider.dragging

    readonly property bool outMuted: AudioService.outputMuted
    readonly property bool inMuted: AudioService.inputMuted
    readonly property color outAccent: outMuted ? Theme.critical : Theme.neutral
    readonly property color inAccent: inMuted ? Theme.critical : Theme.neutral

    readonly property string speakerGlyph: {
        if (outMuted) {
            return "\uf6a9";
        }
        if (AudioService.outputVolume <= 0.01) {
            return "\uf026";
        }
        if (AudioService.outputVolume < 0.50) {
            return "\uf027";
        }
        return "\uf028";
    }

    readonly property string micGlyph: inMuted ? "\uf131" : "\uf130"

    // Deterministic dropdown heights (capped cleanly so IslandHost & DetachedHost never clip)
    readonly property int outListTargetH: openDropdown === "output"
        ? Math.min(126, Math.max(36, AudioService.outputDevices.length * 32 + 8))
        : 0
    readonly property int inListTargetH: openDropdown === "input"
        ? Math.min(126, Math.max(36, AudioService.inputDevices.length * 32 + 8))
        : 0

    property real outListAnimH: outListTargetH
    Behavior on outListAnimH {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    property real inListAnimH: inListTargetH
    Behavior on inListAnimH {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    // Exact target expanded height:
    // padV(20) + outRow(32) + inRow(32) + divider(1) + outHeader(34) + inHeader(34) + gaps(40) = 193
    readonly property int expandedTargetH: 193
        + (outListTargetH > 0 ? (outListTargetH + 4) : 0)
        + (inListTargetH > 0 ? (inListTargetH + 4) : 0)

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return expandedTargetH;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        if (stage !== "expanded" && openDropdown !== "") {
            openDropdown = "";
        }
    }

    function toggleDropdown(which) {
        openDropdown = (openDropdown === which) ? "" : which;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 RingProgress + Crisp 16px Speaker Glyph)
    // =========================================================================
    Item {
        id: minimalView
        visible: audioIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: audioIsland.outMuted ? 1.0 : AudioService.outputVolume
            accentColor: audioIsland.outMuted
                ? Theme.accentSurface(Theme.critical, 0.55)
                : Theme.neutral
            strokeWidth: 2.4
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: audioIsland.speakerGlyph
            color: audioIsland.outAccent
            size: 16
        }

        WheelHandler {
            acceptedDevices: PointerDevice.AllDevices
            onWheel: event => {
                if (event.modifiers & Qt.ShiftModifier) {
                    event.accepted = false;
                    return;
                }
                const delta = (Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x))
                    ? event.angleDelta.y
                    : event.angleDelta.x;
                if (delta === 0) {
                    return;
                }
                audioIsland.minimalWheelAccum += delta;
                if (audioIsland.minimalWheelAccum >= 120) {
                    AudioService.stepOutputVolume(0.05);
                    audioIsland.minimalWheelAccum = 0;
                } else if (audioIsland.minimalWheelAccum <= -120) {
                    AudioService.stepOutputVolume(-0.05);
                    audioIsland.minimalWheelAccum = 0;
                }
            }
        }

        // Middle-click toggles mute immediately while left-clicks fall through to expand Stage 3
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            onClicked: AudioService.toggleOutputMute()
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, 2 Clean Slider + 32x32 Mute Buttons)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: audioIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 16
        anchors.bottomMargin: 16
        spacing: 14

        // Output volume row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: audioIsland.outMuted
                    ? Theme.accentSurface(Theme.critical, extOutMuteArea.containsMouse ? 0.30 : 0.20)
                    : (extOutMuteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg)
                border.width: 1
                border.color: audioIsland.outMuted
                    ? Theme.accentSurface(Theme.critical, 0.55)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: audioIsland.speakerGlyph
                    color: audioIsland.outAccent
                    size: 20
                }

                MouseArea {
                    id: extOutMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleOutputMute()
                }
            }

            ReticleSlider {
                id: extOutSlider
                Layout.fillWidth: true
                value: AudioService.outputVolume
                accentColor: audioIsland.outAccent
                stepSize: 0.05
                onMoved: newValue => AudioService.setOutputVolume(newValue)
            }

            Text {
                Layout.preferredWidth: 34
                text: AudioService.outputPercent + "%"
                color: audioIsland.outMuted ? Theme.critical : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
            }
        }

        // Input microphone row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: audioIsland.inMuted
                    ? Theme.accentSurface(Theme.critical, extInMuteArea.containsMouse ? 0.30 : 0.20)
                    : (extInMuteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg)
                border.width: 1
                border.color: audioIsland.inMuted
                    ? Theme.accentSurface(Theme.critical, 0.55)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: audioIsland.micGlyph
                    color: audioIsland.inAccent
                    size: 20
                }

                MouseArea {
                    id: extInMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleInputMute()
                }
            }

            ReticleSlider {
                id: extInSlider
                Layout.fillWidth: true
                value: AudioService.inputVolume
                accentColor: audioIsland.inAccent
                stepSize: 0.05
                onMoved: newValue => AudioService.setInputVolume(newValue)
            }

            Text {
                Layout.preferredWidth: 34
                text: AudioService.inputPercent + "%"
                color: audioIsland.inMuted ? Theme.critical : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (2 Sliders + 2 Mutually-Exclusive Dropdowns)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: audioIsland.stage === "expanded"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        spacing: 10

        // 1. Output slider row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: audioIsland.outMuted
                    ? Theme.accentSurface(Theme.critical, expOutMuteArea.containsMouse ? 0.30 : 0.20)
                    : (expOutMuteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg)
                border.width: 1
                border.color: audioIsland.outMuted
                    ? Theme.accentSurface(Theme.critical, 0.55)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: audioIsland.speakerGlyph
                    color: audioIsland.outAccent
                    size: 21
                }

                MouseArea {
                    id: expOutMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleOutputMute()
                }
            }

            ReticleSlider {
                id: expOutSlider
                Layout.fillWidth: true
                value: AudioService.outputVolume
                accentColor: audioIsland.outAccent
                stepSize: 0.05
                onMoved: newValue => AudioService.setOutputVolume(newValue)
            }

            Text {
                Layout.preferredWidth: 36
                text: AudioService.outputPercent + "%"
                color: audioIsland.outMuted ? Theme.critical : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
            }
        }

        // 2. Input slider row
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: audioIsland.inMuted
                    ? Theme.accentSurface(Theme.critical, expInMuteArea.containsMouse ? 0.30 : 0.20)
                    : (expInMuteArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg)
                border.width: 1
                border.color: audioIsland.inMuted
                    ? Theme.accentSurface(Theme.critical, 0.55)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: audioIsland.micGlyph
                    color: audioIsland.inAccent
                    size: 21
                }

                MouseArea {
                    id: expInMuteArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: AudioService.toggleInputMute()
                }
            }

            ReticleSlider {
                id: expInSlider
                Layout.fillWidth: true
                value: AudioService.inputVolume
                accentColor: audioIsland.inAccent
                stepSize: 0.05
                onMoved: newValue => AudioService.setInputVolume(newValue)
            }

            Text {
                Layout.preferredWidth: 36
                text: AudioService.inputPercent + "%"
                color: audioIsland.inMuted ? Theme.critical : Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
            }
        }

        // Subtle divider between sliders and routing selectors
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.borderHairline
        }

        // 3. Inline Output Device Dropdown (no Wayland-breaking ComboBox popup)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Rectangle {
                id: outDropdownHeader
                readonly property bool isOpen: audioIsland.openDropdown === "output"

                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 12
                color: isOpen
                    ? Qt.rgba(1, 1, 1, 0.10)
                    : (outHeaderArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Theme.tileOffBg)
                border.width: 1
                border.color: isOpen
                    ? Qt.rgba(1, 1, 1, 0.24)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.rightMargin: 11
                    spacing: 9

                    IconGlyph {
                        Layout.preferredWidth: 18
                        Layout.alignment: Qt.AlignVCenter
                        glyph: audioIsland.speakerGlyph
                        color: audioIsland.outAccent
                        size: 15
                    }

                    Text {
                        Layout.fillWidth: true
                        text: AudioService.outputName
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    IconGlyph {
                        glyph: "\uf078"
                        color: outDropdownHeader.isOpen ? Theme.textPrimary : Theme.textMuted
                        size: 9
                        rotation: outDropdownHeader.isOpen ? 180 : 0

                        Behavior on rotation {
                            NumberAnimation {
                                duration: Theme.scaledDuration(160)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                MouseArea {
                    id: outHeaderArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioIsland.toggleDropdown("output")
                }
            }

            Rectangle {
                id: outDropdownBody
                visible: audioIsland.outListAnimH > 0.5
                Layout.fillWidth: true
                Layout.topMargin: audioIsland.outListAnimH > 0.5 ? 4 : 0
                Layout.preferredHeight: Math.round(audioIsland.outListAnimH)
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.04)
                border.width: 1
                border.color: Theme.borderHairline
                clip: true
                antialiasing: true

                ListView {
                    id: outDeviceList
                    visible: AudioService.outputDevices.length > 0
                    anchors.fill: parent
                    anchors.margins: 4
                    anchors.rightMargin: contentHeight > height + 1 ? 8 : 4
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: AudioService.outputDevices

                    delegate: Rectangle {
                        id: outRow

                        required property var modelData
                        readonly property bool activeSink: AudioService.isDefaultOutput(modelData)

                        width: outDeviceList.width
                        height: 30
                        radius: 8
                        color: activeSink
                            ? Theme.accentSurface(Theme.neutral, 0.14)
                            : (outRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                        antialiasing: true

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: outRow.activeSink ? Theme.neutral : "transparent"
                                border.width: outRow.activeSink ? 0 : 1
                                border.color: Qt.rgba(1, 1, 1, 0.25)
                                antialiasing: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: AudioService.deviceLabel(outRow.modelData)
                                color: outRow.activeSink ? Theme.textPrimary : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: outRow.activeSink ? Font.Medium : Font.Normal
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: outRowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                AudioService.setDefaultOutput(outRow.modelData);
                                audioIsland.openDropdown = "";
                            }
                        }
                    }
                }

                // Pure-QML scroll thumb when output list overflows
                Rectangle {
                    visible: outDeviceList.contentHeight > outDeviceList.height + 1
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    width: 2
                    radius: 1
                    y: Math.round(4 + outDeviceList.visibleArea.yPosition * (parent.height - 8))
                    height: Math.max(18, Math.round(outDeviceList.visibleArea.heightRatio * (parent.height - 8)))
                    color: Qt.rgba(1, 1, 1, 0.26)
                }

                Text {
                    anchors.centerIn: parent
                    visible: AudioService.outputDevices.length === 0
                    text: "No output devices"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    textFormat: Text.PlainText
                }
            }
        }

        // 4. Inline Input Device Dropdown (mutually exclusive with Output dropdown)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Rectangle {
                id: inDropdownHeader
                readonly property bool isOpen: audioIsland.openDropdown === "input"

                Layout.fillWidth: true
                Layout.preferredHeight: 34
                radius: 12
                color: isOpen
                    ? Qt.rgba(1, 1, 1, 0.10)
                    : (inHeaderArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : Theme.tileOffBg)
                border.width: 1
                border.color: isOpen
                    ? Qt.rgba(1, 1, 1, 0.24)
                    : Theme.borderHairline
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.rightMargin: 11
                    spacing: 9

                    IconGlyph {
                        Layout.preferredWidth: 18
                        Layout.alignment: Qt.AlignVCenter
                        glyph: audioIsland.micGlyph
                        color: audioIsland.inAccent
                        size: 15
                    }

                    Text {
                        Layout.fillWidth: true
                        text: AudioService.inputName
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    IconGlyph {
                        glyph: "\uf078"
                        color: inDropdownHeader.isOpen ? Theme.textPrimary : Theme.textMuted
                        size: 9
                        rotation: inDropdownHeader.isOpen ? 180 : 0

                        Behavior on rotation {
                            NumberAnimation {
                                duration: Theme.scaledDuration(160)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                MouseArea {
                    id: inHeaderArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: audioIsland.toggleDropdown("input")
                }
            }

            Rectangle {
                id: inDropdownBody
                visible: audioIsland.inListAnimH > 0.5
                Layout.fillWidth: true
                Layout.topMargin: audioIsland.inListAnimH > 0.5 ? 4 : 0
                Layout.preferredHeight: Math.round(audioIsland.inListAnimH)
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.04)
                border.width: 1
                border.color: Theme.borderHairline
                clip: true
                antialiasing: true

                ListView {
                    id: inDeviceList
                    visible: AudioService.inputDevices.length > 0
                    anchors.fill: parent
                    anchors.margins: 4
                    anchors.rightMargin: contentHeight > height + 1 ? 8 : 4
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: AudioService.inputDevices

                    delegate: Rectangle {
                        id: inRow

                        required property var modelData
                        readonly property bool activeSource: AudioService.isDefaultInput(modelData)

                        width: inDeviceList.width
                        height: 30
                        radius: 8
                        color: activeSource
                            ? Theme.accentSurface(Theme.neutral, 0.14)
                            : (inRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                        antialiasing: true

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 6
                                Layout.preferredHeight: 6
                                radius: 3
                                color: inRow.activeSource ? Theme.neutral : "transparent"
                                border.width: inRow.activeSource ? 0 : 1
                                border.color: Qt.rgba(1, 1, 1, 0.25)
                                antialiasing: true
                            }

                            Text {
                                Layout.fillWidth: true
                                text: AudioService.deviceLabel(inRow.modelData)
                                color: inRow.activeSource ? Theme.textPrimary : Theme.textMuted
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontXs
                                font.weight: inRow.activeSource ? Font.Medium : Font.Normal
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: inRowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                AudioService.setDefaultInput(inRow.modelData);
                                audioIsland.openDropdown = "";
                            }
                        }
                    }
                }

                // Pure-QML scroll thumb when input list overflows
                Rectangle {
                    visible: inDeviceList.contentHeight > inDeviceList.height + 1
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    width: 2
                    radius: 1
                    y: Math.round(4 + inDeviceList.visibleArea.yPosition * (parent.height - 8))
                    height: Math.max(18, Math.round(inDeviceList.visibleArea.heightRatio * (parent.height - 8)))
                    color: Qt.rgba(1, 1, 1, 0.26)
                }

                Text {
                    anchors.centerIn: parent
                    visible: AudioService.inputDevices.length === 0
                    text: "No input devices"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
