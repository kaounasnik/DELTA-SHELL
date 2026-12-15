import QtQuick
import QtQuick.Layouts
import "."
import "../../core"
import "../../components"
import "../../services"

Item {
    id: cigIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Buckshot Roulette palette tokens
    readonly property color buckshotRed: "#B83227"
    readonly property color buckshotRedLit: "#D44539"
    readonly property color boneCream: "#E6DEC8"
    readonly property color boneMuted: "#A8A08C"
    readonly property color corkFilter: "#C2854C"
    readonly property color ashGrey: "#3A3A3C"
    readonly property color emberOrange: "#FF5722"
    readonly property color crtGreen: "#A7C957"
    readonly property color crtAmber: "#FF9F0A"
    readonly property color crtRed: "#FF453A"
    readonly property color crtDivider: Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.14)

    readonly property color statusPhosphor: CigaretteService.overCap
        ? crtRed
        : (CigaretteService.inCooldown ? crtAmber : crtGreen)

    readonly property color dynamicAccent: CigaretteService.overCap
        ? Theme.critical
        : Theme.buckshotRed

    // Register viewer strictly when extended/expanded is visible so 1s pacing timer has zero idle polling
    readonly property bool wantsLiveClock: visible && (stage === "extended" || stage === "expanded")
    property bool _clockRegistered: false

    function _syncClockRegistration() {
        if (wantsLiveClock && !_clockRegistered) {
            _clockRegistered = true;
            CigaretteService.registerViewer();
        } else if (!wantsLiveClock && _clockRegistered) {
            _clockRegistered = false;
            CigaretteService.unregisterViewer();
        }
    }

    onWantsLiveClockChanged: _syncClockRegistration()
    Component.onCompleted: _syncClockRegistration()
    Component.onDestruction: {
        if (_clockRegistered) {
            _clockRegistered = false;
            CigaretteService.unregisterViewer();
        }
    }

    function pad2(v) {
        return v < 10 ? ("0" + v) : String(v);
    }

    readonly property string countReadout: CigaretteService.dailyCap > 0
        ? (pad2(CigaretteService.count) + " / " + pad2(CigaretteService.dailyCap))
        : pad2(CigaretteService.count)

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 400;
        if (stage === "extended") return 344;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 384;
        if (stage === "extended") return 124;
        return Theme.islandMinimalSize;
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Lit Buckshot Cigarette + Pulsing Ember + Smoke)
    // =========================================================================
    Item {
        id: minimalView
        visible: cigIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        BuckshotCigSprite {
            anchors.centerIn: parent
            width: 28
            height: 28
            mode: "cig"
            lit: true
            compact: true
            tiltAngle: -28
            animateSmoke: minimalView.visible
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 344 x 124 Buckshot CRT Bezel)
    // =========================================================================
    Item {
        id: extendedView
        visible: cigIsland.stage === "extended"
        anchors.fill: parent

        // Inner Buckshot CRT monitor surface inside Reticle Shell's pure #000000 capsule
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: 18
            color: "#070907"
            border.width: 1
            border.color: cigIsland.crtDivider
            clip: true
            antialiasing: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                spacing: 12

                // Left: Open Buckshot Pack showing live remaining cigarettes
                BuckshotCigSprite {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 64
                    mode: "pack"
                    totalSlots: CigaretteService.activeSlotTotal
                    remainingCount: CigaretteService.remainingInPack
                }

                // Center: Tabular Buckshot readout + LAST timestamp + mini cigarette pip row
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: cigIsland.countReadout
                            color: cigIsland.statusPhosphor
                            font.family: Theme.fontFamily
                            font.pixelSize: 18
                            font.weight: Font.Bold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            visible: CigaretteService.overCap || CigaretteService.inCooldown
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: extTagText.implicitWidth + 10
                            implicitHeight: 16
                            radius: 8
                            color: CigaretteService.overCap
                                ? Qt.rgba(255 / 255, 69 / 255, 58 / 255, 0.20)
                                : Qt.rgba(255 / 255, 159 / 255, 10 / 255, 0.20)
                            antialiasing: true

                            Text {
                                id: extTagText
                                anchors.centerIn: parent
                                text: CigaretteService.overCap
                                    ? "CAP"
                                    : ("WAIT " + CigaretteService.cooldownLeftText)
                                color: CigaretteService.overCap ? cigIsland.crtRed : cigIsland.crtAmber
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "LAST: " + CigaretteService.elapsedCompactText
                        color: cigIsland.boneMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    // Compact tally row of miniature cigarette pips
                    Item {
                        id: extPipStrip
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18

                        readonly property int pipSlots: Math.min(16, Math.max(10, CigaretteService.dailyCap > 0 ? CigaretteService.dailyCap : CigaretteService.packSize))

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Repeater {
                                model: extPipStrip.pipSlots

                                delegate: Item {
                                    id: pipItem
                                    required property int index
                                    readonly property bool smoked: index < CigaretteService.count
                                    readonly property bool latestSmoked: smoked && index === Math.min(CigaretteService.count, extPipStrip.pipSlots) - 1

                                    width: 7
                                    height: 16

                                    // Smoked = stubbed ash/ember; Remaining = crisp cork + cream
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 5
                                        height: pipItem.smoked ? 8 : 15
                                        radius: 1.2
                                        color: pipItem.smoked ? cigIsland.ashGrey : cigIsland.boneCream
                                        opacity: pipItem.smoked ? 0.78 : 0.95
                                        antialiasing: true

                                        // Cork filter at base
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            height: 5
                                            radius: 1
                                            color: pipItem.smoked ? "#5E432C" : cigIsland.corkFilter
                                        }

                                        // Live glowing ember tip on most recent smoked cigarette
                                        Rectangle {
                                            visible: pipItem.latestSmoked
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            height: 2.5
                                            radius: 1
                                            color: cigIsland.emberOrange
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Right: Gritty tactile +1 industrial ember button
                BuckshotActionButton {
                    Layout.alignment: Qt.AlignVCenter
                    label: "+1"
                    primary: true
                    warningState: CigaretteService.inCooldown
                    btnWidth: 48
                    btnHeight: 46
                    btnRadius: 12
                    onTriggered: CigaretteService.addCigarette()
                }
            }

            // Subtle CRT micro-scanlines layered gently over the inner viewport
            CrtScanlines {
                anchors.fill: parent
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED (Left-Click / Detached — 400 x 384)
    // =========================================================================
    Item {
        id: expandedView
        visible: cigIsland.stage === "expanded"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            anchors.topMargin: 2
            anchors.bottomMargin: 4
            spacing: 10

            // 1. Hero Buckshot CRT Panel
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                radius: 14
                color: "#060806"
                border.width: 1
                border.color: Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.16)
                clip: true
                antialiasing: true

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.topMargin: 10
                    anchors.bottomMargin: 10
                    spacing: 12

                    // Left: Detailed Open Buckshot Pack + live horizontal burning cigarette
                    Item {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 122
                        Layout.preferredHeight: 92

                        BuckshotCigSprite {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 62
                            height: 86
                            mode: "pack"
                            totalSlots: CigaretteService.activeSlotTotal
                            remainingCount: CigaretteService.remainingInPack
                        }

                        BuckshotCigSprite {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            width: 66
                            height: 44
                            mode: "cig"
                            lit: true
                            compact: false
                            tiltAngle: 0
                            animateSmoke: expandedView.visible
                        }
                    }

                    // Right: Stark tabular CRT readout + industrial -1 / +1 LIGHT buttons
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "COUNT: " + cigIsland.countReadout
                                color: cigIsland.statusPhosphor
                                font.family: Theme.fontFamily
                                font.pixelSize: 16
                                font.weight: Font.Bold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Item { Layout.fillWidth: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "SINCE LAST: " + CigaretteService.elapsedText
                                color: cigIsland.boneCream
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Item { Layout.fillWidth: true }
                        }

                        // Cooldown badge or status subtitle
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            BuckshotActionButton {
                                label: "-1"
                                primary: false
                                enabled: CigaretteService.count > 0
                                btnWidth: 42
                                btnHeight: 30
                                btnRadius: 10
                                onTriggered: CigaretteService.removeCigarette()
                            }

                            BuckshotActionButton {
                                label: "+1 LIGHT"
                                primary: true
                                warningState: CigaretteService.inCooldown
                                btnWidth: 102
                                btnHeight: 30
                                btnRadius: 10
                                onTriggered: CigaretteService.addCigarette()
                            }

                            Rectangle {
                                visible: CigaretteService.inCooldown
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: cdTagText.implicitWidth + 10
                                implicitHeight: 20
                                radius: 6
                                color: Qt.rgba(255 / 255, 159 / 255, 10 / 255, 0.18)
                                antialiasing: true

                                Text {
                                    id: cdTagText
                                    anchors.centerIn: parent
                                    text: "CD " + CigaretteService.cooldownLeftText
                                    color: cigIsland.crtAmber
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.Bold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }
                }

                CrtScanlines {
                    anchors.fill: parent
                }
            }

            // 2. Interactive Pack Slot Tray
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 14

                    Text {
                        text: CigaretteService.dailyCap > 0 ? "DAILY RACK" : "PACK RACK"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: CigaretteService.remainingInPack > 0
                            ? (CigaretteService.remainingInPack + " remaining")
                            : (CigaretteService.dailyCap > 0 ? "Cap reached" : "Pack empty")
                        color: CigaretteService.overCap ? cigIsland.crtRed : cigIsland.boneMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Item {
                    id: packTrayHost
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46

                    readonly property int slotTotal: Math.max(1, CigaretteService.activeSlotTotal)
                    readonly property bool twoRowRack: slotTotal > 20
                    readonly property int cols: twoRowRack ? Math.ceil(slotTotal / 2) : slotTotal
                    readonly property int slotW: Math.max(10, Math.min(20, Math.floor((width - (cols - 1) * 4) / cols)))
                    readonly property int slotH: twoRowRack ? 20 : 42

                    Grid {
                        anchors.centerIn: parent
                        columns: packTrayHost.cols
                        columnSpacing: Math.max(3, Math.min(8, Math.floor((packTrayHost.width - packTrayHost.cols * packTrayHost.slotW) / Math.max(1, packTrayHost.cols - 1))))
                        rowSpacing: 4

                        Repeater {
                            model: packTrayHost.slotTotal

                            delegate: Item {
                                id: slotItem
                                required property int index
                                readonly property bool isSmoked: index < CigaretteService.count
                                readonly property bool isLatestSmoked: isSmoked && index === Math.min(CigaretteService.count, packTrayHost.slotTotal) - 1
                                readonly property bool isNextSlot: index === CigaretteService.count

                                width: packTrayHost.slotW
                                height: packTrayHost.slotH

                                scale: slotArea.pressed ? 0.88 : (slotArea.containsMouse ? 1.10 : 1.0)
                                transformOrigin: Item.Bottom

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                                }

                                // Illustrated vertical cigarette / charred smoked stub
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.max(6, Math.min(10, parent.width - 2))
                                    height: slotItem.isSmoked
                                        ? Math.max(11, Math.round(parent.height * 0.44))
                                        : (parent.height - 2)
                                    radius: 1.8
                                    color: slotItem.isSmoked ? cigIsland.ashGrey : cigIsland.boneCream
                                    border.width: 1
                                    border.color: "#12100E"
                                    opacity: slotItem.isSmoked ? 0.82 : (slotItem.isNextSlot && slotArea.containsMouse ? 1.0 : 0.94)
                                    antialiasing: true

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: Theme.scaledDuration(200)
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    // Cork filter base
                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.margins: 1
                                        height: Math.max(5, Math.round(slotItem.height * 0.26))
                                        radius: 1
                                        color: slotItem.isSmoked ? "#66462B" : cigIsland.corkFilter
                                    }

                                    // Charred ash cap when smoked
                                    Rectangle {
                                        visible: slotItem.isSmoked
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 1
                                        height: 3.5
                                        radius: 1
                                        color: slotItem.isLatestSmoked ? cigIsland.emberOrange : "#242426"
                                    }

                                    // Hot ember core on the latest smoked cigarette
                                    Rectangle {
                                        visible: slotItem.isLatestSmoked
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: parent.top
                                        anchors.topMargin: 1.5
                                        width: Math.max(3, parent.width - 5)
                                        height: 2
                                        radius: 1
                                        color: "#FF9F0A"
                                    }
                                }

                                MouseArea {
                                    id: slotArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!slotItem.isSmoked) {
                                            CigaretteService.addCigarette();
                                        } else if (slotItem.isLatestSmoked) {
                                            CigaretteService.removeCigarette();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Hairline CRT Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: cigIsland.crtDivider
            }

            // 3. Controls (Wait Cooldown + Daily Cap)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Wait Cooldown segmented CRT pills
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 8

                    Text {
                        text: "Wait Cooldown"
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
                            model: CigaretteService.cooldownOptions

                            delegate: Rectangle {
                                required property int modelData
                                readonly property bool selected: CigaretteService.cooldownMin === modelData
                                readonly property string optLabel: modelData === 0
                                    ? "Off"
                                    : (modelData === 120 ? "2h" : (modelData + "m"))

                                width: cdOptLabel.implicitWidth + 14
                                height: 26
                                radius: 13
                                color: selected
                                    ? cigIsland.crtGreen
                                    : (cdOptArea.containsMouse
                                        ? Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.16)
                                        : Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.07))
                                scale: cdOptArea.pressed ? 0.94 : 1.0
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Text {
                                    id: cdOptLabel
                                    anchors.centerIn: parent
                                    text: parent.optLabel
                                    color: parent.selected ? "#090D07" : cigIsland.boneCream
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: parent.selected ? Font.Bold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: cdOptArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: CigaretteService.setCooldownMin(modelData)
                                }
                            }
                        }
                    }
                }

                // Daily Cap stepper (0 displays as Off)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 8

                    Text {
                        text: "Daily Cap"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }

                    Row {
                        spacing: 8

                        CrtStepButton {
                            symbol: "−"
                            enabled: CigaretteService.dailyCap > 0
                            onTriggered: CigaretteService.setDailyCap(CigaretteService.dailyCap - 1)
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 78
                            horizontalAlignment: Text.AlignHCenter
                            text: CigaretteService.dailyCap > 0
                                ? (CigaretteService.dailyCap + " / day")
                                : "Off"
                            color: cigIsland.boneCream
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        CrtStepButton {
                            symbol: "+"
                            enabled: CigaretteService.dailyCap < 40
                            onTriggered: CigaretteService.setDailyCap(CigaretteService.dailyCap + 1)
                        }
                    }
                }
            }

            // Hairline CRT Divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: cigIsland.crtDivider
            }

            // 4. 7-Day CRT Phosphor History Bar Strip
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
                        text: "7D AVG: " + CigaretteService.weeklyAvgText
                        color: cigIsland.crtGreen
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                RowLayout {
                    id: historyBarRow
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 6

                    readonly property int maxBarVal: {
                        let m = CigaretteService.dailyCap > 0 ? CigaretteService.dailyCap : 10;
                        const list = CigaretteService.sevenDaySeries || [];
                        for (let i = 0; i < list.length; ++i) {
                            if (list[i].count > m) {
                                m = list[i].count;
                            }
                        }
                        return Math.max(4, m);
                    }

                    Repeater {
                        model: CigaretteService.sevenDaySeries

                        delegate: ColumnLayout {
                            required property var modelData
                            readonly property int effectiveCap: modelData.cap > 0 ? modelData.cap : CigaretteService.dailyCap
                            readonly property bool isOver: effectiveCap > 0 && modelData.count >= effectiveCap
                            readonly property real ratio: Math.max(0.0, Math.min(1.0, modelData.count / historyBarRow.maxBarVal))

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(modelData.count)
                                color: isOver
                                    ? cigIsland.crtRed
                                    : (modelData.isToday ? cigIsland.crtGreen : cigIsland.boneMuted)
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: modelData.isToday ? Font.Bold : Font.Normal
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Item {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 26
                                Layout.fillHeight: true
                                Layout.minimumHeight: 34

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.06)
                                    antialiasing: true
                                }

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: modelData.count > 0 ? Math.max(5, Math.round(parent.height * ratio)) : 0
                                    radius: 5
                                    color: isOver ? cigIsland.crtRed : cigIsland.crtGreen
                                    opacity: modelData.isToday ? 1.0 : 0.78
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
                                color: modelData.isToday ? cigIsland.boneCream : "#8E8E93"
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
    // INLINE BUCKSHOT CRT MICRO-SCANLINES & INDUSTRIAL CONTROLS
    // =========================================================================
    component CrtScanlines: Canvas {
        enabled: false
        renderStrategy: Canvas.Cooperative
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "rgba(0, 0, 0, 0.22)";
            for (let y = 0; y < height; y += 4) {
                ctx.fillRect(0, y, width, 2);
            }
        }
    }

    component BuckshotActionButton: Rectangle {
        id: actBtn

        property string label: ""
        property bool primary: false
        property bool warningState: false
        property int btnWidth: 48
        property int btnHeight: 30
        property int btnRadius: 10
        signal triggered()

        implicitWidth: btnWidth
        implicitHeight: btnHeight
        radius: btnRadius
        opacity: enabled ? (actArea.pressed ? 0.88 : (primary && warningState ? 0.86 : 1.0)) : 0.35
        scale: actArea.pressed ? 0.94 : (actArea.containsMouse ? 1.03 : 1.0)
        color: {
            if (primary) {
                if (warningState) {
                    if (actArea.pressed) return "#6E231B";
                    return actArea.containsMouse ? "#9C3126" : "#7F261D";
                }
                if (actArea.pressed) return "#96261D";
                return actArea.containsMouse ? cigIsland.buckshotRedLit : cigIsland.buckshotRed;
            }
            if (actArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
            return actArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09);
        }
        border.width: (primary && warningState) ? 1.5 : 0
        border.color: (primary && warningState) ? cigIsland.crtAmber : "transparent"
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(105); easing.type: Easing.OutCubic }
        }

        // Subtle industrial ember glow bar along bottom of primary button
        Rectangle {
            visible: actBtn.primary
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.bottomMargin: 2
            height: 2
            radius: 1
            color: actBtn.warningState ? cigIsland.crtAmber : cigIsland.emberOrange
            opacity: actArea.containsMouse ? 0.95 : 0.65
        }

        Text {
            anchors.centerIn: parent
            text: actBtn.label
            color: actBtn.primary ? "#FFF6EE" : cigIsland.boneCream
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }

        MouseArea {
            id: actArea
            anchors.fill: parent
            enabled: actBtn.enabled
            hoverEnabled: true
            cursorShape: actBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: actBtn.triggered()
        }
    }

    component CrtStepButton: Rectangle {
        id: crtStep

        property string symbol: "+"
        signal triggered()

        implicitWidth: 26
        implicitHeight: 26
        radius: 13
        opacity: enabled ? 1.0 : 0.34
        scale: crtStepArea.pressed ? 0.92 : (crtStepArea.containsMouse ? 1.05 : 1.0)
        color: crtStepArea.pressed
            ? Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.18)
            : (crtStepArea.containsMouse
                ? Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.16)
                : Qt.rgba(167 / 255, 201 / 255, 87 / 255, 0.08))
        antialiasing: true

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
        }

        Text {
            anchors.centerIn: parent
            text: crtStep.symbol
            color: cigIsland.boneCream
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }

        MouseArea {
            id: crtStepArea
            anchors.fill: parent
            enabled: crtStep.enabled
            hoverEnabled: true
            cursorShape: crtStep.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: crtStep.triggered()
        }
    }
}
