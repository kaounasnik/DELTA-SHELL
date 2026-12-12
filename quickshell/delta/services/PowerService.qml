pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../core"

Singleton {
    id: power

    // =========================================================================
    // 1. NATIVE UPOWER BATTERY & POWER PROFILES (ZERO POLLING)
    // =========================================================================
    readonly property var batteryDev: UPower.displayDevice
    property bool loggedBatteryState: false

    readonly property bool hasBattery: {
        if (!batteryDev || !batteryDev.ready) {
            return false;
        }
        return batteryDev.isLaptopBattery === true || batteryDev.type === UPowerDeviceType.Battery;
    }

    // Quickshell UPowerDevice.percentage is normalized 0.0..1.0
    readonly property int percentage: {
        if (!hasBattery) {
            return 100;
        }
        const raw = Number(batteryDev.percentage);
        if (isNaN(raw)) {
            return 0;
        }
        return Math.max(0, Math.min(100, Math.round(raw * 100)));
    }

    readonly property real percentageNorm: percentage / 100.0

    readonly property bool isCharging: {
        if (!hasBattery) {
            return false;
        }
        return batteryDev.state === UPowerDeviceState.Charging
            || batteryDev.state === UPowerDeviceState.PendingCharge;
    }

    readonly property bool isPluggedIn: {
        if (isCharging) {
            return true;
        }
        if (!hasBattery) {
            return false;
        }
        return batteryDev.state === UPowerDeviceState.FullyCharged
            || UPower.onBattery === false;
    }

    readonly property bool isFull: {
        if (!hasBattery) {
            return false;
        }
        return batteryDev.state === UPowerDeviceState.FullyCharged
            || (isCharging && percentage >= 100);
    }

    readonly property string timeEstimateText: {
        if (!hasBattery) {
            return "AC Power";
        }
        if (isFull) {
            return "Full";
        }
        if (isCharging) {
            const secs = Number(batteryDev.timeToFull) || 0;
            if (secs > 0) {
                return formatDuration(secs) + " to 100%";
            }
            return "Charging";
        }
        if (isPluggedIn) {
            return "Plugged In";
        }
        const remSecs = Number(batteryDev.timeToEmpty) || 0;
        if (remSecs > 0) {
            return formatDuration(remSecs) + " left";
        }
        return "On Battery";
    }

    function maybeLogBatteryState() {
        if (loggedBatteryState || !batteryDev || !batteryDev.ready) {
            return;
        }
        loggedBatteryState = true;
        console.info(
            "[Delta:Power] battery state=" + batteryDev.state
            + " onBattery=" + UPower.onBattery
            + " isCharging=" + isCharging
            + " isPluggedIn=" + isPluggedIn
        );
    }

    Component.onCompleted: {
        maybeLogBatteryState();
        // One-shot startup probe so internal displays & keyboard backlight D-Bus listener are ready immediately
        if (!backlightScanProc.running) {
            backlightScanProc.running = true;
        }
        if (!kbdScanProc.running) {
            kbdScanProc.running = true;
        }
    }

    Connections {
        target: power.batteryDev
        function onReadyChanged() {
            power.maybeLogBatteryState();
        }
    }

    // Safe bindings to Quickshell.Services.UPower.PowerProfiles
    readonly property bool hasPowerProfiles: {
        try {
            return PowerProfiles !== null && PowerProfiles !== undefined
                && PowerProfiles.profile !== undefined;
        } catch (e) {
            return false;
        }
    }

    readonly property bool hasPerformanceProfile: {
        try {
            return hasPowerProfiles && PowerProfiles.hasPerformanceProfile === true;
        } catch (e) {
            return false;
        }
    }

    readonly property string powerMode: {
        if (!hasPowerProfiles) {
            return "SPORT";
        }
        try {
            const p = PowerProfiles.profile;
            if (p === PowerProfile.PowerSaver) {
                return "STRADA";
            }
            if (p === PowerProfile.Performance) {
                return "CORSA";
            }
        } catch (e) {
            return "SPORT";
        }
        return "SPORT";
    }

    function formatDuration(totalSeconds) {
        const minsTotal = Math.max(1, Math.round(totalSeconds / 60));
        const hours = Math.floor(minsTotal / 60);
        const mins = minsTotal % 60;
        if (hours > 0 && mins > 0) {
            return hours + "h " + mins + "m";
        }
        if (hours > 0) {
            return hours + "h";
        }
        return mins + "m";
    }

    // Strictly switches CPU/platform power profile only (never touches brightness or audio)
    function setPowerMode(modeName) {
        if (!hasPowerProfiles) {
            console.warn("[Delta:Power] power-profiles-daemon / tuned-ppd unavailable.");
            return false;
        }

        const key = String(modeName || "").toUpperCase();
        try {
            if (key === "STRADA") {
                PowerProfiles.profile = PowerProfile.PowerSaver;
                return true;
            }
            if (key === "SPORT") {
                PowerProfiles.profile = PowerProfile.Balanced;
                return true;
            }
            if (key === "CORSA") {
                if (!hasPerformanceProfile) {
                    return false;
                }
                PowerProfiles.profile = PowerProfile.Performance;
                return true;
            }
        } catch (e) {
            console.warn("[Delta:Power] Failed to set PowerProfiles.profile:", e);
        }
        return false;
    }

    // =========================================================================
    // 2. ON-DEMAND DISPLAY & KEYBOARD BRIGHTNESS + EVENT-DRIVEN D-BUS SYNC
    // =========================================================================
    // Structural descriptors ONLY — never reassigned during slider drag so
    // Repeater delegates in BrightnessOverlay stay mounted at 1:1 framerate.
    property var internalDisplays: []
    property var externalDisplays: []
    readonly property var displays: internalDisplays.concat(externalDisplays)

    // Live optimistic percent values keyed by display id: { "<id>": 0..100 }
    property var displayValues: ({})

    property bool hasKeyboardBacklight: false
    property string keyboardDeviceName: ""
    property int keyboardBrightness: 0
    property int keyboardMaxValue: 2
    readonly property int keyboardMaxBrightness: keyboardMaxValue

    // Startup noise guard (1500ms) + 300ms anti-bounce guard for external Fn + Space signals
    property bool startupGuardActive: true
    property double lastKbdWriteMs: 0
    property bool _rescanBacklightQueued: false

    Timer {
        id: startupGuardTimer
        interval: 1500
        repeat: false
        running: true
        onTriggered: power.startupGuardActive = false
    }

    property bool refreshingBrightness: false
    property bool ddcChecked: false
    property bool ddcAvailable: false

    // Pending debounce queues (only subprocess writes are debounced; UI values stay live)
    property var pendingBacklight: ({})
    property var pendingDdc: ({})
    property int pendingKeyboardValue: -1

    readonly property string ddcQueryScript: [
        "if ! command -v ddcutil >/dev/null 2>&1; then",
        "  exit 127",
        "fi",
        "ddcutil detect --brief 2>/dev/null | awk '",
        "  /^Display [0-9]+/ { disp=$2; model=\"\"; next }",
        "  /^Invalid display/ { disp=\"\"; model=\"\"; next }",
        "  /Monitor:/ && disp != \"\" {",
        "    sub(/^.*Monitor:[[:space:]]*/, \"\");",
        "    n = split($0, parts, \":\");",
        "    model = (n >= 2 && parts[2] != \"\") ? parts[2] : parts[1];",
        "    print disp \"|\" model;",
        "    disp=\"\";",
        "  }",
        "' | while IFS='|' read -r num label; do",
        "  [ -n \"$num\" ] || continue",
        "  line=\"$(ddcutil getvcp 10 --brief --display \"$num\" 2>/dev/null | head -n1)\"",
        "  cur=\"$(printf '%s' \"$line\" | awk '{print $4}')\"",
        "  max=\"$(printf '%s' \"$line\" | awk '{print $5}')\"",
        "  case \"$cur:$max\" in",
        "    *[!0-9:]*|\"\"|*:\"\"|*:0) pct=50 ;;",
        "    *) pct=$(( (cur * 100 + max / 2) / max )) ;;",
        "  esac",
        "  [ -n \"$label\" ] || label=\"External $num\"",
        "  printf '%s|%s|%s\\n' \"$num\" \"$label\" \"$pct\"",
        "done"
    ].join("\n")

    function clampPercent(val) {
        const n = Math.round(Number(val));
        if (isNaN(n)) {
            return 0;
        }
        return Math.max(0, Math.min(100, n));
    }

    function sameDisplayDescriptors(a, b) {
        if (a.length !== b.length) {
            return false;
        }
        for (let i = 0; i < a.length; ++i) {
            if (a[i].id !== b[i].id || a[i].label !== b[i].label || a[i].backend !== b[i].backend) {
                return false;
            }
        }
        return true;
    }

    function formatBacklightLabel(devName, index, totalCount) {
        if (totalCount <= 1) {
            return "Display";
        }
        const cleaned = String(devName || "")
            .replace(/_backlight$/i, "")
            .replace(/[_-]+/g, " ")
            .trim();
        if (cleaned.length === 0) {
            return "Display " + (index + 1);
        }
        return cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
    }

    function displayBrightness(displayId) {
        if (displayValues[displayId] !== undefined) {
            return displayValues[displayId];
        }
        return 50;
    }

    // Handles live UPower D-Bus KbdBacklight signals (e.g. ThinkPad Fn + Space)
    function handleKbdMonitorLine(line) {
        if (!line || line.length === 0) {
            return;
        }
        const match = line.match(/BrightnessChanged(?:WithSource)?\s*\(\s*(\d+)/);
        if (!match) {
            return;
        }
        // Anti-bounce guard: ignore signals echoed within 300ms of our own slider write
        if ((Date.now() - lastKbdWriteMs) < 300) {
            return;
        }
        const rawVal = parseInt(match[1], 10);
        if (isNaN(rawVal)) {
            return;
        }
        const maxVal = Math.max(1, keyboardMaxValue);
        keyboardBrightness = clampPercent(Math.round((rawVal / maxVal) * 100));

        if (!startupGuardActive) {
            if (internalDisplays.length === 0 && !backlightScanProc.running) {
                backlightScanProc.running = true;
            }
            ShellState.triggerHotIsland("brightness", 2200);
        }
    }

    // Triggered on-demand (BrightnessOverlay, Control Center, or hotBrightness IPC — zero background polling)
    function refreshBrightness() {
        refreshingBrightness = true;

        if (!backlightScanProc.running) {
            backlightScanProc.running = true;
        } else {
            _rescanBacklightQueued = true;
        }
        if (!kbdScanProc.running) {
            kbdScanProc.running = true;
        }
        if ((!ddcChecked || ddcAvailable) && !ddcScanProc.running) {
            ddcScanProc.running = true;
        }
    }

    function setDisplayBrightness(displayId, percent) {
        const pct = clampPercent(percent);

        // Optimistic live update on displayValues ONLY (never mutates displays array)
        const nextVals = Object.assign({}, displayValues);
        nextVals[displayId] = pct;
        displayValues = nextVals;

        let backend = "";
        for (let i = 0; i < displays.length; ++i) {
            if (displays[i].id === displayId) {
                backend = displays[i].backend;
                break;
            }
        }

        if (backend === "brightnessctl") {
            const nextMap = Object.assign({}, pendingBacklight);
            nextMap[displayId] = pct;
            pendingBacklight = nextMap;
            backlightDebounce.restart();
        } else if (backend === "ddcutil") {
            const nextMap = Object.assign({}, pendingDdc);
            nextMap[displayId] = pct;
            pendingDdc = nextMap;
            ddcDebounce.restart();
        }
    }

    function setKeyboardBrightness(percent) {
        if (!hasKeyboardBacklight || keyboardDeviceName.length === 0) {
            return;
        }
        const pct = clampPercent(percent);
        lastKbdWriteMs = Date.now();
        keyboardBrightness = pct;
        pendingKeyboardValue = pct;
        kbdDebounce.restart();
    }

    function parseBacklightOutput(rawText) {
        const lines = (rawText || "").split("\n");
        const parsed = [];
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            const parts = line.split(",");
            if (parts.length < 5) {
                continue;
            }
            const dev = parts[0].trim();
            const curRaw = parseInt(parts[2].trim(), 10);
            const maxRaw = parseInt(parts[4].trim(), 10);
            let pct = clampPercent(parts[3].replace("%", "").trim());
            if (!isNaN(curRaw) && !isNaN(maxRaw) && maxRaw > 0) {
                pct = clampPercent(Math.round((curRaw / maxRaw) * 100));
            }
            if (dev.length > 0) {
                parsed.push({ dev: dev, pct: pct });
            }
        }

        const nextDescriptors = [];
        const nextVals = Object.assign({}, displayValues);
        for (let j = 0; j < parsed.length; ++j) {
            const id = parsed[j].dev;
            nextDescriptors.push({
                id: id,
                label: formatBacklightLabel(id, j, parsed.length),
                backend: "brightnessctl"
            });
            if (pendingBacklight[id] === undefined) {
                nextVals[id] = parsed[j].pct;
            }
        }

        displayValues = nextVals;
        if (!sameDisplayDescriptors(internalDisplays, nextDescriptors)) {
            internalDisplays = nextDescriptors;
        }
    }

    function parseKbdOutput(rawText) {
        const lines = (rawText || "").split("\n");
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            const parts = line.split(",");
            if (parts.length < 5) {
                continue;
            }
            const dev = parts[0].trim();
            if (dev.toLowerCase().indexOf("kbd_backlight") === -1) {
                continue;
            }

            const curRaw = parseInt(parts[2].trim(), 10);
            const maxRaw = parseInt(parts[4].trim(), 10);
            const resolvedMax = (!isNaN(maxRaw) && maxRaw > 0) ? maxRaw : 2;
            let pct = clampPercent(parts[3].replace("%", "").trim());
            if (!isNaN(curRaw)) {
                pct = clampPercent(Math.round((curRaw / resolvedMax) * 100));
            }

            keyboardMaxValue = resolvedMax;
            keyboardDeviceName = dev;
            hasKeyboardBacklight = true;
            if (pendingKeyboardValue < 0 && (Date.now() - lastKbdWriteMs) >= 300) {
                keyboardBrightness = pct;
            }
            return;
        }

        hasKeyboardBacklight = false;
        keyboardDeviceName = "";
        keyboardMaxValue = 2;
        keyboardBrightness = 0;
    }

    function parseDdcOutput(rawText) {
        const lines = (rawText || "").split("\n");
        const nextDescriptors = [];
        const nextVals = Object.assign({}, displayValues);

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            const parts = line.split("|");
            if (parts.length < 3) {
                continue;
            }
            const num = parts[0].trim();
            const label = parts[1].trim() || ("Display " + num);
            const pct = clampPercent(parts[2].trim());
            if (num.length > 0) {
                const id = "ddc:" + num;
                nextDescriptors.push({
                    id: id,
                    label: label,
                    backend: "ddcutil"
                });
                if (pendingDdc[id] === undefined) {
                    nextVals[id] = pct;
                }
            }
        }

        displayValues = nextVals;
        if (!sameDisplayDescriptors(externalDisplays, nextDescriptors)) {
            externalDisplays = nextDescriptors;
        }
    }

    function updateRefreshingFlag() {
        refreshingBrightness = backlightScanProc.running || kbdScanProc.running || ddcScanProc.running;
    }

    // Event-driven UPower KbdBacklight monitor (zero-CPU sleeping D-Bus listener whenever hardware exists)
    Process {
        id: kbdMonitorProc
        running: power.hasKeyboardBacklight
        command: [
            "gdbus", "monitor",
            "--system",
            "--dest", "org.freedesktop.UPower",
            "--object-path", "/org/freedesktop/UPower/KbdBacklight"
        ]

        stdout: SplitParser {
            onRead: line => power.handleKbdMonitorLine(line)
        }
    }

    // Internal display scan (`brightnessctl -l -m -c backlight`)
    Process {
        id: backlightScanProc
        command: ["brightnessctl", "-l", "-m", "-c", "backlight"]

        stdout: StdioCollector {
            id: backlightStdout
            onStreamFinished: power.parseBacklightOutput(backlightStdout.text)
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && power.internalDisplays.length === 0) {
                power.internalDisplays = [];
            }
            if (power._rescanBacklightQueued) {
                power._rescanBacklightQueued = false;
                backlightScanProc.running = true;
                return;
            }
            power.updateRefreshingFlag();
        }
    }

    // Full LED list scan (`brightnessctl -l -m -c leds`) so kbd_backlight is never missed
    Process {
        id: kbdScanProc
        command: ["brightnessctl", "-l", "-m", "-c", "leds"]

        stdout: StdioCollector {
            id: kbdStdout
            onStreamFinished: power.parseKbdOutput(kbdStdout.text)
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                power.hasKeyboardBacklight = false;
                power.keyboardDeviceName = "";
                power.keyboardMaxValue = 2;
            }
            power.updateRefreshingFlag();
        }
    }

    // Optional external monitor DDC/CI scan (gracefully skipped if ddcutil is absent)
    Process {
        id: ddcScanProc
        command: ["sh", "-c", power.ddcQueryScript]

        stdout: StdioCollector {
            id: ddcStdout
            onStreamFinished: power.parseDdcOutput(ddcStdout.text)
        }

        onExited: (exitCode, exitStatus) => {
            power.ddcChecked = true;
            if (exitCode === 127) {
                power.ddcAvailable = false;
                power.externalDisplays = [];
            } else {
                power.ddcAvailable = true;
            }
            power.updateRefreshingFlag();
        }
    }

    // Debounced internal backlight writer (50ms)
    Timer {
        id: backlightDebounce
        interval: 50
        repeat: false
        onTriggered: {
            const keys = Object.keys(power.pendingBacklight);
            if (keys.length === 0) {
                return;
            }
            const devId = keys[0];
            const pct = power.pendingBacklight[devId];
            const nextMap = Object.assign({}, power.pendingBacklight);
            delete nextMap[devId];
            power.pendingBacklight = nextMap;

            if (backlightApplyProc.running) {
                const requeue = Object.assign({}, power.pendingBacklight);
                requeue[devId] = pct;
                power.pendingBacklight = requeue;
                backlightDebounce.restart();
                return;
            }
            backlightApplyProc.command = ["brightnessctl", "-d", devId, "-q", "set", pct + "%"];
            backlightApplyProc.running = true;
        }
    }

    Process {
        id: backlightApplyProc
        onExited: (exitCode, exitStatus) => {
            if (Object.keys(power.pendingBacklight).length > 0) {
                backlightDebounce.restart();
            }
        }
    }

    // Debounced keyboard backlight writer (50ms) — maps 0..100% cleanly to exact 0..max integer step
    Timer {
        id: kbdDebounce
        interval: 50
        repeat: false
        onTriggered: {
            if (power.pendingKeyboardValue < 0 || power.keyboardDeviceName.length === 0) {
                return;
            }
            if (kbdApplyProc.running) {
                kbdDebounce.restart();
                return;
            }
            const pct = power.pendingKeyboardValue;
            power.pendingKeyboardValue = -1;

            const maxSteps = Math.max(1, power.keyboardMaxValue);
            const rawStep = Math.max(0, Math.min(maxSteps, Math.round((pct / 100.0) * maxSteps)));
            power.lastKbdWriteMs = Date.now();
            kbdApplyProc.command = ["brightnessctl", "-d", power.keyboardDeviceName, "-q", "set", String(rawStep)];
            kbdApplyProc.running = true;
        }
    }

    Process {
        id: kbdApplyProc
        onExited: (exitCode, exitStatus) => {
            if (power.pendingKeyboardValue >= 0) {
                kbdDebounce.restart();
            }
        }
    }

    // Debounced external DDC/CI writer (250ms — I2C bus friendly)
    Timer {
        id: ddcDebounce
        interval: 250
        repeat: false
        onTriggered: {
            const keys = Object.keys(power.pendingDdc);
            if (keys.length === 0 || !power.ddcAvailable) {
                return;
            }
            const key = keys[0];
            const pct = power.pendingDdc[key];
            const nextMap = Object.assign({}, power.pendingDdc);
            delete nextMap[key];
            power.pendingDdc = nextMap;

            if (ddcApplyProc.running) {
                const requeue = Object.assign({}, power.pendingDdc);
                requeue[key] = pct;
                power.pendingDdc = requeue;
                ddcDebounce.restart();
                return;
            }
            const dispNum = key.replace(/^ddc:/, "");
            ddcApplyProc.command = ["ddcutil", "setvcp", "10", String(pct), "--display", dispNum];
            ddcApplyProc.running = true;
        }
    }

    Process {
        id: ddcApplyProc
        onExited: (exitCode, exitStatus) => {
            if (Object.keys(power.pendingDdc).length > 0) {
                ddcDebounce.restart();
            }
        }
    }

    Component.onDestruction: {
        startupGuardTimer.stop();
        kbdMonitorProc.running = false;
        backlightDebounce.stop();
        kbdDebounce.stop();
        ddcDebounce.stop();
        backlightScanProc.running = false;
        kbdScanProc.running = false;
        ddcScanProc.running = false;
        backlightApplyProc.running = false;
        kbdApplyProc.running = false;
        ddcApplyProc.running = false;
    }
}
