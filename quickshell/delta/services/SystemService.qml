pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: sys

    SystemClock {
        id: sysClock
        precision: SystemClock.Seconds
    }

    readonly property var dateObj: sysClock.date
    readonly property string timeHHMM: Qt.formatDateTime(sysClock.date, "HH:mm")
    readonly property string timeHHMMSS: Qt.formatDateTime(sysClock.date, "HH:mm:ss")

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
        if (!lockProc.running) {
            lockProc.running = true;
        }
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

    Process {
        id: lockProc
        command: ["sh", "-c", "if command -v hyprlock >/dev/null 2>&1; then exec hyprlock; else exec loginctl lock-session; fi"]
    }
}
