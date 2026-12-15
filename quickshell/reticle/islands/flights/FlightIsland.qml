import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: flightIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property bool hostedInSettings: false
    property var windowRef: null

    signal hostedStageChangeRequested(string nextStage)

    readonly property color skyBlue: Theme.flightSkyBlue // #5AC8FA
    readonly property var snap: FlightService.activeSnapshot
    readonly property bool hasFlights: FlightService.hasFlights
    readonly property color statusAccent: snap ? snap.statusColor : skyBlue
    readonly property color dynamicAccent: statusAccent

    property bool addingMode: false
    property var _stagedLookupMeta: null

    readonly property bool anyInputFocused: stage === "expanded"
        && addingMode
        && (flightNoInput.activeFocus
            || originInput.activeFocus
            || destInput.activeFocus
            || depTimeInput.activeFocus
            || arrTimeInput.activeFocus
            || gateInput.activeFocus
            || termInput.activeFocus)

    // Exact measured dynamic minimal pill width (zero sub-pixel jitter, zero trailing gap)
    // Idle: strictly 32px; Active: ceil(leftPad 8 + plane 16 + gap 6 + etaText + rightPad 10)
    readonly property int dockedMinimalWidth: {
        if (!hasFlights || FlightService.minimalBadgeText.length === 0) {
            return Theme.islandMinimalSize;
        }
        return Math.max(Theme.islandMinimalSize, Math.ceil(8 + 16 + 6 + compactEtaText.implicitWidth + 10));
    }

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return 428;
        if (stage === "extended") return 356;
        return dockedMinimalWidth;
    }

    implicitHeight: {
        if (stage === "expanded") return 490;
        if (stage === "extended") return 126;
        return Theme.islandMinimalSize;
    }

    function _syncMeasuredMinimalWidth() {
        if (!detached && stage === "minimal") {
            FlightService.setMeasuredMinimalWidth(dockedMinimalWidth);
        }
    }

    onDockedMinimalWidthChanged: _syncMeasuredMinimalWidth()
    Component.onCompleted: _syncMeasuredMinimalWidth()

    // Wayland LayerShell keyboard focus lifecycle (strictly while typing in Add form)
    onAnyInputFocusedChanged: {
        if (detached) {
            return;
        }
        if (anyInputFocused) {
            ShellState.islandNeedsKeyboard = true;
        } else {
            Qt.callLater(() => {
                if (!flightIsland.detached && !flightIsland.anyInputFocused) {
                    ShellState.islandNeedsKeyboard = false;
                }
            });
        }
    }

    onStageChanged: {
        if (stage === "minimal") {
            _syncMeasuredMinimalWidth();
        }
        if (stage !== "expanded") {
            blurAllInputs();
            addingMode = false;
            if (!detached) {
                ShellState.islandNeedsKeyboard = false;
            }
        }
    }

    onAddingModeChanged: {
        if (!addingMode) {
            blurAllInputs();
            if (!detached) {
                ShellState.islandNeedsKeyboard = false;
            }
        }
    }

    Component.onDestruction: {
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    Connections {
        target: FlightService
        function onLookupCompleted(res) {
            if (!flightIsland.addingMode || !res || res.ok !== true) {
                return;
            }
            flightIsland._stagedLookupMeta = res;
            if (res.flightNumber && res.flightNumber.length > 0) {
                flightNoInput.text = res.flightNumber;
            }
            if (res.originIata && res.originIata.length > 0) {
                originInput.text = res.originIata;
            }
            if (res.destIata && res.destIata.length > 0) {
                destInput.text = res.destIata;
            }
            if (res.depIso && res.depIso.length > 0) {
                const depT = FlightService.formatLocalTime(res.depIso);
                if (depT !== "--:--") depTimeInput.text = depT;
            }
            if (res.arrIso && res.arrIso.length > 0) {
                const arrT = FlightService.formatLocalTime(res.arrIso);
                if (arrT !== "--:--") arrTimeInput.text = arrT;
            }
            if (res.depGate && res.depGate.length > 0) {
                gateInput.text = res.depGate;
            }
            if (res.arrTerminal && res.arrTerminal.length > 0) {
                termInput.text = res.arrTerminal;
            } else if (res.depTerminal && res.depTerminal.length > 0) {
                termInput.text = res.depTerminal;
            }
        }
    }

    function openAddForm() {
        clearAddForm();
        addingMode = true;
        if (stage !== "expanded") {
            if (hostedInSettings) {
                hostedStageChangeRequested("expanded");
            } else if (detached) {
                ShellState.setDetachedMode("flights", "expanded");
            } else {
                ShellState.setExpanded("flights");
            }
        }
        Qt.callLater(() => flightIsland.focusField(flightNoInput));
    }

    function closeAddForm() {
        blurAllInputs();
        addingMode = false;
        FlightService.clearLookupState();
        if (!detached) {
            ShellState.islandNeedsKeyboard = false;
        }
    }

    function clearAddForm() {
        flightNoInput.text = "";
        originInput.text = "";
        destInput.text = "";
        depTimeInput.text = "";
        arrTimeInput.text = "";
        gateInput.text = "";
        termInput.text = "";
        _stagedLookupMeta = null;
        FlightService.clearLookupState();
    }

    function focusField(field) {
        if (!field || stage !== "expanded" || !addingMode) {
            return;
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        field.forceActiveFocus();
        Qt.callLater(() => {
            if (flightIsland.stage === "expanded" && flightIsland.addingMode) {
                field.forceActiveFocus();
            }
        });
    }

    function blurAllInputs() {
        flightNoInput.focus = false;
        originInput.focus = false;
        destInput.focus = false;
        depTimeInput.focus = false;
        arrTimeInput.focus = false;
        gateInput.focus = false;
        termInput.focus = false;
    }

    function triggerLookup() {
        const code = flightNoInput.text.trim();
        if (code.length === 0) {
            focusField(flightNoInput);
            return;
        }
        FlightService.lookupFlight(code);
    }

    function submitFlight() {
        const rawFlight = flightNoInput.text.trim();
        if (rawFlight.length === 0) {
            focusField(flightNoInput);
            return;
        }

        const meta = _stagedLookupMeta || ({});
        const orig = originInput.text.trim().toUpperCase().slice(0, 3);
        const dest = destInput.text.trim().toUpperCase().slice(0, 3);
        const depTyped = depTimeInput.text.trim();
        const arrTyped = arrTimeInput.text.trim();

        let depIso = "";
        if (meta.depIso && FlightService.formatLocalTime(meta.depIso) === depTyped) {
            depIso = meta.depIso;
        } else if (depTyped.length > 0) {
            depIso = FlightService.buildIsoFromHHMM(depTyped, "");
        } else if (meta.depIso) {
            depIso = meta.depIso;
        }

        let arrIso = "";
        if (meta.arrIso && FlightService.formatLocalTime(meta.arrIso) === arrTyped) {
            arrIso = meta.arrIso;
        } else if (arrTyped.length > 0) {
            arrIso = FlightService.buildIsoFromHHMM(arrTyped, depIso);
        } else if (meta.arrIso) {
            arrIso = meta.arrIso;
        }

        const gateStr = gateInput.text.trim().toUpperCase();
        const termStr = termInput.text.trim().toUpperCase().replace(/^T/i, "");
        const routeOverridden = (orig && meta.originIata && orig !== meta.originIata)
            || (dest && meta.destIata && dest !== meta.destIata);

        const entry = {
            flightNumber: rawFlight,
            callsign: meta.callsign || "",
            hex: meta.hex || "",
            airline: meta.airline || "",
            originIata: orig || (meta.originIata || ""),
            originCity: routeOverridden ? "" : (meta.originCity || ""),
            originLat: routeOverridden ? null : (meta.originLat !== undefined ? meta.originLat : null),
            originLon: routeOverridden ? null : (meta.originLon !== undefined ? meta.originLon : null),
            destIata: dest || (meta.destIata || ""),
            destCity: routeOverridden ? "" : (meta.destCity || ""),
            destLat: routeOverridden ? null : (meta.destLat !== undefined ? meta.destLat : null),
            destLon: routeOverridden ? null : (meta.destLon !== undefined ? meta.destLon : null),
            currentLat: routeOverridden ? null : (meta.currentLat !== undefined ? meta.currentLat : null),
            currentLon: routeOverridden ? null : (meta.currentLon !== undefined ? meta.currentLon : null),
            headingDeg: meta.headingDeg !== undefined ? meta.headingDeg : null,
            routePoints: routeOverridden ? [] : (Array.isArray(meta.routePoints) ? meta.routePoints : []),
            depIso: depIso,
            arrIso: arrIso,
            depGate: gateStr || (meta.depGate || ""),
            depTerminal: meta.depTerminal || "",
            arrGate: meta.arrGate || "",
            arrTerminal: termStr || (meta.arrTerminal || ""),
            status: meta.status || "scheduled",
            delayMin: Number(meta.delayMin) || 0,
            progress: Number(meta.progress) || 0.0,
            altitudeFt: Number(meta.altitudeFt) || 0,
            speedKts: Number(meta.speedKts) || 0,
            aircraftType: meta.aircraftType || "",
            aircraftCode: meta.aircraftCode || "",
            aircraftModel: meta.aircraftModel || "",
            aircraftPhotoUrl: meta.aircraftPhotoUrl || "",
            aircraftPhotographer: meta.aircraftPhotographer || "",
            aircraftSpecs: (meta.aircraftSpecs && typeof meta.aircraftSpecs === "object") ? meta.aircraftSpecs : ({}),
            registration: meta.registration || "",
            liveAdsb: meta.liveAdsb === true,
            countdownText: meta.countdownText || "",
            lastUpdatedMs: Date.now()
        };

        if (FlightService.addFlight(entry)) {
            closeAddForm();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (Strict 32x32 Idle Icon OR Seamless Dynamic Pill)
    // =========================================================================
    Item {
        id: minimalView
        visible: flightIsland.stage === "minimal"
        anchors.fill: parent

        // Single unified capsule matching slot width seamlessly (no 32x32 circle fighting pill mode)
        Rectangle {
            id: minimalCapsule
            anchors.fill: parent
            radius: height / 2
            color: flightIsland.hasFlights
                ? Theme.accentSurface(flightIsland.statusAccent, 0.16)
                : Qt.rgba(1, 1, 1, 0.06)
            clip: true
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            // Idle: optically centered 32x32 tilted airplane icon (zero extra padding)
            AirplaneIcon {
                anchors.centerIn: parent
                visible: !flightIsland.hasFlights
                iconSize: 16
                rotation: -35
                iconColor: flightIsland.skyBlue
            }

            // Active: exact [8px leftPad + 16px plane + 6px gap + compactEtaText + 10px rightPad]
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: flightIsland.hasFlights
                spacing: 6

                AirplaneIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    rotation: -35
                    iconColor: flightIsland.statusAccent

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    id: compactEtaText
                    anchors.verticalCenter: parent.verticalCenter
                    text: FlightService.minimalBadgeText
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 356x126 Signature Flighty Live Activity Card)
    // =========================================================================
    Item {
        id: extendedView
        visible: flightIsland.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            visible: flightIsland.hasFlights && flightIsland.snap !== null
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 8

            // Top Row: Flight code + aircraft tag (left) | Semantic status pill (right)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: flightIsland.snap ? flightIsland.snap.flightNumber : ""
                    color: "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    visible: flightIsland.snap !== null && flightIsland.snap.aircraftTag.length > 0
                    text: flightIsland.snap ? flightIsland.snap.aircraftTag : ""
                    color: "#8E8E93"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Rectangle {
                    visible: flightIsland.snap !== null && flightIsland.snap.liveAdsb
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    Layout.alignment: Qt.AlignVCenter
                    radius: 3
                    color: Theme.positive
                    antialiasing: true
                }

                Item { Layout.fillWidth: true }

                StatusPill {
                    label: flightIsland.snap ? flightIsland.snap.statusLabel : "ON TIME"
                    pillAccent: flightIsland.statusAccent
                }
            }

            // Center Hero Row: ATH ────✈──── LHR
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: flightIsland.snap ? flightIsland.snap.originIata : "---"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                FlightPathBar {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    Layout.alignment: Qt.AlignVCenter
                    progress: flightIsland.snap ? flightIsland.snap.progress : 0.0
                    trackAccent: flightIsland.statusAccent
                    planeSize: 16
                }

                Text {
                    text: flightIsland.snap ? flightIsland.snap.destIata : "---"
                    color: "#FFFFFF"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    font.weight: Font.Bold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }

            // Bottom Telemetry Row: Dep + Gate | Semantic Countdown | Arr + Term
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: flightIsland.snap ? flightIsland.snap.depMeta : "--:--"
                    color: "#AEAEB2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: flightIsland.snap ? flightIsland.snap.countdownText : ""
                    color: flightIsland.statusAccent
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    text: flightIsland.snap ? flightIsland.snap.arrMeta : "--:--"
                    color: "#AEAEB2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }

        // Calm Empty State
        Item {
            visible: !flightIsland.hasFlights
            anchors.fill: parent

            Column {
                anchors.centerIn: parent
                spacing: 8

                AirplaneIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconSize: 22
                    rotation: -35
                    iconColor: flightIsland.skyBlue
                    opacity: 0.9
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "No Flights Tracked — Click to Add"
                    color: "#AEAEB2"
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.PointingHandCursor
                onClicked: flightIsland.openAddForm()
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (428x490 — Live Map, Aircraft & Telemetry)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: flightIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        spacing: 10

        // ---------------------------------------------------------------------
        // TOP BAR: Saved-Flight Pill Switcher + (+ Add) + Refresh + Delete
        // ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 26
            spacing: 6

            Flickable {
                id: switcherFlick
                Layout.fillWidth: true
                Layout.preferredHeight: 26
                contentWidth: switcherRow.implicitWidth
                contentHeight: 26
                clip: true
                interactive: contentWidth > width
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: switcherRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Repeater {
                        model: FlightService.flights

                        delegate: Rectangle {
                            id: fltPill
                            required property var modelData
                            readonly property bool selected: FlightService.selectedFlight
                                && FlightService.selectedFlight.id === modelData.id
                            readonly property color dotColor: FlightService.statusColorFor(modelData.status)

                            width: fltPillRow.implicitWidth + 16
                            height: 26
                            radius: 13
                            antialiasing: true
                            color: {
                                if (selected && !flightIsland.addingMode) {
                                    return Qt.rgba(1, 1, 1, 0.16);
                                }
                                return fltPillArea.containsMouse
                                    ? Qt.rgba(1, 1, 1, 0.12)
                                    : Qt.rgba(1, 1, 1, 0.06);
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.scaledDuration(140)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Row {
                                id: fltPillRow
                                anchors.centerIn: parent
                                spacing: 5

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: fltPill.dotColor
                                    antialiasing: true
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: fltPill.modelData.flightNumber || ""
                                    color: (fltPill.selected && !flightIsland.addingMode) ? "#FFFFFF" : "#AEAEB2"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.weight: fltPill.selected ? Font.DemiBold : Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }
                            }

                            MouseArea {
                                id: fltPillArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    flightIsland.closeAddForm();
                                    FlightService.selectFlight(fltPill.modelData.id);
                                }
                            }
                        }
                    }

                    Text {
                        visible: !flightIsland.hasFlights
                        anchors.verticalCenter: parent.verticalCenter
                        text: flightIsland.addingMode ? "New Flight" : "My Flights"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }
            }

            // + Add pill button
            Rectangle {
                Layout.preferredWidth: addBtnLabel.implicitWidth + 16
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: {
                    if (flightIsland.addingMode) {
                        return Theme.accentSurface(flightIsland.skyBlue, 0.24);
                    }
                    if (addBtnArea.pressed) return Qt.rgba(1, 1, 1, 0.22);
                    return addBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10);
                }
                scale: addBtnArea.pressed ? 0.95 : 1.0

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }
                Behavior on scale {
                    NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                }

                Text {
                    id: addBtnLabel
                    anchors.centerIn: parent
                    text: flightIsland.addingMode ? "Done" : "+ Add"
                    color: flightIsland.addingMode ? flightIsland.skyBlue : "#F5F5F7"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    textFormat: Text.PlainText
                }

                MouseArea {
                    id: addBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (flightIsland.addingMode) {
                            flightIsland.closeAddForm();
                        } else {
                            flightIsland.openAddForm();
                        }
                    }
                }
            }

            // Manual Refresh button
            Rectangle {
                visible: flightIsland.hasFlights && !flightIsland.addingMode
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: refBtnArea.pressed
                    ? Qt.rgba(1, 1, 1, 0.22)
                    : (refBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
                scale: refBtnArea.pressed ? 0.93 : 1.0

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf021"
                    size: 11
                    color: FlightService.refreshing ? flightIsland.skyBlue : "#F5F5F7"

                    RotationAnimation on rotation {
                        running: FlightService.refreshing
                        from: 0
                        to: 360
                        duration: 900
                        loops: Animation.Infinite
                    }
                }

                MouseArea {
                    id: refBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: FlightService.refreshAll()
                }
            }

            // Delete active flight button
            Rectangle {
                visible: flightIsland.hasFlights && !flightIsland.addingMode && flightIsland.snap !== null
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: 13
                antialiasing: true
                color: {
                    if (delBtnArea.pressed) return Theme.accentSurface(Theme.critical, 0.34);
                    return delBtnArea.containsMouse
                        ? Theme.accentSurface(Theme.critical, 0.22)
                        : Qt.rgba(1, 1, 1, 0.10);
                }
                scale: delBtnArea.pressed ? 0.93 : 1.0

                Behavior on color {
                    ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                }

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf1f8"
                    size: 11
                    color: (delBtnArea.containsMouse || delBtnArea.pressed) ? Theme.critical : "#AEAEB2"
                }

                MouseArea {
                    id: delBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (flightIsland.snap) {
                            FlightService.removeFlight(flightIsland.snap.id);
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // VIEW A: FULL FLIGHTY BOARDING CARD + DARK LIVE MAP + AIRCRAFT SPECS
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: !flightIsland.addingMode && flightIsland.hasFlights && flightIsland.snap !== null
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 9

            // 1. Flight Header: Code + Airline + LIVE ADS-B badge | Status Pill
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: flightIsland.snap ? flightIsland.snap.flightNumber : ""
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: (flightIsland.snap && flightIsland.snap.airline.length > 0)
                            ? flightIsland.snap.airline
                            : "Flight Schedule"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                }

                StatusPill {
                    label: flightIsland.snap ? flightIsland.snap.statusLabel : "ON TIME"
                    pillAccent: flightIsland.statusAccent
                }
            }

            // 2. Hero Route Progress: ATH ────✈──── LHR + cities + countdown
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    spacing: 1

                    Text {
                        text: flightIsland.snap ? flightIsland.snap.originIata : "---"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: (flightIsland.snap && flightIsland.snap.originCity.length > 0)
                            ? flightIsland.snap.originCity
                            : "Origin"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 3

                    FlightPathBar {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        progress: flightIsland.snap ? flightIsland.snap.progress : 0.0
                        trackAccent: flightIsland.statusAccent
                        planeSize: 16
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: flightIsland.snap ? flightIsland.snap.countdownText : ""
                        color: flightIsland.statusAccent
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                ColumnLayout {
                    spacing: 1

                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: flightIsland.snap ? flightIsland.snap.destIata : "---"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: (flightIsland.snap && flightIsland.snap.destCity.length > 0)
                            ? flightIsland.snap.destCity
                            : "Destination"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }
                }
            }

            // 3. Compact 4-Column Time & Gate Strip (clean typography, zero boxes)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                InfoMetricCell {
                    Layout.fillWidth: true
                    headerText: "DEPARTURE"
                    primaryText: flightIsland.snap ? flightIsland.snap.depTime : "--:--"
                    secondaryText: flightIsland.snap ? flightIsland.snap.depDate : "--"
                }

                InfoMetricCell {
                    Layout.fillWidth: true
                    headerText: "GATE / TERM"
                    primaryText: flightIsland.snap ? flightIsland.snap.gateTermPrimary : "--"
                    secondaryText: flightIsland.snap ? flightIsland.snap.gateTermSub : "Terminal"
                }

                InfoMetricCell {
                    Layout.fillWidth: true
                    headerText: "ARRIVAL"
                    primaryText: flightIsland.snap ? flightIsland.snap.arrTime : "--:--"
                    secondaryText: flightIsland.snap ? flightIsland.snap.arrDate : "--"
                }

                InfoMetricCell {
                    Layout.fillWidth: true
                    headerText: "REMAINING"
                    primaryText: flightIsland.snap ? flightIsland.snap.remainingShort : "--"
                    primaryColor: flightIsland.statusAccent
                    secondaryText: (flightIsland.snap && flightIsland.snap.delayMin >= 15)
                        ? ("+" + flightIsland.snap.delayMin + "m delay")
                        : "On time"
                }
            }

            // 4. Dark-Themed Live Tracking Map (CartoDB Dark Matter + Geodesic Vectors)
            FlightMap {
                id: liveMap
                Layout.fillWidth: true
                Layout.preferredHeight: 156
                originIata: flightIsland.snap ? flightIsland.snap.originIata : ""
                destIata: flightIsland.snap ? flightIsland.snap.destIata : ""
                originLat: flightIsland.snap ? flightIsland.snap.originLat : NaN
                originLon: flightIsland.snap ? flightIsland.snap.originLon : NaN
                destLat: flightIsland.snap ? flightIsland.snap.destLat : NaN
                destLon: flightIsland.snap ? flightIsland.snap.destLon : NaN
                currentLat: flightIsland.snap ? flightIsland.snap.currentLat : NaN
                currentLon: flightIsland.snap ? flightIsland.snap.currentLon : NaN
                headingDeg: flightIsland.snap ? flightIsland.snap.headingDeg : 90.0
                routePoints: flightIsland.snap ? flightIsland.snap.routePoints : []
                progress: flightIsland.snap ? flightIsland.snap.progress : 0.0
                liveAdsb: flightIsland.snap ? flightIsland.snap.liveAdsb : false
                statusAccent: flightIsland.statusAccent
            }

            // Whisper-thin hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // 5. Aircraft Photo & Technical Specs Strip (horizontal split, pure OLED craft)
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                // Left: Crisp rounded aircraft thumbnail (~112 x 74) with vector side-profile fallback
                Rectangle {
                    id: aircraftThumbFrame
                    Layout.preferredWidth: 112
                    Layout.preferredHeight: 74
                    Layout.alignment: Qt.AlignVCenter
                    radius: 10
                    clip: true
                    color: Qt.rgba(1, 1, 1, 0.05)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.08)
                    antialiasing: true

                    // Graceful stylized airliner side-profile fallback
                    AircraftSideSilhouette {
                        anchors.centerIn: parent
                        visible: aircraftPhotoImg.status !== Image.Ready
                        width: 78
                        height: 30
                        silhouetteColor: Qt.rgba(1, 1, 1, 0.24)
                    }

                    Image {
                        id: aircraftPhotoImg
                        anchors.fill: parent
                        source: (flightIsland.snap && flightIsland.snap.aircraftPhotoUrl.length > 0)
                            ? flightIsland.snap.aircraftPhotoUrl
                            : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                        opacity: status === Image.Ready ? 1.0 : 0.0

                        Behavior on opacity {
                            NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutCubic }
                        }
                    }

                    // Subtle inner bottom scrim when photo is ready
                    Rectangle {
                        visible: aircraftPhotoImg.status === Image.Ready
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 18
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#00000000" }
                            GradientStop { position: 1.0; color: "#66000000" }
                        }
                    }
                }

                // Right: Model + Registration badge + 2-row micro-spec grid
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    // Line 1: Full aircraft model + tabular registration pill
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: {
                                if (!flightIsland.snap) return "Aircraft";
                                if (flightIsland.snap.aircraftModel.length > 0) return flightIsland.snap.aircraftModel;
                                if (flightIsland.snap.aircraftType.length > 0) return flightIsland.snap.aircraftType;
                                return "Commercial Aircraft";
                            }
                            color: "#F5F5F7"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Rectangle {
                            visible: flightIsland.snap !== null && flightIsland.snap.registration.length > 0
                            Layout.preferredWidth: regLbl.implicitWidth + 10
                            Layout.preferredHeight: 17
                            radius: 8.5
                            color: Qt.rgba(1, 1, 1, 0.09)
                            antialiasing: true

                            Text {
                                id: regLbl
                                anchors.centerIn: parent
                                text: flightIsland.snap ? flightIsland.snap.registration : ""
                                color: "#AEAEB2"
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }
                    }

                    // Row 1 (Airframe Specs): CRUISE · RANGE · SEATS · SPAN
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        InfoMetricCell {
                            Layout.fillWidth: true
                            headerText: "CRUISE"
                            primaryText: (flightIsland.snap && flightIsland.snap.aircraftSpecs.cruiseMach)
                                ? String(flightIsland.snap.aircraftSpecs.cruiseMach)
                                : "--"
                            primaryColor: "#E5E5EA"
                            primarySize: 10
                        }

                        InfoMetricCell {
                            Layout.fillWidth: true
                            headerText: "RANGE"
                            primaryText: (flightIsland.snap && flightIsland.snap.aircraftSpecs.rangeKm)
                                ? (FlightService.formatNumberWithCommas(flightIsland.snap.aircraftSpecs.rangeKm) + " km")
                                : "--"
                            primaryColor: "#E5E5EA"
                            primarySize: 10
                        }

                        InfoMetricCell {
                            Layout.fillWidth: true
                            headerText: "SEATS"
                            primaryText: (flightIsland.snap && flightIsland.snap.aircraftSpecs.seats)
                                ? String(flightIsland.snap.aircraftSpecs.seats)
                                : "--"
                            primaryColor: "#E5E5EA"
                            primarySize: 10
                        }

                        InfoMetricCell {
                            Layout.fillWidth: true
                            headerText: "SPAN"
                            primaryText: (flightIsland.snap && flightIsland.snap.aircraftSpecs.wingspanM)
                                ? (Number(flightIsland.snap.aircraftSpecs.wingspanM).toFixed(1) + " m")
                                : "--"
                            primaryColor: "#E5E5EA"
                            primarySize: 10
                        }
                    }

                    // Row 2 (Propulsion + Live Airborne ALT & SPD when active)
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        InfoMetricCell {
                            Layout.fillWidth: true
                            headerText: "ENGINES"
                            primaryText: (flightIsland.snap && flightIsland.snap.aircraftSpecs.engines)
                                ? String(flightIsland.snap.aircraftSpecs.engines)
                                : "--"
                            primaryColor: "#E5E5EA"
                            primarySize: 10
                        }

                        InfoMetricCell {
                            visible: flightIsland.snap !== null && (flightIsland.snap.airborne || flightIsland.snap.liveAdsb)
                            Layout.preferredWidth: 64
                            headerText: "ALT"
                            primaryText: (flightIsland.snap && flightIsland.snap.altitudeFt > 0)
                                ? (FlightService.formatNumberWithCommas(flightIsland.snap.altitudeFt) + " ft")
                                : "--"
                            primaryColor: Theme.positive
                            primarySize: 10
                        }

                        InfoMetricCell {
                            visible: flightIsland.snap !== null && (flightIsland.snap.airborne || flightIsland.snap.liveAdsb)
                            Layout.preferredWidth: 52
                            headerText: "SPD"
                            primaryText: (flightIsland.snap && flightIsland.snap.speedKts > 0)
                                ? (flightIsland.snap.speedKts + " kts")
                                : "--"
                            primaryColor: Theme.positive
                            primarySize: 10
                        }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Subtle sync timestamp footer
            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: flightIsland.snap ? flightIsland.snap.updatedAgo : ""
                    color: "#636366"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: FlightService.refreshing
                    text: "Refreshing..."
                    color: flightIsland.skyBlue
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }

        // ---------------------------------------------------------------------
        // VIEW B: EXPANDED EMPTY STATE (when no flights saved & not adding)
        // ---------------------------------------------------------------------
        Item {
            visible: !flightIsland.addingMode && !flightIsland.hasFlights
            Layout.fillWidth: true
            Layout.fillHeight: true

            Column {
                anchors.centerIn: parent
                spacing: 12

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 48
                    height: 48
                    radius: 24
                    color: Theme.accentSurface(flightIsland.skyBlue, 0.14)
                    antialiasing: true

                    AirplaneIcon {
                        anchors.centerIn: parent
                        iconSize: 22
                        rotation: -35
                        iconColor: flightIsland.skyBlue
                    }
                }

                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No Flights Tracked"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Live ADS-B map, aircraft specs & schedules"
                        color: "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Normal
                        textFormat: Text.PlainText
                    }
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 140
                    height: 34
                    radius: 17
                    color: emptyAddArea.pressed
                        ? Qt.darker(flightIsland.skyBlue, 1.12)
                        : (emptyAddArea.containsMouse ? Qt.lighter(flightIsland.skyBlue, 1.08) : flightIsland.skyBlue)
                    scale: emptyAddArea.pressed ? 0.96 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }
                    Behavior on scale {
                        NumberAnimation { duration: Theme.scaledDuration(110); easing.type: Easing.OutCubic }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "+ Add Flight"
                        color: "#000000"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: emptyAddArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: flightIsland.openAddForm()
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // VIEW C: INLINE ADD FLIGHT FORM (Wayland-safe keyboard focus)
        // ---------------------------------------------------------------------
        ColumnLayout {
            visible: flightIsland.addingMode
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // Row 1: Flight Number + Lookup Button
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                FlightInputBox {
                    id: flightNoBox
                    Layout.fillWidth: true
                    label: "FLIGHT NO"
                    placeholder: "e.g. A3600"
                    showPlaceholder: flightNoInput.text.length === 0
                    focused: flightNoInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(flightNoInput)

                    TextInput {
                        id: flightNoInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        maximumLength: 10
                        clip: true

                        onAccepted: flightIsland.triggerLookup()
                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(originInput)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 92
                    Layout.preferredHeight: 44
                    radius: 12
                    antialiasing: true
                    color: {
                        if (FlightService.lookupLoading) return Theme.accentSurface(flightIsland.skyBlue, 0.24);
                        if (lookupBtnArea.pressed) return Theme.accentSurface(flightIsland.skyBlue, 0.34);
                        return lookupBtnArea.containsMouse
                            ? Theme.accentSurface(flightIsland.skyBlue, 0.24)
                            : Qt.rgba(1, 1, 1, 0.11);
                    }
                    scale: lookupBtnArea.pressed ? 0.96 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: FlightService.lookupLoading ? "..." : "Lookup"
                        color: flightIsland.skyBlue
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: lookupBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !FlightService.lookupLoading
                        cursorShape: Qt.PointingHandCursor
                        onClicked: flightIsland.triggerLookup()
                    }
                }
            }

            // Lookup feedback micro-line
            Text {
                visible: FlightService.lookupMessage.length > 0
                Layout.fillWidth: true
                text: FlightService.lookupMessage
                color: (FlightService.lastLookupResult && FlightService.lastLookupResult.found)
                    ? Theme.positive
                    : "#AEAEB2"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            // Row 2: Origin IATA + Dest IATA
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "ORIGIN IATA"
                    placeholder: "ATH"
                    showPlaceholder: originInput.text.length === 0
                    focused: originInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(originInput)

                    TextInput {
                        id: originInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLength: 3
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(destInput)
                        onAccepted: flightIsland.focusField(destInput)
                    }
                }

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "DEST IATA"
                    placeholder: "LHR"
                    showPlaceholder: destInput.text.length === 0
                    focused: destInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(destInput)

                    TextInput {
                        id: destInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLength: 3
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(depTimeInput)
                        onAccepted: flightIsland.focusField(depTimeInput)
                    }
                }
            }

            // Row 3: Dep Time (HH:MM) + Arr Time (HH:MM)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "DEP TIME"
                    placeholder: "14:20"
                    showPlaceholder: depTimeInput.text.length === 0
                    focused: depTimeInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(depTimeInput)

                    TextInput {
                        id: depTimeInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        maximumLength: 5
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(arrTimeInput)
                        onAccepted: flightIsland.focusField(arrTimeInput)
                    }
                }

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "ARR TIME"
                    placeholder: "16:15"
                    showPlaceholder: arrTimeInput.text.length === 0
                    focused: arrTimeInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(arrTimeInput)

                    TextInput {
                        id: arrTimeInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        maximumLength: 5
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(gateInput)
                        onAccepted: flightIsland.focusField(gateInput)
                    }
                }
            }

            // Row 4: Gate + Terminal (optional)
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "GATE (OPT)"
                    placeholder: "B4"
                    showPlaceholder: gateInput.text.length === 0
                    focused: gateInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(gateInput)

                    TextInput {
                        id: gateInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLength: 6
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        Keys.onTabPressed: flightIsland.focusField(termInput)
                        onAccepted: flightIsland.focusField(termInput)
                    }
                }

                FlightInputBox {
                    Layout.fillWidth: true
                    label: "TERMINAL (OPT)"
                    placeholder: "T2"
                    showPlaceholder: termInput.text.length === 0
                    focused: termInput.activeFocus
                    accentColor: flightIsland.skyBlue
                    onClickedBox: flightIsland.focusField(termInput)

                    TextInput {
                        id: termInput
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: "#FFFFFF"
                        selectionColor: Theme.accentSurface(flightIsland.skyBlue, 0.45)
                        selectedTextColor: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        maximumLength: 6
                        clip: true

                        Keys.onEscapePressed: flightIsland.closeAddForm()
                        onAccepted: flightIsland.submitFlight()
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Action Row: Cancel + Save Flight
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 36
                    radius: 18
                    antialiasing: true
                    color: cancelArea.pressed
                        ? Qt.rgba(1, 1, 1, 0.22)
                        : (cancelArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
                    scale: cancelArea.pressed ? 0.96 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: cancelArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: flightIsland.closeAddForm()
                    }
                }

                Rectangle {
                    readonly property bool canSave: flightNoInput.text.trim().length > 0

                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: 18
                    antialiasing: true
                    color: {
                        if (!canSave) return Qt.rgba(1, 1, 1, 0.08);
                        if (saveArea.pressed) return Qt.darker(flightIsland.skyBlue, 1.12);
                        return saveArea.containsMouse
                            ? Qt.lighter(flightIsland.skyBlue, 1.08)
                            : flightIsland.skyBlue;
                    }
                    scale: (canSave && saveArea.pressed) ? 0.97 : 1.0

                    Behavior on color {
                        ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "Save Flight"
                        color: parent.canSave ? "#000000" : Qt.rgba(1, 1, 1, 0.34)
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    MouseArea {
                        id: saveArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: parent.canSave
                        cursorShape: parent.canSave ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: flightIsland.submitFlight()
                    }
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE SUB-COMPONENTS (APPLE HIG / FLIGHTY CRAFT)
    // =========================================================================
    component StatusPill: Rectangle {
        id: stPill
        property string label: "ON TIME"
        property color pillAccent: Theme.positive

        Layout.preferredWidth: stLabel.implicitWidth + 16
        Layout.preferredHeight: 20
        radius: 10
        antialiasing: true
        color: Theme.accentSurface(pillAccent, 0.18)

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(160); easing.type: Easing.OutCubic }
        }

        Text {
            id: stLabel
            anchors.centerIn: parent
            text: stPill.label
            color: stPill.pillAccent
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }
    }

    component FlightPathBar: Item {
        id: pathBar
        property real progress: 0.0
        property color trackAccent: Theme.positive
        property real planeSize: 16

        readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, progress))
        readonly property real trackInset: planeSize * 0.5
        readonly property real trackSpan: Math.max(1, width - planeSize)
        readonly property real planeCenterX: trackInset + trackSpan * clampedProgress

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: 0
            width: parent.width
            height: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.16)
            antialiasing: true
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: 0
            width: Math.max(4, Math.min(parent.width, pathBar.planeCenterX))
            height: 4
            radius: 2
            color: pathBar.trackAccent
            antialiasing: true

            Behavior on width {
                NumberAnimation { duration: Theme.scaledDuration(260); easing.type: Easing.OutExpo }
            }
            Behavior on color {
                ColorAnimation { duration: Theme.scaledDuration(180); easing.type: Easing.OutCubic }
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(pathBar.planeCenterX - (pathBar.planeSize + 6) * 0.5)
            width: pathBar.planeSize + 6
            height: pathBar.planeSize + 2
            radius: height * 0.5
            color: "#000000"
            opacity: 0.72
            antialiasing: true

            Behavior on x {
                NumberAnimation { duration: Theme.scaledDuration(260); easing.type: Easing.OutExpo }
            }
        }

        AirplaneIcon {
            anchors.verticalCenter: parent.verticalCenter
            x: Math.round(pathBar.planeCenterX - width * 0.5)
            iconSize: pathBar.planeSize
            iconColor: "#FFFFFF"

            Behavior on x {
                NumberAnimation { duration: Theme.scaledDuration(260); easing.type: Easing.OutExpo }
            }
        }
    }

    component InfoMetricCell: Item {
        id: metricCell
        property string headerText: ""
        property string primaryText: "--"
        property string secondaryText: ""
        property color primaryColor: "#FFFFFF"
        property int primarySize: 12

        implicitHeight: metricCol.implicitHeight
        implicitWidth: metricCol.implicitWidth

        Column {
            id: metricCol
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 1

            Text {
                width: parent.width
                text: metricCell.headerText
                color: "#8E8E93"
                font.family: Theme.fontFamily
                font.pixelSize: 8
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                width: parent.width
                text: metricCell.primaryText
                color: metricCell.primaryColor
                font.family: Theme.fontFamily
                font.pixelSize: metricCell.primarySize
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }

            Text {
                width: parent.width
                visible: metricCell.secondaryText.length > 0
                text: metricCell.secondaryText
                color: "#636366"
                font.family: Theme.fontFamily
                font.pixelSize: 9
                font.weight: Font.Medium
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }
    }

    // Stylized airliner side-profile fallback vector when aircraft thumbnail is loading/unavailable
    component AircraftSideSilhouette: Item {
        id: sideVec
        property color silhouetteColor: Qt.rgba(1, 1, 1, 0.25)

        readonly property real sx: width / 100.0
        readonly property real sy: height / 38.0

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: sideVec.silhouetteColor
                strokeColor: "transparent"
                strokeWidth: 0

                // Nose -> upper fuselage -> vertical tail fin -> rear belly -> under-wing -> nose
                startX: 95 * sideVec.sx
                startY: 22 * sideVec.sy
                PathQuad {
                    controlX: 94 * sideVec.sx
                    controlY: 16 * sideVec.sy
                    x: 82 * sideVec.sx
                    y: 16 * sideVec.sy
                }
                PathLine { x: 24 * sideVec.sx; y: 16 * sideVec.sy }
                PathLine { x: 11 * sideVec.sx; y: 3 * sideVec.sy }
                PathLine { x: 5 * sideVec.sx; y: 3 * sideVec.sy }
                PathLine { x: 12 * sideVec.sx; y: 19 * sideVec.sy }
                PathLine { x: 6 * sideVec.sx; y: 22 * sideVec.sy }
                PathLine { x: 18 * sideVec.sx; y: 24 * sideVec.sy }
                PathLine { x: 46 * sideVec.sx; y: 24 * sideVec.sy }
                PathLine { x: 38 * sideVec.sx; y: 31 * sideVec.sy }
                PathLine { x: 49 * sideVec.sx; y: 31 * sideVec.sy }
                PathLine { x: 62 * sideVec.sx; y: 24 * sideVec.sy }
                PathLine { x: 86 * sideVec.sx; y: 24 * sideVec.sy }
                PathQuad {
                    controlX: 95 * sideVec.sx
                    controlY: 24 * sideVec.sy
                    x: 95 * sideVec.sx
                    y: 22 * sideVec.sy
                }
            }
        }
    }

    component FlightInputBox: Rectangle {
        id: box
        property string label: ""
        property string placeholder: ""
        property bool showPlaceholder: true
        property bool focused: false
        property color accentColor: Theme.flightSkyBlue
        default property alias inputContent: inputHost.data

        signal clickedBox()

        Layout.preferredHeight: 44
        radius: 12
        antialiasing: true
        color: focused
            ? Theme.accentSurface(accentColor, 0.16)
            : (boxArea.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.08))

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.top: parent.top
            anchors.topMargin: 5
            text: box.label
            color: box.focused ? box.accentColor : "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 8
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }

        Item {
            id: inputHost
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.top: parent.top
            anchors.topMargin: 17
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 4
            z: 2

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: box.showPlaceholder
                text: box.placeholder
                color: Qt.rgba(1, 1, 1, 0.28)
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: boxArea
            anchors.fill: parent
            z: 1
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: box.clickedBox()
        }
    }
}
