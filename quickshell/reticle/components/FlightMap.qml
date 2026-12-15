import QtQuick
import "../core"

Rectangle {
    id: mapRoot

    // Public flight map inputs
    property string originIata: ""
    property string destIata: ""
    property real originLat: NaN
    property real originLon: NaN
    property real destLat: NaN
    property real destLon: NaN
    property real currentLat: NaN
    property real currentLon: NaN
    property real headingDeg: 90.0
    property var routePoints: []
    property real progress: 0.0
    property bool liveAdsb: false
    property color statusAccent: Theme.flightSkyBlue

    // View mode & zoom state
    property bool followPlane: true
    property int followZoom: 6

    readonly property bool hasOrigin: isFinite(originLat) && isFinite(originLon)
    readonly property bool hasDest: isFinite(destLat) && isFinite(destLon)
    readonly property bool hasCurrent: isFinite(currentLat) && isFinite(currentLon)
    readonly property bool hasAnyCoord: hasCurrent || (hasOrigin && hasDest)

    // Exact Web Mercator projection helpers
    function clampLat(lat) {
        return Math.max(-85.0511, Math.min(85.0511, Number(lat) || 0));
    }

    function lonToTileX(lon, z) {
        const n = Math.pow(2, z);
        return ((Number(lon) || 0) + 180.0) / 360.0 * n;
    }

    function latToTileY(lat, z) {
        const n = Math.pow(2, z);
        const rad = clampLat(lat) * Math.PI / 180.0;
        return (1.0 - Math.log(Math.tan(rad) + 1.0 / Math.cos(rad)) / Math.PI) / 2.0 * n;
    }

    function tileYToLat(ty, z) {
        const n = Math.pow(2, z);
        const a = Math.PI - 2.0 * Math.PI * ty / n;
        return 180.0 / Math.PI * Math.atan(0.5 * (Math.exp(a) - Math.exp(-a)));
    }

    // Compute best fit zoom so origin & destination sit comfortably inside viewport
    readonly property int fitZoom: {
        if (!hasOrigin || !hasDest || width < 40 || height < 40) {
            return 4;
        }
        const availW = Math.max(60, width - 64);
        const availH = Math.max(40, height - 48);
        for (let z = 8; z >= 2; --z) {
            const n = Math.pow(2, z);
            const x1 = lonToTileX(originLon, z);
            const x2 = lonToTileX(destLon, z);
            let dx = Math.abs(x2 - x1);
            if (dx > n * 0.5) dx = n - dx;
            const dy = Math.abs(latToTileY(destLat, z) - latToTileY(originLat, z));
            if (dx * 256.0 <= availW && dy * 256.0 <= availH) {
                return z;
            }
        }
        return 2;
    }

    readonly property int activeZoom: followPlane ? Math.max(2, Math.min(10, followZoom)) : fitZoom

    readonly property real centerLat: {
        if (followPlane && hasCurrent) {
            return currentLat;
        }
        if (hasOrigin && hasDest) {
            const z = activeZoom;
            const midTy = (latToTileY(originLat, z) + latToTileY(destLat, z)) * 0.5;
            return tileYToLat(midTy, z);
        }
        return hasCurrent ? currentLat : 37.9364;
    }

    readonly property real centerLon: {
        if (followPlane && hasCurrent) {
            return currentLon;
        }
        if (hasOrigin && hasDest) {
            let dLon = destLon - originLon;
            if (dLon > 180) dLon -= 360;
            if (dLon < -180) dLon += 360;
            let mid = originLon + dLon * 0.5;
            if (mid > 180) mid -= 360;
            if (mid < -180) mid += 360;
            return mid;
        }
        return hasCurrent ? currentLon : 23.9445;
    }

    readonly property real centerTileX: lonToTileX(centerLon, activeZoom)
    readonly property real centerTileY: latToTileY(centerLat, activeZoom)
    readonly property int baseTileX: Math.floor(centerTileX)
    readonly property int baseTileY: Math.floor(centerTileY)
    readonly property int maxTiles: Math.pow(2, activeZoom)

    function projectPoint(lat, lon) {
        const n = maxTiles;
        const tx = lonToTileX(lon, activeZoom);
        const ty = latToTileY(lat, activeZoom);
        let dx = tx - centerTileX;
        if (dx > n * 0.5) dx -= n;
        if (dx < -n * 0.5) dx += n;
        return {
            x: width * 0.5 + dx * 256.0,
            y: height * 0.5 + (ty - centerTileY) * 256.0
        };
    }

    readonly property var planeScreenPos: hasCurrent
        ? projectPoint(currentLat, currentLon)
        : ({ x: width * 0.5, y: height * 0.5 })

    function repaintVectors() {
        if (visible && width > 4 && height > 4) {
            gridCanvas.requestPaint();
            routeCanvas.requestPaint();
        }
    }

    onVisibleChanged: if (visible) Qt.callLater(repaintVectors)
    onWidthChanged: repaintVectors()
    onHeightChanged: repaintVectors()
    onOriginLatChanged: repaintVectors()
    onOriginLonChanged: repaintVectors()
    onDestLatChanged: repaintVectors()
    onDestLonChanged: repaintVectors()
    onCurrentLatChanged: repaintVectors()
    onCurrentLonChanged: repaintVectors()
    onRoutePointsChanged: repaintVectors()
    onProgressChanged: repaintVectors()
    onActiveZoomChanged: repaintVectors()
    onFollowPlaneChanged: repaintVectors()
    onStatusAccentChanged: repaintVectors()

    radius: 14
    clip: true
    color: "#0A0D12"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)
    antialiasing: true

    // =========================================================================
    // 1. FALLBACK DARK GEODESIC GRID (ALWAYS VISIBLE BEHIND / OFFLINE)
    // =========================================================================
    Canvas {
        id: gridCanvas
        anchors.fill: parent
        z: 1

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.strokeStyle = "rgba(255, 255, 255, 0.05)";
            ctx.lineWidth = 1;
            const step = 28;
            ctx.beginPath();
            for (let x = step * 0.5; x < width; x += step) {
                ctx.moveTo(x, 0);
                ctx.lineTo(x, height);
            }
            for (let y = step * 0.5; y < height; y += step) {
                ctx.moveTo(0, y);
                ctx.lineTo(width, y);
            }
            ctx.stroke();
        }
    }

    // =========================================================================
    // 2. 3x3 CARTO DARK MATTER SLIPPY-MAP TILE MOSAIC
    // =========================================================================
    Item {
        id: tileLayer
        anchors.fill: parent
        visible: mapRoot.hasAnyCoord
        z: 2

        Repeater {
            model: 9

            delegate: Image {
                required property int index
                readonly property int col: (index % 3) - 1
                readonly property int row: Math.floor(index / 3) - 1
                readonly property int rawTx: mapRoot.baseTileX + col
                readonly property int rawTy: mapRoot.baseTileY + row
                readonly property bool validY: rawTy >= 0 && rawTy < mapRoot.maxTiles
                readonly property int wrappedTx: ((rawTx % mapRoot.maxTiles) + mapRoot.maxTiles) % mapRoot.maxTiles

                x: Math.round(mapRoot.width * 0.5 + (rawTx - mapRoot.centerTileX) * 256.0)
                y: Math.round(mapRoot.height * 0.5 + (rawTy - mapRoot.centerTileY) * 256.0)
                width: 256
                height: 256
                fillMode: Image.Stretch
                asynchronous: true
                cache: true
                smooth: true
                visible: validY && status === Image.Ready
                source: (mapRoot.visible && mapRoot.hasAnyCoord && validY)
                    ? ("https://basemaps.cartocdn.com/dark_all/" + mapRoot.activeZoom + "/" + wrappedTx + "/" + rawTy + "@2x.png")
                    : ""
            }
        }
    }

    // =========================================================================
    // 3. VECTOR GREAT-CIRCLE ROUTE & AIRPORT PINS (WEB MERCATOR PROJECTED)
    // =========================================================================
    Canvas {
        id: routeCanvas
        anchors.fill: parent
        visible: mapRoot.hasAnyCoord
        z: 3

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);

            // Build projected polyline from routePoints or origin/dest fallback
            let rawPts = Array.isArray(mapRoot.routePoints) ? mapRoot.routePoints : [];
            if (rawPts.length < 2 && mapRoot.hasOrigin && mapRoot.hasDest) {
                rawPts = [
                    [mapRoot.originLat, mapRoot.originLon],
                    [mapRoot.destLat, mapRoot.destLon]
                ];
            }

            if (rawPts.length >= 2) {
                const proj = [];
                for (let i = 0; i < rawPts.length; ++i) {
                    const pt = rawPts[i];
                    if (Array.isArray(pt) && pt.length >= 2) {
                        proj.push(mapRoot.projectPoint(pt[0], pt[1]));
                    }
                }

                if (proj.length >= 2) {
                    const pFrac = Math.max(0.0, Math.min(1.0, Number(mapRoot.progress) || 0.0));
                    const splitFloat = pFrac * (proj.length - 1);
                    const splitIdx = Math.floor(splitFloat);
                    const planePt = mapRoot.hasCurrent
                        ? mapRoot.planeScreenPos
                        : proj[Math.min(proj.length - 1, Math.round(splitFloat))];

                    // Remaining segment (current -> destination) in crisp dashed white
                    if (pFrac < 0.995) {
                        ctx.save();
                        ctx.strokeStyle = "rgba(255, 255, 255, 0.34)";
                        ctx.lineWidth = 2.0;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.setLineDash([5, 5]);
                        ctx.beginPath();
                        ctx.moveTo(planePt.x, planePt.y);
                        for (let j = splitIdx + 1; j < proj.length; ++j) {
                            ctx.lineTo(proj[j].x, proj[j].y);
                        }
                        ctx.stroke();
                        ctx.restore();
                    }

                    // Flown segment (origin -> current) in semantic Flighty color
                    if (pFrac > 0.005) {
                        const c = Qt.color(mapRoot.statusAccent);
                        const accentCss = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",1.0)";
                        const glowCss = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",0.24)";

                        // Soft halo
                        ctx.save();
                        ctx.strokeStyle = glowCss;
                        ctx.lineWidth = 5.5;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.beginPath();
                        ctx.moveTo(proj[0].x, proj[0].y);
                        for (let k = 1; k <= Math.min(splitIdx, proj.length - 1); ++k) {
                            ctx.lineTo(proj[k].x, proj[k].y);
                        }
                        ctx.lineTo(planePt.x, planePt.y);
                        ctx.stroke();

                        // Crisp core stroke
                        ctx.strokeStyle = accentCss;
                        ctx.lineWidth = 2.5;
                        ctx.beginPath();
                        ctx.moveTo(proj[0].x, proj[0].y);
                        for (let m = 1; m <= Math.min(splitIdx, proj.length - 1); ++m) {
                            ctx.lineTo(proj[m].x, proj[m].y);
                        }
                        ctx.lineTo(planePt.x, planePt.y);
                        ctx.stroke();
                        ctx.restore();
                    }
                }
            }

            // Helper to draw an airport pin + compact IATA pill when inside viewport
            function drawAirportPin(lat, lon, iata, dotColor) {
                const p = mapRoot.projectPoint(lat, lon);
                if (p.x < -12 || p.x > width + 12 || p.y < -12 || p.y > height + 12) {
                    return;
                }
                // Outer dark ring
                ctx.save();
                ctx.beginPath();
                ctx.arc(p.x, p.y, 5.2, 0, Math.PI * 2);
                ctx.fillStyle = "rgba(0, 0, 0, 0.78)";
                ctx.fill();

                ctx.beginPath();
                ctx.arc(p.x, p.y, 3.2, 0, Math.PI * 2);
                ctx.fillStyle = dotColor;
                ctx.fill();

                if (iata && iata.length > 0) {
                    ctx.font = '600 9px "' + Theme.fontFamily + '", sans-serif';
                    const tw = ctx.measureText(iata).width;
                    const pillW = tw + 10;
                    const pillH = 15;
                    let lx = Math.round(p.x - pillW * 0.5);
                    let ly = Math.round(p.y + 8);
                    if (ly + pillH > height - 4) {
                        ly = Math.round(p.y - pillH - 8);
                    }
                    lx = Math.max(6, Math.min(width - pillW - 6, lx));

                    ctx.fillStyle = "rgba(0, 0, 0, 0.76)";
                    ctx.beginPath();
                    ctx.roundedRect(lx, ly, pillW, pillH, 4, 4);
                    ctx.fill();

                    ctx.strokeStyle = "rgba(255, 255, 255, 0.14)";
                    ctx.lineWidth = 1;
                    ctx.stroke();

                    ctx.fillStyle = "#F5F5F7";
                    ctx.textAlign = "center";
                    ctx.textBaseline = "middle";
                    ctx.fillText(iata, lx + pillW * 0.5, ly + pillH * 0.5 + 0.5);
                }
                ctx.restore();
            }

            if (mapRoot.hasOrigin) {
                const c = Qt.color(mapRoot.statusAccent);
                const colCss = "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ",1.0)";
                drawAirportPin(mapRoot.originLat, mapRoot.originLon, mapRoot.originIata, colCss);
            }
            if (mapRoot.hasDest) {
                drawAirportPin(mapRoot.destLat, mapRoot.destLon, mapRoot.destIata, "#FFFFFF");
            }
        }
    }

    // =========================================================================
    // 4. FOLLOWING AIRPLANE MARKER (ROTATED TO TRUE HEADING + LIVE RADAR PULSE)
    // =========================================================================
    Item {
        id: planeMarker
        visible: mapRoot.hasCurrent
        z: 4
        width: 36
        height: 36
        x: Math.round(mapRoot.planeScreenPos.x - width * 0.5)
        y: Math.round(mapRoot.planeScreenPos.y - height * 0.5)

        Behavior on x {
            NumberAnimation { duration: Theme.scaledDuration(260); easing.type: Easing.OutExpo }
        }
        Behavior on y {
            NumberAnimation { duration: Theme.scaledDuration(260); easing.type: Easing.OutExpo }
        }

        // Gentle pulsing radar ring strictly when liveAdsb === true
        Rectangle {
            id: radarRing
            visible: mapRoot.liveAdsb
            anchors.centerIn: parent
            width: 14
            height: 14
            radius: width * 0.5
            color: "transparent"
            border.width: 1.5
            border.color: mapRoot.statusAccent
            opacity: 0.0
            antialiasing: true

            SequentialAnimation {
                running: mapRoot.visible && mapRoot.liveAdsb && mapRoot.hasCurrent
                loops: Animation.Infinite

                ParallelAnimation {
                    NumberAnimation {
                        target: radarRing
                        property: "width"
                        from: 14
                        to: 36
                        duration: 1800
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: radarRing
                        property: "height"
                        from: 14
                        to: 36
                        duration: 1800
                        easing.type: Easing.OutCubic
                    }
                    SequentialAnimation {
                        NumberAnimation {
                            target: radarRing
                            property: "opacity"
                            from: 0.0
                            to: 0.65
                            duration: 280
                        }
                        NumberAnimation {
                            target: radarRing
                            property: "opacity"
                            from: 0.65
                            to: 0.0
                            duration: 1520
                            easing.type: Easing.OutQuad
                        }
                    }
                }
                PauseAnimation { duration: 400 }
            }
        }

        // Subtle dark drop halo so white silhouette pops over bright coastlines/cities
        Rectangle {
            anchors.centerIn: parent
            width: 22
            height: 22
            radius: 11
            color: "#000000"
            opacity: 0.68
            antialiasing: true
        }

        // Pure #FFFFFF SF-style airplane silhouette (AirplaneIcon points East/90deg by default)
        AirplaneIcon {
            anchors.centerIn: parent
            iconSize: 18
            iconColor: "#FFFFFF"
            rotation: (isFinite(mapRoot.headingDeg) ? mapRoot.headingDeg : 90.0) - 90.0

            Behavior on rotation {
                RotationAnimation {
                    duration: Theme.scaledDuration(240)
                    direction: RotationAnimation.Shortest
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // =========================================================================
    // 5. TOP/BOTTOM OLED EDGE VIGNETTES + CORNER HUD MICRO-CONTROLS
    // =========================================================================
    Rectangle {
        z: 5
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 24
        enabled: false
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#7A000000" }
            GradientStop { position: 1.0; color: "#00000000" }
        }
    }

    Rectangle {
        z: 5
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 22
        enabled: false
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#80000000" }
        }
    }

    // Top-left LIVE / ESTIMATED micro-badge
    Rectangle {
        z: 6
        visible: mapRoot.hasAnyCoord
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 8
        anchors.topMargin: 8
        width: badgeRow.implicitWidth + 14
        height: 20
        radius: 10
        color: Qt.rgba(0, 0, 0, 0.68)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.10)
        antialiasing: true

        Row {
            id: badgeRow
            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: 5
                radius: 2.5
                color: mapRoot.liveAdsb ? Theme.positive : Theme.flightSkyBlue
                antialiasing: true
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: mapRoot.liveAdsb ? "LIVE" : "ESTIMATED"
                color: "#F5F5F7"
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.Bold
                textFormat: Text.PlainText
            }
        }
    }

    // Top-right Follow/Fit + Zoom controls
    Row {
        z: 6
        visible: mapRoot.hasAnyCoord
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 8
        anchors.topMargin: 8
        spacing: 4

        Rectangle {
            width: modeLbl.implicitWidth + 14
            height: 22
            radius: 11
            color: modeArea.containsMouse ? Qt.rgba(0.12, 0.12, 0.14, 0.88) : Qt.rgba(0, 0, 0, 0.68)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            antialiasing: true

            Text {
                id: modeLbl
                anchors.centerIn: parent
                text: mapRoot.followPlane ? "Fit" : "Follow"
                color: "#F5F5F7"
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }

            MouseArea {
                id: modeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mapRoot.followPlane = !mapRoot.followPlane
            }
        }

        Rectangle {
            visible: mapRoot.followPlane
            width: 22
            height: 22
            radius: 11
            color: zOutArea.containsMouse ? Qt.rgba(0.12, 0.12, 0.14, 0.88) : Qt.rgba(0, 0, 0, 0.68)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            antialiasing: true

            Text {
                anchors.centerIn: parent
                text: "−"
                color: mapRoot.followZoom > 2 ? "#F5F5F7" : "#636366"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }

            MouseArea {
                id: zOutArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mapRoot.followZoom = Math.max(2, mapRoot.followZoom - 1)
            }
        }

        Rectangle {
            visible: mapRoot.followPlane
            width: 22
            height: 22
            radius: 11
            color: zInArea.containsMouse ? Qt.rgba(0.12, 0.12, 0.14, 0.88) : Qt.rgba(0, 0, 0, 0.68)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            antialiasing: true

            Text {
                anchors.centerIn: parent
                text: "+"
                color: mapRoot.followZoom < 10 ? "#F5F5F7" : "#636366"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                textFormat: Text.PlainText
            }

            MouseArea {
                id: zInArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mapRoot.followZoom = Math.min(10, mapRoot.followZoom + 1)
            }
        }
    }

    // Calm placeholder when route has no known coordinates
    Text {
        z: 6
        visible: !mapRoot.hasAnyCoord
        anchors.centerIn: parent
        text: "Route map unavailable"
        color: "#636366"
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
        textFormat: Text.PlainText
    }
}
