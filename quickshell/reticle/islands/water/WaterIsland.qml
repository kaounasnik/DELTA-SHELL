import QtQuick
import QtQuick.Layouts
import "."
import "../../core"
import "../../components"
import "../../services"

Item {
    id: waterIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.waterBlue
    readonly property color deepBlue: "#0284C7"
    readonly property color dynamicAccent: accent
    readonly property int dockedMinimalWidth: 32
    readonly property int remainingGlasses: Math.max(0, WaterService.dailyGoal - WaterService.count)
    readonly property bool hasRemaining: remainingGlasses > 0

    readonly property bool isHotReminderMode: !detached
        && stage === "extended"
        && ShellState.hotIslandId === "water"
        && WaterService.reminderDue

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 400;
        if (isHotReminderMode) return 312;
        if (stage === "extended") return 344;
        return dockedMinimalWidth;
    }

    implicitHeight: {
        if (stage === "expanded") return 376;
        if (isHotReminderMode) return 74;
        if (stage === "extended") return 122;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Cute Comicbook Tumbler + RingProgress + Due Halo)
    // =========================================================================
    Item {
        id: minimalView
        visible: waterIsland.stage === "minimal"
        anchors.centerIn: parent
        width: waterIsland.dockedMinimalWidth
        height: Theme.islandMinimalSize

        // Soft pulsing water-blue halo strictly when hydration reminder is due
        Rectangle {
            id: dueHalo
            visible: WaterService.reminderDue
            anchors.fill: parent
            radius: width / 2
            color: Theme.accentSurface(waterIsland.accent, 0.24)
            opacity: 0.45
            antialiasing: true

            SequentialAnimation on opacity {
                running: minimalView.visible && WaterService.reminderDue
                loops: Animation.Infinite
                NumberAnimation {
                    from: 0.25
                    to: 0.85
                    duration: Theme.scaledDuration(900)
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: 0.85
                    to: 0.25
                    duration: Theme.scaledDuration(900)
                    easing.type: Easing.InOutSine
                }
            }
        }

        RingProgress {
            anchors.fill: parent
            value: WaterService.progress
            accentColor: waterIsland.accent
            trackColor: Qt.rgba(56 / 255, 189 / 255, 248 / 255, 0.18)
            strokeWidth: 2.0
        }

        // Optically centered 15x19 cute tumbler cleanly inset inside the 32x32 ring
        WaterGlassSprite {
            anchors.centerIn: parent
            width: 15
            height: 19
            isFull: waterIsland.hasRemaining
            compact: true
            interactive: false
        }
    }

    // =========================================================================
    // HOT REMINDER MODE: DYNAMIC ISLAND HYDRATION NUDGE (312 x 74)
    // =========================================================================
    Item {
        id: hotReminderView
        visible: waterIsland.isHotReminderMode
        anchors.fill: parent

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 10

            WaterGlassSprite {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: 30
                Layout.preferredHeight: 38
                isFull: true
                interactive: true
                onClicked: WaterService.addGlass()
            }

            Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                Text {
                    width: parent.width
                    text: "Time for Water"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    width: parent.width
                    text: WaterService.count + "/" + WaterService.dailyGoal
                        + " Drunk · " + waterIsland.remainingGlasses + " Left"
                    color: waterIsland.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Row {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                WaterPillButton {
                    label: "+1"
                    primary: true
                    pillWidth: 40
                    pillHeight: 28
                    onTriggered: WaterService.addGlass()
                }

                WaterPillButton {
                    label: "15m"
                    primary: false
                    pillWidth: 42
                    pillHeight: 28
                    onTriggered: WaterService.snoozeReminder(15)
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 344 x 122)
    // =========================================================================
    Item {
        id: extendedView
        visible: waterIsland.stage === "extended" && !waterIsland.isHotReminderMode
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 8

            // Top row: Drunk / Left + Liters on left; +1 water-blue pill on right
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                spacing: 8

                Row {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WaterService.count + " / " + WaterService.dailyGoal + " Drunk"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "· " + (waterIsland.hasRemaining
                            ? (waterIsland.remainingGlasses + " Left")
                            : "Done")
                        color: waterIsland.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: WaterService.compactTotalLiters + " / " + WaterService.compactGoalLiters
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                WaterPillButton {
                    Layout.alignment: Qt.AlignVCenter
                    label: "+1"
                    primary: true
                    pillWidth: 40
                    pillHeight: 24
                    onTriggered: WaterService.addGlass()
                }
            }

            // Visual cute glass row: Drunk (0..count-1) = Empty, Undrunk (count..goal-1) = Full
            Item {
                id: extendedTray
                Layout.fillWidth: true
                Layout.preferredHeight: 46

                readonly property bool twoRowMode: WaterService.dailyGoal > 8
                readonly property int cols: twoRowMode ? Math.ceil(WaterService.dailyGoal / 2) : WaterService.dailyGoal
                readonly property int spriteW: twoRowMode ? 18 : 26
                readonly property int spriteH: twoRowMode ? 21 : 34
                readonly property int colGap: twoRowMode ? 10 : Math.min(11, Math.max(4, Math.floor((width - cols * spriteW) / Math.max(1, cols - 1))))

                Grid {
                    anchors.centerIn: parent
                    columns: extendedTray.cols
                    columnSpacing: extendedTray.colGap
                    rowSpacing: 4

                    Repeater {
                        model: WaterService.dailyGoal

                        delegate: WaterGlassSprite {
                            required property int index
                            readonly property bool cupFull: index >= WaterService.count

                            width: extendedTray.spriteW
                            height: extendedTray.spriteH
                            isFull: cupFull
                            interactive: true
                            compact: extendedTray.twoRowMode

                            onClicked: {
                                if (cupFull) {
                                    WaterService.addGlass();
                                } else {
                                    WaterService.removeGlass();
                                }
                            }
                        }
                    }
                }
            }

            // Quiet footer: Last drink time + next reminder countdown
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: WaterService.lastDrinkMs > 0
                        ? ("Last glass " + WaterService.lastDrinkAgoText)
                        : "No glasses logged yet"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    text: WaterService.nextReminderText
                    color: WaterService.reminderDue ? waterIsland.accent : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: WaterService.reminderDue ? Font.DemiBold : Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED (Left-Click / Detached — 400 x 376)
    // =========================================================================
    Item {
        id: expandedView
        visible: waterIsland.stage === "expanded"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 2
            anchors.bottomMargin: 4
            spacing: 10

            // 1. Hero Header
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 88
                spacing: 16

                WaterGlassSprite {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 60
                    Layout.preferredHeight: 76
                    isFull: waterIsland.hasRemaining
                    interactive: true
                    onClicked: WaterService.addGlass()
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: WaterService.count + " / " + WaterService.dailyGoal + " Drunk"
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: streakLabel.implicitWidth + 12
                            implicitHeight: 20
                            radius: 10
                            color: WaterService.streak > 0
                                ? Theme.accentSurface(waterIsland.accent, 0.20)
                                : Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            Text {
                                id: streakLabel
                                anchors.centerIn: parent
                                text: WaterService.streak + "d streak"
                                color: WaterService.streak > 0 ? waterIsland.accent : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }

                    Row {
                        spacing: 7

                        Text {
                            text: waterIsland.hasRemaining
                                ? (waterIsland.remainingGlasses + " Left")
                                : "Goal Met"
                            color: waterIsland.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "· " + WaterService.compactTotalLiters + " / " + WaterService.compactGoalLiters
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "· " + WaterService.nextReminderText
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    Row {
                        spacing: 8

                        WaterPillButton {
                            label: "-1"
                            primary: false
                            enabled: WaterService.count > 0
                            pillWidth: 44
                            pillHeight: 30
                            onTriggered: WaterService.removeGlass()
                        }

                        WaterPillButton {
                            label: "+1 Drink"
                            primary: true
                            pillWidth: 108
                            pillHeight: 30
                            onTriggered: WaterService.addGlass()
                        }

                        WaterPillButton {
                            visible: WaterService.reminderDue
                            label: "15m"
                            primary: false
                            pillWidth: 48
                            pillHeight: 30
                            onTriggered: WaterService.snoozeReminder(15)
                        }
                    }
                }
            }

            // 2. Interactive Comicbook Glass Tray (Drunk = Empty, Undrunk = Full)
            Item {
                id: expandedTray
                Layout.fillWidth: true
                Layout.preferredHeight: 68

                readonly property bool twoRow: WaterService.dailyGoal > 8
                readonly property int cols: twoRow ? Math.ceil(WaterService.dailyGoal / 2) : WaterService.dailyGoal
                readonly property int gw: twoRow ? 24 : 34
                readonly property int gh: twoRow ? 31 : 44
                readonly property int colGap: twoRow ? 14 : Math.min(12, Math.max(4, Math.floor((width - cols * gw) / Math.max(1, cols - 1))))

                Grid {
                    anchors.centerIn: parent
                    columns: expandedTray.cols
                    columnSpacing: expandedTray.colGap
                    rowSpacing: 6

                    Repeater {
                        model: WaterService.dailyGoal

                        delegate: WaterGlassSprite {
                            required property int index
                            readonly property bool cupFull: index >= WaterService.count

                            width: expandedTray.gw
                            height: expandedTray.gh
                            isFull: cupFull
                            interactive: true
                            compact: expandedTray.twoRow

                            onClicked: {
                                if (cupFull) {
                                    WaterService.addGlass();
                                } else {
                                    WaterService.removeGlass();
                                }
                            }
                        }
                    }
                }
            }

            // Hairline Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 3. Controls (Zero Nested Boxes)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Reminder Interval segmented pills
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 8

                    Text {
                        text: "Reminder"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 4

                        Repeater {
                            model: WaterService.reminderOptions

                            delegate: Rectangle {
                                required property int modelData
                                readonly property bool selected: WaterService.reminderIntervalMin === modelData
                                readonly property string labelText: modelData === 0 ? "Off" : (modelData + "m")

                                width: optText.implicitWidth + 14
                                height: 26
                                radius: 13
                                color: selected
                                    ? waterIsland.accent
                                    : (optArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))
                                scale: optArea.pressed ? 0.94 : 1.0
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Text {
                                    id: optText
                                    anchors.centerIn: parent
                                    text: parent.labelText
                                    color: parent.selected ? "#04131E" : "#F5F5F7"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: parent.selected ? Font.DemiBold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: optArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WaterService.setReminderInterval(modelData)
                                }
                            }
                        }
                    }
                }

                // Daily Goal stepper
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 8

                    Text {
                        text: "Daily Goal"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 8

                        WaterStepButton {
                            symbol: "−"
                            enabled: WaterService.dailyGoal > 4
                            onTriggered: WaterService.setDailyGoal(WaterService.dailyGoal - 1)
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 82
                            horizontalAlignment: Text.AlignHCenter
                            text: WaterService.dailyGoal + " glasses"
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        WaterStepButton {
                            symbol: "+"
                            enabled: WaterService.dailyGoal < 16
                            onTriggered: WaterService.setDailyGoal(WaterService.dailyGoal + 1)
                        }
                    }
                }
            }

            // Hairline Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 4. 7-Day History Bar Strip
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16

                    Text {
                        text: "7-Day History"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: WaterService.metDaysCount + "/7 goals met"
                        color: waterIsland.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6

                    Repeater {
                        model: WaterService.sevenDaySeries

                        delegate: ColumnLayout {
                            required property var modelData
                            readonly property bool goalMet: modelData.goal > 0 && modelData.count >= modelData.goal
                            readonly property real ratio: modelData.goal > 0
                                ? Math.max(0.0, Math.min(1.0, modelData.count / modelData.goal))
                                : 0.0

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(modelData.count)
                                color: (modelData.isToday || goalMet) ? "#F5F5F7" : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Item {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 26
                                Layout.fillHeight: true
                                Layout.minimumHeight: 38

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 6
                                    color: Qt.rgba(1, 1, 1, 0.06)
                                    antialiasing: true
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: modelData.count > 0 ? Math.max(6, Math.round(parent.height * ratio)) : 0
                                    radius: 6
                                    color: goalMet ? waterIsland.accent : waterIsland.deepBlue
                                    opacity: modelData.isToday ? 1.0 : (goalMet ? 0.92 : 0.72)
                                    antialiasing: true

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: Theme.scaledDuration(220)
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.dayLabel
                                color: modelData.isToday ? waterIsland.accent : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // INLINE REUSABLE APPLE HIG FROSTED / WATER-BLUE PILL CONTROLS
    // =========================================================================
    component WaterPillButton: Rectangle {
        id: pillBtn

        property string label: ""
        property bool primary: false
        property int pillWidth: 44
        property int pillHeight: 28
        signal triggered()

        implicitWidth: pillWidth
        implicitHeight: pillHeight
        radius: height / 2
        opacity: enabled ? (pillArea.pressed ? 0.88 : 1.0) : 0.36
        scale: pillArea.pressed ? 0.94 : (pillArea.containsMouse ? 1.03 : 1.0)
        color: {
            if (primary) {
                if (pillArea.pressed) return "#0EA5E9";
                return pillArea.containsMouse ? "#5CCBF9" : waterIsland.accent;
            }
            if (pillArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
            return pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10);
        }
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
        }

        Text {
            anchors.centerIn: parent
            text: pillBtn.label
            color: pillBtn.primary ? "#04131E" : "#F5F5F7"
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            enabled: pillBtn.enabled
            hoverEnabled: true
            cursorShape: pillBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: pillBtn.triggered()
        }
    }

    component WaterStepButton: Rectangle {
        id: stepBtn

        property string symbol: "+"
        signal triggered()

        implicitWidth: 26
        implicitHeight: 26
        radius: 13
        opacity: enabled ? 1.0 : 0.34
        scale: stepArea.pressed ? 0.92 : (stepArea.containsMouse ? 1.05 : 1.0)
        color: stepArea.pressed
            ? Qt.rgba(1, 1, 1, 0.15)
            : (stepArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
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
}
