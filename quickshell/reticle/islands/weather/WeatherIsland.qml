import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: weatherIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property var cur: WeatherService.current
    readonly property color dynamicAccent: (cur && cur.accentColor) ? cur.accentColor : "#5AC8FA"
    readonly property bool hasData: WeatherService.hasData
    readonly property string cityLabel: LocationService.cityName.length > 0 ? LocationService.cityName : "Local"
    readonly property real weekSpan: Math.max(1.0, WeatherService.weekMaxTemp - WeatherService.weekMinTemp)

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 368;
        if (stage === "extended") return 360;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 316;
        if (stage === "extended") return 154;
        return Theme.islandMinimalSize;
    }

    function tempFraction(val) {
        return Math.max(0.0, Math.min(1.0, (Number(val) - WeatherService.weekMinTemp) / weekSpan));
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 — Colored WeatherIcon framed by temp accent)
    // =========================================================================
    Item {
        id: minimalView
        visible: weatherIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: weatherIsland.hasData
                ? Theme.accentSurface(weatherIsland.dynamicAccent, 0.14)
                : Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(220)
                    easing.type: Easing.OutCubic
                }
            }

            WeatherIcon {
                anchors.centerIn: parent
                wmoCode: weatherIsland.cur ? weatherIsland.cur.code : 0
                isDay: weatherIsland.cur ? weatherIsland.cur.isDay : true
                iconSize: 20
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 360x154 Hourly Forecast)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: weatherIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        spacing: 8

        // Top header: large current temp + condition/city + high/low
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: weatherIsland.hasData ? SettingsService.formatTemp(weatherIsland.cur.temp, false) : "--°"
                color: weatherIsland.dynamicAccent
                font.family: Theme.fontFamily
                font.pixelSize: 28
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: weatherIsland.hasData
                        ? weatherIsland.cur.conditionText
                        : (WeatherService.lastError.length > 0 ? WeatherService.lastError : "Updating...")
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: weatherIsland.cityLabel
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                WeatherIcon {
                    Layout.alignment: Qt.AlignRight
                    wmoCode: weatherIsland.cur ? weatherIsland.cur.code : 0
                    isDay: weatherIsland.cur ? weatherIsland.cur.isDay : true
                    iconSize: 22
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: weatherIsland.hasData
                        ? ("H:" + SettingsService.formatTemp(weatherIsland.cur.highTemp, false) + "  L:" + SettingsService.formatTemp(weatherIsland.cur.lowTemp, false))
                        : "H:--°  L:--°"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }

        // Whisper-thin separator
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.07)
        }

        // Horizontal Hourly Forecast Strip (wheel-scrollable across 12h)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Flickable {
                id: hourlyFlick
                anchors.fill: parent
                contentWidth: hourlyRow.implicitWidth
                contentHeight: height
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentWidth > width

                NumberAnimation {
                    id: hourlyScrollAnim
                    target: hourlyFlick
                    property: "contentX"
                    duration: Theme.scaledDuration(140)
                    easing.type: Easing.OutCubic
                }

                WheelHandler {
                    acceptedDevices: PointerDevice.AllDevices
                    onWheel: event => {
                        const maxScroll = Math.max(0, hourlyFlick.contentWidth - hourlyFlick.width);
                        if (maxScroll <= 0) {
                            return;
                        }
                        const useX = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y);
                        const delta = useX ? event.angleDelta.x : event.angleDelta.y;
                        if (delta === 0) {
                            return;
                        }
                        const targetX = Math.max(0, Math.min(maxScroll, hourlyFlick.contentX - delta * 0.7));
                        hourlyScrollAnim.stop();
                        hourlyScrollAnim.to = targetX;
                        hourlyScrollAnim.start();
                        event.accepted = true;
                    }
                }

                Row {
                    id: hourlyRow
                    height: hourlyFlick.height
                    spacing: 4

                    Repeater {
                        model: WeatherService.hourly

                        delegate: Rectangle {
                            id: hourCol

                            required property var modelData
                            readonly property bool isNowCol: modelData.isNow === true
                            readonly property int precip: Number(modelData.precipPct) || 0

                            width: 52
                            height: hourlyRow.height
                            radius: 10
                            color: isNowCol ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                            antialiasing: true

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.topMargin: 4
                                anchors.bottomMargin: 4
                                spacing: 2

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: SettingsService.formatHourLabel(hourCol.modelData.hourLabel)
                                    color: hourCol.isNowCol ? "#F5F5F7" : "#8E8E93"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: hourCol.isNowCol ? Font.DemiBold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }

                                WeatherIcon {
                                    Layout.alignment: Qt.AlignHCenter
                                    wmoCode: hourCol.modelData.code
                                    isDay: hourCol.modelData.isDay
                                    iconSize: 18
                                }

                                // Fixed-height micro-slot keeps all hourly temps optically aligned
                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 11

                                    Text {
                                        anchors.centerIn: parent
                                        visible: hourCol.precip > 10
                                        text: hourCol.precip + "%"
                                        color: "#64D2FF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        font.features: ({ "tnum": 1 })
                                        textFormat: Text.PlainText
                                    }
                                }

                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: SettingsService.formatTemp(hourCol.modelData.temp, false)
                                    color: hourCol.isNowCol ? weatherIsland.dynamicAccent : "#F5F5F7"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                    }
                }
            }

            // Quiet loading state before first payload
            Text {
                anchors.centerIn: parent
                visible: WeatherService.hourly.length === 0
                text: WeatherService.lastError.length > 0 ? WeatherService.lastError : "Fetching hourly forecast..."
                color: "#8E8E93"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                textFormat: Text.PlainText
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (368x316 — Full Mon-Sun Weekly Forecast)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: weatherIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 4
        anchors.bottomMargin: 6
        spacing: 8

        // Compact current summary header
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            WeatherIcon {
                wmoCode: weatherIsland.cur ? weatherIsland.cur.code : 0
                isDay: weatherIsland.cur ? weatherIsland.cur.isDay : true
                iconSize: 28
            }

            Text {
                text: weatherIsland.hasData ? SettingsService.formatTemp(weatherIsland.cur.temp, false) : "--°"
                color: weatherIsland.dynamicAccent
                font.family: Theme.fontFamily
                font.pixelSize: 26
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: weatherIsland.hasData
                        ? weatherIsland.cur.conditionText
                        : (WeatherService.lastError.length > 0 ? WeatherService.lastError : "Updating...")
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: weatherIsland.cityLabel
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            // Feels-like, humidity, wind micro-stats
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: weatherIsland.hasData
                        ? ("Feels " + SettingsService.formatTemp(weatherIsland.cur.feelsLike, false))
                        : "Feels --°"
                    color: "#AEAEB2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: weatherIsland.hasData
                        ? (weatherIsland.cur.humidity + "% · " + SettingsService.formatWind(weatherIsland.cur.windKmh))
                        : ("--% · -- " + SettingsService.windUnit)
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }

        // Whisper-thin header divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Full Current-Week Daily Forecast (Mon .. Sun, 7 rows, never skipping passed days)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Repeater {
                model: WeatherService.weekly

                delegate: Item {
                    id: dayRowWrap

                    required property var modelData
                    required property int index

                    readonly property bool isPastDay: modelData.isPast === true
                    readonly property bool isTodayDay: modelData.isToday === true
                    readonly property int precip: Number(modelData.precipPct) || 0
                    readonly property real lowFrac: weatherIsland.tempFraction(modelData.low)
                    readonly property real highFrac: weatherIsland.tempFraction(modelData.high)
                    readonly property real curFrac: weatherIsland.tempFraction(weatherIsland.cur ? weatherIsland.cur.temp : modelData.high)

                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Soft translucent pill highlight for Today
                    Rectangle {
                        visible: dayRowWrap.isTodayDay
                        anchors.fill: parent
                        anchors.topMargin: 1
                        anchors.bottomMargin: 2
                        anchors.leftMargin: -4
                        anchors.rightMargin: -4
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.06)
                        antialiasing: true
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        spacing: 8
                        opacity: dayRowWrap.isPastDay ? 0.52 : 1.0

                        // 1. Day name (Mon..Sun / Today)
                        Text {
                            Layout.preferredWidth: 42
                            text: dayRowWrap.modelData.dayLabel
                            color: dayRowWrap.isTodayDay ? "#FFFFFF" : "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: dayRowWrap.isTodayDay ? Font.DemiBold : Font.Medium
                            textFormat: Text.PlainText
                        }

                        // 2. Colored WeatherIcon + subtle precip %
                        Item {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 22

                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                spacing: 4

                                WeatherIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    wmoCode: dayRowWrap.modelData.code
                                    isDay: true
                                    iconSize: 18
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: dayRowWrap.precip > 10
                                    text: dayRowWrap.precip + "%"
                                    color: "#64D2FF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }
                        }

                        // 3. Low temp (muted tabular)
                        Text {
                            Layout.preferredWidth: 32
                            horizontalAlignment: Text.AlignRight
                            text: SettingsService.formatTemp(dayRowWrap.modelData.low, false)
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        // 4. iOS Gradient Temperature Range Bar
                        Item {
                            id: rangeTrackWrap
                            Layout.fillWidth: true
                            Layout.preferredHeight: 12

                            // Dark capsule background track
                            Rectangle {
                                id: rangeTrack
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 5
                                radius: 2.5
                                color: Qt.rgba(1, 1, 1, 0.10)
                                antialiasing: true

                                // Proportional gradient temperature bar
                                Rectangle {
                                    readonly property real startPx: Math.round(rangeTrack.width * dayRowWrap.lowFrac)
                                    readonly property real endPx: Math.round(rangeTrack.width * dayRowWrap.highFrac)
                                    readonly property real barW: Math.max(6, endPx - startPx)

                                    x: Math.min(Math.max(0, startPx), Math.max(0, rangeTrack.width - barW))
                                    width: Math.min(rangeTrack.width, barW)
                                    height: rangeTrack.height
                                    radius: 2.5
                                    antialiasing: true

                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop {
                                            position: 0.0
                                            color: dayRowWrap.modelData.lowColor || "#5AC8FA"
                                        }
                                        GradientStop {
                                            position: 1.0
                                            color: dayRowWrap.modelData.highColor || "#FF9F0A"
                                        }
                                    }
                                }
                            }

                            // Glowing white live-temperature dot on Today's bar
                            Rectangle {
                                visible: dayRowWrap.isTodayDay && weatherIsland.hasData
                                width: 8
                                height: 8
                                radius: 4
                                anchors.verticalCenter: rangeTrack.verticalCenter
                                x: Math.max(
                                    0,
                                    Math.min(
                                        rangeTrack.width - width,
                                        Math.round(rangeTrack.width * dayRowWrap.curFrac - width * 0.5)
                                    )
                                )
                                color: "#FFFFFF"
                                border.width: 1.4
                                border.color: "#000000"
                                antialiasing: true
                            }
                        }

                        // 5. High temp (crisp #F5F5F7 tabular)
                        Text {
                            Layout.preferredWidth: 32
                            horizontalAlignment: Text.AlignRight
                            text: SettingsService.formatTemp(dayRowWrap.modelData.high, false)
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: dayRowWrap.isTodayDay ? Font.DemiBold : Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    // Whisper-thin hairline separator between rows
                    Rectangle {
                        visible: dayRowWrap.index < WeatherService.weekly.length - 1
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.06)
                    }
                }
            }

            // Fallback placeholder while initial fetch is in flight
            Item {
                visible: WeatherService.weekly.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors.centerIn: parent
                    text: WeatherService.lastError.length > 0 ? WeatherService.lastError : "Loading weekly forecast..."
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
