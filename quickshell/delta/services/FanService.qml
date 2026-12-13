pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: fanSvc

    // Public reactive fan telemetry
    property var fans: []
    property bool hasFans: false
    property int primaryPercent: 0
    property int primaryRpm: 0
    property string fanMode: "Auto"
    property string statusLabel: "Idle / 0 RPM"
    property string statusBadge: "Idle"
    property int calibratedMaxRpm: 5200
    property bool initialized: false

    readonly property bool islandActive: ShellState.dockedIds.indexOf("fan") !== -1
        || ShellState.detachedIds.indexOf("fan") !== -1

    property bool _procExited: false
    property bool _stdoutDone: false
    property string _rawStdout: ""

    readonly property string _readerScript: [
        "for d in /sys/class/hwmon/hwmon*; do",
        "  [ -d \"$d\" ] || continue",
        "  name=$(cat \"$d/name\" 2>/dev/null || printf 'hwmon')",
        "  for f in \"$d\"/fan*_input; do",
        "    [ -e \"$f\" ] || continue",
        "    rpm=$(cat \"$f\" 2>/dev/null || continue)",
        "    base=$(basename \"$f\")",
        "    idx=${base#fan}",
        "    idx=${idx%_input}",
        "    max=$(cat \"$d/fan${idx}_max\" 2>/dev/null || printf '')",
        "    label=$(cat \"$d/fan${idx}_label\" 2>/dev/null || printf '')",
        "    pwm=$(cat \"$d/pwm${idx}\" 2>/dev/null || printf '')",
        "    pwmen=$(cat \"$d/pwm${idx}_enable\" 2>/dev/null || printf '')",
        "    printf 'HWMON|%s|%s|%s|%s|%s|%s|%s\\n' \"$name\" \"$idx\" \"$rpm\" \"$max\" \"$pwm\" \"$pwmen\" \"$label\"",
        "  done",
        "done",
        "if [ -r /proc/acpi/ibm/fan ]; then",
        "  st=''; sp=''; lv=''",
        "  while IFS=: read -r k v; do",
        "    v=$(printf '%s' \"$v\" | tr -d '\\t ')",
        "    case \"$k\" in",
        "      status) st=\"$v\" ;;",
        "      speed) sp=\"$v\" ;;",
        "      level) lv=\"$v\" ;;",
        "    esac",
        "  done < /proc/acpi/ibm/fan",
        "  printf 'IBM|%s|%s|%s\\n' \"$st\" \"$sp\" \"$lv\"",
        "fi"
    ].join("\n")

    onIslandActiveChanged: {
        if (islandActive) {
            poll();
        } else {
            pollTimer.stop();
            finalizeFallbackTimer.stop();
        }
    }

    Component.onCompleted: {
        if (islandActive) {
            poll();
        }
    }

    function formatRpm(rpmValue) {
        const n = Math.max(0, Math.round(Number(rpmValue) || 0));
        return n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function poll() {
        if (pollProc.running) {
            return;
        }
        finalizeFallbackTimer.stop();
        _procExited = false;
        _stdoutDone = false;
        _rawStdout = "";
        pollProc.command = ["sh", "-c", _readerScript];
        pollProc.running = true;
    }

    function _modeFromIbmLevel(levelStr) {
        const lv = String(levelStr || "").toLowerCase();
        if (lv === "auto") return "Auto";
        if (lv === "disengaged" || lv === "full-speed") return "Full";
        if (lv === "0") return "Silent";
        const num = parseInt(lv, 10);
        if (!isNaN(num)) {
            if (num <= 2) return "Quiet";
            if (num <= 5) return "Active";
            return "Turbo";
        }
        return "Auto";
    }

    function _modeFromPwmEnable(pwmEn) {
        if (pwmEn === 0) return "Full";
        if (pwmEn === 1) return "Manual";
        if (pwmEn === 2) return "Auto";
        return "Auto";
    }

    function _computePercent(hwmonName, rpm, maxRpm, pwm, pwmEnable, ibmLevel) {
        if (rpm <= 0) {
            return 0;
        }

        // Dynamically ratchet calibrated ceiling if a higher real RPM is ever observed
        if (rpm > calibratedMaxRpm) {
            calibratedMaxRpm = rpm;
        }

        // Priority 1: Valid PWM duty cycle (guarding ThinkPad auto-mode dummy pwm1=255 quirk)
        const isThinkpadAutoDummy = (hwmonName === "thinkpad" && pwmEnable === 2 && pwm === 255);
        if (pwm >= 0 && pwm <= 255 && pwmEnable >= 1 && !isThinkpadAutoDummy) {
            return Math.max(1, Math.min(100, Math.round((pwm / 255.0) * 100)));
        }

        // Priority 2: Hardware-reported fanN_max
        if (maxRpm > 0) {
            return Math.max(1, Math.min(100, Math.round((rpm / maxRpm) * 100)));
        }

        // Priority 3: ThinkPad /proc/acpi/ibm/fan discrete level (0..7 or disengaged/full-speed)
        if (hwmonName === "thinkpad" && ibmLevel.length > 0) {
            const lv = ibmLevel.toLowerCase();
            if (lv === "disengaged" || lv === "full-speed") {
                return 100;
            }
            if (lv === "0") {
                return 0;
            }
            const discrete = parseInt(lv, 10);
            if (!isNaN(discrete) && discrete >= 1 && discrete <= 7) {
                const levelPct = (discrete / 7.0) * 100.0;
                const rpmPct = Math.min(100.0, (rpm / Math.max(1, calibratedMaxRpm)) * 100.0);
                return Math.max(1, Math.min(100, Math.round(levelPct * 0.6 + rpmPct * 0.4)));
            }
        }

        // Priority 4: Calibrated max RPM fallback (5200 RPM baseline, auto-adapts upward)
        return Math.max(1, Math.min(100, Math.round((rpm / Math.max(1, calibratedMaxRpm)) * 100)));
    }

    function _applySnapshot(rawOutput) {
        const lines = String(rawOutput || "").split("\n");
        const rawHwmon = [];
        let ibmInfo = null;

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            const parts = line.split("|");
            if (parts[0] === "HWMON" && parts.length >= 8) {
                const name = parts[1].trim();
                const idx = parseInt(parts[2], 10);
                const rpm = parseInt(parts[3], 10);
                if (isNaN(rpm) || rpm < 0) {
                    continue;
                }
                const maxRpm = parts[4].length > 0 ? parseInt(parts[4], 10) : -1;
                const pwm = parts[5].length > 0 ? parseInt(parts[5], 10) : -1;
                const pwmEn = parts[6].length > 0 ? parseInt(parts[6], 10) : -1;
                const rawLabel = parts.slice(7).join("|").trim();
                rawHwmon.push({
                    hwmonName: name,
                    idx: isNaN(idx) ? 1 : idx,
                    rpm: rpm,
                    maxRpm: isNaN(maxRpm) ? -1 : maxRpm,
                    pwm: isNaN(pwm) ? -1 : pwm,
                    pwmEn: isNaN(pwmEn) ? -1 : pwmEn,
                    rawLabel: rawLabel
                });
            } else if (parts[0] === "IBM" && parts.length >= 4) {
                const sp = parseInt(parts[2], 10);
                ibmInfo = {
                    status: parts[1].trim(),
                    speed: isNaN(sp) ? -1 : sp,
                    level: parts[3].trim()
                };
            }
        }

        // Prefer dedicated vendor/EC hwmon drivers over generic acpi_fan mirror when both exist
        let hasDedicatedDriver = false;
        for (let j = 0; j < rawHwmon.length; ++j) {
            if (rawHwmon[j].hwmonName !== "acpi_fan") {
                hasDedicatedDriver = true;
                break;
            }
        }

        const filtered = [];
        for (let k = 0; k < rawHwmon.length; ++k) {
            if (hasDedicatedDriver && rawHwmon[k].hwmonName === "acpi_fan") {
                continue;
            }
            filtered.push(rawHwmon[k]);
        }

        const ibmLevel = ibmInfo ? ibmInfo.level : "";
        const parsedFans = [];

        for (let m = 0; m < filtered.length; ++m) {
            const entry = filtered[m];
            const pct = _computePercent(
                entry.hwmonName,
                entry.rpm,
                entry.maxRpm,
                entry.pwm,
                entry.pwmEn,
                ibmLevel
            );
            const resolvedMode = (entry.hwmonName === "thinkpad" && ibmLevel.length > 0)
                ? _modeFromIbmLevel(ibmLevel)
                : _modeFromPwmEnable(entry.pwmEn);
            const fallbackLabel = filtered.length > 1
                ? ("Fan " + (m + 1))
                : "System Fan";
            const cleanLabel = entry.rawLabel.length > 0 ? entry.rawLabel : fallbackLabel;

            parsedFans.push({
                name: entry.hwmonName + "_fan" + entry.idx,
                label: cleanLabel,
                rpm: entry.rpm,
                maxRpm: entry.maxRpm > 0 ? entry.maxRpm : calibratedMaxRpm,
                percent: pct,
                mode: resolvedMode
            });
        }

        // Fallback to /proc/acpi/ibm/fan if no hwmon fan entries exist at all
        if (parsedFans.length === 0 && ibmInfo && ibmInfo.speed >= 0) {
            const pct = _computePercent("thinkpad", ibmInfo.speed, -1, -1, -1, ibmInfo.level);
            parsedFans.push({
                name: "ibm_fan1",
                label: "System Fan",
                rpm: ibmInfo.speed,
                maxRpm: calibratedMaxRpm,
                percent: pct,
                mode: _modeFromIbmLevel(ibmInfo.level)
            });
        }

        let maxPct = 0;
        let maxRpm = 0;
        let resolvedMode = "Auto";
        for (let n = 0; n < parsedFans.length; ++n) {
            if (parsedFans[n].percent > maxPct) {
                maxPct = parsedFans[n].percent;
            }
            if (parsedFans[n].rpm > maxRpm) {
                maxRpm = parsedFans[n].rpm;
            }
            if (n === 0) {
                resolvedMode = parsedFans[n].mode;
            }
        }

        fans = parsedFans;
        hasFans = parsedFans.length > 0;
        primaryPercent = maxPct;
        primaryRpm = maxRpm;
        fanMode = resolvedMode;
        initialized = true;

        if (!hasFans) {
            statusLabel = "No Fan Sensor";
            statusBadge = "N/A";
        } else if (primaryRpm <= 0) {
            statusLabel = "Idle / 0 RPM";
            statusBadge = "Idle";
        } else if (primaryPercent <= 30) {
            statusLabel = "Quiet";
            statusBadge = "Quiet";
        } else if (primaryPercent <= 65) {
            statusLabel = "Active";
            statusBadge = "Active";
        } else if (primaryPercent <= 88) {
            statusLabel = "High";
            statusBadge = "High";
        } else {
            statusLabel = "Max";
            statusBadge = "Max";
        }
    }

    function _finalizeIfReady() {
        if (_procExited && _stdoutDone) {
            finalizeFallbackTimer.stop();
            _applySnapshot(_rawStdout);
        }
    }

    Timer {
        id: pollTimer
        interval: 2000
        repeat: true
        running: fanSvc.islandActive
        onTriggered: fanSvc.poll()
    }

    Timer {
        id: finalizeFallbackTimer
        interval: 200
        repeat: false
        onTriggered: {
            if (fanSvc._procExited) {
                fanSvc._applySnapshot(fanSvc._rawStdout);
            }
        }
    }

    Process {
        id: pollProc

        stdout: StdioCollector {
            id: pollStdout
            onStreamFinished: {
                fanSvc._rawStdout = pollStdout.text;
                fanSvc._stdoutDone = true;
                fanSvc._finalizeIfReady();
            }
        }

        onExited: (exitCode, exitStatus) => {
            fanSvc._procExited = true;
            if (fanSvc._stdoutDone) {
                finalizeFallbackTimer.stop();
                fanSvc._applySnapshot(fanSvc._rawStdout);
            } else {
                finalizeFallbackTimer.restart();
            }
        }
    }

    Component.onDestruction: {
        pollTimer.stop();
        finalizeFallbackTimer.stop();
        pollProc.running = false;
    }
}
