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
    readonly property string timeMinimal: SettingsService.formatTime(sysClock.date, SettingsService.showClockSeconds)
    readonly property string timeHHMM: SettingsService.formatTime(sysClock.date, false)
    readonly property string timeHHMMSS: SettingsService.formatTime(sysClock.date, true)
    readonly property string dateShort: SettingsService.formatDate(sysClock.date)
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

    function lock(startInScreensaver) {
        const silentSaver = startInScreensaver === true;
        ShellState.closeAllOverlays();
        if (PolkitService.isActive) {
            PolkitService.cancel();
        }
        ShellState.lockScreensaverMode = silentSaver;
        if (!ShellState.screenLocked) {
            ShellState.screenLocked = true;
        }
    }

    function lockSilent() {
        // Never disturb an already-locked session (e.g., user typing password or already in silent saver)
        if (ShellState.screenLocked) {
            return true;
        }
        const wasScreensaverActive = ScreensaverService.overlayActive;
        ShellState.lockScreensaverMode = wasScreensaverActive;
        ShellState.closeAllOverlays();
        if (PolkitService.isActive) {
            PolkitService.cancel();
        }
        // Engage WlSessionLock before stopping ScreensaverOverlay for a zero-flash handoff
        ShellState.screenLocked = true;
        if (wasScreensaverActive) {
            ScreensaverService.stopScreensaver();
        }
        return ShellState.screenLocked;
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
