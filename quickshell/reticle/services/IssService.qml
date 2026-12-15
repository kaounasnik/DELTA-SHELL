pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: iss

    // =========================================================================
    // PUBLIC REACTIVE ISS FLYOVER STATE (DEMAND-DRIVEN, ZERO-KEY ORBIT ENGINE)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("iss")
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    property bool hasPass: false
    property bool loading: false
    property string lastError: ""

    property real nextRiseMs: 0
    property real nextPeakMs: 0
    property real nextSetMs: 0
    property real maxElevationDeg: 0
    property int durationSec: 0
    property int orbitPeriodSec: 5570

    property real nowMs: Date.now()

    readonly property bool isOverhead: hasPass && nowMs >= nextRiseMs && nowMs <= nextSetMs

    readonly property int secondsUntil: {
        if (!hasPass) return 0;
        if (isOverhead) {
            return Math.max(0, Math.round((nextSetMs - nowMs) / 1000));
        }
        return Math.max(0, Math.round((nextRiseMs - nowMs) / 1000));
    }

    readonly property int minutesUntil: {
        if (!hasPass || isOverhead) return 0;
        return Math.max(0, Math.ceil((nextRiseMs - nowMs) / 60000));
    }

    readonly property string countdownText: {
        if (!hasPass) {
            return "--:--";
        }
        const total = secondsUntil;
        const hrs = Math.floor(total / 3600);
        const mins = Math.floor((total % 3600) / 60);
        const secs = total % 60;
        if (hrs > 0) {
            return _pad2(hrs) + ":" + _pad2(mins) + ":" + _pad2(secs);
        }
        return _pad2(mins) + ":" + _pad2(secs);
    }

    // Compact ETA for extended pill: "15m", "<1m", "1h 15m", or "NOW"
    readonly property string compactEtaText: {
        if (!hasPass) {
            return loading ? "..." : "--";
        }
        if (isOverhead) {
            return "NOW";
        }
        if (secondsUntil < 60) {
            return "<1m";
        }
        const mins = minutesUntil;
        if (mins < 60) {
            return mins + "m";
        }
        const h = Math.floor(mins / 60);
        const m = mins % 60;
        return m > 0 ? (h + "h " + m + "m") : (h + "h");
    }

    // Natural lowercase ETA for expanded card header: "in 15 min", "in <1 min", "in 1h 15m", or "overhead now"
    readonly property string expandedEtaText: {
        if (!hasPass) {
            return loading ? "tracking..." : "--";
        }
        if (isOverhead) {
            return "overhead now";
        }
        if (secondsUntil < 60) {
            return "in <1 min";
        }
        const mins = minutesUntil;
        if (mins < 60) {
            return "in " + mins + " min";
        }
        const h = Math.floor(mins / 60);
        const m = mins % 60;
        return m > 0 ? ("in " + h + "h " + m + "m") : ("in " + h + "h");
    }

    readonly property string headerEtaText: expandedEtaText

    readonly property string riseTimeLabel: hasPass ? _formatLocalTime(nextRiseMs) : "--:--"
    readonly property string setTimeLabel: hasPass ? _formatLocalTime(nextSetMs) : "--:--"

    // 0.0..1.0 position along expanded orbital arc:
    //   0.00..0.32 approach toward overhead window
    //   0.32..0.68 gliding across luminous turquoise overhead crest
    //   0.68..1.00 departing after set
    readonly property real issCurveT: {
        if (!hasPass) {
            return 0.16;
        }
        if (isOverhead) {
            const span = Math.max(1000, nextSetMs - nextRiseMs);
            const frac = Math.max(0.0, Math.min(1.0, (nowMs - nextRiseMs) / span));
            return 0.32 + 0.36 * frac;
        }
        if (nowMs < nextRiseMs) {
            const remaining = nextRiseMs - nowMs;
            const approachSpanMs = Math.max(1800000, orbitPeriodSec * 1000);
            if (remaining >= approachSpanMs) {
                const tail = Math.max(0.0, 1.0 - (remaining - approachSpanMs) / (6 * 3600000));
                return 0.08 + 0.08 * tail;
            }
            const frac = Math.max(0.0, Math.min(1.0, 1.0 - remaining / approachSpanMs));
            return 0.16 + 0.16 * frac;
        }
        const depart = Math.max(0.0, Math.min(1.0, (nowMs - nextSetMs) / 600000));
        return 0.68 + 0.24 * depart;
    }

    // Internal cache & process coordination
    readonly property real tleTtlMs: 6 * 3600 * 1000
    readonly property string tleCachePath: Quickshell.statePath("iss_tle.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/iss_passes.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _tleHydrated: false
    property bool _tleValid: false
    property real _tleFetchedAtMs: 0
    property real _computedLat: 999
    property real _computedLon: 999
    property bool _recomputePending: false
    property var _activeXhr: null

    // =========================================================================
    // HELPERS
    // =========================================================================
    function _pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function _formatLocalTime(ms) {
        const d = new Date(ms);
        if (isNaN(d.getTime())) {
            return "--:--";
        }
        return _pad2(d.getHours()) + ":" + _pad2(d.getMinutes());
    }

    function _abortXhr() {
        if (_activeXhr) {
            try {
                _activeXhr.onreadystatechange = null;
                _activeXhr.abort();
            } catch (e) {}
            _activeXhr = null;
        }
    }

    // =========================================================================
    // TLE CACHE & FETCH (6-HOUR TTL, CELESTRAK PRIMARY, WHERETHEISS FALLBACK)
    // =========================================================================
    function _inspectCachedTle(rawText) {
        const text = String(rawText || "").trim();
        _tleValid = false;
        _tleFetchedAtMs = 0;

        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object") {
                    if (parsed.data !== undefined && parsed.fetchedAtMs !== undefined) {
                        _tleFetchedAtMs = Number(parsed.fetchedAtMs) || 0;
                        _tleValid = parsed.data !== null;
                    } else if (Array.isArray(parsed) && parsed.length > 0 && parsed[0].MEAN_MOTION !== undefined) {
                        _tleValid = true;
                        _tleFetchedAtMs = Date.now();
                    } else if (parsed.line1 && parsed.line2) {
                        _tleValid = true;
                        _tleFetchedAtMs = Date.now();
                    }
                }
            } catch (e) {
                console.warn("[Reticle:ISS] Failed to parse iss_tle.json:", e);
            }
        }

        _tleHydrated = true;
        if (islandActive) {
            _ensureUpToDate(false);
        }
    }

    function _tleIsFresh() {
        return _tleValid && _tleFetchedAtMs > 0 && (Date.now() - _tleFetchedAtMs) < tleTtlMs;
    }

    function _fetchTle(useFallback) {
        _abortXhr();
        loading = true;

        const url = useFallback
            ? "https://api.wheretheiss.at/v1/satellites/25544/tles"
            : "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=json";

        const xhr = new XMLHttpRequest();
        _activeXhr = xhr;
        xhr.open("GET", url, true);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) {
                return;
            }
            if (_activeXhr === xhr) {
                _activeXhr = null;
            }

            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const parsed = JSON.parse(xhr.responseText || "null");
                    const ok = (Array.isArray(parsed) && parsed.length > 0 && parsed[0].MEAN_MOTION !== undefined)
                        || (parsed && typeof parsed === "object" && ((parsed.line1 && parsed.line2) || parsed.MEAN_MOTION !== undefined));

                    if (ok) {
                        const now = Date.now();
                        const wrapped = {
                            fetchedAtMs: now,
                            data: parsed
                        };
                        _tleValid = true;
                        _tleFetchedAtMs = now;
                        lastError = "";
                        tleFile.setText(JSON.stringify(wrapped, null, 2));
                        if (islandActive && LocationService.ready) {
                            // Give atomic write a tick to settle before spawning python script
                            Qt.callLater(() => iss._runPassScript());
                        } else {
                            loading = false;
                        }
                        return;
                    }
                } catch (e) {
                    console.warn("[Reticle:ISS] TLE JSON parse error:", e);
                }
            }

            if (!useFallback) {
                _fetchTle(true);
            } else {
                // If we still have an older cached TLE, run pass propagation with it gracefully
                if (_tleValid && LocationService.ready && islandActive) {
                    _runPassScript();
                } else {
                    loading = false;
                    lastError = "Orbital data unavailable";
                }
            }
        };

        try {
            xhr.send();
        } catch (e) {
            if (_activeXhr === xhr) {
                _activeXhr = null;
            }
            if (!useFallback) {
                _fetchTle(true);
            } else if (_tleValid && LocationService.ready && islandActive) {
                _runPassScript();
            } else {
                loading = false;
                lastError = "Network offline";
            }
        }
    }

    function _runPassScript() {
        if (!islandActive || !LocationService.ready) {
            return;
        }
        if (passProc.running) {
            _recomputePending = true;
            return;
        }
        const lat = LocationService.latitude;
        const lon = LocationService.longitude;
        loading = true;
        _recomputePending = false;
        _computedLat = lat;
        _computedLon = lon;
        passProc.command = [
            "python3",
            scriptPath,
            lat.toFixed(5),
            lon.toFixed(5),
            tleCachePath
        ];
        passProc.running = true;
    }

    function _ensureUpToDate(forceRecompute) {
        if (!islandActive || !_tleHydrated) {
            return;
        }
        if (!LocationService.ready) {
            LocationService.refresh(false);
            return;
        }

        if (!_tleIsFresh()) {
            _fetchTle(false);
            return;
        }

        const lat = LocationService.latitude;
        const lon = LocationService.longitude;
        const locMoved = Math.abs(lat - _computedLat) > 0.02 || Math.abs(lon - _computedLon) > 0.02;
        const passExpired = !hasPass || Date.now() > nextSetMs;

        if (forceRecompute || locMoved || passExpired) {
            _runPassScript();
        }
    }

    function refreshNow() {
        _ensureUpToDate(true);
    }

    // =========================================================================
    // REACTIVE LIFECYCLE & TICK TIMER (STRICTLY ACTIVE WHILE MOUNTED/OPEN)
    // =========================================================================
    onIslandActiveChanged: {
        if (islandActive) {
            nowMs = Date.now();
            _ensureUpToDate(false);
        } else {
            _abortXhr();
            passProc.running = false;
        }
    }

    onIsOnlineChanged: {
        if (isOnline && islandActive && (!hasPass || lastError.length > 0 || !_tleIsFresh())) {
            reconnectTimer.restart();
        }
    }

    Connections {
        target: LocationService
        function onReadyChanged() {
            if (LocationService.ready && iss.islandActive) {
                iss._ensureUpToDate(false);
            }
        }
        function onLatitudeChanged() {
            if (LocationService.ready && iss.islandActive) {
                iss._ensureUpToDate(false);
            }
        }
        function onLongitudeChanged() {
            if (LocationService.ready && iss.islandActive) {
                iss._ensureUpToDate(false);
            }
        }
    }

    Timer {
        id: tickTimer
        interval: 1000
        repeat: true
        running: iss.islandActive
        onTriggered: {
            const t = Date.now();
            iss.nowMs = t;
            // Once an overhead pass finishes, compute the next pass automatically
            if (iss.hasPass && t > iss.nextSetMs + 3000 && !iss.loading && !passProc.running) {
                iss._ensureUpToDate(true);
            }
        }
    }

    Timer {
        id: reconnectTimer
        interval: 2000
        repeat: false
        onTriggered: {
            if (iss.islandActive && iss.isOnline) {
                iss._ensureUpToDate(true);
            }
        }
    }

    FileView {
        id: tleFile
        path: iss.tleCachePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            iss._inspectCachedTle(tleFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:ISS] iss_tle.json load error:", FileViewError.toString(error));
            }
            iss._tleHydrated = true;
            iss._tleValid = false;
            if (iss.islandActive) {
                iss._ensureUpToDate(false);
            }
        }
    }

    Process {
        id: passProc

        stdout: StdioCollector {
            id: passStdout
            onStreamFinished: {
                const raw = String(passStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const res = JSON.parse(raw);
                    const rMs = Number(res.nextRiseMs);
                    const pMs = Number(res.nextPeakMs);
                    const sMs = Number(res.nextSetMs);
                    const maxEl = Number(res.maxElevationDeg);
                    const dur = Math.round(Number(res.durationSec) || 0);
                    const period = Math.round(Number(res.orbitPeriodSec) || 5570);

                    if (isFinite(rMs) && isFinite(sMs) && sMs > rMs) {
                        iss.nextRiseMs = rMs;
                        iss.nextPeakMs = isFinite(pMs) ? pMs : Math.round((rMs + sMs) * 0.5);
                        iss.nextSetMs = sMs;
                        iss.maxElevationDeg = isFinite(maxEl) ? maxEl : 0;
                        iss.durationSec = dur;
                        iss.orbitPeriodSec = period > 0 ? period : 5570;
                        iss.nowMs = Date.now();
                        iss.hasPass = true;
                        iss.lastError = "";
                    }
                } catch (e) {
                    console.warn("[Reticle:ISS] Failed to parse iss_passes.py output:", e);
                    iss.lastError = "Pass calculation error";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            iss.loading = false;
            if (exitCode !== 0 && !iss.hasPass) {
                iss.lastError = "Pass prediction failed";
            }
            if (iss._recomputePending && iss.islandActive) {
                iss._recomputePending = false;
                iss._runPassScript();
            }
        }
    }

    Component.onDestruction: {
        tickTimer.stop();
        reconnectTimer.stop();
        _abortXhr();
        passProc.running = false;
    }
}
