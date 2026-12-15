pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: dlService

    // =========================================================================
    // PUBLIC REACTIVE DOWNLOAD STATE
    // =========================================================================
    property var downloads: []
    readonly property int activeCount: downloads ? downloads.length : 0
    readonly property bool hasActiveDownloads: activeCount > 0

    property int selectedIndex: 0
    property bool completing: false
    property var _completedSnapshot: null

    readonly property var activeDownload: {
        if (downloads && downloads.length > 0) {
            const idx = Math.max(0, Math.min(selectedIndex, downloads.length - 1));
            return downloads[idx];
        }
        if (completing && _completedSnapshot) {
            return _completedSnapshot;
        }
        return null;
    }

    readonly property real aggregateProgress: {
        if (completing) {
            return 1.0;
        }
        if (!downloads || downloads.length === 0) {
            return 0.0;
        }

        let totalBytesSum = 0;
        let downloadedWithTotal = 0;
        let determinateCount = 0;
        let progressSum = 0.0;

        for (let i = 0; i < downloads.length; ++i) {
            const d = downloads[i];
            if (!d) {
                continue;
            }
            const p = Number(d.progress);
            const tot = Number(d.totalBytes) || 0;
            const cur = Number(d.downloadedBytes) || 0;
            if (!isNaN(p) && p >= 0.0) {
                determinateCount += 1;
                progressSum += Math.max(0.0, Math.min(1.0, p));
                if (tot > 0) {
                    totalBytesSum += tot;
                    downloadedWithTotal += Math.min(tot, Math.max(0, cur));
                }
            }
        }

        if (determinateCount === 0) {
            return -1.0;
        }
        if (determinateCount === downloads.length && totalBytesSum > 0) {
            return Math.max(0.0, Math.min(1.0, downloadedWithTotal / totalBytesSum));
        }
        return Math.max(0.0, Math.min(1.0, progressSum / determinateCount));
    }

    readonly property string watcherScriptPath: {
        const raw = Qt.resolvedUrl("../scripts/download_watcher.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    // Internal tracking for abort vs natural completion & process lifecycle
    property bool _destroying: false
    property bool _wasActive: false
    property var _abortedPaths: ({})
    property var _lastActiveItem: null
    property string _selectedId: ""

    // =========================================================================
    // HELPERS
    // =========================================================================
    function formatBytes(bytes) {
        const val = Number(bytes);
        if (isNaN(val) || val <= 0) {
            return "0 B";
        }
        if (val < 1024) {
            return Math.round(val) + " B";
        }
        const units = ["KB", "MB", "GB", "TB"];
        let scaled = val / 1024.0;
        let uIdx = 0;
        while (scaled >= 1024.0 && uIdx < units.length - 1) {
            scaled /= 1024.0;
            uIdx += 1;
        }
        const decimals = scaled >= 100.0 ? 0 : (scaled >= 10.0 ? 1 : 2);
        return scaled.toFixed(decimals) + " " + units[uIdx];
    }

    function selectNext() {
        if (!downloads || downloads.length <= 1) {
            return;
        }
        const nextIdx = (selectedIndex + 1) % downloads.length;
        selectedIndex = nextIdx;
        _selectedId = downloads[nextIdx] ? String(downloads[nextIdx].id || "") : "";
    }

    function selectPrev() {
        if (!downloads || downloads.length <= 1) {
            return;
        }
        const nextIdx = (selectedIndex - 1 + downloads.length) % downloads.length;
        selectedIndex = nextIdx;
        _selectedId = downloads[nextIdx] ? String(downloads[nextIdx].id || "") : "";
    }

    function abortDownload(dl) {
        const target = dl || activeDownload;
        if (!target || !target.path) {
            return false;
        }
        if (completing && !hasActiveDownloads) {
            completionHoldTimer.stop();
            completing = false;
            _completedSnapshot = null;
            ShellState.closeIsland("downloads");
            return true;
        }

        const nextAborted = Object.assign({}, _abortedPaths);
        nextAborted[String(target.path)] = Date.now();
        _abortedPaths = nextAborted;

        const cmd = {
            cmd: "abort",
            path: String(target.path),
            pid: Number(target.pid) || 0,
            ownerType: String(target.ownerType || "unknown")
        };

        if (watcherProc.running) {
            watcherProc.write(JSON.stringify(cmd) + "\n");
            return true;
        }
        return false;
    }

    // =========================================================================
    // SNAPSHOT INGESTION & AUTO-ACTIVATE / AUTO-HIDE LIFECYCLE
    // =========================================================================
    function _normalizeEntry(raw) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const p = String(raw.path || "").trim();
        if (p.length === 0) {
            return null;
        }
        const rawProgress = Number(raw.progress);
        return {
            id: String(raw.id || p),
            path: p,
            fileName: String(raw.fileName || "Download"),
            fileFormat: String(raw.fileFormat || "FILE").toUpperCase(),
            downloadedBytes: Math.max(0, Number(raw.downloadedBytes) || 0),
            totalBytes: Math.max(0, Number(raw.totalBytes) || 0),
            progress: (!isNaN(rawProgress) && rawProgress >= 0) ? Math.min(1.0, rawProgress) : -1,
            speedBps: Math.max(0, Number(raw.speedBps) || 0),
            pid: Math.max(0, Math.round(Number(raw.pid) || 0)),
            ownerType: String(raw.ownerType || "unknown")
        };
    }

    function _handleWatcherLine(line) {
        const trimmed = String(line || "").trim();
        if (trimmed.length === 0) {
            return;
        }
        let parsed = null;
        try {
            parsed = JSON.parse(trimmed);
        } catch (e) {
            console.warn("[Reticle:Downloads] Invalid watcher JSON:", e);
            return;
        }
        if (!parsed || !Array.isArray(parsed.downloads)) {
            return;
        }

        const normalized = [];
        for (let i = 0; i < parsed.downloads.length; ++i) {
            const item = _normalizeEntry(parsed.downloads[i]);
            if (item) {
                normalized.push(item);
            }
        }

        const prevSelected = activeDownload;
        if (normalized.length > 0) {
            let nextIdx = 0;
            if (_selectedId.length > 0) {
                for (let j = 0; j < normalized.length; ++j) {
                    if (normalized[j].id === _selectedId) {
                        nextIdx = j;
                        break;
                    }
                }
            } else {
                nextIdx = Math.max(0, Math.min(selectedIndex, normalized.length - 1));
            }
            selectedIndex = nextIdx;
            _selectedId = normalized[nextIdx].id;
            _lastActiveItem = normalized[nextIdx];
        } else {
            if (prevSelected) {
                _lastActiveItem = prevSelected;
            }
            selectedIndex = 0;
            _selectedId = "";
        }

        downloads = normalized;
    }

    function _syncDockOnHydration() {
        if (!ShellState.hydrated) {
            return;
        }
        if (hasActiveDownloads && !ShellState.isActive("downloads")) {
            ShellState.activateIsland("downloads");
        }
    }

    onHasActiveDownloadsChanged: {
        if (hasActiveDownloads && !_wasActive) {
            // false -> true: immediately dock island and cancel any pending completion hold
            _wasActive = true;
            _abortedPaths = ({});
            completionHoldTimer.stop();
            completing = false;
            _completedSnapshot = null;

            if (ShellState.hydrated) {
                ShellState.activateIsland("downloads");
            }
        } else if (!hasActiveDownloads && _wasActive) {
            // true -> false: immediate close if aborted, else 1000ms completion hold at 100%
            _wasActive = false;
            const snap = _lastActiveItem;
            const nowMs = Date.now();
            const abortedTs = (snap && snap.path && _abortedPaths[snap.path]) ? Number(_abortedPaths[snap.path]) : 0;
            const wasAborted = abortedTs > 0 && (nowMs - abortedTs) < 2500;
            _abortedPaths = ({});

            if (wasAborted) {
                completionHoldTimer.stop();
                completing = false;
                _completedSnapshot = null;
                ShellState.closeIsland("downloads");
            } else {
                if (snap) {
                    const finalTotal = snap.totalBytes > 0 ? snap.totalBytes : snap.downloadedBytes;
                    _completedSnapshot = {
                        id: snap.id,
                        path: snap.path,
                        fileName: snap.fileName,
                        fileFormat: snap.fileFormat,
                        downloadedBytes: finalTotal,
                        totalBytes: finalTotal,
                        progress: 1.0,
                        speedBps: 0,
                        pid: 0,
                        ownerType: snap.ownerType
                    };
                }
                completing = true;
                completionHoldTimer.restart();
            }
        }
    }

    Connections {
        target: ShellState
        function onHydratedChanged() {
            dlService._syncDockOnHydration();
        }
    }

    Timer {
        id: completionHoldTimer
        interval: 1000
        repeat: false
        onTriggered: {
            dlService.completing = false;
            dlService._completedSnapshot = null;
            if (!dlService.hasActiveDownloads) {
                ShellState.closeIsland("downloads");
            }
        }
    }

    Timer {
        id: restartTimer
        interval: 2500
        repeat: false
        onTriggered: {
            if (!dlService._destroying && !watcherProc.running) {
                watcherProc.running = true;
            }
        }
    }

    Process {
        id: watcherProc
        command: ["python3", "-u", dlService.watcherScriptPath]
        stdinEnabled: true
        running: true

        stdout: SplitParser {
            onRead: line => dlService._handleWatcherLine(line)
        }

        onExited: (exitCode, exitStatus) => {
            if (!dlService._destroying) {
                console.warn("[Reticle:Downloads] Watcher exited (" + exitCode + "), restarting...");
                restartTimer.restart();
            }
        }
    }

    Component.onDestruction: {
        _destroying = true;
        completionHoldTimer.stop();
        restartTimer.stop();
        watcherProc.running = false;
    }
}
