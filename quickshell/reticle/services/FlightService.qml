pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: flightSvc

    // =========================================================================
    // PUBLIC REACTIVE FLIGHT TRACKER STATE (PERSISTED + DEMAND-DRIVEN)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("flights")
    readonly property bool isOnline: NetworkService.wifiConnected || NetworkService.ethernetConnected

    property var flights: []
    property string selectedFlightId: ""
    property bool refreshing: false
    property bool lookupLoading: false
    property string lookupMessage: ""
    property var lastLookupResult: null
    property real nowMs: Date.now()

    signal lookupCompleted(var result)

    readonly property int count: flights ? flights.length : 0
    readonly property bool hasFlights: count > 0

    readonly property int selectedIndex: {
        if (!flights || flights.length === 0) {
            return -1;
        }
        for (let i = 0; i < flights.length; ++i) {
            if (flights[i].id === selectedFlightId) {
                return i;
            }
        }
        return 0;
    }

    readonly property var selectedFlight: {
        const idx = selectedIndex;
        if (idx < 0 || !flights || idx >= flights.length) {
            return null;
        }
        return flights[idx];
    }

    // Live-computed snapshot for the currently selected flight (reacts to nowMs every 30s)
    readonly property var activeSnapshot: {
        const _tick = nowMs;
        return selectedFlight ? computeLiveSnapshot(selectedFlight, _tick) : null;
    }

    readonly property bool hasActiveAirborneOrBoarding: {
        const _tick = nowMs;
        if (!flights || flights.length === 0) {
            return false;
        }
        for (let i = 0; i < flights.length; ++i) {
            const snap = computeLiveSnapshot(flights[i], _tick);
            if (snap.liveAdsb || snap.status === "in_flight" || snap.status === "boarding") {
                return true;
            }
        }
        return false;
    }

    readonly property bool hasTrackableFlight: {
        const _tick = nowMs;
        if (!flights || flights.length === 0) {
            return false;
        }
        for (let i = 0; i < flights.length; ++i) {
            const f = flights[i];
            const snap = computeLiveSnapshot(f, _tick);
            if (snap.status === "cancelled") {
                continue;
            }
            if (snap.status === "landed") {
                const arrMs = _parseIsoMs(f.arrIso);
                if (arrMs > 0 && (_tick - arrMs) > 3 * 3600 * 1000) {
                    continue;
                }
            }
            return true;
        }
        return false;
    }

    // Dynamic Minimal Pill badge & exact measured width (consumed by IslandHost, DockedIslandSlot & FlightIsland)
    property int _measuredMinimalWidth: 0
    readonly property string minimalBadgeText: activeSnapshot ? activeSnapshot.minimalBadge : ""
    readonly property color activeStatusColor: activeSnapshot ? activeSnapshot.statusColor : Theme.flightSkyBlue
    readonly property int minimalWidth: {
        if (!hasFlights || minimalBadgeText.length === 0) {
            return Theme.islandMinimalSize;
        }
        if (_measuredMinimalWidth >= Theme.islandMinimalSize) {
            return _measuredMinimalWidth;
        }
        // Fallback estimate strictly before FlightIsland mounts & reports exact Text.implicitWidth
        return Math.max(Theme.islandMinimalSize, Math.ceil(8 + 16 + 6 + minimalBadgeText.length * 6.8 + 10));
    }

    function setMeasuredMinimalWidth(px) {
        const v = Math.ceil(Number(px) || 0);
        if (v >= Theme.islandMinimalSize && v !== _measuredMinimalWidth) {
            _measuredMinimalWidth = v;
        }
    }

    // Persistence & script paths (StateDir $BASE/reticle -> ~/.local/state/reticle/flights.json)
    readonly property string stateFilePath: Quickshell.statePath("flights.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/flight_tracker.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _hydrated: false
    property bool _refreshPending: false
    property string _airlabsKey: ""
    property string _aviationstackKey: ""
    property string _lookupBuffer: ""

    // =========================================================================
    // SEMANTIC FLIGHTY PALETTE & FORMATTING HELPERS
    // =========================================================================
    function statusColorFor(status) {
        const s = String(status || "scheduled").toLowerCase();
        if (s === "cancelled") return Theme.critical;   // #FF453A
        if (s === "delayed") return Theme.amber;        // #FF9F0A
        if (s === "in_flight" || s === "landed" || s === "on_time") return Theme.positive; // #30D158
        return Theme.flightSkyBlue;                     // #5AC8FA (boarding / scheduled)
    }

    function statusLabelFor(status, delayMin) {
        const s = String(status || "scheduled").toLowerCase();
        const d = Math.max(0, Math.round(Number(delayMin) || 0));
        if (s === "cancelled") return "CANCELLED";
        if (s === "delayed") return d > 0 ? ("DELAYED +" + d + "m") : "DELAYED";
        if (s === "in_flight") return "IN FLIGHT";
        if (s === "boarding") return "BOARDING";
        if (s === "landed") return "LANDED";
        return "ON TIME";
    }

    function _pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function _parseIsoMs(isoStr) {
        const s = String(isoStr || "").trim();
        if (s.length === 0) {
            return 0;
        }
        const ms = Date.parse(s);
        return isFinite(ms) ? ms : 0;
    }

    function formatLocalTime(isoStr) {
        const ms = _parseIsoMs(isoStr);
        if (ms <= 0) {
            return "--:--";
        }
        const d = new Date(ms);
        return _pad2(d.getHours()) + ":" + _pad2(d.getMinutes());
    }

    function formatLocalDate(isoStr) {
        const ms = _parseIsoMs(isoStr);
        if (ms <= 0) {
            return "--";
        }
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        const d = new Date(ms);
        return months[d.getMonth()] + " " + d.getDate();
    }

    function formatDurationCompact(totalMinutes) {
        const mins = Math.max(0, Math.round(Number(totalMinutes) || 0));
        if (mins < 1) {
            return "<1m";
        }
        if (mins < 60) {
            return mins + "m";
        }
        const hrs = Math.floor(mins / 60);
        const rem = mins % 60;
        if (hrs >= 48) {
            const days = Math.floor(hrs / 24);
            const remH = hrs % 24;
            return remH > 0 ? (days + "d " + remH + "h") : (days + "d");
        }
        return rem > 0 ? (hrs + "h " + rem + "m") : (hrs + "h");
    }

    function formatFlightCode(rawCode) {
        const cleaned = String(rawCode || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
        if (cleaned.length === 0) {
            return "";
        }
        const m3 = cleaned.match(/^([A-Z]{3})([0-9][A-Z0-9]*)$/);
        if (m3) {
            return m3[1] + " " + m3[2];
        }
        const m2 = cleaned.match(/^([A-Z]{2}|[A-Z][0-9]|[0-9][A-Z])([0-9]+[A-Z]?)$/);
        if (m2) {
            return m2[1] + " " + m2[2];
        }
        return cleaned;
    }

    function formatNumberWithCommas(val) {
        const n = Math.max(0, Math.round(Number(val) || 0));
        return n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function formatUpdatedAgo(ms, refNowMs) {
        const ts = Number(ms) || 0;
        if (ts <= 0) {
            return "Not synced yet";
        }
        const diffSec = Math.max(0, Math.round(((refNowMs || Date.now()) - ts) / 1000));
        if (diffSec < 45) {
            return "Updated just now";
        }
        const mins = Math.floor(diffSec / 60);
        if (mins < 60) {
            return "Updated " + mins + "m ago";
        }
        const hrs = Math.floor(mins / 60);
        return "Updated " + hrs + "h ago";
    }

    function buildIsoFromHHMM(hhmm, minAfterIso) {
        const m = String(hhmm || "").trim().match(/^(\d{1,2}):(\d{2})$/);
        if (!m) {
            return "";
        }
        const hh = Math.max(0, Math.min(23, parseInt(m[1], 10)));
        const mm = Math.max(0, Math.min(59, parseInt(m[2], 10)));
        const ref = new Date();
        const dt = new Date(ref.getFullYear(), ref.getMonth(), ref.getDate(), hh, mm, 0, 0);
        if (minAfterIso) {
            const minMs = _parseIsoMs(minAfterIso);
            if (minMs > 0 && dt.getTime() <= minMs) {
                dt.setDate(dt.getDate() + 1);
            }
        }
        return dt.toISOString();
    }

    function _validCoord(v) {
        if (v === null || v === undefined || v === "") return false;
        const n = Number(v);
        return isFinite(n);
    }

    function _gcInterpolate(lat1, lon1, lat2, lon2, frac) {
        const f = Math.max(0.0, Math.min(1.0, frac));
        const p1 = lat1 * Math.PI / 180.0;
        const l1 = lon1 * Math.PI / 180.0;
        const p2 = lat2 * Math.PI / 180.0;
        const l2 = lon2 * Math.PI / 180.0;
        const dp = p2 - p1;
        const dl = l2 - l1;
        const a = Math.sin(dp * 0.5) * Math.sin(dp * 0.5)
            + Math.cos(p1) * Math.cos(p2) * Math.sin(dl * 0.5) * Math.sin(dl * 0.5);
        const d = 2.0 * Math.atan2(Math.sqrt(a), Math.sqrt(Math.max(0.0, 1.0 - a)));
        if (d < 1e-6) {
            return { lat: lat1, lon: lon1 };
        }
        const sinD = Math.sin(d);
        const A = Math.sin((1.0 - f) * d) / sinD;
        const B = Math.sin(f * d) / sinD;
        const x = A * Math.cos(p1) * Math.cos(l1) + B * Math.cos(p2) * Math.cos(l2);
        const y = A * Math.cos(p1) * Math.sin(l1) + B * Math.cos(p2) * Math.sin(l2);
        const z = A * Math.sin(p1) + B * Math.sin(p2);
        return {
            lat: Math.atan2(z, Math.sqrt(x * x + y * y)) * 180.0 / Math.PI,
            lon: Math.atan2(y, x) * 180.0 / Math.PI
        };
    }

    function _gcBearing(lat1, lon1, lat2, lon2) {
        const p1 = lat1 * Math.PI / 180.0;
        const p2 = lat2 * Math.PI / 180.0;
        const dl = (lon2 - lon1) * Math.PI / 180.0;
        const y = Math.sin(dl) * Math.cos(p2);
        const x = Math.cos(p1) * Math.sin(p2) - Math.sin(p1) * Math.cos(p2) * Math.cos(dl);
        if (Math.abs(x) < 1e-12 && Math.abs(y) < 1e-12) {
            return 90.0;
        }
        return ((Math.atan2(y, x) * 180.0 / Math.PI) + 360.0) % 360.0;
    }

    // Computes smooth live status, progress, coordinates, and countdowns locally between network polls
    function computeLiveSnapshot(flight, refNowMs) {
        if (!flight) {
            return null;
        }
        const now = refNowMs || Date.now();
        const depMs = _parseIsoMs(flight.depIso);
        let arrMs = _parseIsoMs(flight.arrIso);
        const delayMin = Math.max(0, Math.round(Number(flight.delayMin) || 0));
        if (depMs > 0 && arrMs > 0 && arrMs <= depMs) {
            arrMs += 24 * 3600 * 1000;
        }

        const liveAdsb = flight.liveAdsb === true;
        const altFt = Math.max(0, Math.round(Number(flight.altitudeFt) || 0));
        const speedKts = Math.max(0, Math.round(Number(flight.speedKts) || 0));
        const airborne = liveAdsb && (altFt > 300 || speedKts > 60);
        const rawStatus = String(flight.status || "scheduled").toLowerCase();

        let status = rawStatus;
        if (rawStatus === "cancelled") {
            status = "cancelled";
        } else if (airborne) {
            status = delayMin >= 15 ? "delayed" : "in_flight";
        } else if (depMs > 0 && arrMs > 0) {
            if (now >= arrMs) {
                status = "landed";
            } else if (now >= depMs) {
                status = delayMin >= 15 ? "delayed" : "in_flight";
            } else if ((depMs - now) <= 45 * 60 * 1000) {
                status = delayMin >= 15 ? "delayed" : "boarding";
            } else {
                status = delayMin >= 15 ? "delayed" : "scheduled";
            }
        } else if (delayMin >= 15 && status !== "landed") {
            status = "delayed";
        }

        let progress = Number(flight.progress);
        if (!isFinite(progress)) {
            progress = 0.0;
        }
        if (status === "landed") {
            progress = 1.0;
        } else if (status === "cancelled") {
            progress = 0.0;
        } else if (airborne && progress > 0.01 && progress < 0.99) {
            // Preserve ADS-B great-circle progress if present
            progress = Math.max(0.02, Math.min(0.98, progress));
        } else if (depMs > 0 && arrMs > depMs) {
            if (now <= depMs) {
                progress = 0.0;
            } else if (now >= arrMs) {
                progress = 1.0;
            } else {
                progress = Math.max(0.02, Math.min(0.98, (now - depMs) / (arrMs - depMs)));
            }
        } else {
            progress = Math.max(0.0, Math.min(1.0, progress));
        }

        let countdownText = String(flight.countdownText || "");
        let remainingShort = "--";
        let minimalBadge = flight.originIata || flight.flightNumber || "FLT";

        if (status === "cancelled") {
            countdownText = "Cancelled";
            remainingShort = "CXL";
            minimalBadge = "CXL";
        } else if (status === "landed") {
            countdownText = "Landed";
            remainingShort = "Landed";
            minimalBadge = flight.destIata || "LND";
        } else if (airborne || (depMs > 0 && arrMs > 0 && now >= depMs && now < arrMs)) {
            if (arrMs > now) {
                const remMin = (arrMs - now) / 60000;
                const compact = formatDurationCompact(remMin);
                countdownText = compact + " left";
                remainingShort = compact;
                minimalBadge = compact;
            } else {
                countdownText = "In flight";
                remainingShort = "Live";
                minimalBadge = flight.destIata || "LIVE";
            }
        } else if (depMs > now) {
            const untilMin = (depMs - now) / 60000;
            const compact = formatDurationCompact(untilMin);
            if (untilMin <= 5) {
                countdownText = "Boarding";
                remainingShort = "Now";
                minimalBadge = "BRD";
            } else {
                countdownText = "in " + compact;
                remainingShort = compact;
                minimalBadge = (untilMin < 24 * 60) ? compact : (flight.originIata || compact);
            }
        } else {
            countdownText = countdownText.length > 0 ? countdownText : "Scheduled";
            remainingShort = "--";
            minimalBadge = flight.originIata || flight.flightNumber || "FLT";
        }

        if (status === "delayed" && delayMin >= 15 && !airborne && depMs > now) {
            minimalBadge = "+" + delayMin + "m";
        }

        const depTime = formatLocalTime(flight.depIso);
        const arrTime = formatLocalTime(flight.arrIso);
        const depDate = formatLocalDate(flight.depIso);
        const arrDate = formatLocalDate(flight.arrIso);

        const depGate = String(flight.depGate || "").trim();
        const depTerm = String(flight.depTerminal || "").trim();
        const arrGate = String(flight.arrGate || "").trim();
        const arrTerm = String(flight.arrTerminal || "").trim();

        const depMeta = depGate.length > 0
            ? (depTime + " · " + depGate)
            : (depTerm.length > 0 ? (depTime + " · T" + depTerm.replace(/^T/i, "")) : depTime);

        const arrMeta = arrTerm.length > 0
            ? (arrTime + " · T" + arrTerm.replace(/^T/i, ""))
            : (arrGate.length > 0 ? (arrTime + " · " + arrGate) : arrTime);

        const gateTermPrimary = (depGate.length > 0 && depTerm.length > 0)
            ? (depGate + " · T" + depTerm.replace(/^T/i, ""))
            : (depGate.length > 0
                ? depGate
                : (depTerm.length > 0
                    ? ("T" + depTerm.replace(/^T/i, ""))
                    : (arrTerm.length > 0 ? ("T" + arrTerm.replace(/^T/i, "")) : "--")));

        const gateTermSub = arrTerm.length > 0
            ? ("Arr T" + arrTerm.replace(/^T/i, ""))
            : (arrGate.length > 0 ? ("Arr " + arrGate) : "Terminal");

        // Follow-the-Plane coordinates & heading (live ADS-B or smooth great-circle interpolation)
        const hasOriginCoords = _validCoord(flight.originLat) && _validCoord(flight.originLon);
        const hasDestCoords = _validCoord(flight.destLat) && _validCoord(flight.destLon);
        const oLat = hasOriginCoords ? Number(flight.originLat) : NaN;
        const oLon = hasOriginCoords ? Number(flight.originLon) : NaN;
        const dLat = hasDestCoords ? Number(flight.destLat) : NaN;
        const dLon = hasDestCoords ? Number(flight.destLon) : NaN;

        let curLat = _validCoord(flight.currentLat) ? Number(flight.currentLat) : NaN;
        let curLon = _validCoord(flight.currentLon) ? Number(flight.currentLon) : NaN;
        let headingDeg = _validCoord(flight.headingDeg) ? Number(flight.headingDeg) : 90.0;

        if (!liveAdsb && hasOriginCoords && hasDestCoords) {
            const interp = _gcInterpolate(oLat, oLon, dLat, dLon, progress);
            curLat = interp.lat;
            curLon = interp.lon;
            if (progress >= 0.98) {
                const prevPt = _gcInterpolate(oLat, oLon, dLat, dLon, 0.96);
                headingDeg = _gcBearing(prevPt.lat, prevPt.lon, dLat, dLon);
            } else {
                const nextPt = _gcInterpolate(oLat, oLon, dLat, dLon, Math.min(1.0, progress + 0.02));
                headingDeg = _gcBearing(curLat, curLon, nextPt.lat, nextPt.lon);
            }
        } else if (!isFinite(curLat) && hasOriginCoords) {
            curLat = oLat;
            curLon = oLon;
        }

        const specs = (flight.aircraftSpecs && typeof flight.aircraftSpecs === "object")
            ? flight.aircraftSpecs
            : ({});
        const hasSpecs = Boolean(specs.engines || specs.seats || specs.cruiseMach || specs.rangeKm || specs.wingspanM);

        return {
            id: flight.id,
            flightNumber: flight.flightNumber,
            airline: flight.airline || "",
            originIata: flight.originIata || "---",
            originCity: flight.originCity || "",
            originLat: oLat,
            originLon: oLon,
            destIata: flight.destIata || "---",
            destCity: flight.destCity || "",
            destLat: dLat,
            destLon: dLon,
            currentLat: curLat,
            currentLon: curLon,
            headingDeg: headingDeg,
            routePoints: Array.isArray(flight.routePoints) ? flight.routePoints : [],
            status: status,
            statusLabel: statusLabelFor(status, delayMin),
            statusColor: statusColorFor(status),
            delayMin: delayMin,
            progress: progress,
            countdownText: countdownText,
            remainingShort: remainingShort,
            minimalBadge: minimalBadge,
            depTime: depTime,
            arrTime: arrTime,
            depDate: depDate,
            arrDate: arrDate,
            depMeta: depMeta,
            arrMeta: arrMeta,
            depGate: depGate,
            depTerminal: depTerm,
            arrGate: arrGate,
            arrTerminal: arrTerm,
            gateTermPrimary: gateTermPrimary,
            gateTermSub: gateTermSub,
            altitudeFt: altFt,
            speedKts: speedKts,
            aircraftType: flight.aircraftType || flight.aircraftCode || "",
            aircraftTag: flight.aircraftCode || flight.aircraftType || "",
            aircraftModel: flight.aircraftModel || flight.aircraftType || "",
            aircraftPhotoUrl: flight.aircraftPhotoUrl || "",
            aircraftPhotographer: flight.aircraftPhotographer || "",
            registration: flight.registration || "",
            aircraftSpecs: specs,
            hasSpecs: hasSpecs,
            liveAdsb: liveAdsb,
            airborne: airborne || status === "in_flight",
            lastUpdatedMs: Number(flight.lastUpdatedMs) || 0,
            updatedAgo: formatUpdatedAgo(flight.lastUpdatedMs, now)
        };
    }

    // =========================================================================
    // NORMALIZATION & PERSISTENCE
    // =========================================================================
    function _normalizeFlight(raw, idx) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const fno = formatFlightCode(raw.flightNumber || raw.flightCompact || raw.callsign || "");
        if (fno.length === 0) {
            return null;
        }
        const id = String(raw.id || ("flt-" + Date.now() + "-" + idx));
        const originIata = String(raw.originIata || "").trim().toUpperCase().slice(0, 3);
        const destIata = String(raw.destIata || "").trim().toUpperCase().slice(0, 3);
        const progress = Number(raw.progress);

        return {
            id: id,
            flightNumber: fno,
            callsign: String(raw.callsign || "").trim().toUpperCase(),
            hex: String(raw.hex || "").trim().toUpperCase(),
            airline: String(raw.airline || "").trim(),
            originIata: originIata,
            originCity: String(raw.originCity || "").trim(),
            originLat: _validCoord(raw.originLat) ? Number(raw.originLat) : null,
            originLon: _validCoord(raw.originLon) ? Number(raw.originLon) : null,
            destIata: destIata,
            destCity: String(raw.destCity || "").trim(),
            destLat: _validCoord(raw.destLat) ? Number(raw.destLat) : null,
            destLon: _validCoord(raw.destLon) ? Number(raw.destLon) : null,
            currentLat: _validCoord(raw.currentLat) ? Number(raw.currentLat) : null,
            currentLon: _validCoord(raw.currentLon) ? Number(raw.currentLon) : null,
            headingDeg: _validCoord(raw.headingDeg) ? Number(raw.headingDeg) : null,
            routePoints: Array.isArray(raw.routePoints) ? raw.routePoints : [],
            depIso: String(raw.depIso || "").trim(),
            arrIso: String(raw.arrIso || "").trim(),
            depGate: String(raw.depGate || "").trim().toUpperCase(),
            depTerminal: String(raw.depTerminal || "").trim().toUpperCase(),
            arrGate: String(raw.arrGate || "").trim().toUpperCase(),
            arrTerminal: String(raw.arrTerminal || "").trim().toUpperCase(),
            status: String(raw.status || "scheduled").trim().toLowerCase(),
            delayMin: Math.max(0, Math.round(Number(raw.delayMin) || 0)),
            progress: isFinite(progress) ? Math.max(0.0, Math.min(1.0, progress)) : 0.0,
            altitudeFt: Math.max(0, Math.round(Number(raw.altitudeFt) || 0)),
            speedKts: Math.max(0, Math.round(Number(raw.speedKts) || 0)),
            aircraftType: String(raw.aircraftType || "").trim(),
            aircraftCode: String(raw.aircraftCode || "").trim().toUpperCase(),
            aircraftModel: String(raw.aircraftModel || "").trim(),
            aircraftPhotoUrl: String(raw.aircraftPhotoUrl || "").trim(),
            aircraftPhotographer: String(raw.aircraftPhotographer || "").trim(),
            aircraftSpecs: (raw.aircraftSpecs && typeof raw.aircraftSpecs === "object") ? raw.aircraftSpecs : ({}),
            registration: String(raw.registration || "").trim().toUpperCase(),
            liveAdsb: raw.liveAdsb === true,
            countdownText: String(raw.countdownText || "").trim(),
            lastUpdatedMs: Number(raw.lastUpdatedMs) || 0
        };
    }

    function _persist() {
        if (!_hydrated) {
            return;
        }
        const payload = {
            selectedFlightId: selectedFlightId,
            flights: flights
        };
        if (_airlabsKey.length > 0) {
            payload.airlabsKey = _airlabsKey;
        }
        if (_aviationstackKey.length > 0) {
            payload.aviationstackKey = _aviationstackKey;
        }
        storeFile.setText(JSON.stringify(payload, null, 2));
    }

    function _findIndexById(id) {
        for (let i = 0; i < flights.length; ++i) {
            if (flights[i].id === id) {
                return i;
            }
        }
        return -1;
    }

    // =========================================================================
    // CRUD & LOOKUP API
    // =========================================================================
    function lookupFlight(flightNo) {
        const clean = String(flightNo || "").trim();
        if (clean.length === 0) {
            lookupMessage = "Enter a flight number";
            return false;
        }
        if (lookupProc.running) {
            lookupProc.running = false;
        }
        lookupLoading = true;
        lookupMessage = "Searching live telemetry...";
        lastLookupResult = null;
        lookupProc.command = [
            "python3",
            scriptPath,
            "lookup",
            clean,
            stateFilePath
        ];
        lookupProc.running = true;
        return true;
    }

    function clearLookupState() {
        lookupMessage = "";
        lastLookupResult = null;
    }

    function addFlight(obj) {
        if (!obj || typeof obj !== "object") {
            return null;
        }
        const newId = "flt-" + Date.now() + "-" + Math.floor(Math.random() * 10000);
        const entry = _normalizeFlight(Object.assign({}, obj, {
            id: newId,
            lastUpdatedMs: Number(obj.lastUpdatedMs) || Date.now()
        }), 0);
        if (!entry) {
            return null;
        }
        const next = flights.slice();
        next.unshift(entry);
        flights = next;
        selectedFlightId = newId;
        nowMs = Date.now();
        _persist();

        if (islandActive && isOnline) {
            Qt.callLater(() => flightSvc.refreshAll());
        }
        return entry;
    }

    function updateFlight(id, obj) {
        const idx = _findIndexById(id);
        if (idx === -1 || !obj || typeof obj !== "object") {
            return null;
        }
        const merged = Object.assign({}, flights[idx], obj, { id: id });
        const normalized = _normalizeFlight(merged, idx);
        if (!normalized) {
            return null;
        }
        const next = flights.slice();
        next[idx] = normalized;
        flights = next;
        nowMs = Date.now();
        _persist();
        return normalized;
    }

    function removeFlight(id) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return false;
        }
        const next = flights.slice();
        next.splice(idx, 1);
        flights = next;

        if (selectedFlightId === id) {
            if (next.length === 0) {
                selectedFlightId = "";
            } else {
                const fallbackIdx = Math.min(idx, next.length - 1);
                selectedFlightId = next[fallbackIdx].id;
            }
        }
        nowMs = Date.now();
        _persist();
        return true;
    }

    function selectFlight(id) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return false;
        }
        if (selectedFlightId !== id) {
            selectedFlightId = id;
            _persist();
        }
        return true;
    }

    function refreshAll() {
        if (!hasFlights) {
            return false;
        }
        if (refreshProc.running) {
            _refreshPending = true;
            return false;
        }
        // Flush state first so flight_tracker.py reads the latest flights.json
        _persist();
        refreshing = true;
        _refreshPending = false;
        Qt.callLater(() => {
            if (!flightSvc.hasFlights) {
                flightSvc.refreshing = false;
                return;
            }
            refreshProc.command = [
                "python3",
                flightSvc.scriptPath,
                "refresh",
                flightSvc.stateFilePath
            ];
            refreshProc.running = true;
        });
        return true;
    }

    function _applyRefreshPayload(res) {
        if (!res || res.ok !== true || !Array.isArray(res.flights)) {
            return;
        }
        const byId = ({});
        for (let i = 0; i < res.flights.length; ++i) {
            const rf = res.flights[i];
            if (rf && rf.id) {
                byId[rf.id] = rf;
            }
        }
        let changed = false;
        const next = flights.slice();
        for (let j = 0; j < next.length; ++j) {
            const cur = next[j];
            const incoming = byId[cur.id];
            if (incoming) {
                const norm = _normalizeFlight(Object.assign({}, cur, incoming, { id: cur.id }), j);
                if (norm) {
                    next[j] = norm;
                    changed = true;
                }
            }
        }
        if (changed) {
            flights = next;
            nowMs = Date.now();
            _persist();
        }
    }

    // =========================================================================
    // DEMAND-DRIVEN LIFECYCLE, TIMERS & PROCESSES
    // =========================================================================
    onIslandActiveChanged: {
        if (islandActive) {
            nowMs = Date.now();
            if (_hydrated && hasFlights && isOnline) {
                refreshAll();
            }
        } else {
            refreshTimer.stop();
            localTickTimer.stop();
            refreshProc.running = false;
            lookupProc.running = false;
            refreshing = false;
            lookupLoading = false;
        }
    }

    // Lightweight 30s local countdown tick strictly while mounted and tracking flights
    Timer {
        id: localTickTimer
        interval: 30000
        repeat: true
        running: flightSvc.islandActive && flightSvc.hasFlights
        onTriggered: {
            flightSvc.nowMs = Date.now();
        }
    }

    // Demand-driven live telemetry poll: 60s when airborne/boarding, 5 min when scheduled, OFF when closed
    Timer {
        id: refreshTimer
        interval: flightSvc.hasActiveAirborneOrBoarding ? 60000 : 300000
        repeat: true
        running: flightSvc.islandActive && flightSvc.hasFlights && flightSvc.hasTrackableFlight
        onTriggered: {
            if (flightSvc.isOnline) {
                flightSvc.refreshAll();
            }
        }
    }

    FileView {
        id: storeFile
        path: flightSvc.stateFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const rawText = String(storeFile.text() || "").trim();
            const parsedList = [];
            let selId = "";
            if (rawText.length > 0) {
                try {
                    const data = JSON.parse(rawText);
                    if (data && typeof data === "object") {
                        selId = String(data.selectedFlightId || "");
                        flightSvc._airlabsKey = String(data.airlabsKey || "").trim();
                        flightSvc._aviationstackKey = String(data.aviationstackKey || "").trim();
                        const arr = Array.isArray(data.flights) ? data.flights : [];
                        for (let i = 0; i < arr.length; ++i) {
                            const norm = flightSvc._normalizeFlight(arr[i], i);
                            if (norm) {
                                parsedList.push(norm);
                            }
                        }
                    }
                } catch (e) {
                    console.warn("[Reticle:Flights] Failed to parse flights.json:", e);
                }
            }
            flightSvc.flights = parsedList;
            if (selId.length > 0 && flightSvc._findIndexById(selId) !== -1) {
                flightSvc.selectedFlightId = selId;
            } else {
                flightSvc.selectedFlightId = parsedList.length > 0 ? parsedList[0].id : "";
            }
            flightSvc._hydrated = true;
            flightSvc.nowMs = Date.now();
            if (flightSvc.islandActive && parsedList.length > 0 && flightSvc.isOnline) {
                flightSvc.refreshAll();
            }
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Flights] flights.json load error:", FileViewError.toString(error));
            }
            flightSvc.flights = [];
            flightSvc.selectedFlightId = "";
            flightSvc._hydrated = true;
        }
    }

    Process {
        id: lookupProc

        stdout: StdioCollector {
            id: lookupStdout
            onStreamFinished: {
                const raw = String(lookupStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const res = JSON.parse(raw);
                    flightSvc.lastLookupResult = res;
                    if (res && res.ok) {
                        if (res.found) {
                            const parts = [];
                            if (res.airline) parts.push(res.airline);
                            if (res.originIata && res.destIata) parts.push(res.originIata + " → " + res.destIata);
                            if (res.liveAdsb) parts.push("Live ADS-B");
                            flightSvc.lookupMessage = parts.length > 0 ? ("Found · " + parts.join(" · ")) : "Flight matched";
                        } else {
                            flightSvc.lookupMessage = "No live route found — fill details manually";
                        }
                        flightSvc.lookupCompleted(res);
                    } else {
                        flightSvc.lookupMessage = (res && res.error) ? String(res.error) : "Lookup unavailable";
                    }
                } catch (e) {
                    console.warn("[Reticle:Flights] Failed to parse lookup output:", e);
                    flightSvc.lookupMessage = "Lookup parse error";
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            flightSvc.lookupLoading = false;
        }
    }

    Process {
        id: refreshProc

        stdout: StdioCollector {
            id: refreshStdout
            onStreamFinished: {
                const raw = String(refreshStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const res = JSON.parse(raw);
                    flightSvc._applyRefreshPayload(res);
                } catch (e) {
                    console.warn("[Reticle:Flights] Failed to parse refresh output:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            flightSvc.refreshing = false;
            if (flightSvc._refreshPending && flightSvc.islandActive && flightSvc.hasFlights) {
                flightSvc._refreshPending = false;
                flightSvc.refreshAll();
            }
        }
    }

    Component.onDestruction: {
        localTickTimer.stop();
        refreshTimer.stop();
        lookupProc.running = false;
        refreshProc.running = false;
    }
}
