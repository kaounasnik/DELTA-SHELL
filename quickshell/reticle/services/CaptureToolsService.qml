pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: captureSvc

    property bool busy: false
    property string activeMode: ""
    property string lastStatus: ""
    property string lastMode: ""
    property string lastPreview: ""
    property int lastCharCount: 0

    readonly property string scriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/region_capture.py").toString().replace(/^file:\/\//, "")
    )

    property string _pendingMode: ""
    property bool _procExited: false
    property bool _stdoutDone: false
    property int _exitCode: 0
    property string _rawStdout: ""

    function runQrScan() {
        return _startCapture("qr");
    }

    function runTextExtract() {
        return _startCapture("ocr");
    }

    function _startCapture(mode) {
        if (ShellState.screenLocked) {
            return false;
        }
        if (busy || captureProc.running || launchDelayTimer.running) {
            return false;
        }
        if (mode !== "qr" && mode !== "ocr") {
            return false;
        }

        // Dismiss Control Center cleanly and wait 250ms for its 200ms slideAnim
        // + HyprlandFocusGrab to fully release before launching slurp.
        ShellState.controlCenterOpen = false;
        ShellState.collapseAll();

        busy = true;
        activeMode = mode;
        _pendingMode = mode;
        _procExited = false;
        _stdoutDone = false;
        _exitCode = 0;
        _rawStdout = "";

        launchDelayTimer.restart();
        return true;
    }

    function _sendToast(title, body) {
        notifyProc.running = false;
        notifyProc.command = [
            "notify-send",
            "-a", "Reticle Shell",
            "-t", "3000",
            String(title || "Reticle Shell"),
            String(body || "")
        ];
        notifyProc.running = true;
    }

    function _finalizeCapture() {
        finalizeFallbackTimer.stop();
        if (!busy) {
            return;
        }

        const mode = activeMode;
        const exitCode = _exitCode;
        const raw = String(_rawStdout || "").trim();

        busy = false;
        activeMode = "";
        _pendingMode = "";

        if (raw.length === 0) {
            lastStatus = exitCode === 0 ? "cancelled" : "error";
            lastMode = mode;
            lastPreview = "";
            lastCharCount = 0;
            if (exitCode !== 0) {
                console.warn("[Reticle:Capture] region_capture.py exited with code", exitCode, "and empty stdout");
            }
            return;
        }

        let parsed = null;
        try {
            parsed = JSON.parse(raw);
        } catch (err) {
            console.warn("[Reticle:Capture] Failed to parse script output:", raw);
            lastStatus = "error";
            lastMode = mode;
            lastPreview = "";
            lastCharCount = 0;
            return;
        }

        const status = String(parsed.status || "error");
        const resolvedMode = String(parsed.mode || mode);
        const preview = String(parsed.preview || "");
        const charCount = Number(parsed.charCount) || 0;

        lastStatus = status;
        lastMode = resolvedMode;
        lastPreview = preview;
        lastCharCount = charCount;

        if (status === "cancelled") {
            return;
        }

        if (status === "ok") {
            if (resolvedMode === "qr") {
                _sendToast("QR Copied", preview.length > 0 ? preview : "Copied to clipboard");
            } else {
                const countLabel = charCount === 1 ? "1 char" : (charCount + " chars");
                _sendToast("Text Copied (" + countLabel + ")", preview.length > 0 ? preview : "Copied to clipboard");
            }
            return;
        }

        if (status === "empty") {
            if (resolvedMode === "qr") {
                _sendToast("No QR Code Found", "No readable QR code in selected region.");
            } else {
                _sendToast("No Text Found", "No recognizable text in selected region.");
            }
            return;
        }

        if (status === "missing_dep") {
            const deps = Array.isArray(parsed.missing) ? parsed.missing.join(", ") : "required tool";
            _sendToast("Capture Tool Missing", "Install: " + deps);
            return;
        }

        _sendToast("Capture Failed", String(parsed.error || "Unable to capture screen region."));
    }

    function _finalizeIfReady() {
        if (_procExited && _stdoutDone) {
            _finalizeCapture();
        }
    }

    Connections {
        target: ShellState

        function onCaptureActionRequested(mode) {
            if (mode === "qr") {
                captureSvc.runQrScan();
            } else if (mode === "ocr") {
                captureSvc.runTextExtract();
            }
        }
    }

    Timer {
        id: launchDelayTimer
        interval: 250
        repeat: false
        onTriggered: {
            const mode = captureSvc._pendingMode;
            if (mode !== "qr" && mode !== "ocr") {
                captureSvc.busy = false;
                captureSvc.activeMode = "";
                return;
            }
            captureProc.running = false;
            captureProc.command = ["python3", captureSvc.scriptPath, mode, "--no-delay"];
            captureProc.running = true;
        }
    }

    Timer {
        id: finalizeFallbackTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (captureSvc.busy && captureSvc._procExited) {
                captureSvc._finalizeCapture();
            }
        }
    }

    Process {
        id: captureProc

        stdout: StdioCollector {
            id: captureStdout
            onStreamFinished: {
                captureSvc._rawStdout = captureStdout.text;
                captureSvc._stdoutDone = true;
                captureSvc._finalizeIfReady();
            }
        }

        stderr: StdioCollector {
            id: captureStderr
            onStreamFinished: {
                const errText = String(captureStderr.text || "").trim();
                if (errText.length > 0) {
                    console.warn("[Reticle:Capture] stderr:", errText);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            captureSvc._exitCode = exitCode;
            captureSvc._procExited = true;
            if (captureSvc._stdoutDone) {
                captureSvc._finalizeCapture();
            } else {
                finalizeFallbackTimer.restart();
            }
        }
    }

    Process {
        id: notifyProc
    }

    Component.onDestruction: {
        launchDelayTimer.stop();
        finalizeFallbackTimer.stop();
        captureProc.running = false;
        notifyProc.running = false;
    }
}
