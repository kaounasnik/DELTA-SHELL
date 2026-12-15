pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: agySvc

    // =========================================================================
    // PUBLIC REACTIVE ANTIGRAVITY QUOTA STATE (DEMAND-DRIVEN, 5-MINUTE CACHE)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("antigravity")

    property var quotas: []
    property string status: "idle" // "idle" | "ok" | "unauthenticated" | "unavailable"
    property string source: "agy"
    property bool loading: false
    property real updatedAtMs: 0
    property real nowMs: Date.now()

    readonly property bool hasData: status === "ok" && quotas.length > 0

    // Lowest remaining percentage across all active quota windows (headline metric)
    readonly property int primaryRemainingPct: {
        if (!quotas || quotas.length === 0) {
            return -1;
        }
        let lowest = 100;
        for (let i = 0; i < quotas.length; ++i) {
            const pct = Number(quotas[i].remainingPct);
            if (isFinite(pct)) {
                lowest = Math.min(lowest, Math.max(0, Math.min(100, Math.round(pct))));
            }
        }
        return lowest;
    }

    // Top 2 headline bars for the extended hover pill (prioritizes lowest-remaining group's 5h & weekly)
    readonly property var summaryQuotas: {
        if (!quotas || quotas.length === 0) {
            return [];
        }
        if (quotas.length <= 2) {
            return quotas;
        }
        // Pick the group with the lowest remaining quota so active usage is always front-and-center
        let focusGroup = quotas[0].modelGroup || "";
        let lowest = 101;
        for (let i = 0; i < quotas.length; ++i) {
            const pct = Number(quotas[i].remainingPct);
            if (isFinite(pct) && pct < lowest) {
                lowest = pct;
                focusGroup = quotas[i].modelGroup || "";
            }
        }
        const picked = [];
        for (let j = 0; j < quotas.length; ++j) {
            if ((quotas[j].modelGroup || "") === focusGroup) {
                picked.push(quotas[j]);
                if (picked.length === 2) {
                    break;
                }
            }
        }
        if (picked.length < 2) {
            for (let k = 0; k < quotas.length && picked.length < 2; ++k) {
                if (picked.indexOf(quotas[k]) === -1) {
                    picked.push(quotas[k]);
                }
            }
        }
        return picked;
    }

    readonly property string lastUpdatedText: {
        if (loading && !hasData) {
            return "Updating...";
        }
        if (updatedAtMs <= 0) {
            return "--";
        }
        const diffSec = Math.max(0, Math.floor((nowMs - updatedAtMs) / 1000));
        if (diffSec < 45) {
            return "Just now";
        }
        const mins = Math.floor(diffSec / 60);
        if (mins < 60) {
            return mins + "m ago";
        }
        const hrs = Math.floor(mins / 60);
        if (hrs < 24) {
            return hrs + "h ago";
        }
        return Math.floor(hrs / 24) + "d ago";
    }

    // Internal cache & script paths
    readonly property real cacheTtlMs: 5 * 60 * 1000
    readonly property string cachePath: Quickshell.statePath("antigravity_quota.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/antigravity_quota.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _hydrated: false
    property bool _pendingForceRefresh: false

    // =========================================================================
    // CACHE & PROBE LOGIC
    // =========================================================================
    function _applySnapshot(obj, persist) {
        if (!obj || typeof obj !== "object") {
            return;
        }
        const st = typeof obj.status === "string" ? obj.status : "unavailable";
        const src = typeof obj.source === "string" ? obj.source : "agy";
        const ts = Number(obj.updatedAtMs) || Date.now();
        const rawQuotas = Array.isArray(obj.quotas) ? obj.quotas : [];

        const normalized = [];
        for (let i = 0; i < rawQuotas.length; ++i) {
            const q = rawQuotas[i];
            if (!q || typeof q !== "object") {
                continue;
            }
            const pct = Number(q.remainingPct);
            if (!isFinite(pct)) {
                continue;
            }
            const clamped = Math.max(0, Math.min(100, Math.round(pct)));
            const group = String(q.modelGroup || "Antigravity");
            const win = String(q.window || "");
            const winLabel = String(q.windowLabel || (win === "5h" ? "5h" : (win === "weekly" ? "Weekly" : win)));
            normalized.push({
                id: String(q.id || ("q-" + i)),
                label: String(q.label || (group + (winLabel ? (" · " + winLabel) : ""))),
                modelGroup: group,
                fullGroupName: String(q.fullGroupName || group),
                window: win,
                windowLabel: winLabel,
                remainingPct: clamped,
                resetIn: String(q.resetIn || ""),
                resetTimeIso: String(q.resetTimeIso || "")
            });
        }

        // Preserve cached quotas if transient unavailable occurred, otherwise update cleanly
        if (st === "ok" && normalized.length > 0) {
            quotas = normalized;
            status = "ok";
            source = src;
            updatedAtMs = ts;
            nowMs = Date.now();
            if (persist) {
                cacheFile.setText(JSON.stringify({
                    status: "ok",
                    source: src,
                    updatedAtMs: ts,
                    quotas: normalized
                }, null, 2));
            }
        } else if (st === "unauthenticated") {
            quotas = [];
            status = "unauthenticated";
            source = src;
            updatedAtMs = ts;
            nowMs = Date.now();
            if (persist) {
                cacheFile.setText(JSON.stringify({
                    status: "unauthenticated",
                    source: src,
                    updatedAtMs: ts,
                    quotas: []
                }, null, 2));
            }
        } else {
            if (quotas.length === 0) {
                status = "unavailable";
                source = src;
            }
        }
    }

    function _cacheIsFresh() {
        return status === "ok" && quotas.length > 0 && updatedAtMs > 0
            && (Date.now() - updatedAtMs) < cacheTtlMs;
    }

    function _ensureFresh() {
        if (!islandActive || !_hydrated) {
            return;
        }
        if (_pendingForceRefresh || !_cacheIsFresh()) {
            _pendingForceRefresh = false;
            refresh();
        }
    }

    function refresh() {
        if (probeProc.running) {
            return;
        }
        if (!_hydrated) {
            _pendingForceRefresh = true;
            return;
        }
        loading = true;
        probeProc.command = ["python3", scriptPath];
        probeProc.running = true;
    }

    onIslandActiveChanged: {
        if (islandActive) {
            nowMs = Date.now();
            _ensureFresh();
        } else {
            probeProc.running = false;
            loading = false;
        }
    }

    // 5-minute refresh cadence strictly while mounted/open (zero idle polling)
    Timer {
        id: refreshTimer
        interval: agySvc.cacheTtlMs
        repeat: true
        running: agySvc.islandActive
        onTriggered: agySvc.refresh()
    }

    // Lightweight timestamp label tick strictly while mounted
    Timer {
        id: clockTickTimer
        interval: 60 * 1000
        repeat: true
        running: agySvc.islandActive && agySvc.updatedAtMs > 0
        onTriggered: agySvc.nowMs = Date.now()
    }

    FileView {
        id: cacheFile
        path: agySvc.cachePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const text = String(cacheFile.text() || "").trim();
            if (text.length > 0) {
                try {
                    const parsed = JSON.parse(text);
                    agySvc._applySnapshot(parsed, false);
                } catch (e) {
                    console.warn("[Reticle:Antigravity] Failed to parse antigravity_quota.json:", e);
                }
            }
            agySvc._hydrated = true;
            agySvc._ensureFresh();
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Antigravity] Cache load error:", FileViewError.toString(error));
            }
            agySvc._hydrated = true;
            agySvc._ensureFresh();
        }
    }

    Process {
        id: probeProc

        stdout: StdioCollector {
            id: probeStdout
            onStreamFinished: {
                const raw = String(probeStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    agySvc._applySnapshot(parsed, true);
                } catch (e) {
                    console.warn("[Reticle:Antigravity] Failed to parse quota JSON:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            agySvc.loading = false;
            if (exitCode !== 0 && !agySvc.hasData && agySvc.status === "idle") {
                agySvc.status = "unavailable";
            }
        }
    }

    Component.onDestruction: {
        refreshTimer.stop();
        clockTickTimer.stop();
        probeProc.running = false;
    }
}
