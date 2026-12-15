import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: cryptoIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property var asset: CryptoService.selectedAsset
    readonly property bool hasData: CryptoService.hasData && asset !== null
    readonly property bool isPositive: CryptoService.selectedPositive
    readonly property bool is24hPositive: CryptoService.selected24hPositive
    readonly property color minimalAccent: hasData
        ? (is24hPositive ? Theme.positive : Theme.critical)
        : Theme.cryptoOrange
    readonly property color chartAccent: isPositive ? Theme.positive : Theme.critical
    readonly property color dynamicAccent: Theme.cryptoOrange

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
        if (stage === "expanded") return 404;
        if (stage === "extended") return 176;
        return Theme.islandMinimalSize;
    }

    function _syncMeasuredMinimalWidth() {
        if (!detached && stage === "minimal") {
            CryptoService.setMeasuredMinimalWidth(dockedMinimalWidth);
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
                if (!cryptoIsland.detached && !cryptoIsland.inputFocused) {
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
            if (cryptoIsland.stage === "expanded" && cryptoIsland.addingMode) {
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
        if (CryptoService.addSymbol(sym)) {
            addTickerInput.text = "";
            closeAddBar();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (Seamless Dynamic Pill — Zero Circle-vs-Pill Glitch)
    // =========================================================================
    Item {
        id: minimalView
        visible: cryptoIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            id: minimalCapsule
            anchors.fill: parent
            radius: height / 2
            color: cryptoIsland.hasData
                ? Theme.accentSurface(cryptoIsland.minimalAccent, 0.14)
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

                CryptoCoinGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    iconColor: cryptoIsland.minimalAccent
                }

                Text {
                    id: compactReadoutText
                    anchors.verticalCenter: parent.verticalCenter
                    text: CryptoService.minimalBadgeText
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
    // STAGE 2: EXTENDED (Hover — 348x176 Apple Stocks Compact Watchlist)
    // =========================================================================
    Item {
        id: extendedView
        visible: cryptoIsland.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.topMargin: 10
            anchors.bottomMargin: 10
            spacing: 6

            // Header: "Crypto" + compact USD/EUR pill + "24H" updated cue
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                spacing: 8

                Text {
                    text: "Crypto"
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Rectangle {
                    Layout.preferredWidth: extCurLabel.implicitWidth + 12
                    Layout.preferredHeight: 18
                    radius: 9
                    antialiasing: true
                    color: extCurArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (extCurArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))

                    Text {
                        id: extCurLabel
                        anchors.centerIn: parent
                        text: CryptoService.currency
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: extCurArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: CryptoService.toggleCurrency()
                    }
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: CryptoService.formatUpdatedCue()
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            // Watchlist rows (up to 4 compact rows)
            ColumnLayout {
                visible: CryptoService.hasData
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Repeater {
                    model: CryptoService.assets.slice(0, 4)

                    delegate: Item {
                        id: extRow
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: modelData.symbol === CryptoService.selectedSymbol
                        readonly property real pct24: modelData.change24hPct !== undefined
                            ? Number(modelData.change24hPct)
                            : Number(modelData.changePct)
                        readonly property bool rowPos: pct24 >= 0

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32

                        // Subtle divider above rows 1..3
                        Rectangle {
                            visible: extRow.index > 0
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.06)
                        }

                        // Quiet hover / selected surface tint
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

                            // Left: Bold ticker + muted name
                            ColumnLayout {
                                Layout.preferredWidth: 88
                                spacing: 0

                                Text {
                                    text: extRow.modelData.symbol || ""
                                    color: extRow.isSelected ? "#FFFFFF" : "#F5F5F7"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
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

                            // Center: Compact 64x24 sparkline
                            MarketChart {
                                Layout.preferredWidth: 64
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                series: extRow.modelData.series || []
                                positive: extRow.rowPos
                                sparklineOnly: true
                                currencySymbol: CryptoService.currencySymbol
                            }

                            Item { Layout.fillWidth: true }

                            // Right: Tabular live price + semantic Apple % pill
                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: CryptoService.formatPrice(extRow.modelData.price)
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
                                    text: CryptoService.formatChangePct(extRow.pct24, 2)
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
                            onClicked: CryptoService.selectSymbol(extRow.modelData.symbol)
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }

            // Loading / Empty fallback
            Item {
                visible: !CryptoService.hasData
                Layout.fillWidth: true
                Layout.fillHeight: true

                Text {
                    anchors.centerIn: parent
                    text: CryptoService.loading
                        ? "Fetching live markets..."
                        : (CryptoService.errorMessage.length > 0 ? CryptoService.errorMessage : "No crypto data")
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
    // STAGE 3: EXPANDED / DETACHED (420x404 — Interactive Analytics & Watchlist)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: cryptoIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        spacing: 10

        // ---------------------------------------------------------------------
        // TOP BAR: Scrollable Coin Switcher + (+) + USD/EUR + Refresh + Remove
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6

            Flickable {
                id: coinSwitcherFlick
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                contentWidth: coinSwitcherRow.implicitWidth
                contentHeight: 26
                clip: true
                interactive: contentWidth > width
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: coinSwitcherRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    Repeater {
                        model: CryptoService.watchlist

                        delegate: Rectangle {
                            id: coinPill
                            required property string modelData
                            readonly property bool selected: modelData === CryptoService.selectedSymbol

                            width: coinPillText.implicitWidth + 16
                            height: 26
                            radius: 13
                            antialiasing: true
                            color: {
                                if (selected) return Qt.rgba(1, 1, 1, 0.18);
                                return coinPillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06);
                            }

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                            }

                            Text {
                                id: coinPillText
                                anchors.centerIn: parent
                                text: coinPill.modelData
                                color: coinPill.selected ? "#FFFFFF" : "#AEAEB2"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: coinPill.selected ? Font.DemiBold : Font.Medium
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }

                            MouseArea {
                                id: coinPillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: CryptoService.selectSymbol(coinPill.modelData)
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
                    if (cryptoIsland.addingMode) return Theme.accentSurface(Theme.cryptoOrange, 0.28);
                    if (addToggleArea.pressed) return Qt.rgba(1, 1, 1, 0.22);
                    return addToggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10);
                }
                scale: addToggleArea.pressed ? 0.93 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic } }

                Text {
                    anchors.centerIn: parent
                    text: cryptoIsland.addingMode ? "×" : "+"
                    color: cryptoIsland.addingMode ? Theme.cryptoOrange : "#F5F5F7"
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
                        if (cryptoIsland.addingMode) {
                            cryptoIsland.closeAddBar();
                        } else {
                            cryptoIsland.openAddBar();
                        }
                    }
                }
            }

            // USD / EUR Currency Toggle
            Rectangle {
                Layout.preferredWidth: curToggleText.implicitWidth + 14
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: curToggleArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.22)
                    : (curToggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                scale: curToggleArea.pressed ? 0.94 : 1.0

                Behavior on color { ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic } }

                Text {
                    id: curToggleText
                    anchors.centerIn: parent
                    text: CryptoService.currency
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: curToggleArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: CryptoService.toggleCurrency()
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
                    color: CryptoService.loading ? Theme.cryptoOrange : "#F5F5F7"

                    RotationAnimation on rotation {
                        running: CryptoService.loading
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
                    onClicked: CryptoService.refresh()
                }
            }

            // Remove Active Coin Button (strictly when watchlist.length > 1)
            Rectangle {
                visible: CryptoService.watchlist.length > 1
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
                    onClicked: CryptoService.removeSymbol(CryptoService.selectedSymbol)
                }
            }
        }

        // ---------------------------------------------------------------------
        // INLINE WAYLAND-SAFE ADD-TICKER BAR (Toggled via +)
        // ---------------------------------------------------------------------
        Rectangle {
            visible: cryptoIsland.addingMode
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
                        text: "Ticker (e.g. DOGE, SUI, LINK)..."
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
                        selectionColor: Theme.accentSurface(Theme.cryptoOrange, 0.45)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        clip: true
                        maximumLength: 12

                        Keys.onReturnPressed: cryptoIsland.submitAddTicker()
                        Keys.onEnterPressed: cryptoIsland.submitAddTicker()
                        Keys.onEscapePressed: cryptoIsland.closeAddBar()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: addSubmitLabel.implicitWidth + 16
                    Layout.preferredHeight: 24
                    radius: 8
                    color: addSubmitArea.pressed
                        ? Qt.darker(Theme.cryptoOrange, 1.12)
                        : (addSubmitArea.containsMouse ? Qt.lighter(Theme.cryptoOrange, 1.06) : Theme.cryptoOrange)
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
                        onClicked: cryptoIsland.submitAddTicker()
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // HERO PRICE HEADER (Dynamically tracks MarketChart scrubPrice & time)
        // ---------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: cryptoIsland.asset ? cryptoIsland.asset.symbol : CryptoService.selectedSymbol
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: cryptoIsland.asset ? cryptoIsland.asset.name : ""
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    visible: CryptoService.errorMessage.length > 0
                    text: CryptoService.errorMessage
                    color: Theme.critical
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: {
                        if (heroChart.scrubbing && heroChart.scrubPrice > 0) {
                            return CryptoService.formatPrice(heroChart.scrubPrice);
                        }
                        return cryptoIsland.asset
                            ? CryptoService.formatPrice(cryptoIsland.asset.price)
                            : (CryptoService.currencySymbol + "--");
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
                            return CryptoService.formatScrubTime(heroChart.scrubTimeMs);
                        }
                        if (!cryptoIsland.asset) {
                            return CryptoService.loading ? "Syncing..." : "--";
                        }
                        return CryptoService.formatChangeAbs(cryptoIsland.asset.changeAbs)
                            + " (" + CryptoService.formatChangePct(cryptoIsland.asset.changePct, 2) + ")";
                    }
                    color: heroChart.scrubbing
                        ? "#AEAEB2"
                        : (cryptoIsland.asset ? cryptoIsland.chartAccent : "#8E8E93")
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
                    model: CryptoService.validTimeframes

                    delegate: Rectangle {
                        id: tfPill
                        required property string modelData
                        readonly property bool active: CryptoService.timeframe === modelData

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
                            onClicked: CryptoService.setTimeframe(tfPill.modelData)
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
            Layout.preferredHeight: cryptoIsland.addingMode ? 122 : 152
            Layout.fillHeight: true
            series: cryptoIsland.asset ? (cryptoIsland.asset.series || []) : []
            referencePrice: cryptoIsland.asset ? Number(cryptoIsland.asset.referencePrice || 0) : 0
            positive: cryptoIsland.isPositive
            sparklineOnly: false
            currencySymbol: CryptoService.currencySymbol
        }

        // Whisper-thin hairline divider
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // ---------------------------------------------------------------------
        // 4-COLUMN STATS ROW (Zero Inner Boxes)
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            spacing: 8

            StatCell {
                label: "24H HIGH"
                value: cryptoIsland.asset ? CryptoService.formatStatPrice(cryptoIsland.asset.high24h) : "--"
            }

            StatCell {
                label: "24H LOW"
                value: cryptoIsland.asset ? CryptoService.formatStatPrice(cryptoIsland.asset.low24h) : "--"
            }

            StatCell {
                label: "24H VOL"
                value: cryptoIsland.asset ? CryptoService.formatCompactVolume(cryptoIsland.asset.volume24h) : "--"
            }

            StatCell {
                label: "CHANGE"
                value: cryptoIsland.asset
                    ? CryptoService.formatChangePct(
                        cryptoIsland.asset.change24hPct !== undefined
                            ? cryptoIsland.asset.change24hPct
                            : cryptoIsland.asset.changePct,
                        2
                    )
                    : "--"
                valueColor: cryptoIsland.asset
                    ? (cryptoIsland.is24hPositive ? Theme.positive : Theme.critical)
                    : "#F5F5F7"
            }
        }
    }

    // =========================================================================
    // INLINE COMPONENTS (SF-Style Vector Coin Glyph & Clean Stat Cell)
    // =========================================================================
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

    component CryptoCoinGlyph: Item {
        id: glyphRoot
        property real iconSize: 16
        property color iconColor: Theme.cryptoOrange

        width: iconSize
        height: iconSize

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Outer crisp coin circle
            ShapePath {
                fillColor: "transparent"
                strokeColor: glyphRoot.iconColor
                strokeWidth: 1.75
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: glyphRoot.width * 0.5
                    centerY: glyphRoot.height * 0.5
                    radiusX: glyphRoot.width * 0.41
                    radiusY: glyphRoot.height * 0.41
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            // Inner geometric diamond / crypto crystal silhouette
            ShapePath {
                fillColor: glyphRoot.iconColor
                strokeColor: "transparent"

                startX: glyphRoot.width * 0.50
                startY: glyphRoot.height * 0.24
                PathLine { x: glyphRoot.width * 0.70; y: glyphRoot.height * 0.50 }
                PathLine { x: glyphRoot.width * 0.50; y: glyphRoot.height * 0.76 }
                PathLine { x: glyphRoot.width * 0.30; y: glyphRoot.height * 0.50 }
                PathLine { x: glyphRoot.width * 0.50; y: glyphRoot.height * 0.24 }
            }
        }
    }
}
