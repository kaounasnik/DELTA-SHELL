pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import "../core"

Singleton {
    id: bt

    readonly property BluetoothAdapter adapter: Bluetooth.defaultAdapter || null

    readonly property bool hasAdapter: adapter !== null
    readonly property bool enabled: adapter !== null && adapter.enabled === true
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

    // Apple-like connect event tracking (ignores initial 2000ms startup burst)
    property var lastConnectedDevice: null
    property bool _startupGuardActive: true
    property var _prevConnectedAddrs: ({})

    Timer {
        id: startupGuardTimer
        interval: 2000
        repeat: false
        running: true
        onTriggered: {
            bt._startupGuardActive = false;
            bt._syncConnectedSnapshot(false);
        }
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
            const _icon = dev.icon;
            const _trusted = dev.trusted;
            const _addr = dev.address;
            if (dev.connected === true) {
                list.push(dev);
            }
        }
        list.sort((a, b) => deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" }));
        return list;
    }

    readonly property int connectedCount: connectedDevices.length

    // Connected + paired/bonded devices (connected first, then alphabetical)
    readonly property var knownDevices: {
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
            const _batAvail = dev.batteryAvailable;
            const _bat = dev.battery;
            const _name = dev.name;
            const _icon = dev.icon;
            const _trusted = dev.trusted;
            if (!isConn && !isPaired) {
                continue;
            }
            list.push(dev);
        }
        list.sort((a, b) => {
            const aConn = a.connected === true ? 1 : 0;
            const bConn = b.connected === true ? 1 : 0;
            if (aConn !== bConn) return bConn - aConn;
            return deviceLabel(a).localeCompare(deviceLabel(b), undefined, { sensitivity: "base" });
        });
        return list;
    }

    readonly property string _bluemanBootstrapScript: [
        "command -v blueman-applet >/dev/null 2>&1 || exit 0",
        "if command -v gsettings >/dev/null 2>&1; then",
        "    desired=\"['!StatusIcon', '!ConnectionNotifier']\"",
        "    current=\"$(gsettings get org.blueman.general plugin-list 2>/dev/null || true)\"",
        "    if [ \"$current\" != \"$desired\" ]; then",
        "        gsettings set org.blueman.general plugin-list \"$desired\" >/dev/null 2>&1 || true",
        "    fi",
        "fi",
        "pkill -x blueman-tray 2>/dev/null || true",
        "if ! pgrep -x blueman-applet >/dev/null 2>&1; then",
        "    setsid -f blueman-applet </dev/null >/dev/null 2>&1",
        "fi"
    ].join("\n")

    Timer {
        id: bluemanIdleTimer
        interval: 1800
        repeat: false
        onTriggered: {
            if (!bluemanBootstrapProc.running) {
                bluemanBootstrapProc.running = true;
            }
        }
    }

    Process {
        id: bluemanBootstrapProc
        command: ["sh", "-c", bt._bluemanBootstrapScript]
    }

    onConnectedDevicesChanged: _syncConnectedSnapshot(true)

    Component.onCompleted: {
        _syncConnectedSnapshot(false);
        bluemanIdleTimer.restart();
    }

    function _deviceKey(device) {
        if (!device) {
            return "";
        }
        const addr = (typeof device.address === "string") ? device.address.trim().toUpperCase() : "";
        if (addr.length > 0) {
            return addr;
        }
        const path = (typeof device.dbusPath === "string") ? device.dbusPath.trim() : "";
        if (path.length > 0) {
            return path;
        }
        return deviceLabel(device);
    }

    function _syncConnectedSnapshot(allowTrigger) {
        const list = connectedDevices || [];
        const nextMap = ({});
        let newlyConnected = null;

        for (let i = 0; i < list.length; ++i) {
            const dev = list[i];
            const key = _deviceKey(dev);
            if (key.length === 0) {
                continue;
            }
            nextMap[key] = true;
            if (_prevConnectedAddrs[key] !== true) {
                newlyConnected = dev;
            }
        }

        _prevConnectedAddrs = nextMap;

        if (allowTrigger && !_startupGuardActive && newlyConnected !== null) {
            lastConnectedDevice = newlyConnected;
            ShellState.triggerHotIsland("btdevices", 3500);
        }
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

    function classifyDevice(device) {
        if (!device) {
            return "generic";
        }

        const icon = (typeof device.icon === "string") ? device.icon.trim().toLowerCase() : "";
        const name = (
            ((typeof device.name === "string") ? device.name : "")
            + " "
            + ((typeof device.deviceName === "string") ? device.deviceName : "")
        ).toLowerCase();

        function hasAny(haystack, keywords) {
            for (let i = 0; i < keywords.length; ++i) {
                if (haystack.indexOf(keywords[i]) !== -1) {
                    return true;
                }
            }
            return false;
        }

        // Earbuds name match first (BlueZ reports earbuds as generic audio-headset/audio-headphones)
        if (hasAny(name, ["airpods", "buds", "pods", "earbud", "tws"])) {
            return "earbuds";
        }

        // 1. BlueZ icon classification
        if (icon.length > 0) {
            if (icon === "audio-headphones" || icon === "audio-headset" || icon.indexOf("headphone") !== -1 || icon.indexOf("headset") !== -1) {
                return "headphones";
            }
            if (icon === "audio-speakers" || icon === "audio-card" || icon.indexOf("speaker") !== -1) {
                if (hasAny(name, ["headphone", "headset", "intercom"])) {
                    return "headphones";
                }
                return "speaker";
            }
            if (icon === "input-mouse" || icon.indexOf("mouse") !== -1) {
                return "mouse";
            }
            if (icon === "input-keyboard" || icon.indexOf("keyboard") !== -1) {
                return "keyboard";
            }
            if (icon === "input-gaming" || icon.indexOf("gaming") !== -1 || icon.indexOf("joystick") !== -1) {
                return "gamepad";
            }
            if (icon === "phone" || icon.indexOf("phone") !== -1) {
                return "phone";
            }
            if (icon === "computer" || icon.indexOf("computer") !== -1 || icon.indexOf("laptop") !== -1) {
                return "computer";
            }
        }

        // 2. Case-insensitive device.name keyword heuristics
        if (hasAny(name, ["headphone", "headset", "intercom"])) {
            return "headphones";
        }
        if (hasAny(name, ["speaker", "soundbar", "jbl", "bose", "marshall"])) {
            return "speaker";
        }
        if (hasAny(name, ["mouse", "trackpad"])) {
            return "mouse";
        }
        if (hasAny(name, ["keyboard", "keychron"])) {
            return "keyboard";
        }
        if (hasAny(name, ["gamepad", "controller", "dualsense", "xbox"])) {
            return "gamepad";
        }
        if (hasAny(name, ["phone", "pixel", "iphone", "xiaomi", "poco"])) {
            return "phone";
        }
        if (hasAny(name, ["laptop", "macbook", "thinkpad", "desktop", "computer"])) {
            return "computer";
        }

        return "generic";
    }

    function deviceTypeLabel(type) {
        switch (type) {
        case "earbuds": return "Earbuds";
        case "headphones": return "Headphones";
        case "speaker": return "Speaker";
        case "mouse": return "Mouse";
        case "keyboard": return "Keyboard";
        case "gamepad": return "Controller";
        case "phone": return "Phone";
        case "computer": return "Computer";
        default: return "Bluetooth Device";
        }
    }

    function isAudioDeviceType(type) {
        return type === "earbuds" || type === "headphones" || type === "speaker";
    }

    function deviceBatteryPercent(device) {
        if (!device || device.batteryAvailable !== true) {
            return -1;
        }
        const raw = Number(device.battery);
        if (isNaN(raw) || raw < 0) {
            return -1;
        }
        const pct = raw > 1.0 ? Math.round(raw) : Math.round(raw * 100);
        return Math.max(0, Math.min(100, pct));
    }

    function batteryPercent(device) {
        return deviceBatteryPercent(device);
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

    function openManager() {
        Quickshell.execDetached(["sh", "-c", "command -v blueman-manager >/dev/null 2>&1 && setsid -f blueman-manager </dev/null >/dev/null 2>&1"]);
    }

    function setTrusted(device, val) {
        if (!device) {
            return;
        }
        device.trusted = !!val;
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

    function forgetDevice(device) {
        if (!device || !enabled) {
            return;
        }
        device.forget();
    }

    Component.onDestruction: {
        startupGuardTimer.stop();
        bluemanIdleTimer.stop();
        if (bluemanBootstrapProc.running) {
            bluemanBootstrapProc.running = false;
        }
    }
}
