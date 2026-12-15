pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../core"

Singleton {
    id: net

    // =========================================================================
    // 1. NATIVE DEVICE DISCOVERY (WIFI + WIRED)
    // =========================================================================
    readonly property var allDevices: (Networking.devices && Networking.devices.values)
        ? Networking.devices.values
        : []

    readonly property var wifiDevice: {
        for (let i = 0; i < allDevices.length; ++i) {
            const dev = allDevices[i];
            if (dev && dev.type === DeviceType.Wifi) {
                return dev;
            }
        }
        return null;
    }

    // Prefer a wired device with an active physical link; fall back to first wired device
    readonly property var wiredDevice: {
        let fallback = null;
        for (let i = 0; i < allDevices.length; ++i) {
            const dev = allDevices[i];
            if (dev && dev.type === DeviceType.Wired) {
                if (dev.hasLink === true) {
                    return dev;
                }
                if (fallback === null) {
                    fallback = dev;
                }
            }
        }
        return fallback;
    }

    // =========================================================================
    // 2. WI-FI REACTIVE STATE (NATIVE QUICKSHELL.NETWORKING)
    // =========================================================================
    readonly property bool hasWifiDevice: wifiDevice !== null
    readonly property bool wifiEnabled: Networking.wifiEnabled === true
    readonly property bool wifiScanning: wifiDevice !== null && wifiDevice.scannerEnabled === true
    readonly property string wifiInterface: (wifiDevice && wifiDevice.name) ? wifiDevice.name : ""

    readonly property var rawWifiNetworks: (wifiDevice && wifiDevice.networks && wifiDevice.networks.values)
        ? wifiDevice.networks.values
        : []

    readonly property var activeWifiNetwork: {
        if (!wifiDevice || !wifiEnabled) {
            return null;
        }
        for (let i = 0; i < rawWifiNetworks.length; ++i) {
            const nw = rawWifiNetworks[i];
            if (nw && nw.connected === true) {
                return nw;
            }
        }
        return null;
    }

    readonly property bool wifiConnected: activeWifiNetwork !== null
    readonly property string wifiSsid: (activeWifiNetwork && activeWifiNetwork.name) ? activeWifiNetwork.name : ""

    readonly property real wifiSignal: {
        if (!wifiConnected || !activeWifiNetwork) {
            return 0.0;
        }
        return normalizeSignal(activeWifiNetwork.signalStrength);
    }

    readonly property int wifiSignalPercent: Math.round(wifiSignal * 100)

    readonly property int wifiSegments: {
        if (!wifiEnabled || !wifiConnected) {
            return 0;
        }
        if (wifiSignalPercent <= 25) return 1;
        if (wifiSignalPercent <= 50) return 2;
        if (wifiSignalPercent <= 75) return 3;
        return 4;
    }

    readonly property string wifiSecurity: {
        if (!wifiConnected || !activeWifiNetwork) {
            return "--";
        }
        return formatSecurity(activeWifiNetwork.security);
    }

    // Deduplicated Wi-Fi list: connected first -> known -> descending signal strength
    readonly property var availableWifiNetworks: {
        if (!wifiDevice || !wifiEnabled) {
            return [];
        }
        const bySsid = ({});
        for (let i = 0; i < rawWifiNetworks.length; ++i) {
            const nw = rawWifiNetworks[i];
            if (!nw) {
                continue;
            }
            const ssid = (typeof nw.name === "string") ? nw.name.trim() : "";
            if (ssid.length === 0) {
                continue;
            }
            // Touch reactive properties so QML updates sorting/badges immediately
            const conn = nw.connected === true;
            const known = nw.known === true;
            const sig = normalizeSignal(nw.signalStrength);
            const _changing = nw.stateChanging;

            const existing = bySsid[ssid];
            if (!existing) {
                bySsid[ssid] = nw;
            } else {
                const exConn = existing.connected === true;
                const exKnown = existing.known === true;
                const exSig = normalizeSignal(existing.signalStrength);
                if ((conn && !exConn)
                    || (conn === exConn && known && !exKnown)
                    || (conn === exConn && known === exKnown && sig > exSig)) {
                    bySsid[ssid] = nw;
                }
            }
        }

        const list = [];
        const keys = Object.keys(bySsid);
        for (let j = 0; j < keys.length; ++j) {
            list.push(bySsid[keys[j]]);
        }

        list.sort((a, b) => {
            const aConn = a.connected === true ? 1 : 0;
            const bConn = b.connected === true ? 1 : 0;
            if (aConn !== bConn) return bConn - aConn;

            const aKnown = a.known === true ? 1 : 0;
            const bKnown = b.known === true ? 1 : 0;
            if (aKnown !== bKnown) return bKnown - aKnown;

            const aSig = normalizeSignal(a.signalStrength);
            const bSig = normalizeSignal(b.signalStrength);
            if (Math.abs(aSig - bSig) > 0.01) return bSig - aSig;

            return String(a.name || "").localeCompare(String(b.name || ""), undefined, { sensitivity: "base" });
        });

        return list;
    }

    // Inline password prompt coordination for ConnectionFailReason.NoSecrets
    property var pendingConnectNetwork: null
    property string lastWifiError: ""
    property string lastWifiErrorSsid: ""
    signal passwordRequired(var network)

    // =========================================================================
    // 3. ETHERNET REACTIVE STATE + AUTO-APPEAR / AUTO-HIDE
    // =========================================================================
    readonly property bool hasWiredDevice: wiredDevice !== null
    readonly property bool ethernetHasLink: wiredDevice !== null && wiredDevice.hasLink === true
    readonly property bool ethernetConnected: wiredDevice !== null
        && wiredDevice.network !== null
        && wiredDevice.network !== undefined
        && wiredDevice.network.connected === true
    readonly property int ethernetLinkSpeed: wiredDevice ? (Number(wiredDevice.linkSpeed) || 0) : 0
    readonly property string ethernetInterface: (wiredDevice && wiredDevice.name) ? wiredDevice.name : ""
    readonly property string ethernetProfileName: (wiredDevice && wiredDevice.network && wiredDevice.network.name)
        ? wiredDevice.network.name
        : ""

    // =========================================================================
    // 4. ON-DEMAND IP & INTERFACE STATS (ZERO CONTINUOUS POLLING)
    // =========================================================================
    property string wifiIp: "--"
    property string wifiGateway: "--"
    property string wifiDns: "--"
    property string wifiMac: "--"

    property string ethIp: "--"
    property string ethGateway: "--"
    property string ethDns: "--"
    property string ethMac: "--"
    property string ethNmProfile: ""

    property bool ethActionBusy: false

    // =========================================================================
    // HELPERS
    // =========================================================================
    function normalizeSignal(raw) {
        const v = Number(raw);
        if (isNaN(v) || v <= 0) {
            return 0.0;
        }
        if (v > 1.0) {
            return Math.min(1.0, v / 100.0);
        }
        return Math.min(1.0, v);
    }

    function signalPercentFor(network) {
        if (!network) {
            return 0;
        }
        return Math.round(normalizeSignal(network.signalStrength) * 100);
    }

    function formatSecurity(secEnum) {
        if (secEnum === undefined || secEnum === null) {
            return "Open";
        }
        if (secEnum === WifiSecurityType.Open) {
            return "Open";
        }
        try {
            const raw = WifiSecurityType.toString(secEnum);
            if (!raw || raw.length === 0) {
                return "Secured";
            }
            return raw;
        } catch (e) {
            return "Secured";
        }
    }

    function isNetworkSecured(network) {
        if (!network || network.security === undefined || network.security === null) {
            return false;
        }
        if (network.security === WifiSecurityType.Open) {
            return false;
        }
        const label = formatSecurity(network.security).toLowerCase();
        return label.length > 0 && label !== "open" && label !== "none" && label !== "unknown";
    }

    // =========================================================================
    // WI-FI CONTROLS
    // =========================================================================
    function setWifiEnabled(enabled) {
        Networking.wifiEnabled = !!enabled;
        if (!enabled) {
            stopWifiScan();
            clearWifiStats();
            lastWifiError = "";
            lastWifiErrorSsid = "";
        }
    }

    function startWifiScan() {
        if (wifiDevice && wifiEnabled) {
            wifiDevice.scannerEnabled = true;
        }
    }

    function stopWifiScan() {
        if (wifiDevice && wifiDevice.scannerEnabled) {
            wifiDevice.scannerEnabled = false;
        }
    }

    function connectWifi(network) {
        if (!network) {
            return;
        }
        lastWifiError = "";
        lastWifiErrorSsid = "";
        pendingConnectNetwork = network;
        network.connect();
    }

    function connectWifiWithPassword(network, psk) {
        if (!network) {
            return;
        }
        lastWifiError = "";
        lastWifiErrorSsid = "";
        pendingConnectNetwork = network;
        network.connectWithPsk(String(psk || ""));
    }

    function disconnectWifi(network) {
        const target = network || activeWifiNetwork;
        if (target) {
            target.disconnect();
        }
    }

    function forgetWifi(network) {
        if (network) {
            network.forget();
        }
    }

    // Listen for ConnectionFailReason.NoSecrets on the active connection attempt
    Connections {
        target: net.pendingConnectNetwork

        function onConnectionFailed(reason) {
            const target = net.pendingConnectNetwork;
            if (!target) {
                return;
            }
            if (reason === ConnectionFailReason.NoSecrets) {
                net.lastWifiError = "";
                net.lastWifiErrorSsid = target.name || "";
                net.passwordRequired(target);
            } else {
                let reasonText = "Connection failed";
                try {
                    const str = ConnectionFailReason.toString(reason);
                    if (str && str.length > 0) {
                        reasonText = str;
                    }
                } catch (e) {}
                net.lastWifiError = reasonText;
                net.lastWifiErrorSsid = target.name || "";
            }
        }

        function onConnectedChanged() {
            const target = net.pendingConnectNetwork;
            if (target && target.connected) {
                net.lastWifiError = "";
                net.lastWifiErrorSsid = "";
                net.pendingConnectNetwork = null;
            }
        }
    }

    // =========================================================================
    // ETHERNET CONTROLS + AUTO-APPEAR LIFECYCLE
    // =========================================================================
    function syncEthernetDockState() {
        if (!ShellState.hydrated) {
            return;
        }
        if (ethernetHasLink) {
            if (!ShellState.isActive("ethernet")) {
                ShellState.activateIsland("ethernet");
            }
            refreshEthernetStats();
        } else {
            if (ShellState.isActive("ethernet")) {
                ShellState.closeIsland("ethernet");
            }
            clearEthernetStats();
        }
    }

    onEthernetHasLinkChanged: syncEthernetDockState()

    onEthernetConnectedChanged: {
        if (ethernetConnected) {
            refreshEthernetStats();
        } else {
            ethIp = "--";
            ethGateway = "--";
            ethDns = "--";
        }
    }

    onWifiConnectedChanged: {
        if (wifiConnected) {
            refreshWifiStats();
        } else {
            clearWifiStats();
        }
    }

    Connections {
        target: ShellState
        function onHydratedChanged() {
            if (ShellState.hydrated) {
                net.syncEthernetDockState();
            }
        }
    }

    Component.onCompleted: {
        if (ShellState.hydrated) {
            syncEthernetDockState();
        }
    }

    function connectEthernet() {
        if (wiredDevice && wiredDevice.network) {
            wiredDevice.network.connect();
            return;
        }
        if (ethernetInterface.length > 0 && !ethActionProc.running) {
            ethActionBusy = true;
            ethActionProc.command = ["nmcli", "device", "connect", ethernetInterface];
            ethActionProc.running = true;
        }
    }

    function disconnectEthernet() {
        if (wiredDevice && wiredDevice.network) {
            wiredDevice.network.disconnect();
            return;
        }
        if (ethernetInterface.length > 0 && !ethActionProc.running) {
            ethActionBusy = true;
            ethActionProc.command = ["nmcli", "device", "disconnect", ethernetInterface];
            ethActionProc.running = true;
        }
    }

    function renewEthernetDhcp() {
        if (ethernetInterface.length === 0 || ethActionProc.running) {
            return;
        }
        ethActionBusy = true;
        ethActionProc.command = [
            "sh", "-c",
            "nmcli device reapply \"$1\" >/dev/null 2>&1 || nmcli device connect \"$1\" >/dev/null 2>&1",
            "_",
            ethernetInterface
        ];
        ethActionProc.running = true;
    }

    function openNmConnectionEditor() {
        Quickshell.execDetached(["sh", "-c", "command -v nm-connection-editor >/dev/null 2>&1 && exec nm-connection-editor"]);
    }

    // =========================================================================
    // ON-DEMAND NMCLI DEVICE STATS PARSER
    // =========================================================================
    function clearWifiStats() {
        wifiIp = "--";
        wifiGateway = "--";
        wifiDns = "--";
        wifiMac = "--";
    }

    function clearEthernetStats() {
        ethIp = "--";
        ethGateway = "--";
        ethDns = "--";
        ethMac = "--";
        ethNmProfile = "";
    }

    function parseNmcliDeviceShow(rawText) {
        const res = { ip: "--", gw: "--", dns: "--", mac: "--", conn: "" };
        const lines = (rawText || "").split("\n");
        const dnsList = [];

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            // Split at the first unescaped colon (nmcli -t escapes colons as \:)
            let splitIdx = -1;
            for (let c = 0; c < line.length; ++c) {
                if (line.charAt(c) === ":" && (c === 0 || line.charAt(c - 1) !== "\\")) {
                    splitIdx = c;
                    break;
                }
            }
            if (splitIdx <= 0) {
                continue;
            }
            const key = line.slice(0, splitIdx).trim();
            const val = line.slice(splitIdx + 1).replace(/\\:/g, ":").trim();
            if (val.length === 0 || val === "--") {
                continue;
            }

            if (key.indexOf("IP4.ADDRESS") === 0 && res.ip === "--") {
                res.ip = val.replace(/\/\d+$/, "");
            } else if (key === "IP4.GATEWAY" && res.gw === "--") {
                res.gw = val;
            } else if (key.indexOf("IP4.DNS") === 0) {
                if (dnsList.indexOf(val) === -1) {
                    dnsList.push(val);
                }
            } else if (key === "GENERAL.HWADDR" && res.mac === "--") {
                res.mac = val;
            } else if (key === "GENERAL.CONNECTION" && res.conn.length === 0) {
                res.conn = val;
            }
        }

        if (dnsList.length > 0) {
            res.dns = dnsList.slice(0, 2).join(", ");
        }
        return res;
    }

    function refreshWifiStats() {
        if (!wifiConnected || wifiInterface.length === 0) {
            clearWifiStats();
            return;
        }
        if (wifiStatsProc.running) {
            return;
        }
        wifiStatsProc.command = [
            "nmcli", "-t", "-f",
            "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,GENERAL.HWADDR,GENERAL.CONNECTION",
            "device", "show", wifiInterface
        ];
        wifiStatsProc.running = true;
    }

    function refreshEthernetStats() {
        if (!ethernetHasLink || ethernetInterface.length === 0) {
            clearEthernetStats();
            return;
        }
        if (ethStatsProc.running) {
            return;
        }
        ethStatsProc.command = [
            "nmcli", "-t", "-f",
            "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,GENERAL.HWADDR,GENERAL.CONNECTION",
            "device", "show", ethernetInterface
        ];
        ethStatsProc.running = true;
    }

    Process {
        id: wifiStatsProc
        stdout: StdioCollector {
            id: wifiStatsOut
            onStreamFinished: {
                const parsed = net.parseNmcliDeviceShow(wifiStatsOut.text);
                net.wifiIp = parsed.ip;
                net.wifiGateway = parsed.gw;
                net.wifiDns = parsed.dns;
                net.wifiMac = parsed.mac;
            }
        }
    }

    Process {
        id: ethStatsProc
        stdout: StdioCollector {
            id: ethStatsOut
            onStreamFinished: {
                const parsed = net.parseNmcliDeviceShow(ethStatsOut.text);
                net.ethIp = parsed.ip;
                net.ethGateway = parsed.gw;
                net.ethDns = parsed.dns;
                net.ethMac = parsed.mac;
                net.ethNmProfile = parsed.conn;
            }
        }
    }

    Process {
        id: ethActionProc
        onExited: (exitCode, exitStatus) => {
            net.ethActionBusy = false;
            net.refreshEthernetStats();
        }
    }

    Component.onDestruction: {
        stopWifiScan();
        wifiStatsProc.running = false;
        ethStatsProc.running = false;
        ethActionProc.running = false;
    }
}
