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
        if (batteryDev.state === UPowerDeviceState.Discharging) {
            return false;
        }
        // When a fresh sysfs sample confirms AC is online with 0 W and status != Charging
        // (e.g. 100% Full or ThinkPad 80% charge threshold), do not wait 30s for UPower to catch up.
        if (_sysfsSampled && _sysfsHasPowerMetric && _sysfsAcOnline && !_sysfsBatCharging && _sysfsWatts <= 0.1) {
            return false;
        }
        if (batteryDev.state === UPowerDeviceState.Charging || _sysfsBatCharging) {
            return true;
        }
        return batteryDev.state === UPowerDeviceState.PendingCharge && _effectiveRawWatts > 0.1;
    }

    readonly property bool isPluggedIn: {
        if (!hasBattery) {
            return _sysfsAcOnline;
        }
        if (batteryDev.state === UPowerDeviceState.Discharging && UPower.onBattery === true) {
            return false;
        }
        if (isCharging || _sysfsAcOnline) {
            return true;
        }
        return batteryDev.state === UPowerDeviceState.FullyCharged
            || batteryDev.state === UPowerDeviceState.PendingCharge
            || UPower.onBattery === false;
    }

    readonly property bool isFull: {
        if (!hasBattery) {
            return false;
        }
        return batteryDev.state === UPowerDeviceState.FullyCharged
            || (isPluggedIn && percentage >= 100 && chargingWatts <= 0.1);
    }

    // =========================================================================
    // LIVE POWER DELIVERY TELEMETRY (sysfs BAT* + ucsi-source-psy-* + UPower)
    // Zero idle polling: runs once on plug-in (+ 900ms PD settle read) and
    // every 2s strictly while isPluggedIn AND battery island is open/hot.
    // =========================================================================
    property real _sysfsWatts: 0.0
    property real _sysfsVoltageV: 0.0
    property real _sysfsCurrentA: 0.0
    property real _sysfsAdapterMaxWatts: 0.0
    property bool _sysfsAcOnline: false
    property bool _sysfsBatCharging: false
    property bool _sysfsSampled: false
    property bool _sysfsHasPowerMetric: false
    property int _wattageViewers: 0
    property bool _lastPluggedState: false
    property bool _plugStateInitialized: false

    readonly property real _upowerWatts: {
        if (!hasBattery || !batteryDev || !batteryDev.ready) {
            return 0.0;
        }
        const st = batteryDev.state;
        const activeState = (st === UPowerDeviceState.Charging || st === UPowerDeviceState.PendingCharge);
        if (!activeState && !_sysfsBatCharging) {
            return 0.0;
        }
        const rate = Number(batteryDev.changeRate);
        if (isNaN(rate)) {
            return 0.0;
        }
        return Math.abs(rate);
    }

    readonly property real _effectiveRawWatts: {
        // Once sysfs has returned a valid power_now/current_now sample, trust it (including 0.0 W at Full/charge limit)
        if (_sysfsSampled && _sysfsHasPowerMetric) {
            return _sysfsWatts > 0.1 ? _sysfsWatts : 0.0;
        }
        if (_sysfsWatts > 0.1) {
            return _sysfsWatts;
        }
        if (_upowerWatts > 0.1) {
            return _upowerWatts;
        }
        return 0.0;
    }

    readonly property real chargingWatts: {
        if (!hasBattery || !isPluggedIn) {
            return 0.0;
        }
        return Math.round(_effectiveRawWatts * 10.0) / 10.0;
    }

    readonly property real chargingVoltageV: {
        if (!hasBattery || !isPluggedIn) {
            return 0.0;
        }
        if (_sysfsVoltageV > 0.1) {
            return Math.round(_sysfsVoltageV * 10.0) / 10.0;
        }
        return 0.0;
    }

    readonly property real chargingCurrentA: {
        if (!hasBattery || !isPluggedIn) {
            return 0.0;
        }
        if (_sysfsCurrentA > 0.005) {
            return Math.round(_sysfsCurrentA * 100.0) / 100.0;
        }
        if (chargingWatts > 0.1 && chargingVoltageV > 1.0) {
            return Math.round((chargingWatts / chargingVoltageV) * 100.0) / 100.0;
        }
        return 0.0;
    }

    readonly property real adapterMaxWatts: {
        if (!isPluggedIn || _sysfsAdapterMaxWatts <= 0.1) {
            return 0.0;
        }
        return Math.round(_sysfsAdapterMaxWatts * 10.0) / 10.0;
    }

    readonly property string chargingTier: {
        if (!isPluggedIn) {
            return "battery";
        }
        if (chargingWatts >= 30.0) {
            return "fast";
        }
        if (chargingWatts >= 10.0) {
            return "standard";
        }
        if (chargingWatts > 0.1) {
            return "trickle";
        }
        return "ac_idle";
    }

    readonly property bool hasChargingWatts: isPluggedIn && chargingWatts > 0.1

    readonly property string chargingWattsText: {
        if (!isPluggedIn) {
            return "0.0 W";
        }
        if (chargingWatts > 0.1) {
            return chargingWatts.toFixed(1) + " W";
        }
        return "0.0 W · AC";
    }

    // Single fast POSIX sh probe scanning BAT*, Mains/USB AC supplies, and ucsi-source-psy-* PD contracts
    readonly property string _sysfsPowerScript: [
        "ac_online=0",
        "bat_charging=0",
        "has_power_metric=0",
        "total_uw=0",
        "total_ua=0",
        "max_uv=0",
        "pd_max_uw=0",
        "for sup in /sys/class/power_supply/*; do",
        "  [ -d \"$sup\" ] || continue",
        "  name=\"${sup##*/}\"",
        "  stype=\"\"",
        "  [ -r \"$sup/type\" ] && read -r stype < \"$sup/type\" 2>/dev/null",
        "  case \"$name\" in",
        "    BAT*)",
        "      bstat=\"\"",
        "      [ -r \"$sup/status\" ] && read -r bstat < \"$sup/status\" 2>/dev/null",
        "      [ \"$bstat\" = \"Charging\" ] && bat_charging=1",
        "      if [ -r \"$sup/power_now\" ] || [ -r \"$sup/current_now\" ]; then has_power_metric=1; fi",
        "      v=0",
        "      if [ -r \"$sup/voltage_now\" ]; then",
        "        read -r v < \"$sup/voltage_now\" 2>/dev/null",
        "        v=\"${v#-}\"",
        "        case \"$v\" in ''|*[!0-9]*) v=0 ;; esac",
        "      fi",
        "      if [ \"$v\" -gt \"$max_uv\" ]; then max_uv=$v; fi",
        "      if [ \"$bstat\" != \"Discharging\" ]; then",
        "        p=0",
        "        if [ -r \"$sup/power_now\" ]; then",
        "          read -r p < \"$sup/power_now\" 2>/dev/null",
        "          p=\"${p#-}\"",
        "          case \"$p\" in ''|*[!0-9]*) p=0 ;; esac",
        "        fi",
        "        c=0",
        "        if [ -r \"$sup/current_now\" ]; then",
        "          read -r c < \"$sup/current_now\" 2>/dev/null",
        "          c=\"${c#-}\"",
        "          case \"$c\" in ''|*[!0-9]*) c=0 ;; esac",
        "        fi",
        "        if [ \"$p\" -le 0 ] && [ \"$c\" -gt 0 ] && [ \"$v\" -gt 0 ]; then",
        "          p=$(( (c / 1000) * (v / 1000) ))",
        "        fi",
        "        total_uw=$((total_uw + p))",
        "        total_ua=$((total_ua + c))",
        "      fi",
        "      ;;",
        "    ucsi-source-psy-*)",
        "      on=0",
        "      if [ -r \"$sup/online\" ]; then",
        "        read -r on < \"$sup/online\" 2>/dev/null",
        "        [ \"$on\" = \"1\" ] && ac_online=1",
        "      fi",
        "      if [ \"$on\" = \"1\" ]; then",
        "        vmax=0; cmax=0; vnow=0; cnow=0",
        "        [ -r \"$sup/voltage_max\" ] && read -r vmax < \"$sup/voltage_max\" 2>/dev/null",
        "        [ -r \"$sup/current_max\" ] && read -r cmax < \"$sup/current_max\" 2>/dev/null",
        "        [ -r \"$sup/voltage_now\" ] && read -r vnow < \"$sup/voltage_now\" 2>/dev/null",
        "        [ -r \"$sup/current_now\" ] && read -r cnow < \"$sup/current_now\" 2>/dev/null",
        "        vmax=\"${vmax#-}\"; cmax=\"${cmax#-}\"; vnow=\"${vnow#-}\"; cnow=\"${cnow#-}\"",
        "        case \"$vmax\" in ''|*[!0-9]*) vmax=0 ;; esac",
        "        case \"$cmax\" in ''|*[!0-9]*) cmax=0 ;; esac",
        "        case \"$vnow\" in ''|*[!0-9]*) vnow=0 ;; esac",
        "        case \"$cnow\" in ''|*[!0-9]*) cnow=0 ;; esac",
        "        pd_uw=0",
        "        if [ \"$vmax\" -gt 0 ] && [ \"$cmax\" -gt 0 ]; then",
        "          pd_uw=$(( (vmax / 1000) * (cmax / 1000) ))",
        "        elif [ \"$vnow\" -gt 0 ] && [ \"$cnow\" -gt 0 ]; then",
        "          pd_uw=$(( (vnow / 1000) * (cnow / 1000) ))",
        "        fi",
        "        if [ \"$pd_uw\" -gt \"$pd_max_uw\" ]; then pd_max_uw=$pd_uw; fi",
        "      fi",
        "      ;;",
        "    *)",
        "      if [ \"$stype\" = \"Mains\" ] || [ \"$stype\" = \"USB\" ] || [ \"$stype\" = \"USB_PD\" ] || [ \"$stype\" = \"USB_C\" ]; then",
        "        on=0",
        "        if [ -r \"$sup/online\" ]; then",
        "          read -r on < \"$sup/online\" 2>/dev/null",
        "          [ \"$on\" = \"1\" ] && ac_online=1",
        "        fi",
        "      fi",
        "      ;;",
        "  esac",
        "done",
        "printf '%s|%s|%s|%s|%s|%s|%s\\n' \"$ac_online\" \"$bat_charging\" \"$total_uw\" \"$max_uv\" \"$total_ua\" \"$pd_max_uw\" \"$has_power_metric\""
    ].join("\n")

    function registerWattageViewer() {
        _wattageViewers += 1;
        if (hasBattery && isPluggedIn) {
            _probeSysfsTelemetry();
        }
    }

    function unregisterWattageViewer() {
        _wattageViewers = Math.max(0, _wattageViewers - 1);
        if (_wattageViewers === 0) {
            wattageProbeProc.running = false;
        }
    }

    function _clearSysfsTelemetry() {
        _sysfsWatts = 0.0;
        _sysfsVoltageV = 0.0;
        _sysfsCurrentA = 0.0;
        _sysfsAdapterMaxWatts = 0.0;
        _sysfsAcOnline = false;
        _sysfsBatCharging = false;
        _sysfsSampled = false;
        _sysfsHasPowerMetric = false;
    }

    function _probeSysfsTelemetry() {
        if (!hasBattery || wattageProbeProc.running) {
            return;
        }
        wattageProbeProc.running = true;
    }

    function _parseSysfsTelemetry(rawText) {
        const line = String(rawText || "").trim();
        const parts = line.split("|");
        if (parts.length < 7) {
            return;
        }

        const acOnline = parts[0].trim() === "1";
        const batCharging = parts[1].trim() === "1";
        const uw = Number(parts[2].trim());
        const uv = Number(parts[3].trim());
        const ua = Number(parts[4].trim());
        const pdUw = Number(parts[5].trim());
        const hasPowerMetric = parts[6].trim() === "1";

        _sysfsSampled = true;
        _sysfsHasPowerMetric = hasPowerMetric;
        _sysfsAcOnline = acOnline;
        _sysfsBatCharging = batCharging;

        if (!acOnline && !batCharging && UPower.onBattery === true) {
            _sysfsWatts = 0.0;
            _sysfsVoltageV = 0.0;
            _sysfsCurrentA = 0.0;
            _sysfsAdapterMaxWatts = 0.0;
            return;
        }

        _sysfsWatts = (!isNaN(uw) && uw > 0) ? (Math.round((uw / 1000000.0) * 10.0) / 10.0) : 0.0;
        _sysfsVoltageV = (!isNaN(uv) && uv > 0) ? (Math.round((uv / 1000000.0) * 10.0) / 10.0) : 0.0;
        _sysfsCurrentA = (!isNaN(ua) && ua > 0) ? (Math.round((ua / 1000000.0) * 100.0) / 100.0) : 0.0;
        _sysfsAdapterMaxWatts = (!isNaN(pdUw) && pdUw > 0) ? (Math.round((pdUw / 1000000.0) * 10.0) / 10.0) : 0.0;
    }

    function _handlePlugStateTransition() {
        const plugged = isPluggedIn;
        if (!_plugStateInitialized) {
            _plugStateInitialized = true;
            _lastPluggedState = plugged;
            if (plugged) {
                _probeSysfsTelemetry();
            }
            return;
        }
        if (plugged === _lastPluggedState) {
            return;
        }
        _lastPluggedState = plugged;
        if (plugged) {
            // Probe immediately on plug-in + once more after 900ms for USB-C PD & EC power_now settle
            _probeSysfsTelemetry();
            plugSettleTimer.restart();
            if (!startupGuardActive && hasBattery) {
                ShellState.triggerHotIsland("battery", 4000);
            }
        } else {
            plugSettleTimer.stop();
            wattageProbeProc.running = false;
            _clearSysfsTelemetry();
        }
        _checkTopUpAutoRestore();
        if (Settings.hydrated && powerManagementEnabled) {
            applyHypridle();
        }
    }

    onIsPluggedInChanged: _handlePlugStateTransition()
    onPercentageChanged: _checkTopUpAutoRestore()
    onIsFullChanged: _checkTopUpAutoRestore()
    onIsChargingChanged: {
        if (isCharging && hasBattery) {
            _probeSysfsTelemetry();
        }
        _checkTopUpAutoRestore();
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
            "[Reticle:Power] battery state=" + batteryDev.state
            + " onBattery=" + UPower.onBattery
            + " isCharging=" + isCharging
            + " isPluggedIn=" + isPluggedIn
        );
    }

    Component.onCompleted: {
        maybeLogBatteryState();
        _handlePlugStateTransition();
        // Fast sysfs probes for brightness/kbd D-Bus listeners; defer Python power_manager.py to idle
        if (!backlightScanProc.running) {
            backlightScanProc.running = true;
        }
        if (!kbdScanProc.running) {
            kbdScanProc.running = true;
        }
        startupPmTimer.restart();
        if (topUpOnceActive && isPluggedIn) {
            _topUpSawPluggedIn = true;
        }
    }

    Connections {
        target: power.batteryDev
        function onReadyChanged() {
            power.maybeLogBatteryState();
            power._handlePlugStateTransition();
        }
        function onStateChanged() {
            if (power.batteryDev && power.batteryDev.state === UPowerDeviceState.Discharging) {
                plugSettleTimer.stop();
                wattageProbeProc.running = false;
                power._clearSysfsTelemetry();
            } else if (power.hasBattery && power.isPluggedIn) {
                power._probeSysfsTelemetry();
            }
        }
    }

    Connections {
        target: UPower
        function onOnBatteryChanged() {
            if (UPower.onBattery === true) {
                plugSettleTimer.stop();
                wattageProbeProc.running = false;
                power._clearSysfsTelemetry();
            } else if (power.hasBattery) {
                power._probeSysfsTelemetry();
                plugSettleTimer.restart();
            }
            if (Settings.hydrated && power.powerManagementEnabled) {
                power.applyHypridle();
            }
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
            console.warn("[Reticle:Power] power-profiles-daemon / tuned-ppd unavailable.");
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
            console.warn("[Reticle:Power] Failed to set PowerProfiles.profile:", e);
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

    // One-shot settle read 900ms after plug-in so USB-C PD contract & EC power_now stabilize
    Timer {
        id: plugSettleTimer
        interval: 900
        repeat: false
        onTriggered: {
            if (power.hasBattery && power.isPluggedIn) {
                power._probeSysfsTelemetry();
            }
        }
    }

    // Strict 0% idle CPU: declarative running binding (never broken via imperative stop())
    Timer {
        id: wattageRefreshTimer
        interval: 2000
        repeat: true
        running: power.hasBattery && power.isPluggedIn && power._wattageViewers > 0
        onTriggered: power._probeSysfsTelemetry()
    }

    Process {
        id: wattageProbeProc
        command: ["sh", "-c", power._sysfsPowerScript]

        stdout: StdioCollector {
            id: wattageStdout
            onStreamFinished: power._parseSysfsTelemetry(wattageStdout.text)
        }
    }

    // =========================================================================
    // 3. POWER MANAGEMENT, HYPRIDLE ORCHESTRATOR & CHARGE THRESHOLDS (PHASE 9)
    // =========================================================================
    readonly property string powerManagerScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/power_manager.py").toString().replace(/^file:\/\//, "")
    )

    // Reactive persistent settings backed by Settings.power (~/.config/reticle/settings.json)
    readonly property var powerConfig: Settings.power || Settings.defaultPowerConfig()
    readonly property bool powerManagementEnabled: powerConfig.powerManagementEnabled !== false
    readonly property int acDimSeconds: (powerConfig.ac && powerConfig.ac.dimSeconds !== undefined) ? Number(powerConfig.ac.dimSeconds) : 300
    readonly property int acScreensaverSeconds: (powerConfig.ac && powerConfig.ac.screensaverSeconds !== undefined) ? Number(powerConfig.ac.screensaverSeconds) : 600
    readonly property int acLockSeconds: (powerConfig.ac && powerConfig.ac.lockSeconds !== undefined) ? Number(powerConfig.ac.lockSeconds) : 660
    readonly property int acSuspendSeconds: (powerConfig.ac && powerConfig.ac.suspendSeconds !== undefined) ? Number(powerConfig.ac.suspendSeconds) : 0

    readonly property int batteryDimSeconds: (powerConfig.battery && powerConfig.battery.dimSeconds !== undefined) ? Number(powerConfig.battery.dimSeconds) : 180
    readonly property int batteryScreensaverSeconds: (powerConfig.battery && powerConfig.battery.screensaverSeconds !== undefined) ? Number(powerConfig.battery.screensaverSeconds) : 300
    readonly property int batteryLockSeconds: (powerConfig.battery && powerConfig.battery.lockSeconds !== undefined) ? Number(powerConfig.battery.lockSeconds) : 360
    readonly property int batterySuspendSeconds: (powerConfig.battery && powerConfig.battery.suspendSeconds !== undefined) ? Number(powerConfig.battery.suspendSeconds) : 900

    readonly property bool screensaverGraceEnabled: powerConfig.screensaverGraceEnabled !== false
    readonly property int screensaverGraceSeconds: (powerConfig.screensaverGraceSeconds !== undefined) ? Number(powerConfig.screensaverGraceSeconds) : 20
    readonly property bool lockBeforeSuspend: powerConfig.lockBeforeSuspend !== false
    readonly property bool inhibitOnAC: powerConfig.inhibitOnAC === true
    readonly property bool inhibitFullscreen: powerConfig.inhibitFullscreen !== false
    readonly property bool inhibitAudio: powerConfig.inhibitAudio !== false
    readonly property bool chargeLimitEnabled: powerConfig.chargeLimitEnabled !== false
    readonly property int chargeStartThreshold: (powerConfig.chargeStartThreshold !== undefined) ? Number(powerConfig.chargeStartThreshold) : 75
    readonly property int chargeEndThreshold: (powerConfig.chargeEndThreshold !== undefined) ? Number(powerConfig.chargeEndThreshold) : 80
    readonly property bool topUpOnceActive: powerConfig.topUpOnceActive === true
    readonly property int topUpSavedStart: (powerConfig.topUpSavedStart !== undefined) ? Number(powerConfig.topUpSavedStart) : chargeStartThreshold
    readonly property int topUpSavedEnd: (powerConfig.topUpSavedEnd !== undefined) ? Number(powerConfig.topUpSavedEnd) : chargeEndThreshold

    // Caffeine / Idle Inhibitor integration
    readonly property bool caffeineActive: IdleInhibitorService.active

    // Live hardware/daemon status (refreshed on boot, page open, and mutations — zero background polling)
    property bool supportsChargeThresholds: false
    property bool chargeThresholdWritable: false
    property bool udevRuleInstalled: false
    property int hwChargeStartThreshold: 0
    property int hwChargeEndThreshold: 100
    property bool hypridleInstalled: false
    property bool hypridleRunning: false
    property string backendActiveProfile: ""
    property var availableProfiles: []
    property bool powerManagerLoading: false
    property bool powerManagerBusy: false
    property string powerManagerError: ""
    property string powerManagerNotice: ""

    property bool _topUpSawPluggedIn: false
    property bool _topUpRestoring: false
    property bool _hypridleApplyQueued: false

    readonly property string activePowerProfile: {
        if (hasPowerProfiles) {
            if (powerMode === "STRADA") return "power-saver";
            if (powerMode === "CORSA") return "performance";
            return "balanced";
        }
        return backendActiveProfile.length > 0 ? backendActiveProfile : "balanced";
    }

    readonly property bool hasAnyActiveTimer: {
        if (!powerManagementEnabled) {
            return false;
        }
        if (isPluggedIn) {
            const effSuspend = inhibitOnAC ? 0 : acSuspendSeconds;
            return acDimSeconds > 0 || acScreensaverSeconds > 0 || acLockSeconds > 0 || effSuspend > 0;
        }
        return batteryDimSeconds > 0 || batteryScreensaverSeconds > 0 || batteryLockSeconds > 0 || batterySuspendSeconds > 0;
    }

    readonly property string idleAutomationBadge: {
        if (!powerManagementEnabled) {
            return "Paused · Everything Off";
        }
        if (caffeineActive) {
            return "Inhibited · Caffeine Active";
        }
        if (!hasAnyActiveTimer) {
            return "Idle · All Timers Never";
        }
        return hypridleRunning ? "Active · hypridle running" : "Active · Starting hypridle…";
    }

    function _clonePowerConfig() {
        const cur = Settings.normalizePowerConfig(Settings.power);
        return {
            powerManagementEnabled: cur.powerManagementEnabled,
            ac: {
                dimSeconds: cur.ac.dimSeconds,
                screensaverSeconds: cur.ac.screensaverSeconds,
                lockSeconds: cur.ac.lockSeconds,
                suspendSeconds: cur.ac.suspendSeconds
            },
            battery: {
                dimSeconds: cur.battery.dimSeconds,
                screensaverSeconds: cur.battery.screensaverSeconds,
                lockSeconds: cur.battery.lockSeconds,
                suspendSeconds: cur.battery.suspendSeconds
            },
            screensaverGraceEnabled: cur.screensaverGraceEnabled,
            screensaverGraceSeconds: cur.screensaverGraceSeconds,
            lockBeforeSuspend: cur.lockBeforeSuspend,
            inhibitOnAC: cur.inhibitOnAC,
            inhibitFullscreen: cur.inhibitFullscreen,
            inhibitAudio: cur.inhibitAudio,
            chargeLimitEnabled: cur.chargeLimitEnabled,
            chargeStartThreshold: cur.chargeStartThreshold,
            chargeEndThreshold: cur.chargeEndThreshold,
            topUpOnceActive: cur.topUpOnceActive,
            topUpSavedStart: cur.topUpSavedStart,
            topUpSavedEnd: cur.topUpSavedEnd
        };
    }

    function _commitPowerConfig(nextCfg, syncHypridle) {
        Settings.power = Settings.normalizePowerConfig(nextCfg);
        Settings.save();
        if (syncHypridle) {
            applyHypridle();
        }
    }

    function refreshPowerManagerStatus() {
        if (pmStatusProc.running) {
            return;
        }
        powerManagerLoading = true;
        pmStatusProc.command = ["python3", powerManagerScriptPath, "status"];
        pmStatusProc.running = true;
    }

    function applyHypridle() {
        hypridleSyncDebounce.restart();
    }

    function _runHypridleGenerate() {
        if (pmHypridleProc.running) {
            _hypridleApplyQueued = true;
            return;
        }
        // Single source of truth: power_manager.py detects live AC/Battery sysfs state directly
        pmHypridleProc.command = ["python3", powerManagerScriptPath, "generate-hypridle"];
        pmHypridleProc.running = true;
    }

    function setPowerManagementEnabled(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        if (cfg.powerManagementEnabled === nextVal) {
            return;
        }
        cfg.powerManagementEnabled = nextVal;
        powerManagerError = "";
        _commitPowerConfig(cfg, true);
    }

    function setIdleTimer(sourceKey, timerKey, seconds) {
        const src = (sourceKey === "ac" || sourceKey === "battery") ? sourceKey : "ac";
        if (timerKey !== "dimSeconds" && timerKey !== "screensaverSeconds" && timerKey !== "lockSeconds" && timerKey !== "suspendSeconds") {
            return;
        }
        const secs = Math.max(0, Math.round(Number(seconds) || 0));
        const cfg = _clonePowerConfig();
        if (cfg[src][timerKey] === secs) {
            return;
        }
        cfg[src][timerKey] = secs;
        powerManagerError = "";
        _commitPowerConfig(cfg, true);
    }

    function setScreensaverGraceEnabled(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        if (cfg.screensaverGraceEnabled === nextVal) {
            return;
        }
        cfg.screensaverGraceEnabled = nextVal;
        _commitPowerConfig(cfg, true);
    }

    function setScreensaverGraceSeconds(seconds) {
        const secs = Math.max(5, Math.min(300, Math.round(Number(seconds) || 20)));
        const cfg = _clonePowerConfig();
        if (cfg.screensaverGraceSeconds === secs) {
            return;
        }
        cfg.screensaverGraceSeconds = secs;
        _commitPowerConfig(cfg, true);
    }

    function setInhibitOnAC(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        if (cfg.inhibitOnAC === nextVal) {
            return;
        }
        cfg.inhibitOnAC = nextVal;
        _commitPowerConfig(cfg, true);
    }

    function setInhibitFullscreen(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        if (cfg.inhibitFullscreen === nextVal) {
            return;
        }
        cfg.inhibitFullscreen = nextVal;
        _commitPowerConfig(cfg, false);
    }

    function setInhibitAudio(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        if (cfg.inhibitAudio === nextVal) {
            return;
        }
        cfg.inhibitAudio = nextVal;
        _commitPowerConfig(cfg, false);
    }

    function toggleCaffeine() {
        return IdleInhibitorService.toggle();
    }

    function setPowerProfile(profileId) {
        const p = String(profileId || "").trim().toLowerCase();
        if (p !== "power-saver" && p !== "balanced" && p !== "performance") {
            return false;
        }
        powerManagerError = "";
        // Update native UPower PowerProfiles immediately when available
        if (hasPowerProfiles) {
            if (p === "power-saver") setPowerMode("STRADA");
            else if (p === "performance") setPowerMode("CORSA");
            else setPowerMode("SPORT");
        }
        // Also sync via power_manager.py set-profile for powerprofilesctl parity
        if (!pmProfileProc.running) {
            pmProfileProc.command = ["python3", powerManagerScriptPath, "set-profile", p];
            pmProfileProc.running = true;
        }
        return true;
    }

    function restoreRecommendedDefaults() {
        const def = Settings.defaultPowerConfig();
        // Preserve active top-up / charge limit hardware reality if unsupported
        if (!supportsChargeThresholds) {
            def.topUpOnceActive = false;
        }
        powerManagerError = "";
        powerManagerNotice = "Recommended power defaults restored.";
        _commitPowerConfig(def, true);
        if (supportsChargeThresholds && def.chargeLimitEnabled) {
            _writeHardwareThresholds(def.chargeStartThreshold, def.chargeEndThreshold, "restore");
        }
    }

    function setChargeLimitEnabled(enabled) {
        const nextVal = !!enabled;
        const cfg = _clonePowerConfig();
        cfg.chargeLimitEnabled = nextVal;
        if (!nextVal) {
            cfg.topUpOnceActive = false;
            _topUpSawPluggedIn = false;
        }
        powerManagerError = "";
        _commitPowerConfig(cfg, false);
        if (!supportsChargeThresholds) {
            return;
        }
        if (nextVal) {
            _writeHardwareThresholds(cfg.chargeStartThreshold, cfg.chargeEndThreshold, "limit-on");
        } else {
            _writeHardwareThresholds(0, 100, "limit-off");
        }
    }

    function setChargeThresholds(startVal, endVal) {
        let e = Math.max(50, Math.min(100, Math.round(Number(endVal) || 80)));
        let s = Math.max(40, Math.min(95, Math.round(Number(startVal) || 75)));
        if (s >= e) {
            s = Math.max(40, e - 5);
        }
        const cfg = _clonePowerConfig();
        cfg.chargeStartThreshold = s;
        cfg.chargeEndThreshold = e;
        cfg.chargeLimitEnabled = true;
        cfg.topUpOnceActive = false;
        _topUpSawPluggedIn = false;
        powerManagerError = "";
        _commitPowerConfig(cfg, false);
        if (supportsChargeThresholds) {
            _writeHardwareThresholds(s, e, "set");
        }
    }

    function startTopUpOnce() {
        if (!supportsChargeThresholds || pmThresholdProc.running) {
            return false;
        }
        const cfg = _clonePowerConfig();
        // Remember the user's configured cap so we restore cleanly
        const saveStart = cfg.chargeLimitEnabled ? cfg.chargeStartThreshold : hwChargeStartThreshold;
        const saveEnd = cfg.chargeLimitEnabled ? cfg.chargeEndThreshold : hwChargeEndThreshold;
        cfg.topUpSavedStart = Math.max(0, Math.min(95, saveStart));
        cfg.topUpSavedEnd = Math.max(50, Math.min(100, saveEnd > cfg.topUpSavedStart ? saveEnd : 80));
        powerManagerError = "";
        powerManagerNotice = "";
        _commitPowerConfig(cfg, false);

        powerManagerBusy = true;
        pmThresholdProc._actionKind = "top-up";
        pmThresholdProc.command = ["python3", powerManagerScriptPath, "top-up-once"];
        pmThresholdProc.running = true;
        return true;
    }

    function cancelTopUpOnce() {
        if (!supportsChargeThresholds || pmThresholdProc.running) {
            return false;
        }
        const cfg = _clonePowerConfig();
        const restoreStart = cfg.chargeLimitEnabled ? cfg.topUpSavedStart : 0;
        const restoreEnd = cfg.chargeLimitEnabled ? cfg.topUpSavedEnd : 100;
        powerManagerError = "";
        powerManagerNotice = "";
        _topUpRestoring = true;
        _writeHardwareThresholds(restoreStart, restoreEnd, "cancel-top-up");
        return true;
    }

    function _writeHardwareThresholds(startVal, endVal, actionKind) {
        if (pmThresholdProc.running) {
            return;
        }
        powerManagerBusy = true;
        pmThresholdProc._actionKind = actionKind || "set";
        pmThresholdProc.command = ["python3", powerManagerScriptPath, "set-thresholds", String(startVal), String(endVal)];
        pmThresholdProc.running = true;
    }

    function _checkTopUpAutoRestore() {
        if (!topUpOnceActive || !supportsChargeThresholds || _topUpRestoring || pmThresholdProc.running) {
            return;
        }
        if (isPluggedIn) {
            _topUpSawPluggedIn = true;
        }
        const reachedFull = isFull || percentage >= 99;
        const unpluggedAfterPlug = _topUpSawPluggedIn && !isPluggedIn;
        if (reachedFull || unpluggedAfterPlug) {
            console.info("[Reticle:Power] Top-Up Once auto-restore triggered (pct=" + percentage + "%, plugged=" + isPluggedIn + ")");
            cancelTopUpOnce();
        }
    }

    function _parsePmStatusOutput(rawText) {
        try {
            const data = JSON.parse(String(rawText || "{}"));
            if (!data || typeof data !== "object") {
                return;
            }
            supportsChargeThresholds = data.supportsChargeThresholds === true;
            chargeThresholdWritable = data.chargeThresholdWritable === true;
            udevRuleInstalled = data.udevRuleInstalled === true;
            if (typeof data.chargeStartThreshold === "number") {
                hwChargeStartThreshold = Math.round(data.chargeStartThreshold);
            }
            if (typeof data.chargeEndThreshold === "number") {
                hwChargeEndThreshold = Math.round(data.chargeEndThreshold);
            }
            hypridleInstalled = data.hypridleInstalled === true;
            hypridleRunning = data.hypridleRunning === true;
            if (typeof data.activeProfile === "string") {
                backendActiveProfile = data.activeProfile;
            }
            if (Array.isArray(data.availableProfiles)) {
                availableProfiles = data.availableProfiles;
            }
        } catch (e) {
            console.warn("[Reticle:Power] Failed to parse power_manager.py status:", e);
        }
    }

    Connections {
        target: Settings
        function onHydratedChanged() {
            if (Settings.hydrated) {
                if (power.topUpOnceActive && power.isPluggedIn) {
                    power._topUpSawPluggedIn = true;
                }
                power._checkTopUpAutoRestore();
                startupPmTimer.restart();
            }
        }
    }

    Timer {
        id: startupPmTimer
        interval: 1500
        repeat: false
        onTriggered: {
            power.refreshPowerManagerStatus();
            if (Settings.hydrated) {
                power.applyHypridle();
            }
        }
    }

    Timer {
        id: hypridleSyncDebounce
        interval: 150
        repeat: false
        onTriggered: power._runHypridleGenerate()
    }

    Process {
        id: pmStatusProc
        stdout: StdioCollector { id: pmStatusStdout }
        onExited: (exitCode, exitStatus) => {
            power.powerManagerLoading = false;
            if (exitCode === 0) {
                power._parsePmStatusOutput(pmStatusStdout.text);
            }
        }
    }

    Process {
        id: pmHypridleProc
        stdout: StdioCollector { id: pmHypridleStdout }
        stderr: StdioCollector { id: pmHypridleStderr }
        onExited: (exitCode, exitStatus) => {
            try {
                const data = JSON.parse(String(pmHypridleStdout.text || "{}"));
                if (data && typeof data === "object") {
                    power.hypridleRunning = data.hypridleRunning === true;
                    if (!data.ok && data.error) {
                        power.powerManagerError = String(data.error);
                    }
                }
            } catch (e) {
                if (exitCode !== 0) {
                    const err = String(pmHypridleStderr.text || "").trim();
                    if (err.length > 0) {
                        power.powerManagerError = err;
                    }
                }
            }
            if (power._hypridleApplyQueued) {
                power._hypridleApplyQueued = false;
                power._runHypridleGenerate();
            }
        }
    }

    Process {
        id: pmProfileProc
        stdout: StdioCollector { id: pmProfileStdout }
        onExited: (exitCode, exitStatus) => {
            try {
                const data = JSON.parse(String(pmProfileStdout.text || "{}"));
                if (data && data.ok && data.activeProfile) {
                    power.backendActiveProfile = String(data.activeProfile);
                } else if (data && data.error) {
                    power.powerManagerError = String(data.error);
                }
            } catch (e) {}
        }
    }

    Process {
        id: pmThresholdProc
        property string _actionKind: "set"
        stdout: StdioCollector { id: pmThresholdStdout }
        stderr: StdioCollector { id: pmThresholdStderr }
        onExited: (exitCode, exitStatus) => {
            power.powerManagerBusy = false;
            power._topUpRestoring = false;
            let parsed = null;
            try {
                parsed = JSON.parse(String(pmThresholdStdout.text || "{}"));
            } catch (e) {}

            if (exitCode === 0 && parsed && parsed.ok) {
                power.powerManagerError = "";
                if (typeof parsed.start === "number") power.hwChargeStartThreshold = Math.round(parsed.start);
                if (typeof parsed.end === "number") power.hwChargeEndThreshold = Math.round(parsed.end);
                if (typeof parsed.chargeThresholdWritable === "boolean") power.chargeThresholdWritable = parsed.chargeThresholdWritable;
                if (typeof parsed.udevRuleInstalled === "boolean") power.udevRuleInstalled = parsed.udevRuleInstalled;

                if (_actionKind === "top-up") {
                    const cfg = power._clonePowerConfig();
                    cfg.topUpOnceActive = true;
                    power._topUpSawPluggedIn = power.isPluggedIn;
                    power._commitPowerConfig(cfg, false);
                    power.powerManagerNotice = "Topping up to 100% — cap will auto-restore when full or unplugged.";
                } else if (_actionKind === "cancel-top-up") {
                    const cfg = power._clonePowerConfig();
                    cfg.topUpOnceActive = false;
                    power._topUpSawPluggedIn = false;
                    power._commitPowerConfig(cfg, false);
                    power.powerManagerNotice = "Charge cap restored (" + power.hwChargeStartThreshold + "%–" + power.hwChargeEndThreshold + "%).";
                }
                power._probeSysfsTelemetry();
            } else {
                const err = (parsed && parsed.error)
                    ? String(parsed.error)
                    : (String(pmThresholdStderr.text || "").trim() || "Failed to update battery charge thresholds.");
                power.powerManagerError = err;
            }
        }
    }

    Component.onDestruction: {
        startupGuardTimer.stop();
        startupPmTimer.stop();
        plugSettleTimer.stop();
        hypridleSyncDebounce.stop();
        wattageProbeProc.running = false;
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
        pmStatusProc.running = false;
        pmHypridleProc.running = false;
        pmProfileProc.running = false;
        pmThresholdProc.running = false;
    }
}
