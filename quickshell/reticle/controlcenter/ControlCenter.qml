import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"
import "../services"
import "../settings/components"

PanelWindow {
    id: ccWindow

    property string selectedCategory: "Home"
    property string searchQuery: ""
    property real swipeUpOffset: 0
    property real slideProgress: 0.0
    property bool probesActive: false

    readonly property int baseShadeWidth: 540
    readonly property int screenW: ccWindow.screen ? ccWindow.screen.width : 1280
    readonly property int screenH: ccWindow.screen ? ccWindow.screen.height : 800
    readonly property int maxHomeShadeWidth: Math.min(980, Math.max(baseShadeWidth, screenW - 80))
    readonly property int maxHomeBoardHeight: Math.min(540, Math.max(320, screenH - 250))
    readonly property int topClearance: 60
    readonly property int columns: 5
    readonly property int cellHeight: 92
    readonly property int maxGridHeight: 368
    readonly property int emptyStateHeight: 56
    readonly property int homeHeaderHeight: 28
    readonly property int homeHeaderSpacing: 8
    readonly property int emptyHomeHeight: 72

    readonly property int activeCount: ShellState.dockedIds.length + ShellState.detachedIds.length
    readonly property bool isSearching: searchQuery.trim().length > 0
    readonly property bool inHomeMode: selectedCategory === "Home" && !isSearching
    readonly property bool homeProbesActive: ShellState.controlCenterOpen && probesActive && inHomeMode

    property real measuredHomeH: 0

    readonly property var homeEstBounds: {
        const items = HomeProfilesService.activeItems || [];
        if (items.length === 0) {
            return { minX: 0, minY: 0, width: 0, height: 0 };
        }
        let minX = 1e9;
        let minY = 1e9;
        let maxR = 0;
        let maxB = 0;
        for (let i = 0; i < items.length; ++i) {
            const it = items[i];
            const est = HomeProfilesService.estimatedCardSize(it.islandId, it.stage, it.scale);
            const ix = Number(it.x) || 0;
            const iy = Number(it.y) || 0;
            minX = Math.min(minX, ix);
            minY = Math.min(minY, iy);
            maxR = Math.max(maxR, ix + est.w);
            maxB = Math.max(maxB, iy + est.h);
        }
        return {
            minX: minX,
            minY: minY,
            width: Math.max(0, (maxR - minX) + 16),
            height: Math.max(0, (maxB - minY) + 16)
        };
    }

    readonly property int homeItemCount: (HomeProfilesService.activeItems || []).length
    readonly property real resolvedHomeBoardH: measuredHomeH > 0 ? measuredHomeH : homeEstBounds.height

    // Single locked even-pixel shade width wide enough for the widest tab (zero horizontal resize across tab switches)
    readonly property int minCategoryStripWidth: Math.ceil(categoryRow.implicitWidth) + 32
    readonly property int rawFixedShadeWidth: {
        const floorW = Math.max(baseShadeWidth, minCategoryStripWidth);
        if (homeItemCount === 0) {
            return Math.min(maxHomeShadeWidth, floorW);
        }
        return Math.max(floorW, Math.min(maxHomeShadeWidth, Math.ceil(homeEstBounds.width) + 32));
    }
    readonly property int fixedShadeWidth: rawFixedShadeWidth + (rawFixedShadeWidth % 2)

    onHomeProbesActiveChanged: HomeProfilesService.setControlCenterBoardVisible(homeProbesActive)

    Component.onCompleted: {
        if (ShellState.controlCenterOpen) {
            _handleOpenStateChanged();
        }
    }

    Component.onDestruction: {
        probeDeferTimer.stop();
        HomeProfilesService.setControlCenterBoardVisible(false);
    }

    Connections {
        target: HomeProfilesService
        function onActiveProfileIdChanged() {
            ccWindow.measuredHomeH = 0;
        }
        function onProfilesChanged() {
            if ((HomeProfilesService.activeItems || []).length === 0) {
                ccWindow.measuredHomeH = 0;
            }
        }
    }

    readonly property var filteredIslands: {
        const q = searchQuery.trim().toLowerCase();
        const cat = selectedCategory;
        const all = IslandRegistry.islands;
        const homeList = ShellState.homeIds;
        const result = [];

        for (let i = 0; i < all.length; ++i) {
            const entry = all[i];

            if (q.length > 0) {
                if (entry.name.toLowerCase().indexOf(q) !== -1
                    || entry.id.toLowerCase().indexOf(q) !== -1
                    || entry.category.toLowerCase().indexOf(q) !== -1) {
                    result.push(entry);
                }
                continue;
            }

            if (cat === "Home") {
                if (homeList.indexOf(entry.id) === -1) {
                    continue;
                }
            } else if (cat !== "All" && entry.category !== cat) {
                continue;
            }

            result.push(entry);
        }
        return result;
    }

    readonly property int filteredCount: filteredIslands.length
    readonly property int rowCount: filteredCount > 0 ? Math.ceil(filteredCount / columns) : 0
    readonly property bool gridOverflows: (rowCount * cellHeight) > maxGridHeight
    readonly property int targetGridHeight: {
        if (inHomeMode) {
            if (homeItemCount === 0) {
                return homeHeaderHeight + homeHeaderSpacing + emptyHomeHeight;
            }
            return homeHeaderHeight + homeHeaderSpacing + Math.min(maxHomeBoardHeight, Math.max(96, Math.ceil(resolvedHomeBoardH)));
        }
        return filteredCount === 0
            ? emptyStateHeight
            : Math.min(rowCount * cellHeight, maxGridHeight);
    }

    readonly property int chromeOverhead: topClearance + 28 + 10 + 26 + 10 + 1 + 10 + 6 + 22 + 6
    readonly property int shadeHeight: chromeOverhead + targetGridHeight

    visible: ShellState.controlCenterOpen || slideAnim.running || slideProgress > 0.001
    color: "transparent"

    anchors.top: true
    margins.top: 0

    implicitWidth: fixedShadeWidth
    implicitHeight: Math.max(1, shadeHeight)

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-control-center"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: ShellState.controlCenterOpen
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    HyprlandFocusGrab {
        id: ccGrab
        windows: [ccWindow]
        active: ShellState.controlCenterOpen
        onCleared: {
            if (ShellState.controlCenterOpen) {
                ShellState.controlCenterOpen = false;
            }
        }
    }

    // Defer background refresh probes until 200ms after open (0ms main-thread stall on Super press)
    Timer {
        id: probeDeferTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (ShellState.controlCenterOpen) {
                ccWindow.probesActive = true;
            }
        }
    }

    function _handleOpenStateChanged() {
        slideAnim.stop();

        if (ShellState.controlCenterOpen) {
            probeDeferTimer.stop();
            tabFadeAnim.stop();
            gridHost.opacity = 1.0;
            ccWindow.probesActive = false;
            ccWindow.swipeUpOffset = 0;
            ccWindow.selectedCategory = "Home";
            ccWindow.searchQuery = "";
            searchInput.text = "";
            searchInput.focus = false;

            slideAnim.to = 1.0;
            slideAnim.duration = Theme.scaledDuration(140);
            slideAnim.easing.type = Easing.OutCubic;
            slideAnim.start();

            probeDeferTimer.restart();
            keyScope.forceActiveFocus();
        } else {
            probeDeferTimer.stop();
            ccWindow.probesActive = false;
            searchInput.focus = false;

            const h = Math.max(1, ccWindow.shadeHeight);
            if (ccWindow.swipeUpOffset < 0) {
                ccWindow.slideProgress = Math.max(
                    0.0,
                    Math.min(1.0, ccWindow.slideProgress + (ccWindow.swipeUpOffset / h))
                );
                ccWindow.swipeUpOffset = 0;
            }

            slideAnim.to = 0.0;
            slideAnim.duration = Math.max(
                80,
                Math.round(Theme.scaledDuration(140) * ccWindow.slideProgress)
            );
            slideAnim.easing.type = Easing.OutCubic;
            slideAnim.start();
        }
    }

    NumberAnimation {
        id: slideAnim
        target: ccWindow
        property: "slideProgress"
        onFinished: {
            if (!ShellState.controlCenterOpen) {
                ccWindow.swipeUpOffset = 0;
                ccWindow.selectedCategory = "Home";
                ccWindow.searchQuery = "";
                searchInput.text = "";
            }
        }
    }

    onSelectedCategoryChanged: {
        tileGrid.contentY = 0;
        if (ShellState.controlCenterOpen && slideProgress > 0.1) {
            tabFadeAnim.restart();
        }
    }

    NumberAnimation {
        id: tabFadeAnim
        target: gridHost
        property: "opacity"
        from: 0.0
        to: 1.0
        duration: 110
        easing.type: Easing.OutCubic
    }

    Connections {
        target: ShellState
        function onControlCenterOpenChanged() {
            ccWindow._handleOpenStateChanged();
        }
        function onControlCenterTabRequested(tab) {
            if (tab && tab.length > 0) {
                ccWindow.selectedCategory = tab;
                if (ccWindow.isSearching) {
                    searchInput.text = "";
                    keyScope.forceActiveFocus();
                }
            }
        }
    }

    // Single unified GPU-composited root card container locked to fixedShadeWidth (no horizontal resize or layout stretch)
    Item {
        id: shadeContainer

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: ccWindow.fixedShadeWidth
        height: Math.max(1, ccWindow.shadeHeight)
        opacity: ccWindow.slideProgress
        scale: 0.96 + 0.04 * ccWindow.slideProgress
        transformOrigin: Item.Top
        transform: Translate {
            y: Math.round(-10 * (1.0 - ccWindow.slideProgress) + ccWindow.swipeUpOffset)
        }

            Item {
                id: roundedBottomClip
                anchors.fill: parent
                clip: true

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.top: parent.top
                    anchors.topMargin: -Theme.radiusShade
                    radius: Theme.radiusShade
                    color: Theme.shadeBg
                    border.width: 1
                    border.color: Theme.shadeBorder
                    antialiasing: true
                }
            }

            FocusScope {
                id: keyScope
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        ShellState.controlCenterOpen = false;
                        event.accepted = true;
                        return;
                    }

                    if (!searchInput.activeFocus
                        && event.text.length > 0
                        && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                        && event.key !== Qt.Key_Return
                        && event.key !== Qt.Key_Enter
                        && event.key !== Qt.Key_Tab
                        && event.key !== Qt.Key_Backspace) {
                        searchInput.forceActiveFocus();
                        searchInput.text += event.text;
                        searchInput.cursorPosition = searchInput.text.length;
                        event.accepted = true;
                    }
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    anchors.topMargin: ccWindow.topClearance
                    anchors.bottomMargin: 6
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        spacing: 10

                        RowLayout {
                            spacing: 6

                            Text {
                                text: "RETICLE"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSm
                                font.weight: Font.Bold
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                implicitWidth: activeCountLabel.implicitWidth + 16
                                implicitHeight: 20
                                radius: 10
                                color: ccWindow.activeCount > 0
                                    ? Theme.accentSurface(Theme.telemetry, 0.18)
                                    : Qt.rgba(1, 1, 1, 0.08)
                                antialiasing: true

                                Text {
                                    id: activeCountLabel
                                    anchors.centerIn: parent
                                    text: ccWindow.activeCount + " active"
                                    color: ccWindow.activeCount > 0 ? Theme.telemetry : Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontXs
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            id: searchBox
                            implicitWidth: 210
                            implicitHeight: 28
                            radius: 14
                            color: searchInput.activeFocus ? Qt.rgba(1, 1, 1, 0.11) : Theme.tileOffBg
                            border.width: 1
                            border.color: searchInput.activeFocus
                                ? Theme.accentSurface(Theme.telemetry, 0.62)
                                : Theme.borderHairline

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Theme.animFast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                IconGlyph {
                                    glyph: "\uf002"
                                    color: searchInput.activeFocus ? Theme.telemetry : Theme.textMuted
                                    size: Theme.fontXs
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchInput.text.length === 0
                                        text: "Filter islands..."
                                        color: Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        textFormat: Text.PlainText
                                    }

                                    TextInput {
                                        id: searchInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: Theme.textPrimary
                                        selectionColor: Theme.accentSurface(Theme.telemetry, 0.35)
                                        selectedTextColor: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        clip: true

                                        onTextChanged: ccWindow.searchQuery = text

                                        Keys.onEscapePressed: {
                                            ShellState.controlCenterOpen = false;
                                        }
                                    }
                                }

                                IconGlyph {
                                    visible: searchInput.text.length > 0
                                    glyph: "\uf00d"
                                    color: clearArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                                    size: Theme.fontXs

                                    MouseArea {
                                        id: clearArea
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            searchInput.text = "";
                                            keyScope.forceActiveFocus();
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                cursorShape: Qt.IBeamCursor
                                onClicked: searchInput.forceActiveFocus()
                            }
                        }
                    }

                    Item {
                        id: categoryStrip
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26

                        Row {
                            id: categoryRow
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Repeater {
                                model: IslandRegistry.categories

                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool selected: !ccWindow.isSearching && ccWindow.selectedCategory === modelData

                                    TextMetrics {
                                        id: tabLabelMetrics
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        font.weight: Font.DemiBold
                                        text: modelData
                                    }

                                    width: Math.ceil(Math.max(tabLabelMetrics.width, tabLabelMetrics.advanceWidth)) + 16
                                    height: 26
                                    radius: 13
                                    color: selected
                                        ? Qt.rgba(1, 1, 1, 0.18)
                                        : (tabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06))
                                    antialiasing: true

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.scaledDuration(150)
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Text {
                                        id: tabLabel
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: selected
                                            ? Theme.textPrimary
                                            : (tabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.82) : Theme.textMuted)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        font.weight: selected ? Font.DemiBold : Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: tabArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const wasSearching = ccWindow.isSearching;
                                            const sameCategory = ccWindow.selectedCategory === modelData;
                                            ccWindow.selectedCategory = modelData;
                                            if (wasSearching) {
                                                searchInput.text = "";
                                                keyScope.forceActiveFocus();
                                                if (sameCategory && ShellState.controlCenterOpen && ccWindow.slideProgress > 0.1) {
                                                    tabFadeAnim.restart();
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.borderHairline
                    }

                    Item {
                        id: gridHost
                        Layout.fillWidth: true
                        Layout.preferredHeight: ccWindow.targetGridHeight
                        clip: true

                        // Pre-laid-out Home Profile Dashboard (stays mounted so tiles never pop-in or vanish on open/close)
                        Loader {
                            id: homeBoardLoader
                            anchors.fill: parent
                            visible: ccWindow.inHomeMode
                            active: true
                            sourceComponent: homeDashboardComponent
                        }

                        GridView {
                            id: tileGrid
                            visible: !ccWindow.inHomeMode
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            clip: true
                            interactive: ccWindow.gridOverflows
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: Math.floor(width / ccWindow.columns)
                            cellHeight: ccWindow.cellHeight
                            model: (ccWindow.visible && !ccWindow.inHomeMode) ? ccWindow.filteredIslands : []

                            delegate: Item {
                                required property var modelData
                                width: tileGrid.cellWidth
                                height: tileGrid.cellHeight

                                IslandTile {
                                    anchors.fill: parent
                                    islandMeta: modelData
                                    docked: ShellState.dockedIds.indexOf(modelData.id) !== -1
                                    detached: ShellState.detachedIds.indexOf(modelData.id) !== -1
                                    actionActive: (modelData.id === "power" && ShellState.powerOverlayOpen)
                                        || (modelData.id === "brightness" && ShellState.brightnessOverlayOpen)
                                        || (modelData.id === "reticle-settings" && SettingsService.windowOpen)
                                        || (modelData.id === "reticle-center" && CenterService.windowOpen)
                                        || (modelData.id === "qr-scanner" && CaptureToolsService.busy && CaptureToolsService.activeMode === "qr")
                                        || (modelData.id === "text-extractor" && CaptureToolsService.busy && CaptureToolsService.activeMode === "ocr")
                                        || (modelData.id === "clipboard" && ShellState.clipboardOverlayOpen)
                                        || (modelData.id === "screenshot" && (ShellState.screenshotHudOpen || ScreenshotService.busy))
                                    toggleActive: (modelData.id === "autorotate" && TabletService.autoRotateActive)
                                        || (modelData.id === "tablet-mode" && TabletService.tabletMode)
                                        || (modelData.id === "touch-keyboard" && TabletService.oskVisible)
                                        || (modelData.id === "tray" && ShellState.trayEnabled)
                                        || (modelData.id === "auto-hide-bar" && ShellState.autoHideBar)
                                    isHome: ShellState.homeIds.indexOf(modelData.id) !== -1
                                    inHomeTab: ccWindow.selectedCategory === "Home" && !ccWindow.isSearching
                                }
                            }
                        }

                        Rectangle {
                            visible: !ccWindow.inHomeMode && ccWindow.gridOverflows && tileGrid.contentHeight > tileGrid.height + 1
                            anchors.right: parent.right
                            width: 3
                            radius: 2
                            y: Math.round(tileGrid.visibleArea.yPosition * tileGrid.height)
                            height: Math.max(24, Math.round(tileGrid.visibleArea.heightRatio * tileGrid.height))
                            color: Qt.rgba(1, 1, 1, 0.26)
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: !ccWindow.inHomeMode && ccWindow.filteredCount === 0
                            text: ccWindow.isSearching
                                ? ("No islands matching \"" + ccWindow.searchQuery.trim() + "\"")
                                : ("No islands in \"" + ccWindow.selectedCategory + "\"")
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            textFormat: Text.PlainText
                        }
                    }

                    Item {
                        id: bottomGrabArea
                        Layout.fillWidth: true
                        Layout.topMargin: -4
                        Layout.preferredHeight: 22

                        Rectangle {
                            anchors.centerIn: parent
                            width: swipeCloseHandler.active ? 52 : 40
                            height: 4
                            radius: 2
                            color: swipeCloseHandler.active ? Theme.textPrimary : Theme.textMuted

                            Behavior on width {
                                NumberAnimation { duration: Theme.animFast; easing.type: Theme.easingSmooth }
                            }
                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }
                        }

                        DragHandler {
                            id: swipeCloseHandler
                            target: null
                            acceptedDevices: PointerDevice.AllDevices
                            xAxis.enabled: false
                            yAxis.enabled: true
                            dragThreshold: 6

                            onCentroidChanged: {
                                if (!active) {
                                    return;
                                }
                                const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                ccWindow.swipeUpOffset = Math.min(0, Math.max(-72, dy));
                                if (dy <= -32) {
                                    ShellState.controlCenterOpen = false;
                                }
                            }

                            onActiveChanged: {
                                if (!active && ShellState.controlCenterOpen) {
                                    const dy = centroid.scenePosition.y - centroid.scenePressPosition.y;
                                    if (dy <= -28) {
                                        ShellState.controlCenterOpen = false;
                                    } else {
                                        ccWindow.swipeUpOffset = 0;
                                    }
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellState.controlCenterOpen = false
                        }
                    }
                }
            }
    }

    // =========================================================================
    // LIVE HOME PROFILE DASHBOARD COMPONENT (MOUNTED STRICTLY BY homeBoardLoader)
    // =========================================================================
    Component {
        id: homeDashboardComponent

        ColumnLayout {
            id: ccHomeRoot
            spacing: ccWindow.homeHeaderSpacing

            property real originX: 0
            property real originY: 0
            property real canvasNeededW: 0
            property real canvasNeededH: 0
            property string topMostUid: ""
            property var transientStageOverrides: ({})

            readonly property int profileCount: (HomeProfilesService.profiles || []).length
            readonly property int activeProfileIdx: {
                const list = HomeProfilesService.profiles || [];
                for (let i = 0; i < list.length; ++i) {
                    if (list[i].id === HomeProfilesService.activeProfileId) {
                        return i + 1;
                    }
                }
                return 1;
            }

            ListModel {
                id: ccBoardModel
            }

            function effectiveStageFor(uid, configuredStage) {
                if (transientStageOverrides && transientStageOverrides[uid]) {
                    return transientStageOverrides[uid];
                }
                return configuredStage;
            }

            function setTransientStage(uid, nextStage) {
                const next = Object.assign({}, transientStageOverrides || ({}));
                next[uid] = nextStage;
                transientStageOverrides = next;
                Qt.callLater(recomputeBounds);
            }

            function syncModel() {
                const src = HomeProfilesService.activeItems || [];

                // Compute normalized origin so relative spacing is preserved with zero dead top/left gap
                if (src.length === 0) {
                    originX = 0;
                    originY = 0;
                } else {
                    let minX = 1e9;
                    let minY = 1e9;
                    for (let i = 0; i < src.length; ++i) {
                        minX = Math.min(minX, Number(src[i].x) || 0);
                        minY = Math.min(minY, Number(src[i].y) || 0);
                    }
                    originX = minX;
                    originY = minY;
                }

                // 1. Remove entries no longer present
                for (let i = ccBoardModel.count - 1; i >= 0; --i) {
                    const uid = ccBoardModel.get(i).uid;
                    let exists = false;
                    for (let k = 0; k < src.length; ++k) {
                        if (src[k].uid === uid) {
                            exists = true;
                            break;
                        }
                    }
                    if (!exists) {
                        ccBoardModel.remove(i);
                    }
                }

                // 2. Update existing in-place or append new entries (diff-synced, zero sibling reload)
                for (let k = 0; k < src.length; ++k) {
                    const it = src[k];
                    let foundIdx = -1;
                    for (let i = 0; i < ccBoardModel.count; ++i) {
                        if (ccBoardModel.get(i).uid === it.uid) {
                            foundIdx = i;
                            break;
                        }
                    }
                    if (foundIdx === -1) {
                        ccBoardModel.append({
                            uid: String(it.uid),
                            islandKey: String(it.islandId),
                            stage: String(it.stage),
                            posX: Number(it.x) || 20,
                            posY: Number(it.y) || 20,
                            cardScale: HomeProfilesService.normalizeScale(it.scale, it.stage)
                        });
                    } else {
                        const cur = ccBoardModel.get(foundIdx);
                        if (cur.islandKey !== String(it.islandId)) {
                            ccBoardModel.setProperty(foundIdx, "islandKey", String(it.islandId));
                        }
                        if (cur.stage !== String(it.stage)) {
                            ccBoardModel.setProperty(foundIdx, "stage", String(it.stage));
                            if (transientStageOverrides && transientStageOverrides[it.uid]) {
                                const cleaned = Object.assign({}, transientStageOverrides);
                                delete cleaned[it.uid];
                                transientStageOverrides = cleaned;
                            }
                        }
                        if (Math.abs(cur.posX - Number(it.x)) > 0.5) {
                            ccBoardModel.setProperty(foundIdx, "posX", Number(it.x) || 20);
                        }
                        if (Math.abs(cur.posY - Number(it.y)) > 0.5) {
                            ccBoardModel.setProperty(foundIdx, "posY", Number(it.y) || 20);
                        }
                        const nextScale = HomeProfilesService.normalizeScale(it.scale, it.stage);
                        if (Math.abs((Number(cur.cardScale) || 1.0) - nextScale) > 0.001) {
                            ccBoardModel.setProperty(foundIdx, "cardScale", nextScale);
                        }
                    }
                }

                Qt.callLater(recomputeBounds);
            }

            function recomputeBounds() {
                if (ccCardRepeater.count === 0) {
                    canvasNeededW = 0;
                    canvasNeededH = 0;
                    ccWindow.measuredHomeH = 0;
                    return;
                }
                let maxR = 0;
                let maxB = 0;
                for (let i = 0; i < ccCardRepeater.count; ++i) {
                    const c = ccCardRepeater.itemAt(i);
                    if (!c) continue;
                    maxR = Math.max(maxR, c.x + c.width + 8);
                    maxB = Math.max(maxB, c.y + c.height + 8);
                }
                canvasNeededW = maxR;
                canvasNeededH = maxB;
                ccWindow.measuredHomeH = maxB;
            }

            Component.onCompleted: syncModel()

            Connections {
                target: HomeProfilesService
                function onProfilesChanged() { ccHomeRoot.syncModel(); }
                function onActiveProfileIdChanged() {
                    ccHomeRoot.transientStageOverrides = ({});
                    ccHomeRoot.syncModel();
                }
            }

            // Ultra-minimal Apple Profile Header Strip
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: ccWindow.homeHeaderHeight
                spacing: 8

                // Left: Active profile name (click-to-cycle frosted pill when >1 profile)
                Rectangle {
                    id: profileSwitchPill
                    Layout.preferredWidth: profileLabelRow.implicitWidth + (ccHomeRoot.profileCount > 1 ? 18 : 6)
                    Layout.preferredHeight: 24
                    radius: 12
                    color: {
                        if (ccHomeRoot.profileCount <= 1) return "transparent";
                        if (profileSwitchArea.pressed) return Qt.rgba(1, 1, 1, 0.16);
                        return profileSwitchArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.075);
                    }
                    scale: (ccHomeRoot.profileCount > 1 && profileSwitchArea.pressed) ? 0.96 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
                    }

                    Row {
                        id: profileLabelRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6
                            height: 6
                            radius: 3
                            color: Theme.toggleActiveBlue
                            antialiasing: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: HomeProfilesService.activeProfileName
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: ccHomeRoot.profileCount > 1
                            anchors.verticalCenter: parent.verticalCenter
                            text: ccHomeRoot.activeProfileIdx + "/" + ccHomeRoot.profileCount + " ▾"
                            color: profileSwitchArea.containsMouse ? Qt.rgba(1, 1, 1, 0.78) : Qt.rgba(1, 1, 1, 0.44)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    MouseArea {
                        id: profileSwitchArea
                        anchors.fill: parent
                        enabled: ccHomeRoot.profileCount > 1
                        hoverEnabled: ccHomeRoot.profileCount > 1
                        cursorShape: ccHomeRoot.profileCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: HomeProfilesService.cycleProfile()
                    }
                }

                Item { Layout.fillWidth: true }

                // Right: Quiet "Customize ↗" action pill
                Rectangle {
                    id: customizePill
                    Layout.preferredWidth: customizeTxt.implicitWidth + 18
                    Layout.preferredHeight: 24
                    radius: 12
                    color: customizeArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.16)
                        : (customizeArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.065))
                    scale: customizeArea.pressed ? 0.95 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(100); easing.type: Easing.OutCubic }
                    }

                    Text {
                        id: customizeTxt
                        anchors.centerIn: parent
                        text: "Customize ↗"
                        color: customizeArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: customizeArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SettingsService.openCategory("islands")
                    }
                }
            }

            // Live Interactive Dashboard Canvas (smooth 2D Flickable if layout exceeds viewport bounds)
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Flickable {
                    id: ccHomeFlick
                    anchors.fill: parent
                    contentWidth: Math.max(width, ccHomeRoot.canvasNeededW)
                    contentHeight: Math.max(height, ccHomeRoot.canvasNeededH)
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentWidth > width + 2 || contentHeight > height + 2
                    clip: true

                    Item {
                        id: ccHomeCanvas
                        width: ccHomeFlick.contentWidth
                        height: ccHomeFlick.contentHeight

                        Repeater {
                            id: ccCardRepeater
                            model: ccBoardModel

                            onCountChanged: Qt.callLater(ccHomeRoot.recomputeBounds)

                            delegate: HostedIslandCard {
                                id: ccCard
                                required property string uid
                                required property string islandKey
                                required property string stage
                                required property real posX
                                required property real posY
                                required property real cardScale

                                itemUid: uid
                                islandId: islandKey
                                forcedStage: ccHomeRoot.effectiveStageFor(uid, stage)
                                itemScale: cardScale
                                boardActive: true
                                editMode: false
                                canvasRef: null
                                hostWindowRef: ccWindow
                                isTopMost: ccHomeRoot.topMostUid === uid

                                x: Math.round(posX - ccHomeRoot.originX + 8)
                                y: Math.round(posY - ccHomeRoot.originY + 8)

                                onWidthChanged: Qt.callLater(ccHomeRoot.recomputeBounds)
                                onHeightChanged: Qt.callLater(ccHomeRoot.recomputeBounds)
                                onXChanged: Qt.callLater(ccHomeRoot.recomputeBounds)
                                onYChanged: Qt.callLater(ccHomeRoot.recomputeBounds)

                                onActivated: cardUid => {
                                    ccHomeRoot.topMostUid = cardUid;
                                }

                                onStageChangeRequested: (cardUid, nextStage) => {
                                    ccHomeRoot.setTransientStage(cardUid, nextStage);
                                }
                            }
                        }
                    }
                }

                // Subtle vertical scroll indicator when board overflows height
                Rectangle {
                    visible: ccHomeFlick.contentHeight > ccHomeFlick.height + 2
                    anchors.right: parent.right
                    width: 3
                    radius: 2
                    y: Math.round(ccHomeFlick.visibleArea.yPosition * ccHomeFlick.height)
                    height: Math.max(24, Math.round(ccHomeFlick.visibleArea.heightRatio * ccHomeFlick.height))
                    color: Qt.rgba(1, 1, 1, 0.24)
                }

                // Subtle horizontal scroll indicator when board overflows width
                Rectangle {
                    visible: ccHomeFlick.contentWidth > ccHomeFlick.width + 2
                    anchors.bottom: parent.bottom
                    height: 3
                    radius: 2
                    x: Math.round(ccHomeFlick.visibleArea.xPosition * ccHomeFlick.width)
                    width: Math.max(24, Math.round(ccHomeFlick.visibleArea.widthRatio * ccHomeFlick.width))
                    color: Qt.rgba(1, 1, 1, 0.24)
                }

                // Quiet Apple empty state when active profile has no islands
                Text {
                    visible: ccBoardModel.count === 0
                    anchors.centerIn: parent
                    text: "No islands on " + HomeProfilesService.activeProfileName
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    textFormat: Text.PlainText
                }
            }
        }
    }
}
