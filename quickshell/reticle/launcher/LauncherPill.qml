import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "../core"
import "../components"
import "../services"

PanelWindow {
    id: launcherWindow

    property string searchQuery: ""
    property int selectedIndex: 0
    property real openProgress: 0.0

    // Touch DesktopEntries.applications.values eagerly so Quickshell v0.3.2
    // initializes and tracks the native desktop entry catalog immediately.
    readonly property var rawDesktopEntries: DesktopEntries.applications.values

    readonly property bool hotSettingsActive: searchQuery.length > 0 && searchQuery.charAt(0) === ">"
    readonly property string hotSettingsSubQuery: hotSettingsActive ? searchQuery.slice(1) : ""
    readonly property bool showAppResults: !hotSettingsActive

    // Geometry constants
    readonly property int _screenW: (screen && screen.width > 0) ? screen.width : 1920
    readonly property int _screenH: (screen && screen.height > 0) ? screen.height : 1080
    readonly property int pillWidth: Math.min(560, Math.max(320, _screenW - 32))
    readonly property int _normalTopMargin: Math.round(_screenH * 0.22)
    readonly property int _oskTopMargin: Math.max(58, Math.round(_screenH * 0.07))
    readonly property string launcherRectPath: TabletService.runtimeDirPath + "/reticle-launcher-rect.json"
    readonly property int headerHeight: 56
    readonly property int appRowHeight: 52
    readonly property int maxVisibleRows: 6
    readonly property int maxBodyHeight: (maxVisibleRows * appRowHeight) + 12

    // Full valid DesktopEntries catalog: strictly case-insensitive alphabetical when empty;
    // prefix matches -> substring matches -> alphabetical tie-breaker when searching.
    readonly property var filteredApps: {
        if (!showAppResults) {
            return [];
        }

        const entries = rawDesktopEntries || [];
        const q = searchQuery.trim().toLowerCase();
        const scored = [];

        for (let i = 0; i < entries.length; ++i) {
            const entry = entries[i];
            if (!entry || entry.noDisplay || entry.hidden === true || !entry.name || entry.name.length === 0) {
                continue;
            }

            if (q.length === 0) {
                scored.push({ entry: entry, score: 0 });
                continue;
            }

            const name = (entry.name || "").toLowerCase();
            const genericName = (entry.genericName || "").toLowerCase();
            const comment = (entry.comment || "").toLowerCase();
            const rawKw = entry.keywords;
            const keywords = Array.isArray(rawKw)
                ? rawKw.join(" ").toLowerCase()
                : String(rawKw || "").toLowerCase();

            let score = -1;
            if (name === q) {
                score = 0;
            } else if (name.indexOf(q) === 0) {
                score = 1;
            } else if (name.indexOf(" " + q) !== -1 || name.indexOf("-" + q) !== -1) {
                score = 2;
            } else if (name.indexOf(q) !== -1) {
                score = 3;
            } else if (genericName.indexOf(q) === 0) {
                score = 4;
            } else if (genericName.indexOf(q) !== -1) {
                score = 5;
            } else if (keywords.indexOf(q) !== -1) {
                score = 6;
            } else if (comment.indexOf(q) !== -1) {
                score = 7;
            }

            if (score !== -1) {
                scored.push({ entry: entry, score: score });
            }
        }

        scored.sort((a, b) => {
            if (a.score !== b.score) {
                return a.score - b.score;
            }
            return a.entry.name.localeCompare(b.entry.name, undefined, { sensitivity: "base" });
        });

        const out = [];
        for (let j = 0; j < scored.length; ++j) {
            out.push(scored[j].entry);
        }
        return out;
    }

    // Dynamic viewport height capped cleanly at 6 visible rows
    readonly property int targetBodyHeight: {
        if (hotSettingsActive) {
            return hotSettingsLoader.active
                ? Math.min(maxBodyHeight, Math.ceil(hotSettingsLoader.item.implicitHeight))
                : 180;
        }
        if (filteredApps.length === 0) {
            return 56;
        }
        return (Math.min(filteredApps.length, maxVisibleRows) * appRowHeight) + 12;
    }

    property real animatedBodyHeight: targetBodyHeight
    Behavior on animatedBodyHeight {
        NumberAnimation {
            duration: Theme.scaledDuration(200)
            easing.type: Easing.OutCubic
        }
    }

    // Obeys the empty Region {} click-through rule: strictly invisible once closed
    visible: ShellState.launcherOpen || openAnim.running || openProgress > 0.001
    color: "transparent"

    anchors.top: true
    margins.top: TabletService.oskVisible ? _oskTopMargin : _normalTopMargin

    implicitWidth: pillWidth + 24
    implicitHeight: headerHeight + 1 + maxBodyHeight + 28

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.launcherOpen
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    mask: Region {
        id: launcherMask
        item: launcherPill
    }

    // Grab outside clicks strictly while open (mutually exclusive with Control Center & Carousel;
    // keep TouchKeyboardOverlay inside the grab so tapping OSK keys never dismisses the launcher)
    HyprlandFocusGrab {
        id: launcherGrab
        windows: (TabletService.oskWindowRef && TabletService.oskWindowRef.visible)
            ? [launcherWindow, TabletService.oskWindowRef]
            : [launcherWindow]
        active: ShellState.launcherOpen
        onCleared: {
            if (ShellState.launcherOpen) {
                ShellState.closeLauncher();
            }
        }
    }

    function _publishLauncherRect(isOpen) {
        const bodyH = Math.max(targetBodyHeight, launcherPill.height - headerHeight - 1);
        const payload = JSON.stringify({
            open: !!isOpen,
            x: Math.round((_screenW - pillWidth) * 0.5),
            y: Math.round(margins.top + 6),
            width: pillWidth,
            height: Math.round(headerHeight + 1 + bodyH),
            screenW: _screenW,
            screenH: _screenH
        });
        Quickshell.execDetached([
            "sh", "-c",
            "tmp=\"$2.tmp\"; printf '%s\\n' \"$1\" > \"$tmp\" && mv -f \"$tmp\" \"$2\"",
            "_",
            payload,
            launcherRectPath
        ]);
    }

    onTargetBodyHeightChanged: {
        if (ShellState.launcherOpen) {
            _publishLauncherRect(true);
        }
    }

    Component.onCompleted: {
        if (!ShellState.launcherOpen) {
            _publishLauncherRect(false);
        }
    }

    Component.onDestruction: {
        _publishLauncherRect(false);
    }

    function resolveEntryIcon(iconName) {
        if (!iconName || iconName.length === 0) {
            return "";
        }
        if (iconName.indexOf("/") === 0) {
            return "file://" + iconName;
        }
        if (iconName.indexOf("file://") === 0 || iconName.indexOf("image://") === 0) {
            return iconName;
        }
        return Quickshell.iconPath(iconName, true);
    }

    function launchEntry(entry) {
        if (!entry) {
            return;
        }
        ShellState.closeLauncher();
        if (entry.runInTerminal && entry.command && entry.command.length > 0) {
            Quickshell.execDetached(["kitty", "-e"].concat(entry.command));
        } else {
            entry.execute();
        }
    }

    function moveAppSelection(delta) {
        if (filteredApps.length === 0) {
            selectedIndex = 0;
            return;
        }
        selectedIndex = (selectedIndex + delta + filteredApps.length) % filteredApps.length;
        appListView.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    onSearchQueryChanged: {
        selectedIndex = 0;
        if (showAppResults && filteredApps.length > 0) {
            appListView.positionViewAtBeginning();
        }
    }

    NumberAnimation {
        id: openAnim
        target: launcherWindow
        property: "openProgress"
        onFinished: {
            if (!ShellState.launcherOpen) {
                launcherWindow.searchQuery = "";
                searchInput.text = "";
                launcherWindow.selectedIndex = 0;
            }
        }
    }

    Connections {
        target: ShellState

        function onLauncherOpenChanged() {
            openAnim.stop();

            if (ShellState.launcherOpen) {
                launcherWindow.selectedIndex = 0;
                searchInput.text = ShellState.launcherInitialQuery || "";
                launcherWindow.searchQuery = searchInput.text;
                searchInput.cursorPosition = searchInput.text.length;

                if (!launcherWindow.hotSettingsActive && launcherWindow.filteredApps.length > 0) {
                    appListView.positionViewAtBeginning();
                }

                openAnim.to = 1.0;
                openAnim.duration = Theme.scaledDuration(200);
                openAnim.easing.type = Easing.OutCubic;
                openAnim.start();

                searchInput.forceActiveFocus();
                if (TabletService.tabletMode && SettingsService.autoOskEnabled) {
                    TabletService.showOskAuto();
                }
                launcherWindow._publishLauncherRect(true);
            } else {
                searchInput.focus = false;
                launcherWindow._publishLauncherRect(false);
                if (TabletService.oskVisible) {
                    TabletService.hideOsk(false);
                }
                openAnim.to = 0.0;
                openAnim.duration = Theme.scaledDuration(150);
                openAnim.easing.type = Easing.InCubic;
                openAnim.start();
            }
        }

        function onLauncherQueryInjected(query) {
            if (ShellState.launcherOpen) {
                searchInput.text = query;
                launcherWindow.searchQuery = query;
                searchInput.cursorPosition = searchInput.text.length;
                searchInput.forceActiveFocus();
                if (TabletService.tabletMode && SettingsService.autoOskEnabled) {
                    TabletService.showOskAuto();
                }
            }
        }
    }

    Connections {
        target: TabletService
        function onOskVisibleChanged() {
            if (ShellState.launcherOpen) {
                launcherWindow._publishLauncherRect(true);
            }
        }
    }

    // Async LazyLoader for Hot Settings Mode (zero CPU/RAM during normal app search)
    LazyLoader {
        id: hotSettingsLoader
        activeAsync: launcherWindow.visible && launcherWindow.hotSettingsActive
        source: Qt.resolvedUrl("HotSettingsMode.qml")

        onActiveChanged: {
            if (active && item) {
                item.subQuery = launcherWindow.hotSettingsSubQuery;
                item.parent = hotSettingsMount;
                item.anchors.fill = hotSettingsMount;
            }
        }
    }

    Binding {
        when: hotSettingsLoader.active
        target: hotSettingsLoader.active ? hotSettingsLoader.item : null
        property: "subQuery"
        value: launcherWindow.hotSettingsSubQuery
    }

    Connections {
        target: hotSettingsLoader.active ? hotSettingsLoader.item : null
        function onCloseRequested() {
            ShellState.closeLauncher();
        }
    }

    Rectangle {
        id: launcherPill

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(6 - 14 * (1.0 - launcherWindow.openProgress))
        width: launcherWindow.pillWidth
        height: launcherWindow.headerHeight + 1 + Math.ceil(launcherWindow.animatedBodyHeight)

        radius: Math.min(Theme.pillRadius, height / 2)
        color: Theme.shadeBg
        border.width: 1
        border.color: Theme.borderHairline
        clip: true
        antialiasing: true

        opacity: launcherWindow.openProgress
        scale: 0.96 + 0.04 * launcherWindow.openProgress
        transformOrigin: Item.Top

        onXChanged: launcherMask.changed()
        onYChanged: launcherMask.changed()
        onWidthChanged: launcherMask.changed()
        onHeightChanged: launcherMask.changed()

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top search bar (56px)
            Item {
                id: searchHeader
                Layout.fillWidth: true
                implicitHeight: launcherWindow.headerHeight

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 16
                    spacing: 10

                    IconGlyph {
                        glyph: launcherWindow.hotSettingsActive ? "\uf0e7" : "\uf002"
                        color: launcherWindow.hotSettingsActive ? Theme.amber : Theme.textMuted
                        size: Theme.fontMd

                        Behavior on color {
                            ColorAnimation { duration: Theme.animFast }
                        }
                    }

                    Rectangle {
                        visible: launcherWindow.hotSettingsActive
                        implicitWidth: hotBadgeText.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: Theme.accentSurface(Theme.amber, 0.20)
                        border.width: 1
                        border.color: Theme.accentSurface(Theme.amber, 0.55)

                        Text {
                            id: hotBadgeText
                            anchors.centerIn: parent
                            text: "HOT SETTINGS"
                            color: Theme.amber
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            textFormat: Text.PlainText
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: searchInput.text.length === 0
                            text: "Search apps or type '>' for Hot Settings..."
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontMd
                            elide: Text.ElideRight
                            width: parent.width
                            textFormat: Text.PlainText
                        }

                        TextInput {
                            id: searchInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.textPrimary
                            selectionColor: Theme.accentSurface(Theme.connectivity, 0.35)
                            selectedTextColor: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontMd
                            clip: true

                            onTextChanged: launcherWindow.searchQuery = text

                            TapHandler {
                                acceptedDevices: PointerDevice.AllDevices
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: {
                                    searchInput.forceActiveFocus();
                                    if (TabletService.tabletMode && SettingsService.autoOskEnabled) {
                                        TabletService.showOsk();
                                    }
                                }
                            }

                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Escape) {
                                    ShellState.closeLauncher();
                                    event.accepted = true;
                                    return;
                                }

                                if (launcherWindow.hotSettingsActive) {
                                    if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                        if (hotSettingsLoader.active && hotSettingsLoader.item) {
                                            hotSettingsLoader.item.moveDown();
                                        }
                                        event.accepted = true;
                                        return;
                                    }
                                    if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                        if (hotSettingsLoader.active && hotSettingsLoader.item) {
                                            hotSettingsLoader.item.moveUp();
                                        }
                                        event.accepted = true;
                                        return;
                                    }
                                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                        if (hotSettingsLoader.active && hotSettingsLoader.item) {
                                            hotSettingsLoader.item.activateSelected();
                                        }
                                        event.accepted = true;
                                        return;
                                    }
                                    return;
                                }

                                // Desktop Apps mode keyboard navigation
                                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                                    launcherWindow.moveAppSelection(1);
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                                    launcherWindow.moveAppSelection(-1);
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    if (launcherWindow.filteredApps.length > 0
                                        && launcherWindow.selectedIndex >= 0
                                        && launcherWindow.selectedIndex < launcherWindow.filteredApps.length) {
                                        launcherWindow.launchEntry(
                                            launcherWindow.filteredApps[launcherWindow.selectedIndex]
                                        );
                                    }
                                    event.accepted = true;
                                    return;
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: searchInput.text.length === 0
                        implicitWidth: hintChipText.implicitWidth + 12
                        implicitHeight: 22
                        radius: 11
                        color: Theme.tileOffBg
                        border.width: 1
                        border.color: Theme.borderHairline

                        Text {
                            id: hintChipText
                            anchors.centerIn: parent
                            text: "> settings"
                            color: Theme.textMuted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                searchInput.text = ">";
                                searchInput.cursorPosition = 1;
                                searchInput.forceActiveFocus();
                            }
                        }
                    }

                    IconGlyph {
                        visible: searchInput.text.length > 0
                        glyph: "\uf00d"
                        color: clearQueryArea.containsMouse ? Theme.textPrimary : Theme.textMuted
                        size: Theme.fontSm

                        MouseArea {
                            id: clearQueryArea
                            anchors.fill: parent
                            anchors.margins: -6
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

            // Hairline divider
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.borderHairline
            }

            // Dynamic scrollable results body (capped at 6 visible rows)
            Item {
                id: resultsBody
                Layout.fillWidth: true
                Layout.preferredHeight: Math.ceil(launcherWindow.animatedBodyHeight)
                implicitHeight: Math.ceil(launcherWindow.animatedBodyHeight)
                clip: true

                ListView {
                    id: appListView
                    visible: launcherWindow.showAppResults && launcherWindow.filteredApps.length > 0
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    anchors.topMargin: 6
                    anchors.bottomMargin: 6
                    clip: true
                    spacing: 0
                    interactive: true
                    boundsBehavior: Flickable.StopAtBounds
                    currentIndex: launcherWindow.selectedIndex
                    model: launcherWindow.filteredApps

                    delegate: Item {
                        id: appRow
                        required property var modelData
                        required property int index

                        readonly property bool selected: launcherWindow.selectedIndex === index
                        readonly property string resolvedIcon: launcherWindow.resolveEntryIcon(modelData.icon)
                        readonly property string descText: modelData.comment || modelData.genericName || ""

                        width: appListView.width
                        height: launcherWindow.appRowHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            radius: 14
                            color: appRow.selected
                                ? Theme.accentSurface(Theme.connectivity, 0.18)
                                : (rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                            border.width: 1
                            border.color: appRow.selected
                                ? Theme.accentSurface(Theme.connectivity, 0.45)
                                : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 12
                                spacing: 12

                                Item {
                                    width: 32
                                    height: 32

                                    IconImage {
                                        id: appIconImg
                                        anchors.centerIn: parent
                                        visible: appRow.resolvedIcon.length > 0 && status !== Image.Error
                                        source: appRow.resolvedIcon
                                        implicitSize: 28
                                        mipmap: true
                                        asynchronous: true
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: !appIconImg.visible
                                        radius: 10
                                        color: Theme.bgPill
                                        border.width: 1
                                        border.color: Theme.borderHairline

                                        IconGlyph {
                                            anchors.centerIn: parent
                                            glyph: "\uf40e"
                                            color: appRow.selected ? Theme.connectivity : Theme.textMuted
                                            size: Theme.fontMd
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: appRow.modelData.name
                                        color: Theme.textPrimary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontSm
                                        font.weight: appRow.selected ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: appRow.descText.length > 0
                                        text: appRow.descText
                                        color: Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.fontXs
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }
                                }

                                IconGlyph {
                                    visible: appRow.selected
                                    glyph: "\uf061"
                                    color: Theme.connectivity
                                    size: Theme.fontXs
                                }
                            }

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onPositionChanged: launcherWindow.selectedIndex = appRow.index
                                onClicked: launcherWindow.launchEntry(appRow.modelData)
                            }
                        }
                    }
                }

                // Pure-QML scroll thumb when app catalog exceeds 6 visible rows
                Rectangle {
                    visible: launcherWindow.showAppResults
                        && appListView.contentHeight > appListView.height + 1
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    width: 3
                    radius: 2
                    y: Math.round(6 + appListView.visibleArea.yPosition * (parent.height - 12))
                    height: Math.max(24, Math.round(appListView.visibleArea.heightRatio * (parent.height - 12)))
                    color: Qt.rgba(1, 1, 1, 0.24)
                }

                // Empty app search fallback
                Text {
                    anchors.centerIn: parent
                    visible: launcherWindow.showAppResults && launcherWindow.filteredApps.length === 0
                    text: "No applications matching \"" + launcherWindow.searchQuery.trim() + "\""
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    textFormat: Text.PlainText
                }

                // Mount point for async LazyLoaded HotSettingsMode
                Item {
                    id: hotSettingsMount
                    anchors.fill: parent
                    visible: launcherWindow.hotSettingsActive

                    Text {
                        anchors.centerIn: parent
                        visible: launcherWindow.hotSettingsActive && !hotSettingsLoader.active
                        text: "Loading Hot Settings..."
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
