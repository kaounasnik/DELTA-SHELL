pragma Singleton

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: service

    // =========================================================================
    // PERSISTED POMODORO STATE (~/.local/state/reticle/pomodoro.json)
    // =========================================================================
    property int focusMin: 25
    property int shortBreakMin: 5
    property int longBreakMin: 15
    property int sessionsPerCycle: 4
    property bool autoStartNext: false
    property bool soundEnabled: true
    property string dateKey: ""
    property int completedToday: 0

    // =========================================================================
    // LIVE SESSION STATE
    // =========================================================================
    property string phase: "focus" // "focus" | "shortBreak" | "longBreak"
    property bool running: false
    property int totalSec: 25 * 60
    property int remainingSec: 25 * 60
    property int cycleIndex: 0 // 0 .. sessionsPerCycle - 1
    property bool hydrated: false

    // Wall-clock deadline tracking (zero drift under CPU load, 0% CPU when paused)
    property real _endTimestampMs: 0
    property real _pausedRemainingMs: 0

    // Lazy completion chime resources (0 PipeWire streams until first completion)
    property bool _chimeFilesReady: false
    property bool _chimePendingPlay: false
    property var _chimeObj: null

    readonly property string _sfxCacheDir: {
        const home = Quickshell.env("HOME") || "";
        return home + "/.cache/reticle/sfx";
    }
    readonly property string _generatorScriptPath: {
        const raw = Qt.resolvedUrl("../scripts/gen_game_sfx.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    // =========================================================================
    // DERIVED REACTIVE PROPERTIES
    // =========================================================================
    readonly property string phaseLabel: {
        if (phase === "shortBreak") return "Short Break";
        if (phase === "longBreak") return "Long Break";
        return "Focus";
    }

    readonly property color phaseAccent: {
        if (phase === "shortBreak") return "#30D158";
        if (phase === "longBreak") return "#5AC8FA";
        return "#FF3B30";
    }

    readonly property real progress: totalSec > 0
        ? Math.max(0.0, Math.min(1.0, (totalSec - remainingSec) / totalSec))
        : 0.0

    readonly property string formattedTime: {
        const clamped = Math.max(0, Math.floor(remainingSec));
        const mins = Math.floor(clamped / 60);
        const secs = clamped % 60;
        return _pad2(mins) + ":" + _pad2(secs);
    }

    // Number of white session dots: completed + active focus session
    readonly property int litDotsCount: {
        if (phase === "longBreak") {
            return sessionsPerCycle;
        }
        if (phase === "shortBreak") {
            return Math.max(0, Math.min(sessionsPerCycle, cycleIndex));
        }
        return Math.max(1, Math.min(sessionsPerCycle, cycleIndex + 1));
    }

    // =========================================================================
    // PUBLIC CONTROLS
    // =========================================================================
    function toggle() {
        if (running) {
            pause();
        } else {
            start();
        }
    }

    function start() {
        const now = Date.now();
        _checkRollover(now, true);
        if (running) {
            return;
        }
        if (remainingSec <= 0) {
            const dur = _durationSecForPhase(phase);
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
        const remMs = _pausedRemainingMs > 0 ? _pausedRemainingMs : (remainingSec * 1000);
        _endTimestampMs = now + remMs;
        _pausedRemainingMs = 0;
        running = true;
    }

    function pause() {
        if (!running) {
            return;
        }
        const remMs = Math.max(0, _endTimestampMs - Date.now());
        _pausedRemainingMs = remMs;
        remainingSec = Math.max(0, Math.ceil(remMs / 1000));
        running = false;
    }

    function reset() {
        running = false;
        _endTimestampMs = 0;
        _pausedRemainingMs = 0;
        const dur = _durationSecForPhase(phase);
        totalSec = dur;
        remainingSec = dur;
    }

    function skipPhase() {
        running = false;
        _endTimestampMs = 0;
        _pausedRemainingMs = 0;
        _advancePhase(false);
    }

    function setPhase(nextPhase) {
        const normalized = _normalizePhase(nextPhase);
        running = false;
        _endTimestampMs = 0;
        _pausedRemainingMs = 0;
        phase = normalized;
        const dur = _durationSecForPhase(normalized);
        totalSec = dur;
        remainingSec = dur;
    }

    function applyPreset(focus, shortB, longB) {
        const nextFocus = _clampInt(focus, 1, 120, 25);
        const nextShort = _clampInt(shortB, 1, 60, 5);
        const nextLong = _clampInt(longB, 1, 60, 15);
        focusMin = nextFocus;
        shortBreakMin = nextShort;
        longBreakMin = nextLong;

        if (!running) {
            const dur = _durationSecForPhase(phase);
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
        _saveNow();
    }

    function setFocusMin(m) {
        const clamped = _clampInt(m, 1, 120, 25);
        if (focusMin === clamped) {
            return;
        }
        focusMin = clamped;
        if (!running && phase === "focus") {
            const dur = clamped * 60;
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
        _saveNow();
    }

    function setShortBreakMin(m) {
        const clamped = _clampInt(m, 1, 60, 5);
        if (shortBreakMin === clamped) {
            return;
        }
        shortBreakMin = clamped;
        if (!running && phase === "shortBreak") {
            const dur = clamped * 60;
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
        _saveNow();
    }

    function setLongBreakMin(m) {
        const clamped = _clampInt(m, 1, 60, 15);
        if (longBreakMin === clamped) {
            return;
        }
        longBreakMin = clamped;
        if (!running && phase === "longBreak") {
            const dur = clamped * 60;
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
        _saveNow();
    }

    function setAutoStartNext(v) {
        const next = !!v;
        if (autoStartNext === next) {
            return;
        }
        autoStartNext = next;
        _saveNow();
    }

    function setSoundEnabled(v) {
        const next = !!v;
        if (soundEnabled === next) {
            return;
        }
        soundEnabled = next;
        _saveNow();
    }

    // =========================================================================
    // INTERNAL TIMER, PHASE TRANSITION & CHIME ENGINE
    // =========================================================================
    function _pad2(v) {
        return v < 10 ? ("0" + v) : String(v);
    }

    function _clampInt(val, minV, maxV, fallback) {
        const n = Math.round(Number(val));
        if (!isFinite(n)) {
            return fallback;
        }
        return Math.max(minV, Math.min(maxV, n));
    }

    function _normalizePhase(p) {
        if (p === "shortBreak" || p === "longBreak") {
            return p;
        }
        return "focus";
    }

    function _durationSecForPhase(p) {
        if (p === "shortBreak") return shortBreakMin * 60;
        if (p === "longBreak") return longBreakMin * 60;
        return focusMin * 60;
    }

    function _localDateKey(d) {
        return d.getFullYear() + "-" + _pad2(d.getMonth() + 1) + "-" + _pad2(d.getDate());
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
        dateKey = todayKey;
        completedToday = 0;
        if (shouldSave) {
            _saveNow();
        }
        return true;
    }

    function _advancePhase(completedNaturally) {
        const now = Date.now();
        _checkRollover(now, false);

        if (phase === "focus") {
            if (completedNaturally) {
                completedToday += 1;
            }
            if (cycleIndex >= sessionsPerCycle - 1) {
                cycleIndex = sessionsPerCycle - 1;
                phase = "longBreak";
            } else {
                cycleIndex = cycleIndex + 1;
                phase = "shortBreak";
            }
        } else if (phase === "longBreak") {
            cycleIndex = 0;
            phase = "focus";
        } else {
            phase = "focus";
        }

        const nextDur = _durationSecForPhase(phase);
        totalSec = nextDur;
        remainingSec = nextDur;
        _pausedRemainingMs = 0;
        _endTimestampMs = 0;

        if (completedNaturally) {
            _saveNow();
        }
    }

    function _onTick() {
        if (!running) {
            return;
        }
        const now = Date.now();
        if (_checkRollover(now, false)) {
            _saveNow();
        }
        const remMs = _endTimestampMs - now;
        if (remMs <= 0) {
            _handlePhaseComplete();
            return;
        }
        const nextSec = Math.max(1, Math.ceil(remMs / 1000));
        if (nextSec !== remainingSec) {
            remainingSec = nextSec;
        }
    }

    function _handlePhaseComplete() {
        running = false;
        remainingSec = 0;
        _pausedRemainingMs = 0;
        _endTimestampMs = 0;

        _advancePhase(true);

        if (soundEnabled) {
            _playCompletionChime();
        }

        ShellState.triggerHotIsland("pomodoro", 4500);

        if (autoStartNext) {
            start();
        }
    }

    function _toFileUrl(filePath) {
        if (!filePath || filePath.length === 0) {
            return "";
        }
        if (filePath.indexOf("file://") === 0) {
            return filePath;
        }
        const parts = filePath.split("/");
        for (let i = 0; i < parts.length; ++i) {
            parts[i] = encodeURIComponent(parts[i]);
        }
        return "file://" + parts.join("/");
    }

    function _chimeUrl() {
        return _toFileUrl(_sfxCacheDir + "/pomodoro_done.wav");
    }

    function _materializeChime() {
        if (_chimeObj === null && _chimeFilesReady) {
            _chimeObj = chimeEffectComponent.createObject(service);
        }
        if (_chimeObj && _chimePendingPlay) {
            _chimePendingPlay = false;
            if (_chimeObj.playing) {
                _chimeObj.stop();
            }
            _chimeObj.play();
        }
    }

    function _playCompletionChime() {
        if (_chimeObj !== null && _chimeObj.status !== SoundEffect.Error) {
            if (_chimeObj.playing) {
                _chimeObj.stop();
            }
            _chimeObj.play();
            return;
        }
        if (_chimeObj !== null && _chimeObj.status === SoundEffect.Error) {
            _chimeObj.stop();
            _chimeObj.destroy();
            _chimeObj = null;
            _chimeFilesReady = false;
        }
        _chimePendingPlay = true;
        if (_chimeFilesReady) {
            _materializeChime();
            return;
        }
        if (!sfxGenProc.running) {
            sfxGenProc.command = ["python3", _generatorScriptPath];
            sfxGenProc.running = true;
        }
    }

    // =========================================================================
    // PERSISTENCE
    // =========================================================================
    function _loadFromJsonText(rawText) {
        const text = String(rawText || "").trim();
        const now = Date.now();

        if (text.length > 0) {
            try {
                const parsed = JSON.parse(text);
                if (parsed && typeof parsed === "object") {
                    focusMin = _clampInt(parsed.focusMin, 1, 120, 25);
                    shortBreakMin = _clampInt(parsed.shortBreakMin, 1, 60, 5);
                    longBreakMin = _clampInt(parsed.longBreakMin, 1, 60, 15);
                    sessionsPerCycle = _clampInt(parsed.sessionsPerCycle, 2, 8, 4);
                    autoStartNext = parsed.autoStartNext === true;
                    soundEnabled = parsed.soundEnabled !== false;
                    dateKey = typeof parsed.dateKey === "string" ? parsed.dateKey.trim() : "";
                    completedToday = Math.max(0, Math.round(Number(parsed.completedToday) || 0));
                }
            } catch (e) {
                console.warn("[Reticle:Pomodoro] Failed to parse pomodoro.json:", e);
            }
        }

        const rolled = _checkRollover(now, false);
        if (!running) {
            const dur = _durationSecForPhase(phase);
            totalSec = dur;
            remainingSec = dur;
            _pausedRemainingMs = 0;
        }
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
            focusMin: focusMin,
            shortBreakMin: shortBreakMin,
            longBreakMin: longBreakMin,
            sessionsPerCycle: sessionsPerCycle,
            autoStartNext: autoStartNext,
            soundEnabled: soundEnabled,
            dateKey: dateKey || _localDateKey(new Date()),
            completedToday: completedToday
        };
        pomodoroFile.setText(JSON.stringify(payload, null, 2));
    }

    // =========================================================================
    // LIFECYCLE, 250ms ACTIVE-ONLY TIMER, LAZY CHIME & FILEVIEW
    // =========================================================================
    Component.onDestruction: {
        tickTimer.stop();
        sfxGenProc.running = false;
        if (_chimeObj) {
            _chimeObj.stop();
            _chimeObj.destroy();
            _chimeObj = null;
        }
    }

    Timer {
        id: tickTimer
        interval: 250
        repeat: true
        running: service.running
        onTriggered: service._onTick()
    }

    Component {
        id: chimeEffectComponent

        SoundEffect {
            source: service._chimeUrl()
            volume: 0.72
        }
    }

    Process {
        id: sfxGenProc

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                service._chimeFilesReady = true;
                service._materializeChime();
            } else {
                service._chimePendingPlay = false;
                console.warn("[Reticle:Pomodoro] gen_game_sfx.py exited with code:", exitCode);
            }
        }
    }

    FileView {
        id: pomodoroFile
        path: Quickshell.statePath("pomodoro.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            service._loadFromJsonText(pomodoroFile.text());
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Pomodoro] pomodoro.json load error:", FileViewError.toString(error));
            }
            const now = Date.now();
            service.dateKey = service._localDateKey(new Date(now));
            const dur = service._durationSecForPhase(service.phase);
            service.totalSec = dur;
            service.remainingSec = dur;
            service.hydrated = true;
            service._saveNow();
        }
    }
}
