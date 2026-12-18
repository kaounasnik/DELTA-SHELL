import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"
import "../services"

PanelWindow {
    id: carouselWindow

    property real openProgress: 0.0
    property bool autoApplyArmed: false
    property bool syncedOnOpen: false
    property real wheelAccum: 0

    readonly property int screenW: (screen && screen.width > 0) ? screen.width : 1920
    readonly property int screenH: (screen && screen.height > 0) ? screen.height : 1080
    readonly property int pillWidth: Math.min(Math.max(580, screenW - 80), 920)
    readonly property int pillHeight: 296
    readonly property int cardSlotWidth: 272

    readonly property var wallItems: {
        const items = [{
            isTouchGrid: true,
            path: "__touchgrid__",
            name: "Interactive: TouchGrid",
            isGif: false,
            isStock: true
        }];
        const list = WallpaperService.wallpapers;
        if (Array.isArray(list)) {
            for (let i = 0; i < list.length; ++i) {
                items.push(list[i]);
            }
        }
        return items;
    }
    readonly property int wallCount: wallItems.length

    // Obeys the empty Region {} click-through rule: strictly invisible once closed
    visible: ShellState.wallpaperCarouselOpen || openAnim.running || openProgress > 0.001
    color: "transparent"

    anchors.top: true
    margins.top: Math.max(80, Math.round((screenH - implicitHeight) * 0.52))

    implicitWidth: pillWidth + 24
    implicitHeight: pillHeight + 28

    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "reticle-wallpaper-carousel"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.wallpaperCarouselOpen
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    mask: Region {
        id: carouselMask
        item: carouselPill
    }

    HyprlandFocusGrab {
        id: carouselGrab
        windows: [carouselWindow]
        active: ShellState.wallpaperCarouselOpen
        onCleared: {
            if (ShellState.wallpaperCarouselOpen) {
                ShellState.closeWallpaperCarousel();
            }
        }
    }

    function indexForCurrentWallpaper() {
        const list = wallItems;
        if (WallpaperService.isTouchGrid) {
            return 0;
        }
        const curr = WallpaperService.wallpaperPath;
        if (!curr || curr.length === 0 || !Array.isArray(list)) {
            return (Array.isArray(list) && list.length > 1) ? 1 : 0;
        }
        for (let i = 1; i < list.length; ++i) {
            if (list[i].path === curr) {
                return i;
            }
        }
        return list.length > 1 ? 1 : 0;
    }

    function syncInitialSelection() {
        const list = wallItems;
        if (!Array.isArray(list) || list.length === 0) {
            return;
        }

        autoApplyArmed = false;
        const idx = indexForCurrentWallpaper();
        carouselList.currentIndex = idx;
        carouselList.positionViewAtIndex(idx, ListView.Center);
        syncedOnOpen = true;
        autoApplyArmed = true;

        if (!WallpaperService.isTouchGrid && WallpaperService.wallpaperPath.length === 0 && list.length > 1 && !list[idx].isTouchGrid) {
            WallpaperService.setWallpaper(list[idx].path, true);
        }
    }

    function stepBy(delta) {
        const count = wallCount;
        if (count === 0) {
            return;
        }
        const nextIdx = Math.max(0, Math.min(count - 1, carouselList.currentIndex + delta));
        if (nextIdx !== carouselList.currentIndex) {
            carouselList.currentIndex = nextIdx;
        }
    }

    NumberAnimation {
        id: openAnim
        target: carouselWindow
        property: "openProgress"
    }

    function _handleOpenStateChanged() {
        openAnim.stop();

        if (ShellState.wallpaperCarouselOpen) {
            WallpaperService.ensureCatalogReady();
            carouselWindow.wheelAccum = 0;
            carouselWindow.syncedOnOpen = false;
            carouselWindow.syncInitialSelection();

            openAnim.to = 1.0;
            openAnim.duration = Theme.scaledDuration(180);
            openAnim.easing.type = Easing.OutCubic;
            openAnim.start();

            keyScope.forceActiveFocus();
        } else {
            carouselWindow.autoApplyArmed = false;
            carouselWindow.wheelAccum = 0;

            openAnim.to = 0.0;
            openAnim.duration = Theme.scaledDuration(130);
            openAnim.easing.type = Easing.InCubic;
            openAnim.start();
        }
    }

    Component.onCompleted: {
        if (ShellState.wallpaperCarouselOpen) {
            _handleOpenStateChanged();
        }
    }

    Connections {
        target: ShellState

        function onWallpaperCarouselOpenChanged() {
            carouselWindow._handleOpenStateChanged();
        }
    }

    Connections {
        target: WallpaperService

        function onWallpapersChanged() {
            if (ShellState.wallpaperCarouselOpen && !carouselWindow.syncedOnOpen) {
                carouselWindow.syncInitialSelection();
            }
        }
    }

    Rectangle {
        id: carouselPill

        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        width: carouselWindow.pillWidth
        height: carouselWindow.pillHeight

        radius: Theme.pillRadius
        color: Theme.shadeBg
        border.width: 1
        border.color: Theme.shadeBorder
        clip: true
        antialiasing: true

        opacity: carouselWindow.openProgress
        scale: 0.96 + 0.04 * carouselWindow.openProgress
        transformOrigin: Item.Center
        transform: Translate {
            y: Math.round(12 * (1.0 - carouselWindow.openProgress))
        }

        onXChanged: carouselMask.changed()
        onWidthChanged: carouselMask.changed()
        onHeightChanged: carouselMask.changed()

        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape
                    || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter) {
                    ShellState.closeWallpaperCarousel();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Left || event.key === Qt.Key_H) {
                    carouselWindow.stepBy(-1);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Right || event.key === Qt.Key_L) {
                    carouselWindow.stepBy(1);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Home && carouselWindow.wallCount > 0) {
                    carouselList.currentIndex = 0;
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_End && carouselWindow.wallCount > 0) {
                    carouselList.currentIndex = carouselWindow.wallCount - 1;
                    event.accepted = true;
                    return;
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 10

                // Quiet Apple-style header row (zero tutorial chrome, zero colored borders)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "Wallpapers"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontMd
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    // Neutral frosted count capsule
                    Rectangle {
                        visible: carouselWindow.wallCount > 0
                        Layout.preferredWidth: countBadgeText.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.10)

                        Text {
                            id: countBadgeText
                            anchors.centerIn: parent
                            text: (carouselList.currentIndex + 1) + " / " + carouselWindow.wallCount
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Text {
                        visible: carouselWindow.wallCount > 0
                            && carouselList.currentIndex >= 0
                            && carouselList.currentIndex < carouselWindow.wallCount
                        text: {
                            const item = carouselWindow.wallItems[carouselList.currentIndex];
                            if (!item) return "";
                            if (item.isTouchGrid) return "Interactive · Live";
                            const tag = item.isStock ? "Stock" : "Library";
                            return item.isGif ? (tag + " · Animated GIF") : tag;
                        }
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                // Whisper-thin divider
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Qt.rgba(1, 1, 1, 0.08)
                }

                // Horizontal centered wallpaper carousel
                Item {
                    id: carouselStage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    WheelHandler {
                        id: wheelStepper
                        acceptedDevices: PointerDevice.AllDevices
                        onWheel: event => {
                            const delta = (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y))
                                ? event.angleDelta.x
                                : event.angleDelta.y;
                            if (delta === 0) {
                                return;
                            }
                            carouselWindow.wheelAccum += delta;
                            if (carouselWindow.wheelAccum <= -120) {
                                carouselWindow.stepBy(1);
                                carouselWindow.wheelAccum = 0;
                            } else if (carouselWindow.wheelAccum >= 120) {
                                carouselWindow.stepBy(-1);
                                carouselWindow.wheelAccum = 0;
                            }
                        }
                    }

                    ListView {
                        id: carouselList
                        visible: carouselWindow.wallCount > 0
                        anchors.fill: parent
                        orientation: ListView.Horizontal
                        spacing: 12
                        clip: true
                        interactive: false
                        keyNavigationEnabled: false
                        boundsBehavior: Flickable.StopAtBounds

                        preferredHighlightBegin: Math.max(0, Math.round((width - carouselWindow.cardSlotWidth) / 2))
                        preferredHighlightEnd: preferredHighlightBegin + carouselWindow.cardSlotWidth
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        highlightMoveDuration: Theme.scaledDuration(220)
                        highlightMoveVelocity: -1

                        model: carouselWindow.wallItems

                        onCurrentIndexChanged: {
                            if (!carouselWindow.autoApplyArmed || !ShellState.wallpaperCarouselOpen) {
                                return;
                            }
                            const list = carouselWindow.wallItems;
                            if (Array.isArray(list) && currentIndex >= 0 && currentIndex < list.length) {
                                const entry = list[currentIndex];
                                if (entry && entry.isTouchGrid) {
                                    WallpaperService.activateTouchGrid();
                                } else if (entry && entry.path) {
                                    WallpaperService.setWallpaper(entry.path, true);
                                }
                            }
                        }

                        delegate: Item {
                            id: cardItem
                            required property var modelData
                            required property int index

                            readonly property bool isTouchGrid: modelData.isTouchGrid === true
                            readonly property bool isCurrent: carouselList.currentIndex === index
                            readonly property bool isApplied: isTouchGrid
                                ? WallpaperService.isTouchGrid
                                : (!WallpaperService.isTouchGrid && WallpaperService.wallpaperPath === modelData.path)
                            readonly property bool isGif: !isTouchGrid && modelData.isGif === true
                            readonly property bool isStock: modelData.isStock === true
                            readonly property string thumbUrl: {
                                if (isTouchGrid) return "";
                                const _rev = WallpaperService.thumbnailRevision;
                                return WallpaperService.thumbnailUrlFor(modelData.path);
                            }

                            width: carouselWindow.cardSlotWidth
                            height: carouselList.height
                            z: isCurrent ? 2 : 1

                            Item {
                                id: cardTransform
                                anchors.centerIn: parent
                                width: parent.width
                                height: 212

                                scale: cardItem.isCurrent ? 1.0 : 0.88
                                opacity: cardItem.isCurrent ? 1.0 : 0.56

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(220)
                                        easing.type: Easing.OutExpo
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(180)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    // Concentric 16:9 thumbnail frame
                                    Rectangle {
                                        id: thumbBox
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 162
                                        radius: 14
                                        color: Theme.bgPill
                                        clip: true
                                        antialiasing: true
                                        border.width: cardItem.isCurrent ? 2 : 1
                                        border.color: {
                                            if (cardItem.isCurrent) return Theme.systemAccent;
                                            return cardArea.containsMouse
                                                ? Qt.rgba(1, 1, 1, 0.24)
                                                : Qt.rgba(1, 1, 1, 0.09);
                                        }

                                        Behavior on border.color {
                                            ColorAnimation { duration: Theme.animFast }
                                        }

                                        // Live TouchGrid mini-preview (index 0)
                                        Loader {
                                            id: touchGridLoader
                                            active: cardItem.isTouchGrid
                                            anchors.fill: parent
                                            anchors.margins: cardItem.isCurrent ? 2 : 1
                                            sourceComponent: TouchGridWallpaper {
                                                spacing: 14
                                                dotSize: 2.6
                                                radius: 68
                                                baseOpacity: WallpaperService.touchGridBaseOpacity
                                                ripplesEnabled: WallpaperService.touchGridRipplesEnabled
                                                hoverReactive: WallpaperService.touchGridHoverReactive
                                                reduceMotion: SettingsService.reduceMotion
                                                styleId: WallpaperService.touchGridStyleId
                                                darkMode: ThemeEngineService.themeMode !== "light"
                                                interactive: false
                                                preventPointerStealing: false
                                                activeWindow: ShellState.wallpaperCarouselOpen && carouselWindow.visible
                                            }
                                        }

                                        // Cached 320x180 static PNG thumbnail (zero QML GIF decoding)
                                        Image {
                                            visible: !cardItem.isTouchGrid
                                            anchors.fill: parent
                                            anchors.margins: cardItem.isCurrent ? 2 : 1
                                            source: cardItem.thumbUrl
                                            asynchronous: true
                                            cache: true
                                            smooth: true
                                            mipmap: true
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize: Qt.size(320, 180)
                                        }

                                        // Subtle LIVE pill badge on TouchGrid item
                                        Rectangle {
                                            visible: cardItem.isTouchGrid
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 8
                                            width: liveBadgeRow.implicitWidth + 12
                                            height: 18
                                            radius: height / 2
                                            color: Qt.rgba(0, 0, 0, 0.72)

                                            Row {
                                                id: liveBadgeRow
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Rectangle {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 5
                                                    height: 5
                                                    radius: 2.5
                                                    color: Theme.systemAccent
                                                }

                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: "LIVE"
                                                    color: "#FFFFFF"
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                    textFormat: Text.PlainText
                                                }
                                            }
                                        }

                                        // Clean frosted pill GIF badge on animated items
                                        Rectangle {
                                            visible: cardItem.isGif
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 8
                                            width: gifBadgeLabel.implicitWidth + 12
                                            height: 18
                                            radius: height / 2
                                            color: Qt.rgba(0, 0, 0, 0.72)
                                            border.width: 1
                                            border.color: Qt.rgba(1, 1, 1, 0.14)

                                            Text {
                                                id: gifBadgeLabel
                                                anchors.centerIn: parent
                                                text: "GIF"
                                                color: "#FFFFFF"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        // Solid Apple fill check badge for active wallpaper
                                        Rectangle {
                                            visible: cardItem.isApplied
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 8
                                            width: 20
                                            height: 20
                                            radius: 10
                                            color: Theme.systemAccent

                                            IconGlyph {
                                                anchors.centerIn: parent
                                                glyph: "\uf00c"
                                                color: Theme.dynamicAccentText
                                                size: 10
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: cardItem.modelData.name
                                        color: cardItem.isCurrent ? Theme.textPrimary : Theme.textMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: cardItem.isCurrent ? Theme.fontSm : Theme.fontXs
                                        font.weight: cardItem.isCurrent ? Font.Medium : Font.Normal
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideMiddle
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    id: cardArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: mouse => {
                                        if (cardItem.isTouchGrid && touchGridLoader.item) {
                                            const pt = cardArea.mapToItem(touchGridLoader.item, mouse.x, mouse.y);
                                            touchGridLoader.item._beginPointer("carousel", pt.x, pt.y);
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (cardItem.isTouchGrid && touchGridLoader.item) {
                                            const pt = cardArea.mapToItem(touchGridLoader.item, mouse.x, mouse.y);
                                            if (pressed) {
                                                touchGridLoader.item._movePointer("carousel", pt.x, pt.y);
                                            } else {
                                                touchGridLoader.item._updateHover(pt.x, pt.y);
                                            }
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (cardItem.isTouchGrid && touchGridLoader.item) {
                                            const pt = cardArea.mapToItem(touchGridLoader.item, mouse.x, mouse.y);
                                            touchGridLoader.item._endPointer("carousel", pt.x, pt.y, true);
                                        }
                                    }
                                    onExited: {
                                        if (cardItem.isTouchGrid && touchGridLoader.item) {
                                            touchGridLoader.item._releaseHover();
                                        }
                                    }
                                    onClicked: {
                                        if (carouselList.currentIndex === cardItem.index) {
                                            if (cardItem.isTouchGrid) {
                                                WallpaperService.activateTouchGrid();
                                            } else {
                                                WallpaperService.setWallpaper(cardItem.modelData.path, true);
                                            }
                                        } else {
                                            carouselList.currentIndex = cardItem.index;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Empty / scanning state
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: carouselWindow.wallCount === 0
                        spacing: 6

                        IconGlyph {
                            Layout.alignment: Qt.AlignHCenter
                            glyph: WallpaperService.scanning ? "\uf110" : "\uf03e"
                            color: Theme.textMuted
                            size: Theme.fontLg
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: WallpaperService.scanning
                                ? "Scanning wallpapers..."
                                : "No wallpapers found in " + Settings.wallpaperDir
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
}
