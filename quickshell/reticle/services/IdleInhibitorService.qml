pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: idleSvc

    property bool active: false
    property int durationMin: 0 // 0 = Indefinite (∞)
    property int remainingSec: 0
    property double _endTimestampMs: 0

    readonly property var presets: [
        { label: "∞", minutes: 0 },
        { label: "15m", minutes: 15 },
        { label: "30m", minutes: 30 },
        { label: "1h", minutes: 60 },
        { label: "2h", minutes: 120 },
        { label: "4h", minutes: 240 }
    ]

    // Elapsed fraction (0.0..1.0) when timed, 1.0 when indefinite, 0.0 when inactive
    readonly property real progress: {
        if (!active) {
            return 0.0;
        }
        if (durationMin <= 0) {
            return 1.0;
        }
        const totalSec = durationMin * 60.0;
        if (totalSec <= 0) {
            return 1.0;
        }
        return Math.max(0.0, Math.min(1.0, (totalSec - remainingSec) / totalSec));
    }

    // Remaining fraction (1.0 -> 0.0) for smoothly depleting minimal ring
    readonly property real remainingFraction: {
        if (!active) {
            return 0.0;
        }
        if (durationMin <= 0) {
            return 1.0;
        }
        const totalSec = durationMin * 60.0;
        if (totalSec <= 0) {
            return 1.0;
        }
        return Math.max(0.0, Math.min(1.0, remainingSec / totalSec));
    }

    // Tabular remaining time readout
    readonly property string remainingText: {
        if (!active) {
            return "";
        }
        if (durationMin <= 0) {
            return "∞";
        }
        const sec = Math.max(0, remainingSec);
        if (sec >= 3600) {
            const totalMin = Math.ceil(sec / 60);
            const hrs = Math.floor(totalMin / 60);
            const mins = totalMin % 60;
            return mins > 0 ? (hrs + "h " + mins + "m") : (hrs + "h");
        }
        if (sec >= 600) {
            return Math.ceil(sec / 60) + "m";
        }
        const mm = Math.floor(sec / 60);
        const ss = sec % 60;
        return (mm < 10 ? "0" : "") + mm + ":" + (ss < 10 ? "0" : "") + ss;
    }

    readonly property string statusSubtitle: {
        if (!active) {
            return "Off · Normal Sleep";
        }
        if (durationMin <= 0) {
            return "Active · Indefinite";
        }
        return "Active · " + remainingText + " left";
    }

    function toggle() {
        if (active) {
            disable();
            return false;
        }
        return enableFor(0);
    }

    function enableFor(minutes) {
        const mins = Math.max(0, Math.round(Number(minutes) || 0));
        durationMin = mins;
        if (mins > 0) {
            _endTimestampMs = Date.now() + mins * 60 * 1000;
            remainingSec = mins * 60;
        } else {
            _endTimestampMs = 0;
            remainingSec = 0;
        }
        active = true;
        _syncInhibitProcess();
        return true;
    }

    function disable() {
        countdownTimer.stop();
        active = false;
        durationMin = 0;
        remainingSec = 0;
        _endTimestampMs = 0;
        _syncInhibitProcess();
    }

    function _syncInhibitProcess() {
        if (active) {
            if (!inhibitProc.running) {
                inhibitProc.running = true;
            }
        } else {
            if (inhibitProc.running) {
                inhibitProc.running = false;
            }
        }
    }

    // Wall-clock deadline countdown strictly active while timed inhibition is running (0% CPU when off or ∞)
    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        running: idleSvc.active && idleSvc.durationMin > 0
        onTriggered: {
            const leftMs = idleSvc._endTimestampMs - Date.now();
            if (leftMs <= 0) {
                idleSvc.disable();
                ShellState.triggerHotIsland("idle-inhibitor", 2800);
            } else {
                idleSvc.remainingSec = Math.ceil(leftMs / 1000.0);
            }
        }
    }

    // Layer 2: systemd-logind sleep/idle inhibitor (complements native Wayland zwp_idle_inhibit_manager_v1)
    Process {
        id: inhibitProc
        command: [
            "systemd-inhibit",
            "--what=idle:sleep",
            "--who=Reticle Shell",
            "--why=Idle Inhibitor Active",
            "--mode=block",
            "sleep",
            "infinity"
        ]

        onExited: (exitCode, exitStatus) => {
            if (idleSvc.active && exitCode !== 0 && exitCode !== 15 && exitCode !== 143) {
                console.warn("[Reticle:Caffeine] systemd-inhibit exited unexpectedly with code:", exitCode);
            }
        }
    }

    Component.onDestruction: {
        countdownTimer.stop();
        inhibitProc.running = false;
    }
}
