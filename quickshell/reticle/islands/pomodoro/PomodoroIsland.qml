import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "."
import "../../core"
import "../../components"
import "../../services"

Item {
    id: pomodoroIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color dynamicAccent: PomodoroService.phaseAccent
    readonly property int dockedMinimalWidth: 32

    readonly property color phaseTrackColor: {
        const c = Qt.color(PomodoroService.phaseAccent);
        return Qt.rgba(c.r, c.g, c.b, 0.24);
    }

    readonly property var studyPresets: [
        { label: "25 / 5", caption: "Classic", focus: 25, shortB: 5, longB: 15 },
        { label: "50 / 10", caption: "Deep Study", focus: 50, shortB: 10, longB: 20 },
        { label: "45 / 15", caption: "Lecture", focus: 45, shortB: 15, longB: 20 }
    ]

    readonly property var phaseOptions: [
        { id: "focus", label: "Focus" },
        { id: "shortBreak", label: "Short Break" },
        { id: "longBreak", label: "Long Break" }
    ]

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 364;
        if (stage === "extended") return 296;
        return dockedMinimalWidth;
    }

    implicitHeight: {
        if (stage === "expanded") return 332;
        if (stage === "extended") return 84;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Exact Same TomatoIcon + Circular Progress Ring)
    // =========================================================================
    Item {
        id: minimalView
        visible: pomodoroIsland.stage === "minimal"
        anchors.centerIn: parent
        width: pomodoroIsland.dockedMinimalWidth
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: PomodoroService.progress
            accentColor: PomodoroService.phaseAccent
            trackColor: pomodoroIsland.phaseTrackColor
            strokeWidth: 2.2
        }

        TomatoIcon {
            anchors.centerIn: parent
            width: 18
            height: 18
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover & Hot-Alert — 296 x 84 Full-Capsule Pill)
    //   [Ring+Tomato 46x46]   10:20 / Focus ●○○○   [Solid White Pause/Play 44x44]
    // =========================================================================
    Item {
        id: extendedView
        visible: pomodoroIsland.stage === "extended"
        anchors.fill: parent

        // Far Left: Ringed Tomato (46 x 46, concentric with 84px capsule)
        Item {
            id: extTomatoRing
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 46
            height: 46

            RingProgress {
                anchors.fill: parent
                value: PomodoroService.progress
                accentColor: PomodoroService.phaseAccent
                trackColor: pomodoroIsland.phaseTrackColor
                strokeWidth: 3.5
            }

            TomatoIcon {
                anchors.centerIn: parent
                width: 24
                height: 24
            }
        }

        // Center: Large Tabular Countdown + Phase Label & 4 Session Dots
        Column {
            anchors.centerIn: parent
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: PomodoroService.formattedTime
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 30
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                lineHeight: 0.94
                textFormat: Text.PlainText
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: PomodoroService.phaseLabel
                    color: "#C7C7CC"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Normal
                    textFormat: Text.PlainText
                }

                SessionDots {
                    anchors.verticalCenter: parent.verticalCenter
                    dotSize: 9
                    dotSpacing: 5
                }
            }
        }

        // Far Right: Solid White Pause / Play Circle (44 x 44, toggles immediately)
        PlayPauseCircleButton {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            diameter: 44
            running: PomodoroService.running
            onTriggered: PomodoroService.toggle()
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED (Left-Click / Detached — 364 x 332 Study Controls)
    // =========================================================================
    Item {
        id: expandedView
        visible: pomodoroIsland.stage === "expanded"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            anchors.topMargin: 2
            anchors.bottomMargin: 4
            spacing: 12

            // 1. Phase Switcher Pills (Focus · Short Break · Long Break)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 16
                color: Qt.rgba(1, 1, 1, 0.06)
                antialiasing: true

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 3

                    Repeater {
                        model: pomodoroIsland.phaseOptions

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool selected: PomodoroService.phase === modelData.id

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 13
                            color: selected
                                ? PomodoroService.phaseAccent
                                : (phaseArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent")
                            scale: phaseArea.pressed ? 0.95 : 1.0
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(150); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: parent.selected
                                    ? (modelData.id === "focus" ? "#FFFFFF" : "#04141B")
                                    : (phaseArea.containsMouse ? "#F5F5F7" : "#AEAEB2")
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: parent.selected ? Font.DemiBold : Font.Medium
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: phaseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: PomodoroService.setPhase(modelData.id)
                            }
                        }
                    }
                }
            }

            // 2. Hero Timer Row (Ringed Tomato | Countdown + Dots + Today | Reset + Play/Pause + Skip)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 78
                spacing: 10

                // Left: Larger Ringed Tomato (58 x 58)
                Item {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 58
                    Layout.preferredHeight: 58

                    RingProgress {
                        anchors.fill: parent
                        value: PomodoroService.progress
                        accentColor: PomodoroService.phaseAccent
                        trackColor: pomodoroIsland.phaseTrackColor
                        strokeWidth: 4.0
                    }

                    TomatoIcon {
                        anchors.centerIn: parent
                        width: 30
                        height: 30
                    }
                }

                // Center: Bold Tabular Countdown + Phase & Session Dots + Today Tally
                Column {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    Text {
                        text: PomodoroService.formattedTime
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 34
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        lineHeight: 0.95
                        textFormat: Text.PlainText
                    }

                    Row {
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: PomodoroService.phaseLabel
                            color: "#C7C7CC"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        SessionDots {
                            anchors.verticalCenter: parent.verticalCenter
                            dotSize: 8
                            dotSpacing: 4
                        }
                    }

                    Text {
                        text: "Today: " + PomodoroService.completedToday
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                // Right: Compact Frosted Reset + Prominent White Play/Pause (46x46) + Frosted Skip
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    FrostedActionCircle {
                        anchors.verticalCenter: parent.verticalCenter
                        diameter: 30
                        kind: "reset"
                        onTriggered: PomodoroService.reset()
                    }

                    PlayPauseCircleButton {
                        anchors.verticalCenter: parent.verticalCenter
                        diameter: 46
                        running: PomodoroService.running
                        onTriggered: PomodoroService.toggle()
                    }

                    FrostedActionCircle {
                        anchors.verticalCenter: parent.verticalCenter
                        diameter: 30
                        kind: "skip"
                        onTriggered: PomodoroService.skipPhase()
                    }
                }
            }

            // Whisper-thin hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 3. Quick Study Presets (25 / 5 Classic · 50 / 10 Deep Study · 45 / 15 Lecture)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                spacing: 8

                Repeater {
                    model: pomodoroIsland.studyPresets

                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isCurrent: PomodoroService.focusMin === modelData.focus
                            && PomodoroService.shortBreakMin === modelData.shortB

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 14
                        color: {
                            if (isCurrent) {
                                return Theme.accentSurface(PomodoroService.phaseAccent, presetArea.containsMouse ? 0.28 : 0.22);
                            }
                            if (presetArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
                            return presetArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09);
                        }
                        scale: presetArea.pressed ? 0.95 : 1.0
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                        }
                        Behavior on scale {
                            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 1

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: parent.parent.isCurrent ? "#FFFFFF" : "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.caption
                                color: parent.parent.isCurrent ? PomodoroService.phaseAccent : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                textFormat: Text.PlainText
                            }
                        }

                        MouseArea {
                            id: presetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: PomodoroService.applyPreset(modelData.focus, modelData.shortB, modelData.longB)
                        }
                    }
                }
            }

            // 4. Fine-Tune Durations (Clean Inline Steppers, Zero Nested Boxes)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                spacing: 8

                DurationStepper {
                    Layout.fillWidth: true
                    label: "Focus"
                    minutes: PomodoroService.focusMin
                    minVal: 1
                    maxVal: 120
                    onStepped: nextVal => PomodoroService.setFocusMin(nextVal)
                }

                DurationStepper {
                    Layout.fillWidth: true
                    label: "Short"
                    minutes: PomodoroService.shortBreakMin
                    minVal: 1
                    maxVal: 60
                    onStepped: nextVal => PomodoroService.setShortBreakMin(nextVal)
                }

                DurationStepper {
                    Layout.fillWidth: true
                    label: "Long"
                    minutes: PomodoroService.longBreakMin
                    minVal: 1
                    maxVal: 60
                    onStepped: nextVal => PomodoroService.setLongBreakMin(nextVal)
                }
            }

            // Whisper-thin hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 5. Bottom Toggles (Auto-start Next & Completion Chime — Standardized Toggle-Active Blue)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                spacing: 12

                CompactToggleRow {
                    Layout.fillWidth: true
                    label: "Auto-start Next"
                    checked: PomodoroService.autoStartNext
                    onToggled: nextVal => PomodoroService.setAutoStartNext(nextVal)
                }

                CompactToggleRow {
                    Layout.fillWidth: true
                    label: "Completion Chime"
                    checked: PomodoroService.soundEnabled
                    onToggled: nextVal => PomodoroService.setSoundEnabled(nextVal)
                }
            }
        }
    }

    // =========================================================================
    // INLINE REUSABLE APPLE HIG CONTROLS
    // =========================================================================
    component SessionDots: Row {
        id: dotsRow

        property int dotSize: 9
        property int dotSpacing: 5

        spacing: dotSpacing

        Repeater {
            model: PomodoroService.sessionsPerCycle

            delegate: Rectangle {
                required property int index
                readonly property bool lit: index < PomodoroService.litDotsCount

                width: dotsRow.dotSize
                height: dotsRow.dotSize
                radius: dotsRow.dotSize * 0.5
                color: lit ? "#FFFFFF" : "#525256"
                antialiasing: true

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(160)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    component PlayPauseCircleButton: Rectangle {
        id: ppBtn

        property int diameter: 44
        property bool running: false
        signal triggered()

        width: diameter
        height: diameter
        radius: diameter * 0.5
        color: ppArea.pressed ? "#D1D1D6" : (ppArea.containsMouse ? "#E5E5EA" : "#FFFFFF")
        scale: ppArea.pressed ? 0.92 : 1.0
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
        }

        // Pause (two rounded pure-black vertical bars)
        Row {
            visible: ppBtn.running
            anchors.centerIn: parent
            spacing: Math.round(ppBtn.diameter * 0.11)

            Rectangle {
                width: Math.max(3.8, ppBtn.diameter * 0.095)
                height: Math.round(ppBtn.diameter * 0.35)
                radius: width * 0.5
                color: "#000000"
                antialiasing: true
            }

            Rectangle {
                width: Math.max(3.8, ppBtn.diameter * 0.095)
                height: Math.round(ppBtn.diameter * 0.35)
                radius: width * 0.5
                color: "#000000"
                antialiasing: true
            }
        }

        // Play (optically centered pure-black rounded triangle)
        Shape {
            id: playShape
            visible: !ppBtn.running
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1.4
            width: Math.round(ppBtn.diameter * 0.36)
            height: Math.round(ppBtn.diameter * 0.38)
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "#000000"
                strokeColor: "#000000"
                strokeWidth: 1.4
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                startX: 2.0
                startY: 1.6
                PathLine { x: playShape.width - 1.4; y: playShape.height * 0.5 }
                PathLine { x: 2.0; y: playShape.height - 1.6 }
                PathLine { x: 2.0; y: 1.6 }
            }
        }

        MouseArea {
            id: ppArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ppBtn.triggered()
        }
    }

    component FrostedActionCircle: Rectangle {
        id: actBtn

        property int diameter: 30
        property string kind: "reset" // "reset" | "skip"
        signal triggered()

        width: diameter
        height: diameter
        radius: diameter * 0.5
        color: actArea.pressed
            ? Qt.rgba(1, 1, 1, 0.14)
            : (actArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
        scale: actArea.pressed ? 0.92 : (actArea.containsMouse ? 1.04 : 1.0)
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
        }

        // SF-style vector Reset (counter-clockwise arrow arc)
        Shape {
            visible: actBtn.kind === "reset"
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: actArea.containsMouse ? "#FFFFFF" : "#E5E5EA"
                strokeWidth: 1.75
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathAngleArc {
                    centerX: 7.0
                    centerY: 7.2
                    radiusX: 4.8
                    radiusY: 4.8
                    startAngle: -135
                    sweepAngle: 285
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: actArea.containsMouse ? "#FFFFFF" : "#E5E5EA"
                strokeWidth: 1.75
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 3.1
                startY: 2.3
                PathLine { x: 3.3; y: 5.1 }
                PathLine { x: 6.1; y: 4.9 }
            }
        }

        // SF-style vector Skip (solid forward triangle + vertical bar)
        Shape {
            visible: actBtn.kind === "skip"
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: actArea.containsMouse ? "#FFFFFF" : "#E5E5EA"
                strokeColor: actArea.containsMouse ? "#FFFFFF" : "#E5E5EA"
                strokeWidth: 0.9
                joinStyle: ShapePath.RoundJoin

                startX: 2.8
                startY: 3.3
                PathLine { x: 8.8; y: 7.0 }
                PathLine { x: 2.8; y: 10.7 }
                PathLine { x: 2.8; y: 3.3 }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: actArea.containsMouse ? "#FFFFFF" : "#E5E5EA"
                strokeWidth: 1.85
                capStyle: ShapePath.RoundCap

                startX: 10.8
                startY: 3.4
                PathLine { x: 10.8; y: 10.6 }
            }
        }

        MouseArea {
            id: actArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: actBtn.triggered()
        }
    }

    component DurationStepper: Column {
        id: stepper

        property string label: ""
        property int minutes: 25
        property int minVal: 1
        property int maxVal: 120
        signal stepped(int nextVal)

        spacing: 5

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: stepper.label
            color: "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Medium
            textFormat: Text.PlainText
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6

            StepCircleButton {
                symbol: "−"
                enabled: stepper.minutes > stepper.minVal
                onTriggered: stepper.stepped(Math.max(stepper.minVal, stepper.minutes - 1))
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                horizontalAlignment: Text.AlignHCenter
                text: stepper.minutes + "m"
                color: "#F5F5F7"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }

            StepCircleButton {
                symbol: "+"
                enabled: stepper.minutes < stepper.maxVal
                onTriggered: stepper.stepped(Math.min(stepper.maxVal, stepper.minutes + 1))
            }
        }
    }

    component StepCircleButton: Rectangle {
        id: stepBtn

        property string symbol: "+"
        signal triggered()

        width: 24
        height: 24
        radius: 12
        opacity: enabled ? 1.0 : 0.34
        color: stepArea.pressed
            ? Qt.rgba(1, 1, 1, 0.14)
            : (stepArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
        scale: stepArea.pressed ? 0.92 : 1.0
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
        }

        Text {
            anchors.centerIn: parent
            text: stepBtn.symbol
            color: "#F5F5F7"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }

        MouseArea {
            id: stepArea
            anchors.fill: parent
            enabled: stepBtn.enabled
            hoverEnabled: true
            cursorShape: stepBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: stepBtn.triggered()
        }
    }

    component CompactToggleRow: Item {
        id: toggleRow

        property string label: ""
        property bool checked: false
        signal toggled(bool nextVal)

        implicitHeight: 28

        RowLayout {
            anchors.fill: parent
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: toggleRow.label
                color: toggleRow.checked ? "#F5F5F7" : "#AEAEB2"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 36
                Layout.preferredHeight: 20
                radius: 10
                color: toggleRow.checked
                    ? Theme.toggleActiveBlue
                    : (toggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.14))
                antialiasing: true

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
                }

                Rectangle {
                    y: 2
                    x: toggleRow.checked ? (parent.width - width - 2) : 2
                    width: 16
                    height: 16
                    radius: 8
                    color: "#FFFFFF"
                    antialiasing: true

                    Behavior on x {
                        NumberAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        MouseArea {
            id: toggleArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: toggleRow.toggled(!toggleRow.checked)
        }
    }
}
