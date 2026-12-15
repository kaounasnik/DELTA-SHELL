import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../core"
import "../components"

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

    readonly property int wallCount: ShellState.wallpaperList.length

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
        const list = ShellState.wallpaperList;
        const curr = ShellState.currentWallpaper;
        if (!curr || curr.length === 0) {
            return 0;
        }
        for (let i = 0; i < list.length; ++i) {
            if (list[i].filePath === curr) {
                return i;
            }
        }
        return 0;
    }

    function syncInitialSelection() {
        const list = ShellState.wallpaperList;
        if (list.length === 0) {
            return;
        }

        autoApplyArmed = false;
        const idx = indexForCurrentWallpaper();
        carouselList.currentIndex = idx;
        carouselList.positionViewAtIndex(idx, ListView.Center);
        syncedOnOpen = true;
        autoApplyArmed = true;

        // If no wallpaper was applied yet, live-preview the first item right away
        if (ShellState.currentWallpaper.length === 0) {
            ShellState.setWallpaper(list[idx].filePath);
        }
    }

    function stepBy(delta) {
        const count = ShellState.wallpaperList.length;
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

    Connections {
        target: ShellState

        function onWallpaperCarouselOpenChanged() {
            openAnim.stop();

            if (ShellState.wallpaperCarouselOpen) {
                carouselWindow.wheelAccum = 0;
                carouselWindow.syncedOnOpen = false;
                carouselWindow.syncInitialSelection();

                openAnim.to = 1.0;
                openAnim.duration = Theme.scaledDuration(200);
                openAnim.easing.type = Easing.OutCubic;
                openAnim.start();

                keyScope.forceActiveFocus();
            } else {
                carouselWindow.autoApplyArmed = false;
                carouselWindow.wheelAccum = 0;

                openAnim.to = 0.0;
                openAnim.duration = Theme.scaledDuration(150);
                openAnim.easing.type = Easing.InCubic;
                openAnim.start();
            }
        }

        function onWallpaperListChanged() {
            if (ShellState.wallpaperCarouselOpen && !carouselWindow.syncedOnOpen) {
                carouselWindow.syncInitialSelection();
            }
        }
    }

    Rectangle {
        id: carouselPill

        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(14 + 14 * (1.0 - carouselWindow.openProgress))
        width: carouselWindow.pillWidth
        height: carouselWindow.pillHeight

        radius: Theme.pillRadius
        color: Theme.shadeBg
        border.width: 1
        border.color: Theme.borderHairline
        clip: true
        antialiasing: true

        opacity: carouselWindow.openProgress
        scale: 0.95 + 0.05 * carouselWindow.openProgress
        transformOrigin: Item.Center

        onXChanged: carouselMask.changed()
        onYChanged: carouselMask.changed()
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
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 10

                // Compact top bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    IconGlyph {
                        glyph: "\uf03e"
                        color: Theme.amber
                        size: Theme.fontSm
                    }

                    Text {
                        text: "WALLPAPERS"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        visible: carouselWindow.wallCount > 0
                        implicitWidth: countBadgeText.implicitWidth + 12
                        implicitHeight: 20
                        radius: 10
                        color: Theme.accentSurface(Theme.amber, 0.18)
                        border.width: 1
                        border.color: Theme.accentSurface(Theme.amber, 0.45)

                        Text {
                            id: countBadgeText
                            anchors.centerIn: parent
                            text: (carouselList.currentIndex + 1) + " / " + carouselWindow.wallCount
                            color: Theme.amber
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            textFormat: Text.PlainText
                        }
                    }

                    Text {
                        visible: ShellState.wallpaperSourceDir.length > 0
                        Layout.fillWidth: true
                        text: ShellState.wallpaperSourceDir
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        elide: Text.ElideMiddle
                        textFormat: Text.PlainText
                    }

                    Item {
                        visible: ShellState.wallpaperSourceDir.length === 0
                        Layout.fillWidth: true
                    }

                    Text {
                        text: "←/→ or scroll · Enter/Esc done"
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        textFormat: Text.PlainText
                    }
                }

                // Hairline separator
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.borderHairline
                }

                // Horizontal Caelestia-style centered carousel
                Item {
                    id: carouselStage
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    // Mouse wheel & horizontal trackpad stepping mapped cleanly to currentIndex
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

                        // Smoothly center the focused card inside the viewport
                        preferredHighlightBegin: Math.max(0, Math.round((width - carouselWindow.cardSlotWidth) / 2))
                        preferredHighlightEnd: preferredHighlightBegin + carouselWindow.cardSlotWidth
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        highlightMoveDuration: Theme.scaledDuration(220)
                        highlightMoveVelocity: -1

                        model: ShellState.wallpaperList

                        // Auto-apply live the instant focus changes
                        onCurrentIndexChanged: {
                            if (!carouselWindow.autoApplyArmed || !ShellState.wallpaperCarouselOpen) {
                                return;
                            }
                            const list = ShellState.wallpaperList;
                            if (currentIndex >= 0 && currentIndex < list.length) {
                                ShellState.setWallpaper(list[currentIndex].filePath);
                            }
                        }

                        delegate: Item {
                            id: cardItem
                            required property var modelData
                            required property int index

                            readonly property bool isCurrent: carouselList.currentIndex === index
                            readonly property bool isApplied: ShellState.currentWallpaper === modelData.filePath

                            width: carouselWindow.cardSlotWidth
                            height: carouselList.height
                            z: isCurrent ? 2 : 1

                            Item {
                                id: cardTransform
                                anchors.centerIn: parent
                                width: parent.width
                                height: 212

                                scale: cardItem.isCurrent ? 1.0 : 0.86
                                opacity: cardItem.isCurrent ? 1.0 : 0.56

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(220)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.scaledDuration(200)
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    // Rounded 16:9 thumbnail frame
                                    Rectangle {
                                        id: thumbBox
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 162
                                        radius: 16
                                        color: Theme.bgPill
                                        clip: true
                                        antialiasing: true
                                        border.width: cardItem.isCurrent ? 2 : 1
                                        border.color: {
                                            if (cardItem.isCurrent) return Theme.amber;
                                            if (cardItem.isApplied) return Theme.positive;
                                            return cardArea.containsMouse ? Qt.rgba(1, 1, 1, 0.35) : Theme.borderHairline;
                                        }

                                        Behavior on border.color {
                                            ColorAnimation { duration: Theme.animFast }
                                        }

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: cardItem.isCurrent ? 2 : 1
                                            source: cardItem.modelData.fileUrl
                                            asynchronous: true
                                            cache: true
                                            smooth: true
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize: Qt.size(480, 270)
                                        }

                                        // Applied indicator dot
                                        Rectangle {
                                            visible: cardItem.isApplied
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 8
                                            width: 20
                                            height: 20
                                            radius: 10
                                            color: Theme.bgPill
                                            border.width: 1
                                            border.color: Theme.positive

                                            IconGlyph {
                                                anchors.centerIn: parent
                                                glyph: "\uf00c"
                                                color: Theme.positive
                                                size: 10
                                            }
                                        }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: cardItem.modelData.fileName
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
                                    onClicked: {
                                        if (carouselList.currentIndex === cardItem.index) {
                                            ShellState.setWallpaper(cardItem.modelData.filePath);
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
                            glyph: ShellState.wallpapersScanning ? "\uf110" : "\uf03e"
                            color: Theme.textMuted
                            size: Theme.fontLg
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: ShellState.wallpapersScanning
                                ? "Scanning wallpapers..."
                                : "No wallpapers found in " + Settings.wallpaperDir + " or /usr/share/wallpapers"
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
