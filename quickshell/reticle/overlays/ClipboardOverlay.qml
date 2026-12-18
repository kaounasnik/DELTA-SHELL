import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"
import "../services"

Scope {
    id: clipRoot

    property string activeScreenName: ""

    readonly property int cardWidth: 560
    readonly property int outerPadding: 16
    readonly property int cardRadius: 24
    readonly property int searchHeight: 40

    readonly property string effectiveScreenName: {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        if (activeScreenName.length > 0) {
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i] && screens[i].name === activeScreenName) {
                    return activeScreenName;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    function resolveFocusedScreenName() {
        const screens = Quickshell.screens;
        if (!screens || screens.length === 0) {
            return "";
        }
        const focused = Hyprland.focusedMonitor;
        if (focused && focused.name && focused.name.length > 0) {
            for (let i = 0; i < screens.length; ++i) {
                if (screens[i] && screens[i].name === focused.name) {
                    return focused.name;
                }
            }
        }
        return screens[0] ? screens[0].name : "";
    }

    // Lightweight fuzzy matcher: prefers exact/prefix/substring, falls back to ordered subsequence
    function fuzzyScore(haystack, query) {
        if (!query || query.length === 0) {
            return 0;
        }
        const text = String(haystack || "").toLowerCase();
        const q = String(query || "").toLowerCase();
        if (text === q) {
            return 0;
        }
        const idx = text.indexOf(q);
        if (idx === 0) {
            return 1;
        }
        if (idx > 0) {
            return 2 + Math.min(20, idx * 0.05);
        }
        // Multi-token AND match
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        if (tokens.length > 1) {
            let allHit = true;
            for (let i = 0; i < tokens.length; ++i) {
                if (text.indexOf(tokens[i]) === -1) {
                    allHit = false;
                    break;
                }
            }
            if (allHit) {
                return 25;
            }
        }
        // Ordered character subsequence match
        let qi = 0;
        let gaps = 0;
        let lastPos = -1;
        for (let ti = 0; ti < text.length && qi < q.length; ++ti) {
            if (text.charCodeAt(ti) === q.charCodeAt(qi)) {
                if (lastPos >= 0) {
                    gaps += (ti - lastPos - 1);
                }
                lastPos = ti;
                qi++;
            }
        }
        if (qi === q.length) {
            return 40 + Math.min(200, gaps);
        }
        return -1;
    }

    Component.onCompleted: {
        activeScreenName = resolveFocusedScreenName();
    }

    Connections {
        target: ShellState
        function onClipboardOverlayOpenChanged() {
            if (ShellState.clipboardOverlayOpen) {
                clipRoot.activeScreenName = clipRoot.resolveFocusedScreenName();
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: clipWin

            required property var modelData
            screen: modelData

            property real enterProgress: 0.0
            property string searchQuery: ""
            property int selectedIndex: 0
            property bool confirmClearArmed: false

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = clipRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            readonly property bool closingAnimRunning: !ShellState.clipboardOverlayOpen
                && (openAnim.running || enterProgress > 0.001)

            // Filtered list: Pinned always stay above Recent; fuzzy-ranked within each group
            readonly property var filteredEntries: {
                const raw = ClipboardService.entries || [];
                const q = searchQuery.trim();
                if (q.length === 0) {
                    return raw;
                }
                const scored = [];
                for (let i = 0; i < raw.length; ++i) {
                    const item = raw[i];
                    if (!item) {
                        continue;
                    }
                    const hay = String(item.searchText || item.preview || "") + " " + String(item.badge || "") + (item.pinned ? " pinned" : "");
                    const sc = clipRoot.fuzzyScore(hay, q);
                    if (sc >= 0) {
                        scored.push({
                            item: item,
                            score: sc,
                            pinned: item.pinned === true,
                            idx: i
                        });
                    }
                }
                scored.sort((a, b) => {
                    if (a.pinned !== b.pinned) {
                        return a.pinned ? -1 : 1;
                    }
                    if (a.score !== b.score) {
                        return a.score - b.score;
                    }
                    return a.idx - b.idx;
                });
                const out = [];
                for (let j = 0; j < scored.length; ++j) {
                    out.push(scored[j].item);
                }
                return out;
            }

            readonly property int screenH: (modelData && modelData.height > 0) ? modelData.height : 900
            readonly property int maxCardHeight: Math.min(580, Math.max(320, screenH - 120))
            readonly property int listContentTarget: {
                const count = filteredEntries.length;
                if (count === 0) {
                    return 136;
                }
                let sum = 0;
                for (let i = 0; i < count; ++i) {
                    const e = filteredEntries[i];
                    sum += (e && e.kind === "image") ? 90 : 66;
                    if (i > 0) {
                        sum += 6;
                    }
                    if (sum > (maxCardHeight - 92)) {
                        break;
                    }
                }
                return Math.min(maxCardHeight - 88, Math.max(84, sum + 8));
            }

            visible: ShellState.clipboardOverlayOpen || closingAnimRunning
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "reticle-clipboard"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (ShellState.clipboardOverlayOpen && isTargetScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            function clampSelection() {
                const len = filteredEntries.length;
                if (len === 0) {
                    selectedIndex = 0;
                } else if (selectedIndex >= len) {
                    selectedIndex = len - 1;
                } else if (selectedIndex < 0) {
                    selectedIndex = 0;
                }
            }

            function moveSelection(delta) {
                const len = filteredEntries.length;
                if (len === 0) {
                    selectedIndex = 0;
                    return;
                }
                selectedIndex = (selectedIndex + delta + len) % len;
                clipListView.positionViewAtIndex(selectedIndex, ListView.Contain);
            }

            function activateSelected() {
                if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) {
                    return;
                }
                ClipboardService.copyEntry(filteredEntries[selectedIndex]);
            }

            function pinSelected() {
                if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) {
                    return;
                }
                ClipboardService.togglePin(filteredEntries[selectedIndex]);
            }

            function deleteSelected() {
                if (selectedIndex < 0 || selectedIndex >= filteredEntries.length) {
                    return;
                }
                ClipboardService.deleteEntry(filteredEntries[selectedIndex]);
            }

            function handleClearClick() {
                if (!confirmClearArmed) {
                    confirmClearArmed = true;
                    clearArmTimer.restart();
                } else {
                    clearArmTimer.stop();
                    confirmClearArmed = false;
                    ClipboardService.clearHistory();
                }
            }

            onFilteredEntriesChanged: clampSelection()

            onSearchQueryChanged: {
                selectedIndex = 0;
                if (filteredEntries.length > 0) {
                    clipListView.positionViewAtBeginning();
                }
            }

            Timer {
                id: clearArmTimer
                interval: 3000
                repeat: false
                onTriggered: clipWin.confirmClearArmed = false
            }

            NumberAnimation {
                id: openAnim
                target: clipWin
                property: "enterProgress"
                onFinished: {
                    if (!ShellState.clipboardOverlayOpen) {
                        clipWin.searchQuery = "";
                        searchInput.text = "";
                        clipWin.selectedIndex = 0;
                        clipWin.confirmClearArmed = false;
                        clearArmTimer.stop();
                    }
                }
            }

            function _handleOpenStateChanged() {
                openAnim.stop();
                if (ShellState.clipboardOverlayOpen) {
                    clipWin.searchQuery = "";
                    searchInput.text = "";
                    clipWin.selectedIndex = 0;
                    clipWin.confirmClearArmed = false;
                    clearArmTimer.stop();

                    openAnim.to = 1.0;
                    openAnim.duration = Theme.scaledDuration(180);
                    openAnim.easing.type = Easing.OutCubic;
                    openAnim.start();

                    if (clipWin.isTargetScreen) {
                        Qt.callLater(() => {
                            if (ShellState.clipboardOverlayOpen && clipWin.isTargetScreen) {
                                searchInput.forceActiveFocus();
                            }
                        });
                    }
                } else {
                    searchInput.focus = false;
                    clipWin.confirmClearArmed = false;
                    clearArmTimer.stop();

                    openAnim.to = 0.0;
                    openAnim.duration = Theme.scaledDuration(130);
                    openAnim.easing.type = Easing.InCubic;
                    openAnim.start();
                }
            }

            Component.onCompleted: {
                if (ShellState.clipboardOverlayOpen) {
                    _handleOpenStateChanged();
                }
            }

            Connections {
                target: ShellState

                function onClipboardOverlayOpenChanged() {
                    clipWin._handleOpenStateChanged();
                }
            }

            FocusScope {
                id: rootScope
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (!ShellState.clipboardOverlayOpen) {
                        return;
                    }
                    if (event.key === Qt.Key_Escape) {
                        ShellState.closeClipboardOverlay();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down) {
                        clipWin.moveSelection(1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up) {
                        clipWin.moveSelection(-1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        clipWin.activateSelected();
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                        clipWin.pinSelected();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Delete || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D)) {
                        clipWin.deleteSelected();
                        event.accepted = true;
                    }
                }

                // Subtle privacy scrim
                Rectangle {
                    anchors.fill: parent
                    z: 0
                    color: Qt.rgba(0.01, 0.01, 0.02, 0.36)
                    opacity: clipWin.enterProgress
                }

                // Click-outside dismiss
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    enabled: ShellState.clipboardOverlayOpen
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onClicked: ShellState.closeClipboardOverlay()
                }

                // Centered translucent obsidian glass card
                Rectangle {
                    id: clipCard
                    visible: clipWin.isTargetScreen
                    anchors.centerIn: parent
                    z: 10

                    width: clipRoot.cardWidth
                    height: Math.min(clipWin.maxCardHeight, clipRoot.outerPadding * 2 + clipRoot.searchHeight + 12 + clipWin.listContentTarget)
                    radius: clipRoot.cardRadius
                    color: Theme.shadeBg
                    border.width: 1
                    border.color: Theme.shadeBorder
                    antialiasing: true
                    clip: true

                    opacity: clipWin.enterProgress
                    scale: 0.96 + 0.04 * clipWin.enterProgress
                    transformOrigin: Item.Center
                    transform: Translate {
                        y: Math.round(-10 * (1.0 - clipWin.enterProgress))
                    }

                    // Absorb interior clicks so scrim doesn't dismiss
                    MouseArea {
                        anchors.fill: parent
                        enabled: ShellState.clipboardOverlayOpen
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: clipRoot.outerPadding
                        spacing: 12

                        // Top Search Bar + Count + 2-Click Clear History
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: clipRoot.searchHeight
                            spacing: 8

                            // Frosted search input well (concentric radius 12)
                            Rectangle {
                                id: searchWell
                                Layout.fillWidth: true
                                Layout.preferredHeight: clipRoot.searchHeight
                                radius: 12
                                color: searchInput.activeFocus
                                    ? Qt.rgba(1, 1, 1, 0.11)
                                    : Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1
                                border.color: searchInput.activeFocus
                                    ? Qt.rgba(1, 1, 1, 0.18)
                                    : Qt.rgba(1, 1, 1, 0.06)
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    // SF-style vector search glass
                                    Shape {
                                        Layout.preferredWidth: 15
                                        Layout.preferredHeight: 15
                                        Layout.alignment: Qt.AlignVCenter
                                        preferredRendererType: Shape.CurveRenderer
                                        antialiasing: true

                                        ShapePath {
                                            strokeColor: searchInput.activeFocus
                                                ? Qt.rgba(1, 1, 1, 0.85)
                                                : Theme.textMuted
                                            strokeWidth: 1.8
                                            fillColor: "transparent"
                                            capStyle: ShapePath.RoundCap
                                            PathAngleArc {
                                                centerX: 6.4; centerY: 6.4
                                                radiusX: 4.8; radiusY: 4.8
                                                startAngle: 0; sweepAngle: 360
                                            }
                                        }
                                        ShapePath {
                                            strokeColor: searchInput.activeFocus
                                                ? Qt.rgba(1, 1, 1, 0.85)
                                                : Theme.textMuted
                                            strokeWidth: 2.0
                                            fillColor: "transparent"
                                            capStyle: ShapePath.RoundCap
                                            startX: 10.1; startY: 10.1
                                            PathLine { x: 13.6; y: 13.6 }
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            text: "Search clipboard..."
                                            color: Qt.rgba(1, 1, 1, 0.36)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Normal
                                            visible: searchInput.text.length === 0
                                            textFormat: Text.PlainText
                                        }

                                        TextInput {
                                            id: searchInput
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            color: Theme.textPrimary
                                            selectionColor: Theme.accentSurface(Theme.accent, 0.45)
                                            selectedTextColor: "#FFFFFF"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.Medium
                                            clip: true
                                            selectByMouse: true

                                            onTextChanged: clipWin.searchQuery = text

                                            Keys.onPressed: event => {
                                                if (!ShellState.clipboardOverlayOpen) {
                                                    return;
                                                }
                                                if (event.key === Qt.Key_Escape) {
                                                    ShellState.closeClipboardOverlay();
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if (event.key === Qt.Key_Down || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_J)) {
                                                    clipWin.moveSelection(1);
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if (event.key === Qt.Key_Up || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_K)) {
                                                    clipWin.moveSelection(-1);
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                                    clipWin.activateSelected();
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_P) {
                                                    clipWin.pinSelected();
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D) {
                                                    clipWin.deleteSelected();
                                                    event.accepted = true;
                                                    return;
                                                }
                                                if (event.key === Qt.Key_Delete && (text.length === 0 || cursorPosition === text.length)) {
                                                    clipWin.deleteSelected();
                                                    event.accepted = true;
                                                    return;
                                                }
                                            }
                                        }
                                    }

                                    // Quiet item count pill (tabular numerals)
                                    Rectangle {
                                        visible: ClipboardService.entries.length > 0
                                        Layout.preferredWidth: countText.implicitWidth + 14
                                        Layout.preferredHeight: 22
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: 11
                                        color: Qt.rgba(1, 1, 1, 0.07)

                                        Text {
                                            id: countText
                                            anchors.centerIn: parent
                                            text: clipWin.searchQuery.trim().length > 0
                                                ? (clipWin.filteredEntries.length + "/" + ClipboardService.entries.length)
                                                : String(ClipboardService.entries.length)
                                            color: Theme.textMuted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            font.features: ({ "tnum": 1 })
                                            textFormat: Text.PlainText
                                        }
                                    }
                                }
                            }

                            // 2-Click Clear History button (preserves pinned clips)
                            Rectangle {
                                id: clearBtn
                                visible: ClipboardService.historyCount > 0 || clipWin.confirmClearArmed
                                Layout.preferredWidth: clearLabel.implicitWidth + 24
                                Layout.preferredHeight: clipRoot.searchHeight
                                radius: 12
                                antialiasing: true
                                color: clipWin.confirmClearArmed
                                    ? Theme.critical
                                    : (clearArea.pressed
                                        ? Qt.rgba(1, 1, 1, 0.16)
                                        : (clearArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.08)))
                                scale: clearArea.pressed ? 0.95 : 1.0

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Text {
                                    id: clearLabel
                                    anchors.centerIn: parent
                                    text: clipWin.confirmClearArmed ? "Confirm?" : "Clear"
                                    color: clipWin.confirmClearArmed ? "#FFFFFF" : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: clearArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: clipWin.handleClearClick()
                                }
                            }
                        }

                        // Subtle whisper-thin separator
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.07)
                        }

                        // Entries List or Empty State
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Empty State
                            Column {
                                visible: clipWin.filteredEntries.length === 0
                                anchors.centerIn: parent
                                spacing: 8

                                Shape {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 28
                                    height: 28
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        strokeColor: Qt.rgba(1, 1, 1, 0.30)
                                        strokeWidth: 2.0
                                        fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        PathMove { x: 9; y: 6 }
                                        PathLine { x: 6.5; y: 6 }
                                        PathArc { x: 4.5; y: 8; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                                        PathLine { x: 4.5; y: 23.5 }
                                        PathArc { x: 6.5; y: 25.5; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                                        PathLine { x: 21.5; y: 25.5 }
                                        PathArc { x: 23.5; y: 23.5; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                                        PathLine { x: 23.5; y: 8 }
                                        PathArc { x: 21.5; y: 6; radiusX: 2; radiusY: 2; direction: PathArc.Counterclockwise }
                                        PathLine { x: 19; y: 6 }
                                    }
                                    ShapePath {
                                        strokeColor: Qt.rgba(1, 1, 1, 0.38)
                                        strokeWidth: 2.0
                                        fillColor: "transparent"
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        PathMove { x: 10.5; y: 3.5 }
                                        PathLine { x: 17.5; y: 3.5 }
                                        PathArc { x: 19; y: 5; radiusX: 1.5; radiusY: 1.5 }
                                        PathLine { x: 19; y: 7 }
                                        PathArc { x: 17.5; y: 8.5; radiusX: 1.5; radiusY: 1.5 }
                                        PathLine { x: 10.5; y: 8.5 }
                                        PathArc { x: 9; y: 7; radiusX: 1.5; radiusY: 1.5 }
                                        PathLine { x: 9; y: 5 }
                                        PathArc { x: 10.5; y: 3.5; radiusX: 1.5; radiusY: 1.5 }
                                    }
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: clipWin.searchQuery.trim().length > 0
                                        ? "No matching clips"
                                        : (ClipboardService.loading ? "Loading clipboard..." : "Clipboard is empty")
                                    color: Theme.textMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    textFormat: Text.PlainText
                                }
                            }

                            ListView {
                                id: clipListView
                                visible: clipWin.filteredEntries.length > 0
                                anchors.fill: parent
                                clip: true
                                spacing: 6
                                boundsBehavior: Flickable.StopAtBounds
                                currentIndex: clipWin.selectedIndex
                                model: clipWin.filteredEntries

                                delegate: Rectangle {
                                    id: entryRow

                                    required property var modelData
                                    required property int index

                                    readonly property bool isSelected: clipWin.selectedIndex === index
                                    readonly property bool isHovered: rowArea.containsMouse
                                    readonly property bool isImage: modelData.kind === "image"
                                    readonly property bool isPinned: modelData.pinned === true
                                    readonly property bool isCodeOrUrl: modelData.badge === "Code" || modelData.badge === "URL"

                                    width: clipListView.width
                                    height: isImage ? 90 : 66
                                    radius: 12
                                    antialiasing: true
                                    color: rowArea.pressed
                                        ? Qt.rgba(1, 1, 1, 0.14)
                                        : (isSelected
                                            ? Qt.rgba(1, 1, 1, 0.11)
                                            : (isHovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.04)))

                                    Behavior on color {
                                        ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                    }

                                    // Crisp left selection indicator bar (fill elevation, no neon outline)
                                    Rectangle {
                                        visible: entryRow.isSelected
                                        anchors.left: parent.left
                                        anchors.leftMargin: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 3
                                        height: parent.height - 20
                                        radius: 1.5
                                        color: entryRow.isPinned ? Theme.amber : Theme.accent
                                    }

                                    MouseArea {
                                        id: rowArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: clipWin.selectedIndex = entryRow.index
                                        onClicked: ClipboardService.copyEntry(entryRow.modelData)
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        anchors.topMargin: 8
                                        anchors.bottomMargin: 8
                                        spacing: 12

                                        // Image Thumbnail Preview (rounded via QtQuick.Effects MultiEffect)
                                        Item {
                                            visible: entryRow.isImage
                                            Layout.preferredWidth: 112
                                            Layout.preferredHeight: 72
                                            Layout.alignment: Qt.AlignVCenter

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 8
                                                color: Qt.rgba(1, 1, 1, 0.06)
                                            }

                                            Item {
                                                id: thumbMask
                                                anchors.fill: parent
                                                visible: false
                                                layer.enabled: entryRow.isImage && thumbImage.status === Image.Ready
                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 8
                                                    color: "#FFFFFF"
                                                }
                                            }

                                            Image {
                                                id: thumbImage
                                                anchors.fill: parent
                                                visible: false
                                                source: (entryRow.isImage && entryRow.modelData.thumbPath && entryRow.modelData.thumbPath.length > 0)
                                                    ? ShellState.toFileUrl(entryRow.modelData.thumbPath)
                                                    : ""
                                                asynchronous: true
                                                smooth: true
                                                mipmap: true
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize.width: 240
                                                sourceSize.height: 160
                                            }

                                            MultiEffect {
                                                anchors.fill: parent
                                                visible: thumbImage.status === Image.Ready
                                                source: thumbImage
                                                maskEnabled: true
                                                maskSource: thumbMask
                                                maskThresholdMin: 0.5
                                                maskSpreadAtMin: 1.0
                                            }
                                        }

                                        // Main Content Column
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 5

                                            // Preview Text (2 lines for text/code/url, clean title for image)
                                            Text {
                                                Layout.fillWidth: true
                                                text: entryRow.isImage
                                                    ? ((entryRow.modelData.width > 0 && entryRow.modelData.height > 0)
                                                        ? (entryRow.modelData.width + " × " + entryRow.modelData.height)
                                                        : "Copied Image")
                                                    : String(entryRow.modelData.preview || "")
                                                color: Theme.textPrimary
                                                font.family: entryRow.isCodeOrUrl ? Theme.monoFontFamily : Theme.fontFamily
                                                font.pixelSize: entryRow.isCodeOrUrl ? 12 : 13
                                                font.weight: entryRow.isImage ? Font.DemiBold : Font.Normal
                                                font.features: entryRow.isImage ? ({ "tnum": 1 }) : ({})
                                                wrapMode: Text.WrapAnywhere
                                                maximumLineCount: entryRow.isImage ? 1 : 2
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }

                                            // Compact Metadata Badges Row
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                // Pinned badge
                                                Rectangle {
                                                    visible: entryRow.isPinned
                                                    Layout.preferredWidth: pinnedBadgeLabel.implicitWidth + 10
                                                    Layout.preferredHeight: 18
                                                    radius: 6
                                                    color: Theme.accentSurface(Theme.amber, 0.22)

                                                    Text {
                                                        id: pinnedBadgeLabel
                                                        anchors.centerIn: parent
                                                        text: "Pinned"
                                                        color: Theme.amber
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                        textFormat: Text.PlainText
                                                    }
                                                }

                                                // Content Type Badge (URL / Code / Text / PNG)
                                                Rectangle {
                                                    Layout.preferredWidth: typeBadgeLabel.implicitWidth + 10
                                                    Layout.preferredHeight: 18
                                                    radius: 6
                                                    color: {
                                                        const b = entryRow.modelData.badge;
                                                        if (b === "URL") return Theme.accentSurface(Theme.connectivity, 0.20);
                                                        if (b === "Code") return Theme.accentSurface(Theme.focus, 0.20);
                                                        if (entryRow.isImage) return Theme.accentSurface(Theme.telemetry, 0.20);
                                                        return Qt.rgba(1, 1, 1, 0.08);
                                                    }

                                                    Text {
                                                        id: typeBadgeLabel
                                                        anchors.centerIn: parent
                                                        text: String(entryRow.modelData.badge || "Text")
                                                        color: {
                                                            const b = entryRow.modelData.badge;
                                                            if (b === "URL") return Theme.connectivity;
                                                            if (b === "Code") return Theme.focus;
                                                            if (entryRow.isImage) return Theme.telemetry;
                                                            return Theme.textMuted;
                                                        }
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                        textFormat: Text.PlainText
                                                    }
                                                }

                                                // Image size pill
                                                Text {
                                                    visible: entryRow.isImage && String(entryRow.modelData.sizeLabel || "").length > 0
                                                    text: String(entryRow.modelData.sizeLabel || "")
                                                    color: Theme.textMuted
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 11
                                                    font.features: ({ "tnum": 1 })
                                                    textFormat: Text.PlainText
                                                }

                                                // Relative index indicator
                                                Text {
                                                    text: "#" + (entryRow.index + 1)
                                                    color: Qt.rgba(1, 1, 1, 0.34)
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 10
                                                    font.weight: Font.Medium
                                                    font.features: ({ "tnum": 1 })
                                                    textFormat: Text.PlainText
                                                }

                                                Item { Layout.fillWidth: true }
                                            }
                                        }

                                        // Row Quick Actions (Pin + Delete)
                                        Row {
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 6
                                            opacity: (entryRow.isSelected || entryRow.isHovered || entryRow.isPinned) ? 1.0 : 0.35

                                            Behavior on opacity {
                                                NumberAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                            }

                                            // Pin / Unpin pill button
                                            Rectangle {
                                                width: 28
                                                height: 28
                                                radius: 8
                                                antialiasing: true
                                                color: entryRow.isPinned
                                                    ? Theme.accentSurface(Theme.amber, pinBtnArea.containsMouse ? 0.34 : 0.22)
                                                    : (pinBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08))

                                                Shape {
                                                    anchors.centerIn: parent
                                                    width: 14
                                                    height: 14
                                                    preferredRendererType: Shape.CurveRenderer
                                                    antialiasing: true

                                                    ShapePath {
                                                        strokeColor: entryRow.isPinned ? Theme.amber : Qt.rgba(1, 1, 1, 0.80)
                                                        strokeWidth: 1.5
                                                        fillColor: entryRow.isPinned ? Theme.amber : "transparent"
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 4.5; startY: 2.5
                                                        PathLine { x: 9.5; y: 2.5 }
                                                        PathLine { x: 9.0; y: 6.5 }
                                                        PathLine { x: 11.0; y: 8.5 }
                                                        PathLine { x: 3.0; y: 8.5 }
                                                        PathLine { x: 5.0; y: 6.5 }
                                                        PathLine { x: 4.5; y: 2.5 }
                                                    }
                                                    ShapePath {
                                                        strokeColor: entryRow.isPinned ? Theme.amber : Qt.rgba(1, 1, 1, 0.80)
                                                        strokeWidth: 1.6
                                                        fillColor: "transparent"
                                                        capStyle: ShapePath.RoundCap
                                                        startX: 7.0; startY: 8.5
                                                        PathLine { x: 7.0; y: 12.2 }
                                                    }
                                                }

                                                MouseArea {
                                                    id: pinBtnArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: mouse => {
                                                        mouse.accepted = true;
                                                        ClipboardService.togglePin(entryRow.modelData);
                                                    }
                                                }
                                            }

                                            // Delete pill button
                                            Rectangle {
                                                width: 28
                                                height: 28
                                                radius: 8
                                                antialiasing: true
                                                color: delBtnArea.containsMouse
                                                    ? Theme.critical
                                                    : Qt.rgba(1, 1, 1, 0.08)

                                                Behavior on color {
                                                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                                }

                                                Shape {
                                                    anchors.centerIn: parent
                                                    width: 14
                                                    height: 14
                                                    preferredRendererType: Shape.CurveRenderer
                                                    antialiasing: true

                                                    ShapePath {
                                                        strokeColor: delBtnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                                                        strokeWidth: 1.5
                                                        fillColor: "transparent"
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 2.8; startY: 4.0
                                                        PathLine { x: 11.2; y: 4.0 }
                                                    }
                                                    ShapePath {
                                                        strokeColor: delBtnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                                                        strokeWidth: 1.5
                                                        fillColor: "transparent"
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 5.3; startY: 2.3
                                                        PathLine { x: 8.7; y: 2.3 }
                                                    }
                                                    ShapePath {
                                                        strokeColor: delBtnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.72)
                                                        strokeWidth: 1.5
                                                        fillColor: "transparent"
                                                        capStyle: ShapePath.RoundCap
                                                        joinStyle: ShapePath.RoundJoin
                                                        startX: 4.0; startY: 4.2
                                                        PathLine { x: 4.6; y: 11.6 }
                                                        PathLine { x: 9.4; y: 11.6 }
                                                        PathLine { x: 10.0; y: 4.2 }
                                                    }
                                                }

                                                MouseArea {
                                                    id: delBtnArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: mouse => {
                                                        mouse.accepted = true;
                                                        ClipboardService.deleteEntry(entryRow.modelData);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
