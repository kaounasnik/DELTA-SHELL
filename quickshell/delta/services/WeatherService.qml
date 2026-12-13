pragma Singleton

import QtQuick
import Quickshell
import "../core"

Singleton {
    id: weather

    // =========================================================================
    // PUBLIC REACTIVE WEATHER STATE (DEMAND-DRIVEN OPEN-METEO)
    // =========================================================================
    readonly property bool islandActive: ShellState.isActive("weather")
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    property bool hasData: false
    property bool loading: false
    property string lastError: ""
    property real lastFetchMs: 0

    property var current: ({
        temp: 0,
        feelsLike: 0,
        code: 0,
        isDay: true,
        conditionText: "Loading...",
        humidity: 0,
        windKmh: 0,
        highTemp: 0,
        lowTemp: 0,
        accentColor: "#5AC8FA"
    })

    // Next 12 hours starting from current local hour
    property var hourly: []

    // Exact current calendar week (Mon .. Sun, 7 entries, including passed days)
    property var weekly: []
    property real weekMinTemp: 0
    property real weekMaxTemp: 30

    property real _fetchedLat: 999
    property real _fetchedLon: 999
    property var _activeXhr: null

    readonly property int refreshIntervalMs: 20 * 60 * 1000
    readonly property var _dayShortNames: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    // =========================================================================
    // DYNAMIC iOS TEMPERATURE PALETTE
    // =========================================================================
    function _lerpHex(hexA, hexB, t) {
        const clamped = Math.max(0.0, Math.min(1.0, Number(t) || 0.0));
        const a = Qt.color(hexA);
        const b = Qt.color(hexB);
        return Qt.rgba(
            a.r + (b.r - a.r) * clamped,
            a.g + (b.g - a.g) * clamped,
            a.b + (b.b - a.b) * clamped,
            1.0
        ).toString();
    }

    function tempColor(tempC) {
        const t = Number(tempC);
        if (!isFinite(t)) {
            return "#5AC8FA";
        }
        // <= 4C: Icy Blue #64D2FF
        if (t <= 4.0) {
            return "#64D2FF";
        }
        // 5..13C: Cool Sky #5AC8FA
        if (t <= 13.0) {
            return _lerpHex("#64D2FF", "#5AC8FA", (t - 4.0) / 9.0);
        }
        // 14..21C: Crisp Mild #5CE1E6 -> #34C759 smooth blend
        if (t <= 16.5) {
            return _lerpHex("#5AC8FA", "#5CE1E6", (t - 13.0) / 3.5);
        }
        if (t <= 21.0) {
            return _lerpHex("#5CE1E6", "#34C759", (t - 16.5) / 4.5);
        }
        // 22..28C: Warm Sunlit Amber #FF9F0A (vibrant transition through golden yellow)
        if (t <= 22.5) {
            return _lerpHex("#34C759", "#FFD60A", (t - 21.0) / 1.5);
        }
        if (t <= 24.0) {
            return _lerpHex("#FFD60A", "#FF9F0A", (t - 22.5) / 1.5);
        }
        if (t < 29.0) {
            return _lerpHex("#FF9F0A", "#FF6B2B", (t - 24.0) / 5.0);
        }
        // >= 29C: Hot Coral Red #FF453A
        return "#FF453A";
    }

    function wmoConditionText(code) {
        const c = Math.round(Number(code) || 0);
        if (c === 0) return "Clear";
        if (c === 1) return "Mostly Clear";
        if (c === 2) return "Partly Cloudy";
        if (c === 3) return "Overcast";
        if (c === 45) return "Fog";
        if (c === 48) return "Rime Fog";
        if (c === 51) return "Light Drizzle";
        if (c === 53) return "Drizzle";
        if (c === 55) return "Heavy Drizzle";
        if (c === 56 || c === 57) return "Freezing Drizzle";
        if (c === 61) return "Light Rain";
        if (c === 63) return "Rain";
        if (c === 65) return "Heavy Rain";
        if (c === 66 || c === 67) return "Freezing Rain";
        if (c === 71) return "Light Snow";
        if (c === 73) return "Snow";
        if (c === 75) return "Heavy Snow";
        if (c === 77) return "Snow Grains";
        if (c === 80) return "Light Showers";
        if (c === 81) return "Showers";
        if (c === 82) return "Heavy Showers";
        if (c === 85 || c === 86) return "Snow Showers";
        if (c === 95) return "Thunderstorm";
        if (c === 96 || c === 99) return "Severe Storm";
        return "Clear";
    }

    // =========================================================================
    // DATE HELPERS
    // =========================================================================
    function _pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function _dateKey(d) {
        return d.getFullYear() + "-" + _pad2(d.getMonth() + 1) + "-" + _pad2(d.getDate());
    }

    function _parseLocalDateKey(dateStr) {
        const parts = String(dateStr || "").split("-");
        if (parts.length !== 3) {
            const now = new Date();
            return new Date(now.getFullYear(), now.getMonth(), now.getDate());
        }
        const y = parseInt(parts[0], 10);
        const m = parseInt(parts[1], 10);
        const d = parseInt(parts[2], 10);
        if (!isFinite(y) || !isFinite(m) || !isFinite(d)) {
            const now = new Date();
            return new Date(now.getFullYear(), now.getMonth(), now.getDate());
        }
        return new Date(y, m - 1, d);
    }

    // =========================================================================
    // DEMAND-DRIVEN FETCH LIFECYCLE
    // =========================================================================
    function _abortActive() {
        if (_activeXhr) {
            try {
                _activeXhr.onreadystatechange = null;
                _activeXhr.abort();
            } catch (e) {}
            _activeXhr = null;
        }
    }

    function _maybeFetch(force) {
        if (!islandActive) {
            return;
        }
        if (!LocationService.ready) {
            LocationService.refresh(false);
            return;
        }

        const lat = LocationService.latitude;
        const lon = LocationService.longitude;
        const locMoved = Math.abs(lat - _fetchedLat) > 0.01 || Math.abs(lon - _fetchedLon) > 0.01;
        const stale = !hasData || lastFetchMs <= 0 || (Date.now() - lastFetchMs) >= refreshIntervalMs;

        if (!force && !locMoved && !stale) {
            return;
        }

        _fetchFromOpenMeteo(lat, lon);
    }

    function refreshNow() {
        _maybeFetch(true);
    }

    function _fetchFromOpenMeteo(lat, lon) {
        _abortActive();
        loading = true;

        const url = "https://api.open-meteo.com/v1/forecast"
            + "?latitude=" + encodeURIComponent(lat.toFixed(4))
            + "&longitude=" + encodeURIComponent(lon.toFixed(4))
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m"
            + "&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            + "&past_days=6&forecast_days=7&timezone=auto";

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
            loading = false;

            if (xhr.status >= 200 && xhr.status < 300) {
                try {
                    const data = JSON.parse(xhr.responseText || "{}");
                    if (_applyOpenMeteoPayload(data)) {
                        _fetchedLat = lat;
                        _fetchedLon = lon;
                        lastFetchMs = Date.now();
                        hasData = true;
                        lastError = "";
                        return;
                    }
                    lastError = "Malformed weather response";
                } catch (e) {
                    console.warn("[Delta:Weather] Parse error:", e);
                    lastError = "Weather parse error";
                }
            } else {
                lastError = "Weather unavailable";
            }
        };

        try {
            xhr.send();
        } catch (e) {
            if (_activeXhr === xhr) {
                _activeXhr = null;
            }
            loading = false;
            lastError = "Network offline";
        }
    }

    function _applyOpenMeteoPayload(data) {
        if (!data || !data.current || !data.hourly || !data.daily) {
            return false;
        }

        const cur = data.current;
        const curTempRaw = Number(cur.temperature_2m);
        if (!isFinite(curTempRaw)) {
            return false;
        }

        const curTemp = Math.round(curTempRaw);
        const curFeels = Math.round(Number(cur.apparent_temperature) || curTempRaw);
        const curCode = Math.round(Number(cur.weather_code) || 0);
        const curIsDay = Number(cur.is_day) !== 0;
        const curHumidity = Math.round(Number(cur.relative_humidity_2m) || 0);
        const curWind = Math.round(Number(cur.wind_speed_10m) || 0);
        const curTimeStr = String(cur.time || "");
        const accent = tempColor(curTempRaw);

        // 1. Hourly forecast: next 12 hours starting from current local hour
        const hTimes = data.hourly.time || [];
        const hTemps = data.hourly.temperature_2m || [];
        const hCodes = data.hourly.weather_code || [];
        const hDays = data.hourly.is_day || [];
        const hPrecip = data.hourly.precipitation_probability || [];

        let startHourIdx = -1;
        if (curTimeStr.length >= 13) {
            const prefix = curTimeStr.slice(0, 13) + ":00";
            startHourIdx = hTimes.indexOf(prefix);
        }
        if (startHourIdx < 0) {
            const now = new Date();
            const localHourStr = _dateKey(now) + "T" + _pad2(now.getHours()) + ":00";
            startHourIdx = hTimes.indexOf(localHourStr);
        }
        if (startHourIdx < 0) {
            startHourIdx = 0;
        }

        const nextHours = [];
        for (let i = 0; i < 12; ++i) {
            const idx = startHourIdx + i;
            if (idx >= hTimes.length) {
                break;
            }
            const tStr = String(hTimes[idx] || "");
            const hourLabel = (i === 0) ? "Now" : (tStr.length >= 16 ? tStr.slice(11, 16) : "");
            const rawT = Number(hTemps[idx]);
            nextHours.push({
                hourLabel: hourLabel,
                temp: isFinite(rawT) ? Math.round(rawT) : curTemp,
                code: Math.round(Number(hCodes[idx]) || 0),
                isDay: Number(hDays[idx]) !== 0,
                precipPct: Math.max(0, Math.min(100, Math.round(Number(hPrecip[idx]) || 0))),
                isNow: i === 0
            });
        }

        // 2. Weekly forecast: exact current Mon..Sun calendar week (NEVER skipping passed days)
        const dTimes = data.daily.time || [];
        const dCodes = data.daily.weather_code || [];
        const dMax = data.daily.temperature_2m_max || [];
        const dMin = data.daily.temperature_2m_min || [];
        const dPrecip = data.daily.precipitation_probability_max || [];

        const byDate = ({});
        for (let k = 0; k < dTimes.length; ++k) {
            byDate[String(dTimes[k])] = k;
        }

        const todayKey = (curTimeStr.length >= 10) ? curTimeStr.slice(0, 10) : _dateKey(new Date());
        const todayDate = _parseLocalDateKey(todayKey);
        const mondayOffset = (todayDate.getDay() + 6) % 7; // Mon=0 .. Sun=6
        const weekMonday = new Date(
            todayDate.getFullYear(),
            todayDate.getMonth(),
            todayDate.getDate() - mondayOffset
        );

        const weekEntries = [];
        let wMin = 999;
        let wMax = -999;
        let todayHigh = curTemp;
        let todayLow = curTemp;

        for (let dayIdx = 0; dayIdx < 7; ++dayIdx) {
            const dObj = new Date(
                weekMonday.getFullYear(),
                weekMonday.getMonth(),
                weekMonday.getDate() + dayIdx
            );
            const key = _dateKey(dObj);
            const srcIdx = byDate[key];
            const isPast = dayIdx < mondayOffset;
            const isToday = dayIdx === mondayOffset;

            let lo = curTemp;
            let hi = curTemp;
            let wCode = curCode;
            let precip = 0;

            if (srcIdx !== undefined && srcIdx >= 0) {
                const rawLo = Number(dMin[srcIdx]);
                const rawHi = Number(dMax[srcIdx]);
                lo = isFinite(rawLo) ? Math.round(rawLo) : curTemp;
                hi = isFinite(rawHi) ? Math.round(rawHi) : curTemp;
                if (hi < lo) {
                    const tmp = lo;
                    lo = hi;
                    hi = tmp;
                }
                wCode = Math.round(Number(dCodes[srcIdx]) || 0);
                precip = Math.max(0, Math.min(100, Math.round(Number(dPrecip[srcIdx]) || 0)));
            }

            if (isToday) {
                todayLow = lo;
                todayHigh = hi;
            }
            if (lo < wMin) wMin = lo;
            if (hi > wMax) wMax = hi;

            weekEntries.push({
                dateKey: key,
                dayLabel: isToday ? "Today" : _dayShortNames[dayIdx],
                shortDay: _dayShortNames[dayIdx],
                code: wCode,
                low: lo,
                high: hi,
                precipPct: precip,
                isPast: isPast,
                isToday: isToday,
                lowColor: tempColor(lo),
                highColor: tempColor(hi)
            });
        }

        if (curTemp < wMin) wMin = curTemp;
        if (curTemp > wMax) wMax = curTemp;
        if (wMax <= wMin) {
            wMax = wMin + 1;
        }

        weekMinTemp = wMin;
        weekMaxTemp = wMax;
        weekly = weekEntries;
        hourly = nextHours;
        current = {
            temp: curTemp,
            feelsLike: curFeels,
            code: curCode,
            isDay: curIsDay,
            conditionText: wmoConditionText(curCode),
            humidity: curHumidity,
            windKmh: curWind,
            highTemp: todayHigh,
            lowTemp: todayLow,
            accentColor: accent
        };

        return true;
    }

    // =========================================================================
    // REACTIVE TRIGGERS & DEMAND-DRIVEN 20-MINUTE REFRESH TIMER
    // =========================================================================
    onIslandActiveChanged: {
        if (islandActive) {
            _maybeFetch(false);
        } else {
            _abortActive();
        }
    }

    onIsOnlineChanged: {
        if (isOnline && islandActive && (!hasData || lastError.length > 0)) {
            reconnectTimer.restart();
        }
    }

    Connections {
        target: LocationService
        function onReadyChanged() {
            if (LocationService.ready && weather.islandActive) {
                weather._maybeFetch(false);
            }
        }
        function onLatitudeChanged() {
            if (LocationService.ready && weather.islandActive) {
                weather._maybeFetch(false);
            }
        }
        function onLongitudeChanged() {
            if (LocationService.ready && weather.islandActive) {
                weather._maybeFetch(false);
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: weather.refreshIntervalMs
        repeat: true
        running: weather.islandActive && LocationService.ready
        onTriggered: weather._maybeFetch(true)
    }

    Timer {
        id: reconnectTimer
        interval: 1800
        repeat: false
        onTriggered: {
            if (weather.islandActive && weather.isOnline) {
                weather._maybeFetch(true);
            }
        }
    }

    Component.onCompleted: {
        if (islandActive) {
            _maybeFetch(false);
        }
    }

    Component.onDestruction: {
        refreshTimer.stop();
        reconnectTimer.stop();
        _abortActive();
    }
}
