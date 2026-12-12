pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth

Singleton {
    id: bt

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter || null

    readonly property bool hasAdapter: adapter !== null
    readonly property bool enabled: adapter !== null && adapter.enabled === true
    readonly property bool discovering: adapter !== null && adapter.discovering === true
    readonly property bool discoverable: adapter !== null && adapter.discoverable === true
    readonly property string adapterName: {
        if (!adapter) {
            return "No Adapter";
        }
        if (adapter.name && adapter.name.length > 0) {
            return adapter.name;
        }
        if (adapter.adapterId && adapter.adapterId.length > 0) {
            return adapter.adapterId;
        }
        return "Bluetooth";
    }

    readonly property var rawDevices: {
        if (adapter && adapter.devices && adapter.devices.values) {
            return adapter.devices.values;
        }
        if (Bluetooth.devices && Bluetooth.devices.values) {
            return Bluetooth.devices.values;
        }
        return [];
    }

    readonly property var connectedDevices: {
        if (!enabled) {
            return [];
        }
        const list = [];
        for (let i = 0; i < rawDevices.length; ++i) {
            const dev = rawDevices[i];
            if (!dev) {
                continue;
            }
            const _batAvail = dev.batteryAvailable;
            const _bat = dev.battery;
            const _name = dev.name;
            if (dev.connected === true) {
                list.push(dev);
            }
        }
        list.sort((a, b) => deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" }));
        return list;
    }

    readonly property int connectedCount: connectedDevices.length

    // Sorted devices: connected first -> paired/bonded -> named discovered alphabetically
    readonly property var availableDevices: {
        if (!enabled) {
            return [];
        }
        const list = [];
        for (let i = 0; i < rawDevices.length; ++i) {
            const dev = rawDevices[i];
            if (!dev) {
                continue;
            }
            const isConn = dev.connected === true;
            const isPaired = dev.paired === true || dev.bonded === true;
            const _pairing = dev.pairing;
            const _batAvail = dev.batteryAvailable;
            const _bat = dev.battery;

            const label = deviceLabel(dev);
            // Filter unnamed/MAC-only BLE noise unless connected or paired
            if (!isConn && !isPaired && (label.length === 0 || isMacLike(label))) {
                continue;
            }
            list.push(dev);
        }

        list.sort((a, b) => {
            const aConn = a.connected === true ? 1 : 0;
            const bConn = b.connected === true ? 1 : 0;
            if (aConn !== bConn) return bConn - aConn;

            const aPaired = (a.paired === true || a.bonded === true) ? 1 : 0;
            const bPaired = (b.paired === true || b.bonded === true) ? 1 : 0;
            if (aPaired !== bPaired) return bPaired - aPaired;

            return deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" });
        });

        return list;
    }

    function isMacLike(str) {
        return /^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(String(str || "").trim());
    }

    function deviceLabel(device) {
        if (!device) {
            return "Unknown Device";
        }
        const alias = (typeof device.name === "string") ? device.name.trim() : "";
        if (alias.length > 0) {
            return alias;
        }
        const raw = (typeof device.deviceName === "string") ? device.deviceName.trim() : "";
        if (raw.length > 0) {
            return raw;
        }
        return (typeof device.address === "string") ? device.address.trim() : "";
    }

    function batteryPercent(device) {
        if (!device || device.batteryAvailable !== true) {
            return -1;
        }
        const raw = Number(device.battery);
        if (isNaN(raw)) {
            return -1;
        }
        const pct = raw > 1.0 ? Math.round(raw) : Math.round(raw * 100);
        return Math.max(0, Math.min(100, pct));
    }

    function setEnabled(val) {
        if (!adapter) {
            return;
        }
        if (!val && adapter.discovering) {
            adapter.discovering = false;
        }
        adapter.enabled = !!val;
    }

    function setDiscoverable(val) {
        if (!adapter || !adapter.enabled) {
            return;
        }
        adapter.discoverable = !!val;
    }

    function setDiscovering(val) {
        if (!adapter) {
            return;
        }
        if (val && !adapter.enabled) {
            return;
        }
        adapter.discovering = !!val;
    }

    function toggleConnect(device) {
        if (!device || !enabled) {
            return;
        }
        if (device.connected) {
            device.disconnect();
        } else {
            device.connect();
        }
    }

    function pairDevice(device) {
        if (!device || !enabled) {
            return;
        }
        device.pair();
    }

    function forgetDevice(device) {
        if (!device || !enabled) {
            return;
        }
        device.forget();
    }

    Component.onDestruction: {
        if (adapter && adapter.discovering) {
            adapter.discovering = false;
        }
    }
}
