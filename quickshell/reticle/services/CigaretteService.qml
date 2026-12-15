pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: service

    // =========================================================================
    // PERSISTED CIGARETTE COUNTER STATE (~/.local/state/reticle/cigarettes.json)
    // =========================================================================
    property string dateKey: ""
    property int count: 0
    property int dailyCap: 10
    property int cooldownMin: 60
    property int packSize: 20
    property real lastSmokeMs: 0
    property var history: []

    property bool hydrated: false

    // Live 1s pacing clock runs strictly while an island view is mounted/open
    property int _activeViewers: 0
    property real nowMs: Date.now()

    readonly property var cooldownOptions: [0, 30, 60, 90, 120]
    readonly property var _weekdayShort: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    // =========================================================================
    // LIVE PACING METRICS
    // =========================================================================
    readonly property int elapsedSec: lastSmokeMs > 0
        ? Math.max(0, Math.floor((nowMs - lastSmokeMs) / 1000))
        : -1

    readonly property string elapsedText: {
        if (elapsedSec < 0) {
            return "--:--:--";
        }
        const hrs = Math.floor(elapsedSec / 3600);
        const mins = Math.floor((elapsedSec % 3600) / 60);
        const secs = elapsedSec % 60;
        return _pad2(hrs) + ":" + _pad2(mins) + ":" + _pad2(secs);
    }

    readonly property string elapsedCompactText: {
        if (elapsedSec < 0) {
            return "NONE YET";
        }
        if (elapsedSec < 60) {
            return elapsedSec + "s";
        }
        const totalMin = Math.floor(elapsedSec / 60);
        if (totalMin < 60) {
            return totalMin + "m";
        }
        const hrs = Math.floor(totalMin / 60);
        const mins = totalMin % 60;
        return hrs + "h " + _pad2(mins) + "m";
    }

    readonly property bool inCooldown: cooldownMin > 0
        && lastSmokeMs > 0
        && elapsedSec >= 0
        && elapsedSec < (cooldownMin * 60)

    readonly property int cooldownLeftSec: inCooldown
        ? Math.max(0, (cooldownMin * 60) - elapsedSec)
        : 0

    readonly property string cooldownLeftText: {
        if (!inCooldown) {
            return "";
        }
        if (cooldownLeftSec < 60) {
            return cooldownLeftSec + "s";
        }
        const mins = Math.ceil(cooldownLeftSec / 60);
        if (mins < 60) {
            return mins + "m";
        }
        const hrs = Math.floor(mins / 60);
        const rem = mins % 60;
        return rem > 0 ? (hrs + "h " + _pad2(rem) + "m") : (hrs + "h");
    }

    readonly property bool overCap: dailyCap > 0 && count >= dailyCap

    // Remaining visual slots in the active pack/cap
    readonly property int activeSlotTotal: dailyCap > 0 ? dailyCap : packSize
    readonly property int remainingInPack: Math.max(0, activeSlotTotal - count)

    // 7-day history series aligned to local calendar ending with today
    readonly property var sevenDaySeries: {
        const _k = dateKey;
        const _c = count;
        const _cap = dailyCap;
        const _h = history;

        const lookup = ({});
        if (Array.isArray(_h)) {
            for (let i = 0; i < _h.length; ++i) {
                const entry = _h[i];
                if (entry && typeof entry.dateKey === "string") {
                    lookup[entry.dateKey] = entry;
                }
            }
        }

        const today = _k.length === 10 ? _parseDateKey(_k) : new Date();
        const out = [];
        for (let offset = 6; offset >= 1; --offset) {
            const d = new Date(today.getFullYear(), today.getMonth(), today.getDate() - offset);
            const key = _localDateKey(d);
            const saved = lookup[key];
            out.push({
                dateKey: key,
                dayLabel: _weekdayShort[d.getDay()],
                count: saved ? Math.max(0, Math.round(Number(saved.count) || 0)) : 0,
                cap: saved ? Math.max(0, Math.round(Number(saved.cap) || 0)) : _cap,
                hasRecord: saved !== undefined,
                isToday: false
            });
        }

        out.push({
            dateKey: _localDateKey(today),
            dayLabel: _weekdayShort[today.getDay()],
            count: _c,
            cap: _cap,
            hasRecord: true,
            isToday: true
        });
        return out;
    }

    readonly property real weeklyAvg: {
        const list = sevenDaySeries || [];
        let sum = 0;
        let recorded = 0;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].hasRecord || list[i].isToday) {
                sum += list[i].count;
                recorded += 1;
            }
        }
        return recorded > 0 ? (sum / recorded) : 0.0;
    }

    readonly property string weeklyAvgText: weeklyAvg.toFixed(1)

    // =========================================================================
    // PUBLIC METHODS
    // =========================================================================
    function registerViewer() {
        _activeViewers += 1;
        const now = Date.now();
        nowMs = now;
        _checkRollover(now, true);
    }

    function unregisterViewer() {
        _activeViewers = Math.max(0, _activeViewers - 1);
    }

    function addCigarette() {
        const now = Date.now();
        _checkRollover(now, false);
        count = Math.min(99, count + 1);
        lastSmokeMs = now;
        nowMs = now;
        _saveNow();
    }

    function removeCigarette() {
        const now = Date.now();
        _checkRollover(now, false);
        count = Math.max(0, count - 1);
        nowMs = now;
        _saveNow();
    }

    function setDailyCap(n) {
        const clamped = Math.max(0, Math.min(40, Math.round(Number(n) || 0)));
        if (dailyCap === clamped) {
            return;
        }
        dailyCap = clamped;
        _saveNow();
    }

    function setCooldownMin(min) {
        const parsed = Math.round(Number(min) || 0);
        const valid = cooldownOptions.indexOf(parsed) !== -1 ? parsed : 60;
        if (cooldownMin === valid) {
            return;
        }
        cooldownMin = valid;
        nowMs = Date.now();
        _saveNow();
    }

    // =========================================================================
    // DATE & ROLLOVER ENGINE
    // =========================================================================
    function _pad2(v) {
        return v < 10 ? ("0" + v) : String(v);
    }

    function _localDateKey(d) {
        return d.getFullYear() + "-" + _pad2(d.getMonth() + 1) + "-" + _pad2(d.getDate());
    }

    function _parseDateKey(key) {
        const parts = String(key || "").split("-");
        if (parts.length !== 3) {
            return new Date();
        }
        const y = parseInt(parts[0], 10);
        const m = parseInt(parts[1], 10);
        const day = parseInt(parts[2], 10);
        if (isNaN(y) || isNaN(m) || isNaN(day)) {
            return new Date();
        }
        return new Date(y, m - 1, day);
    }

    function _dayLabelForKey(key) {
        const d = _parseDateKey(key);
        return _weekdayShort[d.getDay()];
    }

    function _normalizeHistory(rawList) {
        const map = ({});
        const list = Array.isArray(rawList) ? rawList : [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (!item || typeof item.dateKey !== "string" || item.dateKey.length !== 10) {
                continue;
            }
            map[item.dateKey] = {
                dateKey: item.dateKey,
                dayLabel: (typeof item.dayLabel === "string" && item.dayLabel.length > 0)
                    ? item.dayLabel
                    : _dayLabelForKey(item.dateKey),
                count: Math.max(0, Math.round(Number(item.count) || 0)),
                cap: Math.max(0, Math.min(40, Math.round(Number(item.cap) || 0)))
            };
        }
        const keys = Object.keys(map).sort();
        const trimmed = keys.slice(Math.max(0, keys.length - 7));
        const out = [];
        for (let j = 0; j < trimmed.length; ++j) {
            out.push(map[trimmed[j]]);
        }
        return out;
    }

    function _checkRollover(currentMs, shouldSave) {
        const todayKey = _localDateKey(new Date(currentMs));
        if (dateKey.length === 0) {
            dateKey = todayKey;
            if (shouldSave) {
                _saveNow();
            }
            return true;
        }
        if (dateKey === todayKey) {
            return false;
        }

        const nextHist = Array.isArray(history) ? history.slice() : [];
        nextHist.push({
            dateKey: dateKey,
            dayLabel: _dayLabelForKey(dateKey),
            count: count,
            cap: dailyCap
        });
        history = _normalizeHistory(nextHist);

        dateKey = todayKey;
        count = 0;

        if (shouldSave) {
            _saveNow();
        }
        return true;
    }

    // =========================================================================
    // PERSISTENCE
    // =========================================================================
    function _loadFromJsonText(rawText) {
        const text = String(rawText || "").trim();
        const now = Date.now();
        nowMs = now;

        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object") {
                    dateKey = typeof parsed.dateKey === "string" ? parsed.dateKey.trim() : "";
                    count = Math.max(0, Math.min(99, Math.round(Number(parsed.count) || 0)));
                    const parsedCap = Math.round(Number(parsed.dailyCap));
                    dailyCap = (!isNaN(parsedCap) && parsedCap >= 0 && parsedCap <= 40) ? parsedCap : 10;
                    const parsedCd = Math.round(Number(parsed.cooldownMin));
                    cooldownMin = cooldownOptions.indexOf(parsedCd) !== -1 ? parsedCd : 60;
                    const parsedPack = Math.round(Number(parsed.packSize));
                    packSize = (!isNaN(parsedPack) && parsedPack >= 5 && parsedPack <= 40) ? parsedPack : 20;
                    lastSmokeMs = Math.max(0, Number(parsed.lastSmokeMs) || 0);
                    history = _normalizeHistory(parsed.history);
                }
            } catch (e) {
                console.warn("[Reticle:Cigarettes] Failed to parse cigarettes.json:", e);
            }
        }

        const rolled = _checkRollover(now, false);
        hydrated = true;
        if (rolled) {
            _saveNow();
        }
    }

    function _saveNow() {
        if (!hydrated) {
            return;
        }
        const payload = {
            dateKey: dateKey || _localDateKey(new Date()),
            count: count,
            dailyCap: dailyCap,
            cooldownMin: cooldownMin,
            packSize: packSize,
            lastSmokeMs: lastSmokeMs,
            history: _normalizeHistory(history)
        };
        cigFile.setText(JSON.stringify(payload, null, 2));
    }

    // =========================================================================
    // LIFECYCLE, MOUNT-GATED 1s PACING TIMER & LIGHTWEIGHT 60s ROLLOVER
    // =========================================================================
    Component.onDestruction: {
        paceTimer.stop();
        rolloverTimer.stop();
    }

    // Ticks strictly while CigaretteIsland is mounted and open
    Timer {
        id: paceTimer
        interval: 1000
        repeat: true
        running: service.hydrated && service._activeViewers > 0 && service.lastSmokeMs > 0
        onTriggered: {
            const now = Date.now();
            service.nowMs = now;
            service._checkRollover(now, true);
        }
    }

    Timer {
        id: rolloverTimer
        interval: 60000
        repeat: true
        running: service.hydrated
        onTriggered: {
            const now = Date.now();
            service.nowMs = now;
            service._checkRollover(now, true);
        }
    }

    FileView {
        id: cigFile
        path: Quickshell.statePath("cigarettes.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            service._loadFromJsonText(cigFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Cigarettes] cigarettes.json load error:", FileViewError.toString(error));
            }
            const now = Date.now();
            service.nowMs = now;
            service.dateKey = service._localDateKey(new Date(now));
            service.hydrated = true;
            service._saveNow();
        }
    }
}
