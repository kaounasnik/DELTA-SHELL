import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import "../../core"
import "../../components"
import "../../services"

Item {
    id: mediaIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Dynamic cover-art accent surfaced to IslandChrome / DockedIslandSlot / DetachedHost
    readonly property color dynamicAccent: MediaService.coverAccent
    readonly property bool dragging: extScrubber.dragging || expScrubber.dragging

    // Inline playback source drawer state (Wayland-safe, never a Qt ComboBox popup)
    property bool sourceDrawerOpen: false
    property bool userScrollingLyrics: false

    readonly property int minimalTargetW: MediaService.isSpotify ? 72 : Theme.islandMinimalSize

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 540;
        if (stage === "extended") return 336;
        return minimalTargetW;
    }

    implicitHeight: {
        if (stage === "expanded") return 244;
        if (stage === "extended") return 132;
        return Theme.islandMinimalSize;
    }

    // Animated source drawer height inside the right expanded pane
    readonly property int sourceDrawerTargetH: (sourceDrawerOpen && MediaService.players.length > 0)
        ? Math.min(92, MediaService.players.length * 30 + 6)
        : 0

    property real sourceDrawerAnimH: sourceDrawerTargetH
    Behavior on sourceDrawerAnimH {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    onStageChanged: {
        if (stage === "expanded") {
            MediaService.ensureLyricsLoaded();
            Qt.callLater(() => mediaIsland.scrollToActiveLyric(false));
        } else {
            sourceDrawerOpen = false;
            userScrollingLyrics = false;
            lyricSnapBackTimer.stop();
        }
    }

    Component.onCompleted: {
        if (stage === "expanded") {
            MediaService.ensureLyricsLoaded();
            Qt.callLater(() => mediaIsland.scrollToActiveLyric(false));
        }
        if (MediaService.artUrl.length > 0) {
            artSampleCanvas.sampleUrl(MediaService.artUrl);
        }
    }

    Connections {
        target: MediaService

        function onArtUrlChanged() {
            artSampleCanvas.sampleUrl(MediaService.artUrl);
        }

        function onActiveLyricIndexChanged() {
            if (mediaIsland.stage === "expanded"
                && MediaService.isSyncedLyrics
                && !mediaIsland.userScrollingLyrics) {
                mediaIsland.scrollToActiveLyric(true);
            }
        }

        function onLyricsLinesChanged() {
            if (mediaIsland.stage === "expanded") {
                mediaIsland.userScrollingLyrics = false;
                lyricSnapBackTimer.stop();
                Qt.callLater(() => mediaIsland.scrollToActiveLyric(false));
            }
        }
    }

    function scrollToLyricIndex(idx, animate) {
        if (stage !== "expanded" || !MediaService.isSyncedLyrics) {
            return;
        }
        if (idx < 0 || idx >= lyricsList.count) {
            return;
        }
        const item = lyricsList.itemAtIndex(idx);
        if (!item) {
            lyricsScrollAnim.stop();
            lyricsList.positionViewAtIndex(idx, ListView.Center);
            return;
        }
        const minY = lyricsList.originY;
        const maxY = Math.max(
            minY,
            lyricsList.originY + lyricsList.contentHeight + lyricsList.topMargin + lyricsList.bottomMargin - lyricsList.height
        );
        const targetY = Math.max(minY, Math.min(maxY, item.y + item.height * 0.5 - lyricsList.height * 0.5));
        if (animate) {
            lyricsScrollAnim.stop();
            lyricsScrollAnim.to = targetY;
            lyricsScrollAnim.start();
        } else {
            lyricsScrollAnim.stop();
            lyricsList.contentY = targetY;
        }
    }

    function scrollToActiveLyric(animate) {
        scrollToLyricIndex(MediaService.activeLyricIndex, animate);
    }

    Timer {
        id: lyricSnapBackTimer
        interval: 3500
        repeat: false
        onTriggered: {
            mediaIsland.userScrollingLyrics = false;
            if (MediaService.isSyncedLyrics && MediaService.activeLyricIndex >= 0) {
                mediaIsland.scrollToActiveLyric(true);
            }
        }
    }

    NumberAnimation {
        id: lyricsScrollAnim
        target: lyricsList
        property: "contentY"
        duration: Theme.scaledDuration(280)
        easing.type: Easing.OutCubic
    }

    // =========================================================================
    // NATIVE 16x16 COVER-ART DOMINANT ACCENT SAMPLER (HIDDEN CANVAS)
    // =========================================================================
    Canvas {
        id: artSampleCanvas
        width: 16
        height: 16
        x: 0
        y: 0
        z: -50
        visible: true
        opacity: 0.004
        enabled: false
        renderTarget: Canvas.Image

        property string activeUrl: ""

        function sampleUrl(url) {
            const next = String(url || "").trim();
            if (activeUrl.length > 0 && activeUrl !== next) {
                unloadImage(activeUrl);
                activeUrl = "";
            }
            if (next.length === 0) {
                return;
            }
            if (!MediaService.needsColorExtraction(next)) {
                return;
            }
            activeUrl = next;
            if (isImageLoaded(next)) {
                requestPaint();
            } else {
                loadImage(next);
            }
        }

        onImageLoaded: {
            if (activeUrl.length > 0 && isImageLoaded(activeUrl)) {
                requestPaint();
            }
        }

        onPaint: {
            if (activeUrl.length === 0 || !isImageLoaded(activeUrl)) {
                return;
            }
            const ctx = getContext("2d");
            if (!ctx) {
                return;
            }
            ctx.clearRect(0, 0, 16, 16);
            ctx.drawImage(activeUrl, 0, 0, 16, 16);
            const imgData = ctx.getImageData(0, 0, 16, 16);
            if (imgData && imgData.data) {
                MediaService.extractAccentFromImageData(activeUrl, imgData.data);
            }
        }

        Component.onDestruction: {
            if (activeUrl.length > 0) {
                unloadImage(activeUrl);
                activeUrl = "";
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (Reactive 32x32 Circle OR 72x32 Spotify Equalizer Pill)
    // =========================================================================
    Item {
        id: minimalView
        visible: mediaIsland.stage === "minimal"
        anchors.centerIn: parent
        width: mediaIsland.minimalTargetW
        height: Theme.islandMinimalSize

        Rectangle {
            id: minimalCapsule
            anchors.centerIn: parent
            width: mediaIsland.minimalTargetW
            height: Theme.islandMinimalSize
            radius: Theme.islandMinimalSize / 2
            color: {
                if (MediaService.isSpotify) {
                    return MediaService.isPlaying
                        ? Qt.rgba(29 / 255, 185 / 255, 84 / 255, 0.12)
                        : Qt.rgba(1, 1, 1, 0.06);
                }
                return MediaService.isPlaying
                    ? Theme.accentSurface(MediaService.coverAccent, 0.16)
                    : Qt.rgba(1, 1, 1, 0.06);
            }
            antialiasing: true
            clip: true

            Behavior on width {
                NumberAnimation {
                    duration: Theme.scaledDuration(220)
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }

            // Standard Mode: Crisp centered music note vector tinted in dynamic coverAccent
            MediaVectorIcon {
                anchors.centerIn: parent
                visible: !MediaService.isSpotify
                kind: "music"
                iconSize: 16
                iconColor: MediaService.hasPlayer ? MediaService.coverAccent : Theme.tileOffIcon

                Behavior on iconColor {
                    ColorAnimation { duration: Theme.scaledDuration(240) }
                }
            }

            // Spotify Special Mode: Crisp Spotify logo + 5 live equalizer bars
            Row {
                anchors.centerIn: parent
                visible: MediaService.isSpotify
                spacing: 7

                MediaVectorIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    kind: "spotify"
                    iconSize: 18
                    iconColor: MediaService.spotifyGreen
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 16
                    spacing: 2.5

                    Repeater {
                        model: 5

                        delegate: Rectangle {
                            required property int index
                            readonly property real barLevel: (MediaService.visualizerBars
                                && index < MediaService.visualizerBars.length)
                                ? Number(MediaService.visualizerBars[index])
                                : 0.14

                            width: 2.5
                            height: MediaService.isPlaying
                                ? Math.max(3, Math.round(3 + barLevel * 13))
                                : 3
                            y: Math.round((16 - height) * 0.5)
                            radius: 1.25
                            color: MediaService.spotifyGreen
                            opacity: MediaService.isPlaying ? 0.96 : 0.55
                            antialiasing: true

                            Behavior on height {
                                NumberAnimation {
                                    duration: 75
                                    easing.type: Easing.OutQuad
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation { duration: Theme.animFast }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 336x132, Album Art + Meta + Playline + Controls)
    // =========================================================================
    Item {
        id: extendedView
        visible: mediaIsland.stage === "extended"
        anchors.fill: parent

        // Calm empty state when no MPRIS player is active
        Row {
            anchors.centerIn: parent
            visible: !MediaService.hasPlayer
            spacing: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 18
                color: Qt.rgba(1, 1, 1, 0.08)
                antialiasing: true

                MediaVectorIcon {
                    anchors.centerIn: parent
                    kind: "music"
                    iconSize: 17
                    iconColor: Theme.textMuted
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Nothing Playing"
                color: "#8E8E93"
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }
        }

        // Active player horizontal layout
        RowLayout {
            visible: MediaService.hasPlayer
            anchors.fill: parent
            anchors.margins: 12
            spacing: 14

            AlbumCover {
                Layout.preferredWidth: 96
                Layout.preferredHeight: 96
                Layout.alignment: Qt.AlignVCenter
                artUrl: MediaService.artUrl
                isPlaying: MediaService.isPlaying
                accentColor: MediaService.coverAccent
                cornerRadius: 14
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Track metadata hierarchy (tight vertical rhythm)
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: MediaService.title.length > 0 ? MediaService.title : "Unknown Track"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: MediaService.artist.length > 0
                        text: MediaService.artist
                        color: MediaService.coverAccent
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText

                        Behavior on color {
                            ColorAnimation { duration: Theme.scaledDuration(240) }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: MediaService.album.length > 0
                        text: MediaService.album
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                }

                Item {
                    Layout.fillHeight: true
                }

                // Seekable Playline with tabular timestamps
                MediaPlayline {
                    id: extScrubber
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    position: MediaService.position
                    length: MediaService.length
                    canSeek: MediaService.canSeek
                    accentColor: MediaService.coverAccent
                    onSeekRequested: sec => MediaService.seekTo(sec)
                }

                Item {
                    Layout.preferredHeight: 6
                }

                // Apple-style SF vector playback controls
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 12

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "prev"
                        buttonSize: 28
                        iconSize: 14
                        enabled: MediaService.canGoPrevious
                        onTriggered: MediaService.previous()
                    }

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: MediaService.isPlaying ? "pause" : "play"
                        buttonSize: 32
                        iconSize: 15
                        primary: true
                        enabled: MediaService.canPlayPause
                        onTriggered: MediaService.togglePlayPause()
                    }

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "next"
                        buttonSize: 28
                        iconSize: 14
                        enabled: MediaService.canGoNext
                        onTriggered: MediaService.next()
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (540x244, Two-Column Split: Deck | Lyrics+Source)
    // =========================================================================
    RowLayout {
        id: expandedView
        visible: mediaIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 8
        anchors.bottomMargin: 12
        spacing: 14

        // LEFT PANE: Cover Art + Track/Artist/Album + Playline + Playback Controls
        Item {
            Layout.preferredWidth: 266
            Layout.fillHeight: true

            // Calm empty state when no player is running
            Column {
                anchors.centerIn: parent
                visible: !MediaService.hasPlayer
                spacing: 10

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 44
                    height: 44
                    radius: 22
                    color: Qt.rgba(1, 1, 1, 0.08)
                    antialiasing: true

                    MediaVectorIcon {
                        anchors.centerIn: parent
                        kind: "music"
                        iconSize: 20
                        iconColor: Theme.textMuted
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Nothing Playing"
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }

            ColumnLayout {
                visible: MediaService.hasPlayer
                anchors.fill: parent
                spacing: 0

                Item {
                    Layout.fillHeight: true
                }

                // Cover Art + Track / Artist / Album side-by-side
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    AlbumCover {
                        Layout.preferredWidth: 96
                        Layout.preferredHeight: 96
                        Layout.alignment: Qt.AlignVCenter
                        artUrl: MediaService.artUrl
                        isPlaying: MediaService.isPlaying
                        accentColor: MediaService.coverAccent
                        cornerRadius: 14
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: MediaService.title.length > 0 ? MediaService.title : "Unknown Track"
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: MediaService.artist.length > 0
                            text: MediaService.artist
                            color: MediaService.coverAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(240) }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: MediaService.album.length > 0
                            text: MediaService.album
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                        }
                    }
                }

                Item {
                    Layout.preferredHeight: 16
                }

                // Full-width seekable playline
                MediaPlayline {
                    id: expScrubber
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    position: MediaService.position
                    length: MediaService.length
                    canSeek: MediaService.canSeek
                    accentColor: MediaService.coverAccent
                    onSeekRequested: sec => MediaService.seekTo(sec)
                }

                Item {
                    Layout.preferredHeight: 14
                }

                // Centered playback controls
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 16

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "prev"
                        buttonSize: 34
                        iconSize: 16
                        enabled: MediaService.canGoPrevious
                        onTriggered: MediaService.previous()
                    }

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: MediaService.isPlaying ? "pause" : "play"
                        buttonSize: 40
                        iconSize: 18
                        primary: true
                        enabled: MediaService.canPlayPause
                        onTriggered: MediaService.togglePlayPause()
                    }

                    TransportButton {
                        anchors.verticalCenter: parent.verticalCenter
                        kind: "next"
                        buttonSize: 34
                        iconSize: 16
                        enabled: MediaService.canGoNext
                        onTriggered: MediaService.next()
                    }
                }

                Item {
                    Layout.fillHeight: true
                }
            }
        }

        // Whisper-thin 1px vertical divider
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // RIGHT PANE: Scrollable Synced Lyrics (top) + Inline Playback Source Drawer (bottom)
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Top: Lyrics area
            Item {
                id: lyricsContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ListView {
                    id: lyricsList
                    visible: MediaService.lyricsStatus === "found" && MediaService.lyricsLines.length > 0
                    anchors.fill: parent
                    anchors.rightMargin: contentHeight > height + 1 ? 6 : 0
                    topMargin: 12
                    bottomMargin: 16
                    spacing: 8
                    interactive: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: MediaService.lyricsLines

                    // Dedicated wheel & trackpad handler that smoothly updates ListView.contentY without leaking up to IslandHost
                    WheelHandler {
                        id: lyricsWheelHandler
                        enabled: lyricsList.visible && lyricsList.contentHeight > 0
                        acceptedDevices: PointerDevice.AllDevices
                        onWheel: event => {
                            const dy = (event.pixelDelta && event.pixelDelta.y !== 0)
                                ? event.pixelDelta.y
                                : (event.angleDelta.y * 0.45);
                            if (dy === 0) {
                                return;
                            }
                            lyricsScrollAnim.stop();
                            const minY = lyricsList.originY;
                            const maxY = Math.max(
                                minY,
                                lyricsList.originY + lyricsList.contentHeight + lyricsList.topMargin + lyricsList.bottomMargin - lyricsList.height
                            );
                            lyricsList.contentY = Math.max(minY, Math.min(maxY, lyricsList.contentY - dy));
                            mediaIsland.userScrollingLyrics = true;
                            if (MediaService.isSyncedLyrics) {
                                lyricSnapBackTimer.restart();
                            }
                            event.accepted = true;
                        }
                    }

                    onDraggingChanged: {
                        if (dragging) {
                            lyricsScrollAnim.stop();
                            mediaIsland.userScrollingLyrics = true;
                            if (MediaService.isSyncedLyrics) {
                                lyricSnapBackTimer.restart();
                            }
                        } else if (mediaIsland.userScrollingLyrics && MediaService.isSyncedLyrics) {
                            lyricSnapBackTimer.restart();
                        }
                    }

                    onMovementStarted: {
                        lyricsScrollAnim.stop();
                        mediaIsland.userScrollingLyrics = true;
                        if (MediaService.isSyncedLyrics) {
                            lyricSnapBackTimer.restart();
                        }
                    }

                    delegate: Item {
                        id: lyricDelegate

                        required property var modelData
                        required property int index

                        readonly property bool isActive: MediaService.isSyncedLyrics
                            && index === MediaService.activeLyricIndex
                        readonly property bool clickable: MediaService.isSyncedLyrics
                            && MediaService.canSeek
                            && modelData.timeSec >= 0

                        width: lyricsList.width
                        height: lyricText.implicitHeight + 2

                        Text {
                            id: lyricText
                            width: parent.width
                            text: lyricDelegate.modelData.text
                            color: {
                                if (!MediaService.isSyncedLyrics) {
                                    return Qt.rgba(1, 1, 1, 0.74);
                                }
                                if (lyricDelegate.isActive) {
                                    return "#FFFFFF";
                                }
                                if (lyricDelegate.clickable && lyricArea.containsMouse) {
                                    return Qt.rgba(1, 1, 1, 0.64);
                                }
                                return Qt.rgba(1, 1, 1, 0.34);
                            }
                            font.family: Theme.fontFamily
                            font.pixelSize: lyricDelegate.isActive ? 13 : 12
                            font.weight: lyricDelegate.isActive
                                ? Font.DemiBold
                                : (MediaService.isSyncedLyrics ? Font.Medium : Font.Normal)
                            wrapMode: Text.Wrap
                            lineHeight: 1.24
                            textFormat: Text.PlainText

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(180) }
                            }
                        }

                        MouseArea {
                            id: lyricArea
                            anchors.fill: parent
                            enabled: lyricDelegate.clickable
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: lyricDelegate.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                mediaIsland.userScrollingLyrics = false;
                                lyricSnapBackTimer.stop();
                                MediaService.seekTo(lyricDelegate.modelData.timeSec);
                                mediaIsland.scrollToLyricIndex(lyricDelegate.index, true);
                            }
                        }
                    }
                }

                // Subtle OLED top fade
                Rectangle {
                    visible: lyricsList.visible && lyricsList.contentY > lyricsList.originY + 2
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 18
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#000000" }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // Subtle OLED bottom fade
                Rectangle {
                    visible: lyricsList.visible
                        && (lyricsList.contentY < lyricsList.originY + lyricsList.contentHeight + lyricsList.topMargin + lyricsList.bottomMargin - lyricsList.height - 2)
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 18
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: "#000000" }
                    }
                }

                // Minimal pure-QML scroll thumb
                Rectangle {
                    visible: lyricsList.visible && lyricsList.contentHeight > lyricsList.height + 1
                    anchors.right: parent.right
                    width: 2
                    radius: 1
                    y: Math.round(4 + lyricsList.visibleArea.yPosition * (parent.height - 8))
                    height: Math.max(18, Math.round(lyricsList.visibleArea.heightRatio * (parent.height - 8)))
                    color: Qt.rgba(1, 1, 1, 0.24)
                }

                // Loading state
                Text {
                    anchors.centerIn: parent
                    visible: MediaService.lyricsStatus === "loading"
                    text: "Fetching lyrics..."
                    color: Qt.rgba(1, 1, 1, 0.42)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                // Empty / unavailable lyrics state
                Text {
                    anchors.centerIn: parent
                    visible: MediaService.lyricsStatus !== "loading" && !lyricsList.visible
                    text: MediaService.hasPlayer ? "No lyrics available" : "No active lyrics"
                    color: Qt.rgba(1, 1, 1, 0.34)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Normal
                    textFormat: Text.PlainText
                }
            }

            // Bottom: Wayland-safe inline Playback Source collapsible drawer
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    id: sourceHeader
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: 10
                    color: mediaIsland.sourceDrawerOpen
                        ? Qt.rgba(1, 1, 1, 0.14)
                        : (sourceHeaderArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.07))
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: {
                                if (!MediaService.hasPlayer) return Qt.rgba(1, 1, 1, 0.22);
                                if (MediaService.isPlaying) {
                                    return MediaService.isSpotify
                                        ? MediaService.spotifyGreen
                                        : MediaService.coverAccent;
                                }
                                return Qt.rgba(1, 1, 1, 0.42);
                            }
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: MediaService.hasPlayer ? MediaService.playerName : "No Source"
                            color: MediaService.hasPlayer ? "#F5F5F7" : "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            visible: MediaService.players.length > 1
                            text: String(MediaService.players.length)
                            color: "#8E8E93"
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        MediaVectorIcon {
                            Layout.preferredWidth: 12
                            Layout.preferredHeight: 12
                            kind: "chevron"
                            iconSize: 12
                            iconColor: mediaIsland.sourceDrawerOpen ? "#F5F5F7" : "#8E8E93"
                            rotation: mediaIsland.sourceDrawerOpen ? 180 : 0

                            Behavior on rotation {
                                NumberAnimation {
                                    duration: Theme.scaledDuration(160)
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: sourceHeaderArea
                        anchors.fill: parent
                        enabled: MediaService.players.length > 0
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: MediaService.players.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: mediaIsland.sourceDrawerOpen = !mediaIsland.sourceDrawerOpen
                    }
                }

                // Inline collapsible list of MPRIS players
                Rectangle {
                    id: sourceDrawerBody
                    visible: mediaIsland.sourceDrawerAnimH > 0.5
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.round(mediaIsland.sourceDrawerAnimH)
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.05)
                    clip: true
                    antialiasing: true

                    ListView {
                        id: playerListView
                        anchors.fill: parent
                        anchors.margins: 3
                        spacing: 2
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: MediaService.players

                        delegate: Rectangle {
                            id: playerRow

                            required property var modelData
                            readonly property bool isSelected: MediaService.activePlayer === modelData
                            readonly property bool rowPlaying: MediaService.isPlayerPlaying(modelData)
                            readonly property bool rowSpotify: MediaService.isPlayerSpotify(modelData)

                            width: playerListView.width
                            height: 28
                            radius: 7
                            color: isSelected
                                ? Qt.rgba(1, 1, 1, 0.12)
                                : (playerRowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.animFast }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7

                                Rectangle {
                                    Layout.preferredWidth: 6
                                    Layout.preferredHeight: 6
                                    radius: 3
                                    color: playerRow.rowPlaying
                                        ? (playerRow.rowSpotify ? MediaService.spotifyGreen : Theme.positive)
                                        : "transparent"
                                    border.width: playerRow.rowPlaying ? 0 : 1
                                    border.color: Qt.rgba(1, 1, 1, 0.28)
                                    antialiasing: true
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: MediaService.displayNameFor(playerRow.modelData)
                                    color: playerRow.isSelected ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.68)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: playerRow.isSelected ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }

                                Text {
                                    visible: playerRow.rowPlaying
                                    text: "Live"
                                    color: playerRow.rowSpotify ? MediaService.spotifyGreen : Theme.positive
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                id: playerRowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    MediaService.selectPlayer(playerRow.modelData);
                                    mediaIsland.sourceDrawerOpen = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // INLINE REUSABLE COMPONENTS
    // =========================================================================

    component AlbumCover: Item {
        id: coverRoot

        property string artUrl: ""
        property bool isPlaying: false
        property color accentColor: Theme.systemAccent
        property real cornerRadius: 14

        scale: isPlaying ? 1.0 : 0.96
        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(220)
                easing.type: Easing.OutCubic
            }
        }

        // Rounded mask source for MultiEffect (active strictly while visible to avoid idle FBO allocations)
        Item {
            id: coverMask
            anchors.fill: parent
            visible: false
            layer.enabled: coverRoot.visible

            Rectangle {
                anchors.fill: parent
                radius: coverRoot.cornerRadius
                color: "#FFFFFF"
                antialiasing: true
            }
        }

        // Unmasked artwork + fallback placeholder
        Item {
            id: coverContent
            anchors.fill: parent
            visible: false
            layer.enabled: coverRoot.visible

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(1, 1, 1, 0.08)

                MediaVectorIcon {
                    anchors.centerIn: parent
                    kind: "music"
                    iconSize: Math.round(coverRoot.width * 0.34)
                    iconColor: Qt.rgba(1, 1, 1, 0.32)
                }
            }

            Image {
                id: coverImage
                anchors.fill: parent
                source: coverRoot.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                smooth: true
                mipmap: true
                opacity: (status === Image.Ready && coverRoot.artUrl.length > 0) ? 1.0 : 0.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: coverContent
            maskEnabled: true
            maskSource: coverMask
            maskThresholdMin: 0.45
            maskSpreadAtMin: 0.25
        }

        // Whisper-thin specular edge so dark album art never melts into #000000
        Rectangle {
            anchors.fill: parent
            radius: coverRoot.cornerRadius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.10)
            antialiasing: true
        }
    }

    component MediaPlayline: RowLayout {
        id: playline

        property real position: 0.0
        property real length: 0.0
        property bool canSeek: false
        property color accentColor: Theme.systemAccent

        signal seekRequested(real seconds)

        readonly property bool dragging: scrubArea.pressed
        property real dragRatio: 0.0

        readonly property real liveRatio: {
            if (dragging) {
                return dragRatio;
            }
            if (length <= 0.0) {
                return 0.0;
            }
            return Math.max(0.0, Math.min(1.0, position / length));
        }

        readonly property real displayPos: dragging ? (dragRatio * length) : position

        spacing: 7

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: MediaService.formatTime(playline.displayPos)
            color: playline.dragging ? "#F5F5F7" : Qt.rgba(1, 1, 1, 0.50)
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }

        Item {
            id: trackHost
            Layout.fillWidth: true
            Layout.fillHeight: true

            readonly property real trackH: (scrubArea.containsMouse || scrubArea.pressed) ? 6 : 4

            Rectangle {
                id: trackBg
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: trackHost.trackH
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.16)
                clip: true
                antialiasing: true

                Behavior on height {
                    NumberAnimation {
                        duration: Theme.scaledDuration(130)
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * playline.liveRatio)
                    radius: height / 2
                    color: playline.accentColor
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(220) }
                    }

                    Behavior on width {
                        enabled: !scrubArea.pressed
                        NumberAnimation {
                            duration: Theme.scaledDuration(120)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            MouseArea {
                id: scrubArea
                anchors.fill: parent
                enabled: playline.canSeek
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton
                cursorShape: playline.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor

                function ratioForX(mx) {
                    const w = Math.max(1, width);
                    return Math.max(0.0, Math.min(1.0, mx / w));
                }

                onPressed: mouse => {
                    playline.dragRatio = ratioForX(mouse.x);
                }

                onPositionChanged: mouse => {
                    if (pressed) {
                        playline.dragRatio = ratioForX(mouse.x);
                    }
                }

                onReleased: mouse => {
                    const targetRatio = ratioForX(mouse.x);
                    playline.dragRatio = targetRatio;
                    if (playline.length > 0.0) {
                        playline.seekRequested(targetRatio * playline.length);
                    }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            text: playline.length > 0.0 ? MediaService.formatTime(playline.length) : "--:--"
            color: Qt.rgba(1, 1, 1, 0.50)
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }
    }

    component TransportButton: Rectangle {
        id: tBtn

        property string kind: "play"
        property real buttonSize: 32
        property real iconSize: 15
        property bool primary: false

        signal triggered()

        width: buttonSize
        height: buttonSize
        radius: buttonSize / 2
        antialiasing: true
        opacity: enabled ? (tArea.pressed ? 0.90 : 1.0) : 0.30
        scale: tArea.pressed ? 0.92 : (tArea.containsMouse && enabled ? 1.04 : 1.0)

        color: {
            if (primary) {
                return tArea.containsMouse && enabled ? "#FFFFFF" : "#F5F5F7";
            }
            if (tArea.containsMouse && enabled) {
                return Qt.rgba(1, 1, 1, 0.14);
            }
            return Qt.rgba(1, 1, 1, 0.04);
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(110)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on color {
            ColorAnimation { duration: Theme.animFast }
        }

        Behavior on opacity {
            NumberAnimation { duration: Theme.animFast }
        }

        MediaVectorIcon {
            anchors.centerIn: parent
            kind: tBtn.kind
            iconSize: tBtn.iconSize
            iconColor: tBtn.primary ? "#000000" : "#F5F5F7"
        }

        MouseArea {
            id: tArea
            anchors.fill: parent
            enabled: tBtn.enabled
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: tBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: tBtn.triggered()
        }
    }

    component MediaVectorIcon: Item {
        id: iconRoot

        // Supported kinds: "music" | "spotify" | "play" | "pause" | "prev" | "next" | "chevron"
        property string kind: "music"
        property color iconColor: "#F5F5F7"
        property real iconSize: 16

        readonly property real u: iconSize / 24.0

        implicitWidth: iconSize
        implicitHeight: iconSize
        width: iconSize
        height: iconSize

        // 1. Music Note (SF Symbols music.note — crisp solid beamed eighth notes)
        Item {
            visible: iconRoot.kind === "music"
            anchors.fill: parent

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                // Slanted top beam
                ShapePath {
                    fillColor: iconRoot.iconColor
                    strokeColor: "transparent"
                    strokeWidth: 0
                    startX: 8.6 * iconRoot.u
                    startY: 5.8 * iconRoot.u
                    PathLine { x: 19.6 * iconRoot.u; y: 3.4 * iconRoot.u }
                    PathLine { x: 19.6 * iconRoot.u; y: 7.0 * iconRoot.u }
                    PathLine { x: 8.6 * iconRoot.u; y: 9.4 * iconRoot.u }
                    PathLine { x: 8.6 * iconRoot.u; y: 5.8 * iconRoot.u }
                }

                // Left stem
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: iconRoot.iconColor
                    strokeWidth: 2.0 * iconRoot.u
                    capStyle: ShapePath.RoundCap
                    startX: 9.6 * iconRoot.u
                    startY: 7.2 * iconRoot.u
                    PathLine { x: 9.6 * iconRoot.u; y: 17.6 * iconRoot.u }
                }

                // Right stem
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: iconRoot.iconColor
                    strokeWidth: 2.0 * iconRoot.u
                    capStyle: ShapePath.RoundCap
                    startX: 18.6 * iconRoot.u
                    startY: 4.8 * iconRoot.u
                    PathLine { x: 18.6 * iconRoot.u; y: 15.4 * iconRoot.u }
                }
            }

            // Left tilted oval notehead
            Rectangle {
                x: 4.1 * iconRoot.u
                y: 15.2 * iconRoot.u
                width: 6.4 * iconRoot.u
                height: 4.8 * iconRoot.u
                radius: 2.4 * iconRoot.u
                rotation: -18
                color: iconRoot.iconColor
                antialiasing: true
            }

            // Right tilted oval notehead
            Rectangle {
                x: 13.1 * iconRoot.u
                y: 13.0 * iconRoot.u
                width: 6.4 * iconRoot.u
                height: 4.8 * iconRoot.u
                radius: 2.4 * iconRoot.u
                rotation: -18
                color: iconRoot.iconColor
                antialiasing: true
            }
        }

        // 2. Spotify Logo (Solid #1DB954 circle + 3 curved sound-wave arcs)
        Item {
            visible: iconRoot.kind === "spotify"
            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: iconRoot.iconColor
                antialiasing: true
            }

            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#000000"
                    strokeWidth: 2.25 * iconRoot.u
                    capStyle: ShapePath.RoundCap
                    startX: 5.5 * iconRoot.u
                    startY: 9.2 * iconRoot.u
                    PathQuad {
                        controlX: 12.2 * iconRoot.u
                        controlY: 7.0 * iconRoot.u
                        x: 18.7 * iconRoot.u
                        y: 10.1 * iconRoot.u
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#000000"
                    strokeWidth: 1.95 * iconRoot.u
                    capStyle: ShapePath.RoundCap
                    startX: 6.8 * iconRoot.u
                    startY: 13.0 * iconRoot.u
                    PathQuad {
                        controlX: 12.1 * iconRoot.u
                        controlY: 11.3 * iconRoot.u
                        x: 17.4 * iconRoot.u
                        y: 13.8 * iconRoot.u
                    }
                }

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#000000"
                    strokeWidth: 1.65 * iconRoot.u
                    capStyle: ShapePath.RoundCap
                    startX: 8.1 * iconRoot.u
                    startY: 16.5 * iconRoot.u
                    PathQuad {
                        controlX: 12.0 * iconRoot.u
                        controlY: 15.2 * iconRoot.u
                        x: 16.0 * iconRoot.u
                        y: 17.2 * iconRoot.u
                    }
                }
            }
        }

        // 3. Play (Solid optically-centered rounded triangle)
        Shape {
            visible: iconRoot.kind === "play"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: iconRoot.iconColor
                strokeColor: iconRoot.iconColor
                strokeWidth: 2.2 * iconRoot.u
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap
                startX: 8.4 * iconRoot.u
                startY: 5.8 * iconRoot.u
                PathLine { x: 18.8 * iconRoot.u; y: 12.0 * iconRoot.u }
                PathLine { x: 8.4 * iconRoot.u; y: 18.2 * iconRoot.u }
                PathLine { x: 8.4 * iconRoot.u; y: 5.8 * iconRoot.u }
            }
        }

        // 4. Pause (Two crisp solid rounded vertical bars)
        Item {
            visible: iconRoot.kind === "pause"
            anchors.fill: parent

            Rectangle {
                x: 6.2 * iconRoot.u
                y: 5.2 * iconRoot.u
                width: 4.3 * iconRoot.u
                height: 13.6 * iconRoot.u
                radius: 1.6 * iconRoot.u
                color: iconRoot.iconColor
                antialiasing: true
            }

            Rectangle {
                x: 13.5 * iconRoot.u
                y: 5.2 * iconRoot.u
                width: 4.3 * iconRoot.u
                height: 13.6 * iconRoot.u
                radius: 1.6 * iconRoot.u
                color: iconRoot.iconColor
                antialiasing: true
            }
        }

        // 5. Previous (SF backward.fill — double rounded left triangles)
        Shape {
            visible: iconRoot.kind === "prev"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: iconRoot.iconColor
                strokeColor: iconRoot.iconColor
                strokeWidth: 1.5 * iconRoot.u
                joinStyle: ShapePath.RoundJoin
                startX: 4.2 * iconRoot.u
                startY: 12.0 * iconRoot.u
                PathLine { x: 11.4 * iconRoot.u; y: 7.2 * iconRoot.u }
                PathLine { x: 11.4 * iconRoot.u; y: 16.8 * iconRoot.u }
                PathLine { x: 4.2 * iconRoot.u; y: 12.0 * iconRoot.u }
            }

            ShapePath {
                fillColor: iconRoot.iconColor
                strokeColor: iconRoot.iconColor
                strokeWidth: 1.5 * iconRoot.u
                joinStyle: ShapePath.RoundJoin
                startX: 12.4 * iconRoot.u
                startY: 12.0 * iconRoot.u
                PathLine { x: 19.6 * iconRoot.u; y: 7.2 * iconRoot.u }
                PathLine { x: 19.6 * iconRoot.u; y: 16.8 * iconRoot.u }
                PathLine { x: 12.4 * iconRoot.u; y: 12.0 * iconRoot.u }
            }
        }

        // 6. Next (SF forward.fill — double rounded right triangles)
        Shape {
            visible: iconRoot.kind === "next"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: iconRoot.iconColor
                strokeColor: iconRoot.iconColor
                strokeWidth: 1.5 * iconRoot.u
                joinStyle: ShapePath.RoundJoin
                startX: 11.6 * iconRoot.u
                startY: 12.0 * iconRoot.u
                PathLine { x: 4.4 * iconRoot.u; y: 7.2 * iconRoot.u }
                PathLine { x: 4.4 * iconRoot.u; y: 16.8 * iconRoot.u }
                PathLine { x: 11.6 * iconRoot.u; y: 12.0 * iconRoot.u }
            }

            ShapePath {
                fillColor: iconRoot.iconColor
                strokeColor: iconRoot.iconColor
                strokeWidth: 1.5 * iconRoot.u
                joinStyle: ShapePath.RoundJoin
                startX: 19.8 * iconRoot.u
                startY: 12.0 * iconRoot.u
                PathLine { x: 12.6 * iconRoot.u; y: 7.2 * iconRoot.u }
                PathLine { x: 12.6 * iconRoot.u; y: 16.8 * iconRoot.u }
                PathLine { x: 19.8 * iconRoot.u; y: 12.0 * iconRoot.u }
            }
        }

        // 7. Chevron (Clean SF downward chevron)
        Shape {
            visible: iconRoot.kind === "chevron"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: iconRoot.iconColor
                strokeWidth: 2.2 * iconRoot.u
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                startX: 6.5 * iconRoot.u
                startY: 9.5 * iconRoot.u
                PathLine { x: 12.0 * iconRoot.u; y: 15.0 * iconRoot.u }
                PathLine { x: 17.5 * iconRoot.u; y: 9.5 * iconRoot.u }
            }
        }
    }
}
