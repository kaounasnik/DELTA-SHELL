import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: prodGrid

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.githubGreen // #39D353
    readonly property int _rev: ProductivityService.dataRevision
    readonly property string activeApp: ProductivityService.selectedGridApp
    readonly property var trackedApps: ProductivityService.trackedApps

    readonly property int todaySeconds: {
        const _r = _rev;
        return ProductivityService.todaySecondsForApp(activeApp);
    }

    readonly property var weekDays: {
        const _r = _rev;
        return ProductivityService.weekGridData(activeApp);
    }

    readonly property int weekTotalSeconds: {
        let sum = 0;
        for (let i = 0; i < weekDays.length; ++i) {
            sum += weekDays[i].seconds || 0;
        }
        return sum;
    }

    readonly property int gridWeekCols: 25
    readonly property int gridCellSize: 12
    readonly property int gridCellGap: 3
    readonly property int gridCellStride: gridCellSize + gridCellGap // 15px

    readonly property var monthsData: {
        const _r = _rev;
        return stage === "expanded"
            ? ProductivityService.monthsGridData(activeApp, gridWeekCols)
            : ({ weeks: [], monthMarkers: [], totalSeconds: 0, activeDays: 0 });
    }

    // Hover inspection state
    property int hoveredWeekIdx: -1
    property int hoveredMonthCol: -1
    property int hoveredMonthRow: -1
    property bool appDrawerOpen: false

    readonly property var hoveredMonthCell: {
        const weeks = monthsData.weeks || [];
        if (hoveredMonthCol >= 0 && hoveredMonthCol < weeks.length
            && hoveredMonthRow >= 0 && hoveredMonthRow < 7) {
            return weeks[hoveredMonthCol][hoveredMonthRow] || null;
        }
        return null;
    }

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 430;
        if (stage === "extended") return 264;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 210;
        if (stage === "extended") return 102;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        hoveredWeekIdx = -1;
        hoveredMonthCol = -1;
        hoveredMonthRow = -1;
        if (stage !== "expanded") {
            appDrawerOpen = false;
        }
    }

    function cellFillColor(opacityVal, isFuture) {
        if (isFuture) {
            return Qt.rgba(1, 1, 1, 0.025);
        }
        if (opacityVal > 0.001) {
            return Theme.accentSurface(accent, opacityVal);
        }
        return Qt.rgba(1, 1, 1, 0.07);
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Crisp GitHub Green Rounded Square)
    // =========================================================================
    Item {
        id: minimalView
        visible: prodGrid.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            // Optically centered 14x14 GitHub green tile reflecting today's focus brightness
            Rectangle {
                anchors.centerIn: parent
                width: 14
                height: 14
                radius: 4
                color: prodGrid.accent
                opacity: prodGrid.todaySeconds > 0
                    ? Math.min(1.0, 0.72 + 0.28 * Math.sqrt(Math.min(1.0, prodGrid.todaySeconds / 3600)))
                    : 0.62
                antialiasing: true

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (264x102 — 7-Day Past-Week GitHub Grid)
    // =========================================================================
    Item {
        id: extendedView
        visible: prodGrid.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 12

            // Header: Selected App Name + Weekly Total / Hovered Day Readout
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Row {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 2.5
                        color: prodGrid.accent
                        antialiasing: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(40, parent.width - 14)
                        text: prodGrid.activeApp.length > 0 ? prodGrid.activeApp : "Focus Grid"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: {
                        if (prodGrid.hoveredWeekIdx >= 0 && prodGrid.hoveredWeekIdx < prodGrid.weekDays.length) {
                            const d = prodGrid.weekDays[prodGrid.hoveredWeekIdx];
                            return d.dayLabel + " · " + ProductivityService.formatDuration(d.seconds);
                        }
                        return ProductivityService.formatDuration(prodGrid.weekTotalSeconds);
                    }
                    color: prodGrid.hoveredWeekIdx >= 0 ? "#F5F5F7" : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // 7-Column Past-Week Grid (Mon..Sun labels + opacity-scaled green squares)
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                Repeater {
                    model: prodGrid.weekDays

                    delegate: Item {
                        required property var modelData
                        required property int index

                        readonly property bool isHovered: prodGrid.hoveredWeekIdx === index

                        width: 28
                        height: 48

                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 7

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.dayLabel
                                color: (modelData.isToday || isHovered) ? "#F5F5F7" : "#8E8E93"
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: modelData.isToday ? Font.DemiBold : Font.Medium
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 26
                                height: 26
                                radius: 6
                                color: prodGrid.cellFillColor(modelData.opacityLevel, modelData.isFuture)
                                border.width: (isHovered || modelData.isToday || modelData.opacityLevel <= 0) ? 1 : 0
                                border.color: {
                                    if (isHovered) return Qt.rgba(1, 1, 1, 0.72);
                                    if (modelData.isToday) return Qt.rgba(1, 1, 1, 0.36);
                                    return modelData.isFuture ? Qt.rgba(1, 1, 1, 0.02) : Qt.rgba(1, 1, 1, 0.04);
                                }
                                scale: isHovered ? 1.08 : 1.0
                                transformOrigin: Item.Center
                                antialiasing: true

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(130)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.scaledDuration(160)
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.NoButton
                            onEntered: prodGrid.hoveredWeekIdx = index
                            onExited: {
                                if (prodGrid.hoveredWeekIdx === index) {
                                    prodGrid.hoveredWeekIdx = -1;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (430x210 — 1:1 GitHub Multi-Month Matrix)
    // =========================================================================
    Item {
        id: expandedView
        visible: prodGrid.stage === "expanded"
        anchors.fill: parent

        // Backdrop catcher to close the inline app selector drawer when clicking elsewhere
        MouseArea {
            anchors.fill: parent
            z: 15
            visible: prodGrid.appDrawerOpen
            acceptedButtons: Qt.LeftButton
            onClicked: prodGrid.appDrawerOpen = false
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 6
            anchors.bottomMargin: 8
            spacing: 10

            // Top bar: Wayland-safe inline App Selector + Hover/Total Readout
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // Inline collapsible App Selector pill (zero Wayland popups)
                Rectangle {
                    id: appSelectorPill
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: Math.min(206, Math.max(124, selectorLabel.implicitWidth + 44))
                    radius: 14
                    antialiasing: true
                    color: {
                        if (prodGrid.appDrawerOpen) return Qt.rgba(1, 1, 1, 0.18);
                        if (appSelectorArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
                        return appSelectorArea.containsMouse ? Qt.rgba(1, 1, 1, 0.15) : Qt.rgba(1, 1, 1, 0.09);
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 7

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            width: 8
                            height: 8
                            radius: 2.5
                            color: prodGrid.accent
                            antialiasing: true
                        }

                        Text {
                            id: selectorLabel
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: prodGrid.activeApp.length > 0 ? prodGrid.activeApp : "No Apps Tracked"
                            color: prodGrid.activeApp.length > 0 ? "#F5F5F7" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Shape {
                            visible: prodGrid.trackedApps.length > 0
                            Layout.alignment: Qt.AlignVCenter
                            width: 10
                            height: 10
                            preferredRendererType: Shape.CurveRenderer
                            antialiasing: true
                            rotation: prodGrid.appDrawerOpen ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(160)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: Qt.rgba(1, 1, 1, 0.72)
                                strokeWidth: 1.7
                                capStyle: ShapePath.RoundCap
                                joinStyle: ShapePath.RoundJoin

                                startX: 2.0
                                startY: 3.5
                                PathLine { x: 5.0; y: 6.8 }
                                PathLine { x: 8.0; y: 3.5 }
                            }
                        }
                    }

                    MouseArea {
                        id: appSelectorArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: prodGrid.trackedApps.length > 0
                        acceptedButtons: Qt.LeftButton
                        cursorShape: prodGrid.trackedApps.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: prodGrid.appDrawerOpen = !prodGrid.appDrawerOpen
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                // Right live hover inspection or multi-month total readout
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: {
                        if (prodGrid.hoveredMonthCell) {
                            const c = prodGrid.hoveredMonthCell;
                            return c.displayDate + " · " + ProductivityService.formatDuration(c.seconds);
                        }
                        return ProductivityService.formatDuration(prodGrid.monthsData.totalSeconds || 0);
                    }
                    color: prodGrid.hoveredMonthCell ? "#F5F5F7" : "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // 1:1 GitHub Multi-Month Contribution Matrix (Month headers + Mon/Wed/Fri + 7x25 cells)
            Item {
                id: matrixContainer
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 32 + prodGrid.gridWeekCols * prodGrid.gridCellStride - prodGrid.gridCellGap
                Layout.preferredHeight: 16 + 7 * prodGrid.gridCellStride - prodGrid.gridCellGap

                readonly property int labelColW: 26
                readonly property int labelGap: 6
                readonly property int gridOriginX: labelColW + labelGap
                readonly property int gridOriginY: 16

                // Month labels aligned accurately over their first week column
                Repeater {
                    model: prodGrid.monthsData.monthMarkers || []

                    delegate: Text {
                        required property var modelData
                        x: matrixContainer.gridOriginX + modelData.colIndex * prodGrid.gridCellStride
                        y: 0
                        text: modelData.label
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                // Subtle Mon / Wed / Fri weekday row labels on the left
                Repeater {
                    model: [
                        { row: 0, label: "Mon" },
                        { row: 2, label: "Wed" },
                        { row: 4, label: "Fri" }
                    ]

                    delegate: Text {
                        required property var modelData
                        x: 0
                        y: matrixContainer.gridOriginY + modelData.row * prodGrid.gridCellStride + 1
                        width: matrixContainer.labelColW
                        text: modelData.label
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        horizontalAlignment: Text.AlignRight
                        textFormat: Text.PlainText
                    }
                }

                // 7x25 GitHub Contribution Squares
                Item {
                    id: cellsArea
                    x: matrixContainer.gridOriginX
                    y: matrixContainer.gridOriginY
                    width: prodGrid.gridWeekCols * prodGrid.gridCellStride - prodGrid.gridCellGap
                    height: 7 * prodGrid.gridCellStride - prodGrid.gridCellGap

                    Row {
                        spacing: prodGrid.gridCellGap

                        Repeater {
                            model: prodGrid.monthsData.weeks || []

                            delegate: Column {
                                id: weekCol
                                required property var modelData
                                required property int index
                                readonly property int colIndex: index

                                spacing: prodGrid.gridCellGap

                                Repeater {
                                    model: weekCol.modelData

                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index

                                        readonly property bool isCellHovered: prodGrid.hoveredMonthCol === weekCol.colIndex
                                            && prodGrid.hoveredMonthRow === index

                                        width: prodGrid.gridCellSize
                                        height: prodGrid.gridCellSize
                                        radius: 2.5
                                        color: prodGrid.cellFillColor(modelData.opacity, modelData.isFuture)
                                        border.width: (isCellHovered || modelData.isToday || modelData.opacity <= 0) ? 1 : 0
                                        border.color: {
                                            if (isCellHovered) return "#FFFFFF";
                                            if (modelData.isToday) return Qt.rgba(1, 1, 1, 0.48);
                                            return modelData.isFuture
                                                ? Qt.rgba(1, 1, 1, 0.02)
                                                : Qt.rgba(1, 1, 1, 0.04);
                                        }
                                        antialiasing: true
                                    }
                                }
                            }
                        }
                    }

                    // Single lightweight MouseArea for instant zero-overhead 175-cell hover scrubbing
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton

                        function updateHover(mx, my) {
                            const col = Math.floor(mx / prodGrid.gridCellStride);
                            const row = Math.floor(my / prodGrid.gridCellStride);
                            const weeks = prodGrid.monthsData.weeks || [];
                            if (col >= 0 && col < weeks.length && row >= 0 && row < 7) {
                                prodGrid.hoveredMonthCol = col;
                                prodGrid.hoveredMonthRow = row;
                            } else {
                                prodGrid.hoveredMonthCol = -1;
                                prodGrid.hoveredMonthRow = -1;
                            }
                        }

                        onPositionChanged: mouse => updateHover(mouse.x, mouse.y)
                        onEntered: updateHover(mouseX, mouseY)
                        onExited: {
                            prodGrid.hoveredMonthCol = -1;
                            prodGrid.hoveredMonthRow = -1;
                        }
                    }
                }
            }

            // Quiet bottom metadata + authentic GitHub "Less [5 squares] More" legend
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: {
                        const days = prodGrid.monthsData.activeDays || 0;
                        return days === 1 ? "1 active day" : (days + " active days");
                    }
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Item {
                    Layout.fillWidth: true
                }

                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Less"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Normal
                        textFormat: Text.PlainText
                    }

                    Repeater {
                        model: [0.0, 0.32, 0.54, 0.76, 1.0]

                        delegate: Rectangle {
                            required property real modelData
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            width: 9
                            height: 9
                            radius: 2
                            color: modelData <= 0.0
                                ? Qt.rgba(1, 1, 1, 0.07)
                                : Theme.accentSurface(prodGrid.accent, modelData)
                            border.width: modelData <= 0.0 ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.04)
                            antialiasing: true
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "More"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Normal
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        // Wayland-safe inline collapsible App Selector dropdown drawer
        Rectangle {
            id: appDropdownDrawer
            z: 20
            x: 12
            y: 38
            width: 214
            readonly property int targetDrawerH: Math.min(156, Math.max(36, prodGrid.trackedApps.length * 28 + 8))
            height: prodGrid.appDrawerOpen ? targetDrawerH : 0
            opacity: prodGrid.appDrawerOpen ? 1.0 : 0.0
            visible: height > 1
            radius: 12
            color: Qt.rgba(0.05, 0.05, 0.07, 0.96)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.14)
            clip: true
            antialiasing: true

            Behavior on height {
                NumberAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutExpo
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.scaledDuration(140)
                    easing.type: Easing.OutCubic
                }
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 4
                contentWidth: width
                contentHeight: appListCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: appListCol
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: prodGrid.trackedApps

                        delegate: Rectangle {
                            required property string modelData
                            readonly property bool selected: modelData === prodGrid.activeApp
                            readonly property int totalSec: ProductivityService.totalSecondsForApp(modelData)

                            width: appListCol.width
                            height: 26
                            radius: 8
                            color: selected
                                ? Theme.accentSurface(prodGrid.accent, 0.20)
                                : (appRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent")
                            antialiasing: true

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 6

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    width: 6
                                    height: 6
                                    radius: 2
                                    color: selected ? prodGrid.accent : Qt.rgba(1, 1, 1, 0.22)
                                    antialiasing: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: modelData
                                    color: selected ? "#FFFFFF" : "#D1D1D6"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: selected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: ProductivityService.formatDuration(totalSec)
                                    color: selected ? prodGrid.accent : "#8E8E93"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                id: appRowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ProductivityService.setSelectedGridApp(modelData);
                                    prodGrid.appDrawerOpen = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
