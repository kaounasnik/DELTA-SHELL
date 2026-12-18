import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../core"
import "../../components"
import "../../services"
import "../components"

ColumnLayout {
    id: page

    property Item overlayHost: null

    Layout.fillWidth: true
    spacing: 20

    readonly property string displayScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../../scripts/display_manager.py").toString().replace(/^file:\/\//, "")
    )

    // Loaded telemetry
    property bool loading: true
    property string loadError: ""
    property string actionError: ""
    property var monitors: []
    property string selectedMonitorName: ""
    property int currentVrrMode: 0

    // Night Light state
    property bool nightLightInstalled: true
    property bool nightLightEnabled: false
    property int nightLightKelvin: 4200
    property int stagedKelvin: 4200

    // Active edited monitor state
    property string uiResolution: ""
    property string uiRefreshRate: ""
    property real uiScale: 1.0
    property int uiTransform: 0
    property int uiVrrMode: 0
    property string uiPosition: "auto"

    // 15-second confirmation revert state
    property bool confirmPending: false
    property var previousSnapshot: null
    property var pendingNewConfig: null
    property double confirmDeadlineMs: 0
    property int confirmSecondsLeft: 15
    property real confirmProgress: 1.0

    // Single-slot queue so rapid clicks never collide on applyProc
    property var _queuedApplyArgs: null

    readonly property var activeMonitor: {
        const list = Array.isArray(monitors) ? monitors : [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && String(list[i].name) === selectedMonitorName) {
                return list[i];
            }
        }
        for (let i = 0; i < list.length; ++i) {
            if (list[i] && list[i].focused) {
                return list[i];
            }
        }
        return list.length > 0 ? list[0] : null;
    }

    readonly property var resolutionOptions: {
        const mon = activeMonitor;
        if (!mon || !Array.isArray(mon.resolutions)) {
            return [];
        }
        const out = [];
        for (let i = 0; i < mon.resolutions.length; ++i) {
            const res = String(mon.resolutions[i] || "");
            if (res.length > 0) {
                out.push({ value: res, label: res.replace("x", " × ") });
            }
        }
        return out;
    }

    readonly property var refreshOptions: {
        const mon = activeMonitor;
        if (!mon || !mon.modesByResolution || uiResolution.length === 0) {
            return [];
        }
        const bucket = mon.modesByResolution[uiResolution];
        if (!Array.isArray(bucket)) {
            return [];
        }
        const out = [];
        for (let i = 0; i < bucket.length; ++i) {
            const entry = bucket[i];
            if (entry && entry.rate) {
                out.push({
                    value: String(entry.rate),
                    label: String(entry.label || (entry.rate + " Hz"))
                });
            }
        }
        return out;
    }

    readonly property var scaleOptions: [
        { value: "1",    label: "1.0×" },
        { value: "1.25", label: "1.25×" },
        { value: "1.5",  label: "1.5×" },
        { value: "1.75", label: "1.75×" },
        { value: "2",    label: "2.0×" }
    ]

    readonly property var rotationOptions: [
        { value: "0", label: "Normal" },
        { value: "1", label: "90°" },
        { value: "2", label: "180°" },
        { value: "3", label: "270°" }
    ]

    readonly property var vrrOptions: [
        { value: "0", label: "Off" },
        { value: "1", label: "On" },
        { value: "2", label: "Fullscreen" }
    ]

    readonly property bool isCustomScale: {
        const k = formatScaleKey(uiScale);
        return k !== "1" && k !== "1.25" && k !== "1.5" && k !== "1.75" && k !== "2";
    }

    readonly property bool isPortraitPreview: uiTransform === 1 || uiTransform === 3 || uiTransform === 5 || uiTransform === 7

    function formatScaleKey(sc) {
        const n = Math.round((Number(sc) || 1.0) * 100) / 100;
        if (Math.abs(n - 1.0) < 0.01) return "1";
        if (Math.abs(n - 1.25) < 0.01) return "1.25";
        if (Math.abs(n - 1.5) < 0.01) return "1.5";
        if (Math.abs(n - 1.75) < 0.01) return "1.75";
        if (Math.abs(n - 2.0) < 0.01) return "2";
        return n.toFixed(2).replace(/0+$/, "").replace(/\.$/, "");
    }

    function formatScaleBadge(sc) {
        const n = Math.round((Number(sc) || 1.0) * 100) / 100;
        if (Math.abs(n - Math.round(n)) < 0.01) {
            return Math.round(n) + ".0×";
        }
        return n.toFixed(2).replace(/0+$/, "") + "×";
    }

    function bestRefreshForResolution(mon, res, preferredRate) {
        if (!mon || !mon.modesByResolution) {
            return preferredRate || "60.00";
        }
        const bucket = mon.modesByResolution[res];
        if (!Array.isArray(bucket) || bucket.length === 0) {
            return preferredRate || "60.00";
        }
        const prefNum = Number(preferredRate);
        for (let i = 0; i < bucket.length; ++i) {
            if (String(bucket[i].rate) === String(preferredRate)) {
                return String(bucket[i].rate);
            }
        }
        if (isFinite(prefNum) && prefNum > 0) {
            for (let i = 0; i < bucket.length; ++i) {
                if (Math.abs(Number(bucket[i].rate) - prefNum) <= 0.06) {
                    return String(bucket[i].rate);
                }
            }
        }
        return String(bucket[0].rate);
    }

    function syncUiFromMonitor(mon) {
        if (!mon) {
            return;
        }
        selectedMonitorName = String(mon.name || "");
        const res = (mon.width > 0 && mon.height > 0)
            ? (mon.width + "x" + mon.height)
            : (Array.isArray(mon.resolutions) && mon.resolutions.length > 0 ? String(mon.resolutions[0]) : "");
        uiResolution = res;
        const rateNum = Number(mon.refreshRate || 60.0);
        uiRefreshRate = bestRefreshForResolution(mon, res, isFinite(rateNum) ? rateNum.toFixed(2) : "60.00");
        uiScale = Number(mon.scale || 1.0);
        uiTransform = Number(mon.transform || 0);
        uiPosition = (mon.x !== undefined && mon.y !== undefined) ? (mon.x + "x" + mon.y) : "auto";
        uiVrrMode = currentVrrMode;
    }

    function buildPayload(monName, res, rate, sc, tr, pos, vrr) {
        const modeStr = (res.length > 0 && rate.length > 0) ? (res + "@" + rate) : "preferred";
        return {
            monitor: monName,
            mode: modeStr,
            scale: Math.round(Number(sc) * 100) / 100,
            transform: Number(tr) || 0,
            position: pos && pos.length > 0 ? pos : "auto",
            vrrMode: Number(vrr) || 0,
            resolution: res,
            refreshRate: rate
        };
    }

    function currentConfigSnapshot() {
        return buildPayload(
            selectedMonitorName,
            uiResolution,
            uiRefreshRate,
            uiScale,
            uiTransform,
            uiPosition,
            uiVrrMode
        );
    }

    function loadDisplays() {
        loading = true;
        loadError = "";
        listProc.running = false;
        listProc.command = ["python3", displayScriptPath, "list"];
        listProc.running = true;
    }

    function runApply(payloadObj, previewOnly) {
        actionError = "";
        const jsonPayload = JSON.stringify({
            monitor: payloadObj.monitor,
            mode: payloadObj.mode,
            scale: payloadObj.scale,
            transform: payloadObj.transform,
            position: payloadObj.position,
            vrrMode: payloadObj.vrrMode
        });
        const args = ["python3", displayScriptPath, "apply", jsonPayload];
        if (previewOnly) {
            args.push("--preview");
        }
        if (applyProc.running) {
            _queuedApplyArgs = args;
            return;
        }
        applyProc.command = args;
        applyProc.running = true;
    }

    function previewDisplayChange(nextRes, nextRate, nextScale, nextTransform) {
        if (!activeMonitor || selectedMonitorName.length === 0) {
            return;
        }
        if (!confirmPending) {
            previousSnapshot = currentConfigSnapshot();
        }
        uiResolution = nextRes;
        uiRefreshRate = nextRate;
        uiScale = nextScale;
        uiTransform = nextTransform;

        const nextCfg = buildPayload(
            selectedMonitorName,
            nextRes,
            nextRate,
            nextScale,
            nextTransform,
            uiPosition,
            uiVrrMode
        );
        pendingNewConfig = nextCfg;
        confirmDeadlineMs = Date.now() + 15000;
        confirmSecondsLeft = 15;
        confirmProgress = 1.0;
        confirmPending = true;

        runApply(nextCfg, true);
    }

    function revertPreview() {
        const prev = previousSnapshot;
        confirmPending = false;
        confirmTimer.stop();
        previousSnapshot = null;
        pendingNewConfig = null;
        if (!prev) {
            return;
        }
        selectedMonitorName = prev.monitor;
        uiResolution = prev.resolution;
        uiRefreshRate = prev.refreshRate;
        uiScale = prev.scale;
        uiTransform = prev.transform;
        uiPosition = prev.position;
        uiVrrMode = prev.vrrMode;
        runApply(prev, true);
    }

    function commitPreview() {
        const nextCfg = pendingNewConfig || currentConfigSnapshot();
        confirmPending = false;
        confirmTimer.stop();
        previousSnapshot = null;
        pendingNewConfig = null;
        runApply(nextCfg, false);
    }

    function applyVrrImmediate(newVrr) {
        const v = Math.max(0, Math.min(2, Number(newVrr) || 0));
        uiVrrMode = v;
        currentVrrMode = v;
        if (!activeMonitor || selectedMonitorName.length === 0) {
            return;
        }
        const cfg = buildPayload(
            selectedMonitorName,
            uiResolution,
            uiRefreshRate,
            uiScale,
            uiTransform,
            uiPosition,
            v
        );
        if (confirmPending) {
            pendingNewConfig = cfg;
            runApply(cfg, true);
        } else {
            runApply(cfg, false);
        }
    }

    function setNightLight(enabled, kelvinVal) {
        if (!nightLightInstalled) {
            return;
        }
        const clampedK = Math.max(2500, Math.min(6000, Math.round(Number(kelvinVal) || 4200)));
        nightLightEnabled = !!enabled;
        nightLightKelvin = clampedK;
        stagedKelvin = clampedK;
        nightLightProc.running = false;
        nightLightProc.command = [
            "python3",
            displayScriptPath,
            "nightlight",
            enabled ? "on" : "off",
            String(clampedK)
        ];
        nightLightProc.running = true;
    }

    function snapKelvin(rawVal) {
        const clamped = Math.max(2500, Math.min(6000, Number(rawVal) || 4200));
        return Math.round(clamped / 100) * 100;
    }

    Component.onCompleted: {
        loadDisplays();
    }

    Component.onDestruction: {
        confirmTimer.stop();
        nightLightDebounceTimer.stop();
        listProc.running = false;
        applyProc.running = false;
        nightLightProc.running = false;
    }

    Timer {
        id: confirmTimer
        interval: 200
        repeat: true
        running: page.confirmPending
        onTriggered: {
            const remainingMs = Math.max(0, page.confirmDeadlineMs - Date.now());
            page.confirmSecondsLeft = Math.ceil(remainingMs / 1000);
            page.confirmProgress = Math.max(0, Math.min(1, remainingMs / 15000.0));
            if (remainingMs <= 0) {
                page.revertPreview();
            }
        }
    }

    Timer {
        id: nightLightDebounceTimer
        interval: 160
        repeat: false
        onTriggered: {
            if (page.nightLightInstalled && page.nightLightEnabled) {
                page.setNightLight(true, page.stagedKelvin);
            }
        }
    }

    Process {
        id: listProc

        stdout: StdioCollector {
            id: listStdout
            onStreamFinished: {
                const raw = String(listStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (!parsed.ok) {
                        page.loadError = String(parsed.error || "Unable to read display configuration");
                        return;
                    }
                    page.monitors = Array.isArray(parsed.monitors) ? parsed.monitors : [];
                    page.currentVrrMode = Number(parsed.vrrMode || 0);
                    page.uiVrrMode = page.currentVrrMode;

                    if (parsed.nightLight) {
                        page.nightLightInstalled = parsed.nightLight.installed !== false;
                        page.nightLightEnabled = !!parsed.nightLight.enabled;
                        const k = page.snapKelvin(parsed.nightLight.kelvin || 4200);
                        page.nightLightKelvin = k;
                        if (!tempSlider.dragging) {
                            page.stagedKelvin = k;
                        }
                    }

                    if (!page.confirmPending) {
                        const target = page.activeMonitor;
                        if (target) {
                            page.syncUiFromMonitor(target);
                        }
                    }
                    page.loadError = "";
                } catch (e) {
                    page.loadError = "Failed to parse display configuration";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            page.loading = false;
            if (exitCode !== 0 && page.monitors.length === 0 && page.loadError.length === 0) {
                page.loadError = "Display manager exited with status " + exitCode;
            }
        }
    }

    Process {
        id: applyProc

        stdout: StdioCollector {
            id: applyStdout
            onStreamFinished: {
                const raw = String(applyStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (!parsed.ok) {
                        page.actionError = String(parsed.error || "Failed to apply display configuration");
                    } else {
                        page.actionError = "";
                    }
                } catch (e) {
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (page._queuedApplyArgs) {
                const nextArgs = page._queuedApplyArgs;
                page._queuedApplyArgs = null;
                applyProc.command = nextArgs;
                applyProc.running = true;
            }
        }
    }

    Process {
        id: nightLightProc

        stdout: StdioCollector {
            id: nightLightStdout
            onStreamFinished: {
                const raw = String(nightLightStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    page.nightLightInstalled = parsed.installed !== false;
                    if (parsed.ok) {
                        page.nightLightEnabled = !!parsed.enabled;
                        const k = page.snapKelvin(parsed.kelvin || page.stagedKelvin);
                        page.nightLightKelvin = k;
                        if (!tempSlider.dragging) {
                            page.stagedKelvin = k;
                        }
                        page.actionError = "";
                    } else if (parsed.error) {
                        page.nightLightEnabled = false;
                        page.actionError = String(parsed.error);
                    }
                } catch (e) {
                }
            }
        }
    }

    // =========================================================================
    // MONITOR SELECTOR PILLS (MULTI-MONITOR ONLY)
    // =========================================================================
    Flow {
        visible: page.monitors.length > 1
        Layout.fillWidth: true
        spacing: 8

        Repeater {
            model: page.monitors

            delegate: Rectangle {
                id: monChip
                required property var modelData
                readonly property bool active: page.activeMonitor && String(page.activeMonitor.name) === String(modelData.name)

                width: chipRow.implicitWidth + 20
                height: 32
                radius: 16
                color: active
                    ? Theme.accentSurface(Theme.toggleActiveBlue, 0.24)
                    : (chipArea.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.055))
                border.width: 1
                border.color: active
                    ? Theme.accentSurface(Theme.toggleActiveBlue, 0.65)
                    : Qt.rgba(1, 1, 1, 0.09)
                opacity: page.confirmPending ? 0.5 : 1.0
                antialiasing: true

                RowLayout {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 7

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: monChip.modelData.disabled
                            ? Theme.mutedGrey
                            : (monChip.active ? Theme.toggleActiveBlue : Theme.positive)
                        antialiasing: true
                    }

                    Text {
                        text: String(monChip.modelData.name || "Monitor")
                        color: monChip.active ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.84)
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: monChip.active ? Font.DemiBold : Font.Medium
                        textFormat: Text.PlainText
                    }

                    Text {
                        visible: monChip.modelData.width > 0 && monChip.modelData.height > 0
                        text: monChip.modelData.width + "×" + monChip.modelData.height
                        color: Qt.rgba(1, 1, 1, 0.48)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                MouseArea {
                    id: chipArea
                    anchors.fill: parent
                    enabled: !page.confirmPending
                    hoverEnabled: true
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        page.syncUiFromMonitor(monChip.modelData);
                    }
                }
            }
        }
    }

    // =========================================================================
    // MONITOR PREVIEW BANNER CARD
    // =========================================================================
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: previewRow.implicitHeight + 36
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.045)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.08)
        antialiasing: true

        RowLayout {
            id: previewRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            spacing: 20

            // Visual Aspect-Ratio Screen Preview
            Item {
                Layout.preferredWidth: 122
                Layout.preferredHeight: 86

                readonly property real rawW: (page.activeMonitor && page.activeMonitor.width > 0) ? page.activeMonitor.width : 16
                readonly property real rawH: (page.activeMonitor && page.activeMonitor.height > 0) ? page.activeMonitor.height : 10
                readonly property real effW: page.isPortraitPreview ? rawH : rawW
                readonly property real effH: page.isPortraitPreview ? rawW : rawH
                readonly property real ratio: Math.max(0.45, Math.min(2.4, effW / Math.max(1, effH)))
                readonly property int boxW: ratio >= (112 / 70) ? 112 : Math.max(38, Math.round(70 * ratio))
                readonly property int boxH: ratio >= (112 / 70) ? Math.max(38, Math.round(112 / ratio)) : 70

                // Miniature Monitor Bezel
                Rectangle {
                    id: screenBox
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -4
                    width: parent.boxW
                    height: parent.boxH
                    radius: 8
                    color: Theme.accentSurface(Theme.toggleActiveBlue, 0.14)
                    border.width: 1.5
                    border.color: Qt.rgba(1, 1, 1, 0.58)
                    antialiasing: true

                    Behavior on width {
                        NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutCubic }
                    }
                    Behavior on height {
                        NumberAnimation { duration: Theme.scaledDuration(200); easing.type: Easing.OutCubic }
                    }

                    // Miniature Dynamic Island pill
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 5
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(24, Math.max(14, Math.round(parent.width * 0.24)))
                        height: 4
                        radius: 2
                        color: "#000000"
                        antialiasing: true
                    }

                    // Aspect Ratio / Rotation centered label
                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 2
                        text: (page.activeMonitor && page.activeMonitor.aspectRatio)
                            ? String(page.activeMonitor.aspectRatio)
                            : "--"
                        color: Qt.rgba(1, 1, 1, 0.88)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                // Minimalist Monitor Stand Stem + Base
                Rectangle {
                    anchors.top: screenBox.bottom
                    anchors.topMargin: 2
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 12
                    height: 4
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.30)
                }
                Rectangle {
                    anchors.top: screenBox.bottom
                    anchors.topMargin: 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 34
                    height: 2
                    radius: 1
                    color: Qt.rgba(1, 1, 1, 0.42)
                }
            }

            // Monitor Identity + Live Telemetry Badges
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: page.activeMonitor ? String(page.activeMonitor.name || "Display") : (page.loading ? "Detecting Displays..." : "No Display Detected")
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 19
                        font.weight: Font.Bold
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        visible: page.activeMonitor && page.activeMonitor.focused
                        Layout.preferredWidth: primaryBadgeTxt.implicitWidth + 14
                        Layout.preferredHeight: 20
                        radius: 10
                        color: Theme.accentSurface(Theme.toggleActiveBlue, 0.22)
                        antialiasing: true

                        Text {
                            id: primaryBadgeTxt
                            anchors.centerIn: parent
                            text: "Primary"
                            color: Theme.toggleActiveBlue
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }
                    }

                    Item { Layout.fillWidth: true }

                    SettingsPillButton {
                        label: page.loading ? "Refreshing..." : "Refresh"
                        onTriggered: page.loadDisplays()
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (page.loadError.length > 0) return page.loadError;
                        if (!page.activeMonitor) return "Querying compositor outputs...";
                        const desc = String(page.activeMonitor.description || "").trim();
                        if (desc.length > 0) return desc;
                        const mm = [page.activeMonitor.make || "", page.activeMonitor.model || ""].join(" ").trim();
                        return mm.length > 0 ? mm : "Connected Wayland Output";
                    }
                    color: page.loadError.length > 0 ? Theme.critical : Qt.rgba(1, 1, 1, 0.56)
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                // Crisp live badges
                Flow {
                    visible: page.activeMonitor !== null
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6

                    Repeater {
                        model: {
                            if (!page.activeMonitor) return [];
                            const list = [];
                            if (page.uiResolution.length > 0) {
                                list.push(page.uiResolution.replace("x", " × "));
                            }
                            if (page.uiRefreshRate.length > 0) {
                                list.push(page.uiRefreshRate + " Hz");
                            }
                            list.push(page.formatScaleBadge(page.uiScale) + " Scale");
                            if (page.activeMonitor.aspectRatio) {
                                list.push(String(page.activeMonitor.aspectRatio));
                            }
                            if (page.uiTransform > 0) {
                                const deg = page.uiTransform === 1 ? "90°" : (page.uiTransform === 2 ? "180°" : "270°");
                                list.push("Rotated " + deg);
                            }
                            if (page.uiVrrMode > 0) {
                                list.push(page.uiVrrMode === 1 ? "VRR On" : "VRR Fullscreen");
                            }
                            return list;
                        }

                        delegate: Rectangle {
                            id: badgeChip
                            required property string modelData
                            width: badgeLbl.implicitWidth + 16
                            height: 22
                            radius: 6
                            color: Qt.rgba(1, 1, 1, 0.065)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.08)
                            antialiasing: true

                            Text {
                                id: badgeLbl
                                anchors.centerIn: parent
                                text: badgeChip.modelData
                                color: Qt.rgba(1, 1, 1, 0.80)
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                font.features: ({ "tnum": 1 })
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 15-SECOND CONFIRMATION REVERT SAFETY BAR
    // =========================================================================
    Rectangle {
        visible: page.confirmPending
        Layout.fillWidth: true
        implicitHeight: confirmCol.implicitHeight + 24
        radius: 14
        color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
        border.width: 1
        border.color: Theme.accentSurface(Theme.toggleActiveBlue, 0.58)
        clip: true
        antialiasing: true

        ColumnLayout {
            id: confirmCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 12
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: "Keep these display settings?"
                        color: "#FFFFFF"
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: "Reverting in " + page.confirmSecondsLeft + "s..."
                        color: Qt.rgba(1, 1, 1, 0.78)
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                SettingsPillButton {
                    label: "Revert"
                    onTriggered: page.revertPreview()
                }

                SettingsPillButton {
                    label: "Keep Changes"
                    primary: true
                    onTriggered: page.commitPreview()
                }
            }
        }

        // Smooth bottom countdown progress bar
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 3
            color: Qt.rgba(1, 1, 1, 0.12)

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.round(parent.width * page.confirmProgress))
                color: Theme.toggleActiveBlue

                Behavior on width {
                    NumberAnimation { duration: 180; easing.type: Easing.Linear }
                }
            }
        }
    }

    // Subtle inline error banner when an IPC call fails
    Text {
        visible: page.actionError.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        text: page.actionError
        color: Theme.critical
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
    }

    // =========================================================================
    // DISPLAY CONFIGURATION CARD
    // =========================================================================
    SettingsGroup {
        title: "Display Configuration"
        footerText: "Resolution, refresh rate, scale, and orientation preview live for 15 seconds before saving to ~/.config/hypr/reticle-monitors.lua."

        SettingsRow {
            title: "Resolution"
            subtitle: page.activeMonitor ? ("Output " + page.activeMonitor.name) : "Monitor dimensions"
            settingKey: "display-resolution"
            enabled: page.activeMonitor !== null && page.resolutionOptions.length > 0

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.resolutionOptions
                currentValue: page.uiResolution
                placeholder: page.loading ? "Loading..." : "Unavailable"
                buttonWidth: 204
                enabled: page.activeMonitor !== null && page.resolutionOptions.length > 0
                onActivated: newRes => {
                    const nextRate = page.bestRefreshForResolution(page.activeMonitor, newRes, page.uiRefreshRate);
                    page.previewDisplayChange(newRes, nextRate, page.uiScale, page.uiTransform);
                }
            }
        }

        SettingsRow {
            title: "Refresh Rate"
            subtitle: "Vertical frequency supported by this mode"
            settingKey: "display-refresh"
            enabled: page.activeMonitor !== null && page.refreshOptions.length > 0

            SettingsDropdown {
                overlayHost: page.overlayHost
                options: page.refreshOptions
                currentValue: page.uiRefreshRate
                placeholder: page.loading ? "Loading..." : "Unavailable"
                buttonWidth: 204
                enabled: page.activeMonitor !== null && page.refreshOptions.length > 0
                onActivated: newRate => {
                    page.previewDisplayChange(page.uiResolution, newRate, page.uiScale, page.uiTransform);
                }
            }
        }

        SettingsRow {
            title: "Scale"
            subtitle: page.isCustomScale
                ? ("Current scale: " + page.formatScaleBadge(page.uiScale) + " (custom)")
                : "Adjust UI density on this display"
            settingKey: "display-scale"
            enabled: page.activeMonitor !== null

            SettingsSegmentedControl {
                options: page.scaleOptions
                currentValue: page.formatScaleKey(page.uiScale)
                segmentMinWidth: 52
                enabled: page.activeMonitor !== null
                onSelected: val => {
                    const nextScale = Number(val);
                    if (isFinite(nextScale) && nextScale > 0) {
                        page.previewDisplayChange(page.uiResolution, page.uiRefreshRate, nextScale, page.uiTransform);
                    }
                }
            }
        }

        SettingsRow {
            title: "Orientation"
            subtitle: "Rotate display output"
            settingKey: "display-rotation"
            enabled: page.activeMonitor !== null

            SettingsSegmentedControl {
                options: page.rotationOptions
                currentValue: String(page.uiTransform)
                segmentMinWidth: 58
                enabled: page.activeMonitor !== null
                onSelected: val => {
                    const nextTr = Number(val);
                    if (isFinite(nextTr)) {
                        page.previewDisplayChange(page.uiResolution, page.uiRefreshRate, page.uiScale, nextTr);
                    }
                }
            }
        }

        SettingsRow {
            title: "Variable Refresh Rate"
            subtitle: (page.activeMonitor && page.activeMonitor.vrrCapable)
                ? "Display supports VRR"
                : "Hardware VRR not reported"
            settingKey: "display-vrr"
            enabled: page.activeMonitor !== null
            isLastInGroup: true

            SettingsSegmentedControl {
                options: page.vrrOptions
                currentValue: String(page.uiVrrMode)
                segmentMinWidth: 68
                enabled: page.activeMonitor !== null
                onSelected: val => page.applyVrrImmediate(Number(val))
            }
        }
    }

    // =========================================================================
    // NIGHT LIGHT (WARMTH) CARD
    // =========================================================================
    SettingsGroup {
        title: "Night Light"
        footerText: !page.nightLightInstalled
            ? "Install hyprsunset (pacman -S hyprsunset) to enable display warmth control."
            : "Shifts display color temperature using hyprsunset to reduce blue light."

        SettingsRow {
            title: "Night Light"
            subtitle: !page.nightLightInstalled
                ? "hyprsunset not found on system"
                : (page.nightLightEnabled ? ("Active at " + page.stagedKelvin + "K") : "Off")
            settingKey: "display-nightlight"
            enabled: page.nightLightInstalled

            SettingsToggle {
                checked: page.nightLightEnabled
                enabled: page.nightLightInstalled
                onToggled: next => page.setNightLight(next, page.stagedKelvin)
            }
        }

        Item {
            id: warmthRow
            property bool isLastInGroup: true
            readonly property bool isHighlighted: SettingsService.highlightedSettingKey === "display-nightlight-temp"

            Layout.fillWidth: true
            implicitHeight: warmthCol.implicitHeight + 24
            opacity: page.nightLightInstalled ? 1.0 : 0.45

            Rectangle {
                anchors.fill: parent
                anchors.margins: 2
                radius: 10
                visible: warmthRow.isHighlighted
                color: Theme.accentSurface(Theme.toggleActiveBlue, 0.16)
                antialiasing: true
            }

            ColumnLayout {
                id: warmthCol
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
                            text: "Color Temperature"
                            color: Qt.rgba(1, 1, 1, 0.94)
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            textFormat: Text.PlainText
                        }

                        Text {
                            text: "Warm amber shifts reduce eye strain in low light"
                            color: Qt.rgba(1, 1, 1, 0.48)
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            textFormat: Text.PlainText
                        }
                    }

                    Text {
                        text: page.stagedKelvin + "K"
                        color: page.nightLightEnabled ? "#FF9F0A" : Qt.rgba(1, 1, 1, 0.80)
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
                        text: "2500K"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    ReticleSlider {
                        id: tempSlider
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        interactive: page.nightLightInstalled
                        accentColor: "#FF9F0A"
                        stepSize: 100.0 / 3500.0
                        value: Math.max(0.0, Math.min(1.0, (page.stagedKelvin - 2500) / 3500.0))
                        onMoved: v => {
                            const nextK = page.snapKelvin(2500 + v * 3500);
                            if (nextK !== page.stagedKelvin) {
                                page.stagedKelvin = nextK;
                                if (page.nightLightEnabled) {
                                    nightLightDebounceTimer.restart();
                                }
                            }
                        }
                    }

                    Text {
                        text: "6000K"
                        color: Qt.rgba(1, 1, 1, 0.40)
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }
            }
        }
    }
}
