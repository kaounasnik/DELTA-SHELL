import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: countdownIsland

    // Standard Reticle Island Contract (3-stage: minimal, extended, expanded)
    property string stage: "minimal"
    property bool detached: false
    property bool hostedInSettings: false
    property var windowRef: null

    signal hostedStageChangeRequested(string nextStage)

    readonly property color accent: Theme.countdownBlue
    readonly property bool isRunning: TimerService.cdRunning
    readonly property bool isStarted: TimerService.cdStarted
    readonly property string formattedTime: TimerService.cdFormatted

    readonly property int maxTotalSeconds: 99 * 86400 + 23 * 3600 + 59 * 60 + 59
    readonly property int stagedTotalSeconds: segDd.liveNumeric * 86400
        + segHh.liveNumeric * 3600
        + segMm.liveNumeric * 60
        + segSs.liveNumeric
    readonly property bool canSet: stagedTotalSeconds > 0
    readonly property bool anySegmentFocused: stage === "expanded"
        && (segDd.focused || segHh.focused || segMm.focused || segSs.focused)

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return TimerService.cdMinimalWidth;
    }

    implicitHeight: {
        if (stage === "expanded") return 180;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    onAnySegmentFocusedChanged: {
        if (detached) {
            return;
        }
        if (anySegmentFocused) {
            ShellState.islandNeedsKeyboard = true;
        } else {
            Qt.callLater(() => {
                if (!countdownIsland.detached && !countdownIsland.anySegmentFocused) {
                    ShellState.islandNeedsKeyboard = false;
                }
            });
        }
    }

    onStageChanged: {
        if (stage !== "expanded") {
            clearAllFocus();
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

    function openSetScreen() {
        if (hostedInSettings) {
            hostedStageChangeRequested("expanded");
        } else if (detached) {
            ShellState.setDetachedMode("countdown", "expanded");
        } else {
            ShellState.setExpanded("countdown");
        }
    }

    function returnToRunningView() {
        clearAllFocus();
        if (hostedInSettings) {
            hostedStageChangeRequested("extended");
        } else if (!detached) {
            ShellState.islandNeedsKeyboard = false;
            ShellState.setExpanded("");
        } else {
            ShellState.setDetachedMode("countdown", "extended");
        }
    }

    function commitAllSegments() {
        segDd.commit();
        segHh.commit();
        segMm.commit();
        segSs.commit();
    }

    function clearAllFocus() {
        segDd.blur();
        segHh.blur();
        segMm.blur();
        segSs.blur();
    }

    function setStagedFromSeconds(totalSeconds) {
        const clamped = Math.max(0, Math.min(maxTotalSeconds, Math.floor(Number(totalSeconds) || 0)));
        const dd = Math.floor(clamped / 86400);
        const hh = Math.floor((clamped % 86400) / 3600);
        const mm = Math.floor((clamped % 3600) / 60);
        const ss = clamped % 60;
        segDd.setNumeric(dd);
        segHh.setNumeric(hh);
        segMm.setNumeric(mm);
        segSs.setNumeric(ss);
    }

    function addSeconds(deltaSec) {
        commitAllSegments();
        setStagedFromSeconds(stagedTotalSeconds + deltaSec);
    }

    function focusSegment(seg) {
        if (!seg || stage !== "expanded") {
            return;
        }
        if (!detached) {
            ShellState.islandNeedsKeyboard = true;
        }
        seg.focusAndSelect();
        Qt.callLater(() => {
            if (countdownIsland.stage === "expanded") {
                seg.focusAndSelect();
            }
        });
    }

    function submitCountdown() {
        commitAllSegments();
        const total = stagedTotalSeconds;
        if (total <= 0) {
            return;
        }
        if (TimerService.cdStart(total)) {
            setStagedFromSeconds(0);
            returnToRunningView();
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 6/8 Gauge Icon OR Dynamic Morphing Countdown Pill)
    // =========================================================================
    Item {
        id: minimalView
        visible: countdownIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            id: minimalCapsule
            anchors.fill: parent
            radius: height / 2
            color: countdownIsland.isStarted
                ? Theme.accentSurface(countdownIsland.accent, countdownIsland.isRunning ? 0.16 : 0.09)
                : Qt.rgba(1, 1, 1, 0.06)
            clip: true
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            // Idle 32x32 centered 6/8 gauge icon
            TimerGaugeIcon {
                anchors.centerIn: parent
                visible: !countdownIsland.isStarted
                iconSize: 19
                strokeWidth: 1.9
                iconColor: countdownIsland.accent
            }

            // Active horizontal pill: 6/8 progress gauge + live tabular remaining readout
            Row {
                anchors.centerIn: parent
                visible: countdownIsland.isStarted
                spacing: 5

                TimerGaugeIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    strokeWidth: 1.85
                    iconColor: countdownIsland.accent
                    showTrack: true
                    progress: TimerService.cdProgress
                    opacity: countdownIsland.isRunning ? 1.0 : 0.65

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: countdownIsland.formattedTime
                    color: countdownIsland.isRunning ? "#F5F5F7" : Qt.rgba(1, 1, 1, 0.64)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 260x110, Tabular Readout + Controls)
    // =========================================================================
    Item {
        id: extendedView
        visible: countdownIsland.stage === "extended"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 10
            anchors.bottomMargin: 12
            spacing: 10

            // Prominent tabular remaining time readout
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                TimerGaugeIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 18
                    strokeWidth: 1.95
                    iconColor: countdownIsland.accent
                    showTrack: countdownIsland.isStarted
                    progress: countdownIsland.isStarted ? TimerService.cdProgress : 1.0
                    opacity: countdownIsland.isStarted ? (countdownIsland.isRunning ? 1.0 : 0.65) : 0.85
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: countdownIsland.formattedTime
                    color: {
                        if (!countdownIsland.isStarted) return Qt.rgba(1, 1, 1, 0.56);
                        return countdownIsland.isRunning ? "#F5F5F7" : Qt.rgba(1, 1, 1, 0.72);
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: countdownIsland.formattedTime.length <= 5
                        ? 28
                        : (countdownIsland.formattedTime.length <= 8 ? 24 : 19)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // Action controls directly beneath readout
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 14

                // Play / Set (when idle opens expanded Set Timer screen) or Pause / Resume when started
                ActionCircleButton {
                    kind: countdownIsland.isRunning ? "pause" : "play"
                    primary: true
                    fillAccent: countdownIsland.accent
                    onTriggered: {
                        if (countdownIsland.isStarted) {
                            TimerService.cdToggle();
                        } else {
                            countdownIsland.openSetScreen();
                        }
                    }
                }

                // Abort (x) button shown only while started
                ActionCircleButton {
                    visible: countdownIsland.isStarted
                    kind: "abort"
                    primary: false
                    fillAccent: Theme.critical
                    onTriggered: TimerService.cdAbort()
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (320x180 — Set Timer Screen)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: countdownIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 10
        spacing: 12

        // Segmented dd : hh : mm : ss Direct-Click Input Window
        Row {
            Layout.alignment: Qt.AlignHCenter
            spacing: 4

            TimeSegment {
                id: segDd
                unitLabel: "d"
                maxVal: 99
                accentColor: countdownIsland.accent
                onClickedSegment: countdownIsland.focusSegment(segDd)
                onNextSegment: countdownIsland.focusSegment(segHh)
                onPrevSegment: countdownIsland.focusSegment(segSs)
                onSubmitRequested: countdownIsland.submitCountdown()
                onEscapeRequested: {
                    countdownIsland.clearAllFocus();
                    if (!countdownIsland.detached) {
                        ShellState.islandNeedsKeyboard = false;
                        ShellState.setExpanded("");
                    }
                }
            }

            ColonSep {}

            TimeSegment {
                id: segHh
                unitLabel: "h"
                maxVal: 23
                accentColor: countdownIsland.accent
                onClickedSegment: countdownIsland.focusSegment(segHh)
                onNextSegment: countdownIsland.focusSegment(segMm)
                onPrevSegment: countdownIsland.focusSegment(segDd)
                onSubmitRequested: countdownIsland.submitCountdown()
                onEscapeRequested: {
                    countdownIsland.clearAllFocus();
                    if (!countdownIsland.detached) {
                        ShellState.islandNeedsKeyboard = false;
                        ShellState.setExpanded("");
                    }
                }
            }

            ColonSep {}

            TimeSegment {
                id: segMm
                unitLabel: "m"
                maxVal: 59
                accentColor: countdownIsland.accent
                onClickedSegment: countdownIsland.focusSegment(segMm)
                onNextSegment: countdownIsland.focusSegment(segSs)
                onPrevSegment: countdownIsland.focusSegment(segHh)
                onSubmitRequested: countdownIsland.submitCountdown()
                onEscapeRequested: {
                    countdownIsland.clearAllFocus();
                    if (!countdownIsland.detached) {
                        ShellState.islandNeedsKeyboard = false;
                        ShellState.setExpanded("");
                    }
                }
            }

            ColonSep {}

            TimeSegment {
                id: segSs
                unitLabel: "s"
                maxVal: 59
                accentColor: countdownIsland.accent
                onClickedSegment: countdownIsland.focusSegment(segSs)
                onNextSegment: countdownIsland.focusSegment(segDd)
                onPrevSegment: countdownIsland.focusSegment(segMm)
                onSubmitRequested: countdownIsland.submitCountdown()
                onEscapeRequested: {
                    countdownIsland.clearAllFocus();
                    if (!countdownIsland.detached) {
                        ShellState.islandNeedsKeyboard = false;
                        ShellState.setExpanded("");
                    }
                }
            }
        }

        // Quick Action Row: +1min, +5min, +10min frosted Apple pills
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            QuickAddPill {
                Layout.fillWidth: true
                label: "+1min"
                onTriggered: countdownIsland.addSeconds(60)
            }

            QuickAddPill {
                Layout.fillWidth: true
                label: "+5min"
                onTriggered: countdownIsland.addSeconds(300)
            }

            QuickAddPill {
                Layout.fillWidth: true
                label: "+10min"
                onTriggered: countdownIsland.addSeconds(600)
            }
        }

        // Full-width SET pill button (solid #5AC8FA when duration > 0, dimmed when 0)
        Rectangle {
            id: setButton
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            radius: 19
            antialiasing: true
            transformOrigin: Item.Center

            color: {
                if (!countdownIsland.canSet) {
                    return Qt.rgba(1, 1, 1, 0.08);
                }
                if (setBtnArea.pressed) {
                    return Qt.darker(countdownIsland.accent, 1.12);
                }
                return setBtnArea.containsMouse
                    ? Qt.lighter(countdownIsland.accent, 1.07)
                    : countdownIsland.accent;
            }

            scale: (countdownIsland.canSet && setBtnArea.pressed) ? 0.97 : 1.0

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(150)
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.scaledDuration(120)
                    easing.type: Easing.OutCubic
                }
            }

            Text {
                anchors.centerIn: parent
                text: "SET"
                color: countdownIsland.canSet ? "#000000" : Qt.rgba(1, 1, 1, 0.34)
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.Bold
                textFormat: Text.PlainText

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(150)
                        easing.type: Easing.OutCubic
                    }
                }
            }

            MouseArea {
                id: setBtnArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: countdownIsland.canSet
                acceptedButtons: Qt.LeftButton
                cursorShape: countdownIsland.canSet ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: countdownIsland.submitCountdown()
            }
        }
    }

    // =========================================================================
    // SUB-COMPONENTS: SEGMENTED INPUT, COLON SEPARATOR, QUICK PILL, ACTION BTN
    // =========================================================================
    component TimeSegment: Rectangle {
        id: seg

        property string unitLabel: "s"
        property int maxVal: 59
        property color accentColor: Theme.countdownBlue

        readonly property bool focused: segInput.activeFocus
        readonly property int liveNumeric: {
            const raw = segInput.text.trim();
            if (raw.length === 0) return 0;
            const n = parseInt(raw, 10);
            if (isNaN(n)) return 0;
            return Math.max(0, Math.min(maxVal, n));
        }

        signal clickedSegment()
        signal nextSegment()
        signal prevSegment()
        signal submitRequested()
        signal escapeRequested()

        function pad2(n) {
            const v = Math.max(0, Math.min(maxVal, Math.floor(Number(n) || 0)));
            return (v < 10 ? "0" : "") + v;
        }

        function setNumeric(n) {
            segInput.text = pad2(n);
        }

        function commit() {
            segInput.text = pad2(liveNumeric);
        }

        function focusAndSelect() {
            segInput.forceActiveFocus();
            segInput.selectAll();
        }

        function blur() {
            if (segInput.activeFocus) {
                commit();
                segInput.focus = false;
            }
        }

        width: 60
        height: 58
        radius: 14
        antialiasing: true
        color: seg.focused
            ? Theme.accentSurface(seg.accentColor, 0.18)
            : (segArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }
        }

        TextInput {
            id: segInput
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 8
            height: 28
            text: "00"
            maximumLength: 2
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            color: seg.focused ? "#FFFFFF" : "#F5F5F7"
            selectionColor: Theme.accentSurface(seg.accentColor, 0.48)
            selectedTextColor: "#FFFFFF"
            font.family: Theme.fontFamily
            font.pixelSize: 22
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            validator: RegularExpressionValidator {
                regularExpression: /^[0-9]{0,2}$/
            }
            clip: true

            onActiveFocusChanged: {
                if (activeFocus) {
                    selectAll();
                } else {
                    seg.commit();
                }
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Tab) {
                    seg.commit();
                    seg.nextSegment();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Backtab) {
                    seg.commit();
                    seg.prevSegment();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Right) {
                    if (selectedText.length === text.length || cursorPosition >= text.length) {
                        seg.commit();
                        seg.nextSegment();
                        event.accepted = true;
                    }
                    return;
                }
                if (event.key === Qt.Key_Left) {
                    if (selectedText.length === text.length || cursorPosition <= 0) {
                        seg.commit();
                        seg.prevSegment();
                        event.accepted = true;
                    }
                    return;
                }
                if (event.key === Qt.Key_Up) {
                    seg.setNumeric((seg.liveNumeric + 1) % (seg.maxVal + 1));
                    segInput.selectAll();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Down) {
                    seg.setNumeric((seg.liveNumeric + seg.maxVal) % (seg.maxVal + 1));
                    segInput.selectAll();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    seg.commit();
                    seg.submitRequested();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Escape) {
                    seg.commit();
                    seg.escapeRequested();
                    event.accepted = true;
                    return;
                }
            }
        }

        // Subtle muted unit micro-label directly beneath digits
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            text: seg.unitLabel
            color: seg.focused ? seg.accentColor : "#8E8E93"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.weight: Font.Medium
            textFormat: Text.PlainText

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(140)
                    easing.type: Easing.OutCubic
                }
            }
        }

        // Direct-click capture so clicking any segment immediately focuses & selects all digits
        MouseArea {
            id: segArea
            anchors.fill: parent
            z: 5
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.IBeamCursor
            onClicked: seg.clickedSegment()
        }
    }

    component ColonSep: Item {
        width: 10
        height: 58

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 10
            text: ":"
            color: Qt.rgba(1, 1, 1, 0.36)
            font.family: Theme.fontFamily
            font.pixelSize: 20
            font.weight: Font.DemiBold
            textFormat: Text.PlainText
        }
    }

    component QuickAddPill: Rectangle {
        id: pill

        property string label: "+1min"
        signal triggered()

        Layout.preferredHeight: 32
        radius: 16
        antialiasing: true
        transformOrigin: Item.Center

        color: pillArea.pressed
            ? Qt.rgba(1, 1, 1, 0.22)
            : (pillArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
        scale: pillArea.pressed ? 0.95 : 1.0

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(120)
                easing.type: Easing.OutCubic
            }
        }

        Text {
            anchors.centerIn: parent
            text: pill.label
            color: "#F5F5F7"
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.Medium
            font.features: ({ "tnum": 1 })
            textFormat: Text.PlainText
        }

        MouseArea {
            id: pillArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.triggered()
        }
    }

    component ActionCircleButton: Rectangle {
        id: btn

        property string kind: "play" // "play" | "pause" | "abort"
        property bool primary: true
        property color fillAccent: Theme.countdownBlue

        signal triggered()

        width: 38
        height: 38
        radius: 19
        antialiasing: true
        transformOrigin: Item.Center

        color: {
            if (primary) {
                if (btnArea.pressed) return Qt.darker(fillAccent, 1.12);
                return btnArea.containsMouse ? Qt.lighter(fillAccent, 1.07) : fillAccent;
            }
            if (btnArea.pressed) return Theme.accentSurface(fillAccent, 0.34);
            return btnArea.containsMouse ? Theme.accentSurface(fillAccent, 0.22) : Qt.rgba(1, 1, 1, 0.11);
        }

        scale: btnArea.pressed ? 0.93 : (btnArea.containsMouse ? 1.05 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(150)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }
        }

        Shape {
            visible: btn.kind === "play"
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            width: 16
            height: 16
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "#FFFFFF"
                strokeColor: "#FFFFFF"
                strokeWidth: 1.4
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                startX: 3.2
                startY: 2.2
                PathLine { x: 13.4; y: 8.0 }
                PathLine { x: 3.2; y: 13.8 }
                PathLine { x: 3.2; y: 2.2 }
            }
        }

        Row {
            visible: btn.kind === "pause"
            anchors.centerIn: parent
            spacing: 3.5

            Rectangle {
                width: 3.8
                height: 13
                radius: 1.6
                color: "#FFFFFF"
                antialiasing: true
            }

            Rectangle {
                width: 3.8
                height: 13
                radius: 1.6
                color: "#FFFFFF"
                antialiasing: true
            }
        }

        Shape {
            id: abortShape
            visible: btn.kind === "abort"
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            readonly property color glyphColor: (btnArea.containsMouse || btnArea.pressed)
                ? Theme.critical
                : Qt.rgba(1, 1, 1, 0.82)

            ShapePath {
                fillColor: "transparent"
                strokeColor: abortShape.glyphColor
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap

                startX: 2.6
                startY: 2.6
                PathLine { x: 11.4; y: 11.4 }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: abortShape.glyphColor
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap

                startX: 11.4
                startY: 2.6
                PathLine { x: 2.6; y: 11.4 }
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.triggered()
        }
    }
}
