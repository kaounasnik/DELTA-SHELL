pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: loc

    // =========================================================================
    // PUBLIC REACTIVE LOCATION STATE
    // =========================================================================
    property real latitude: 0.0
    property real longitude: 0.0
    property string cityName: ""
    property bool manualOverride: false
    property bool ready: false
    property bool loading: false
    property string lastError: ""

    property real _updatedAtMs: 0
    property bool _hydrated: false
    property bool _needsRetry: false
    property var _activeXhr: null

    readonly property real cacheTtlMs: 6 * 3600 * 1000
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    // =========================================================================
    // PUBLIC API (USED BY WEATHER, ISS, AND PHASE 5 SETTINGS)
    // =========================================================================
    function refresh(force) {
        if (!_hydrated) {
            return;
        }
        if (manualOverride && !force) {
            return;
        }
        const now = Date.now();
        if (!force && ready && _updatedAtMs > 0 && (now - _updatedAtMs) < cacheTtlMs) {
            return;
        }
        _detectFromIp(false);
    }

    function setManualLocation(lat, lon, city) {
        const nLat = Number(lat);
        const nLon = Number(lon);
        if (!isFinite(nLat) || !isFinite(nLon) || nLat < -90 || nLat > 90 || nLon < -180 || nLon > 180) {
            return false;
        }
        _abortActiveRequest();
        latitude = nLat;
        longitude = nLon;
        cityName = String(city || "").trim();
        manualOverride = true;
        _updatedAtMs = Date.now();
        ready = true;
        loading = false;
        _needsRetry = false;
        lastError = "";
        _persist();
        return true;
    }

    function clearManualOverride() {
        manualOverride = false;
        _updatedAtMs = 0;
        _persist();
        _detectFromIp(false);
    }

    // =========================================================================
    // INTERNAL CACHE LOAD & SAVE (~/.local/state/reticle/location.json)
    // =========================================================================
    function _isValidCoords(lat, lon) {
        return typeof lat === "number"
            && typeof lon === "number"
            && isFinite(lat)
            && isFinite(lon)
            && lat >= -90 && lat <= 90
            && lon >= -180 && lon <= 180
            && !(Math.abs(lat) < 0.0001 && Math.abs(lon) < 0.0001);
    }

    function _loadFromJson(rawText) {
        const text = String(rawText || "").trim();
        let hasValidCache = false;
        let cacheFresh = false;

        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object") {
                    const pLat = Number(parsed.lat);
                    const pLon = Number(parsed.lon);
                    const pCity = (typeof parsed.city === "string") ? parsed.city.trim() : "";
                    const pManual = parsed.manualOverride === true;
                    const pUpdated = Number(parsed.updatedAtMs) || 0;

                    if (_isValidCoords(pLat, pLon)) {
                        latitude = pLat;
                        longitude = pLon;
                        cityName = pCity;
                        manualOverride = pManual;
                        _updatedAtMs = pUpdated;
                        ready = true;
                        hasValidCache = true;
                        cacheFresh = pManual || (pUpdated > 0 && (Date.now() - pUpdated) < cacheTtlMs);
                    } else {
                        manualOverride = false;
                    }
                }
            } catch (e) {
                console.warn("[Reticle:Location] Failed to parse location.json:", e);
            }
        }

        _hydrated = true;

        if (!manualOverride && (!hasValidCache || !cacheFresh)) {
            _detectFromIp(false);
        }
    }

    function _persist() {
        const payload = {
            lat: latitude,
            lon: longitude,
            city: cityName,
            manualOverride: manualOverride,
            updatedAtMs: _updatedAtMs
        };
        locFile.setText(JSON.stringify(payload, null, 2));
    }

    // =========================================================================
    // ZERO-KEY IP GEOLOCATION (PRIMARY: ipwho.is, FALLBACK: get.geojs.io)
    // =========================================================================
    function _abortActiveRequest() {
        if (_activeXhr) {
            try {
                _activeXhr.onreadystatechange = null;
                _activeXhr.abort();
            } catch (e) {}
            _activeXhr = null;
        }
    }

    function _detectFromIp(useFallback) {
        if (manualOverride) {
            return;
        }
        _abortActiveRequest();

        const url = useFallback
            ? "https://get.geojs.io/v1/ip/geo.json"
            : "https://ipwho.is/";

        loading = true;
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
            if (manualOverride) {
                loading = false;
                return;
            }

            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const data = JSON.parse(xhr.responseText || "{}");
                    const ok = useFallback ? true : (data.success !== false);
                    const pLat = Number(data.latitude);
                    const pLon = Number(data.longitude);
                    const pCity = String(data.city || data.region || data.country || "").trim();

                    if (ok && _isValidCoords(pLat, pLon)) {
                        latitude = pLat;
                        longitude = pLon;
                        cityName = pCity;
                        _updatedAtMs = Date.now();
                        ready = true;
                        loading = false;
                        _needsRetry = false;
                        lastError = "";
                        _persist();
                        return;
                    }
                } catch (e) {
                    console.warn("[Reticle:Location] Geolocation JSON parse error:", e);
                }
            }

            if (!useFallback) {
                _detectFromIp(true);
            } else {
                loading = false;
                _needsRetry = true;
                lastError = "Location lookup unavailable";
            }
        };

        try {
            xhr.send();
        } catch (e) {
            if (_activeXhr === xhr) {
                _activeXhr = null;
            }
            if (!useFallback) {
                _detectFromIp(true);
            } else {
                loading = false;
                _needsRetry = true;
                lastError = "Network offline";
            }
        }
    }

    // Event-driven retry strictly on network reconnect if startup lookup failed
    onIsOnlineChanged: {
        if (isOnline && _hydrated && !manualOverride && (_needsRetry || !ready)) {
            reconnectRetryTimer.restart();
        }
    }

    Timer {
        id: reconnectRetryTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (loc.isOnline && !loc.manualOverride && (loc._needsRetry || !loc.ready)) {
                loc._detectFromIp(false);
            }
        }
    }

    FileView {
        id: locFile
        path: Quickshell.statePath("location.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            loc._loadFromJson(locFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Location] location.json load error:", FileViewError.toString(error));
            }
            loc._hydrated = true;
            loc._detectFromIp(false);
        }
    }

    Component.onDestruction: {
        reconnectRetryTimer.stop();
        _abortActiveRequest();
    }
}
