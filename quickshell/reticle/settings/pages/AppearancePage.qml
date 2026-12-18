import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Dialogs
import Quickshell
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null
    property var hostWindowRef: null

    // Staged target scale (independent of active QT_SCALE_FACTOR until user clicks Apply & Reload Shell)
    property real stagedScale: SettingsService.activeUiScale
    property string hexDraft: ThemeEngineService.manualAccent

    readonly property bool previewActive: SettingsService.windowOpen
        && SettingsService.activeCategoryId === "appearance"

    readonly property var presetScales: [1.0, 1.15, 1.25, 1.35, 1.5]
    readonly property bool isOneXMonitor: SettingsService.monitorInfoLoaded && SettingsService.monitorScale <= 1.05
    readonly property bool hasStagedChange: Math.abs(stagedScale - SettingsService.activeUiScale) >= 0.005
    readonly property bool isAtDefaultScale: Math.abs(stagedScale - 1.0) < 0.005
    readonly property bool activeIsNonDefault: Math.abs(SettingsService.activeUiScale - 1.0) >= 0.005
    readonly property bool hasCustomFonts: SettingsService.uiFont.length > 0 || SettingsService.monoFont.length > 0

    readonly property var curatedAccents: [
        { hex: "#0A84FF", name: "Cobalt" },
        { hex: "#32ADE6", name: "Tactical Cyan" },
        { hex: "#30D158", name: "Radar Emerald" },
        { hex: "#FF9F0A", name: "Ballistic Amber" },
        { hex: "#FF453A", name: "Crimson" },
        { hex: "#98989D", name: "Titanium" }
    ]

    readonly property var themeModeOptions: [
        { value: "dark", label: "Dark" },
        { value: "light", label: "Light" }
    ]

    readonly property var uiFontOptions: {
        const out = [{ value: "", label: "System Default" }];
        const cur = SettingsService.uiFont;
        let seenCur = (cur.length === 0);
        const list = SettingsService.availableSansFonts || [];
        for (let i = 0; i < list.length; ++i) {
            const f = String(list[i] || "").trim();
            if (f.length === 0) continue;
            if (f === cur) seenCur = true;
            out.push({ value: f, label: f });
        }
        if (!seenCur && cur.length > 0) {
            out.splice(1, 0, { value: cur, label: cur });
        }
        return out;
    }

    readonly property var monoFontOptions: {
        const out = [{ value: "", label: "System Default" }];
        const cur = SettingsService.monoFont;
        let seenCur = (cur.length === 0);
        const list = SettingsService.availableMonoFonts || [];
        for (let i = 0; i < list.length; ++i) {
            const f = String(list[i] || "").trim();
            if (f.length === 0) continue;
            if (f === cur) seenCur = true;
            out.push({ value: f, label: f });
        }
        if (!seenCur && cur.length > 0) {
            out.splice(1, 0, { value: cur, label: cur });
        }
        return out;
    }

    readonly property var touchGridStyles: [
        { id: "standard", label: "Standard", hex: "#FF0000" },
        { id: "sky", label: "Sky", hex: "#2E8BFF" },
        { id: "lilac", label: "Lilac", hex: "#FF005C" },
        { id: "sage", label: "Sage", hex: "#00C4A7" },
        { id: "butter", label: "Butter", hex: "#FFC21A" },
        { id: "mono", label: "Mono", hex: ThemeEngineService.themeMode === "light" ? "#121212" : "#F5F5F7" }
    ]

    readonly property var wallpaperCarouselItems: {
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

    readonly property string activeTouchGridStyleLabel: {
        const sid = WallpaperService.touchGridStyleId;
        for (let i = 0; i < touchGridStyles.length; ++i) {
            if (touchGridStyles[i].id === sid) {
                return touchGridStyles[i].label;
            }
        }
        return sid === "dynamic" ? "Dynamic" : "Standard";
    }

    readonly property string paletteSourceBadge: {
        if (ThemeEngineService.extracting) return "Extracting...";
        if (!ThemeEngineService.dynamicThemeEnabled) return "Manual";
        const src = String(ThemeEngineService.paletteSource || "").toLowerCase();
        if (src.indexOf("touchgrid") !== -1) return "TouchGrid";
        if (src.indexOf("matugen") !== -1) return "Matugen";
        return "Fallback";
    }

    readonly property string activeWallpaperLabel: {
        if (WallpaperService.isTouchGrid) return "TouchGrid";
        const p = WallpaperService.wallpaperPath;
        if (!p || p.length === 0) return "None";
        return WallpaperService.baseName(p);
    }

    function formatMonitorScale(sc) {
        const n = Number(sc);
        if (isNaN(n) || !isFinite(n) || n <= 0) {
            return "1.0×";
        }
        const fixed = n.toFixed(2);
        if (fixed.endsWith("00")) {
            return n.toFixed(1) + "×";
        }
        if (fixed.endsWith("0")) {
            return fixed.slice(0, -1) + "×";
        }
        return fixed + "×";
    }

    function setStagedScale(rawVal) {
        stagedScale = Settings.snapUiScale(rawVal, 1.0);
    }

    function applyManualAccent(rawHex) {
        let s = String(rawHex || "").trim().toUpperCase();
        if (s.length === 6 && /^[0-9A-F]{6}$/.test(s)) {
            s = "#" + s;
        }
        if (!/^#[0-9A-F]{6}$/.test(s)) {
            return false;
        }
        hexDraft = s;
        if (ThemeEngineService.dynamicThemeEnabled) {
            ThemeEngineService.setDynamicThemeEnabled(false);
        }
        return ThemeEngineService.setManualAccent(s);
    }

    Layout.fillWidth: true
    spacing: 20

    Component.onCompleted: {
        stagedScale = SettingsService.activeUiScale;
        hexDraft = ThemeEngineService.manualAccent;
        SettingsService.refreshMonitorInfo();
        if (ScreensaverService.screensavers.length === 0) {
            ScreensaverService.scanScreensavers();
        }
        if (SettingsService.availableSansFonts.length === 0 && SettingsService.availableMonoFonts.length === 0) {
            SettingsService.refreshFonts();
        }
    }

    FileDialog {
        id: screensaverFileDialog
        title: "Add Custom Screensaver"
        nameFilters: [
            "Screensavers (*.qml *.mp4 *.webm *.gif *.png *.jpg *.jpeg)",
            "QML Plugins (*.qml)",
            "Videos (*.mp4 *.webm)",
            "Animated GIFs (*.gif)",
            "Images (*.png *.jpg *.jpeg)",
            "All files (*)"
        ]
        onAccepted: {
            ScreensaverService.importScreensaver(selectedFile);
        }
    }

    Connections {
        target: ThemeEngineService
        function onManualAccentChanged() {
            if (!hexInput.activeFocus) {
                page.hexDraft = ThemeEngineService.manualAccent;
            }
        }
    }

    // =========================================================================
    // GROUP 0: SYSTEM THEME (DARK / LIGHT)
    // =========================================================================
    SettingsGroup {
        title: "System Theme"

        SettingsRow {
            title: "System Theme"
            subtitle: "Applies system-wide across Reticle, Qt/Dolphin, GTK, and portals with dynamic wallpaper accents."
            settingKey: "appearance-theme-mode"
            isLastInGroup: true

            SettingsSegmentedControl {
                options: page.themeModeOptions
                currentValue: ThemeEngineService.themeMode
                segmentMinWidth: 78
                onSelected: val => ThemeEngineService.setThemeMode(val)
            }
        }
    }

    // =========================================================================
    // GROUP 1: WALLPAPER & PLAYABLE GIFs
    // =========================================================================
    SettingsGroup {
        title: "Wallpaper & Playable GIFs"
        footerText: "Drop .png, .jpg, .webp, or animated .gif files into ~/Pictures/Wallpapers. Thumbnails are cached as static PNGs for zero-jank browsing."

        headerAction: RowLayout {
            spacing: 6

            // Active wallpaper filename badge
            Rectangle {
                Layout.preferredWidth: Math.min(180, wpActiveNameTxt.implicitWidth + 14)
                Layout.preferredHeight: 24
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.075)
                antialiasing: true

                Text {
                    id: wpActiveNameTxt
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    text: page.activeWallpaperLabel
                    color: Qt.rgba(1, 1, 1, 0.72)
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    elide: Text.ElideMiddle
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                }
            }

            SettingsPillButton {
                label: "Open Folder"
                onTriggered: {
                    const targetDir = WallpaperService.userDir || Settings.resolvedWallpaperDir;
                    Quickshell.execDetached(["xdg-open", targetDir]);
                }
            }

            SettingsPillButton {
                label: WallpaperService.scanning ? "Scanning..." : "Refresh"
                onTriggered: WallpaperService.scanWallpapers()
            }
        }

        Item {
            id: wallpaperGalleryRow
            property bool isLastInGroup: true
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "appearance-wallpaper"
            readonly property int cols: 3
            readonly property int gridGap: 10
            readonly property real innerWidth: Math.max(180, width - 28)
            readonly property int tileW: Math.max(80, Math.floor((innerWidth - gridGap * (cols - 1)) / cols))
            readonly property int tileH: Math.max(54, Math.round(tileW * 0.60))

            Layout.fillWidth: true
            implicitHeight: galleryContentCol.implicitHeight + 28

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: wallpaperGalleryRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: galleryContentCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 12

                // Horizontal Wallpaper Carousel with Interactive: TouchGrid as Item 0
                Item {
                    id: wpCarouselWrap
                    Layout.fillWidth: true
                    Layout.preferredHeight: 124

                    WheelHandler {
                        acceptedDevices: PointerDevice.AllDevices
                        onWheel: event => {
                            const delta = (Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y))
                                ? event.angleDelta.x
                                : event.angleDelta.y;
                            if (delta === 0) return;
                            const maxX = Math.max(0, wpCarouselList.contentWidth - wpCarouselList.width);
                            wpCarouselList.contentX = Math.max(0, Math.min(maxX, wpCarouselList.contentX - delta * 0.65));
                        }
                    }

                    ListView {
                        id: wpCarouselList
                        anchors.fill: parent
                        orientation: ListView.Horizontal
                        spacing: 10
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: page.wallpaperCarouselItems

                        delegate: Rectangle {
                            id: wpTile
                            required property var modelData
                            required property int index

                            readonly property bool isTouchGrid: modelData.isTouchGrid === true
                            readonly property bool isSelected: isTouchGrid
                                ? WallpaperService.isTouchGrid
                                : (!WallpaperService.isTouchGrid && WallpaperService.wallpaperPath === modelData.path)
                            readonly property bool isLightBg: ThemeEngineService.themeMode === "light"
                            readonly property string thumbUrl: {
                                if (isTouchGrid) return "";
                                const _rev = WallpaperService.thumbnailRevision;
                                return WallpaperService.thumbnailUrlFor(modelData.path);
                            }

                            width: 196
                            height: 120
                            radius: 10
                            color: isTouchGrid ? (isLightBg ? "#F3F2EE" : "#121212") : "#090A0E"
                            scale: (!isTouchGrid && wpArea.pressed) ? 0.97 : 1.0
                            clip: true
                            antialiasing: true

                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            // Item 0: Live Interactive TouchGrid mini-preview (never hijacks carousel scroll)
                            Loader {
                                id: tgMiniLoader
                                active: wpTile.isTouchGrid
                                anchors.fill: parent
                                anchors.margins: wpTile.isSelected ? 2 : 1
                                sourceComponent: TouchGridWallpaper {
                                    spacing: Math.max(11, Math.round(WallpaperService.touchGridSpacing * 0.56))
                                    dotSize: Math.max(2.0, WallpaperService.touchGridDotSize * 0.68)
                                    radius: Math.max(48, Math.round(WallpaperService.touchGridRadius * 0.55))
                                    baseOpacity: WallpaperService.touchGridBaseOpacity
                                    ripplesEnabled: WallpaperService.touchGridRipplesEnabled
                                    hoverReactive: WallpaperService.touchGridHoverReactive
                                    reduceMotion: SettingsService.reduceMotion
                                    styleId: WallpaperService.touchGridStyleId
                                    darkMode: ThemeEngineService.themeMode !== "light"
                                    interactive: true
                                    preventPointerStealing: false
                                    activeWindow: page.previewActive

                                    onPointerPressed: {
                                        if (!WallpaperService.isTouchGrid) {
                                            WallpaperService.activateTouchGrid();
                                        }
                                    }
                                }
                            }

                            // Items 1..N: Cached static PNG thumbnail ONLY (never decodes raw GIFs in QML)
                            Image {
                                id: thumbImg
                                visible: !wpTile.isTouchGrid && status === Image.Ready
                                anchors.fill: parent
                                anchors.margins: wpTile.isSelected ? 2 : 1
                                source: wpTile.thumbUrl
                                asynchronous: true
                                smooth: true
                                mipmap: true
                                cache: true
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(320, 180)
                            }

                            // Subtle placeholder surface while thumbnail warms
                            Item {
                                anchors.fill: parent
                                visible: !wpTile.isTouchGrid && thumbImg.status !== Image.Ready

                                Text {
                                    anchors.centerIn: parent
                                    text: wpTile.modelData.isGif ? "GIF" : "…"
                                    color: Qt.rgba(1, 1, 1, 0.28)
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }
                            }

                            // Soft bottom legibility scrim
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 32
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                                    GradientStop {
                                        position: 1.0
                                        color: (wpTile.isTouchGrid && wpTile.isLightBg)
                                            ? Qt.rgba(0.95, 0.95, 0.93, 0.88)
                                            : Qt.rgba(0, 0, 0, 0.76)
                                    }
                                }
                            }

                            // Caption
                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                anchors.bottomMargin: 6
                                text: wpTile.modelData.name
                                color: (wpTile.isTouchGrid && wpTile.isLightBg) ? "#121212" : Qt.rgba(1, 1, 1, 0.92)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.weight: wpTile.isSelected ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            // Top-left LIVE / GIF / Stock micro-badges
                            Row {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.topMargin: 6
                                anchors.leftMargin: 6
                                spacing: 4

                                Rectangle {
                                    visible: wpTile.isTouchGrid
                                    width: liveRow.implicitWidth + 10
                                    height: 16
                                    radius: 8
                                    color: Qt.rgba(0, 0, 0, 0.74)
                                    antialiasing: true

                                    Row {
                                        id: liveRow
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

                                Rectangle {
                                    visible: !wpTile.isTouchGrid && wpTile.modelData.isGif === true
                                    width: gifTagTxt.implicitWidth + 10
                                    height: 16
                                    radius: 8
                                    color: Qt.rgba(0, 0, 0, 0.72)
                                    antialiasing: true

                                    Text {
                                        id: gifTagTxt
                                        anchors.centerIn: parent
                                        text: "GIF"
                                        color: "#FFFFFF"
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        textFormat: Text.PlainText
                                    }
                                }

                                Rectangle {
                                    visible: !wpTile.isTouchGrid && wpTile.modelData.isStock === true
                                    width: stockTagTxt.implicitWidth + 10
                                    height: 16
                                    radius: 8
                                    color: Qt.rgba(0, 0, 0, 0.62)
                                    antialiasing: true

                                    Text {
                                        id: stockTagTxt
                                        anchors.centerIn: parent
                                        text: "Stock"
                                        color: Qt.rgba(1, 1, 1, 0.78)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }
                                }
                            }

                            // Top-right active selection checkmark badge
                            Rectangle {
                                visible: wpTile.isSelected
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.topMargin: 6
                                anchors.rightMargin: 6
                                width: 18
                                height: 18
                                radius: 9
                                color: Theme.systemAccent
                                antialiasing: true

                                Shape {
                                    anchors.centerIn: parent
                                    width: 10
                                    height: 10
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: Theme.dynamicAccentText
                                        strokeWidth: 1.9
                                        capStyle: ShapePath.RoundCap
                                        joinStyle: ShapePath.RoundJoin
                                        startX: 1.8; startY: 5.2
                                        PathLine { x: 4.2; y: 7.8 }
                                        PathLine { x: 8.4; y: 2.5 }
                                    }
                                }
                            }

                            // Hover wash for image tiles
                            Rectangle {
                                visible: !wpTile.isTouchGrid
                                anchors.fill: parent
                                radius: parent.radius
                                color: Qt.rgba(1, 1, 1, wpArea.containsMouse && !wpTile.isSelected ? 0.08 : 0.0)
                                antialiasing: true
                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(120); easing.type: Easing.OutCubic }
                                }
                            }

                            // Outer crisp border (active accent border when selected)
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: "transparent"
                                border.width: wpTile.isSelected ? 2 : 1
                                border.color: wpTile.isSelected
                                    ? Theme.systemAccent
                                    : ((!wpTile.isTouchGrid && wpArea.containsMouse) ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.12))
                                antialiasing: true

                                Behavior on border.color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                id: wpArea
                                enabled: !wpTile.isTouchGrid
                                visible: !wpTile.isTouchGrid
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WallpaperService.setWallpaper(wpTile.modelData.path, true)
                            }
                        }
                    }

                    // Left scroll chevron pill
                    Rectangle {
                        visible: wpCarouselList.contentX > 4
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 4
                        width: 26
                        height: 26
                        radius: 13
                        color: Qt.rgba(0, 0, 0, leftScrollArea.containsMouse ? 0.85 : 0.65)
                        antialiasing: true

                        Text {
                            anchors.centerIn: parent
                            text: "‹"
                            color: "#FFFFFF"
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: leftScrollArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: wpCarouselList.contentX = Math.max(0, wpCarouselList.contentX - 220)
                        }
                    }

                    // Right scroll chevron pill
                    Rectangle {
                        visible: wpCarouselList.contentWidth > wpCarouselList.width + 4
                            && wpCarouselList.contentX < (wpCarouselList.contentWidth - wpCarouselList.width - 4)
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.rightMargin: 4
                        width: 26
                        height: 26
                        radius: 13
                        color: Qt.rgba(0, 0, 0, rightScrollArea.containsMouse ? 0.85 : 0.65)
                        antialiasing: true

                        Text {
                            anchors.centerIn: parent
                            text: "›"
                            color: "#FFFFFF"
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            id: rightScrollArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const maxX = Math.max(0, wpCarouselList.contentWidth - wpCarouselList.width);
                                wpCarouselList.contentX = Math.min(maxX, wpCarouselList.contentX + 220);
                            }
                        }
                    }
                }

                // Compact inline customization bar (revealed smoothly right below the carousel when TouchGrid is active)
                ColumnLayout {
                    id: touchGridConfigBar
                    visible: WallpaperService.isTouchGrid
                    Layout.fillWidth: true
                    spacing: 12

                    // Style color pills: Standard (Red) · Sky · Lilac · Sage · Butter · Mono
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: page.touchGridStyles

                            delegate: Rectangle {
                                id: stylePill
                                required property var modelData
                                readonly property bool selected: WallpaperService.touchGridStyleId === modelData.id

                                width: stylePillRow.implicitWidth + 18
                                height: 28
                                radius: 14
                                scale: stylePillArea.pressed ? 0.95 : 1.0
                                color: {
                                    if (selected) {
                                        return stylePillArea.pressed
                                            ? Qt.rgba(1, 1, 1, 0.24)
                                            : Qt.rgba(1, 1, 1, 0.18);
                                    }
                                    if (stylePillArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
                                    if (stylePillArea.containsMouse) return Qt.rgba(1, 1, 1, 0.11);
                                    return Qt.rgba(1, 1, 1, 0.06);
                                }
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Row {
                                    id: stylePillRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 10
                                        height: 10
                                        radius: 5
                                        color: stylePill.modelData.hex
                                        border.width: 1
                                        border.color: Qt.rgba(1, 1, 1, stylePill.selected ? 0.55 : 0.22)
                                        antialiasing: true
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: stylePill.modelData.label
                                        color: stylePill.selected
                                            ? "#FFFFFF"
                                            : (stylePillArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.76))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: stylePill.selected ? Font.DemiBold : Font.Medium
                                        textFormat: Text.PlainText
                                    }
                                }

                                MouseArea {
                                    id: stylePillArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: WallpaperService.setTouchGridStyle(stylePill.modelData.id)
                                }
                            }
                        }
                    }

                    // Inline toggles: Tap Ripples · React to Cursor Hover
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: "Tap Ripples"
                                color: Qt.rgba(1, 1, 1, 0.88)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            SettingsToggle {
                                checked: WallpaperService.touchGridRipplesEnabled
                                onToggled: next => WallpaperService.setTouchGridRipplesEnabled(next)
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: 18
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: "React to Cursor Hover"
                                color: Qt.rgba(1, 1, 1, 0.88)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                            }

                            SettingsToggle {
                                checked: WallpaperService.touchGridHoverReactive
                                onToggled: next => WallpaperService.setTouchGridHoverReactive(next)
                            }
                        }
                    }

                    // Inline physics sliders: Grid Spacing (16-40px) · Dot Size (2-7px) · Touch Radius (80-220px)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        // Slider 1: Grid Spacing (16..40px)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: "Grid Spacing"
                                    color: Qt.rgba(1, 1, 1, 0.72)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    text: WallpaperService.touchGridSpacing + " px"
                                    color: Qt.rgba(1, 1, 1, 0.90)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            ReticleSlider {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                                accentColor: Theme.systemAccent
                                stepSize: 1.0 / 24.0
                                value: Math.max(0.0, Math.min(1.0, (WallpaperService.touchGridSpacing - 16) / 24.0))
                                onMoved: v => WallpaperService.setTouchGridSpacing(Math.round(16 + v * 24))
                            }
                        }

                        // Slider 2: Dot Size (2..7px)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: "Dot Size"
                                    color: Qt.rgba(1, 1, 1, 0.72)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    text: WallpaperService.touchGridDotSize.toFixed(1) + " px"
                                    color: Qt.rgba(1, 1, 1, 0.90)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            ReticleSlider {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                                accentColor: Theme.systemAccent
                                stepSize: 0.5 / 5.0
                                value: Math.max(0.0, Math.min(1.0, (WallpaperService.touchGridDotSize - 2.0) / 5.0))
                                onMoved: v => WallpaperService.setTouchGridDotSize(2.0 + v * 5.0)
                            }
                        }

                        // Slider 3: Touch Radius (80..220px)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 5

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    Layout.fillWidth: true
                                    text: "Touch Radius"
                                    color: Qt.rgba(1, 1, 1, 0.72)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    text: WallpaperService.touchGridRadius + " px"
                                    color: Qt.rgba(1, 1, 1, 0.90)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            ReticleSlider {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 20
                                accentColor: Theme.systemAccent
                                stepSize: 5.0 / 140.0
                                value: Math.max(0.0, Math.min(1.0, (WallpaperService.touchGridRadius - 80) / 140.0))
                                onMoved: v => WallpaperService.setTouchGridRadius(Math.round((80 + v * 140) / 5) * 5)
                            }
                        }
                    }
                }

                // Quiet empty state when no static/GIF wallpapers are scanned
                Text {
                    visible: WallpaperService.wallpapers.length === 0
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: WallpaperService.scanning ? "Scanning wallpaper folders..." : "No image wallpapers found"
                    color: Qt.rgba(1, 1, 1, 0.45)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // GROUP 2: DYNAMIC THEME & COLORS
    // =========================================================================
    SettingsGroup {
        title: "Dynamic Theme & Colors"
        footerText: "Syncs Reticle Shell tokens, Hyprland window borders, GTK, and Qt6 palettes live via matugen (with pure-Python fallback)."

        headerAction: Rectangle {
            Layout.preferredWidth: palSrcTxt.implicitWidth + 14
            Layout.preferredHeight: 20
            radius: 10
            color: ThemeEngineService.dynamicThemeEnabled
                ? Theme.accentSurface(Theme.systemAccent, 0.20)
                : Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            Text {
                id: palSrcTxt
                anchors.centerIn: parent
                text: page.paletteSourceBadge
                color: ThemeEngineService.dynamicThemeEnabled ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }
        }

        // Row 1: Sync Colors with Wallpaper toggle
        SettingsRow {
            title: "Sync Colors with Wallpaper"
            subtitle: "Extract Material You palette automatically whenever your wallpaper changes"
            settingKey: "appearance-dynamic-theme"

            SettingsToggle {
                checked: ThemeEngineService.dynamicThemeEnabled
                onToggled: next => ThemeEngineService.setDynamicThemeEnabled(next)
            }
        }

        // Row 2: Live Extracted Swatch Strip
        Item {
            id: swatchStripRow
            property bool isLastInGroup: false
            Layout.fillWidth: true
            implicitHeight: swatchRowLayout.implicitHeight + 20

            RowLayout {
                id: swatchRowLayout
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Text {
                    text: "Active Palette"
                    color: Qt.rgba(1, 1, 1, 0.56)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [
                        { label: "Accent", swatch: Theme.dynamicAccent },
                        { label: "Soft", swatch: Theme.dynamicAccentSoft },
                        { label: "Tint", swatch: Theme.dynamicSurfaceTint },
                        { label: "Border", swatch: Theme.dynamicBorderActive }
                    ]

                    delegate: Row {
                        required property var modelData
                        spacing: 5

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 7
                            color: modelData.swatch
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.22)
                            antialiasing: true
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: Qt.rgba(1, 1, 1, 0.66)
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 3: Manual Accent Color Swatches + Compact #HEX Input
        Item {
            id: accentRow
            property bool isLastInGroup: true
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "appearance-accent"
            Layout.fillWidth: true
            implicitHeight: accentCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: accentRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: accentCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: "Accent Color"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: ThemeEngineService.dynamicThemeEnabled
                                ? "Click any swatch or enter a hex value to switch to a manual accent"
                                : "Manual accent active across Reticle Shell and Hyprland borders"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    // Compact #HEX input pill
                    Rectangle {
                        id: hexPill
                        Layout.preferredWidth: 104
                        Layout.preferredHeight: 28
                        radius: 8
                        color: hexInput.activeFocus ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1
                        border.color: hexInput.activeFocus
                            ? Theme.accentSurface(Theme.systemAccent, 0.72)
                            : Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                radius: 6
                                color: /^#[0-9A-Fa-f]{6}$/.test(page.hexDraft) ? page.hexDraft : ThemeEngineService.manualAccent
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.22)
                                antialiasing: true
                            }

                            TextInput {
                                id: hexInput
                                Layout.fillWidth: true
                                text: page.hexDraft
                                color: "#FFFFFF"
                                font.family: Theme.monoFontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                maximumLength: 7
                                selectByMouse: true
                                clip: true

                                onTextEdited: {
                                    page.hexDraft = text.toUpperCase();
                                    if (/^#[0-9A-F]{6}$/.test(page.hexDraft)) {
                                        page.applyManualAccent(page.hexDraft);
                                    }
                                }
                                onAccepted: {
                                    if (!page.applyManualAccent(text)) {
                                        page.hexDraft = ThemeEngineService.manualAccent;
                                    }
                                }
                                onActiveFocusChanged: {
                                    if (!activeFocus && !/^#[0-9A-F]{6}$/.test(page.hexDraft)) {
                                        page.hexDraft = ThemeEngineService.manualAccent;
                                    }
                                }
                            }
                        }
                    }
                }

                // Curated defense-tech color circles
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    opacity: ThemeEngineService.dynamicThemeEnabled ? 0.72 : 1.0

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Repeater {
                        model: page.curatedAccents

                        delegate: Item {
                            id: swatchItem
                            required property var modelData
                            readonly property bool isCurrent: !ThemeEngineService.dynamicThemeEnabled
                                && ThemeEngineService.manualAccent.toUpperCase() === modelData.hex.toUpperCase()

                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28

                            // Concentric outer ring for selected swatch
                            Rectangle {
                                anchors.fill: parent
                                radius: 14
                                color: "transparent"
                                border.width: swatchItem.isCurrent ? 2 : 0
                                border.color: "#FFFFFF"
                                opacity: swatchItem.isCurrent ? 0.92 : 0.0
                                antialiasing: true
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: swatchItem.isCurrent ? 20 : 22
                                height: width
                                radius: width / 2
                                color: swatchItem.modelData.hex
                                scale: swatchMouse.pressed ? 0.90 : (swatchMouse.containsMouse ? 1.08 : 1.0)
                                antialiasing: true

                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                                }
                                Behavior on width {
                                    NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                                }
                            }

                            MouseArea {
                                id: swatchMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.applyManualAccent(swatchItem.modelData.hex)
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        readonly property string matchedName: {
                            const target = ThemeEngineService.manualAccent.toUpperCase();
                            for (let i = 0; i < page.curatedAccents.length; ++i) {
                                if (page.curatedAccents[i].hex === target) {
                                    return page.curatedAccents[i].name;
                                }
                            }
                            return target;
                        }
                        text: ThemeEngineService.dynamicThemeEnabled ? "Dynamic" : matchedName
                        color: Qt.rgba(1, 1, 1, 0.52)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // =========================================================================
    // GROUP 3: SYSTEM-WIDE FONTS (SHELL + GTK + QT6 + FONTCONFIG)
    // =========================================================================
    SettingsGroup {
        title: "System-Wide Fonts"
        footerText: "Updates Reticle Shell live, writes ~/.config/fontconfig/conf.d/99-reticle-fonts.conf, and syncs GTK (gsettings) and Qt6 (qt6ct)."

        headerAction: SettingsPillButton {
            visible: page.hasCustomFonts
            label: "Reset Fonts"
            onTriggered: SettingsService.setFonts("", "")
        }

        // Row 1: Interface Font + Live Preview
        Item {
            id: uiFontRow
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "appearance-ui-font"
            Layout.fillWidth: true
            implicitHeight: uiFontCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: uiFontRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: uiFontCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: "Interface Font"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: SettingsService.fontsLoading
                                ? "Scanning installed fonts..."
                                : "Primary UI typeface for Reticle, GTK, and Qt apps"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    SettingsDropdown {
                        overlayHost: page.overlayHost
                        options: page.uiFontOptions
                        currentValue: SettingsService.uiFont
                        placeholder: "System Default"
                        buttonWidth: 224
                        maxMenuHeight: 260
                        onActivated: val => SettingsService.setFonts(val, SettingsService.monoFont)
                    }
                }

                // Live UI font specimen
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.06)
                    antialiasing: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: "Sphinx of black quartz, judge my vow — 12:45 · 98%"
                        color: Qt.rgba(1, 1, 1, 0.84)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 2: Monospace Font + Live Preview
        Item {
            id: monoFontRow
            property bool isLastInGroup: true
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "appearance-mono-font"
            Layout.fillWidth: true
            implicitHeight: monoFontCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: monoFontRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: monoFontCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: "Monospace Font"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Terminals, code editors, and technical telemetry readouts"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                    }

                    SettingsDropdown {
                        overlayHost: page.overlayHost
                        options: page.monoFontOptions
                        currentValue: SettingsService.monoFont
                        placeholder: "System Default"
                        buttonWidth: 224
                        maxMenuHeight: 260
                        onActivated: val => SettingsService.setFonts(SettingsService.uiFont, val)
                    }
                }

                // Live monospace font specimen
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.04)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.06)
                    antialiasing: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        text: "qs -c reticle // 0x7F4A"
                        color: Qt.rgba(1, 1, 1, 0.86)
                        font.family: Theme.monoFontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // =========================================================================
    // GROUP 4: SCREENSAVER (MODULAR BUILT-IN + USER PLUGINS)
    // =========================================================================
    SettingsGroup {
        title: "Screensaver"
        footerText: "Drop .qml, .mp4, .webm, .gif, or image files into ~/.config/reticle/screensavers/. Preview runs strictly while Appearance is visible (0% idle CPU)."

        headerAction: RowLayout {
            spacing: 6

            SettingsPillButton {
                label: "+ Add File…"
                onTriggered: screensaverFileDialog.open()
            }

            SettingsPillButton {
                label: "New QML Template"
                onTriggered: ScreensaverService.createTemplateQml()
            }

            SettingsPillButton {
                label: "Open Folder"
                onTriggered: Quickshell.execDetached(["xdg-open", ScreensaverService.userDir])
            }
        }

        // Row 1: Dynamic Built-in & Custom Screensaver Selector
        Item {
            id: saverSelectorRow
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "appearance-screensaver"
            readonly property int cols: 2
            readonly property int gridGap: 8
            readonly property real innerWidth: Math.max(200, width - 28)
            readonly property int tileW: Math.max(120, Math.floor((innerWidth - gridGap * (cols - 1)) / cols))

            Layout.fillWidth: true
            implicitHeight: saverSelectorCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: saverSelectorRow.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: saverSelectorCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Grid {
                    id: saverGrid
                    visible: ScreensaverService.screensavers.length > 0
                    Layout.fillWidth: true
                    columns: saverSelectorRow.cols
                    columnSpacing: saverSelectorRow.gridGap
                    rowSpacing: saverSelectorRow.gridGap

                    Repeater {
                        model: ScreensaverService.screensavers

                        delegate: Rectangle {
                            id: saverTile
                            required property var modelData
                            readonly property bool isSelected: ScreensaverService.selectedScreensaver !== null
                                && ScreensaverService.selectedScreensaver.id === modelData.id
                            readonly property bool isBuiltin: modelData.source === "builtin"

                            width: saverSelectorRow.tileW
                            height: 42
                            radius: 9
                            scale: saverTileArea.pressed ? 0.97 : 1.0
                            color: {
                                if (isSelected) {
                                    return saverTileArea.pressed
                                        ? Qt.darker(Theme.toggleActiveBlue, 1.08)
                                        : Theme.toggleActiveBlue;
                                }
                                if (saverTileArea.pressed) return Qt.rgba(1, 1, 1, 0.15);
                                if (saverTileArea.containsMouse) return Qt.rgba(1, 1, 1, 0.11);
                                return Qt.rgba(1, 1, 1, 0.055);
                            }
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                            }
                            Behavior on scale {
                                NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 9
                                spacing: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: saverTile.modelData.name
                                    color: saverTile.isSelected
                                        ? "#FFFFFF"
                                        : (saverTileArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.88))
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    font.weight: saverTile.isSelected ? Font.DemiBold : Font.Medium
                                    elide: Text.ElideMiddle
                                    textFormat: Text.PlainText
                                }

                                // Source badge (Built-in / Custom)
                                Rectangle {
                                    Layout.preferredWidth: srcBadgeTxt.implicitWidth + 10
                                    Layout.preferredHeight: 18
                                    radius: 6
                                    color: saverTile.isSelected
                                        ? Qt.rgba(1, 1, 1, 0.20)
                                        : Qt.rgba(1, 1, 1, 0.08)
                                    antialiasing: true

                                    Text {
                                        id: srcBadgeTxt
                                        anchors.centerIn: parent
                                        text: saverTile.isBuiltin ? "Built-in" : "Custom"
                                        color: saverTile.isSelected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.Medium
                                        textFormat: Text.PlainText
                                    }
                                }

                                // Kind/format badge (QML / MP4 / WEBM / GIF / PNG / JPG)
                                Rectangle {
                                    Layout.preferredWidth: kindBadgeTxt.implicitWidth + 10
                                    Layout.preferredHeight: 18
                                    radius: 6
                                    color: saverTile.isSelected
                                        ? Qt.rgba(0, 0, 0, 0.26)
                                        : Qt.rgba(0, 0, 0, 0.42)
                                    antialiasing: true

                                    Text {
                                        id: kindBadgeTxt
                                        anchors.centerIn: parent
                                        text: saverTile.modelData.badge || "QML"
                                        color: saverTile.isSelected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.82)
                                        font.family: Theme.monoFontFamily
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        textFormat: Text.PlainText
                                    }
                                }
                            }

                            MouseArea {
                                id: saverTileArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ScreensaverService.selectScreensaver(saverTile.modelData.id)
                            }
                        }
                    }
                }

                Text {
                    visible: ScreensaverService.errorMessage.length > 0
                    Layout.fillWidth: true
                    text: ScreensaverService.errorMessage
                    color: Theme.critical
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 2: Compact 16:9 Live Miniature Preview Viewport
        Item {
            id: saverPreviewRow
            property bool isLastInGroup: true
            Layout.fillWidth: true
            implicitHeight: saverPreviewFrame.height + 24

            Rectangle {
                id: saverPreviewFrame
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(368, Math.max(220, parent.width - 28))
                height: Math.round(width * 9 / 16)
                radius: 10
                color: "#000000"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                clip: true
                antialiasing: true

                ScreensaverHost {
                    id: saverHost
                    anchors.fill: parent
                    screensaverItem: ScreensaverService.selectedScreensaver
                    running: SettingsService.windowOpen && SettingsService.activeCategoryId === "appearance"
                    isPreview: true
                    accentColor: Theme.systemAccent
                    reloadRevision: ScreensaverService.reloadRevision
                }

                // Subtle top-right live preview pill
                Rectangle {
                    visible: ScreensaverService.selectedScreensaver !== null
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 8
                    anchors.rightMargin: 8
                    width: previewPillTxt.implicitWidth + 14
                    height: 18
                    radius: 9
                    color: Qt.rgba(0, 0, 0, 0.68)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.10)
                    antialiasing: true

                    Text {
                        id: previewPillTxt
                        anchors.centerIn: parent
                        text: {
                            const cur = ScreensaverService.selectedScreensaver;
                            if (!cur) return "";
                            return cur.name + " · " + (cur.badge || "QML");
                        }
                        color: Qt.rgba(1, 1, 1, 0.78)
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }

    // =========================================================================
    // GROUP 5: DISPLAY SCALE, GLASS & TOP BAR
    // =========================================================================
    SettingsGroup {
        title: "Display Scale, Glass & Top Bar"
        footerText: "Shell UI Scale applies native Qt 6 QT_SCALE_FACTOR (~/.config/reticle/scale.env) with 10-second auto-revert safety. Glass opacity and top bar auto-hide apply live."

        headerAction: Rectangle {
            Layout.preferredWidth: activeBadgeTxt.implicitWidth + 14
            Layout.preferredHeight: 20
            radius: 10
            color: Qt.rgba(1, 1, 1, 0.08)
            antialiasing: true

            Text {
                id: activeBadgeTxt
                anchors.centerIn: parent
                text: "Active: " + Math.round(SettingsService.activeUiScale * 100) + "%"
                color: Qt.rgba(1, 1, 1, 0.68)
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }

        // Row 1: Quick Scale Presets (100% · 115% · 125% · 135% · 150%)
        Item {
            id: presetsRowItem
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "display-scale-presets"
            Layout.fillWidth: true
            implicitHeight: presetsCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: presetsRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: presetsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Quick Scale Presets"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.isOneXMonitor
                            ? "135% and 150% are recommended for 1.0× monitors"
                            : "Select a preset scale for crisp vector & typography sizing"
                        color: Qt.rgba(1, 1, 1, 0.48)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                // Concentric frosted segmented pill container (outer radius 10 = inner radius 7 + pad 3)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.065)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.07)
                    antialiasing: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 3

                        Repeater {
                            model: page.presetScales

                            delegate: Rectangle {
                                id: presetPill
                                required property real modelData
                                readonly property int pct: Math.round(modelData * 100)
                                readonly property bool selected: Math.abs(page.stagedScale - modelData) < 0.005
                                readonly property bool isRecommended: page.isOneXMonitor && (pct === 135 || pct === 150)

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 7
                                scale: presetArea.pressed ? 0.96 : 1.0
                                color: {
                                    if (selected) {
                                        return presetArea.pressed
                                            ? Qt.darker(Theme.toggleActiveBlue, 1.08)
                                            : Theme.toggleActiveBlue;
                                    }
                                    if (presetArea.pressed) return Qt.rgba(1, 1, 1, 0.16);
                                    if (presetArea.containsMouse) return Qt.rgba(1, 1, 1, 0.12);
                                    if (isRecommended) return Theme.accentSurface(Theme.toggleActiveBlue, 0.16);
                                    return "transparent";
                                }
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }
                                Behavior on scale {
                                    NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
                                }

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: presetPill.pct + "%"
                                        color: presetPill.selected
                                            ? "#FFFFFF"
                                            : (presetPill.isRecommended
                                                ? Qt.rgba(1, 1, 1, 0.94)
                                                : (presetArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)))
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: (presetPill.selected || presetPill.isRecommended) ? Font.DemiBold : Font.Medium
                                        font.features: ({ "tnum": 1 })
                                        textFormat: Text.PlainText
                                    }

                                    Rectangle {
                                        visible: presetPill.isRecommended
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: presetPill.selected ? Qt.rgba(1, 1, 1, 0.92) : Theme.toggleActiveBlue
                                        antialiasing: true
                                    }
                                }

                                MouseArea {
                                    id: presetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.setStagedScale(presetPill.modelData)
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 2: Fine-Tune Slider (85% -> 160%, 5% steps) + Monitor Scale Readout
        Item {
            id: sliderRowItem
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "display-scale-slider"

            Layout.fillWidth: true
            implicitHeight: sliderCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: sliderRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: sliderCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Shell UI Scale"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: Math.round(page.stagedScale * 100) + "%"
                        color: page.hasStagedChange ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.90)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: "85%"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    ReticleSlider {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        accentColor: Theme.toggleActiveBlue
                        stepSize: 0.05 / 0.75
                        value: Math.max(0.0, Math.min(1.0, (page.stagedScale - 0.85) / 0.75))
                        onMoved: v => {
                            page.setStagedScale(0.85 + v * 0.75);
                        }
                    }

                    Text {
                        text: "160%"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        const monPart = SettingsService.monitorInfoLoaded
                            ? ("Monitor Scale: " + page.formatMonitorScale(SettingsService.monitorScale)
                                + (SettingsService.monitorName.length > 0 ? (" (" + SettingsService.monitorName + ")") : ""))
                            : "Monitor Scale: --";
                        return monPart + " · Shell UI Scale: " + Math.round(page.stagedScale * 100) + "%";
                    }
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.features: ({ "tnum": 1 })
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 3: Apply & Reload Shell Action Bar (appears when staged scale != active scale)
        Item {
            id: actionBarRow
            property bool isLastInGroup: false
            visible: page.hasStagedChange
            Layout.fillWidth: true
            implicitHeight: visible ? (actionFlow.implicitHeight + 24) : 0
            clip: true

            Flow {
                id: actionFlow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Row {
                    height: 28
                    spacing: 8

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: 3.5
                        color: Theme.toggleActiveBlue
                        antialiasing: true
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: SettingsService.scaleReloadInProgress
                            ? "Reloading Reticle Shell..."
                            : (Math.round(SettingsService.activeUiScale * 100) + "% → "
                                + Math.round(page.stagedScale * 100) + "%")
                        color: Qt.rgba(1, 1, 1, 0.82)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    label: page.isAtDefaultScale ? "Cancel" : "Reset to 100%"
                    onTriggered: {
                        if (page.isAtDefaultScale) {
                            page.setStagedScale(SettingsService.activeUiScale);
                        } else {
                            page.setStagedScale(1.0);
                        }
                    }
                }

                SettingsPillButton {
                    label: SettingsService.scaleReloadInProgress ? "Reloading..." : "Apply & Reload Shell"
                    primary: true
                    onTriggered: {
                        if (!SettingsService.scaleReloadInProgress) {
                            SettingsService.applyUiScale(page.stagedScale, true);
                        }
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 3B: Subtle Reset Scale row when active scale != 100% and nothing new is staged
        SettingsRow {
            visible: !page.hasStagedChange && page.activeIsNonDefault && !SettingsService.scaleConfirmPending
            title: "Reset Shell Scale"
            subtitle: "Restore default 100% native scale"

            SettingsPillButton {
                label: "Reset to 100%"
                onTriggered: page.setStagedScale(1.0)
            }
        }

        // Row 4: Settings Glass Opacity Slider (55%..100%)
        Item {
            id: opacityRowItem
            property bool isLastInGroup: false
            readonly property bool highlighted: SettingsService.highlightedSettingKey === "window-opacity"
            Layout.fillWidth: true
            implicitHeight: opacityCol.implicitHeight + 24

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: opacityRowItem.highlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: opacityCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: "Settings Glass Opacity"
                        color: Qt.rgba(1, 1, 1, 0.94)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: Math.round(SettingsService.windowOpacity * 100) + "%"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ReticleSlider {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    accentColor: Theme.toggleActiveBlue
                    stepSize: 0.04
                    value: Math.max(0.0, Math.min(1.0, (SettingsService.windowOpacity - 0.55) / 0.45))
                    onMoved: v => {
                        SettingsService.setWindowOpacity(0.55 + v * 0.45);
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Live preview with native Hyprland compositor blur"
                    color: Qt.rgba(1, 1, 1, 0.48)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }

        // Row 5: Auto-Hide Main Island toggle
        SettingsRow {
            title: "Auto-Hide Main Island"
            subtitle: "Tuck the top bar away and glide it smoothly over windows on top-edge hover"
            settingKey: "auto-hide-bar"
            isLastInGroup: true

            SettingsToggle {
                checked: SettingsService.autoHideBar
                onToggled: next => SettingsService.setAutoHideBar(next)
            }
        }
    }
}
