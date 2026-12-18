pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: shotSvc

    property bool busy: false
    property string activeMode: ""
    property int delaySeconds: 0

    // Live countdown pill state (used for delayed full/active captures; hides before grim runs)
    property bool countdownActive: false
    property int countdownRemaining: 0

    // Post-capture floating preview corner pill state
    property bool previewOpen: false
    property string lastCapturePath: ""
    property string lastCaptureFilename: ""
    property string lastCaptureMode: ""
    property int lastCaptureWidth: 0
    property int lastCaptureHeight: 0
    property int lastCaptureRevision: 0

    property bool hasSatty: false

    readonly property string screenshotsDir: (Quickshell.env("HOME") || "") + "/Pictures/Screenshots"
    readonly property string scriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/region_capture.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string lastCaptureUrl: lastCapturePath.length > 0
        ? ShellState.toFileUrl(lastCapturePath)
        : ""

    property string _pendingCmdMode: ""
    property bool _pendingImmediate: false
    property bool _pendingAllOutputs: false
    property int _pendingDelayAfterSelect: 0
    property bool _procExited: false
    property bool _stdoutDone: false
    property int _exitCode: 0
    property string _rawStdout: ""

    function openHud() {
        return ShellState.openScreenshotHud();
    }

    function closeHud() {
        ShellState.closeScreenshotHud();
    }

    function toggleHud() {
        return ShellState.toggleScreenshotHud();
    }

    function cycleDelay() {
        if (delaySeconds === 0) {
            delaySeconds = 3;
        } else if (delaySeconds === 3) {
            delaySeconds = 5;
        } else {
            delaySeconds = 0;
        }
        return delaySeconds;
    }

    function cancelCountdown() {
        countdownTimer.stop();
        launchDelayTimer.stop();
        countdownActive = false;
        countdownRemaining = 0;
        busy = false;
        activeMode = "";
        _pendingCmdMode = "";
    }

    function captureRegion() {
        return _beginCapture("screenshot-region", false, false);
    }

    function captureWindow(immediate) {
        return _beginCapture("screenshot-window", !!immediate, false);
    }

    function captureFull(allOutputs) {
        return _beginCapture("screenshot-full", false, !!allOutputs);
    }

    function dismissPreview() {
        previewOpen = false;
    }

    function annotateLast() {
        if (lastCapturePath.length === 0) {
            return false;
        }
        const target = lastCapturePath;
        dismissPreview();
        if (hasSatty) {
            Quickshell.execDetached(["satty", "--filename", target, "--output-filename", target]);
        } else {
            Quickshell.execDetached(["xdg-open", target]);
        }
        return true;
    }

    function openFolder() {
        Quickshell.execDetached(["xdg-open", screenshotsDir]);
        return true;
    }

    function copyPath() {
        if (lastCapturePath.length === 0) {
            return false;
        }
        copyPathProc.running = false;
        copyPathProc.command = [
            "python3",
            "-c",
            "import subprocess, sys; subprocess.run(['wl-copy'], input=sys.argv[1].encode('utf-8'), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)",
            lastCapturePath
        ];
        copyPathProc.running = true;
        _sendToast("Path Copied", lastCapturePath);
        return true;
    }

    function deleteLast() {
        if (lastCapturePath.length === 0) {
            return false;
        }
        const target = lastCapturePath;
        const fname = lastCaptureFilename;
        dismissPreview();
        lastCapturePath = "";
        lastCaptureFilename = "";
        deleteProc.running = false;
        deleteProc.command = ["rm", "-f", "--", target];
        deleteProc.running = true;
        _sendToast("Screenshot Deleted", fname);
        return true;
    }

    function _accentHex() {
        const raw = String(Theme.accent || "#0A84FF").trim().replace(/^#/, "");
        if (/^[0-9A-Fa-f]{6}$/.test(raw)) {
            return raw.toUpperCase();
        }
        if (/^[0-9A-Fa-f]{8}$/.test(raw)) {
            return raw.slice(2, 8).toUpperCase();
        }
        return "0A84FF";
    }

    function _beginCapture(cmdMode, immediate, allOutputs) {
        if (ShellState.screenLocked) {
            return false;
        }
        if (busy || shotProc.running || launchDelayTimer.running || countdownTimer.running) {
            return false;
        }

        // Dismiss HUD, Control Center, and any active preview toast BEFORE grim runs
        ShellState.closeAllOverlays();
        dismissPreview();

        busy = true;
        activeMode = cmdMode.replace("screenshot-", "");
        _pendingCmdMode = cmdMode;
        _pendingImmediate = !!immediate;
        _pendingAllOutputs = !!allOutputs;
        _pendingDelayAfterSelect = 0;
        _procExited = false;
        _stdoutDone = false;
        _exitCode = 0;
        _rawStdout = "";

        const useLiveCountdown = delaySeconds > 0 && (cmdMode === "screenshot-full" || immediate);
        if (useLiveCountdown) {
            countdownRemaining = delaySeconds;
            countdownActive = true;
            countdownTimer.restart();
        } else {
            _pendingDelayAfterSelect = (cmdMode === "screenshot-region" || cmdMode === "screenshot-window")
                ? delaySeconds
                : 0;
            // Wait 260ms so the 130ms overlay close fade + compositor frame finishes cleanly
            launchDelayTimer.restart();
        }
        return true;
    }

    function _spawnCaptureProcess() {
        const cmd = ["python3", scriptPath, _pendingCmdMode, "--no-delay", "--accent", _accentHex()];
        if (_pendingImmediate) {
            cmd.push("--immediate");
        }
        if (_pendingAllOutputs) {
            cmd.push("--all");
        }
        if (_pendingDelayAfterSelect > 0) {
            cmd.push("--delay", String(_pendingDelayAfterSelect));
        }
        shotProc.running = false;
        shotProc.command = cmd;
        shotProc.running = true;
    }

    function _sendToast(title, body) {
        notifyProc.running = false;
        notifyProc.command = [
            "notify-send",
            "-a", "Reticle Shell",
            "-t", "2600",
            String(title || "Screenshot"),
            String(body || "")
        ];
        notifyProc.running = true;
    }

    function _finalizeCapture() {
        finalizeFallbackTimer.stop();
        if (!busy) {
            return;
        }

        const raw = String(_rawStdout || "").trim();
        const code = _exitCode;

        busy = false;
        activeMode = "";
        _pendingCmdMode = "";
        countdownActive = false;
        countdownRemaining = 0;

        if (raw.length === 0) {
            if (code !== 0) {
                console.warn("[Reticle:Screenshot] region_capture.py exited with code", code);
            }
            return;
        }

        let parsed = null;
        try {
            parsed = JSON.parse(raw);
        } catch (err) {
            console.warn("[Reticle:Screenshot] Failed to parse output:", raw);
            return;
        }

        const status = String(parsed.status || "error");
        if (status === "cancelled") {
            return;
        }

        if (status === "missing_dep") {
            const deps = Array.isArray(parsed.missing) ? parsed.missing.join(", ") : "grim/slurp";
            _sendToast("Screenshot Tool Missing", "Install: " + deps);
            return;
        }

        if (status !== "ok") {
            _sendToast("Screenshot Failed", String(parsed.error || "Unable to capture screen."));
            return;
        }

        lastCapturePath = String(parsed.path || "");
        lastCaptureFilename = String(parsed.filename || "");
        lastCaptureMode = String(parsed.mode || "");
        lastCaptureWidth = Number(parsed.width) || 0;
        lastCaptureHeight = Number(parsed.height) || 0;
        lastCaptureRevision = lastCaptureRevision + 1;

        if (lastCapturePath.length > 0) {
            previewOpen = true;
        }
    }

    function _maybeFinalize() {
        if (_procExited && _stdoutDone) {
            _finalizeCapture();
        }
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (shotSvc.countdownRemaining > 1) {
                shotSvc.countdownRemaining = shotSvc.countdownRemaining - 1;
            } else {
                countdownTimer.stop();
                shotSvc.countdownActive = false;
                shotSvc.countdownRemaining = 0;
                // Hide countdown pill and wait 260ms before grim captures so HUD never appears
                launchDelayTimer.restart();
            }
        }
    }

    Timer {
        id: launchDelayTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (!shotSvc.busy || shotSvc._pendingCmdMode.length === 0) {
                return;
            }
            shotSvc._spawnCaptureProcess();
        }
    }

    Timer {
        id: finalizeFallbackTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (shotSvc.busy && shotSvc._procExited) {
                shotSvc._finalizeCapture();
            }
        }
    }

    Process {
        id: shotProc

        stdout: StdioCollector {
            id: shotStdout
            onStreamFinished: {
                shotSvc._rawStdout = shotStdout.text;
                shotSvc._stdoutDone = true;
                shotSvc._maybeFinalize();
            }
        }

        stderr: StdioCollector {
            id: shotStderr
            onStreamFinished: {
                const err = String(shotStderr.text || "").trim();
                if (err.length > 0) {
                    console.warn("[Reticle:Screenshot] stderr:", err);
                }
            }
        }

        onExited: (exitCode) => {
            shotSvc._exitCode = exitCode;
            shotSvc._procExited = true;
            if (shotSvc._stdoutDone) {
                shotSvc._finalizeCapture();
            } else {
                finalizeFallbackTimer.restart();
            }
        }
    }

    Process {
        id: sattyProbe
        command: ["sh", "-c", "command -v satty >/dev/null 2>&1"]
        onExited: (exitCode) => {
            shotSvc.hasSatty = (exitCode === 0);
        }
    }

    Process {
        id: copyPathProc
    }

    Process {
        id: deleteProc
    }

    Process {
        id: notifyProc
    }

    Timer {
        id: startupSattyTimer
        interval: 1900
        repeat: false
        onTriggered: {
            if (!sattyProbe.running) {
                sattyProbe.running = true;
            }
        }
    }

    Component.onCompleted: {
        startupSattyTimer.restart();
    }

    Component.onDestruction: {
        startupSattyTimer.stop();
        countdownTimer.stop();
        launchDelayTimer.stop();
        finalizeFallbackTimer.stop();
        shotProc.running = false;
        sattyProbe.running = false;
        copyPathProc.running = false;
        deleteProc.running = false;
        notifyProc.running = false;
    }
}
