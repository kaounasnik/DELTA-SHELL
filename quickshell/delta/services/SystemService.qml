pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "../core"

Singleton {
    id: sys

    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    readonly property var dateObj: sysClock.date
    readonly property string timeHHMM: Qt.formatDateTime(sysClock.date, "HH:mm")
    readonly property string timeHHMMSS: Qt.formatDateTime(sysClock.date, "HH:mm:ss")
    readonly property string dateLong: Qt.formatDateTime(sysClock.date, "dddd, MMMM d")

    function powerOff() {
        if (!powerOffProc.running) {
            powerOffProc.running = true;
        }
    }

    function reboot() {
        if (!rebootProc.running) {
            rebootProc.running = true;
        }
    }

    function suspend() {
        if (!suspendProc.running) {
            suspendProc.running = true;
        }
    }

    function lock() {
        ShellState.closeAllOverlays();
        if (PolkitService.isActive) {
            PolkitService.cancel();
        }
        ShellState.screenLocked = true;
    }

    Process {
        id: powerOffProc
        command: ["systemctl", "poweroff"]
    }

    Process {
        id: rebootProc
        command: ["systemctl", "reboot"]
    }

    Process {
        id: suspendProc
        command: ["systemctl", "suspend"]
    }
}
