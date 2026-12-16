pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // 1. PERSISTENT CONFIG (BACKED BY ~/.config/reticle/settings.json VIA SettingsService)
    // =========================================================================
    readonly property bool launchWelcomeOnStartup: SettingsService.launchWelcomeOnStartup
    readonly property string githubUrl: SettingsService.githubUrl
    readonly property string instagramUrl: SettingsService.instagramUrl
    readonly property string contactEmail: SettingsService.contactEmail
    readonly property string appVersion: "v0.7"

    function setLaunchWelcomeOnStartup(val) {
        SettingsService.setLaunchWelcomeOnStartup(val);
    }

    function setGithubUrl(url) {
        SettingsService.setGithubUrl(url);
    }

    function setInstagramUrl(url) {
        SettingsService.setInstagramUrl(url);
    }

    function setContactEmail(email) {
        SettingsService.setContactEmail(email);
    }

    // =========================================================================
    // 2. WINDOW & TAB LIFECYCLE STATE
    // =========================================================================
    property bool windowOpen: false
    property string activeTab: "overview" // "overview" | "keybinds" | "readme" | "hardware"

    // =========================================================================
    // 3. RESOLVED REPO & BRANDING ASSET PATHS (SAFE RUNTIME FALLBACK)
    // =========================================================================
    readonly property string probeScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/center_probe.py").toString().replace(/^file:\/\//, "")
    )
    property string repoRoot: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/reticle-shell") : "";
    }
    readonly property string brandingDir: repoRoot + "/assets/branding"

    property bool wordmarkSvgExists: false
    property bool wordmarkPngExists: false
    property bool markSvgExists: false
    property bool markPngExists: false
    property bool appIconSvgExists: false
    property bool trailerExists: false

    property string wordmarkSvgPath: brandingDir + "/reticle-wordmark.svg"
    property string wordmarkPngPath: brandingDir + "/reticle-wordmark.png"
    property string markSvgPath: brandingDir + "/reticle-mark.svg"
    property string markPngPath: brandingDir + "/reticle-mark.png"
    property string trailerPath: brandingDir + "/trailer.mp4"

    readonly property string resolvedWordmarkUrl: {
        if (wordmarkSvgExists && wordmarkSvgPath.length > 0) {
            return "file://" + wordmarkSvgPath;
        }
        if (wordmarkPngExists && wordmarkPngPath.length > 0) {
            return "file://" + wordmarkPngPath;
        }
        return "";
    }

    readonly property string resolvedMarkUrl: {
        if (markSvgExists && markSvgPath.length > 0) {
            return "file://" + markSvgPath;
        }
        if (markPngExists && markPngPath.length > 0) {
            return "file://" + markPngPath;
        }
        return "";
    }

    readonly property string resolvedTrailerUrl: (trailerExists && trailerPath.length > 0)
        ? ("file://" + trailerPath)
        : ""

    // =========================================================================
    // 4. README & HARDWARE PROFILE STATE (ZERO IDLE POLLING WHEN CLOSED)
    // =========================================================================
    property string readmePath: repoRoot + "/README.md"
    property bool readmeFound: false
    property string readmeContent: ""
    property bool readmeLoading: false

    readonly property string fallbackReadmeContent: [
        "# Reticle Shell",
        "",
        "An Apple-minimalist, zero-bloat Dynamic Island desktop shell built with **Quickshell v0.3+** and **Hyprland 0.57.2+ Lua** on CachyOS Linux.",
        "",
        "## Quick Controls",
        "- Tap `Super` to toggle the frosted Control Center shade and Home dashboard.",
        "- Press `Super + Space` to open the Pill Launcher (`>` jumps straight into Hot Settings).",
        "- Click any docked island in the top pill to expand it, or right-click to detach it.",
        "",
        "## Command Line & IPC",
        "```bash",
        "reticle-center                         # Open & focus Reticle Shell Center",
        "reticle-settings                       # Open Reticle Settings",
        "qs -c reticle ipc call center toggle   # Toggle Center via Quickshell IPC",
        "```",
        "",
        "## Branding & Trailer",
        "- Drop `trailer.mp4` into `assets/branding/` to activate the looping 16:9 stage.",
        "- Drop `README.md` into `~/reticle-shell/README.md` to render your full repository manual here."
    ].join("\n")

    property bool hardwareLoading: false
    property bool hardwareLoaded: false
    property var hardwareSummary: ({
        model: "Detecting hardware...",
        vendor: "",
        osName: "CachyOS Linux",
        kernel: "",
        formFactor: "desktop",
        profileBadge: "Reticle Host",
        hasBattery: false,
        batteryName: "",
        batteryCapacity: -1,
        batteryStatus: "",
        hasTouchscreen: false,
        touchscreenDevice: "",
        hasWacom: false,
        wacomDevice: "",
        hasTabletSwitch: false,
        tabletSwitchDevice: "",
        hasKbdBacklight: false,
        kbdBacklightDevice: "",
        displayName: "",
        displayResolution: "--",
        monitorScale: 1.0,
        monitorCount: 1,
        tips: []
    })

    // =========================================================================
    // 5. ACTION FEEDBACK PILLS (TRANSIENT MICRO-STATES)
    // =========================================================================
    property string emailFeedback: ""
    property bool emailFeedbackIsHint: false
    property bool instagramCopied: false
    property bool updateLaunched: false

    // =========================================================================
    // 6. WINDOW LIFECYCLE & NAVIGATION
    // =========================================================================
    function _normalizeTab(tab) {
        const t = String(tab || "").trim().toLowerCase();
        if (t === "shortcuts" || t === "hotkeys") {
            return "keybinds";
        }
        if (t === "overview" || t === "keybinds" || t === "readme" || t === "hardware") {
            return t;
        }
        return "";
    }

    function openCenter(tab) {
        if (ShellState.screenLocked) {
            return false;
        }
        const norm = _normalizeTab(tab);
        if (norm.length > 0) {
            activeTab = norm;
        }

        const hadOverlay = ShellState.controlCenterOpen
            || ShellState.launcherOpen
            || ShellState.wallpaperCarouselOpen
            || ShellState.powerOverlayOpen
            || ShellState.brightnessOverlayOpen;

        if (hadOverlay) {
            ShellState.closeAllOverlays();
        }

        if (windowOpen) {
            focusWindowTimer.restart();
            refreshProbe("all");
            return true;
        }

        if (hadOverlay) {
            // Let Control Center / Launcher HyprlandFocusGrab release cleanly before showing window
            openDelayTimer.restart();
        } else {
            _openNow();
        }
        return true;
    }

    function _openNow() {
        windowOpen = true;
        focusWindowTimer.restart();
        refreshProbe("all");
    }

    function closeCenter() {
        openDelayTimer.stop();
        focusWindowTimer.stop();
        if (windowOpen) {
            windowOpen = false;
        }
    }

    function toggleCenter() {
        if (windowOpen) {
            closeCenter();
            return false;
        }
        return openCenter("");
    }

    function selectTab(tab) {
        const norm = _normalizeTab(tab);
        if (norm.length === 0) {
            return;
        }
        activeTab = norm;
        if (norm === "readme" && readmeContent.length === 0) {
            reloadReadme();
        } else if (norm === "hardware" && !hardwareLoaded) {
            refreshProbe("hardware");
        }
    }

    function focusCenterWindow() {
        Quickshell.execDetached(["hyprctl", "dispatch", "focuswindow", "title:^Reticle Shell Center$"]);
    }

    // =========================================================================
    // 7. USER ACTIONS (URL, CLIPBOARD, EMAIL, SYSTEM UPDATE)
    // =========================================================================
    function openUrl(url) {
        const target = String(url || "").trim();
        if (target.length === 0) {
            return;
        }
        Quickshell.execDetached(["xdg-open", target]);
    }

    function copyToClipboard(text) {
        const payload = String(text || "");
        if (payload.length === 0) {
            return;
        }
        // Redirect all streams so wl-copy background clipboard holder never hangs Quickshell
        Quickshell.execDetached([
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy </dev/null >/dev/null 2>&1",
            "_",
            payload
        ]);
    }

    function copyInstagramUrl() {
        copyToClipboard(instagramUrl);
        instagramCopied = true;
        igCopyClearTimer.restart();
    }

    function triggerEmail() {
        const addr = String(contactEmail || "").trim();
        if (addr.length === 0) {
            emailFeedback = "Set email in settings.json";
            emailFeedbackIsHint = true;
            emailFeedbackTimer.interval = 3400;
            emailFeedbackTimer.restart();
            return;
        }
        copyToClipboard(addr);
        Quickshell.execDetached(["xdg-open", "mailto:" + addr]);
        emailFeedback = "Email Copied";
        emailFeedbackIsHint = false;
        emailFeedbackTimer.interval = 2400;
        emailFeedbackTimer.restart();
    }

    function _configuredTerminalCandidate() {
        const resolved = SettingsService.resolvedDefaultApps;
        if (resolved && resolved.terminal && resolved.terminal.exec) {
            return String(resolved.terminal.exec).trim().split(/\s+/)[0];
        }
        const saved = SettingsService.defaultApps;
        if (saved && saved.terminal) {
            if (typeof saved.terminal === "string") {
                return saved.terminal.trim().replace(/\.desktop$/i, "");
            }
            if (saved.terminal.exec) {
                return String(saved.terminal.exec).trim().split(/\s+/)[0];
            }
            if (saved.terminal.id) {
                return String(saved.terminal.id).trim().replace(/\.desktop$/i, "");
            }
        }
        return "";
    }

    function runSystemUpdate() {
        const preferred = _configuredTerminalCandidate();
        const script = [
            "pref=\"$1\"",
            "term=\"\"",
            "if [ -n \"$pref\" ] && command -v \"$pref\" >/dev/null 2>&1; then",
            "  term=\"$pref\"",
            "else",
            "  for cand in kitty foot alacritty ghostty konsole wezterm; do",
            "    if command -v \"$cand\" >/dev/null 2>&1; then",
            "      term=\"$cand\"",
            "      break",
            "    fi",
            "  done",
            "fi",
            "[ -n \"$term\" ] || exit 1",
            "base=\"${term##*/}\"",
            "if command -v fish >/dev/null 2>&1; then",
            "  shell_bin=\"fish\"",
            "  update_cmd=\"sudo pacman -Syu; echo; read -P 'Press Enter to close...'\"",
            "else",
            "  shell_bin=\"bash\"",
            "  update_cmd=\"sudo pacman -Syu; echo; read -rp 'Press Enter to close...'\"",
            "fi",
            "case \"$base\" in",
            "  kitty|foot)",
            "    exec \"$term\" -- \"$shell_bin\" -c \"$update_cmd\"",
            "    ;;",
            "  *)",
            "    exec \"$term\" -e \"$shell_bin\" -c \"$update_cmd\"",
            "    ;;",
            "esac"
        ].join("\n");

        Quickshell.execDetached(["sh", "-c", script, "_", preferred]);
        updateLaunched = true;
        updateBadgeTimer.restart();
    }

    // =========================================================================
    // 8. ONE-SHOT PROBE (ASSETS, README, HARDWARE)
    // =========================================================================
    function refreshProbe(mode) {
        const m = String(mode || "all");
        if (probeProc.running) {
            return;
        }
        if (m === "all" || m === "readme") {
            readmeLoading = true;
        }
        if (m === "all" || m === "hardware") {
            hardwareLoading = true;
        }
        probeProc.command = ["python3", probeScriptPath, "--mode", m];
        probeProc.running = true;
    }

    function reloadReadme() {
        refreshProbe("readme");
    }

    // =========================================================================
    // 9. LIFECYCLE, TIMERS & CLEANUP
    // =========================================================================
    Component.onDestruction: {
        openDelayTimer.stop();
        focusWindowTimer.stop();
        emailFeedbackTimer.stop();
        igCopyClearTimer.stop();
        updateBadgeTimer.stop();
        if (probeProc.running) {
            probeProc.running = false;
        }
    }

    Connections {
        target: ShellState

        function onScreenLockedChanged() {
            if (ShellState.screenLocked && svc.windowOpen) {
                svc.closeCenter();
            }
        }
    }

    Timer {
        id: openDelayTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (!ShellState.screenLocked) {
                svc._openNow();
            }
        }
    }

    Timer {
        id: focusWindowTimer
        interval: 60
        repeat: false
        onTriggered: {
            if (svc.windowOpen) {
                svc.focusCenterWindow();
            }
        }
    }

    Timer {
        id: emailFeedbackTimer
        interval: 2400
        repeat: false
        onTriggered: {
            svc.emailFeedback = "";
            svc.emailFeedbackIsHint = false;
        }
    }

    Timer {
        id: igCopyClearTimer
        interval: 1800
        repeat: false
        onTriggered: svc.instagramCopied = false
    }

    Timer {
        id: updateBadgeTimer
        interval: 2200
        repeat: false
        onTriggered: svc.updateLaunched = false
    }

    Process {
        id: probeProc
        stdout: StdioCollector {
            onStreamFinished: {
                svc.readmeLoading = false;
                svc.hardwareLoading = false;
                const raw = (text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const data = JSON.parse(raw);
                    if (data.repoRoot && String(data.repoRoot).length > 0) {
                        svc.repoRoot = String(data.repoRoot);
                    }
                    if (data.assetsExists) {
                        svc.wordmarkSvgExists = !!data.assetsExists.wordmarkSvg;
                        svc.wordmarkPngExists = !!data.assetsExists.wordmarkPng;
                        svc.markSvgExists = !!data.assetsExists.markSvg;
                        svc.markPngExists = !!data.assetsExists.markPng;
                        svc.appIconSvgExists = !!data.assetsExists.appIconSvg;
                        svc.trailerExists = !!data.assetsExists.trailerMp4;
                    }
                    if (data.assetsPaths) {
                        if (data.assetsPaths.wordmarkSvg) svc.wordmarkSvgPath = String(data.assetsPaths.wordmarkSvg);
                        if (data.assetsPaths.wordmarkPng) svc.wordmarkPngPath = String(data.assetsPaths.wordmarkPng);
                        if (data.assetsPaths.markSvg) svc.markSvgPath = String(data.assetsPaths.markSvg);
                        if (data.assetsPaths.markPng) svc.markPngPath = String(data.assetsPaths.markPng);
                        if (data.assetsPaths.trailerMp4) svc.trailerPath = String(data.assetsPaths.trailerMp4);
                    }
                    if (data.readmePath !== undefined) {
                        svc.readmePath = String(data.readmePath || (svc.repoRoot + "/README.md"));
                        svc.readmeFound = !!data.readmeFound;
                        svc.readmeContent = svc.readmeFound
                            ? String(data.readmeContent || "")
                            : svc.fallbackReadmeContent;
                    }
                    if (data.hardware && typeof data.hardware === "object") {
                        svc.hardwareSummary = data.hardware;
                        svc.hardwareLoaded = true;
                    }
                } catch (err) {
                    console.warn("[Reticle:CenterService] Probe JSON parse error:", err);
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            svc.readmeLoading = false;
            svc.hardwareLoading = false;
        }
    }
}
