pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: stockSvc

    // =========================================================================
    // DEMAND-DRIVEN STOCK ANALYTICS STATE (PERSISTED IN stocks.json)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("stocks")
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    readonly property var validTimeframes: ["1D", "1W", "1M", "3M", "1Y"]
    readonly property var defaultWatchlist: ["NVDA", "AAPL", "MSFT", "SPY"]

    property var watchlist: ["NVDA", "AAPL", "MSFT", "SPY"]
    property string selectedSymbol: "NVDA"
    property string timeframe: "1D"

    property var assets: []
    property bool loading: false
    property string errorMessage: ""
    property real updatedAtMs: 0
    property real nowMs: Date.now()

    readonly property bool hasData: assets && assets.length > 0

    readonly property var selectedAsset: {
        if (!assets || assets.length === 0) {
            return null;
        }
        for (let i = 0; i < assets.length; ++i) {
            const a = assets[i];
            if (a && (a.symbol === selectedSymbol || a.requestedSymbol === selectedSymbol)) {
                return a;
            }
        }
        return assets[0];
    }

    readonly property bool selectedPositive: {
        if (!selectedAsset) return true;
        return Number(selectedAsset.changePct) >= 0;
    }

    readonly property bool selectedDayPositive: {
        if (!selectedAsset) return true;
        const pct = selectedAsset.dayChangePct !== undefined
            ? Number(selectedAsset.dayChangePct)
            : Number(selectedAsset.changePct);
        return pct >= 0;
    }

    // Active market session state for badge & adaptive poll cadence (60s open, 5m closed)
    readonly property string activeMarketState: {
        if (selectedAsset && selectedAsset.marketState) {
            return String(selectedAsset.marketState).toUpperCase();
        }
        return "CLOSED";
    }

    readonly property bool anyMarketOpen: {
        if (!assets || assets.length === 0) {
            return true;
        }
        for (let i = 0; i < assets.length; ++i) {
            const st = String(assets[i].marketState || "CLOSED").toUpperCase();
            if (st === "REGULAR" || st === "PRE" || st === "POST") {
                return true;
            }
        }
        return false;
    }

    readonly property string minimalBadgeText: {
        const sym = selectedAsset ? selectedAsset.symbol : (selectedSymbol || "NVDA");
        if (!selectedAsset) {
            return sym;
        }
        const pct = selectedAsset.dayChangePct !== undefined
            ? Number(selectedAsset.dayChangePct)
            : Number(selectedAsset.changePct);
        if (!isFinite(pct)) {
            return sym;
        }
        const sign = pct >= 0 ? "+" : "";
        return sym + " " + sign + pct.toFixed(1) + "%";
    }

    // Dynamic Minimal Pill width (exact measured width synced from StockIsland)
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

    readonly property string stateFilePath: Quickshell.statePath("stocks.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/market_data.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _hydrated: false
    property bool _pendingRefresh: false
    property int _requestSerial: 0
    property int _activeSerial: 0

    // =========================================================================
    // FORMATTING & MARKET STATE HELPERS
    // =========================================================================
    function currencySymbolFor(code) {
        const c = String(code || "USD").trim().toUpperCase();
        if (c === "EUR") return "€";
        if (c === "GBP" || c === "GBX") return "£";
        if (c === "JPY" || c === "CNY") return "¥";
        if (c === "CHF") return "CHF ";
        return "$";
    }

    function marketStateLabel(state) {
        const s = String(state || "CLOSED").toUpperCase();
        if (s === "REGULAR") return "OPEN";
        if (s === "PRE") return "PRE";
        if (s === "POST") return "AFTER";
        return "CLOSED";
    }

    function marketStateColor(state) {
        const s = String(state || "CLOSED").toUpperCase();
        if (s === "REGULAR") return Theme.positive; // #30D158
        if (s === "PRE" || s === "POST") return Theme.amber; // #FF9F0A
        return Theme.mutedGrey; // #8E8E93
    }

    function _addCommas(intPart) {
        return String(intPart).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatPrice(val, curCode) {
        const sym = currencySymbolFor(curCode);
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return sym + "--";
        }
        const digits = n >= 1000 ? 2 : (n >= 1 ? 2 : 4);
        const fixed = n.toFixed(digits);
        const parts = fixed.split(".");
        return sym + _addCommas(parts[0]) + (parts.length > 1 ? ("." + parts[1]) : "");
    }

    function formatStatPrice(val, curCode) {
        const sym = currencySymbolFor(curCode);
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return "--";
        }
        const digits = n >= 1000 ? 1 : 2;
        const fixed = n.toFixed(digits);
        const parts = fixed.split(".");
        return sym + _addCommas(parts[0]) + (parts.length > 1 ? ("." + parts[1]) : "");
    }

    function formatChangeAbs(val, curCode) {
        const sym = currencySymbolFor(curCode);
        const n = Number(val);
        if (!isFinite(n)) {
            return "--";
        }
        const sign = n >= 0 ? "+" : "-";
        const abs = Math.abs(n);
        const digits = abs >= 1000 ? 1 : 2;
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

    function formatCompactVolume(val) {
        const n = Number(val);
        if (!isFinite(n) || n <= 0) {
            return "--";
        }
        if (n >= 1e9) return (n / 1e9).toFixed(1) + "B";
        if (n >= 1e6) return (n / 1e6).toFixed(1) + "M";
        if (n >= 1e3) return (n / 1e3).toFixed(1) + "K";
        return Math.round(n).toString();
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
        if (timeframe === "1D" || timeframe === "1W") {
            return months[d.getMonth()] + " " + d.getDate() + " · " + hh + ":" + mm;
        }
        return months[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear();
    }

    // =========================================================================
    // PUBLIC ACTIONS & PERSISTENCE
    // =========================================================================
    function _sanitizeSymbol(raw) {
        // Supports US tickers (NVDA, BRK-B), ETFs (SPY), EU/Greek suffixes (VWCE.DE, OPAP.AT), indices (^GSPC)
        return String(raw || "").trim().toUpperCase().replace(/[^A-Z0-9.\-^=]/g, "").slice(0, 16);
    }

    function _persist() {
        if (!_hydrated) {
            return;
        }
        const payload = {
            watchlist: watchlist,
            selectedSymbol: selectedSymbol,
            timeframe: timeframe
        };
        storeFile.setText(JSON.stringify(payload, null, 2));
    }

    function selectSymbol(sym) {
        const clean = _sanitizeSymbol(sym);
        if (clean.length === 0) {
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
            const a = assets[i];
            if (a && a.symbol !== clean && a.requestedSymbol !== clean) {
                nextAssets.push(a);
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
            "stocks",
            watchlist.join(","),
            timeframe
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

    // Adaptive cadence: 60s when market is open (REGULAR/PRE/POST), 5m when CLOSED, OFF when unmounted
    Timer {
        id: pollTimer
        interval: stockSvc.anyMarketOpen ? 60000 : 300000
        repeat: true
        running: stockSvc.islandActive && stockSvc.watchlist.length > 0
        onTriggered: {
            stockSvc.nowMs = Date.now();
            if (stockSvc.isOnline) {
                stockSvc.refresh();
            }
        }
    }

    FileView {
        id: storeFile
        path: stockSvc.stateFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const rawText = String(storeFile.text() || "").trim();
            let list = stockSvc.defaultWatchlist.slice();
            let sel = "NVDA";
            let tf = "1D";

            if (rawText.length > 0) {
                try {
                    const data = JSON.parse(rawText);
                    if (data && typeof data === "object") {
                        if (Array.isArray(data.watchlist) && data.watchlist.length > 0) {
                            const cleaned = [];
                            for (let i = 0; i < data.watchlist.length; ++i) {
                                const s = stockSvc._sanitizeSymbol(data.watchlist[i]);
                                if (s.length > 0 && cleaned.indexOf(s) === -1) {
                                    cleaned.push(s);
                                }
                            }
                            if (cleaned.length > 0) {
                                list = cleaned;
                            }
                        }
                        const sCand = stockSvc._sanitizeSymbol(data.selectedSymbol);
                        sel = list.indexOf(sCand) !== -1 ? sCand : list[0];
                        const tfCand = String(data.timeframe || "1D").trim().toUpperCase();
                        if (stockSvc.validTimeframes.indexOf(tfCand) !== -1) {
                            tf = tfCand;
                        }
                    }
                } catch (e) {
                    console.warn("[Reticle:Stocks] Failed to parse stocks.json:", e);
                }
            }

            stockSvc.watchlist = list;
            stockSvc.selectedSymbol = sel;
            stockSvc.timeframe = tf;
            stockSvc._hydrated = true;

            if (stockSvc.islandActive && stockSvc.isOnline) {
                stockSvc.refresh();
            }
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Stocks] stocks.json load error:", FileViewError.toString(error));
            }
            stockSvc.watchlist = stockSvc.defaultWatchlist.slice();
            stockSvc.selectedSymbol = "NVDA";
            stockSvc.timeframe = "1D";
            stockSvc._hydrated = true;
            if (stockSvc.islandActive && stockSvc.isOnline) {
                stockSvc.refresh();
            }
        }
    }

    Process {
        id: fetchProc

        stdout: StdioCollector {
            id: fetchStdout
            onStreamFinished: {
                if (stockSvc._activeSerial !== stockSvc._requestSerial) {
                    return;
                }
                const raw = String(fetchStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const res = JSON.parse(raw);
                    if (res && res.status === "ok" && Array.isArray(res.assets) && res.assets.length > 0) {
                        stockSvc.assets = res.assets;
                        stockSvc.updatedAtMs = Number(res.updatedAtMs) || Date.now();
                        stockSvc.nowMs = Date.now();
                        stockSvc.errorMessage = "";
                    } else if (res && res.error) {
                        stockSvc.errorMessage = String(res.error);
                    }
                } catch (e) {
                    console.warn("[Reticle:Stocks] Failed to parse market_data.py output:", e);
                    stockSvc.errorMessage = "Data parse error";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (stockSvc._pendingRefresh && stockSvc.islandActive) {
                stockSvc._launchFetch();
            } else {
                stockSvc.loading = false;
            }
        }
    }

    Component.onDestruction: {
        pollTimer.stop();
        _pendingRefresh = false;
        fetchProc.running = false;
    }
}
