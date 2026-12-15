import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: calendarIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property var todayDate: SystemService.dateObj || new Date()
    readonly property int todayYear: todayDate.getFullYear()
    readonly property int todayMonth: todayDate.getMonth()
    readonly property int todayDay: todayDate.getDate()
    readonly property bool isTodaySunday: todayDate.getDay() === 0

    // Month browsing state for Stage 3 (expanded)
    property int viewYear: todayYear
    property int viewMonth: todayMonth
    readonly property bool isCurrentMonthView: viewYear === todayYear && viewMonth === todayMonth

    readonly property var shortDayLabels: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    readonly property var narrowDayLabels: ["M", "T", "W", "T", "F", "S", "S"]
    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]

    // Current week (Monday..Sunday) for Stage 2 (extended)
    readonly property var currentWeekDays: {
        const y = todayYear;
        const m = todayMonth;
        const d = todayDay;
        const base = new Date(y, m, d);
        const jsDay = base.getDay(); // 0=Sun..6=Sat
        const mondayOffset = (jsDay === 0) ? -6 : (1 - jsDay);
        const list = [];

        for (let i = 0; i < 7; ++i) {
            const dt = new Date(y, m, d + mondayOffset + i);
            list.push({
                label: shortDayLabels[i],
                dayNum: dt.getDate(),
                isSunday: i === 6,
                isToday: dt.getFullYear() === y && dt.getMonth() === m && dt.getDate() === d
            });
        }
        return list;
    }

    // Dynamic 5- or 6-row monthly grid (Monday-first) for Stage 3 (expanded)
    readonly property var monthGridCells: {
        const y = viewYear;
        const m = viewMonth;
        const firstOfMonth = new Date(y, m, 1);
        const firstJsDay = firstOfMonth.getDay(); // 0=Sun..6=Sat
        const leadingBlanks = (firstJsDay === 0) ? 6 : (firstJsDay - 1);
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const totalCells = Math.ceil((leadingBlanks + daysInMonth) / 7) * 7;

        const cells = [];
        for (let i = 0; i < totalCells; ++i) {
            const dt = new Date(y, m, 1 - leadingBlanks + i);
            cells.push({
                dayNum: dt.getDate(),
                inMonth: dt.getMonth() === m,
                isSunday: (i % 7) === 6,
                isToday: dt.getFullYear() === todayYear
                    && dt.getMonth() === todayMonth
                    && dt.getDate() === todayDay
            });
        }
        return cells;
    }

    readonly property int monthRowCount: Math.max(5, Math.ceil(monthGridCells.length / 7))
    // Header(30) + weekdayRow(18) + grid(rows*28) + margins(20) + spacing(16)
    readonly property int expandedTargetH: 84 + (monthRowCount * 28)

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

    function stepMonth(delta) {
        const next = new Date(viewYear, viewMonth + delta, 1);
        viewYear = next.getFullYear();
        viewMonth = next.getMonth();
    }

    function jumpToToday() {
        viewYear = todayYear;
        viewMonth = todayMonth;
    }

    onStageChanged: {
        if (stage === "minimal") {
            jumpToToday();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Crisp Date Number — Red on Sundays)
    // =========================================================================
    Item {
        id: minimalView
        visible: calendarIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: calendarIsland.isTodaySunday
                ? Theme.accentSurface(Theme.critical, 0.16)
                : Qt.rgba(1, 1, 1, 0.08)
            border.width: calendarIsland.isTodaySunday ? 1 : 0
            border.color: Theme.accentSurface(Theme.critical, 0.55)
            antialiasing: true
        }

        Text {
            anchors.centerIn: parent
            text: String(calendarIsland.todayDay)
            color: calendarIsland.isTodaySunday ? Theme.critical : Theme.neutral
            font.family: Theme.fontFamily
            font.pixelSize: 15
            font.weight: Font.Bold
            renderType: Text.NativeRendering
            textFormat: Text.PlainText
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Current Week Mon..Sun)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: calendarIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 8

        // Subtle Month + Year caption
        Text {
            Layout.fillWidth: true
            text: calendarIsland.monthNames[calendarIsland.todayMonth] + " " + calendarIsland.todayYear
            color: Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontXs
            font.weight: Font.Medium
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
        }

        // 7-column Mon..Sun week strip
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 2

            Repeater {
                model: calendarIsland.currentWeekDays

                delegate: ColumnLayout {
                    id: weekCol
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: weekCol.modelData.label
                        color: weekCol.modelData.isSunday ? Theme.critical : Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: weekCol.modelData.isToday ? Font.Bold : Font.Normal
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: 13
                        antialiasing: true
                        color: {
                            if (!weekCol.modelData.isToday) return "transparent";
                            return weekCol.modelData.isSunday ? Theme.critical : Theme.neutral;
                        }

                        Text {
                            anchors.centerIn: parent
                            text: String(weekCol.modelData.dayNum)
                            color: {
                                if (weekCol.modelData.isToday) {
                                    return weekCol.modelData.isSunday ? "#FFFFFF" : "#000000";
                                }
                                return weekCol.modelData.isSunday ? Theme.critical : Theme.textPrimary;
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSm
                            font.weight: weekCol.modelData.isToday ? Font.Bold : Font.Medium
                            renderType: Text.NativeRendering
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (Full Monthly Calendar Grid)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: calendarIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 8

        // Month navigation header
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            spacing: 6

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: prevArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf053"
                    color: Theme.textPrimary
                    size: 10
                }

                MouseArea {
                    id: prevArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: calendarIsland.stepMonth(-1)
                }
            }

            Text {
                Layout.fillWidth: true
                text: calendarIsland.monthNames[calendarIsland.viewMonth] + " " + calendarIsland.viewYear
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSm
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // Subtle "Today" jump pill strictly when viewing another month
            Rectangle {
                visible: !calendarIsland.isCurrentMonthView
                Layout.preferredWidth: 48
                Layout.preferredHeight: 22
                radius: 11
                color: todayJumpArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline

                Text {
                    anchors.centerIn: parent
                    text: "Today"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: todayJumpArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: calendarIsland.jumpToToday()
                }
            }

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                color: nextArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.tileOffBg
                border.width: 1
                border.color: Theme.borderHairline

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf054"
                    color: Theme.textPrimary
                    size: 10
                }

                MouseArea {
                    id: nextArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: calendarIsland.stepMonth(1)
                }
            }
        }

        // 7-column weekday header (M T W T F S S)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 18
            spacing: 0

            Repeater {
                model: calendarIsland.narrowDayLabels

                delegate: Text {
                    required property string modelData
                    required property int index

                    Layout.fillWidth: true
                    text: modelData
                    color: index === 6 ? Theme.critical : Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                }
            }
        }

        // Dynamic 5- or 6-row monthly date grid
        GridLayout {
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 0
            rowSpacing: 2

            Repeater {
                model: calendarIsland.monthGridCells

                delegate: Item {
                    id: dayCell
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: 26

                    Rectangle {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        radius: 12
                        antialiasing: true
                        color: {
                            if (!dayCell.modelData.isToday) return "transparent";
                            return dayCell.modelData.isSunday ? Theme.critical : Theme.neutral;
                        }

                        Text {
                            anchors.centerIn: parent
                            text: String(dayCell.modelData.dayNum)
                            color: {
                                if (dayCell.modelData.isToday) {
                                    return dayCell.modelData.isSunday ? "#FFFFFF" : "#000000";
                                }
                                if (dayCell.modelData.isSunday) {
                                    return Theme.critical;
                                }
                                return Theme.textPrimary;
                            }
                            opacity: dayCell.modelData.inMonth ? 1.0 : 0.28
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: dayCell.modelData.isToday ? Font.Bold : Font.Normal
                            renderType: Text.NativeRendering
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }
}
