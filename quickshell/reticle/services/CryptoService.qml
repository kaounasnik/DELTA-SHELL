pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: cryptoSvc

    // =========================================================================
    // DEMAND-DRIVEN CRYPTO ANALYTICS STATE (PERSISTED IN crypto.json)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("crypto")
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    readonly property var validTimeframes: ["1D", "1W", "1M", "3M", "1Y"]
    readonly property var defaultWatchlist: ["BTC", "ETH", "SOL"]

    property var watchlist: ["BTC", "ETH", "SOL"]
    property string selectedSymbol: "BTC"
    property string timeframe: "1D"
    property string currency: "USD"

    property var assets: []
    property bool loading: false
    property string errorMessage: ""
    property real updatedAtMs: 0
    property real nowMs: Date.now()

    readonly property bool hasData: assets && assets.length > 0
    readonly property string currencySymbol: currency === "EUR" ? "€" : "$"

    readonly property var selectedAsset: {
        if (!assets || assets.length === 0) {
            return null;
        }
        for (let i = 0; i < assets.length; ++i) {
            if (assets[i] && assets[i].symbol === selectedSymbol) {
                return assets[i];
            }
        }
        return assets[0];
    }

    readonly property bool selectedPositive: {
        if (!selectedAsset) return true;
        return Number(selectedAsset.changePct) >= 0;
    }

    readonly property bool selected24hPositive: {
        if (!selectedAsset) return true;
        const pct = selectedAsset.change24hPct !== undefined
            ? Number(selectedAsset.change24hPct)
            : Number(selectedAsset.changePct);
        return pct >= 0;
    }

    readonly property string minimalBadgeText: {
        const sym = selectedAsset ? selectedAsset.symbol : (selectedSymbol || "BTC");
        if (!selectedAsset) {
            return sym;
        }
        const pct = selectedAsset.change24hPct !== undefined
            ? Number(selectedAsset.change24hPct)
            : Number(selectedAsset.changePct);
        if (!isFinite(pct)) {
            return sym;
        }
        const sign = pct >= 0 ? "+" : "";
        return sym + " " + sign + pct.toFixed(1) + "%";
    }

    // Dynamic Minimal Pill width (exact measured width synced from CryptoIsland)
    property int _measuredMinimalWidth: 0
    readonly property int minimalWidth: {
        if (_measuredMinimalWidth >= Theme.islandMinimalSize) {
            return _measuredMinimalWidth;
        }
        return Math.max(
            Theme.islandMinimalSize,
            Math.ceil(8 + 16 + 5 + minimalBadgeText.length * 6.8 + 10)
        );
    }

    function setMeasuredMinimalWidth(px) {
        const v = Math.ceil(Number(px) || 0);
        if (v >= Theme.islandMinimalSize && v !== _measuredMinimalWidth) {
            _measuredMinimalWidth = v;
        }
    }

    readonly property string stateFilePath: Quickshell.statePath("crypto.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/market_data.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _hydrated: false
    property bool _pendingRefresh: false
    property int _requestSerial: 0
    property int _activeSerial: 0

    // =========================================================================
    // FORMATTING HELPERS
    // =========================================================================
    function _addCommas(intPart) {
        return String(intPart).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatPrice(val, curSym) {
        const sym = curSym !== undefined ? curSym : currencySymbol;
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return sym + "--";
        }
        let digits = 2;
        if (n >= 10000) digits = 0;
        else if (n >= 1000) digits = 2;
        else if (n >= 1) digits = 2;
        else if (n >= 0.01) digits = 4;
        else digits = 6;
        const fixed = n.toFixed(digits);
        const parts = fixed.split(".");
        return sym + _addCommas(parts[0]) + (parts.length > 1 ? ("." + parts[1]) : "");
    }

    function formatStatPrice(val, curSym) {
        const sym = curSym !== undefined ? curSym : currencySymbol;
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return "--";
        }
        let digits = 2;
        if (n >= 1000) digits = 0;
        else if (n >= 1) digits = 2;
        else if (n >= 0.01) digits = 4;
        else digits = 6;
        const fixed = n.toFixed(digits);
        const parts = fixed.split(".");
        return sym + _addCommas(parts[0]) + (parts.length > 1 ? ("." + parts[1]) : "");
    }

    function formatChangeAbs(val, curSym) {
        const sym = curSym !== undefined ? curSym : currencySymbol;
        const n = Number(val);
        if (!isFinite(n)) {
            return "--";
        }
        const sign = n >= 0 ? "+" : "-";
        const abs = Math.abs(n);
        let digits = 2;
        if (abs >= 1000) digits = 0;
        else if (abs >= 1) digits = 2;
        else if (abs >= 0.01) digits = 4;
        else digits = 5;
        const fixed = abs.toFixed(digits);
        const parts = fixed.split(".");
        return sign + sym + _addCommas(parts[0]) + (parts.length > 1 ? ("." + parts[1]) : "");
    }

    function formatChangePct(val, decimals) {
        const n = Number(val);
        if (!isFinite(n)) {
            return "0.00%";
        }
        const d = decimals !== undefined ? decimals : 2;
        const sign = n >= 0 ? "+" : "";
        return sign + n.toFixed(d) + "%";
    }

    function formatCompactVolume(val, curSym) {
        const sym = curSym !== undefined ? curSym : currencySymbol;
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return "--";
        }
        if (n >= 1e12) return sym + (n / 1e12).toFixed(2) + "T";
        if (n >= 1e9) return sym + (n / 1e9).toFixed(1) + "B";
        if (n >= 1e6) return sym + (n / 1e6).toFixed(1) + "M";
        if (n >= 1e3) return sym + (n / 1e3).toFixed(1) + "K";
        return sym + Math.round(n).toString();
    }

    function formatScrubTime(ms) {
        const t = Number(ms);
        if (!isFinite(t) || t <= 0) {
            return "";
        }
        const d = new Date(t);
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        const hh = (d.getHours() < 10 ? "0" : "") + d.getHours();
        const mm = (d.getMinutes() < 10 ? "0" : "") + d.getMinutes();
        if (timeframe === "1D") {
            return months[d.getMonth()] + " " + d.getDate() + " · " + hh + ":" + mm;
        }
        if (timeframe === "1W" || timeframe === "1M") {
            return months[d.getMonth()] + " " + d.getDate() + " · " + hh + ":" + mm;
        }
        return months[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear();
    }

    function formatUpdatedCue() {
        const _tick = nowMs;
        if (loading && !hasData) return "SYNCING";
        if (updatedAtMs <= 0) return "24H";
        const diffSec = Math.max(0, Math.round((_tick - updatedAtMs) / 1000));
        if (diffSec < 60) return "24H · LIVE";
        const mins = Math.floor(diffSec / 60);
        return "24H · " + mins + "m";
    }

    // =========================================================================
    // PUBLIC ACTIONS & PERSISTENCE
    // =========================================================================
    function _sanitizeSymbol(raw) {
        return String(raw || "").trim().toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 12);
    }

    function _persist() {
        if (!_hydrated) {
            return;
        }
        const payload = {
            watchlist: watchlist,
            selectedSymbol: selectedSymbol,
            timeframe: timeframe,
            currency: currency
        };
        storeFile.setText(JSON.stringify(payload, null, 2));
    }

    function selectSymbol(sym) {
        const clean = _sanitizeSymbol(sym);
        if (clean.length === 0 || watchlist.indexOf(clean) === -1) {
            return false;
        }
        if (selectedSymbol !== clean) {
            selectedSymbol = clean;
            _persist();
        }
        return true;
    }

    function setTimeframe(tf) {
        const clean = String(tf || "").trim().toUpperCase();
        if (validTimeframes.indexOf(clean) === -1 || clean === timeframe) {
            return false;
        }
        timeframe = clean;
        _persist();
        if (islandActive) {
            refresh();
        }
        return true;
    }

    function toggleCurrency() {
        currency = currency === "USD" ? "EUR" : "USD";
        _persist();
        if (islandActive) {
            refresh();
        }
    }

    function addSymbol(sym) {
        const clean = _sanitizeSymbol(sym);
        if (clean.length === 0) {
            return false;
        }
        if (watchlist.indexOf(clean) === -1) {
            const next = watchlist.slice();
            next.push(clean);
            watchlist = next;
        }
        selectedSymbol = clean;
        errorMessage = "";
        _persist();
        if (islandActive) {
            refresh();
        }
        return true;
    }

    function removeSymbol(sym) {
        const clean = _sanitizeSymbol(sym);
        if (watchlist.length <= 1) {
            return false;
        }
        const idx = watchlist.indexOf(clean);
        if (idx === -1) {
            return false;
        }
        const next = watchlist.slice();
        next.splice(idx, 1);
        watchlist = next;

        const nextAssets = [];
        for (let i = 0; i < assets.length; ++i) {
            if (assets[i] && assets[i].symbol !== clean) {
                nextAssets.push(assets[i]);
            }
        }
        assets = nextAssets;

        if (selectedSymbol === clean) {
            selectedSymbol = next[Math.min(idx, next.length - 1)];
        }
        _persist();
        return true;
    }

    function refresh() {
        if (!watchlist || watchlist.length === 0) {
            return false;
        }
        if (!isOnline) {
            errorMessage = "Offline";
            return false;
        }
        _requestSerial += 1;
        if (fetchProc.running) {
            _pendingRefresh = true;
            fetchProc.running = false;
            return true;
        }
        _launchFetch();
        return true;
    }

    function _launchFetch() {
        if (!watchlist || watchlist.length === 0) {
            loading = false;
            return;
        }
        _pendingRefresh = false;
        _activeSerial = _requestSerial;
        loading = true;
        errorMessage = "";
        fetchProc.command = [
            "python3",
            scriptPath,
            "crypto",
            watchlist.join(","),
            timeframe,
            currency
        ];
        fetchProc.running = true;
    }

    // =========================================================================
    // DEMAND-DRIVEN LIFECYCLE, TIMERS, FILEVIEW & PROCESS
    // =========================================================================
    onIslandActiveChanged: {
        if (islandActive) {
            nowMs = Date.now();
            if (_hydrated && watchlist.length > 0 && isOnline) {
                refresh();
            }
        } else {
            pollTimer.stop();
            _pendingRefresh = false;
            fetchProc.running = false;
            loading = false;
        }
    }

    onIsOnlineChanged: {
        if (isOnline && islandActive && _hydrated && !hasData) {
            refresh();
        }
    }

    // Strictly 45s poll ONLY while Crypto island is mounted
    Timer {
        id: pollTimer
        interval: 45000
        repeat: true
        running: cryptoSvc.islandActive && cryptoSvc.watchlist.length > 0
        onTriggered: {
            cryptoSvc.nowMs = Date.now();
            if (cryptoSvc.isOnline) {
                cryptoSvc.refresh();
            }
        }
    }

    FileView {
        id: storeFile
        path: cryptoSvc.stateFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const rawText = String(storeFile.text() || "").trim();
            let list = cryptoSvc.defaultWatchlist.slice();
            let sel = "BTC";
            let tf = "1D";
            let cur = "USD";

            if (rawText.length > 0) {
                try {
                    const data = JSON.parse(rawText);
                    if (data && typeof data === "object") {
                        if (Array.isArray(data.watchlist) && data.watchlist.length > 0) {
                            const cleaned = [];
                            for (let i = 0; i < data.watchlist.length; ++i) {
                                const s = cryptoSvc._sanitizeSymbol(data.watchlist[i]);
                                if (s.length > 0 && cleaned.indexOf(s) === -1) {
                                    cleaned.push(s);
                                }
                            }
                            if (cleaned.length > 0) {
                                list = cleaned;
                            }
                        }
                        const sCand = cryptoSvc._sanitizeSymbol(data.selectedSymbol);
                        sel = list.indexOf(sCand) !== -1 ? sCand : list[0];
                        const tfCand = String(data.timeframe || "1D").trim().toUpperCase();
                        if (cryptoSvc.validTimeframes.indexOf(tfCand) !== -1) {
                            tf = tfCand;
                        }
                        const curCand = String(data.currency || "USD").trim().toUpperCase();
                        if (curCand === "USD" || curCand === "EUR") {
                            cur = curCand;
                        }
                    }
                } catch (e) {
                    console.warn("[Reticle:Crypto] Failed to parse crypto.json:", e);
                }
            }

            cryptoSvc.watchlist = list;
            cryptoSvc.selectedSymbol = sel;
            cryptoSvc.timeframe = tf;
            cryptoSvc.currency = cur;
            cryptoSvc._hydrated = true;

            if (cryptoSvc.islandActive && cryptoSvc.isOnline) {
                cryptoSvc.refresh();
            }
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Crypto] crypto.json load error:", FileViewError.toString(error));
            }
            cryptoSvc.watchlist = cryptoSvc.defaultWatchlist.slice();
            cryptoSvc.selectedSymbol = "BTC";
            cryptoSvc.timeframe = "1D";
            cryptoSvc.currency = "USD";
            cryptoSvc._hydrated = true;
            if (cryptoSvc.islandActive && cryptoSvc.isOnline) {
                cryptoSvc.refresh();
            }
        }
    }

    Process {
        id: fetchProc

        stdout: StdioCollector {
            id: fetchStdout
            onStreamFinished: {
                if (cryptoSvc._activeSerial !== cryptoSvc._requestSerial) {
                    return;
                }
                const raw = String(fetchStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const res = JSON.parse(raw);
                    if (res && res.status === "ok" && Array.isArray(res.assets) && res.assets.length > 0) {
                        cryptoSvc.assets = res.assets;
                        cryptoSvc.updatedAtMs = Number(res.updatedAtMs) || Date.now();
                        cryptoSvc.nowMs = Date.now();
                        cryptoSvc.errorMessage = "";
                    } else if (res && res.error) {
                        cryptoSvc.errorMessage = String(res.error);
                    }
                } catch (e) {
                    console.warn("[Reticle:Crypto] Failed to parse market_data.py output:", e);
                    cryptoSvc.errorMessage = "Data parse error";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (cryptoSvc._pendingRefresh && cryptoSvc.islandActive) {
                cryptoSvc._launchFetch();
            } else {
                cryptoSvc.loading = false;
            }
        }
    }

    Component.onDestruction: {
        pollTimer.stop();
        _pendingRefresh = false;
        fetchProc.running = false;
    }
}
