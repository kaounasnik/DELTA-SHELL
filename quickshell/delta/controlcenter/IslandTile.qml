import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../core"
import "../components"
import "../services"

Item {
    id: tile

    required property var islandMeta
    property bool docked: false
    property bool detached: false
    property bool actionActive: false
    property bool toggleActive: false
    property bool isHome: false
    property bool inHomeTab: false

    readonly property bool isActionTile: islandMeta.islandType === "action"
    readonly property bool isToggleTile: islandMeta.islandType === "toggle"
    readonly property bool isPowerTile: islandMeta.id === "power"
    readonly property bool isAirplaneTile: islandMeta.id === "airplane"
    readonly property bool isAutoRotateTile: islandMeta.id === "autorotate"
    readonly property bool isColorPickerTile: islandMeta.id === "colorpicker"
    readonly property bool isGaugeTile: islandMeta.id === "timer" || islandMeta.id === "countdown"
    readonly property bool isVoiceRecTile: islandMeta.id === "voicerec"
    readonly property bool isVideoRecTile: islandMeta.id === "videorec"
    readonly property bool isProdGridTile: islandMeta.id === "prodgrid"
    readonly property bool isProdSpiderTile: islandMeta.id === "prodspider"
    readonly property bool isBtDevicesTile: islandMeta.id === "btdevices"
    readonly property bool isWeatherTile: islandMeta.id === "weather"
    readonly property bool isIssTile: islandMeta.id === "iss"
    readonly property bool isAntigravityTile: islandMeta.id === "antigravity"
    readonly property bool isPackagesTile: islandMeta.id === "packages"
    readonly property bool isFlightsTile: islandMeta.id === "flights"
    readonly property bool isCryptoTile: islandMeta.id === "crypto"
    readonly property bool isStocksTile: islandMeta.id === "stocks"
    readonly property bool isDownloadsTile: islandMeta.id === "downloads"
    readonly property bool isDinoTile: islandMeta.id === "dino"
    readonly property bool isPacmanTile: islandMeta.id === "pacman"
    readonly property bool isTetrisTile: islandMeta.id === "tetris"
    readonly property bool isActive: isActionTile
        ? actionActive
        : (isToggleTile ? toggleActive : (docked || detached))
    readonly property color accentColor: islandMeta.id === "media"
        ? MediaService.coverAccent
        : (islandMeta.id === "weather" && WeatherService.hasData
            ? WeatherService.current.accentColor
            : Theme.accentByToken(islandMeta.accentToken))
    property real pulseScale: 1.0

    // Bare cell — no outer card rectangle, strictly circle + centered label
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.topMargin: 6
        anchors.bottomMargin: 4
        spacing: 7

        // Bare 48x48 minimal island circle
        Item {
            id: circleWrapper
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48

            scale: tile.pulseScale

            SequentialAnimation {
                id: homePulseAnim
                NumberAnimation {
                    target: tile
                    property: "pulseScale"
                    to: 1.12
                    duration: 90
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: tile
                    property: "pulseScale"
                    to: 1.0
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }

            // Pure #000000 circular minimal island body (or Apple HIG solid/frosted fill for toggle tiles)
            Rectangle {
                id: islandCircle
                anchors.fill: parent
                radius: width / 2
                color: {
                    if (tile.isToggleTile) {
                        if (tile.isActive) {
                            if (tileArea.pressed) return Qt.darker(tile.accentColor, 1.08);
                            return tileArea.containsMouse ? Qt.lighter(tile.accentColor, 1.06) : tile.accentColor;
                        }
                        if (tileArea.pressed) return Qt.rgba(1, 1, 1, 0.14);
                        return tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10);
                    }
                    return Theme.bgPill;
                }
                border.width: tile.isToggleTile ? 0 : 1
                border.color: {
                    if (tile.isToggleTile) {
                        return "transparent";
                    }
                    if (tile.isPowerTile) {
                        if (tileArea.pressed) return Theme.accentSurface(tile.accentColor, 0.72);
                        if (tile.isActive || tileArea.containsMouse) return Theme.accentSurface(tile.accentColor, 0.58);
                        return Theme.accentSurface(tile.accentColor, 0.22);
                    }
                    if (tile.isActive) {
                        return Theme.accentSurface(tile.accentColor, tileArea.containsMouse ? 0.85 : 0.65);
                    }
                    if (tile.isActionTile && tileArea.containsMouse) {
                        return Theme.accentSurface(tile.accentColor, 0.55);
                    }
                    return tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Theme.borderHairline;
                }
                antialiasing: true
                transformOrigin: Item.Center

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(150)
                        easing.type: Easing.OutCubic
                    }
                }

                states: [
                    State {
                        name: "pressed"
                        when: tileArea.pressed
                        PropertyChanges {
                            islandCircle.scale: tile.isPowerTile ? 0.93 : 0.94
                        }
                    },
                    State {
                        name: "hovered"
                        when: tileArea.containsMouse
                        PropertyChanges {
                            islandCircle.scale: tile.isPowerTile ? 1.04 : 1.06
                        }
                    }
                ]

                transitions: [
                    Transition {
                        to: "pressed"
                        NumberAnimation {
                            property: "scale"
                            duration: Theme.scaledDuration(65)
                            easing.type: Easing.OutQuad
                        }
                    },
                    Transition {
                        from: "*"
                        to: "*"
                        NumberAnimation {
                            property: "scale"
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                ]

                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(140)
                        easing.type: Easing.OutCubic
                    }
                }

                // Soft inner semantic tint when active (non-toggle tiles only)
                Rectangle {
                    visible: !tile.isToggleTile
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: width / 2
                    color: {
                        if (tile.isPowerTile) {
                            if (tileArea.pressed) return Theme.accentSurface(tile.accentColor, 0.28);
                            if (tile.isActive || tileArea.containsMouse) return Theme.accentSurface(tile.accentColor, 0.20);
                            return Theme.accentSurface(tile.accentColor, 0.08);
                        }
                        if (tile.isActive) {
                            return Theme.accentSurface(tile.accentColor, tileArea.containsMouse ? 0.26 : 0.20);
                        }
                        if (tile.isActionTile && tileArea.containsMouse) {
                            return Theme.accentSurface(tile.accentColor, 0.14);
                        }
                        return "transparent";
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                PowerActionIcon {
                    visible: tile.isPowerTile
                    anchors.centerIn: parent
                    kind: "poweroff"
                    iconSize: 20
                    strokeWidth: 1.85
                    iconColor: (tile.isActive || tileArea.containsMouse || tileArea.pressed)
                        ? tile.accentColor
                        : Theme.accentSurface(tile.accentColor, 0.78)

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                AirplaneIcon {
                    visible: tile.isAirplaneTile
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                AutoRotateIcon {
                    visible: tile.isAutoRotateTile
                    anchors.centerIn: parent
                    iconSize: 21
                    strokeWidth: 2.0
                    iconColor: tile.isActive
                        ? "#FFFFFF"
                        : (tileArea.containsMouse ? Theme.textPrimary : Qt.rgba(1, 1, 1, 0.72))

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                ColorPickerIcon {
                    visible: tile.isColorPickerTile
                    anchors.centerIn: parent
                    iconSize: 20
                    strokeWidth: 1.9
                    iconColor: (tile.isActive || tileArea.containsMouse)
                        ? tile.accentColor
                        : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                TimerGaugeIcon {
                    visible: tile.isGaugeTile
                    anchors.centerIn: parent
                    iconSize: 20
                    strokeWidth: 1.95
                    iconColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                VoiceRecIcon {
                    visible: tile.isVoiceRecTile
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: (tile.isActive || tileArea.containsMouse)
                        ? tile.accentColor
                        : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                VideoCameraIcon {
                    visible: tile.isVideoRecTile
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: tile.isActive
                        ? (RecordingService.videoRecording ? tile.accentColor : Theme.positive)
                        : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Rectangle {
                    visible: tile.isProdGridTile
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    radius: 4.5
                    color: tile.isActive ? tile.accentColor : Theme.tileOffIcon
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                SpiderWebIcon {
                    visible: tile.isProdSpiderTile
                    anchors.centerIn: parent
                    iconSize: 21
                    strokeWidth: 1.65
                    iconColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                BluetoothDeviceIcon {
                    visible: tile.isBtDevicesTile
                    anchors.centerIn: parent
                    deviceType: BluetoothService.connectedCount > 0
                        ? BluetoothService.classifyDevice(BluetoothService.connectedDevices[0])
                        : "earbuds"
                    iconSize: 21
                    iconColor: tile.isActive ? "#D1D1D6" : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                WeatherIcon {
                    visible: tile.isWeatherTile
                    anchors.centerIn: parent
                    wmoCode: WeatherService.hasData ? WeatherService.current.code : 2
                    isDay: WeatherService.hasData ? WeatherService.current.isDay : true
                    iconSize: 22
                    opacity: tile.isActive ? 1.0 : 0.58

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                IssIcon {
                    visible: tile.isIssTile
                    anchors.centerIn: parent
                    mode: "orbit"
                    iconSize: 28
                    earthColor: Theme.positive
                    ringColor: "#FFFFFF"
                    sideDotColor: "#8E8E93"
                    activeTint: tile.isActive
                }

                AntigravityLogo {
                    visible: tile.isAntigravityTile
                    anchors.centerIn: parent
                    iconSize: 22
                    opacity: tile.isActive ? 1.0 : 0.62

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                PackageBoxIcon {
                    visible: tile.isPackagesTile
                    anchors.centerIn: parent
                    iconSize: 20
                    iconColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                AirplaneIcon {
                    visible: tile.isFlightsTile
                    anchors.centerIn: parent
                    iconSize: 20
                    rotation: -35
                    iconColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                // Crypto vector coin-diamond glyph
                Shape {
                    id: cryptoTileShape
                    visible: tile.isCryptoTile
                    anchors.centerIn: parent
                    width: 21
                    height: 21
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on glyphColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: cryptoTileShape.glyphColor
                        strokeWidth: 1.9
                        capStyle: ShapePath.RoundCap

                        PathAngleArc {
                            centerX: 10.5
                            centerY: 10.5
                            radiusX: 8.5
                            radiusY: 8.5
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }

                    ShapePath {
                        fillColor: cryptoTileShape.glyphColor
                        strokeColor: "transparent"

                        startX: 10.5
                        startY: 5.0
                        PathLine { x: 14.8; y: 10.5 }
                        PathLine { x: 10.5; y: 16.0 }
                        PathLine { x: 6.2; y: 10.5 }
                        PathLine { x: 10.5; y: 5.0 }
                    }
                }

                // Stocks Apple-style rising sparkline glyph
                Shape {
                    id: stocksTileShape
                    visible: tile.isStocksTile
                    anchors.centerIn: parent
                    width: 21
                    height: 21
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on glyphColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: stocksTileShape.glyphColor
                        strokeWidth: 2.2
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin

                        startX: 2.5
                        startY: 15.0
                        PathLine { x: 8.0; y: 10.0 }
                        PathLine { x: 11.8; y: 13.0 }
                        PathLine { x: 18.5; y: 5.0 }
                    }
                }

                // Downloads Apple SF-style downward arrow glyph
                Shape {
                    id: downloadsTileShape
                    visible: tile.isDownloadsTile
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    preferredRendererType: Shape.CurveRenderer
                    antialiasing: true

                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon

                    Behavior on glyphColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: downloadsTileShape.glyphColor
                        strokeWidth: 2.2
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin

                        startX: 10.0
                        startY: 3.5
                        PathLine { x: 10.0; y: 15.2 }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: downloadsTileShape.glyphColor
                        strokeWidth: 2.2
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin

                        startX: 5.2
                        startY: 10.8
                        PathLine { x: 10.0; y: 15.6 }
                        PathLine { x: 14.8; y: 10.8 }
                    }
                }

                // Dino Run crisp pixel T-Rex silhouette
                Canvas {
                    id: dinoTileCanvas
                    visible: tile.isDinoTile
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    renderStrategy: Canvas.Cooperative

                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon
                    onGlyphColorChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.imageSmoothingEnabled = false;
                        ctx.fillStyle = glyphColor;
                        const rows = [
                            "          ########  ",
                            "         ########## ",
                            "         ## ####### ",
                            "         ########## ",
                            "         ########## ",
                            "         #####      ",
                            "         ########   ",
                            "        ######      ",
                            "#      ########     ",
                            "#     ##########    ",
                            "##   ############   ",
                            "### ########### #   ",
                            "###############     ",
                            " #############      ",
                            "  ###########       ",
                            "   #########        ",
                            "    #######         ",
                            "    ###  ##         ",
                            "    ##   ##         ",
                            "    ##   ##         ",
                            "    ##   ##         ",
                            "    ###  ###        "
                        ];
                        for (let r = 0; r < rows.length; ++r) {
                            const line = rows[r];
                            for (let c = 0; c < line.length; ++c) {
                                if (line.charAt(c) === "#") {
                                    ctx.fillRect(1 + c, r, 1, 1);
                                }
                            }
                        }
                    }
                }

                // Pac-Man crisp arcade emblem
                Canvas {
                    id: pacmanTileCanvas
                    visible: tile.isPacmanTile
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    renderStrategy: Canvas.Cooperative

                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon
                    onGlyphColorChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = glyphColor;
                        ctx.beginPath();
                        ctx.moveTo(11, 11);
                        ctx.arc(11, 11, 9, 0.22 * Math.PI, 1.78 * Math.PI, false);
                        ctx.closePath();
                        ctx.fill();
                    }
                }

                // Tetris crisp jewel T-tetromino emblem
                Canvas {
                    id: tetrisTileCanvas
                    visible: tile.isTetrisTile
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    renderStrategy: Canvas.Cooperative

                    property bool tileActive: tile.isActive
                    property color glyphColor: tile.isActive ? tile.accentColor : Theme.tileOffIcon
                    onTileActiveChanged: requestPaint()
                    onGlyphColorChanged: requestPaint()
                    onVisibleChanged: if (visible) requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const cells = [[1, 0], [0, 1], [1, 1], [2, 1]];
                        const sz = 6;
                        const ox = 2;
                        const oy = 5;
                        for (let i = 0; i < cells.length; ++i) {
                            const x = ox + cells[i][0] * sz + 0.5;
                            const y = oy + cells[i][1] * sz + 0.5;
                            const s = sz - 1.0;
                            ctx.fillStyle = tileActive
                                ? ((i === 0) ? "#00F0F0" : "#BF5AF2")
                                : glyphColor;
                            ctx.fillRect(x, y, s, s);
                            if (tileActive) {
                                ctx.fillStyle = "rgba(255,255,255,0.34)";
                                ctx.fillRect(x, y, s, 1.2);
                            }
                        }
                    }
                }

                IconGlyph {
                    visible: !tile.isPowerTile
                        && !tile.isAirplaneTile
                        && !tile.isAutoRotateTile
                        && !tile.isColorPickerTile
                        && !tile.isGaugeTile
                        && !tile.isVoiceRecTile
                        && !tile.isVideoRecTile
                        && !tile.isProdGridTile
                        && !tile.isProdSpiderTile
                        && !tile.isBtDevicesTile
                        && !tile.isWeatherTile
                        && !tile.isIssTile
                        && !tile.isAntigravityTile
                        && !tile.isPackagesTile
                        && !tile.isFlightsTile
                        && !tile.isCryptoTile
                        && !tile.isStocksTile
                        && !tile.isDownloadsTile
                        && !tile.isDinoTile
                        && !tile.isPacmanTile
                        && !tile.isTetrisTile
                    anchors.centerIn: parent
                    glyph: tile.islandMeta.icon || "\uf111"
                    color: {
                        if (tile.isToggleTile) {
                            if (tile.isActive) return "#FFFFFF";
                            return tileArea.containsMouse ? Theme.textPrimary : Qt.rgba(1, 1, 1, 0.72);
                        }
                        if (tile.isActive) return tile.accentColor;
                        if (tile.isActionTile && tileArea.containsMouse) return tile.accentColor;
                        return Theme.tileOffIcon;
                    }
                    size: 17

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }
            }

            // Detached/pinned badge shown exclusively for standard detached islands
            Rectangle {
                id: pinBadge
                visible: !tile.isActionTile && !tile.isToggleTile && tile.detached
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -2
                anchors.rightMargin: -2
                width: 17
                height: 17
                radius: 8.5
                color: Theme.bgPill
                border.width: 1
                border.color: Theme.accentSurface(tile.accentColor, 0.72)

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf08d"
                    color: tile.accentColor
                    size: 8
                }
            }

            // Minimal Home membership dot shown strictly on non-Home tabs
            Rectangle {
                id: homeDot
                visible: tile.isHome && !tile.inHomeTab
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.bottomMargin: 1
                anchors.rightMargin: 1
                width: 8
                height: 8
                radius: 4
                color: Theme.bgPill
                border.width: 1
                border.color: Theme.borderHairline

                Rectangle {
                    anchors.centerIn: parent
                    width: 4
                    height: 4
                    radius: 2
                    color: tile.isActive ? tile.accentColor : Theme.textMuted
                }
            }
        }

        // Island name centered cleanly underneath (max 2 lines)
        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop | Qt.AlignHCenter
            text: tile.islandMeta.name
            color: (tile.isActive || (tile.isActionTile && tileArea.containsMouse))
                ? Theme.textPrimary
                : Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontXs
            font.weight: tile.isActive ? Font.Medium : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Item {
            Layout.fillHeight: true
        }
    }

    MouseArea {
        id: tileArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                ShellState.toggleHome(tile.islandMeta.id);
                homePulseAnim.restart();
                return;
            }

            if (tile.isActionTile) {
                ShellState.triggerActionIsland(tile.islandMeta.id);
                return;
            }

            if (tile.isToggleTile) {
                if (tile.islandMeta.id === "autorotate") {
                    AutoRotateService.toggle();
                } else if (tile.islandMeta.id === "tray") {
                    ShellState.toggleTray();
                }
                return;
            }

            if (tile.isVoiceRecTile) {
                ShellState.controlCenterOpen = false;
                RecordingService.stageVoiceRecorder();
                return;
            }

            if (tile.isActive) {
                ShellState.closeIsland(tile.islandMeta.id);
            } else {
                ShellState.activateIsland(tile.islandMeta.id);
            }
        }
    }
}
