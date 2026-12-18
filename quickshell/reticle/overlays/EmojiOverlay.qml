import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../services"

Scope {
    id: emojiRoot

    property string activeScreenName: ""

    readonly property int cardWidth: 468
    readonly property int outerPadding: 14
    readonly property int cardRadius: 24
    readonly property int gridColumns: 8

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

    Component.onCompleted: {
        activeScreenName = resolveFocusedScreenName();
    }

    Connections {
        target: ShellState
        function onEmojiOverlayOpenChanged() {
            if (ShellState.emojiOverlayOpen) {
                emojiRoot.activeScreenName = emojiRoot.resolveFocusedScreenName();
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: emojiWin

            required property var modelData
            screen: modelData

            property real enterProgress: 0.0
            property string searchQuery: ""
            property string selectedCategory: "all"
            property int selectedIndex: 0

            readonly property bool isTargetScreen: {
                const screens = Quickshell.screens;
                if (!modelData || !screens || screens.length === 0) {
                    return false;
                }
                const target = emojiRoot.effectiveScreenName;
                if (target.length > 0) {
                    return modelData.name === target;
                }
                return modelData === screens[0];
            }

            readonly property bool closingAnimRunning: !ShellState.emojiOverlayOpen
                && (openAnim.running || enterProgress > 0.001)

            readonly property var filteredEmojis: {
                const q = searchQuery.trim().toLowerCase();
                const cat = selectedCategory;
                const src = EmojiService.catalog || [];
                const recent = EmojiService.recentEmojis || [];
                const out = [];
                const seen = ({});

                // Show MRU emojis first when viewing All with no search query
                if (q.length === 0 && cat === "all") {
                    for (let r = 0; r < recent.length; ++r) {
                        const re = recent[r];
                        if (re && re.e && !seen[re.e]) {
                            seen[re.e] = true;
                            out.push(re);
                        }
                    }
                }

                const tokens = q.length > 0 ? q.split(/\s+/).filter(t => t.length > 0) : [];
                for (let i = 0; i < src.length; ++i) {
                    const item = src[i];
                    if (!item || !item.e || seen[item.e]) {
                        continue;
                    }
                    if (cat !== "all" && item.c !== cat) {
                        continue;
                    }
                    if (tokens.length > 0) {
                        const hay = (String(item.n || "") + " " + String(item.k || "") + " " + String(item.c || "")).toLowerCase();
                        let matched = true;
                        for (let t = 0; t < tokens.length; ++t) {
                            if (hay.indexOf(tokens[t]) === -1) {
                                matched = false;
                                break;
                            }
                        }
                        if (!matched) {
                            continue;
                        }
                    }
                    seen[item.e] = true;
                    out.push(item);
                }
                return out;
            }

            readonly property var activeEntry: (selectedIndex >= 0 && selectedIndex < filteredEmojis.length)
                ? filteredEmojis[selectedIndex]
                : null

            visible: ShellState.emojiOverlayOpen || closingAnimRunning
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            WlrLayershell.namespace: "reticle-emoji"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: (ShellState.emojiOverlayOpen && isTargetScreen)
                ? WlrKeyboardFocus.Exclusive
                : WlrKeyboardFocus.None

            function moveSelection(delta) {
                const len = filteredEmojis.length;
                if (len === 0) {
                    selectedIndex = 0;
                    return;
                }
                selectedIndex = (selectedIndex + delta + len) % len;
                emojiGrid.positionViewAtIndex(selectedIndex, GridView.Contain);
            }

            function pickSelected() {
                if (activeEntry) {
                    EmojiService.pickEmoji(activeEntry);
                }
            }

            onSearchQueryChanged: {
                selectedIndex = 0;
                emojiGrid.positionViewAtBeginning();
            }

            onSelectedCategoryChanged: {
                selectedIndex = 0;
                emojiGrid.positionViewAtBeginning();
            }

            NumberAnimation {
                id: openAnim
                target: emojiWin
                property: "enterProgress"
                onFinished: {
                    if (!ShellState.emojiOverlayOpen) {
                        emojiWin.searchQuery = "";
                        searchInput.text = "";
                        emojiWin.selectedCategory = "all";
                        emojiWin.selectedIndex = 0;
                    }
                }
            }

            function _handleOpenStateChanged() {
                openAnim.stop();
                if (ShellState.emojiOverlayOpen) {
                    emojiWin.searchQuery = "";
                    searchInput.text = "";
                    emojiWin.selectedCategory = "all";
                    emojiWin.selectedIndex = 0;

                    openAnim.to = 1.0;
                    openAnim.duration = Theme.scaledDuration(180);
                    openAnim.easing.type = Easing.OutCubic;
                    openAnim.start();

                    if (emojiWin.isTargetScreen) {
                        Qt.callLater(() => searchInput.forceActiveFocus());
                    }
                } else {
                    searchInput.focus = false;
                    openAnim.to = 0.0;
                    openAnim.duration = Theme.scaledDuration(130);
                    openAnim.easing.type = Easing.InCubic;
                    openAnim.start();
                }
            }

            Component.onCompleted: {
                if (ShellState.emojiOverlayOpen) {
                    _handleOpenStateChanged();
                }
            }

            Connections {
                target: ShellState

                function onEmojiOverlayOpenChanged() {
                    emojiWin._handleOpenStateChanged();
                }
            }

            // Click-outside dismissal scrim
            MouseArea {
                anchors.fill: parent
                enabled: ShellState.emojiOverlayOpen
                onClicked: EmojiService.close()
            }

            // Frosted Obsidian Floating Emoji Picker Card (strict concentric 24px -> 14px -> 10px)
            Rectangle {
                id: emojiCard
                visible: emojiWin.isTargetScreen
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round((parent.height - height) * 0.34)
                width: emojiRoot.cardWidth
                height: 396
                radius: emojiRoot.cardRadius
                color: Qt.rgba(10 / 255.0, 10 / 255.0, 14 / 255.0, 0.88)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                opacity: emojiWin.enterProgress
                scale: 0.96 + 0.04 * emojiWin.enterProgress
                transformOrigin: Item.Center
                transform: Translate {
                    y: Math.round(-12 * (1.0 - emojiWin.enterProgress))
                }
                clip: true
                antialiasing: true

                // Prevent click-through inside card
                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: emojiRoot.outerPadding
                    spacing: 10

                    // Search Bar (concentric radius 10px)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 10
                        color: Qt.rgba(1, 1, 1, searchInput.activeFocus ? 0.11 : 0.075)
                        border.width: 1
                        border.color: searchInput.activeFocus
                            ? Theme.accentSurface(Theme.toggleActiveBlue, 0.65)
                            : Qt.rgba(1, 1, 1, 0.09)
                        antialiasing: true

                        Behavior on color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 8

                            Shape {
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: searchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.50)
                                    strokeWidth: 1.7
                                    PathAngleArc {
                                        centerX: 5.8; centerY: 5.8
                                        radiusX: 4.4; radiusY: 4.4
                                        startAngle: 0; sweepAngle: 360
                                    }
                                }
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: searchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.50)
                                    strokeWidth: 1.8
                                    capStyle: ShapePath.RoundCap
                                    startX: 9.2; startY: 9.2
                                    PathLine { x: 12.6; y: 12.6 }
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: searchInput.text.length === 0
                                    text: "Search emojis..."
                                    color: Qt.rgba(1, 1, 1, 0.42)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    textFormat: Text.PlainText
                                }

                                TextInput {
                                    id: searchInput
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: "#FFFFFF"
                                    selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.40)
                                    selectedTextColor: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    clip: true

                                    onTextChanged: emojiWin.searchQuery = text

                                    Keys.onPressed: event => {
                                        if (event.key === Qt.Key_Escape) {
                                            if (text.length > 0) {
                                                text = "";
                                            } else {
                                                EmojiService.close();
                                            }
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                                            emojiWin.moveSelection(1);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                                            emojiWin.moveSelection(-1);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Down) {
                                            emojiWin.moveSelection(emojiRoot.gridColumns);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Up) {
                                            emojiWin.moveSelection(-emojiRoot.gridColumns);
                                            event.accepted = true;
                                            return;
                                        }
                                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                            emojiWin.pickSelected();
                                            event.accepted = true;
                                            return;
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: searchInput.text.length > 0
                                Layout.preferredWidth: 18
                                Layout.preferredHeight: 18
                                radius: 9
                                color: clearArea.containsMouse ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(1, 1, 1, 0.12)
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: clearArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Category Filter Pills
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Repeater {
                            model: EmojiService.categories

                            delegate: Rectangle {
                                id: catPill
                                required property var modelData
                                readonly property bool active: emojiWin.selectedCategory === modelData.id

                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                radius: 13
                                color: active
                                    ? Theme.toggleActiveBlue
                                    : (pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                                antialiasing: true

                                Behavior on color { ColorAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                Text {
                                    anchors.centerIn: parent
                                    text: catPill.modelData.label
                                    color: catPill.active ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: catPill.active ? Font.DemiBold : Font.Medium
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: pillArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        emojiWin.selectedCategory = catPill.modelData.id;
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    // Emoji Grid
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        GridView {
                            id: emojiGrid
                            anchors.fill: parent
                            cellWidth: Math.floor(width / emojiRoot.gridColumns)
                            cellHeight: 50
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: emojiWin.filteredEmojis
                            currentIndex: emojiWin.selectedIndex

                            delegate: Item {
                                id: cellItem
                                required property var modelData
                                required property int index
                                readonly property bool selected: emojiWin.selectedIndex === index

                                width: emojiGrid.cellWidth
                                height: emojiGrid.cellHeight

                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    radius: 12
                                    color: cellArea.pressed
                                        ? Qt.rgba(1, 1, 1, 0.22)
                                        : (cellItem.selected
                                            ? Qt.rgba(1, 1, 1, 0.16)
                                            : (cellArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : "transparent"))
                                    scale: cellArea.pressed ? 0.92 : (cellItem.selected ? 1.04 : 1.0)
                                    antialiasing: true

                                    Behavior on color { ColorAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

                                    Text {
                                        anchors.centerIn: parent
                                        text: cellItem.modelData.e
                                        font.pixelSize: 24
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: cellArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: emojiWin.selectedIndex = cellItem.index
                                        onClicked: EmojiService.pickEmoji(cellItem.modelData)
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: emojiWin.filteredEmojis.length === 0
                            text: "No matching emojis"
                            color: Qt.rgba(1, 1, 1, 0.45)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            textFormat: Text.PlainText
                        }
                    }

                    // Subtle whisper-thin footer showing hovered/selected emoji name
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Qt.rgba(1, 1, 1, 0.08)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        spacing: 8

                        Text {
                            text: emojiWin.activeEntry ? emojiWin.activeEntry.e : ""
                            font.pixelSize: 16
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: emojiWin.activeEntry ? emojiWin.activeEntry.n : ""
                            color: Qt.rgba(1, 1, 1, 0.72)
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: emojiWin.filteredEmojis.length + " emojis"
                            color: Qt.rgba(1, 1, 1, 0.40)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }
}
