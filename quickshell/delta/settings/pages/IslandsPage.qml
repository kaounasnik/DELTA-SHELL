import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"
import "../components"

Item {
    id: page

    property Item overlayHost: null
    property var hostWindowRef: null
    property string activeTab: "home" // "home" | "profiles"
    property bool paletteOpen: false
    property string paletteSearch: ""
    property string paletteCategory: "All"
    property string defaultSpawnStage: "extended"
    property bool draggingBoardItem: false
    property string topMostUid: ""

    // Palette drag-to-board state
    property bool paletteDragging: false
    property string paletteDragIslandId: ""
    property string paletteDragName: ""
    property color paletteDragAccent: Theme.toggleActiveBlue
    property real paletteGhostX: 0
    property real paletteGhostY: 0
    property bool paletteOverBoard: false

    // Profile manager inline state
    property string renamingProfileId: ""
    property string renameDraft: ""

    readonly property bool liveBoardActive: SettingsService.windowOpen
        && SettingsService.activeCategoryId === "islands"
        && activeTab === "home"

    readonly property var paletteCategories: [
        "All",
        "System",
        "Connectivity",
        "Media",
        "Productivity",
        "Utilities",
        "Games"
    ]

    readonly property var filteredPaletteIslands: {
        const q = paletteSearch.trim().toLowerCase();
        const cat = paletteCategory;
        const out = [];
        for (let i = 0; i < IslandRegistry.islands.length; ++i) {
            const meta = IslandRegistry.islands[i];
            if (!meta || !HomeProfilesService.isHostable(meta.id)) {
                continue;
            }
            if (cat !== "All" && meta.category !== cat) {
                continue;
            }
            if (q.length > 0) {
                const hay = (meta.name + " " + meta.id + " " + meta.category).toLowerCase();
                if (hay.indexOf(q) === -1) {
                    continue;
                }
            }
            out.push(meta);
        }
        return out;
    }

    readonly property var profileDropdownOptions: {
        const list = HomeProfilesService.profiles || [];
        const out = [];
        for (let i = 0; i < list.length; ++i) {
            const p = list[i];
            const count = Array.isArray(p.items) ? p.items.length : 0;
            out.push({
                value: p.id,
                label: p.name + (count > 0 ? (" (" + count + ")") : "")
            });
        }
        return out;
    }

    Layout.fillWidth: true
    implicitHeight: mainCol.implicitHeight
    height: implicitHeight

    // Diff-synced model so moving / changing stage / adding / removing never reloads sibling cards
    ListModel {
        id: boardModel
    }

    function syncBoardModel() {
        const src = HomeProfilesService.activeItems || [];

        // 1. Remove entries no longer present in active profile
        for (let i = boardModel.count - 1; i >= 0; --i) {
            const uid = boardModel.get(i).uid;
            let exists = false;
            for (let k = 0; k < src.length; ++k) {
                if (src[k].uid === uid) {
                    exists = true;
                    break;
                }
            }
            if (!exists) {
                boardModel.remove(i);
            }
        }

        // 2. Update existing entries in-place or append new entries
        for (let k = 0; k < src.length; ++k) {
            const it = src[k];
            let foundIdx = -1;
            for (let i = 0; i < boardModel.count; ++i) {
                if (boardModel.get(i).uid === it.uid) {
                    foundIdx = i;
                    break;
                }
            }
            if (foundIdx === -1) {
                boardModel.append({
                    uid: String(it.uid),
                    islandKey: String(it.islandId),
                    stage: String(it.stage),
                    posX: Number(it.x) || 24,
                    posY: Number(it.y) || 24,
                    cardScale: HomeProfilesService.normalizeScale(it.scale, it.stage)
                });
            } else {
                const cur = boardModel.get(foundIdx);
                if (cur.islandKey !== String(it.islandId)) {
                    boardModel.setProperty(foundIdx, "islandKey", String(it.islandId));
                }
                if (cur.stage !== String(it.stage)) {
                    boardModel.setProperty(foundIdx, "stage", String(it.stage));
                }
                if (!page.draggingBoardItem) {
                    if (Math.abs(cur.posX - Number(it.x)) > 0.5) {
                        boardModel.setProperty(foundIdx, "posX", Number(it.x) || 24);
                    }
                    if (Math.abs(cur.posY - Number(it.y)) > 0.5) {
                        boardModel.setProperty(foundIdx, "posY", Number(it.y) || 24);
                    }
                    const nextScale = HomeProfilesService.normalizeScale(it.scale, it.stage);
                    if (Math.abs((Number(cur.cardScale) || 1.0) - nextScale) > 0.001) {
                        boardModel.setProperty(foundIdx, "cardScale", nextScale);
                    }
                }
            }
        }
    }

    function updateModelCoords(uid, nx, ny) {
        for (let i = 0; i < boardModel.count; ++i) {
            if (boardModel.get(i).uid === uid) {
                boardModel.setProperty(i, "posX", nx);
                boardModel.setProperty(i, "posY", ny);
                return;
            }
        }
    }

    function updateModelScale(uid, nextScale) {
        for (let i = 0; i < boardModel.count; ++i) {
            if (boardModel.get(i).uid === uid) {
                boardModel.setProperty(i, "cardScale", nextScale);
                return;
            }
        }
    }

    function collectMeasuredSizes() {
        const sizes = {};
        for (let i = 0; i < cardRepeater.count; ++i) {
            const item = cardRepeater.itemAt(i);
            if (item && item.itemUid) {
                sizes[item.itemUid] = {
                    w: item.scaledPillW > 0 ? item.scaledPillW : item.width,
                    h: item.scaledPillH > 0 ? item.scaledPillH : item.height
                };
            }
        }
        return sizes;
    }

    function stageBadgeText(islandId) {
        const stages = HomeProfilesService.supportedStagesFor(islandId);
        const chars = [];
        for (let i = 0; i < stages.length; ++i) {
            if (stages[i] === "minimal") chars.push("M");
            else if (stages[i] === "extended") chars.push("E");
            else if (stages[i] === "expanded") chars.push("X");
        }
        return chars.join("·");
    }

    onLiveBoardActiveChanged: HomeProfilesService.setBoardVisible(liveBoardActive)

    Component.onCompleted: {
        syncBoardModel();
        HomeProfilesService.setBoardVisible(liveBoardActive);
        if (SettingsService.highlightedSettingKey === "window-opacity"
            || SettingsService.highlightedSettingKey === "islands-profiles") {
            activeTab = "profiles";
        }
    }

    Component.onDestruction: {
        HomeProfilesService.setBoardVisible(false);
    }

    Connections {
        target: HomeProfilesService
        function onProfilesChanged() { page.syncBoardModel(); }
        function onActiveProfileIdChanged() { page.syncBoardModel(); }
    }

    Connections {
        target: SettingsService
        function onHighlightedSettingKeyChanged() {
            const k = SettingsService.highlightedSettingKey;
            if (k === "window-opacity" || k === "islands-profiles") {
                page.activeTab = "profiles";
            } else if (k === "islands-home") {
                page.activeTab = "home";
            }
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 16

    // =========================================================================
    // HEADER CONTROL STRIP: HOME | PROFILES + QUICK PROFILE SWITCHER + ACTIONS
    // =========================================================================
    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        SettingsSegmentedControl {
            options: [
                { value: "home", label: "Home" },
                { value: "profiles", label: "Profiles" }
            ]
            currentValue: page.activeTab
            segmentMinWidth: 82
            onSelected: val => {
                page.activeTab = val;
                if (val !== "home") {
                    page.paletteOpen = false;
                }
            }
        }

        Item { Layout.fillWidth: true }

        // Quick Home Profile switcher right on the toolbar
        SettingsDropdown {
            visible: page.activeTab === "home"
            overlayHost: page.overlayHost
            options: page.profileDropdownOptions
            currentValue: HomeProfilesService.activeProfileId
            buttonWidth: 164
            onActivated: val => HomeProfilesService.switchProfile(val)
        }

        // Auto-arrange button (visible when board has 2+ islands)
        SettingsPillButton {
            visible: page.activeTab === "home" && boardModel.count > 1
            label: "Arrange"
            onTriggered: {
                HomeProfilesService.autoArrangeActiveBoard(
                    boardFlick.width,
                    page.collectMeasuredSizes()
                );
            }
        }

        // Clear board button (visible when board has items)
        SettingsPillButton {
            visible: page.activeTab === "home" && boardModel.count > 0
            label: "Clear"
            destructive: true
            onTriggered: HomeProfilesService.clearActiveBoard()
        }

        // Primary "+ Add Island" palette drawer toggle
        SettingsPillButton {
            visible: page.activeTab === "home"
            label: page.paletteOpen ? "Done" : "+ Add Island"
            primary: true
            onTriggered: {
                page.paletteOpen = !page.paletteOpen;
                if (!page.paletteOpen) {
                    page.paletteSearch = "";
                }
            }
        }
    }

    // =========================================================================
    // TAB 1: HOME — INTERACTIVE DRAG-AND-DROP LIVE ISLAND BOARD
    // =========================================================================
    ColumnLayout {
        visible: page.activeTab === "home"
        Layout.fillWidth: true
        spacing: 12

        // Inline Collapsible Island Palette Drawer (Zero Wayland Popups)
        Rectangle {
            id: paletteDrawer
            visible: page.paletteOpen
            Layout.fillWidth: true
            Layout.preferredHeight: paletteOpen ? (paletteCol.implicitHeight + 24) : 0
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.045)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.09)
            clip: true
            antialiasing: true

            ColumnLayout {
                id: paletteCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                // Filter bar: Search + Default spawn stage (M / E / X)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Compact search pill
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: paletteSearchInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.70)
                            : Qt.rgba(1, 1, 1, 0.08)
                        antialiasing: true

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: "\uf002"
                                color: Qt.rgba(1, 1, 1, 0.42)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                textFormat: Text.PlainText
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: paletteSearchInput.text.length === 0
                                    text: "Filter islands to click or drag onto board..."
                                    color: Qt.rgba(1, 1, 1, 0.38)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                    width: parent.width
                                    textFormat: Text.PlainText
                                }

                                TextInput {
                                    id: paletteSearchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#FFFFFF"
                                    selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                    selectedTextColor: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    clip: true
                                    text: page.paletteSearch
                                    onTextChanged: page.paletteSearch = text
                                    Keys.onEscapePressed: event => {
                                        if (text.length > 0) {
                                            text = "";
                                        } else {
                                            page.paletteOpen = false;
                                        }
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }

                    // Default stage selector for newly added islands
                    RowLayout {
                        spacing: 6

                        Text {
                            text: "Stage"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        SettingsSegmentedControl {
                            options: [
                                { value: "minimal", label: "M" },
                                { value: "extended", label: "E" },
                                { value: "expanded", label: "X" }
                            ]
                            currentValue: page.defaultSpawnStage
                            segmentMinWidth: 30
                            onSelected: val => page.defaultSpawnStage = val
                        }
                    }
                }

                // Category filter chips
                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    contentWidth: catChipRow.implicitWidth
                    contentHeight: 26
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Row {
                        id: catChipRow
                        spacing: 6

                        Repeater {
                            model: page.paletteCategories

                            delegate: Rectangle {
                                id: catChip
                                required property string modelData
                                readonly property bool selected: page.paletteCategory === modelData

                                width: catChipTxt.implicitWidth + 18
                                height: 24
                                radius: 12
                                color: selected
                                    ? Theme.toggleActiveBlue
                                    : (catChipArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                }

                                Text {
                                    id: catChipTxt
                                    anchors.centerIn: parent
                                    text: catChip.modelData
                                    color: catChip.selected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: catChip.selected ? Font.DemiBold : Font.Medium
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: catChipArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.paletteCategory = catChip.modelData
                                }
                            }
                        }
                    }
                }

                // Scrollable palette chip grid (click to add OR drag directly onto board)
                Flickable {
                    id: paletteGridFlick
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(148, Math.max(40, paletteFlow.implicitHeight + 4))
                    contentWidth: width
                    contentHeight: paletteFlow.implicitHeight + 4
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: !page.paletteDragging
                    clip: true

                    Flow {
                        id: paletteFlow
                        width: paletteGridFlick.width
                        spacing: 6

                        Repeater {
                            model: page.filteredPaletteIslands

                            delegate: Rectangle {
                                id: palChip
                                required property var modelData
                                readonly property color chipAccent: IslandRegistry.accentColor(modelData.id)
                                readonly property string stageText: page.stageBadgeText(modelData.id)

                                width: chipRow.implicitWidth + 18
                                height: 30
                                radius: 15
                                color: chipArea.pressed
                                    ? Qt.rgba(1, 1, 1, 0.16)
                                    : (chipArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "#000000")
                                border.width: 1
                                border.color: chipArea.containsMouse
                                    ? Qt.rgba(1, 1, 1, 0.24)
                                    : Qt.rgba(1, 1, 1, 0.12)
                                scale: chipArea.pressed ? 0.96 : 1.0
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Row {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 7
                                        height: 7
                                        radius: 3.5
                                        color: palChip.chipAccent
                                        antialiasing: true
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: palChip.modelData.name
                                        color: "#F5F5F7"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: palChip.stageText
                                        color: Qt.rgba(1, 1, 1, 0.38)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    id: chipArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton
                                    cursorShape: page.paletteDragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    preventStealing: page.paletteDragging

                                    property real pressPageX: 0
                                    property real pressPageY: 0

                                    onPressed: mouse => {
                                        const p = chipArea.mapToItem(page, mouse.x, mouse.y);
                                        pressPageX = p.x;
                                        pressPageY = p.y;
                                    }

                                    onPositionChanged: mouse => {
                                        if (!(mouse.buttons & Qt.LeftButton)) return;
                                        const p = chipArea.mapToItem(page, mouse.x, mouse.y);
                                        if (!page.paletteDragging && (Math.abs(p.x - pressPageX) >= 8 || Math.abs(p.y - pressPageY) >= 8)) {
                                            page.paletteDragging = true;
                                            page.draggingBoardItem = true;
                                            page.paletteDragIslandId = palChip.modelData.id;
                                            page.paletteDragName = palChip.modelData.name;
                                            page.paletteDragAccent = palChip.chipAccent;
                                        }
                                        if (page.paletteDragging) {
                                            page.paletteGhostX = p.x;
                                            page.paletteGhostY = p.y;
                                            const bPt = chipArea.mapToItem(boardFrame, mouse.x, mouse.y);
                                            page.paletteOverBoard = bPt.x >= 0 && bPt.x <= boardFrame.width
                                                && bPt.y >= 0 && bPt.y <= boardFrame.height;
                                        }
                                    }

                                    onReleased: mouse => {
                                        if (page.paletteDragging) {
                                            const bPt = chipArea.mapToItem(boardCanvas, mouse.x, mouse.y);
                                            const droppedOnBoard = page.paletteOverBoard;
                                            const dropId = page.paletteDragIslandId;
                                            page.paletteDragging = false;
                                            page.draggingBoardItem = false;
                                            page.paletteOverBoard = false;

                                            if (droppedOnBoard && dropId.length > 0) {
                                                const est = HomeProfilesService.estimatedCardSize(dropId, page.defaultSpawnStage);
                                                const nx = Math.max(12, bPt.x - est.w * 0.5);
                                                const ny = Math.max(12, bPt.y - est.h * 0.5);
                                                const uid = HomeProfilesService.addItem(dropId, page.defaultSpawnStage, nx, ny, boardFlick.width);
                                                if (uid.length > 0) {
                                                    page.topMostUid = uid;
                                                }
                                            }
                                            return;
                                        }

                                        // Quick click: add neatly to active Home board
                                        const uid = HomeProfilesService.addItem(
                                            palChip.modelData.id,
                                            page.defaultSpawnStage,
                                            undefined,
                                            undefined,
                                            boardFlick.width
                                        );
                                        if (uid.length > 0) {
                                            page.topMostUid = uid;
                                        }
                                    }

                                    onCanceled: {
                                        page.paletteDragging = false;
                                        page.draggingBoardItem = false;
                                        page.paletteOverBoard = false;
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // INTERACTIVE OLED DOT-GRID BOARD CANVAS
        // =====================================================================
        Rectangle {
            id: boardFrame
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(480, boardCanvas.minCanvasH)
            radius: 16
            color: Qt.rgba(0, 0, 0, 0.36)
            border.width: 1
            border.color: page.paletteOverBoard
                ? Theme.accentSurface(Theme.toggleActiveBlue, 0.78)
                : Qt.rgba(1, 1, 1, 0.09)
            clip: true
            antialiasing: true

            Behavior on border.color {
                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
            }

            // Whisper-subtle Apple Freeform dot grid
            Canvas {
                id: dotGridCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.fillStyle = "rgba(255, 255, 255, 0.055)";
                    const step = 24;
                    for (let y = step; y < height; y += step) {
                        for (let x = step; x < width; x += step) {
                            ctx.fillRect(x, y, 1.5, 1.5);
                        }
                    }
                }
            }

            // Scrollable horizontal/vertical canvas surface (never clips wide expanded cards)
            Flickable {
                id: boardFlick
                anchors.fill: parent
                contentWidth: Math.max(width, boardCanvas.neededWidth)
                contentHeight: Math.max(height, boardCanvas.neededHeight)
                boundsBehavior: Flickable.StopAtBounds
                interactive: !page.draggingBoardItem
                clip: true

                Item {
                    id: boardCanvas
                    width: boardFlick.contentWidth
                    height: boardFlick.contentHeight

                    property real neededWidth: 640
                    property real neededHeight: 480
                    readonly property int minCanvasH: Math.min(820, Math.max(480, Math.ceil(neededHeight)))

                    function recomputeBounds() {
                        let maxR = boardFlick.width;
                        let maxB = 480;
                        for (let i = 0; i < cardRepeater.count; ++i) {
                            const c = cardRepeater.itemAt(i);
                            if (!c) continue;
                            maxR = Math.max(maxR, c.x + c.width + 32);
                            maxB = Math.max(maxB, c.y + c.height + 56);
                        }
                        neededWidth = maxR;
                        neededHeight = maxB;
                    }

                    // Quiet Apple empty state when profile has 0 islands
                    Column {
                        visible: boardModel.count === 0
                        anchors.centerIn: parent
                        spacing: 12

                        SettingsCategoryIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            kind: "islands"
                            badgeSize: 38
                            opacity: 0.72
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No islands on " + HomeProfilesService.activeProfileName
                            color: Qt.rgba(1, 1, 1, 0.72)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        SettingsPillButton {
                            anchors.horizontalCenter: parent.horizontalCenter
                            label: "+ Add Island"
                            primary: true
                            onTriggered: page.paletteOpen = true
                        }
                    }

                    // Live Hosted Dynamic Island Cards
                    Repeater {
                        id: cardRepeater
                        model: boardModel

                        onCountChanged: Qt.callLater(boardCanvas.recomputeBounds)

                        delegate: HostedIslandCard {
                            id: hostedCard
                            required property string uid
                            required property string islandKey
                            required property string stage
                            required property real posX
                            required property real posY
                            required property real cardScale

                            itemUid: uid
                            islandId: islandKey
                            forcedStage: stage
                            itemScale: cardScale
                            boardActive: page.liveBoardActive
                            canvasRef: boardCanvas
                            hostWindowRef: page.hostWindowRef
                            isTopMost: page.topMostUid === uid

                            x: posX
                            y: posY

                            Behavior on x {
                                enabled: !hostedCard.dragging
                                NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutExpo }
                            }
                            Behavior on y {
                                enabled: !hostedCard.dragging
                                NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutExpo }
                            }

                            onWidthChanged: Qt.callLater(boardCanvas.recomputeBounds)
                            onHeightChanged: Qt.callLater(boardCanvas.recomputeBounds)
                            onXChanged: Qt.callLater(boardCanvas.recomputeBounds)
                            onYChanged: Qt.callLater(boardCanvas.recomputeBounds)

                            onActivated: cardUid => {
                                page.topMostUid = cardUid;
                            }

                            onDragStarted: cardUid => {
                                page.draggingBoardItem = true;
                                page.topMostUid = cardUid;
                            }

                            onDragEnded: cardUid => {
                                page.draggingBoardItem = false;
                            }

                            onResizeStarted: cardUid => {
                                page.draggingBoardItem = true;
                                page.topMostUid = cardUid;
                            }

                            onResizeEnded: cardUid => {
                                page.draggingBoardItem = false;
                            }

                            onScaleChangeRequested: (cardUid, nextScale) => {
                                page.updateModelScale(cardUid, nextScale);
                                HomeProfilesService.setItemScale(cardUid, nextScale);
                            }

                            onMoved: (cardUid, nx, ny, commit) => {
                                page.updateModelCoords(cardUid, nx, ny);
                                if (commit) {
                                    HomeProfilesService.moveItem(cardUid, nx, ny, false);
                                }
                            }

                            onStageChangeRequested: (cardUid, nextStage) => {
                                HomeProfilesService.setItemStage(cardUid, nextStage);
                            }

                            onRemoveRequested: cardUid => {
                                HomeProfilesService.removeItem(cardUid);
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // TAB 2: PROFILES — HOME PROFILES MANAGER & WINDOW APPEARANCE
    // =========================================================================
    ColumnLayout {
        visible: page.activeTab === "profiles"
        Layout.fillWidth: true
        spacing: 20

        // Create New Profile Bar
        SettingsGroup {
            title: "Create Profile"
            footerText: "Profiles persist your Home board layout, island positions, stages, and scales to ~/.config/delta/home_profiles.json."

            SettingsRow {
                title: "New Home Profile"
                settingKey: "islands-profiles"
                subtitle: "Start fresh or duplicate the current board"

                RowLayout {
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 168
                        Layout.preferredHeight: 30
                        radius: 8
                        color: Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: newProfileInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                            : Qt.rgba(1, 1, 1, 0.09)
                        antialiasing: true

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: newProfileInput.text.length === 0
                                text: "e.g. Work, Gaming..."
                                color: Qt.rgba(1, 1, 1, 0.36)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }

                            TextInput {
                                id: newProfileInput
                                anchors.fill: parent
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                clip: true

                                Keys.onReturnPressed: event => {
                                    HomeProfilesService.createProfile(text, "");
                                    text = "";
                                    event.accepted = true;
                                }
                                Keys.onEnterPressed: event => {
                                    HomeProfilesService.createProfile(text, "");
                                    text = "";
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    SettingsPillButton {
                        label: "Create"
                        primary: true
                        onTriggered: {
                            HomeProfilesService.createProfile(newProfileInput.text, "");
                            newProfileInput.text = "";
                        }
                    }

                    SettingsPillButton {
                        label: "Duplicate Active"
                        onTriggered: HomeProfilesService.duplicateProfile(HomeProfilesService.activeProfileId)
                    }
                }
            }
        }

        // Saved Profiles List
        SettingsGroup {
            title: "Saved Profiles"

            Repeater {
                model: HomeProfilesService.profiles

                delegate: SettingsRow {
                    id: profRow
                    required property var modelData
                    required property int index
                    readonly property bool isActive: HomeProfilesService.activeProfileId === modelData.id
                    readonly property bool isRenaming: page.renamingProfileId === modelData.id
                    readonly property int itemCount: Array.isArray(modelData.items) ? modelData.items.length : 0

                    title: isRenaming ? "" : modelData.name
                    subtitle: isRenaming
                        ? ""
                        : (itemCount + (itemCount === 1 ? " island · " : " islands · ") + HomeProfilesService.stageSummaryForProfile(modelData))
                    isLastInGroup: index === (HomeProfilesService.profiles.length - 1)

                    leading: Item {
                        Layout.preferredWidth: profRow.isRenaming ? 220 : 12
                        Layout.preferredHeight: 30

                        Rectangle {
                            visible: !profRow.isRenaming
                            anchors.centerIn: parent
                            width: 8
                            height: 8
                            radius: 4
                            color: profRow.isActive ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.20)
                            antialiasing: true
                        }

                        Rectangle {
                            visible: profRow.isRenaming
                            anchors.fill: parent
                            radius: 8
                            color: Qt.rgba(1, 1, 1, 0.09)
                            border.width: 1
                            border.color: Theme.accentSurface(Theme.toggleActiveBlue, 0.72)
                            antialiasing: true

                            TextInput {
                                id: renameInput
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                verticalAlignment: TextInput.AlignVCenter
                                color: "#FFFFFF"
                                selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                selectedTextColor: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                clip: true
                                text: page.renameDraft
                                onTextChanged: {
                                    if (profRow.isRenaming) {
                                        page.renameDraft = text;
                                    }
                                }

                                onVisibleChanged: {
                                    if (visible) {
                                        Qt.callLater(() => {
                                            renameInput.forceActiveFocus();
                                            renameInput.selectAll();
                                        });
                                    }
                                }

                                Keys.onReturnPressed: event => {
                                    const pid = profRow.modelData.id;
                                    const draft = page.renameDraft;
                                    page.renamingProfileId = "";
                                    HomeProfilesService.renameProfile(pid, draft);
                                    event.accepted = true;
                                }
                                Keys.onEnterPressed: event => {
                                    const pid = profRow.modelData.id;
                                    const draft = page.renameDraft;
                                    page.renamingProfileId = "";
                                    HomeProfilesService.renameProfile(pid, draft);
                                    event.accepted = true;
                                }
                                Keys.onEscapePressed: event => {
                                    page.renamingProfileId = "";
                                    event.accepted = true;
                                }
                            }
                        }
                    }

                    RowLayout {
                        spacing: 6

                        // Rename Save / Cancel controls
                        SettingsPillButton {
                            visible: profRow.isRenaming
                            label: "Save"
                            primary: true
                            onTriggered: {
                                const pid = profRow.modelData.id;
                                const draft = page.renameDraft;
                                page.renamingProfileId = "";
                                HomeProfilesService.renameProfile(pid, draft);
                            }
                        }

                        SettingsPillButton {
                            visible: profRow.isRenaming
                            label: "Cancel"
                            onTriggered: page.renamingProfileId = ""
                        }

                        // Normal row controls
                        Rectangle {
                            visible: !profRow.isRenaming && profRow.isActive
                            Layout.preferredWidth: activeBadgeTxt.implicitWidth + 16
                            Layout.preferredHeight: 24
                            radius: 12
                            color: Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                            antialiasing: true

                            Text {
                                id: activeBadgeTxt
                                anchors.centerIn: parent
                                text: "Active"
                                color: Theme.toggleActiveBlue
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }
                        }

                        SettingsPillButton {
                            visible: !profRow.isRenaming && !profRow.isActive
                            label: "Use"
                            primary: true
                            onTriggered: {
                                HomeProfilesService.switchProfile(profRow.modelData.id);
                                page.activeTab = "home";
                            }
                        }

                        SettingsPillButton {
                            visible: !profRow.isRenaming
                            label: "Rename"
                            onTriggered: {
                                page.renameDraft = profRow.modelData.name;
                                page.renamingProfileId = profRow.modelData.id;
                            }
                        }

                        SettingsPillButton {
                            visible: !profRow.isRenaming
                            label: "Duplicate"
                            onTriggered: HomeProfilesService.duplicateProfile(profRow.modelData.id)
                        }

                        SettingsPillButton {
                            visible: !profRow.isRenaming && HomeProfilesService.profiles.length > 1
                            label: "Delete"
                            destructive: true
                            onTriggered: HomeProfilesService.deleteProfile(profRow.modelData.id)
                        }
                    }
                }
            }
        }

        // Preserved Batch 1 Window Glass Opacity Control
        SettingsGroup {
            title: "Window & Appearance"
            footerText: "Adjusts the translucent glass backing opacity for Delta Settings (55%–100%)."

            SettingsRow {
                title: "Window Glass Opacity"
                settingKey: "window-opacity"
                subtitle: "Live preview with native Hyprland compositor blur"

                RowLayout {
                    spacing: 12

                    DeltaSlider {
                        Layout.preferredWidth: 168
                        Layout.preferredHeight: 22
                        accentColor: Theme.toggleActiveBlue
                        stepSize: 0.04
                        value: Math.max(0.0, Math.min(1.0, (SettingsService.windowOpacity - 0.55) / 0.45))
                        onMoved: v => {
                            SettingsService.setWindowOpacity(0.55 + v * 0.45);
                        }
                    }

                    Text {
                        Layout.preferredWidth: 38
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(SettingsService.windowOpacity * 100) + "%"
                        color: Qt.rgba(1, 1, 1, 0.88)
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

    // Floating ghost preview while dragging an island from the palette onto the Home board
    Rectangle {
        visible: page.paletteDragging
        x: page.paletteGhostX - width * 0.5
        y: page.paletteGhostY - height * 0.5
        width: ghostRow.implicitWidth + 22
        height: 32
        radius: 16
        z: 300
        color: "#000000"
        border.width: 1
        border.color: page.paletteOverBoard
            ? Theme.toggleActiveBlue
            : Qt.rgba(1, 1, 1, 0.24)
        opacity: 0.94
        antialiasing: true

        Row {
            id: ghostRow
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: page.paletteDragAccent
                antialiasing: true
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: page.paletteDragName
                color: "#FFFFFF"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }
        }
    }
}
