pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: pkgSvc

    // =========================================================================
    // PUBLIC REACTIVE PACKAGE TRACKING STATE (PERSISTED + DEMAND-DRIVEN)
    // =========================================================================
    readonly property bool islandActive: ShellState.isLive("packages")

    property var packages: []
    property string selectedPackageId: ""
    property bool refreshing: false
    property string refreshingPackageId: ""
    property string toastMessage: ""

    readonly property int count: packages ? packages.length : 0

    readonly property int selectedIndex: {
        if (!packages || packages.length === 0) {
            return -1;
        }
        for (let i = 0; i < packages.length; ++i) {
            if (packages[i].id === selectedPackageId) {
                return i;
            }
        }
        return 0;
    }

    readonly property var selectedPackage: {
        const idx = selectedIndex;
        if (idx < 0 || !packages || idx >= packages.length) {
            return null;
        }
        return packages[idx];
    }

    readonly property var defaultStepLabels: ["Origin", "In Country", "Courier"]
    readonly property real refreshIntervalMs: 30 * 60 * 1000
    readonly property string stateFilePath: Quickshell.statePath("packages.json")
    readonly property string scriptPath: {
        const raw = Qt.resolvedUrl("../scripts/package_tracker.py").toString();
        return raw.indexOf("file://") === 0 ? decodeURIComponent(raw.slice(7)) : raw;
    }

    property bool _hydrated: false
    property var _refreshQueue: []
    property string _activeJobId: ""

    // =========================================================================
    // NORMALIZATION & PERSISTENCE
    // =========================================================================
    function _normalizeUrl(rawUrl) {
        const u = String(rawUrl || "").trim();
        if (u.length === 0) {
            return "";
        }
        if (/^https?:\/\//i.test(u)) {
            return u;
        }
        return "https://" + u;
    }

    function _normalizePackage(raw, idx) {
        if (!raw || typeof raw !== "object") {
            return null;
        }
        const num = String(raw.trackingNumber || "").trim();
        if (num.length === 0) {
            return null;
        }
        const id = String(raw.id || ("pkg-" + Date.now() + "-" + idx));
        const label = String(raw.label || "").trim();
        const url = _normalizeUrl(raw.trackingUrl || "");
        const step = Math.max(0, Math.min(3, Math.round(Number(raw.step) || 0)));
        const labels = (Array.isArray(raw.stepLabels) && raw.stepLabels.length === 3)
            ? [String(raw.stepLabels[0]), String(raw.stepLabels[1]), String(raw.stepLabels[2])]
            : defaultStepLabels.slice();
        return {
            id: id,
            label: label,
            trackingNumber: num,
            trackingUrl: url,
            step: step,
            stepLabels: labels,
            statusDetail: String(raw.statusDetail || "").trim(),
            manualOverride: raw.manualOverride === true,
            lastCheckedMs: Number(raw.lastCheckedMs) || 0
        };
    }

    function _persist() {
        if (!_hydrated) {
            return;
        }
        const payload = {
            selectedPackageId: selectedPackageId,
            packages: packages
        };
        storeFile.setText(JSON.stringify(payload, null, 2));
    }

    function _findIndexById(id) {
        for (let i = 0; i < packages.length; ++i) {
            if (packages[i].id === id) {
                return i;
            }
        }
        return -1;
    }

    function _showToast(msg) {
        toastMessage = String(msg || "");
        if (toastMessage.length > 0) {
            toastClearTimer.restart();
        }
    }

    function displayNameFor(pkg) {
        if (!pkg) {
            return "";
        }
        return (pkg.label && pkg.label.length > 0) ? pkg.label : pkg.trackingNumber;
    }

    function defaultDetailForStep(step) {
        if (step === 1) return "Left origin";
        if (step === 2) return "In delivery country";
        if (step === 3) return "Handed to courier";
        return "Awaiting first scan";
    }

    // =========================================================================
    // CRUD & SELECTION API
    // =========================================================================
    function addPackage(label, trackingNumber, trackingUrl) {
        const num = String(trackingNumber || "").trim();
        if (num.length === 0) {
            return null;
        }
        const cleanLabel = String(label || "").trim();
        const cleanUrl = _normalizeUrl(trackingUrl);
        const newId = "pkg-" + Date.now() + "-" + Math.floor(Math.random() * 10000);

        const entry = {
            id: newId,
            label: cleanLabel,
            trackingNumber: num,
            trackingUrl: cleanUrl,
            step: 0,
            stepLabels: defaultStepLabels.slice(),
            statusDetail: cleanUrl.length > 0 ? "Checking status..." : "Tracking saved",
            manualOverride: false,
            lastCheckedMs: 0
        };

        const next = packages.slice();
        next.unshift(entry);
        packages = next;
        selectedPackageId = newId;
        _persist();

        if (cleanUrl.length > 0) {
            refreshPackage(newId, true);
        }
        return entry;
    }

    function updatePackage(id, label, trackingNumber, trackingUrl) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return addPackage(label, trackingNumber, trackingUrl);
        }
        const num = String(trackingNumber || "").trim();
        if (num.length === 0) {
            return null;
        }
        const prev = packages[idx];
        const cleanUrl = _normalizeUrl(trackingUrl);
        const trackingChanged = prev.trackingNumber !== num || prev.trackingUrl !== cleanUrl;

        const updated = Object.assign({}, prev, {
            label: String(label || "").trim(),
            trackingNumber: num,
            trackingUrl: cleanUrl,
            manualOverride: trackingChanged ? false : prev.manualOverride
        });

        const next = packages.slice();
        next[idx] = updated;
        packages = next;
        selectedPackageId = id;
        _persist();

        if (cleanUrl.length > 0 && trackingChanged) {
            refreshPackage(id, true);
        }
        return updated;
    }

    function removePackage(id) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return false;
        }
        const next = packages.slice();
        next.splice(idx, 1);
        packages = next;

        if (selectedPackageId === id) {
            if (next.length === 0) {
                selectedPackageId = "";
            } else {
                const fallbackIdx = Math.min(idx, next.length - 1);
                selectedPackageId = next[fallbackIdx].id;
            }
        }
        _persist();
        return true;
    }

    function selectPackage(id) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return false;
        }
        if (selectedPackageId !== id) {
            selectedPackageId = id;
            _persist();
        }
        return true;
    }

    function selectPrev() {
        if (!packages || packages.length <= 1) {
            return;
        }
        const cur = selectedIndex;
        const nextIdx = (cur - 1 + packages.length) % packages.length;
        selectedPackageId = packages[nextIdx].id;
        _persist();
    }

    function selectNext() {
        if (!packages || packages.length <= 1) {
            return;
        }
        const cur = selectedIndex;
        const nextIdx = (cur + 1) % packages.length;
        selectedPackageId = packages[nextIdx].id;
        _persist();
    }

    // Clicking a checkpoint circle sets that step manually (clicking the active step again steps back by 1)
    function setManualStep(id, targetStep) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return false;
        }
        const prev = packages[idx];
        const clamped = Math.max(0, Math.min(3, Math.round(Number(targetStep) || 0)));
        const resolved = (prev.step === clamped && clamped > 0) ? (clamped - 1) : clamped;

        const updated = Object.assign({}, prev, {
            step: resolved,
            manualOverride: true,
            statusDetail: resolved > 0 ? (defaultDetailForStep(resolved) + " · manual") : "Awaiting first scan"
        });

        const next = packages.slice();
        next[idx] = updated;
        packages = next;
        _persist();
        return true;
    }

    // =========================================================================
    // ONE-CLICK OPEN LINK + WAYLAND CLIPBOARD COPY
    // =========================================================================
    function openTrackingLink(pkg) {
        const target = pkg || selectedPackage;
        if (!target) {
            return false;
        }
        const num = String(target.trackingNumber || "").trim();
        if (num.length > 0) {
            Quickshell.execDetached(["wl-copy", "--", num]);
            _showToast("Tracking # Copied");
        }
        const rawUrl = String(target.trackingUrl || "").trim();
        if (rawUrl.length > 0) {
            const finalUrl = rawUrl.indexOf("{code}") !== -1
                ? rawUrl.replace(/\{code\}/g, encodeURIComponent(num))
                : rawUrl;
            Quickshell.execDetached(["xdg-open", finalUrl]);
        }
        return true;
    }

    // =========================================================================
    // DEMAND-DRIVEN AUTOMATIC CHECKPOINT SCRAPER QUEUE
    // =========================================================================
    function refreshPackage(id, clearManual) {
        const idx = _findIndexById(id);
        if (idx === -1) {
            return;
        }
        const pkg = packages[idx];
        if (!pkg.trackingUrl || pkg.trackingUrl.length === 0) {
            return;
        }
        if (clearManual && pkg.manualOverride) {
            const next = packages.slice();
            next[idx] = Object.assign({}, pkg, { manualOverride: false });
            packages = next;
            _persist();
        }
        if (_activeJobId !== id && _refreshQueue.indexOf(id) === -1) {
            _refreshQueue = _refreshQueue.concat([id]);
        }
        _drainQueue();
    }

    function refreshAllAuto(onlyStale) {
        if (!islandActive || !packages || packages.length === 0) {
            return;
        }
        const now = Date.now();
        const toAdd = [];
        for (let i = 0; i < packages.length; ++i) {
            const pkg = packages[i];
            if (pkg.manualOverride || !pkg.trackingUrl || pkg.trackingUrl.length === 0) {
                continue;
            }
            if (onlyStale && pkg.lastCheckedMs > 0 && (now - pkg.lastCheckedMs) < refreshIntervalMs) {
                continue;
            }
            if (_activeJobId !== pkg.id && _refreshQueue.indexOf(pkg.id) === -1) {
                toAdd.push(pkg.id);
            }
        }
        if (toAdd.length > 0) {
            _refreshQueue = _refreshQueue.concat(toAdd);
            _drainQueue();
        }
    }

    function _drainQueue() {
        if (trackerProc.running) {
            return;
        }
        while (_refreshQueue.length > 0) {
            const nextId = _refreshQueue[0];
            _refreshQueue = _refreshQueue.slice(1);
            const idx = _findIndexById(nextId);
            if (idx === -1) {
                continue;
            }
            const pkg = packages[idx];
            if (!pkg.trackingUrl || pkg.trackingUrl.length === 0) {
                continue;
            }
            _activeJobId = nextId;
            refreshingPackageId = nextId;
            refreshing = true;
            trackerProc.command = [
                "python3",
                scriptPath,
                pkg.trackingNumber,
                pkg.trackingUrl
            ];
            trackerProc.running = true;
            return;
        }
        _activeJobId = "";
        refreshingPackageId = "";
        refreshing = false;
    }

    function _applyScrapeResult(jobId, res) {
        const idx = _findIndexById(jobId);
        if (idx === -1 || !res || typeof res !== "object") {
            return;
        }
        const prev = packages[idx];
        const checkedMs = Number(res.checkedAtMs) || Date.now();

        if (res.ok === true) {
            const scrapedStep = Math.max(0, Math.min(3, Math.round(Number(res.step) || 0)));
            // Never regress an auto-detected step unless starting from 0
            const nextStep = Math.max(prev.step, scrapedStep);
            const detail = String(res.statusDetail || "").trim() || defaultDetailForStep(nextStep);
            const updated = Object.assign({}, prev, {
                step: nextStep,
                statusDetail: detail,
                lastCheckedMs: checkedMs
            });
            const next = packages.slice();
            next[idx] = updated;
            packages = next;
            _persist();
        } else {
            // Cloudflare/JS gate or transient error: preserve existing step strictly untouched
            const reason = String(res.reason || "");
            let nextDetail = prev.statusDetail;
            if (nextDetail === "Checking status..." || nextDetail.length === 0) {
                nextDetail = (reason === "cloudflare_or_js")
                    ? "Carrier protected · tap step or open link"
                    : "Unable to reach carrier · tap step or open link";
            }
            const updated = Object.assign({}, prev, {
                statusDetail: nextDetail,
                lastCheckedMs: checkedMs
            });
            const next = packages.slice();
            next[idx] = updated;
            packages = next;
            _persist();
        }
    }

    // =========================================================================
    // LIFECYCLE & TIMERS (ZERO IDLE POLLING WHEN UNMOUNTED)
    // =========================================================================
    onIslandActiveChanged: {
        if (islandActive) {
            if (_hydrated) {
                refreshAllAuto(true);
            }
        } else {
            _refreshQueue = [];
            trackerProc.running = false;
            _activeJobId = "";
            refreshingPackageId = "";
            refreshing = false;
        }
    }

    Timer {
        id: autoRefreshTimer
        interval: pkgSvc.refreshIntervalMs
        repeat: true
        running: pkgSvc.islandActive && pkgSvc.count > 0
        onTriggered: pkgSvc.refreshAllAuto(false)
    }

    Timer {
        id: toastClearTimer
        interval: 2200
        repeat: false
        onTriggered: pkgSvc.toastMessage = ""
    }

    FileView {
        id: storeFile
        path: pkgSvc.stateFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const raw = String(storeFile.text() || "").trim();
            if (raw.length > 0) {
                try {
                    const parsed = JSON.parse(raw);
                    const rawList = Array.isArray(parsed)
                        ? parsed
                        : (parsed && Array.isArray(parsed.packages) ? parsed.packages : []);
                    const list = [];
                    for (let i = 0; i < rawList.length; ++i) {
                        const norm = pkgSvc._normalizePackage(rawList[i], i);
                        if (norm) {
                            list.push(norm);
                        }
                    }
                    pkgSvc.packages = list;
                    const savedSel = (parsed && typeof parsed.selectedPackageId === "string")
                        ? parsed.selectedPackageId
                        : "";
                    if (savedSel.length > 0 && pkgSvc._findIndexById(savedSel) !== -1) {
                        pkgSvc.selectedPackageId = savedSel;
                    } else {
                        pkgSvc.selectedPackageId = list.length > 0 ? list[0].id : "";
                    }
                } catch (e) {
                    console.warn("[Reticle:Packages] Failed to parse packages.json:", e);
                }
            }
            pkgSvc._hydrated = true;
            if (pkgSvc.islandActive) {
                pkgSvc.refreshAllAuto(true);
            }
        }

        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:Packages] Store load error:", FileViewError.toString(error));
            }
            pkgSvc._hydrated = true;
        }
    }

    Process {
        id: trackerProc

        stdout: StdioCollector {
            id: trackerStdout
            onStreamFinished: {
                const raw = String(trackerStdout.text || "").trim();
                const finishedId = pkgSvc._activeJobId;
                if (raw.length === 0 || finishedId.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    pkgSvc._applyScrapeResult(finishedId, parsed);
                } catch (e) {
                    console.warn("[Reticle:Packages] Failed to parse tracker JSON:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            pkgSvc._activeJobId = "";
            pkgSvc._drainQueue();
        }
    }

    Component.onDestruction: {
        autoRefreshTimer.stop();
        toastClearTimer.stop();
        _refreshQueue = [];
        trackerProc.running = false;
    }
}
