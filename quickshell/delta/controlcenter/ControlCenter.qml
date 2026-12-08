import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"

PanelWindow {
    id: ccWindow

    property string selectedCategory: "Home"
    property string searchQuery: ""
    property real swipeUpOffset: 0
    property real slideProgress: 0.0

    // Geometry constants for flush Android shade & dynamic content height
    readonly property int shadeWidth: 540
    readonly property int topClearance: 60 // Clears the Overlay Dynamic Island cleanly
    readonly property int columns: 5
    readonly property int cellHeight: 92
    readonly property int maxGridHeight: 368 // 4 rows max before scrolling (~14" laptop safe)
    readonly property int emptyStateHeight: 56

    readonly property int activeCount: ShellState.dockedIds.length + ShellState.detachedIds.length

    readonly property var filteredIslands: {
        const q = searchQuery.trim().toLowerCase();
        const cat = selectedCategory;
        const all = IslandRegistry.islands;
        const homeList = ShellState.homeIds;
        const result = [];

        for (let i = 0; i < all.length; ++i) {
            const entry = all[i];

            if (cat === "Home") {
                if (homeList.indexOf(entry.id) === -1) {
                    continue;
                }
            } else if (cat !== "All" && entry.category !== cat) {
                continue;
            }

            if (q.length === 0
                || entry.name.toLowerCase().indexOf(q) !== -1
                || entry.id.toLowerCase().indexOf(q) !== -1
                || entry.category.toLowerCase().indexOf(q) !== -1) {
                result.push(entry);
            }
        }
        return result;
    }

    readonly property int filteredCount: filteredIslands.length
    readonly property int rowCount: filteredCount > 0 ? Math.ceil(filteredCount / columns) : 0
    readonly property bool gridOverflows: (rowCount * cellHeight) > maxGridHeight
    readonly property int targetGridHeight: filteredCount === 0
        ? emptyStateHeight
        : Math.min(rowCount * cellHeight, maxGridHeight)

    // Smooth height morph when switching tabs or filtering via search
    property real animatedGridHeight: targetGridHeight
    Behavior on animatedGridHeight {
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    // Total chrome height excluding the dynamic grid area:
    // topClearance(60) + header(28) + sp(10) + tabs(26) + sp(10) + divider(1) + sp(10) + sp(6) + grab(22) + bottomPad(6) = 179
    readonly property int chromeOverhead: topClearance + 28 + 10 + 26 + 10 + 1 + 10 + 6 + 22 + 6
    readonly property real shadeHeight: chromeOverhead + animatedGridHeight

    // Strictly false once close-slide completes so we never hit the empty Region {} trap
    visible: ShellState.controlCenterOpen || slideAnim.running || slideProgress > 0.001
    color: "transparent"

    // Flush against top screen bezel (zero top margin)
    anchors.top: true
    margins.top: 0

    // Fixed transparent canvas able to host the max dynamic shade height cleanly
    implicitWidth: shadeWidth
    implicitHeight: chromeOverhead + maxGridHeight + 8

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "delta-control-center"
    // Sits on Top layer underneath the Overlay Dynamic Island (IslandHost)
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: ShellState.controlCenterOpen
        ? WlrKeyboardFocus.OnDemand
        : WlrKeyboardFocus.None

    // Dynamic Wayland input mask tracks the live visible clipped portion of the sliding shade
    mask: Region {
        id: shadeMask
        item: shadeClip
    }

    // Grab outside clicks & Escape strictly while open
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

    // True physical top-down slide animation (260ms OutCubic open, 200ms InCubic close)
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

    Connections {
        target: ShellState
        function onControlCenterOpenChanged() {
            slideAnim.stop();

            if (ShellState.controlCenterOpen) {
                ccWindow.swipeUpOffset = 0;
                ccWindow.selectedCategory = "Home";
                ccWindow.searchQuery = "";
                searchInput.text = "";
                searchInput.focus = false;

                slideAnim.to = 1.0;
                slideAnim.duration = 260;
                slideAnim.easing.type = Easing.OutCubic;
                slideAnim.start();

                keyScope.forceActiveFocus();
            } else {
                searchInput.focus = false;

                // Fold any active swipe-up drag seamlessly into slideProgress (no snap jump)
                const h = Math.max(1, ccWindow.shadeHeight);
                if (ccWindow.swipeUpOffset < 0) {
                    ccWindow.slideProgress = Math.max(
                        0.0,
                        Math.min(1.0, ccWindow.slideProgress + (ccWindow.swipeUpOffset / h))
                    );
                    ccWindow.swipeUpOffset = 0;
                }

                slideAnim.to = 0.0;
                slideAnim.duration = Math.max(80, Math.round(200 * ccWindow.slideProgress));
                slideAnim.easing.type = Easing.InCubic;
                slideAnim.start();
            }
        }
    }

    // Top-anchored clipping viewport: conceals the retracted shade above y = 0
    // and defines the exact Region input mask for click-outside dismissal.
    Item {
        id: shadeClip

        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: ccWindow.shadeWidth
        height: Math.max(1, Math.ceil(shadeContainer.height + shadeContainer.y))
        clip: true

        onXChanged: shadeMask.changed()
        onYChanged: shadeMask.changed()
        onWidthChanged: shadeMask.changed()
        onHeightChanged: shadeMask.changed()

        // Sliding shade body
        Item {
            id: shadeContainer

            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.ceil(ccWindow.shadeHeight)
            y: Math.round(-(1.0 - ccWindow.slideProgress) * height + ccWindow.swipeUpOffset)

            // Light opacity ramp prevents single-pixel top-edge flash at frame 0/end
            opacity: Math.min(1.0, ccWindow.slideProgress * 3.5)

            onYChanged: shadeMask.changed()
            onHeightChanged: shadeMask.changed()

            // Flat top edges (0px) + smooth 28px rounded bottom corners via upward offset clip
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

            // Global keyboard handling: Escape closes; typing focuses search immediately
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

                    // Top header: status badge + minimal instant-filter search input
                    RowLayout {
                        Layout.fillWidth: true
                        implicitHeight: 28
                        spacing: 10

                        RowLayout {
                            spacing: 6

                            Text {
                                text: "DELTA"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSm
                                font.weight: Font.Bold
                                textFormat: Text.PlainText
                            }

                            Rectangle {
                                implicitWidth: activeCountLabel.implicitWidth + 14
                                implicitHeight: 20
                                radius: 10
                                color: ccWindow.activeCount > 0
                                    ? Theme.accentSurface(Theme.telemetry, 0.22)
                                    : Theme.tileOffBg
                                border.width: 1
                                border.color: ccWindow.activeCount > 0
                                    ? Theme.accentSurface(Theme.telemetry, 0.50)
                                    : Theme.borderHairline

                                Text {
                                    id: activeCountLabel
                                    anchors.centerIn: parent
                                    text: ccWindow.activeCount + " active"
                                    color: ccWindow.activeCount > 0 ? Theme.telemetry : Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontXs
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

                    // Horizontally scrollable category pill tabs (Home first, All last)
                    Flickable {
                        id: categoryStrip
                        Layout.fillWidth: true
                        implicitHeight: 26
                        contentWidth: categoryRow.implicitWidth
                        contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick

                        Row {
                            id: categoryRow
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: IslandRegistry.categories

                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool selected: ccWindow.selectedCategory === modelData

                                    implicitWidth: tabLabel.implicitWidth + 16
                                    implicitHeight: 26
                                    radius: 13
                                    color: selected
                                        ? Theme.accentSurface(Theme.neutral, 0.20)
                                        : (tabArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Theme.tileOffBg)
                                    border.width: 1
                                    border.color: selected
                                        ? Theme.accentSurface(Theme.neutral, 0.58)
                                        : Theme.borderHairline

                                    Behavior on color {
                                        ColorAnimation { duration: Theme.animFast }
                                    }

                                    Text {
                                        id: tabLabel
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: selected ? Theme.textPrimary : Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        font.weight: selected ? Font.Medium : Font.Normal
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: tabArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: ccWindow.selectedCategory = modelData
                                    }
                                }
                            }
                        }
                    }

                    // Subtle hairline divider
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Theme.borderHairline
                    }

                    // Dynamic content-driven island grid (zero wasted vertical space)
                    Item {
                        id: gridHost
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.ceil(ccWindow.animatedGridHeight)
                        implicitHeight: Math.ceil(ccWindow.animatedGridHeight)
                        clip: true

                        GridView {
                            id: tileGrid
                            anchors.fill: parent
                            anchors.rightMargin: ccWindow.gridOverflows ? 6 : 0
                            clip: true
                            interactive: ccWindow.gridOverflows
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: Math.floor(width / ccWindow.columns)
                            cellHeight: ccWindow.cellHeight
                            model: ccWindow.filteredIslands

                            delegate: Item {
                                required property var modelData
                                width: tileGrid.cellWidth
                                height: tileGrid.cellHeight

                                IslandTile {
                                    anchors.fill: parent
                                    islandMeta: modelData
                                    docked: ShellState.dockedIds.indexOf(modelData.id) !== -1
                                    detached: ShellState.detachedIds.indexOf(modelData.id) !== -1
                                    isHome: ShellState.homeIds.indexOf(modelData.id) !== -1
                                    inHomeTab: ccWindow.selectedCategory === "Home"
                                }
                            }
                        }

                        // Minimalist pure-QML scroll thumb strictly when grid exceeds maxGridHeight
                        Rectangle {
                            visible: ccWindow.gridOverflows && tileGrid.contentHeight > tileGrid.height + 1
                            anchors.right: parent.right
                            width: 3
                            radius: 2
                            y: Math.round(tileGrid.visibleArea.yPosition * parent.height)
                            height: Math.max(24, Math.round(tileGrid.visibleArea.heightRatio * parent.height))
                            color: Qt.rgba(1, 1, 1, 0.26)
                        }

                        // Compact single-line empty state (56px height)
                        Text {
                            anchors.centerIn: parent
                            visible: ccWindow.filteredCount === 0
                            text: {
                                if (ccWindow.selectedCategory === "Home" && ccWindow.searchQuery.trim().length === 0) {
                                    return "No Home islands — right-click an island in All to pin";
                                }
                                return "No islands in \"" + ccWindow.selectedCategory + "\""
                                    + (ccWindow.searchQuery.trim().length > 0
                                        ? " matching \"" + ccWindow.searchQuery.trim() + "\""
                                        : "");
                            }
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            textFormat: Text.PlainText
                        }
                    }

                    // Bottom Android grab pill: swipe upward (> 32px) or tap to close
                    Item {
                        id: bottomGrabArea
                        Layout.fillWidth: true
                        Layout.topMargin: -4
                        implicitHeight: 22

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
    }
}
