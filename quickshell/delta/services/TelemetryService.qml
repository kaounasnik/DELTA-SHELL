pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: telemetry

    readonly property int historyLimit: 45

    // =========================================================================
    // DEMAND-DRIVEN ACTIVITY FLAGS (ZERO IDLE POLLING)
    // =========================================================================
    readonly property bool cpuActive: ShellState.dockedIds.indexOf("cpu") !== -1
        || ShellState.detachedIds.indexOf("cpu") !== -1
    readonly property bool gpuActive: ShellState.dockedIds.indexOf("gpu") !== -1
        || ShellState.detachedIds.indexOf("gpu") !== -1
    readonly property bool memoryActive: ShellState.dockedIds.indexOf("memory") !== -1
        || ShellState.detachedIds.indexOf("memory") !== -1
    readonly property bool memoryExpanded: (ShellState.expandedId === "memory")
        || (ShellState.detachedIds.indexOf("memory") !== -1
            && ShellState.detachedMap["memory"] === "expanded")
    readonly property bool netActive: ShellState.dockedIds.indexOf("netusage") !== -1
        || ShellState.detachedIds.indexOf("netusage") !== -1
    readonly property bool diskActive: ShellState.dockedIds.indexOf("disk") !== -1
        || ShellState.detachedIds.indexOf("disk") !== -1

    // =========================================================================
    // CPU STATE
    // =========================================================================
    property int cpuUsage: 0
    property int cpuTemp: -1
    readonly property string cpuTempText: cpuTemp >= 0 ? (cpuTemp + "°C") : "--°C"
    property string cpuModel: "Processor"
    property var cpuHistory: []

    property bool _cpuInitialized: false
    property string _cpuTempPath: ""
    property real _prevCpuTotal: 0
    property real _prevCpuIdle: 0

    // =========================================================================
    // GPU STATE
    // =========================================================================
    property bool gpuAvailable: false
    property string gpuBackend: ""
    property int gpuUsage: 0
    property int gpuTemp: -1
    readonly property string gpuTempText: gpuTemp >= 0 ? (gpuTemp + "°C") : "--°C"
    property string gpuModel: "Graphics"
    property var gpuHistory: []

    property bool _gpuDetected: false
    property string _gpuCardPath: ""
    property string _gpuTempPath: ""
    property real _prevGpuRc6Ms: -1
    property real _prevGpuWallMs: -1

    // =========================================================================
    // MEMORY STATE
    // =========================================================================
    property int memPercent: 0
    property real memUsedGb: 0.0
    property real memAvailableGb: 0.0
    property real memTotalGb: 0.0
    property var topMemProcesses: []
    property int killingPid: -1

    // =========================================================================
    // NETWORK USAGE STATE
    // =========================================================================
    property real netDownBps: 0.0
    property real netUpBps: 0.0
    readonly property string netDownText: formatRate(netDownBps)
    readonly property string netUpText: formatRate(netUpBps)
    property real netSessionDownBytes: 0.0
    property real netSessionUpBytes: 0.0
    readonly property string netSessionDown: formatBytes(netSessionDownBytes)
    readonly property string netSessionUp: formatBytes(netSessionUpBytes)
    property real netPeakDownBps: 0.0
    property real netPeakUpBps: 0.0
    property string netInterface: "—"
    readonly property bool netDownActive: netDownBps >= 512
    readonly property bool netUpActive: netUpBps >= 512
    readonly property real netDownLevel: rateToBarLevel(netDownBps)
    readonly property real netUpLevel: rateToBarLevel(netUpBps)

    property real _prevNetRx: -1
    property real _prevNetTx: -1
    property real _prevNetTimeMs: 0

    // =========================================================================
    // DISK STATE
    // =========================================================================
    property string diskName: "System Disk"
    property string diskSource: ""
    property string diskMount: "/"
    property int diskPercent: 0
    property int diskUsedGb: 0
    property int diskAvailableGb: 0
    property int diskTotalGb: 0

    property bool _diskModelLoaded: false

    // =========================================================================
    // LIFECYCLE & REACTIVE DEMAND TRIGGERS
    // =========================================================================
    Component.onCompleted: {
        if (cpuActive) {
            startCpuTelemetry();
        }
        if (gpuActive) {
            startGpuTelemetry();
        }
        if (memoryActive) {
            sampleMemory();
        }
        if (memoryExpanded) {
            sampleTopProcesses();
        }
        if (netActive) {
            sampleNetwork();
        }
        if (diskActive) {
            startDiskTelemetry();
        }
    }

    Component.onDestruction: {
        cpuTimer.stop();
        cpuKickTimer.stop();
        gpuTimer.stop();
        gpuKickTimer.stop();
        memTimer.stop();
        topProcTimer.stop();
        killRefreshTimer.stop();
        netTimer.stop();
        diskTimer.stop();

        if (cpuInitProc.running) cpuInitProc.running = false;
        if (cpuSampleProc.running) cpuSampleProc.running = false;
        if (gpuDetectProc.running) gpuDetectProc.running = false;
        if (gpuSampleProc.running) gpuSampleProc.running = false;
        if (memSampleProc.running) memSampleProc.running = false;
        if (topProcProc.running) topProcProc.running = false;
        if (killProc.running) killProc.running = false;
        if (netSampleProc.running) netSampleProc.running = false;
        if (diskModelProc.running) diskModelProc.running = false;
        if (diskSampleProc.running) diskSampleProc.running = false;
    }

    onCpuActiveChanged: {
        if (cpuActive) {
            startCpuTelemetry();
        } else {
            cpuKickTimer.stop();
            _prevCpuTotal = 0;
            _prevCpuIdle = 0;
        }
    }

    onGpuActiveChanged: {
        if (gpuActive) {
            startGpuTelemetry();
        } else {
            gpuKickTimer.stop();
            _prevGpuRc6Ms = -1;
            _prevGpuWallMs = -1;
        }
    }

    onMemoryActiveChanged: {
        if (memoryActive) {
            sampleMemory();
        }
    }

    onMemoryExpandedChanged: {
        if (memoryExpanded) {
            sampleTopProcesses();
        } else {
            killRefreshTimer.stop();
        }
    }

    onNetActiveChanged: {
        if (netActive) {
            _prevNetRx = -1;
            _prevNetTx = -1;
            _prevNetTimeMs = 0;
            sampleNetwork();
        } else {
            netDownBps = 0;
            netUpBps = 0;
            _prevNetRx = -1;
            _prevNetTx = -1;
            _prevNetTimeMs = 0;
        }
    }

    onDiskActiveChanged: {
        if (diskActive) {
            startDiskTelemetry();
        }
    }

    // =========================================================================
    // HELPERS
    // =========================================================================
    function appendHistory(arr, value) {
        const clamped = Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
        const next = arr ? arr.slice() : [];
        next.push(clamped);
        if (next.length > historyLimit) {
            next.splice(0, next.length - historyLimit);
        }
        return next;
    }

    function cleanCpuModelName(raw) {
        if (!raw) {
            return "Processor";
        }
        let s = String(raw).trim();
        s = s.replace(/\(R\)/gi, "");
        s = s.replace(/\(TM\)/gi, "");
        s = s.replace(/\bCPU\b/g, "");
        s = s.replace(/@\s*[0-9.]+\s*[GM]Hz/gi, "");
        s = s.replace(/\bwith\s+Radeon.*$/i, "");
        s = s.replace(/\b[0-9]+-Core\s+Processor\b/i, "");
        s = s.replace(/\bProcessor\b/i, "");
        s = s.replace(/\s+/g, " ").trim();
        return s.length > 0 ? s : "Processor";
    }

    function cleanGpuModelName(raw, vendorHint) {
        if (!raw) {
            return vendorHint ? (vendorHint + " Graphics") : "Graphics";
        }
        let s = String(raw).trim();
        // Prefer bracketed marketing name from lspci e.g. "Alder Lake-UP3 GT2 [Iris Xe Graphics]"
        const bracketMatch = s.match(/\[([^\]]+)\]/);
        if (bracketMatch && bracketMatch[1] && bracketMatch[1].trim().length > 2) {
            s = bracketMatch[1].trim();
        }
        s = s.replace(/\(R\)/gi, "").replace(/\(TM\)/gi, "");
        s = s.replace(/\s+/g, " ").trim();
        if (vendorHint && s.toLowerCase().indexOf(vendorHint.toLowerCase()) === -1) {
            s = vendorHint + " " + s;
        }
        return s.length > 0 ? s : "Graphics";
    }

    function formatRate(bps) {
        const v = Math.max(0, Number(bps) || 0);
        if (v < 1024) {
            return Math.round(v) + " B/s";
        }
        if (v < 1024 * 1024) {
            const kb = v / 1024.0;
            return (kb >= 100 ? Math.round(kb) : kb.toFixed(kb >= 10 ? 0 : 1)) + " KB/s";
        }
        if (v < 1024 * 1024 * 1024) {
            const mb = v / (1024.0 * 1024.0);
            return (mb >= 100 ? Math.round(mb) : mb.toFixed(1)) + " MB/s";
        }
        const gb = v / (1024.0 * 1024.0 * 1024.0);
        return gb.toFixed(2) + " GB/s";
    }

    function formatBytes(bytes) {
        const v = Math.max(0, Number(bytes) || 0);
        if (v < 1024) {
            return Math.round(v) + " B";
        }
        if (v < 1024 * 1024) {
            return Math.round(v / 1024.0) + " KB";
        }
        if (v < 1024 * 1024 * 1024) {
            const mb = v / (1024.0 * 1024.0);
            return (mb >= 100 ? Math.round(mb) : mb.toFixed(1)) + " MB";
        }
        const gb = v / (1024.0 * 1024.0 * 1024.0);
        return (gb >= 100 ? Math.round(gb) : gb.toFixed(2)) + " GB";
    }

    function rateToBarLevel(bps) {
        const v = Math.max(0, Number(bps) || 0);
        if (v < 256) {
            return 0.0;
        }
        // Smooth log10 curve: 1 KB/s -> ~0.12, 100 KB/s -> ~0.46, 10 MB/s -> ~0.82, 100 MB/s -> 1.0
        const logVal = Math.log(v / 256.0) / Math.log(100.0 * 1024.0 * 1024.0 / 256.0);
        return Math.max(0.05, Math.min(1.0, logVal));
    }

    function formatProcMem(rssMb) {
        if (rssMb >= 1024.0) {
            return (rssMb / 1024.0).toFixed(1) + " GB";
        }
        return Math.round(rssMb) + " MB";
    }

    // =========================================================================
    // CPU SAMPLING
    // =========================================================================
    function startCpuTelemetry() {
        if (!_cpuInitialized) {
            if (!cpuInitProc.running) {
                cpuInitProc.running = true;
            }
        } else {
            sampleCpu();
        }
    }

    function sampleCpu() {
        if (!cpuActive || cpuSampleProc.running) {
            return;
        }
        const tempArg = _cpuTempPath;
        cpuSampleProc.command = [
            "sh", "-c",
            "head -n 1 /proc/stat; printf '---\\n'; if [ -n \"$1\" ] && [ -r \"$1\" ]; then cat \"$1\"; fi",
            "_", tempArg
        ];
        cpuSampleProc.running = true;
    }

    function parseCpuInit(raw) {
        const lines = (raw || "").split("\n");
        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.indexOf("MODEL=") === 0) {
                cpuModel = cleanCpuModelName(line.slice(6));
            } else if (line.indexOf("TEMP=") === 0) {
                _cpuTempPath = line.slice(5).trim();
            }
        }
        _cpuInitialized = true;
        if (cpuActive) {
            sampleCpu();
        }
    }

    function parseCpuSample(raw) {
        const parts = (raw || "").split("---");
        const statLine = (parts[0] || "").trim();
        if (statLine.indexOf("cpu") === 0) {
            const cols = statLine.split(/\s+/);
            if (cols.length >= 5) {
                const user = Number(cols[1]) || 0;
                const nice = Number(cols[2]) || 0;
                const sys = Number(cols[3]) || 0;
                const idle = Number(cols[4]) || 0;
                const iowait = Number(cols[5]) || 0;
                const irq = Number(cols[6]) || 0;
                const softirq = Number(cols[7]) || 0;
                const steal = Number(cols[8]) || 0;

                const idleAll = idle + iowait;
                const total = user + nice + sys + idleAll + irq + softirq + steal;

                if (_prevCpuTotal > 0 && total > _prevCpuTotal) {
                    const dTotal = total - _prevCpuTotal;
                    const dIdle = Math.max(0, idleAll - _prevCpuIdle);
                    const pct = Math.max(0, Math.min(100, Math.round(100.0 * (dTotal - dIdle) / dTotal)));
                    cpuUsage = pct;
                    cpuHistory = appendHistory(cpuHistory, pct);
                } else if (_prevCpuTotal === 0 && cpuActive) {
                    cpuKickTimer.restart();
                }

                _prevCpuTotal = total;
                _prevCpuIdle = idleAll;
            }
        }

        if (parts.length > 1) {
            const rawTemp = Number((parts[1] || "").trim());
            if (!isNaN(rawTemp) && rawTemp > 0) {
                cpuTemp = rawTemp > 1000 ? Math.round(rawTemp / 1000.0) : Math.round(rawTemp);
            }
        }
    }

    // =========================================================================
    // GPU SAMPLING (NVIDIA -> AMD/INTEL DRM -> INTEL i915 RC6/FREQ)
    // =========================================================================
    function startGpuTelemetry() {
        if (!_gpuDetected) {
            if (!gpuDetectProc.running) {
                gpuDetectProc.running = true;
            }
        } else {
            sampleGpu();
        }
    }

    function sampleGpu() {
        if (!gpuActive || !gpuAvailable || gpuSampleProc.running) {
            return;
        }
        if (gpuBackend === "nvidia") {
            gpuSampleProc.command = [
                "nvidia-smi",
                "--query-gpu=utilization.gpu,temperature.gpu,name",
                "--format=csv,noheader,nounits"
            ];
            gpuSampleProc.running = true;
            return;
        }
        if (gpuBackend === "drm_busy") {
            gpuSampleProc.command = [
                "sh", "-c",
                "cat \"$1/device/gpu_busy_percent\" 2>/dev/null || echo 0; printf '\\n---\\n'; if [ -n \"$2\" ] && [ -r \"$2\" ]; then cat \"$2\"; fi",
                "_", _gpuCardPath, _gpuTempPath
            ];
            gpuSampleProc.running = true;
            return;
        }
        if (gpuBackend === "i915_rc6") {
            gpuSampleProc.command = [
                "sh", "-c",
                "cat \"$1/gt/gt0/rc6_residency_ms\" 2>/dev/null; printf '\\n'; date +%s%3N; printf '---\\n'; if [ -n \"$2\" ] && [ -r \"$2\" ]; then cat \"$2\"; fi",
                "_", _gpuCardPath, _gpuTempPath
            ];
            gpuSampleProc.running = true;
            return;
        }
        if (gpuBackend === "i915_freq") {
            gpuSampleProc.command = [
                "sh", "-c",
                "cat \"$1/gt_act_freq_mhz\" 2>/dev/null || echo 0; printf '\\n'; cat \"$1/gt_RP0_freq_mhz\" 2>/dev/null || echo 1000; printf '\\n---\\n'; if [ -n \"$2\" ] && [ -r \"$2\" ]; then cat \"$2\"; fi",
                "_", _gpuCardPath, _gpuTempPath
            ];
            gpuSampleProc.running = true;
            return;
        }
    }

    function parseGpuDetect(raw) {
        const lines = (raw || "").split("\n");
        let backend = "none";
        let card = "";
        let tempPath = "";
        let model = "";
        let vendor = "";

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.indexOf("BACKEND=") === 0) backend = line.slice(8).trim();
            else if (line.indexOf("CARD=") === 0) card = line.slice(5).trim();
            else if (line.indexOf("TEMP=") === 0) tempPath = line.slice(5).trim();
            else if (line.indexOf("MODEL=") === 0) model = line.slice(6).trim();
            else if (line.indexOf("VENDOR=") === 0) vendor = line.slice(7).trim();
        }

        gpuBackend = backend;
        _gpuCardPath = card;
        _gpuTempPath = tempPath;
        gpuAvailable = (backend !== "none" && backend.length > 0);
        if (model.length > 0) {
            gpuModel = cleanGpuModelName(model, vendor);
        } else if (vendor.length > 0) {
            gpuModel = vendor + " Graphics";
        } else {
            gpuModel = gpuAvailable ? "Graphics" : "No GPU Detected";
        }
        _gpuDetected = true;

        if (gpuActive && gpuAvailable) {
            sampleGpu();
        }
    }

    function parseGpuSample(raw) {
        const text = (raw || "").trim();
        if (text.length === 0) {
            return;
        }

        if (gpuBackend === "nvidia") {
            const firstLine = text.split("\n")[0];
            const cols = firstLine.split(",");
            if (cols.length >= 2) {
                const util = Math.max(0, Math.min(100, Math.round(Number(cols[0].trim()) || 0)));
                const temp = Math.round(Number(cols[1].trim()));
                gpuUsage = util;
                if (!isNaN(temp) && temp > 0) {
                    gpuTemp = temp;
                }
                if (cols.length >= 3 && cols[2].trim().length > 0) {
                    gpuModel = cleanGpuModelName(cols.slice(2).join(",").trim(), "");
                }
                gpuHistory = appendHistory(gpuHistory, util);
            }
            return;
        }

        const sections = text.split("---");
        const mainLines = (sections[0] || "").trim().split("\n");
        const tempSection = sections.length > 1 ? (sections[1] || "").trim() : "";

        if (tempSection.length > 0) {
            const rawTemp = Number(tempSection);
            if (!isNaN(rawTemp) && rawTemp > 0) {
                gpuTemp = rawTemp > 1000 ? Math.round(rawTemp / 1000.0) : Math.round(rawTemp);
            }
        }

        if (gpuBackend === "drm_busy") {
            const busy = Math.max(0, Math.min(100, Math.round(Number(mainLines[0]) || 0)));
            gpuUsage = busy;
            gpuHistory = appendHistory(gpuHistory, busy);
            return;
        }

        if (gpuBackend === "i915_rc6" && mainLines.length >= 2) {
            const rc6Ms = Number(mainLines[0]);
            const wallMs = Number(mainLines[1]);
            if (!isNaN(rc6Ms) && !isNaN(wallMs)) {
                if (_prevGpuWallMs > 0 && wallMs > _prevGpuWallMs && _prevGpuRc6Ms >= 0) {
                    const dWall = wallMs - _prevGpuWallMs;
                    const dRc6 = Math.max(0, rc6Ms - _prevGpuRc6Ms);
                    const busyRatio = 1.0 - Math.min(1.0, dRc6 / dWall);
                    const util = Math.max(0, Math.min(100, Math.round(busyRatio * 100.0)));
                    gpuUsage = util;
                    gpuHistory = appendHistory(gpuHistory, util);
                } else if (_prevGpuWallMs < 0 && gpuActive) {
                    gpuKickTimer.restart();
                }
                _prevGpuRc6Ms = rc6Ms;
                _prevGpuWallMs = wallMs;
            }
            return;
        }

        if (gpuBackend === "i915_freq" && mainLines.length >= 2) {
            const act = Number(mainLines[0]) || 0;
            const maxF = Math.max(1, Number(mainLines[1]) || 1000);
            const util = Math.max(0, Math.min(100, Math.round((act / maxF) * 100.0)));
            gpuUsage = util;
            gpuHistory = appendHistory(gpuHistory, util);
        }
    }

    // =========================================================================
    // MEMORY & TOP PROCESSES SAMPLING
    // =========================================================================
    function sampleMemory() {
        if (!memoryActive || memSampleProc.running) {
            return;
        }
        memSampleProc.running = true;
    }

    function parseMemInfo(raw) {
        const lines = (raw || "").split("\n");
        let totalKb = 0;
        let availKb = -1;
        let freeKb = 0;
        let buffersKb = 0;
        let cachedKb = 0;

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i];
            if (line.indexOf("MemTotal:") === 0) {
                totalKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            } else if (line.indexOf("MemAvailable:") === 0) {
                availKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            } else if (line.indexOf("MemFree:") === 0) {
                freeKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            } else if (line.indexOf("Buffers:") === 0) {
                buffersKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            } else if (line.indexOf("Cached:") === 0) {
                cachedKb = parseInt(line.replace(/[^0-9]/g, ""), 10) || 0;
            }
        }

        if (totalKb <= 0) {
            return;
        }
        if (availKb < 0) {
            availKb = freeKb + buffersKb + cachedKb;
        }
        const usedKb = Math.max(0, totalKb - availKb);
        const kbPerGb = 1024.0 * 1024.0;

        memTotalGb = totalKb / kbPerGb;
        memAvailableGb = availKb / kbPerGb;
        memUsedGb = usedKb / kbPerGb;
        memPercent = Math.max(0, Math.min(100, Math.round((usedKb / totalKb) * 100.0)));
    }

    function sampleTopProcesses() {
        if (!memoryExpanded || topProcProc.running) {
            return;
        }
        topProcProc.running = true;
    }

    function parseTopProcesses(raw) {
        const lines = (raw || "").split("\n");
        const list = [];
        for (let i = 0; i < lines.length; ++i) {
            const trimmed = lines[i].trim();
            if (trimmed.length === 0) {
                continue;
            }
            const m = trimmed.match(/^(\d+)\s+(\d+)\s+(.+)$/);
            if (!m) {
                continue;
            }
            const pid = parseInt(m[1], 10);
            const rssKb = parseInt(m[2], 10);
            const name = m[3].trim();
            if (isNaN(pid) || isNaN(rssKb)) {
                continue;
            }
            const rssMb = rssKb / 1024.0;
            list.push({
                pid: pid,
                name: name,
                rssMb: rssMb,
                memText: formatProcMem(rssMb)
            });
        }
        topMemProcesses = list;
    }

    function killProcess(pid) {
        const target = parseInt(pid, 10);
        if (isNaN(target) || target <= 1 || killProc.running) {
            return false;
        }
        killingPid = target;
        killProc.command = ["kill", "-15", String(target)];
        killProc.running = true;
        return true;
    }

    // =========================================================================
    // NETWORK USAGE SAMPLING
    // =========================================================================
    function sampleNetwork() {
        if (!netActive || netSampleProc.running) {
            return;
        }
        netSampleProc.running = true;
    }

    function parseNetDev(raw) {
        const sections = (raw || "").split("---");
        const defaultIface = (sections[0] || "").trim();
        const devText = sections.length > 1 ? sections[1] : "";
        const lines = devText.split("\n");

        let totalRx = 0;
        let totalTx = 0;
        let fallbackIface = "";
        let fallbackRx = -1;

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            const colonIdx = line.indexOf(":");
            if (colonIdx <= 0) {
                continue;
            }
            const iface = line.slice(0, colonIdx).trim();
            if (iface === "lo") {
                continue;
            }
            const cols = line.slice(colonIdx + 1).trim().split(/\s+/);
            if (cols.length < 9) {
                continue;
            }
            const rx = Number(cols[0]) || 0;
            const tx = Number(cols[8]) || 0;
            totalRx += rx;
            totalTx += tx;

            if (rx > fallbackRx) {
                fallbackRx = rx;
                fallbackIface = iface;
            }
        }

        if (defaultIface.length > 0) {
            netInterface = defaultIface;
        } else if (fallbackIface.length > 0) {
            netInterface = fallbackIface;
        } else {
            netInterface = "Offline";
        }

        const nowMs = Date.now();
        if (_prevNetTimeMs > 0 && _prevNetRx >= 0 && _prevNetTx >= 0) {
            const dtSec = Math.max(0.2, (nowMs - _prevNetTimeMs) / 1000.0);
            const dRx = Math.max(0, totalRx - _prevNetRx);
            const dTx = Math.max(0, totalTx - _prevNetTx);

            netDownBps = dRx / dtSec;
            netUpBps = dTx / dtSec;
            netSessionDownBytes += dRx;
            netSessionUpBytes += dTx;

            if (netDownBps > netPeakDownBps) {
                netPeakDownBps = netDownBps;
            }
            if (netUpBps > netPeakUpBps) {
                netPeakUpBps = netUpBps;
            }
        }

        _prevNetRx = totalRx;
        _prevNetTx = totalTx;
        _prevNetTimeMs = nowMs;
    }

    // =========================================================================
    // DISK SAMPLING
    // =========================================================================
    function startDiskTelemetry() {
        sampleDisk();
        if (!_diskModelLoaded && !diskModelProc.running) {
            diskModelProc.running = true;
        }
    }

    function sampleDisk() {
        if (!diskActive || diskSampleProc.running) {
            return;
        }
        diskSampleProc.running = true;
    }

    function parseDiskSample(raw) {
        const lines = (raw || "").trim().split("\n");
        if (lines.length < 2) {
            return;
        }
        const cols = lines[lines.length - 1].trim().split(/\s+/);
        if (cols.length < 6) {
            return;
        }
        diskSource = cols[0];
        diskMount = cols[1];
        diskTotalGb = parseInt(cols[2].replace(/[^0-9]/g, ""), 10) || 0;
        diskUsedGb = parseInt(cols[3].replace(/[^0-9]/g, ""), 10) || 0;
        diskAvailableGb = parseInt(cols[4].replace(/[^0-9]/g, ""), 10) || 0;
        diskPercent = Math.max(0, Math.min(100, parseInt(cols[5].replace(/[^0-9]/g, ""), 10) || 0));
    }

    function parseDiskModel(raw) {
        const cleaned = (raw || "")
            .replace(/\\x20/g, " ")
            .replace(/\s+/g, " ")
            .trim();
        if (cleaned.length > 0) {
            diskName = cleaned;
        } else if (diskSource.length > 0) {
            const slash = diskSource.lastIndexOf("/");
            diskName = slash >= 0 ? diskSource.slice(slash + 1) : diskSource;
        } else {
            diskName = "System Disk";
        }
        _diskModelLoaded = true;
    }

    // =========================================================================
    // TIMERS (ALL STRICTLY DEMAND-DRIVEN)
    // =========================================================================
    Timer {
        id: cpuTimer
        interval: 1500
        repeat: true
        running: telemetry.cpuActive
        onTriggered: telemetry.sampleCpu()
    }

    Timer {
        id: cpuKickTimer
        interval: 260
        repeat: false
        onTriggered: telemetry.sampleCpu()
    }

    Timer {
        id: gpuTimer
        interval: 2000
        repeat: true
        running: telemetry.gpuActive && telemetry.gpuAvailable
        onTriggered: telemetry.sampleGpu()
    }

    Timer {
        id: gpuKickTimer
        interval: 320
        repeat: false
        onTriggered: telemetry.sampleGpu()
    }

    Timer {
        id: memTimer
        interval: 2000
        repeat: true
        running: telemetry.memoryActive
        onTriggered: telemetry.sampleMemory()
    }

    Timer {
        id: topProcTimer
        interval: 2500
        repeat: true
        running: telemetry.memoryExpanded
        onTriggered: telemetry.sampleTopProcesses()
    }

    Timer {
        id: killRefreshTimer
        interval: 350
        repeat: false
        onTriggered: {
            telemetry.killingPid = -1;
            telemetry.sampleMemory();
            telemetry.sampleTopProcesses();
        }
    }

    Timer {
        id: netTimer
        interval: 1000
        repeat: true
        running: telemetry.netActive
        onTriggered: telemetry.sampleNetwork()
    }

    Timer {
        id: diskTimer
        interval: 15000
        repeat: true
        running: telemetry.diskActive
        onTriggered: telemetry.sampleDisk()
    }

    // =========================================================================
    // SUBPROCESSES (ZERO RUNNING AT IDLE)
    // =========================================================================
    readonly property string _cpuInitScript: [
        "model=$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2-)",
        "printf 'MODEL=%s\\n' \"$model\"",
        "tpath=''",
        "for d in /sys/class/hwmon/hwmon*; do",
        "  [ -r \"$d/name\" ] || continue",
        "  nm=$(cat \"$d/name\" 2>/dev/null)",
        "  case \"$nm\" in",
        "    coretemp|k10temp|zenpower|cpu_thermal)",
        "      for lbl in \"$d\"/temp*_label; do",
        "        [ -r \"$lbl\" ] || continue",
        "        lv=$(cat \"$lbl\" 2>/dev/null)",
        "        case \"$lv\" in",
        "          *Package*|*Tctl*|*Tdie*|*CPU*)",
        "            cand=\"${lbl%_label}_input\"",
        "            [ -r \"$cand\" ] && tpath=\"$cand\" && break",
        "            ;;",
        "        esac",
        "      done",
        "      if [ -z \"$tpath\" ] && [ -r \"$d/temp1_input\" ]; then tpath=\"$d/temp1_input\"; fi",
        "      [ -n \"$tpath\" ] && break",
        "      ;;",
        "  esac",
        "done",
        "if [ -z \"$tpath\" ]; then",
        "  for z in /sys/class/thermal/thermal_zone*; do",
        "    [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue",
        "    zt=$(cat \"$z/type\" 2>/dev/null)",
        "    case \"$zt\" in",
        "      x86_pkg_temp|TCPU|k10temp|acpitz) tpath=\"$z/temp\"; break ;;",
        "    esac",
        "  done",
        "fi",
        "printf 'TEMP=%s\\n' \"$tpath\""
    ].join("\n")

    readonly property string _gpuDetectScript: [
        "if command -v nvidia-smi >/dev/null 2>&1; then",
        "  nvname=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -n1)",
        "  if [ -n \"$nvname\" ]; then",
        "    printf 'BACKEND=nvidia\\nMODEL=%s\\nVENDOR=NVIDIA\\n' \"$nvname\"",
        "    exit 0",
        "  fi",
        "fi",
        "card=''",
        "backend='none'",
        "vendor=''",
        "for c in /sys/class/drm/card[0-9]; do",
        "  [ -d \"$c/device\" ] || continue",
        "  vid=$(cat \"$c/device/vendor\" 2>/dev/null)",
        "  case \"$vid\" in",
        "    0x1002) vname='AMD' ;;",
        "    0x8086) vname='Intel' ;;",
        "    0x10de) vname='NVIDIA' ;;",
        "    *) vname='' ;;",
        "  esac",
        "  if [ -r \"$c/device/gpu_busy_percent\" ]; then",
        "    card=\"$c\"; backend='drm_busy'; vendor=\"$vname\"; break",
        "  elif [ -r \"$c/gt/gt0/rc6_residency_ms\" ]; then",
        "    card=\"$c\"; backend='i915_rc6'; vendor=\"$vname\"; break",
        "  elif [ -r \"$c/gt_act_freq_mhz\" ] && [ -r \"$c/gt_RP0_freq_mhz\" ]; then",
        "    card=\"$c\"; backend='i915_freq'; vendor=\"$vname\"; break",
        "  fi",
        "done",
        "tpath=''",
        "if [ -n \"$card\" ]; then",
        "  for h in \"$card\"/device/hwmon/hwmon*/temp1_input; do",
        "    [ -r \"$h\" ] && tpath=\"$h\" && break",
        "  done",
        "  if [ -z \"$tpath\" ] && [ \"$vendor\" = 'Intel' ]; then",
        "    for z in /sys/class/thermal/thermal_zone*; do",
        "      [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue",
        "      zt=$(cat \"$z/type\" 2>/dev/null)",
        "      case \"$zt\" in x86_pkg_temp|TCPU) tpath=\"$z/temp\"; break ;; esac",
        "    done",
        "  fi",
        "fi",
        "model=''",
        "if command -v lspci >/dev/null 2>&1; then",
        "  model=$(lspci -mm 2>/dev/null | awk -F'\"' '/VGA compatible controller|3D controller|Display controller/{print $6; exit}')",
        "fi",
        "printf 'BACKEND=%s\\nCARD=%s\\nTEMP=%s\\nVENDOR=%s\\nMODEL=%s\\n' \"$backend\" \"$card\" \"$tpath\" \"$vendor\" \"$model\""
    ].join("\n")

    readonly property string _diskModelScript: [
        "src=$(df --output=source / 2>/dev/null | tail -n1 | tr -d ' ')",
        "if [ -n \"$src\" ] && command -v lsblk >/dev/null 2>&1; then",
        "  lsblk -srno TYPE,MODEL \"$src\" 2>/dev/null | awk '$1==\"disk\"{ $1=\"\"; sub(/^ /, \"\"); print; exit }'",
        "fi"
    ].join("\n")

    Process {
        id: cpuInitProc
        command: ["sh", "-c", telemetry._cpuInitScript]
        stdout: StdioCollector {
            id: cpuInitOut
            onStreamFinished: telemetry.parseCpuInit(cpuInitOut.text)
        }
    }

    Process {
        id: cpuSampleProc
        stdout: StdioCollector {
            id: cpuSampleOut
            onStreamFinished: telemetry.parseCpuSample(cpuSampleOut.text)
        }
    }

    Process {
        id: gpuDetectProc
        command: ["sh", "-c", telemetry._gpuDetectScript]
        stdout: StdioCollector {
            id: gpuDetectOut
            onStreamFinished: telemetry.parseGpuDetect(gpuDetectOut.text)
        }
    }

    Process {
        id: gpuSampleProc
        stdout: StdioCollector {
            id: gpuSampleOut
            onStreamFinished: telemetry.parseGpuSample(gpuSampleOut.text)
        }
    }

    Process {
        id: memSampleProc
        command: ["cat", "/proc/meminfo"]
        stdout: StdioCollector {
            id: memSampleOut
            onStreamFinished: telemetry.parseMemInfo(memSampleOut.text)
        }
    }

    Process {
        id: topProcProc
        command: ["sh", "-c", "ps -eo pid,rss,comm --sort=-rss --no-headers | head -n 10"]
        stdout: StdioCollector {
            id: topProcOut
            onStreamFinished: telemetry.parseTopProcesses(topProcOut.text)
        }
    }

    Process {
        id: killProc
        onExited: (exitCode, exitStatus) => {
            killRefreshTimer.restart();
        }
    }

    Process {
        id: netSampleProc
        command: [
            "sh", "-c",
            "ip route show default 2>/dev/null | awk '{print $5; exit}'; printf '\\n---\\n'; cat /proc/net/dev"
        ]
        stdout: StdioCollector {
            id: netSampleOut
            onStreamFinished: telemetry.parseNetDev(netSampleOut.text)
        }
    }

    Process {
        id: diskModelProc
        command: ["sh", "-c", telemetry._diskModelScript]
        stdout: StdioCollector {
            id: diskModelOut
            onStreamFinished: telemetry.parseDiskModel(diskModelOut.text)
        }
    }

    Process {
        id: diskSampleProc
        command: ["df", "-BG", "--output=source,target,size,used,avail,pcent", "/"]
        stdout: StdioCollector {
            id: diskSampleOut
            onStreamFinished: telemetry.parseDiskSample(diskSampleOut.text)
        }
    }
}
