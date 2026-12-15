pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: airplane

    readonly property bool enabled: ShellState.airplaneEnabled

    // Snapshot of user's radio state taken right before entering Airplane Mode
    property bool _prevWifiEnabled: true
    property bool _prevBtEnabled: true
    property bool _hasSnapshot: false
    property bool _transitioning: false
    property bool _pendingRestoreWifi: false
    property bool _pendingRestoreBt: false
    property bool _pendingDisableMode: false

    // Dynamically reflects which wireless radios are currently inactive
    readonly property var disabledServices: {
        const list = [];
        const hasWifi = NetworkService.hasWifiDevice;
        const hasBt = BluetoothService.hasAdapter;

        if (hasWifi && !NetworkService.wifiEnabled) {
            list.push("Wi-Fi");
        }
        if (hasBt && !BluetoothService.enabled) {
            list.push("Bluetooth");
        }
        if (list.length === 0 && enabled) {
            if (hasWifi) list.push("Wi-Fi");
            if (hasBt) list.push("Bluetooth");
            if (list.length === 0) {
                list.push("Wi-Fi", "Bluetooth");
            }
        }
        return list;
    }

    readonly property string disabledServicesText: {
        const items = disabledServices;
        if (items.length === 0) {
            return "";
        }
        if (items.length === 1) {
            return items[0];
        }
        if (items.length === 2) {
            return items[0] + " and " + items[1];
        }
        return items.slice(0, -1).join(", ") + ", and " + items[items.length - 1];
    }

    readonly property string statusSummary: {
        if (enabled) {
            const items = disabledServices;
            if (items.length === 1) {
                return items[0] + " is disabled.";
            }
            if (items.length > 1) {
                return disabledServicesText + " are disabled.";
            }
            return "All wireless radios are disabled.";
        }
        return "Wireless radios active. Click to disable Wi-Fi and Bluetooth.";
    }

    function setEnabled(nextState) {
        const target = !!nextState;
        if (target === enabled && !_transitioning) {
            return;
        }

        _transitioning = true;
        settleTimer.restart();

        if (target) {
            _prevWifiEnabled = NetworkService.wifiEnabled;
            _prevBtEnabled = BluetoothService.enabled;
            _hasSnapshot = true;

            ShellState.setAirplaneEnabled(true);

            // Native D-Bus disable (zero sudo / zero Polkit)
            NetworkService.setWifiEnabled(false);
            BluetoothService.setEnabled(false);

            // Non-fatal fallback via nmcli + rfkill
            _pendingDisableMode = true;
            _pendingRestoreWifi = false;
            _pendingRestoreBt = false;
            radioProc.running = false;
            radioProc.command = [
                "sh", "-c",
                "nmcli radio wifi off >/dev/null 2>&1 || true; rfkill block all >/dev/null 2>&1 || true"
            ];
            radioProc.running = true;
        } else {
            const restoreWifi = _hasSnapshot ? _prevWifiEnabled : true;
            const restoreBt = _hasSnapshot ? _prevBtEnabled : true;

            ShellState.setAirplaneEnabled(false);

            // Unblock rfkill first (non-fatal) before restoring previously active radios
            _pendingDisableMode = false;
            _pendingRestoreWifi = restoreWifi;
            _pendingRestoreBt = restoreBt;
            radioProc.running = false;
            radioProc.command = [
                "sh", "-c",
                restoreWifi
                    ? "rfkill unblock all >/dev/null 2>&1 || true; nmcli radio wifi on >/dev/null 2>&1 || true"
                    : "rfkill unblock all >/dev/null 2>&1 || true"
            ];
            radioProc.running = true;
        }
    }

    function toggle() {
        setEnabled(!enabled);
        return enabled;
    }

    function syncExternalRadioChanges() {
        if (_transitioning || !enabled || !ShellState.hydrated) {
            return;
        }
        const wifiActive = NetworkService.hasWifiDevice && NetworkService.wifiEnabled;
        const btActive = BluetoothService.hasAdapter && BluetoothService.enabled;

        // If the user manually re-enables all available radios, exit Airplane Mode cleanly
        const wifiRestoredOrAbsent = !NetworkService.hasWifiDevice || wifiActive;
        const btRestoredOrAbsent = !BluetoothService.hasAdapter || btActive;
        if ((wifiActive || btActive) && wifiRestoredOrAbsent && btRestoredOrAbsent) {
            ShellState.setAirplaneEnabled(false);
        }
    }

    Connections {
        target: NetworkService
        function onWifiEnabledChanged() {
            airplane.syncExternalRadioChanges();
        }
    }

    Connections {
        target: BluetoothService
        function onEnabledChanged() {
            airplane.syncExternalRadioChanges();
        }
    }

    Connections {
        target: ShellState
        function onHydratedChanged() {
            if (ShellState.hydrated) {
                airplane.syncExternalRadioChanges();
            }
        }
    }

    Timer {
        id: settleTimer
        interval: 1400
        repeat: false
        onTriggered: {
            airplane._transitioning = false;
            airplane.syncExternalRadioChanges();
        }
    }

    Process {
        id: radioProc
        onExited: (exitCode, exitStatus) => {
            if (!airplane._pendingDisableMode) {
                if (airplane._pendingRestoreWifi) {
                    NetworkService.setWifiEnabled(true);
                }
                if (airplane._pendingRestoreBt) {
                    BluetoothService.setEnabled(true);
                }
                airplane._pendingRestoreWifi = false;
                airplane._pendingRestoreBt = false;
            }
        }
    }

    Component.onDestruction: {
        settleTimer.stop();
        radioProc.running = false;
    }
}
