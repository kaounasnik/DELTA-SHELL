pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../core"

Singleton {
    id: service

    // =========================================================================
    // PUBLIC REACTIVE STATE (ZERO POLLING — EVENT-DRIVEN HYPRLAND TRACKING)
    // =========================================================================
    property int dataRevision: 0
    property string currentApp: ""
    property bool hydrated: false

    // Internal storage:
    //   _daily:  { "YYYY-MM-DD":    { "<AppName>": seconds } } (retained 180 days)
    //   _hourly: { "YYYY-MM-DDTHH": { "<AppName>": seconds } } (rolling last 24h)
    property var _daily: ({})
    property var _hourly: ({})
    property real _lastSwitchMs: 0
    property bool _dirty: false

    readonly property int dailyRetentionDays: 180
    readonly property int hourlyRetentionHours: 24
    readonly property int maxSingleFlushSec: 300

    readonly property var _dayLabels: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    readonly property var _monthLabels: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    readonly property var _appNameMap: ({
        "obsidian": "Obsidian",
        "firefox": "Firefox",
        "firefox-developer-edition": "Firefox",
        "firefox-nightly": "Firefox",
        "org.mozilla.firefox": "Firefox",
        "librewolf": "LibreWolf",
        "zen": "Zen",
        "zen-browser": "Zen",
        "floorp": "Floorp",
        "chromium": "Chromium",
        "google-chrome": "Chrome",
        "google-chrome-stable": "Chrome",
        "brave-browser": "Brave",
        "vivaldi-stable": "Vivaldi",
        "opera": "Opera",
        "code": "VS Code",
        "code-oss": "VS Code",
        "code-url-handler": "VS Code",
        "vscodium": "VSCodium",
        "codium": "VSCodium",
        "dev.zed.zed": "Zed",
        "zed": "Zed",
        "antigravity": "Antigravity",
        "cursor": "Cursor",
        "windsurf": "Windsurf",
        "kitty": "Terminal",
        "alacritty": "Terminal",
        "foot": "Terminal",
        "wezterm": "Terminal",
        "org.wezfurlong.wezterm": "Terminal",
        "ghostty": "Terminal",
        "com.mitchellh.ghostty": "Terminal",
        "konsole": "Terminal",
        "gnome-terminal": "Terminal",
        "org.gnome.console": "Terminal",
        "spotify": "Spotify",
        "com.spotify.client": "Spotify",
        "discord": "Discord",
        "vesktop": "Discord",
        "armcord": "Discord",
        "webcord": "Discord",
        "slack": "Slack",
        "telegramdesktop": "Telegram",
        "org.telegram.desktop": "Telegram",
        "signal": "Signal",
        "element": "Element",
        "thunar": "Files",
        "nautilus": "Files",
        "org.gnome.nautilus": "Files",
        "dolphin": "Files",
        "org.kde.dolphin": "Files",
        "pcmanfm": "Files",
        "nemo": "Files",
        "gimp": "GIMP",
        "gimp-2.10": "GIMP",
        "gimp-3.0": "GIMP",
        "blender": "Blender",
        "inkscape": "Inkscape",
        "org.inkscape.inkscape": "Inkscape",
        "krita": "Krita",
        "obs": "OBS",
        "com.obsproject.studio": "OBS",
        "kdenlive": "Kdenlive",
        "vlc": "VLC",
        "mpv": "mpv",
        "steam": "Steam",
        "lutris": "Lutris",
        "neovide": "Neovide",
        "emacs": "Emacs",
        "jetbrains-idea": "IntelliJ",
        "jetbrains-idea-ce": "IntelliJ",
        "jetbrains-pycharm": "PyCharm",
        "jetbrains-clion": "CLion",
        "jetbrains-webstorm": "WebStorm",
        "jetbrains-rustrover": "RustRover",
        "libreoffice-writer": "Writer",
        "libreoffice-calc": "Calc",
        "libreoffice-impress": "Impress",
        "notion": "Notion",
        "figma-linux": "Figma",
        "postman": "Postman",
        "insomnia": "Insomnia",
        "thunderbird": "Thunderbird",
        "org.mozilla.thunderbird": "Thunderbird"
    })

    // Sorted list of all tracked apps (most total focus time first)
    readonly property var trackedApps: {
        const _rev = dataRevision;
        const totals = ({});

        const dailyMap = _daily || ({});
        const dayKeys = Object.keys(dailyMap);
        for (let i = 0; i < dayKeys.length; ++i) {
            const apps = dailyMap[dayKeys[i]];
            if (!apps || typeof apps !== "object") {
                continue;
            }
            const names = Object.keys(apps);
            for (let j = 0; j < names.length; ++j) {
                const name = names[j];
                const sec = Number(apps[name]) || 0;
                if (sec > 0) {
                    totals[name] = (totals[name] || 0) + sec;
                }
            }
        }

        if (currentApp.length > 0 && totals[currentApp] === undefined) {
            totals[currentApp] = 0;
        }

        const list = Object.keys(totals);
        list.sort((a, b) => {
            const diff = (totals[b] || 0) - (totals[a] || 0);
            if (diff !== 0) {
                return diff;
            }
            return a.localeCompare(b, undefined, { sensitivity: "base" });
        });
        return list;
    }

    // Effective app shown by the Productivity Grid (persisted in Settings.selectedGridApp)
    readonly property string selectedGridApp: {
        const _rev = dataRevision;
        const saved = (Settings.selectedGridApp || "").trim();
        if (saved.length > 0) {
            return saved;
        }
        if (trackedApps.length > 0) {
            return trackedApps[0];
        }
        return currentApp;
    }

    // Rolling last-24h Spider Web Chart dataset: exact 6 vertices (Top 5 apps + "Other")
    readonly property var spiderChartData: {
        const _rev = dataRevision;
        const totals = _rolling24hAppTotals();
        const entries = [];
        const names = Object.keys(totals);
        for (let i = 0; i < names.length; ++i) {
            const sec = Math.floor(Number(totals[names[i]]) || 0);
            if (sec > 0) {
                entries.push({ label: names[i], seconds: sec });
            }
        }

        entries.sort((a, b) => {
            if (b.seconds !== a.seconds) {
                return b.seconds - a.seconds;
            }
            return a.label.localeCompare(b.label, undefined, { sensitivity: "base" });
        });

        const top5 = entries.slice(0, 5);
        let otherSec = 0;
        for (let k = 5; k < entries.length; ++k) {
            otherSec += entries[k].seconds;
        }

        const rawAxes = [];
        for (let idx = 0; idx < 5; ++idx) {
            if (idx < top5.length) {
                rawAxes.push({
                    label: top5[idx].label,
                    seconds: top5[idx].seconds,
                    isPlaceholder: false
                });
            } else {
                rawAxes.push({
                    label: "--",
                    seconds: 0,
                    isPlaceholder: true
                });
            }
        }
        rawAxes.push({
            label: "Other",
            seconds: otherSec,
            isPlaceholder: false
        });

        let maxSec = 0;
        for (let m = 0; m < rawAxes.length; ++m) {
            if (rawAxes[m].seconds > maxSec) {
                maxSec = rawAxes[m].seconds;
            }
        }

        const result = [];
        for (let n = 0; n < rawAxes.length; ++n) {
            const item = rawAxes[n];
            let norm = 0.0;
            if (maxSec > 0 && item.seconds > 0) {
                // Keep small nonzero apps subtly visible off-center while scaling peak to 1.0
                norm = Math.max(0.14, Math.min(1.0, item.seconds / maxSec));
            }
            result.push({
                label: item.label,
                seconds: item.seconds,
                normalized: norm,
                isPlaceholder: item.isPlaceholder
            });
        }
        return result;
    }

    readonly property int spiderTotal24hSeconds: {
        const _rev = dataRevision;
        const totals = _rolling24hAppTotals();
        const names = Object.keys(totals);
        let sum = 0;
        for (let i = 0; i < names.length; ++i) {
            sum += Math.floor(Number(totals[names[i]]) || 0);
        }
        return sum;
    }

    // =========================================================================
    // DATE, FORMATTING & NORMALIZATION HELPERS
    // =========================================================================
    function pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function dayKeyFromDate(d) {
        return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
    }

    function hourKeyFromDate(d) {
        return dayKeyFromDate(d) + "T" + pad2(d.getHours());
    }

    function formatDisplayDate(d) {
        return _monthLabels[d.getMonth()] + " " + d.getDate();
    }

    function formatDuration(totalSeconds) {
        const s = Math.max(0, Math.floor(Number(totalSeconds) || 0));
        if (s === 0) {
            return "0m";
        }
        if (s < 60) {
            return s + "s";
        }
        const totalMin = Math.floor(s / 60);
        if (totalMin < 60) {
            return totalMin + "m";
        }
        const hh = Math.floor(totalMin / 60);
        const mm = totalMin % 60;
        return mm > 0 ? (hh + "h " + mm + "m") : (hh + "h");
    }

    function normalizeAppName(rawClass) {
        const trimmed = String(rawClass || "").trim();
        if (trimmed.length === 0) {
            return "";
        }

        const lower = trimmed.toLowerCase();
        // Exclude Reticle Shell / Quickshell's own detached island windows from focus statistics
        if (lower === "quickshell"
            || lower === "org.quickshell"
            || lower === "dev.noctalia.noctalia-qs"
            || lower === "noctalia-qs") {
            return "";
        }
        if (_appNameMap[lower] !== undefined) {
            return _appNameMap[lower];
        }

        // Prefix/substring fallback for common browser & IDE variants
        if (lower.indexOf("firefox") !== -1) return "Firefox";
        if (lower.indexOf("obsidian") !== -1) return "Obsidian";
        if (lower.indexOf("antigravity") !== -1) return "Antigravity";
        if (lower.indexOf("jetbrains-") === 0) {
            const jb = lower.slice("jetbrains-".length);
            if (jb.length > 0) {
                return jb.charAt(0).toUpperCase() + jb.slice(1);
            }
        }

        // Strip reverse-DNS prefixes (e.g. org.gnome.Calculator -> Calculator)
        let cleaned = trimmed;
        if (cleaned.indexOf(".") !== -1) {
            const segments = cleaned.split(".");
            const tail = segments[segments.length - 1].trim();
            if (tail.length > 0) {
                cleaned = tail;
            }
        }

        const words = cleaned.replace(/[-_]+/g, " ").trim().split(/\s+/);
        const titled = [];
        for (let i = 0; i < words.length; ++i) {
            const w = words[i];
            if (w.length === 0) {
                continue;
            }
            titled.push(w.charAt(0).toUpperCase() + w.slice(1));
        }
        return titled.join(" ");
    }

    function setSelectedGridApp(appName) {
        Settings.setSelectedGridApp(appName);
    }

    function totalSecondsForApp(appName) {
        const _rev = dataRevision;
        const target = String(appName || "").trim();
        if (target.length === 0) {
            return 0;
        }
        const dailyMap = _daily || ({});
        const dayKeys = Object.keys(dailyMap);
        let sum = 0;
        for (let i = 0; i < dayKeys.length; ++i) {
            const apps = dailyMap[dayKeys[i]];
            if (apps && apps[target] !== undefined) {
                sum += Math.floor(Number(apps[target]) || 0);
            }
        }
        return sum;
    }

    function todaySecondsForApp(appName) {
        const _rev = dataRevision;
        const target = String(appName || "").trim();
        if (target.length === 0) {
            return 0;
        }
        const todayKey = dayKeyFromDate(new Date());
        const bucket = _daily ? _daily[todayKey] : null;
        return (bucket && bucket[target] !== undefined) ? Math.floor(Number(bucket[target]) || 0) : 0;
    }

    // Smooth opacity curve [0.0 .. 1.0] with a visible floor for light sessions and peak at >= 2h (or relative max)
    function _computeCellMetrics(seconds, refPeakSec) {
        const sec = Math.max(0, Math.floor(Number(seconds) || 0));
        if (sec <= 0) {
            return { level: 0, opacity: 0.0 };
        }

        const peak = Math.max(1800, refPeakSec);
        const ratio = Math.min(1.0, sec / peak);
        const curved = Math.sqrt(ratio);
        const opacity = Math.max(0.28, Math.min(1.0, 0.28 + 0.72 * curved));

        let level = 1;
        if (curved >= 0.78) {
            level = 4;
        } else if (curved >= 0.54) {
            level = 3;
        } else if (curved >= 0.30) {
            level = 2;
        }
        return { level: level, opacity: opacity };
    }

    function _rolling24hAppTotals() {
        const now = new Date();
        const validKeys = ({});
        for (let h = 0; h < hourlyRetentionHours; ++h) {
            const dt = new Date(now.getTime() - h * 3600000);
            validKeys[hourKeyFromDate(dt)] = true;
        }

        const totals = ({});
        const hourlyMap = _hourly || ({});
        const keys = Object.keys(validKeys);
        for (let i = 0; i < keys.length; ++i) {
            const bucket = hourlyMap[keys[i]];
            if (!bucket || typeof bucket !== "object") {
                continue;
            }
            const names = Object.keys(bucket);
            for (let j = 0; j < names.length; ++j) {
                const name = names[j];
                const sec = Math.floor(Number(bucket[name]) || 0);
                if (sec > 0) {
                    totals[name] = (totals[name] || 0) + sec;
                }
            }
        }
        return totals;
    }

    // =========================================================================
    // COMPUTED GRID DATA APIs (WEEKLY & MULTI-MONTH GITHUB MATRIX)
    // =========================================================================
    function weekGridData(appName) {
        const _rev = dataRevision;
        const target = String(appName || selectedGridApp || "").trim();
        const now = new Date();
        const todayMidnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        const todayKey = dayKeyFromDate(todayMidnight);

        // Monday = 0 .. Sunday = 6
        const mondayOffset = (todayMidnight.getDay() + 6) % 7;
        const weekMonday = new Date(todayMidnight.getFullYear(), todayMidnight.getMonth(), todayMidnight.getDate() - mondayOffset);

        const rawDays = [];
        let maxSec = 0;
        for (let i = 0; i < 7; ++i) {
            const d = new Date(weekMonday.getFullYear(), weekMonday.getMonth(), weekMonday.getDate() + i);
            const key = dayKeyFromDate(d);
            const isFuture = d.getTime() > todayMidnight.getTime();
            const bucket = (!isFuture && _daily) ? _daily[key] : null;
            const sec = (target.length > 0 && bucket && bucket[target] !== undefined)
                ? Math.floor(Number(bucket[target]) || 0)
                : 0;
            if (sec > maxSec) {
                maxSec = sec;
            }
            rawDays.push({
                dayLabel: _dayLabels[i],
                dateKey: key,
                displayDate: formatDisplayDate(d),
                seconds: sec,
                isToday: key === todayKey,
                isFuture: isFuture
            });
        }

        const refPeak = Math.max(7200, maxSec);
        const result = [];
        for (let j = 0; j < rawDays.length; ++j) {
            const entry = rawDays[j];
            const m = _computeCellMetrics(entry.seconds, refPeak);
            result.push({
                dayLabel: entry.dayLabel,
                dateKey: entry.dateKey,
                displayDate: entry.displayDate,
                seconds: entry.seconds,
                opacityLevel: m.opacity,
                level: m.level,
                isToday: entry.isToday,
                isFuture: entry.isFuture
            });
        }
        return result;
    }

    function monthsGridData(appName, weekCount) {
        const _rev = dataRevision;
        const target = String(appName || selectedGridApp || "").trim();
        const cols = (typeof weekCount === "number" && weekCount >= 8) ? Math.floor(weekCount) : 25;

        const now = new Date();
        const todayMidnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        const todayKey = dayKeyFromDate(todayMidnight);

        const mondayOffset = (todayMidnight.getDay() + 6) % 7;
        const currentMonday = new Date(todayMidnight.getFullYear(), todayMidnight.getMonth(), todayMidnight.getDate() - mondayOffset);
        const startMonday = new Date(currentMonday.getFullYear(), currentMonday.getMonth(), currentMonday.getDate() - (cols - 1) * 7);

        const rawWeeks = [];
        const monthMarkers = [];
        let lastMonth = -1;
        let maxSec = 0;
        let totalSec = 0;
        let activeDays = 0;

        for (let w = 0; w < cols; ++w) {
            const days = [];
            let weekStartMonth = -1;

            for (let r = 0; r < 7; ++r) {
                const d = new Date(startMonday.getFullYear(), startMonday.getMonth(), startMonday.getDate() + w * 7 + r);
                const key = dayKeyFromDate(d);
                const isFuture = d.getTime() > todayMidnight.getTime();
                const bucket = (!isFuture && _daily) ? _daily[key] : null;
                const sec = (target.length > 0 && bucket && bucket[target] !== undefined)
                    ? Math.floor(Number(bucket[target]) || 0)
                    : 0;

                if (r === 0) {
                    weekStartMonth = d.getMonth();
                }
                if (sec > 0) {
                    totalSec += sec;
                    activeDays += 1;
                    if (sec > maxSec) {
                        maxSec = sec;
                    }
                }

                days.push({
                    dateKey: key,
                    displayDate: formatDisplayDate(d),
                    dayLabel: _dayLabels[r],
                    seconds: sec,
                    isToday: key === todayKey,
                    isFuture: isFuture
                });
            }

            if (weekStartMonth !== lastMonth) {
                // Skip colliding label if the previous marker was placed fewer than 3 columns ago
                if (monthMarkers.length === 0 || (w - monthMarkers[monthMarkers.length - 1].colIndex) >= 3) {
                    monthMarkers.push({
                        colIndex: w,
                        label: _monthLabels[weekStartMonth]
                    });
                } else if (monthMarkers.length === 1 && monthMarkers[0].colIndex === 0 && w <= 2) {
                    // Prefer the incoming full month label over a tiny partial first column
                    monthMarkers[0] = {
                        colIndex: w,
                        label: _monthLabels[weekStartMonth]
                    };
                }
                lastMonth = weekStartMonth;
            }

            rawWeeks.push(days);
        }

        const refPeak = Math.max(7200, maxSec);
        const weeks = [];
        for (let c = 0; c < rawWeeks.length; ++c) {
            const colDays = rawWeeks[c];
            const mapped = [];
            for (let row = 0; row < colDays.length; ++row) {
                const cell = colDays[row];
                const m = _computeCellMetrics(cell.seconds, refPeak);
                mapped.push({
                    dateKey: cell.dateKey,
                    displayDate: cell.displayDate,
                    dayLabel: cell.dayLabel,
                    seconds: cell.seconds,
                    level: m.level,
                    opacity: m.opacity,
                    isToday: cell.isToday,
                    isFuture: cell.isFuture
                });
            }
            weeks.push(mapped);
        }

        return {
            weeks: weeks,
            monthMarkers: monthMarkers,
            totalSeconds: totalSec,
            activeDays: activeDays
        };
    }

    // =========================================================================
    // EVENT-DRIVEN TIME ACCOUNTING & PRUNING
    // =========================================================================
    function _creditToBucket(mapObj, key, appName, sec) {
        if (!mapObj[key] || typeof mapObj[key] !== "object") {
            mapObj[key] = ({});
        }
        mapObj[key][appName] = (Math.floor(Number(mapObj[key][appName]) || 0)) + sec;
    }

    function _pruneBuckets(nowMs) {
        const now = new Date(nowMs);

        // Retain last 180 calendar days in _daily
        const dayCutoff = new Date(now.getFullYear(), now.getMonth(), now.getDate() - (dailyRetentionDays - 1));
        const dayCutoffKey = dayKeyFromDate(dayCutoff);
        const dailyKeys = Object.keys(_daily);
        for (let i = 0; i < dailyKeys.length; ++i) {
            if (dailyKeys[i] < dayCutoffKey) {
                delete _daily[dailyKeys[i]];
            }
        }

        // Retain rolling last 24 hourly buckets in _hourly
        const validHours = ({});
        for (let h = 0; h < hourlyRetentionHours; ++h) {
            const dt = new Date(nowMs - h * 3600000);
            validHours[hourKeyFromDate(dt)] = true;
        }
        const hourlyKeys = Object.keys(_hourly);
        for (let j = 0; j < hourlyKeys.length; ++j) {
            if (!validHours[hourlyKeys[j]]) {
                delete _hourly[hourlyKeys[j]];
            }
        }
    }

    function flushElapsed(nowMs, resetSubSecond) {
        const now = (typeof nowMs === "number" && nowMs > 0) ? nowMs : Date.now();
        if (ShellState.screenLocked) {
            _lastSwitchMs = 0;
            return;
        }
        if (currentApp.length === 0 || _lastSwitchMs <= 0) {
            _lastSwitchMs = now;
            return;
        }

        const rawDeltaSec = Math.floor((now - _lastSwitchMs) / 1000);
        if (rawDeltaSec <= 0) {
            if (resetSubSecond) {
                _lastSwitchMs = now;
            }
            return;
        }

        // Guard against lid-suspend clock jumps inflating focus time
        const deltaSec = rawDeltaSec > maxSingleFlushSec ? 60 : rawDeltaSec;
        const startMs = now - deltaSec * 1000;
        const startDate = new Date(startMs);
        const endDate = new Date(now);
        const startHourKey = hourKeyFromDate(startDate);
        const endHourKey = hourKeyFromDate(endDate);

        if (startHourKey === endHourKey) {
            _creditToBucket(_daily, dayKeyFromDate(endDate), currentApp, deltaSec);
            _creditToBucket(_hourly, endHourKey, currentApp, deltaSec);
        } else {
            // Split cleanly across hour / midnight boundary
            const boundaryMs = new Date(
                endDate.getFullYear(),
                endDate.getMonth(),
                endDate.getDate(),
                endDate.getHours(),
                0, 0, 0
            ).getTime();
            const firstPart = Math.max(0, Math.min(deltaSec, Math.floor((boundaryMs - startMs) / 1000)));
            const secondPart = Math.max(0, deltaSec - firstPart);
            if (firstPart > 0) {
                _creditToBucket(_daily, dayKeyFromDate(startDate), currentApp, firstPart);
                _creditToBucket(_hourly, startHourKey, currentApp, firstPart);
            }
            if (secondPart > 0) {
                _creditToBucket(_daily, dayKeyFromDate(endDate), currentApp, secondPart);
                _creditToBucket(_hourly, endHourKey, currentApp, secondPart);
            }
        }

        _lastSwitchMs = resetSubSecond ? now : (_lastSwitchMs + rawDeltaSec * 1000);
        _pruneBuckets(now);
        _dirty = true;
        dataRevision += 1;

        if (hydrated) {
            saveDebounceTimer.restart();
        }
    }

    function _switchFocusedClass(rawClass) {
        const now = Date.now();
        const nextApp = normalizeAppName(rawClass);
        if (nextApp === currentApp) {
            if (!ShellState.screenLocked && _lastSwitchMs <= 0 && nextApp.length > 0) {
                _lastSwitchMs = now;
            }
            return;
        }

        flushElapsed(now, true);
        currentApp = nextApp;
        _lastSwitchMs = (!ShellState.screenLocked && nextApp.length > 0) ? now : 0;
        dataRevision += 1;
    }

    function _queryActiveWindow() {
        if (activeWinProc.running) {
            return;
        }
        activeWinProc.command = ["hyprctl", "-j", "activewindow"];
        activeWinProc.running = true;
    }

    function _parseActiveWindowJson(rawText) {
        const text = String(rawText || "").trim();
        if (text.length === 0 || text === "{}") {
            _switchFocusedClass("");
            return;
        }
        try {
            const parsed = JSON.parse(text);
            const cls = (parsed && typeof parsed.class === "string" && parsed.class.trim().length > 0)
                ? parsed.class
                : ((parsed && typeof parsed.initialClass === "string") ? parsed.initialClass : "");
            _switchFocusedClass(cls);
        } catch (e) {
            console.warn("[Reticle:Productivity] Failed to parse hyprctl activewindow:", e);
        }
    }

    // =========================================================================
    // PERSISTENCE (~/.local/state/reticle/productivity.json)
    // =========================================================================
    function _mergeLoadedBuckets(targetMap, sourceMap) {
        if (!sourceMap || typeof sourceMap !== "object") {
            return;
        }
        const keys = Object.keys(sourceMap);
        for (let i = 0; i < keys.length; ++i) {
            const bucketKey = keys[i];
            const srcBucket = sourceMap[bucketKey];
            if (!srcBucket || typeof srcBucket !== "object") {
                continue;
            }
            if (!targetMap[bucketKey] || typeof targetMap[bucketKey] !== "object") {
                targetMap[bucketKey] = ({});
            }
            const apps = Object.keys(srcBucket);
            for (let j = 0; j < apps.length; ++j) {
                const app = apps[j];
                const sec = Math.floor(Number(srcBucket[app]) || 0);
                if (sec > 0) {
                    targetMap[bucketKey][app] = (Math.floor(Number(targetMap[bucketKey][app]) || 0)) + sec;
                }
            }
        }
    }

    function _loadFromJsonText(rawText) {
        const text = String(rawText || "").trim();
        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                const mergedDaily = ({});
                const mergedHourly = ({});
                if (parsed && typeof parsed === "object") {
                    _mergeLoadedBuckets(mergedDaily, parsed.daily);
                    _mergeLoadedBuckets(mergedHourly, parsed.hourly);
                }
                // Preserve any focus seconds already accumulated before FileView finished loading
                _mergeLoadedBuckets(mergedDaily, _daily);
                _mergeLoadedBuckets(mergedHourly, _hourly);
                _daily = mergedDaily;
                _hourly = mergedHourly;
            } catch (e) {
                console.warn("[Reticle:Productivity] Failed to parse productivity.json:", e);
            }
        }

        _pruneBuckets(Date.now());
        hydrated = true;
        dataRevision += 1;

        if (_dirty) {
            saveDebounceTimer.restart();
        }
    }

    function saveNow() {
        if (!hydrated) {
            return;
        }
        saveDebounceTimer.stop();
        _pruneBuckets(Date.now());
        const payload = {
            version: 1,
            updatedAt: new Date().toISOString(),
            daily: _daily || ({}),
            hourly: _hourly || ({})
        };
        _dirty = false;
        prodFile.setText(JSON.stringify(payload, null, 2));
    }

    // =========================================================================
    // LIFECYCLE, HYPRLAND CONNECTIONS & LIGHTWEIGHT 60s CHECKPOINT
    // =========================================================================
    Component.onCompleted: {
        _queryActiveWindow();
    }

    Component.onDestruction: {
        checkpointTimer.stop();
        saveDebounceTimer.stop();
        activeWinProc.running = false;
        flushElapsed(Date.now(), true);
        if (_dirty) {
            saveNow();
        }
    }

    Timer {
        id: checkpointTimer
        interval: 60000
        repeat: true
        running: !ShellState.screenLocked && service.currentApp.length > 0
        onTriggered: service.flushElapsed(Date.now(), false)
    }

    Timer {
        id: saveDebounceTimer
        interval: 1500
        repeat: false
        onTriggered: service.saveNow()
    }

    Connections {
        target: ShellState
        function onScreenLockedChanged() {
            if (ShellState.screenLocked) {
                service.flushElapsed(Date.now(), true);
                service._lastSwitchMs = 0;
                if (service._dirty) {
                    service.saveNow();
                }
            } else {
                service._lastSwitchMs = service.currentApp.length > 0 ? Date.now() : 0;
                service._queryActiveWindow();
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? event.name : "";
            if (name === "activewindow") {
                const raw = event ? String(event.data || "") : "";
                const commaIdx = raw.indexOf(",");
                const cls = (commaIdx >= 0 ? raw.slice(0, commaIdx) : raw).trim();
                service._switchFocusedClass(cls);
                return;
            }
            if (name === "activewindowv2") {
                const addr = event ? String(event.data || "").trim() : "";
                if (addr.length === 0 || addr === "0" || addr === "0x0") {
                    service._switchFocusedClass("");
                } else if (service.currentApp.length === 0) {
                    service._queryActiveWindow();
                }
                return;
            }
            if (name === "focusedmon" || name === "focusedmonv2") {
                service._queryActiveWindow();
            }
        }
    }

    Process {
        id: activeWinProc
        stdout: StdioCollector {
            id: activeWinStdout
            onStreamFinished: service._parseActiveWindowJson(activeWinStdout.text)
        }
    }

    FileView {
        id: prodFile
        path: Quickshell.statePath("productivity.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            service._loadFromJsonText(prodFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Productivity] productivity.json load error:", FileViewError.toString(error));
            }
            service.hydrated = true;
            service.saveNow();
        }
    }
}
