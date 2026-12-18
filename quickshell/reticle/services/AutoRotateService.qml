pragma Singleton

import QtQuick
import Quickshell

// Compatibility facade delegating cleanly to TabletService (no duplicate sensor process).
Singleton {
    id: autoRotate

    readonly property bool enabled: TabletService.autoRotateActive
    readonly property bool available: TabletService.hasAccelerometer
    readonly property string currentOrientation: TabletService.orientation
    readonly property string panelName: TabletService.panelName
    readonly property int currentTransform: TabletService.transform

    function toggle() {
        return TabletService.toggleRotationLock();
    }

    function setEnabled(val) {
        return TabletService.setRotationLocked(!val);
    }

    function applyTransform(transformInt) {
        return TabletService.rotateTo(transformInt);
    }
}
