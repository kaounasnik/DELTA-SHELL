pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: clipSvc

    property var entries: []
    property int pinnedCount: 0
    property int historyCount: 0
    property bool loading: false
    property bool hydrated: false
    property string lastError: ""

    readonly property string helperPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/clipboard_helper.py").toString().replace(/^file:\/\//, "")
    )

    property string _activeOp: ""
    property bool _opProcExited: false
    property bool _opStdoutDone: false
    property string _opRawStdout: ""
    property var _queuedCmd: null

    function ensureWatchers() {
        if (watcherProc.running) {
            return;
        }
        watcherProc.command = [
            "bash",
            "-c",
            "if command -v cliphist >/dev/null 2>&1 && command -v wl-paste >/dev/null 2>&1; then "
            + "if ! pgrep -f '[c]liphist store' >/dev/null 2>&1; then "
            + "setsid -f wl-paste --type text --watch cliphist store </dev/null >/dev/null 2>&1 || true; "
            + "setsid -f wl-paste --type image --watch cliphist store </dev/null >/dev/null 2>&1 || true; "
            + "fi; fi"
        ];
        watcherProc.running = true;
    }

    function open() {
        return ShellState.openClipboardOverlay();
    }

    function close() {
        ShellState.closeClipboardOverlay();
    }

    function toggle() {
        return ShellState.toggleClipboardOverlay();
    }

    function refresh() {
        _runOp("list", ["python3", helperPath, "list"]);
    }

    function copyEntry(entry) {
        if (!entry) {
            return false;
        }
        ShellState.closeClipboardOverlay();
        if (entry.pinned && entry.pinId && String(entry.pinId).length > 0) {
            _runCopy(["python3", helperPath, "copy-pin", String(entry.pinId)]);
            return true;
        }
        if (entry.historyId && String(entry.historyId).length > 0) {
            _runCopy(["python3", helperPath, "copy-history", String(entry.historyId)]);
            return true;
        }
        return false;
    }

    function togglePin(entry) {
        if (!entry) {
            return false;
        }
        if (entry.pinned && entry.pinId && String(entry.pinId).length > 0) {
            _runOp("unpin", ["python3", helperPath, "unpin", String(entry.pinId)]);
            return true;
        }
        if (entry.historyId && String(entry.historyId).length > 0) {
            _runOp("pin", ["python3", helperPath, "pin-history", String(entry.historyId)]);
            return true;
        }
        return false;
    }

    function deleteEntry(entry) {
        if (!entry) {
            return false;
        }
        if (entry.pinned && entry.pinId && String(entry.pinId).length > 0) {
            _runOp("unpin", ["python3", helperPath, "unpin", String(entry.pinId)]);
            return true;
        }
        if (entry.historyId && String(entry.historyId).length > 0) {
            _runOp("delete", ["python3", helperPath, "delete-history", String(entry.historyId)]);
            return true;
        }
        return false;
    }

    function clearHistory() {
        _runOp("clear", ["python3", helperPath, "clear"]);
    }

    function _runOp(opName, cmd) {
        if (opProc.running) {
            _queuedCmd = { op: opName, cmd: cmd };
            return;
        }
        _queuedCmd = null;
        _activeOp = opName;
        _opProcExited = false;
        _opStdoutDone = false;
        _opRawStdout = "";
        loading = true;
        lastError = "";
        opProc.command = cmd;
        opProc.running = true;
    }

    function _runCopy(cmd) {
        copyProc.running = false;
        _copyProcExited = false;
        _copyStdoutDone = false;
        _copyRawStdout = "";
        copyProc.command = cmd;
        copyProc.running = true;
    }

    function _sendToast(title, body) {
        notifyProc.running = false;
        notifyProc.command = [
            "notify-send",
            "-a", "Reticle Shell",
            "-t", "2000",
            String(title || "Clipboard"),
            String(body || "")
        ];
        notifyProc.running = true;
    }

    function _finalizeOp() {
        opFallbackTimer.stop();
        const raw = String(_opRawStdout || "").trim();
        loading = false;
        hydrated = true;

        if (raw.length > 0) {
            try {
                const parsed = JSON.parse(raw);
                if (parsed && Array.isArray(parsed.entries)) {
                    entries = parsed.entries;
                    pinnedCount = Number(parsed.pinnedCount) || 0;
                    historyCount = Number(parsed.historyCount) || 0;
                }
                if (parsed && parsed.ok === false && parsed.error) {
                    lastError = String(parsed.error);
                }
            } catch (err) {
                console.warn("[Reticle:Clipboard] JSON parse error:", err, raw.slice(0, 140));
                lastError = "parse_error";
            }
        }

        _activeOp = "";
        if (_queuedCmd !== null) {
            const next = _queuedCmd;
            _queuedCmd = null;
            _runOp(next.op, next.cmd);
        }
    }

    function _maybeFinalizeOp() {
        if (_opProcExited && _opStdoutDone) {
            _finalizeOp();
        }
    }

    property bool _copyProcExited: false
    property bool _copyStdoutDone: false
    property string _copyRawStdout: ""

    function _finalizeCopy() {
        copyFallbackTimer.stop();
        const raw = String(_copyRawStdout || "").trim();
        if (raw.length === 0) {
            return;
        }
        try {
            const parsed = JSON.parse(raw);
            if (parsed && parsed.ok) {
                const preview = String(parsed.preview || "").replace(/\s+/g, " ").trim();
                _sendToast("Copied to Clipboard", preview.length > 0 ? preview : "Ready to paste");
            }
        } catch (err) {
            console.warn("[Reticle:Clipboard] Copy output parse error:", err);
        }
    }

    function _maybeFinalizeCopy() {
        if (_copyProcExited && _copyStdoutDone) {
            _finalizeCopy();
        }
    }

    Connections {
        target: ShellState

        function onClipboardOverlayOpenChanged() {
            if (ShellState.clipboardOverlayOpen) {
                clipSvc.ensureWatchers();
                clipSvc.refresh();
            }
        }
    }

    Timer {
        id: opFallbackTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (clipSvc._opProcExited) {
                clipSvc._finalizeOp();
            }
        }
    }

    Timer {
        id: copyFallbackTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (clipSvc._copyProcExited) {
                clipSvc._finalizeCopy();
            }
        }
    }

    Process {
        id: watcherProc
    }

    Process {
        id: opProc

        stdout: StdioCollector {
            id: opStdout
            onStreamFinished: {
                clipSvc._opRawStdout = opStdout.text;
                clipSvc._opStdoutDone = true;
                clipSvc._maybeFinalizeOp();
            }
        }

        stderr: StdioCollector {
            id: opStderr
            onStreamFinished: {
                const err = String(opStderr.text || "").trim();
                if (err.length > 0) {
                    console.warn("[Reticle:Clipboard] stderr:", err);
                }
            }
        }

        onExited: () => {
            clipSvc._opProcExited = true;
            if (clipSvc._opStdoutDone) {
                clipSvc._finalizeOp();
            } else {
                opFallbackTimer.restart();
            }
        }
    }

    Process {
        id: copyProc

        stdout: StdioCollector {
            id: copyStdout
            onStreamFinished: {
                clipSvc._copyRawStdout = copyStdout.text;
                clipSvc._copyStdoutDone = true;
                clipSvc._maybeFinalizeCopy();
            }
        }

        onExited: () => {
            clipSvc._copyProcExited = true;
            if (clipSvc._copyStdoutDone) {
                clipSvc._finalizeCopy();
            } else {
                copyFallbackTimer.restart();
            }
        }
    }

    Process {
        id: notifyProc
    }

    Timer {
        id: startupWatcherTimer
        interval: 2200
        repeat: false
        onTriggered: clipSvc.ensureWatchers()
    }

    Component.onCompleted: {
        startupWatcherTimer.restart();
    }

    Component.onDestruction: {
        startupWatcherTimer.stop();
        opFallbackTimer.stop();
        copyFallbackTimer.stop();
        watcherProc.running = false;
        opProc.running = false;
        copyProc.running = false;
        notifyProc.running = false;
    }
}
