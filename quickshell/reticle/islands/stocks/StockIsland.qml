import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: stockIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property var asset: StockService.selectedAsset
    readonly property bool hasData: StockService.hasData && asset !== null
    readonly property bool isPositive: StockService.selectedPositive
    readonly property bool isDayPositive: StockService.selectedDayPositive
    readonly property color minimalAccent: hasData
        ? (isDayPositive ? Theme.positive : Theme.critical)
        : Theme.stocksGreen
    readonly property color chartAccent: isPositive ? Theme.positive : Theme.critical
    readonly property color dynamicAccent: minimalAccent

    readonly property string assetCurCode: asset ? (asset.currency || "USD") : "USD"
    readonly property string assetCurSym: StockService.currencySymbolFor(assetCurCode)

    readonly property bool dragging: stage === "expanded" && heroChart.dragging

    property bool addingMode: false
    readonly property bool inputFocused: stage === "expanded" && addingMode && addTickerInput.activeFocus

    // Exact measured dynamic minimal pill width (zero sub-pixel jitter, zero trailing gap)
    // Pattern: ceil(leftPad 8 + glyph 16 + gap 5 + readoutText + rightPad 10)
    readonly property int dockedMinimalWidth: Math.max(
        Theme.islandMinimalSize,
        Math.ceil(8 + 16 + 5 + compactReadoutText.implicitWidth + 10)
    )

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 420;
        if (stage === "extended") return 348;
        return dockedMinimalWidth;
    }

    implicitHeight: {
        if (stage === "expanded") return 412;
        if (stage === "extended") return 186;
        return Theme.islandMinimalSize;
    }

    function _syncMeasuredMinimalWidth() {
        if (!detached && stage === "minimal") {
            StockService.setMeasuredMinimalWidth(dockedMinimalWidth);
        }
    }

    onDockedMinimalWidthChanged: _syncMeasuredMinimalWidth()
    Component.onCompleted: _syncMeasuredMinimalWidth()

    // Wayland LayerShell keyboard focus lifecycle (strictly while typing in Add Ticker bar)
    onInputFocusedChanged: {
        if (detached) {
            return;
        }
        if (inputFocused) {
            ShellState.islandNeedsKeyboard = true;
        } else {
            Qt.callLater(() => {
                if (!stockIsland.detached && !stockIsland.inputFocused) {
                    ShellState.islandNeedsKeyboard = false;
                }
            });
        }
    }

    onStageChanged: {
        if (stage === "minimal") {
            _syncMeasuredMinimalWidth();
        }
        if (stage !== "expanded") {
            closeAddBar();
        }
    }

    Component.onDestruction: {
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function openAddBar() {
        addingMode = true;
        addTickerInput.text = "";
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        Qt.callLater(() => {
            if (stockIsland.stage === "expanded" && stockIsland.addingMode) {
                addTickerInput.forceActiveFocus();
            }
        });
    }

    function closeAddBar() {
        addTickerInput.focus = false;
        addingMode = false;
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function submitAddTicker() {
        const sym = addTickerInput.text.trim();
        if (sym.length === 0) {
            closeAddBar();
            return;
        }
        if (StockService.addSymbol(sym)) {
            addTickerInput.text = "";
            closeAddBar();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (Seamless Dynamic Pill — Zero Circle-vs-Pill Glitch)
    // =========================================================================
    Item {
        id: minimalView
        visible: stockIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            id: minimalCapsule
            anchors.fill: parent
            radius: height / 2
            color: stockIsland.hasData
                ? Theme.accentSurface(stockIsland.minimalAccent, 0.14)
                : Qt.rgba(1, 1, 1, 0.06)
            clip: true
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                StockTrendGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    rising: stockIsland.hasData ? stockIsland.isDayPositive : true
                    iconColor: stockIsland.minimalAccent
                }

                Text {
                    id: compactReadoutText
                    anchors.verticalCenter: parent.verticalCenter
                    text: StockService.minimalBadgeText
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 348x186 Apple Stocks Watchlist Card)
    // =========================================================================
    Item {
        id: extendedView
        visible: stockIsland.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 6

            // Header: "Stocks" + Live Market State Badge (OPEN / PRE / AFTER / CLOSED)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                spacing: 8

                Text {
                    text: "Stocks"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                MarketStateBadge {
                    marketState: StockService.activeMarketState
                }
            }

            // Watchlist rows (up to 4 clean rows)
            ColumnLayout {
                visible: StockService.hasData
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Repeater {
                    model: StockService.assets.slice(0, 4)

                    delegate: Item {
                        id: extRow
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: modelData.symbol === StockService.selectedSymbol
                            || modelData.requestedSymbol === StockService.selectedSymbol
                        readonly property real dayPct: modelData.dayChangePct !== undefined
                            ? Number(modelData.dayChangePct)
                            : Number(modelData.changePct)
                        readonly property bool rowPos: dayPct >= 0

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34

                        // Whisper-thin divider between rows
                        Rectangle {
                            visible: extRow.index > 0
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.06)
                        }

                        // Subtle row hover / selection tint
                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: extRow.index > 0 ? 1 : 0
                            radius: 7
                            color: extRowArea.containsMouse
                                ? Qt.rgba(1, 1, 1, 0.09)
                                : (extRow.isSelected ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 4
                            spacing: 8

                            // Left: Bold ticker + elided company name
                            ColumnLayout {
                                Layout.preferredWidth: 92
                                spacing: 0

                                Text {
                                    text: extRow.modelData.symbol || ""
                                    color: extRow.isSelected ? "#FFFFFF" : "#F5F5F7"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: extRow.modelData.name || ""
                                    color: "#8E8E93"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.Normal
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }

                            // Center: 64x24 Sparkline
                            MarketChart {
                                Layout.preferredWidth: 64
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                series: extRow.modelData.series || []
                                positive: extRow.rowPos
                                sparklineOnly: true
                                currencySymbol: StockService.currencySymbolFor(extRow.modelData.currency)
                            }

                            Item { Layout.fillWidth: true }

                            // Right: Native currency tabular price + semantic % pill
                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: StockService.formatPrice(extRow.modelData.price, extRow.modelData.currency)
                                color: "#F5F5F7"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                Layout.preferredWidth: 54
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignVCenter
                                radius: 6
                                color: extRow.rowPos ? Theme.positive : Theme.critical
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: StockService.formatChangePct(extRow.dayPct, 2)
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }
                        }

                        MouseArea {
                            id: extRowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: StockService.selectSymbol(extRow.modelData.requestedSymbol || extRow.modelData.symbol)
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // Loading / Empty state
            Item {
                visible: !StockService.hasData
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors.centerIn: parent
                    text: StockService.loading
                        ? "Fetching market quotes..."
                        : (StockService.errorMessage.length > 0 ? StockService.errorMessage : "No stock data")
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (420x412 — Interactive Analytics & Watchlist)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: stockIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        spacing: 10

        // ---------------------------------------------------------------------
        // TOP BAR: Scrollable Ticker Switcher + (+) + Refresh + Remove
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6

            Flickable {
                id: tickerSwitcherFlick
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                contentWidth: tickerSwitcherRow.implicitWidth
                contentHeight: 26
                clip: true
                interactive: contentWidth > width
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: tickerSwitcherRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    Repeater {
                        model: StockService.watchlist

                        delegate: Rectangle {
                            id: tickerPill
                            required property string modelData
                            readonly property bool selected: modelData === StockService.selectedSymbol

                            width: tickerPillText.implicitWidth + 16
                            height: 26
                            radius: 13
                            antialiasing: true
                            color: {
                                if (selected) return Qt.rgba(1, 1, 1, 0.18);
                                return tickerPillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06);
                            }

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: tickerPillText
                                anchors.centerIn: parent
                                text: tickerPill.modelData
                                color: tickerPill.selected ? "#FFFFFF" : "#AEAEB2"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: tickerPill.selected ? Font.DemiBold : Font.Medium
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: tickerPillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: StockService.selectSymbol(tickerPill.modelData)
                            }
                        }
                    }
                }
            }

            // Inline (+) Add-Ticker Toggle
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: {
                    if (stockIsland.addingMode) return Theme.accentSurface(Theme.stocksGreen, 0.28);
                    if (addToggleArea.pressed) return Qt.rgba(1, 1, 1, 0.22);
                    return addToggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10);
                }
                scale: addToggleArea.pressed ? 0.93 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: stockIsland.addingMode ? "×" : "+"
                    color: stockIsland.addingMode ? Theme.stocksGreen : "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: addToggleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (stockIsland.addingMode) {
                            stockIsland.closeAddBar();
                        } else {
                            stockIsland.openAddBar();
                        }
                    }
                }
            }

            // Manual Refresh Button
            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: refreshArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.22)
                    : (refreshArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                scale: refreshArea.pressed ? 0.93 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic } }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf021"
                    size: 10
                    color: StockService.loading ? Theme.stocksGreen : "#F5F5F7"

                    RotationAnimation on rotation {
                        running: StockService.loading
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                    }
                }

                MouseArea {
                    id: refreshArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: StockService.refresh()
                }
            }

            // Remove Active Ticker Button (when watchlist.length > 1)
            Rectangle {
                visible: StockService.watchlist.length > 1
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: {
                    if (removeArea.pressed) return Theme.accentSurface(Theme.critical, 0.34);
                    return removeArea.containsMouse
                        ? Theme.accentSurface(Theme.critical, 0.22)
                        : Qt.rgba(1, 1, 1, 0.10);
                }
                scale: removeArea.pressed ? 0.93 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic } }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf1f8"
                    size: 10
                    color: (removeArea.containsMouse || removeArea.pressed) ? Theme.critical : "#AEAEB2"
                }

                MouseArea {
                    id: removeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: StockService.removeSymbol(StockService.selectedSymbol)
                }
            }
        }

        // ---------------------------------------------------------------------
        // INLINE WAYLAND-SAFE ADD-TICKER BAR (Supports US, ETF, EU/Greek)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: stockIsland.addingMode
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 10
            color: Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 4
                spacing: 6

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: addTickerInput.text.length === 0
                        text: "Ticker (e.g. AMD, VWCE.DE, OPAP.AT)..."
                        color: "#636366"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        textFormat: Text.PlainText
                    }

                    TextInput {
                        id: addTickerInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(Theme.stocksGreen, 0.45)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        clip: true
                        maximumLength: 16

                        Keys.onReturnPressed: stockIsland.submitAddTicker()
                        Keys.onEnterPressed: stockIsland.submitAddTicker()
                        Keys.onEscapePressed: stockIsland.closeAddBar()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: addSubmitLabel.implicitWidth + 16
                    Layout.preferredHeight: 24
                    radius: 8
                    color: addSubmitArea.pressed
                        ? Qt.darker(Theme.stocksGreen, 1.12)
                        : (addSubmitArea.containsMouse ? Qt.lighter(Theme.stocksGreen, 1.06) : Theme.stocksGreen)
                    antialiasing: true

                    Text {
                        id: addSubmitLabel
                        anchors.centerIn: parent
                        text: "Add"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: addSubmitArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stockIsland.submitAddTicker()
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // HERO PRICE HEADER (Ticker + Name + Session Badge + Live/Scrub Price)
        // ---------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: stockIsland.asset ? stockIsland.asset.symbol : StockService.selectedSymbol
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: stockIsland.asset ? stockIsland.asset.name : ""
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                MarketStateBadge {
                    marketState: stockIsland.asset ? stockIsland.asset.marketState : StockService.activeMarketState
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: {
                        if (heroChart.scrubbing && heroChart.scrubPrice > 0) {
                            return StockService.formatPrice(heroChart.scrubPrice, stockIsland.assetCurCode);
                        }
                        return stockIsland.asset
                            ? StockService.formatPrice(stockIsland.asset.price, stockIsland.assetCurCode)
                            : (stockIsland.assetCurSym + "--");
                    }
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 4
                    text: {
                        if (heroChart.scrubbing && heroChart.scrubTimeMs > 0) {
                            return StockService.formatScrubTime(heroChart.scrubTimeMs);
                        }
                        if (!stockIsland.asset) {
                            return StockService.loading ? "Syncing..." : "--";
                        }
                        return StockService.formatChangeAbs(stockIsland.asset.changeAbs, stockIsland.assetCurCode)
                            + " (" + StockService.formatChangePct(stockIsland.asset.changePct, 2) + ")";
                    }
                    color: heroChart.scrubbing
                        ? "#AEAEB2"
                        : (stockIsland.asset ? stockIsland.chartAccent : "#8E8E93")
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }
            }
        }

        // ---------------------------------------------------------------------
        // TIMEFRAME SEGMENTED PILLS: 1D · 1W · 1M · 3M · 1Y
        // ---------------------------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 10
            color: Qt.rgba(1, 1, 1, 0.06)
            antialiasing: true

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3

                Repeater {
                    model: StockService.validTimeframes

                    delegate: Rectangle {
                        id: tfPill
                        required property string modelData
                        readonly property bool active: StockService.timeframe === modelData

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        antialiasing: true
                        color: active
                            ? Qt.rgba(1, 1, 1, 0.18)
                            : (tfArea.containsMouse ? Qt.rgba(1, 1, 1, 0.09) : "transparent")

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: tfPill.modelData
                            color: tfPill.active ? "#FFFFFF" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: tfPill.active ? Font.DemiBold : Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: tfArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: StockService.setTimeframe(tfPill.modelData)
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // INTERACTIVE SCRUBBING AREA CHART (height: 152, adapts cleanly for Add bar)
        // ---------------------------------------------------------------------
        MarketChart {
            id: heroChart
            Layout.fillWidth: true
            Layout.preferredHeight: stockIsland.addingMode ? 122 : 152
            Layout.fillHeight: true
            series: stockIsland.asset ? (stockIsland.asset.series || []) : []
            referencePrice: stockIsland.asset ? Number(stockIsland.asset.referencePrice || 0) : 0
            positive: stockIsland.isPositive
            sparklineOnly: false
            currencySymbol: stockIsland.assetCurSym
        }

        // Whisper-thin hairline divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // ---------------------------------------------------------------------
        // 4-COLUMN STATS ROW: OPEN | HIGH | LOW | 52W HIGH (Zero Inner Boxes)
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            spacing: 8

            StatCell {
                label: "OPEN"
                value: stockIsland.asset
                    ? StockService.formatStatPrice(stockIsland.asset.open, stockIsland.assetCurCode)
                    : "--"
            }

            StatCell {
                label: "HIGH"
                value: stockIsland.asset
                    ? StockService.formatStatPrice(stockIsland.asset.dayHigh, stockIsland.assetCurCode)
                    : "--"
            }

            StatCell {
                label: "LOW"
                value: stockIsland.asset
                    ? StockService.formatStatPrice(stockIsland.asset.dayLow, stockIsland.assetCurCode)
                    : "--"
            }

            StatCell {
                label: (stockIsland.asset && Number(stockIsland.asset.fiftyTwoWeekHigh) > 0) ? "52W HIGH" : "VOL"
                value: {
                    if (!stockIsland.asset) return "--";
                    if (Number(stockIsland.asset.fiftyTwoWeekHigh) > 0) {
                        return StockService.formatStatPrice(stockIsland.asset.fiftyTwoWeekHigh, stockIsland.assetCurCode);
                    }
                    return StockService.formatCompactVolume(stockIsland.asset.volume);
                }
            }
        }
    }

    // =========================================================================
    // INLINE COMPONENTS (Session Badge, Stat Cell, Rising/Falling Trend Glyph)
    // =========================================================================
    component MarketStateBadge: Rectangle {
        id: badge
        property string marketState: "CLOSED"
        readonly property color stateCol: StockService.marketStateColor(marketState)
        readonly property string stateText: StockService.marketStateLabel(marketState)

        Layout.preferredWidth: badgeRow.implicitWidth + 12
        Layout.preferredHeight: 18
        radius: 9
        color: Theme.accentSurface(stateCol, marketState === "CLOSED" ? 0.14 : 0.18)
        antialiasing: true

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 4

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: 5
                radius: 2.5
                color: badge.stateCol
                antialiasing: true
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: badge.stateText
                color: badge.stateCol
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }
        }
    }

    component StatCell: ColumnLayout {
        property string label: ""
        property string value: "--"
        property color valueColor: "#F5F5F7"

        Layout.fillWidth: true
        spacing: 2

        Text {
            text: parent.label
            color: "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 9
            font.weight: Font.Medium
            textFormat: Text.PlainText
        }

        Text {
            Layout.fillWidth: true
            text: parent.value
            color: parent.valueColor
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }
    }

    component StockTrendGlyph: Item {
        id: trendRoot
        property real iconSize: 16
        property bool rising: true
        property color iconColor: Theme.stocksGreen

        width: iconSize
        height: iconSize

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Crisp rising or falling Apple-Stocks sparkline polyline
            ShapePath {
                fillColor: "transparent"
                strokeColor: trendRoot.iconColor
                strokeWidth: 2.0
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: trendRoot.width * 0.12
                startY: trendRoot.rising ? trendRoot.height * 0.72 : trendRoot.height * 0.28
                PathLine {
                    x: trendRoot.width * 0.38
                    y: trendRoot.rising ? trendRoot.height * 0.48 : trendRoot.height * 0.52
                }
                PathLine {
                    x: trendRoot.width * 0.56
                    y: trendRoot.rising ? trendRoot.height * 0.62 : trendRoot.height * 0.38
                }
                PathLine {
                    x: trendRoot.width * 0.88
                    y: trendRoot.rising ? trendRoot.height * 0.24 : trendRoot.height * 0.76
                }
            }
        }
    }
}
