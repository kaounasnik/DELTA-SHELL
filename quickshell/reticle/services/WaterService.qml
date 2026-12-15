pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: service

    // =========================================================================
    // PERSISTED HYDRATION STATE (~/.local/state/reticle/water.json)
    // =========================================================================
    property string dateKey: ""
    property int count: 0
    property int dailyGoal: 8
    property int glassMl: 250
    property int reminderIntervalMin: 60
    property real lastDrinkMs: 0
    property real snoozeUntilMs: 0
    property int streak: 0
    property var history: []

    property bool reminderDue: false
    property bool hydrated: false

    // Lightweight 60s clock anchor (zero heavy polling)
    property real _nowMs: Date.now()
    property real _sessionStartMs: Date.now()
    property real _lastHotTriggerTargetMs: 0

    readonly property var reminderOptions: [0, 45, 60, 90, 120]
    readonly property var _weekdayShort: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    // =========================================================================
    // DERIVED REACTIVE METRICS
    // =========================================================================
    readonly property real progress: dailyGoal > 0
        ? Math.max(0.0, Math.min(1.0, count / dailyGoal))
        : 0.0

    readonly property int totalMl: count * glassMl
    readonly property int goalMl: dailyGoal * glassMl

    readonly property string totalLitersText: (totalMl / 1000.0).toFixed(2) + " L"
    readonly property string goalLitersText: (goalMl / 1000.0).toFixed(2) + " L"

    readonly property string compactTotalLiters: _formatCompactLiters(totalMl)
    readonly property string compactGoalLiters: _formatCompactLiters(goalMl)

    readonly property real dueAtMs: {
        if (reminderIntervalMin <= 0) {
            return 0;
        }
        const anchor = lastDrinkMs > 0 ? lastDrinkMs : _sessionStartMs;
        return Math.max(anchor + reminderIntervalMin * 60000, snoozeUntilMs);
    }

    readonly property string lastDrinkAgoText: {
        const _tick = _nowMs;
        if (lastDrinkMs <= 0) {
            return "No drinks yet";
        }
        const diffSec = Math.max(0, Math.floor((_tick - lastDrinkMs) / 1000));
        if (diffSec < 60) {
            return "Just now";
        }
        const totalMin = Math.floor(diffSec / 60);
        if (totalMin < 60) {
            return totalMin + "m ago";
        }
        const hrs = Math.floor(totalMin / 60);
        const mins = totalMin % 60;
        return hrs + "h " + (mins < 10 ? "0" : "") + mins + "m ago";
    }

    readonly property string nextReminderText: {
        const _tick = _nowMs;
        if (reminderIntervalMin <= 0) {
            return "Reminder Off";
        }
        if (count >= dailyGoal) {
            return "Goal met";
        }
        if (reminderDue || (dueAtMs > 0 && _tick >= dueAtMs)) {
            return "Due now";
        }
        const remMin = Math.max(1, Math.ceil((dueAtMs - _tick) / 60000));
        if (remMin < 60) {
            return "Next in " + remMin + "m";
        }
        const hrs = Math.floor(remMin / 60);
        const mins = remMin % 60;
        return "Next in " + hrs + "h " + (mins < 10 ? "0" : "") + mins + "m";
    }

    // 7-day history series aligned to local calendar ending with today
    readonly property var sevenDaySeries: {
        const _k = dateKey;
        const _c = count;
        const _g = dailyGoal;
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
                goal: saved ? Math.max(4, Math.min(16, Math.round(Number(saved.goal) || _g))) : _g,
                isToday: false
            });
        }

        out.push({
            dateKey: _localDateKey(today),
            dayLabel: _weekdayShort[today.getDay()],
            count: _c,
            goal: _g,
            isToday: true
        });
        return out;
    }

    readonly property int metDaysCount: {
        let met = 0;
        const list = sevenDaySeries || [];
        for (let i = 0; i < list.length; ++i) {
            if (list[i].goal > 0 && list[i].count >= list[i].goal) {
                met += 1;
            }
        }
        return met;
    }

    // =========================================================================
    // PUBLIC METHODS
    // =========================================================================
    function addGlass() {
        const now = Date.now();
        _checkRollover(now, false);
        count = Math.min(32, count + 1);
        lastDrinkMs = now;
        snoozeUntilMs = 0;
        reminderDue = false;
        _lastHotTriggerTargetMs = 0;
        _nowMs = now;
        if (ShellState.hotIslandId === "water") {
            ShellState.clearHotIsland();
        }
        _saveNow();
    }

    function removeGlass() {
        const now = Date.now();
        _checkRollover(now, false);
        count = Math.max(0, count - 1);
        _nowMs = now;
        _evaluateReminder(now, false);
        _saveNow();
    }

    function setCount(n) {
        const now = Date.now();
        _checkRollover(now, false);
        const clamped = Math.max(0, Math.min(32, Math.round(Number(n) || 0)));
        const increased = clamped > count;
        count = clamped;
        if (increased) {
            lastDrinkMs = now;
            snoozeUntilMs = 0;
            reminderDue = false;
            _lastHotTriggerTargetMs = 0;
            if (ShellState.hotIslandId === "water") {
                ShellState.clearHotIsland();
            }
        }
        _nowMs = now;
        _evaluateReminder(now, false);
        _saveNow();
    }

    function setDailyGoal(n) {
        const clamped = Math.max(4, Math.min(16, Math.round(Number(n) || 8)));
        if (dailyGoal === clamped) {
            return;
        }
        dailyGoal = clamped;
        const now = Date.now();
        _nowMs = now;
        _evaluateReminder(now, false);
        _saveNow();
    }

    function setReminderInterval(min) {
        const parsed = Math.round(Number(min) || 0);
        const valid = reminderOptions.indexOf(parsed) !== -1 ? parsed : 60;
        if (reminderIntervalMin === valid) {
            return;
        }
        reminderIntervalMin = valid;
        _lastHotTriggerTargetMs = 0;
        if (valid === 0) {
            reminderDue = false;
            if (ShellState.hotIslandId === "water") {
                ShellState.clearHotIsland();
            }
        }
        const now = Date.now();
        _nowMs = now;
        _evaluateReminder(now, false);
        _saveNow();
    }

    function snoozeReminder(min) {
        const mins = Math.max(1, Math.round(Number(min) || 15));
        const now = Date.now();
        snoozeUntilMs = now + mins * 60000;
        reminderDue = false;
        _lastHotTriggerTargetMs = 0;
        _nowMs = now;
        if (ShellState.hotIslandId === "water") {
            ShellState.clearHotIsland();
        }
        _saveNow();
    }

    // =========================================================================
    // DATE, ROLLOVER & REMINDER ENGINE
    // =========================================================================
    function _formatCompactLiters(ml) {
        const liters = ml / 1000.0;
        if (Math.abs(liters - Math.round(liters)) < 0.001) {
            return liters.toFixed(1) + "L";
        }
        const two = liters.toFixed(2);
        return (two.endsWith("0") ? liters.toFixed(1) : two) + "L";
    }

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

    function _daysBetweenKeys(oldKey, newKey) {
        const a = _parseDateKey(oldKey);
        const b = _parseDateKey(newKey);
        const utcA = Date.UTC(a.getFullYear(), a.getMonth(), a.getDate());
        const utcB = Date.UTC(b.getFullYear(), b.getMonth(), b.getDate());
        return Math.round((utcB - utcA) / 86400000);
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
                goal: Math.max(4, Math.min(16, Math.round(Number(item.goal) || dailyGoal)))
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

    function _checkRollover(nowMs, shouldSave) {
        const todayKey = _localDateKey(new Date(nowMs));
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

        const diffDays = _daysBetweenKeys(dateKey, todayKey);
        const nextHist = Array.isArray(history) ? history.slice() : [];
        nextHist.push({
            dateKey: dateKey,
            dayLabel: _dayLabelForKey(dateKey),
            count: count,
            goal: dailyGoal
        });
        history = _normalizeHistory(nextHist);

        if (diffDays === 1 && count >= dailyGoal) {
            streak = Math.max(0, streak) + 1;
        } else {
            streak = 0;
        }

        dateKey = todayKey;
        count = 0;
        snoozeUntilMs = 0;
        reminderDue = false;
        _lastHotTriggerTargetMs = 0;

        if (shouldSave) {
            _saveNow();
        }
        return true;
    }

    function _evaluateReminder(nowMs, allowHotTrigger) {
        if (reminderIntervalMin <= 0 || count >= dailyGoal) {
            reminderDue = false;
            return;
        }
        const targetMs = dueAtMs;
        if (targetMs > 0 && nowMs >= targetMs) {
            reminderDue = true;
            if (allowHotTrigger && _lastHotTriggerTargetMs !== targetMs) {
                const triggered = ShellState.triggerHotIsland("water", 4500);
                if (triggered) {
                    _lastHotTriggerTargetMs = targetMs;
                }
            }
        } else {
            reminderDue = false;
        }
    }

    function _tick60s() {
        const now = Date.now();
        _nowMs = now;
        _checkRollover(now, true);
        _evaluateReminder(now, true);
    }

    // =========================================================================
    // PERSISTENCE
    // =========================================================================
    function _loadFromJsonText(rawText) {
        const text = String(rawText || "").trim();
        const now = Date.now();
        _nowMs = now;

        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object") {
                    dateKey = typeof parsed.dateKey === "string" ? parsed.dateKey.trim() : "";
                    count = Math.max(0, Math.min(32, Math.round(Number(parsed.count) || 0)));
                    dailyGoal = Math.max(4, Math.min(16, Math.round(Number(parsed.dailyGoal) || 8)));
                    glassMl = Math.max(100, Math.min(1000, Math.round(Number(parsed.glassMl) || 250)));
                    const parsedInt = Math.round(Number(parsed.reminderIntervalMin));
                    reminderIntervalMin = reminderOptions.indexOf(parsedInt) !== -1 ? parsedInt : 60;
                    lastDrinkMs = Math.max(0, Number(parsed.lastDrinkMs) || 0);
                    snoozeUntilMs = Math.max(0, Number(parsed.snoozeUntilMs) || 0);
                    streak = Math.max(0, Math.round(Number(parsed.streak) || 0));
                    history = _normalizeHistory(parsed.history);
                }
            } catch (e) {
                console.warn("[Reticle:Water] Failed to parse water.json:", e);
            }
        }

        const rolled = _checkRollover(now, false);
        hydrated = true;
        if (rolled) {
            _saveNow();
        }
        _evaluateReminder(now, true);
    }

    function _saveNow() {
        if (!hydrated) {
            return;
        }
        const payload = {
            dateKey: dateKey || _localDateKey(new Date()),
            count: count,
            dailyGoal: dailyGoal,
            glassMl: glassMl,
            reminderIntervalMin: reminderIntervalMin,
            lastDrinkMs: lastDrinkMs,
            snoozeUntilMs: snoozeUntilMs,
            streak: streak,
            history: _normalizeHistory(history)
        };
        waterFile.setText(JSON.stringify(payload, null, 2));
    }

    // =========================================================================
    // LIFECYCLE, LIGHTWEIGHT 60s TIMER & FILEVIEW
    // =========================================================================
    Component.onDestruction: {
        minuteTimer.stop();
    }

    Timer {
        id: minuteTimer
        interval: 60000
        repeat: true
        running: service.hydrated
        onTriggered: service._tick60s()
    }

    FileView {
        id: waterFile
        path: Quickshell.statePath("water.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            service._loadFromJsonText(waterFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Water] water.json load error:", FileViewError.toString(error));
            }
            const now = Date.now();
            service._nowMs = now;
            service.dateKey = service._localDateKey(new Date(now));
            service.hydrated = true;
            service._saveNow();
            service._evaluateReminder(now, false);
        }
    }
}
