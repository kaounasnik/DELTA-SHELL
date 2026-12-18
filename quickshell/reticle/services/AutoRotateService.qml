pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: autoRotate

    readonly property bool enabled: ShellState.autoRotateEnabled
    property bool available: false
    property string currentOrientation: "normal"

    // Detected built-in laptop panel (eDP-*) geometry for transform preservation
    property string panelName: ""
    property int panelWidth: 0
    property int panelHeight: 0
    property real panelRefresh: 60.0
    property int panelX: 0
    property int panelY: 0
    property real panelScale: 1.0
    property int currentTransform: 0
    property int _pendingTransform: -1
    property int _applyExitCode: 0
    property bool _applyExited: false
    property bool _applyStdoutDone: false
    property bool _applyStderrDone: false

    function toggle() {
        ShellState.toggleAutoRotate();
        return enabled;
    }

    function setEnabled(val) {
        ShellState.setAutoRotateEnabled(!!val);
    }

    function transformToOrientation(t) {
        switch (Number(t)) {
        case 1: return "left-up";
        case 2: return "bottom-up";
        case 3: return "right-up";
        default: return "normal";
        }
    }

    function orientationToTransform(orient) {
        switch (String(orient || "").toLowerCase()) {
        case "normal": return 0;
        case "left-up": return 1;
        case "bottom-up": return 2;
        case "right-up": return 3;
        default: return -1;
        }
    }

    function probeSensorBinary() {
        if (detectSensorProc.running) {
            return;
        }
        detectSensorProc.command = [
            "sh", "-c",
            "command -v monitor-sensor >/dev/null 2>&1 && command -v stdbuf >/dev/null 2>&1 && echo YES || echo NO"
        ];
        detectSensorProc.running = true;
    }

    function parseMonitors(rawJson) {
        const text = (rawJson || "").trim();
        if (text.length === 0) {
            return;
        }
        try {
            const monitors = JSON.parse(text);
            if (!Array.isArray(monitors)) {
                return;
            }
            for (let i = 0; i < monitors.length; ++i) {
                const mon = monitors[i];
                if (!mon || typeof mon.name !== "string") {
                    continue;
                }
                if (mon.name.indexOf("eDP") === 0) {
                    panelName = mon.name;
                    panelWidth = Number(mon.width) || 0;
                    panelHeight = Number(mon.height) || 0;
                    panelRefresh = Number(mon.refreshRate) || 60.0;
                    panelX = Number(mon.x) || 0;
                    panelY = Number(mon.y) || 0;
                    panelScale = Number(mon.scale) || 1.0;
                    currentTransform = Number(mon.transform) || 0;
                    currentOrientation = transformToOrientation(currentTransform);
                    if (_pendingTransform >= 0) {
                        const target = _pendingTransform;
                        _pendingTransform = -1;
                        if (target !== currentTransform) {
                            applyTransform(target);
                        }
                    }
                    return;
                }
            }
        } catch (e) {
            console.warn("[Reticle:AutoRotate] failed to parse hyprctl monitors:", e);
        }
    }

    function refreshMonitorInfo() {
        if (detectMonitorProc.running) {
            return;
        }
        detectMonitorProc.command = ["hyprctl", "-j", "monitors"];
        detectMonitorProc.running = true;
    }

    function handleSensorLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.length === 0) {
            return;
        }
        const match = /(?:accelerometer orientation changed|initial orientation|has accelerometer\s*\(\s*orientation)\s*:\s*(normal|left-up|bottom-up|right-up)/i.exec(line);
        if (!match || match.length < 2) {
            return;
        }
        const orient = match[1].toLowerCase();
        const transformInt = orientationToTransform(orient);
        if (transformInt < 0) {
            return;
        }
        currentOrientation = orient;
        if (transformInt !== currentTransform) {
            applyTransform(transformInt);
        }
    }

    function formatRefreshRate(rawHz) {
        const hz = Number(rawHz);
        if (isNaN(hz) || hz <= 0) {
            return "60";
        }
        const rounded = Math.round(hz * 100) / 100;
        return Math.abs(rounded - Math.round(rounded)) < 0.005
            ? String(Math.round(rounded))
            : rounded.toFixed(2);
    }

    function applyTransform(transformInt) {
        if (transformInt < 0 || transformInt > 3) {
            return;
        }
        if (transformInt === currentTransform && _pendingTransform === -1) {
            return;
        }
        if (panelName.length === 0 || panelWidth <= 0 || panelHeight <= 0) {
            _pendingTransform = transformInt;
            refreshMonitorInfo();
            return;
        }

        currentTransform = transformInt;
        const safeName = panelName.replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
        const modeStr = panelWidth + "x" + panelHeight + "@" + formatRefreshRate(panelRefresh);
        const posStr = panelX + "x" + panelY;
        const scaleVal = (panelScale > 0 && !isNaN(panelScale)) ? panelScale : 1;

        const monitorLua = "eval hl.monitor({ output = \"" + safeName
            + "\", mode = \"" + modeStr
            + "\", position = \"" + posStr
            + "\", scale = " + scaleVal
            + ", transform = " + transformInt + " })";

        const inputLua = "eval hl.config({ input = { touchdevice = { transform = " + transformInt
            + ", output = \"" + safeName
            + "\" }, tablet = { transform = " + transformInt
            + ", output = \"" + safeName + "\" } } })";

        const batchCmd = monitorLua + " ; " + inputLua;

        _applyExitCode = 0;
        _applyExited = false;
        _applyStdoutDone = false;
        _applyStderrDone = false;

        applyProc.running = false;
        applyProc.command = ["hyprctl", "--batch", batchCmd];
        applyProc.running = true;
    }

    function maybeCheckApplyResponse() {
        if (!_applyExited || !_applyStdoutDone || !_applyStderrDone) {
            return;
        }
        checkApplyResponse(_applyExitCode, applyStdout.text, applyStderr.text);
    }

    function checkApplyResponse(exitCode, stdoutText, stderrText) {
        const err = String(stderrText || "").trim();
        const out = String(stdoutText || "").trim();
        const lines = out.length > 0 ? out.split(/\r?\n/) : [];
        let allOk = exitCode === 0 && err.length === 0 && lines.length > 0;

        for (let i = 0; i < lines.length; ++i) {
            const trimmed = lines[i].trim();
            if (trimmed.length > 0 && trimmed !== "ok") {
                allOk = false;
                break;
            }
        }

        if (!allOk) {
            console.warn(
                "[Reticle:AutoRotate] hyprctl --batch eval returned non-ok (exit="
                + exitCode + "): stdout=" + JSON.stringify(out)
                + " stderr=" + JSON.stringify(err)
            );
        }
    }

    onEnabledChanged: {
        if (enabled) {
            if (!available) {
                probeSensorBinary();
            }
            refreshMonitorInfo();
        } else {
            _pendingTransform = -1;
        }
    }

    Timer {
        id: startupProbeTimer
        interval: 1600
        repeat: false
        onTriggered: {
            autoRotate.probeSensorBinary();
            autoRotate.refreshMonitorInfo();
        }
    }

    Component.onCompleted: {
        startupProbeTimer.restart();
    }

    Process {
        id: detectSensorProc
        stdout: StdioCollector {
            id: detectSensorOut
            onStreamFinished: {
                autoRotate.available = detectSensorOut.text.trim() === "YES";
            }
        }
    }

    Process {
        id: detectMonitorProc
        stdout: StdioCollector {
            id: detectMonitorOut
            onStreamFinished: {
                autoRotate.parseMonitors(detectMonitorOut.text);
            }
        }
    }

    // Event-driven zero-polling accelerometer listener; line-buffered via stdbuf -oL
    Process {
        id: sensorProc
        command: ["stdbuf", "-oL", "monitor-sensor", "--accel"]
        running: autoRotate.enabled && autoRotate.available && autoRotate.panelName.length > 0

        stdout: SplitParser {
            onRead: data => autoRotate.handleSensorLine(data)
        }
    }

    Process {
        id: applyProc

        stdout: StdioCollector {
            id: applyStdout
            onStreamFinished: {
                autoRotate._applyStdoutDone = true;
                autoRotate.maybeCheckApplyResponse();
            }
        }

        stderr: StdioCollector {
            id: applyStderr
            onStreamFinished: {
                autoRotate._applyStderrDone = true;
                autoRotate.maybeCheckApplyResponse();
            }
        }

        onExited: (exitCode, exitStatus) => {
            autoRotate._applyExitCode = exitCode;
            autoRotate._applyExited = true;
            autoRotate.maybeCheckApplyResponse();
        }
    }

    Component.onDestruction: {
        startupProbeTimer.stop();
        sensorProc.running = false;
        detectSensorProc.running = false;
        detectMonitorProc.running = false;
        applyProc.running = false;
    }
}
