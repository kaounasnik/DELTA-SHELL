pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: service

    // =========================================================================
    // STOPWATCH STATE
    // =========================================================================
    property bool swRunning: false
    property bool swStarted: false
    property int swElapsedSec: 0
    readonly property string swFormatted: formatDuration(swElapsedSec)
    readonly property int swMinimalWidth: swStarted ? minimalWidthForText(swFormatted) : Theme.islandMinimalSize

    property real _swAccumulatedMs: 0
    property real _swAnchorMs: 0

    // =========================================================================
    // COUNTDOWN STATE
    // =========================================================================
    property bool cdRunning: false
    property bool cdStarted: false
    property int cdTotalSec: 0
    property int cdRemainingSec: 0
    property real cdProgress: 0.0
    readonly property string cdFormatted: formatDuration(cdRemainingSec)
    readonly property int cdMinimalWidth: cdStarted ? minimalWidthForText(cdFormatted) : Theme.islandMinimalSize

    property real _cdRemainingMs: 0
    property real _cdEndMs: 0

    // =========================================================================
    // DYNAMIC DURATION FORMATTER & MINIMAL WIDTH CALCULATOR
    // =========================================================================
    function pad2(n) {
        const v = Math.max(0, Math.floor(Number(n) || 0));
        return (v < 10 ? "0" : "") + v;
    }

    function formatDuration(totalSeconds) {
        const s = Math.max(0, Math.floor(Number(totalSeconds) || 0));
        if (s < 3600) {
            const mm = Math.floor(s / 60);
            const ss = s % 60;
            return pad2(mm) + ":" + pad2(ss);
        }
        if (s < 86400) {
            const hh = Math.floor(s / 3600);
            const mm = Math.floor((s % 3600) / 60);
            const ss = s % 60;
            return pad2(hh) + ":" + pad2(mm) + ":" + pad2(ss);
        }
        const dd = Math.floor(s / 86400);
        const hh = Math.floor((s % 86400) / 3600);
        const mm = Math.floor((s % 3600) / 60);
        const ss = s % 60;
        return pad2(dd) + ":" + pad2(hh) + ":" + pad2(mm) + ":" + pad2(ss);
    }

    function minimalWidthForText(text) {
        const len = String(text || "").length;
        if (len <= 5) {
            return 78;
        }
        if (len <= 8) {
            return 100;
        }
        if (len <= 11) {
            return 122;
        }
        return 122 + (len - 11) * 7;
    }

    // =========================================================================
    // STOPWATCH ACTIONS
    // =========================================================================
    function swStart() {
        if (swRunning) {
            return;
        }
        _swAnchorMs = Date.now();
        swRunning = true;
        swStarted = true;
        _tick();
    }

    function swPause() {
        if (!swRunning) {
            return;
        }
        const now = Date.now();
        _swAccumulatedMs += Math.max(0, now - _swAnchorMs);
        _swAnchorMs = 0;
        swRunning = false;
        swElapsedSec = Math.floor(_swAccumulatedMs / 1000);
        swStarted = _swAccumulatedMs > 0 || swElapsedSec > 0;
    }

    function swToggle() {
        if (swRunning) {
            swPause();
        } else {
            swStart();
        }
    }

    function swAbort() {
        swRunning = false;
        swStarted = false;
        _swAccumulatedMs = 0;
        _swAnchorMs = 0;
        swElapsedSec = 0;
    }

    // =========================================================================
    // COUNTDOWN ACTIONS
    // =========================================================================
    function cdStart(totalSeconds) {
        const secs = Math.max(0, Math.floor(Number(totalSeconds) || 0));
        if (secs <= 0) {
            return false;
        }
        cdTotalSec = secs;
        _cdRemainingMs = secs * 1000;
        _cdEndMs = Date.now() + _cdRemainingMs;
        cdRemainingSec = secs;
        cdProgress = 1.0;
        cdStarted = true;
        cdRunning = true;
        return true;
    }

    function cdPause() {
        if (!cdRunning) {
            return;
        }
        _cdRemainingMs = Math.max(0, _cdEndMs - Date.now());
        _cdEndMs = 0;
        cdRunning = false;
        if (_cdRemainingMs <= 0) {
            _finishCountdown();
            return;
        }
        cdRemainingSec = Math.ceil(_cdRemainingMs / 1000);
        cdProgress = cdTotalSec > 0
            ? Math.max(0.0, Math.min(1.0, _cdRemainingMs / (cdTotalSec * 1000)))
            : 0.0;
    }

    function cdResume() {
        if (cdRunning || !cdStarted || _cdRemainingMs <= 0) {
            return;
        }
        _cdEndMs = Date.now() + _cdRemainingMs;
        cdRunning = true;
    }

    function cdToggle() {
        if (cdRunning) {
            cdPause();
        } else if (cdStarted) {
            cdResume();
        }
    }

    function cdAbort() {
        cdRunning = false;
        cdStarted = false;
        cdTotalSec = 0;
        cdRemainingSec = 0;
        cdProgress = 0.0;
        _cdRemainingMs = 0;
        _cdEndMs = 0;
    }

    function _finishCountdown() {
        cdRunning = false;
        cdStarted = false;
        cdRemainingSec = 0;
        cdProgress = 0.0;
        _cdRemainingMs = 0;
        _cdEndMs = 0;

        cdNotifyProc.running = false;
        cdNotifyProc.command = [
            "notify-send",
            "-u", "critical",
            "-a", "Reticle Shell",
            "Countdown Finished",
            "Your timer has ended."
        ];
        cdNotifyProc.running = true;
    }

    function _tick() {
        const now = Date.now();

        if (swRunning) {
            const totalMs = _swAccumulatedMs + Math.max(0, now - _swAnchorMs);
            const nextSec = Math.floor(totalMs / 1000);
            if (nextSec !== swElapsedSec) {
                swElapsedSec = nextSec;
            }
        }

        if (cdRunning) {
            const remMs = Math.max(0, _cdEndMs - now);
            if (remMs <= 0) {
                _finishCountdown();
            } else {
                const nextSec = Math.ceil(remMs / 1000);
                if (nextSec !== cdRemainingSec) {
                    cdRemainingSec = nextSec;
                }
                cdProgress = cdTotalSec > 0
                    ? Math.max(0.0, Math.min(1.0, remMs / (cdTotalSec * 1000)))
                    : 0.0;
            }
        }
    }

    // Zero idle CPU: strictly active while Stopwatch or Countdown is running
    Timer {
        id: tickTimer
        interval: 200
        repeat: true
        running: service.swRunning || service.cdRunning
        onTriggered: service._tick()
    }

    Process {
        id: cdNotifyProc
    }

    Component.onDestruction: {
        tickTimer.stop();
        cdNotifyProc.running = false;
    }
}
