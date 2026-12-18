pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // PUBLIC REACTIVE STATE
    // =========================================================================
    property string wallpaperPath: ""
    property string wallpaperMode: "image" // "image" | "touchgrid"
    readonly property bool isTouchGrid: wallpaperMode === "touchgrid"
    readonly property string wallpaperUrl: toFileUrl(wallpaperPath)
    readonly property bool isGif: !isTouchGrid && isGifPath(wallpaperPath)
    property string transition: "none"

    // Interactive TouchGrid reactive configuration (persisted via Settings / settings.json)
    readonly property string touchGridStyleId: Settings.touchGridStyleId
    readonly property int touchGridSpacing: Settings.touchGridSpacing
    readonly property real touchGridDotSize: Settings.touchGridDotSize
    readonly property int touchGridRadius: Settings.touchGridRadius
    readonly property real touchGridBaseOpacity: Settings.touchGridBaseOpacity
    readonly property bool touchGridRipplesEnabled: Settings.touchGridRipplesEnabled
    readonly property bool touchGridHoverReactive: Settings.touchGridHoverReactive
    readonly property string touchGridHighlightHex: {
        const sid = String(touchGridStyleId || "standard").trim().toLowerCase();
        if (sid === "sky") return "#2E8BFF";
        if (sid === "lilac") return "#FF005C";
        if (sid === "sage") return "#00C4A7";
        if (sid === "butter") return "#FFC21A";
        if (sid === "mono") return (Settings.themeMode === "light") ? "#121212" : "#FFFFFF";
        if (sid === "dynamic") return "";
        return "#FF0000";
    }
    readonly property string touchGridThemeAccentHex: {
        const sid = String(touchGridStyleId || "standard").trim().toLowerCase();
        if (sid === "mono") return (Settings.themeMode === "light") ? "#2C2C2E" : "#D1D1D6";
        return touchGridHighlightHex;
    }

    // Unified catalog: [{ path, name, ext, isGif, isStock, filePath, fileName, fileUrl }]
    property var wallpapers: []
    property var thumbnailMap: ({})
    property var renderedMap: ({})
    property int thumbnailRevision: 0
    property string fallbackImagePath: ""
    readonly property string fallbackImageUrl: toFileUrl(fallbackImagePath)
    property string stockDir: ""
    property string defaultStockPath: ""
    property string userDir: Settings.resolvedWallpaperDir
    property bool scanning: false
    property bool hydrated: false

    // Playback backend state ("swww" | "awww" | "qml")
    property string backend: "qml"
    property string _cliBin: ""
    property string _daemonBin: ""
    property bool daemonAvailable: false
    property bool daemonActive: false
    readonly property bool daemonHandlingDesktop: daemonAvailable && daemonActive
    readonly property bool swwwActive: daemonHandlingDesktop

    property bool _backendProbed: false
    property bool _scanCompleted: false
    property bool _initialApplied: false
    property var _queuedThumbItems: []
    property int _daemonWaitAttempts: 0
    property int _daemonApplyRetries: 0
    property bool _supersededApply: false
    property string _pendingApplyPath: ""
    property string _queuedApplyPath: ""
    property string _lastDaemonAppliedPath: ""
    property string _frame0TargetPath: ""
    property var _pendingWarmPaths: []

    readonly property string _shellRootPath: decodeURIComponent(
        Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "")
    ).replace(/\/+$/, "")
    readonly property string _thumbsScriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/wallpaper_thumbs.py").toString().replace(/^file:\/\//, "")
    )
    readonly property string _greeterSyncCmd: [
        "wp=\"$1\"",
        "shell_dir=\"$2\"",
        "real_shell=\"$(readlink -f \"$shell_dir\" 2>/dev/null || printf '%s' \"$shell_dir\")\"",
        "for cand in \"$HOME/.local/bin/reticle-greeter-sync\" \"$real_shell/../../scripts/reticle-greeter-sync\"; do",
        "  if [ -f \"$cand\" ]; then",
        "    exec python3 \"$cand\" --wallpaper \"$wp\"",
        "  fi",
        "done"
    ].join("\n")

    signal wallpaperApplied(string path)

    // =========================================================================
    // SCAN & BACKEND SCRIPTS (PURE POSIX SH — ZERO POLLING)
    // =========================================================================
    readonly property string _probeBackendScript: [
        "if command -v swww >/dev/null 2>&1 && command -v swww-daemon >/dev/null 2>&1; then",
        "  cli='swww'; daemon='swww-daemon'",
        "elif command -v awww >/dev/null 2>&1 && command -v awww-daemon >/dev/null 2>&1; then",
        "  cli='awww'; daemon='awww-daemon'",
        "else",
        "  printf 'qml|||0\\n'",
        "  exit 0",
        "fi",
        "active=0",
        "if \"$cli\" query >/dev/null 2>&1; then",
        "  active=1",
        "fi",
        "printf '%s|%s|%s|%s\\n' \"$cli\" \"$cli\" \"$daemon\" \"$active\""
    ].join("\n")

    readonly property string _scanScript: [
        "shell_dir=\"$1\"",
        "user_dir=\"$2\"",
        "real_shell=\"$(readlink -f \"$shell_dir\" 2>/dev/null || printf '%s' \"$shell_dir\")\"",
        "stock_dir=\"\"",
        "for cand in \"$real_shell/../../assets/wallpapers\" \"$shell_dir/assets/wallpapers\" \"$HOME/.local/share/reticle/wallpapers\"; do",
        "  if [ -d \"$cand\" ]; then",
        "    stock_dir=\"$(readlink -f \"$cand\" 2>/dev/null || printf '%s' \"$cand\")\"",
        "    break",
        "  fi",
        "done",
        "if [ -n \"$user_dir\" ]; then",
        "  mkdir -p \"$user_dir\" 2>/dev/null || true",
        "fi",
        "printf 'STOCK_DIR|%s\\n' \"$stock_dir\"",
        "printf 'USER_DIR|%s\\n' \"$user_dir\"",
        "scan_one() {",
        "  tag=\"$1\"; dir=\"$2\"; depth=\"$3\"",
        "  [ -n \"$dir\" ] && [ -d \"$dir\" ] || return 0",
        "  find \"$dir\" -maxdepth \"$depth\" -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.gif' \\) 2>/dev/null | LC_ALL=C sort -f | while IFS= read -r f; do",
        "    [ -n \"$f\" ] && printf 'ITEM|%s|%s\\n' \"$tag\" \"$f\"",
        "  done",
        "}",
        "scan_one 1 \"$stock_dir\" 1",
        "scan_one 0 \"$user_dir\" 2"
    ].join("\n")

    readonly property string _clearBackendScript: [
        "daemon=\"$1\"; cli=\"$2\"; bg=\"$3\"",
        "if pgrep -x \"$daemon\" >/dev/null 2>&1; then",
        "  \"$cli\" clear \"$bg\" >/dev/null 2>&1 || true",
        "fi"
    ].join("\n")

    readonly property string _applyGifScript: [
        "daemon=\"$1\"; cli=\"$2\"; src=\"$3\"",
        "if ! pgrep -x \"$daemon\" >/dev/null 2>&1; then",
        "  setsid -f \"$daemon\" </dev/null >/dev/null 2>&1 || (nohup \"$daemon\" </dev/null >/dev/null 2>&1 &)",
        "  exit 42",
        "fi",
        "exec \"$cli\" img \"$src\" --transition-type none"
    ].join("\n")

    readonly property string _applyStaticScript: [
        "daemon=\"$1\"; cli=\"$2\"; src=\"$3\"",
        "if ! pgrep -x \"$daemon\" >/dev/null 2>&1; then",
        "  setsid -f \"$daemon\" </dev/null >/dev/null 2>&1 || (nohup \"$daemon\" </dev/null >/dev/null 2>&1 &)",
        "  exit 42",
        "fi",
        "target=\"$src\"",
        "cache_base=\"${XDG_CACHE_HOME:-$HOME/.cache}\"",
        "cache_dir=\"$cache_base/reticle/wallpaper-rendered\"",
        "mkdir -p \"$cache_dir\" 2>/dev/null || true",
        "resolved=\"$(readlink -f \"$src\" 2>/dev/null || printf '%s' \"$src\")\"",
        "mtime=\"$(stat -Lc '%Y' \"$src\" 2>/dev/null || printf '0')\"",
        "hash=\"$(printf '%s|%s' \"$resolved\" \"$mtime\" | sha256sum | cut -d' ' -f1)\"",
        "if [ -n \"$hash\" ]; then",
        "  cached=\"$cache_dir/$hash.png\"",
        "  if [ -s \"$cached\" ]; then",
        "    target=\"$cached\"",
        "  else",
        "    magick_bin=\"$(command -v magick 2>/dev/null || command -v convert 2>/dev/null || true)\"",
        "    if [ -n \"$magick_bin\" ]; then",
        "      tmp=\"$cache_dir/.${hash}.tmp.$$.png\"",
        "      trap 'rm -f \"$tmp\"' EXIT INT TERM",
        "      if \"$magick_bin\" \"${src}[0]\" -auto-orient -background \"#000000\" -alpha remove -alpha off -colorspace sRGB \"PNG24:$tmp\" >/dev/null 2>&1 && [ -s \"$tmp\" ]; then",
        "        mv -f \"$tmp\" \"$cached\" 2>/dev/null && target=\"$cached\"",
        "      fi",
        "      rm -f \"$tmp\" 2>/dev/null || true",
        "      trap - EXIT INT TERM",
        "    fi",
        "  fi",
        "fi",
        "exec \"$cli\" img \"$target\" --transition-type none --filter Lanczos3"
    ].join("\n")

    // =========================================================================
    // HELPERS
    // =========================================================================
    function stripFileScheme(rawPath) {
        if (typeof rawPath !== "string") {
            return "";
        }
        let s = rawPath.trim();
        if (s.indexOf("file://") === 0) {
            try {
                s = decodeURIComponent(s.slice(7));
            } catch (e) {
                s = s.slice(7);
            }
        }
        return s;
    }

    function toFileUrl(filePath) {
        const clean = stripFileScheme(filePath);
        if (clean.length === 0) {
            return "";
        }
        const segments = clean.split("/");
        for (let i = 0; i < segments.length; ++i) {
            segments[i] = encodeURIComponent(segments[i]);
        }
        return "file://" + segments.join("/");
    }

    function baseName(filePath) {
        const clean = stripFileScheme(filePath);
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? clean.slice(idx + 1) : clean;
    }

    function fileExt(filePath) {
        const name = baseName(filePath);
        const dot = name.lastIndexOf(".");
        return (dot >= 0 && dot < name.length - 1) ? name.slice(dot + 1).toLowerCase() : "";
    }

    function isGifPath(filePath) {
        return fileExt(filePath) === "gif";
    }

    function isSupportedPath(filePath) {
        const ext = fileExt(filePath);
        return ext === "png" || ext === "jpg" || ext === "jpeg" || ext === "webp" || ext === "gif";
    }

    function thumbnailPathFor(filePath) {
        const clean = stripFileScheme(filePath);
        if (clean.length === 0 || !thumbnailMap) {
            return "";
        }
        const hit = thumbnailMap[clean];
        return (typeof hit === "string" && hit.length > 0) ? hit : "";
    }

    function thumbnailUrlFor(filePath) {
        const thumbPath = thumbnailPathFor(filePath);
        return thumbPath.length > 0 ? toFileUrl(thumbPath) : "";
    }

    function renderedPathFor(filePath) {
        const clean = stripFileScheme(filePath);
        if (clean.length === 0 || !renderedMap) {
            return "";
        }
        const hit = renderedMap[clean];
        return (typeof hit === "string" && hit.length > 0) ? hit : "";
    }

    // =========================================================================
    // PUBLIC API
    // =========================================================================
    function refresh() {
        if (scanProc.running) {
            return;
        }
        const uDir = Settings.resolvedWallpaperDir;
        userDir = uDir;
        scanning = true;
        ShellState.wallpapersScanning = true;
        scanProc.command = ["sh", "-c", _scanScript, "_", _shellRootPath, uDir];
        scanProc.running = true;
    }

    function scanWallpapers() {
        refresh();
    }

    function setTransition(nextTransition) {
        // Instant wallpaper switching is enforced globally (zero wipe/unfold delay)
        transition = "none";
        if (Settings.wallpaperTransition !== "none") {
            Settings.wallpaperTransition = "none";
            Settings.save();
        }
    }

    function setWallpaperMode(mode, persist) {
        const shouldPersist = (persist !== false);
        const nextMode = (String(mode || "image").trim().toLowerCase() === "touchgrid") ? "touchgrid" : "image";
        const changed = (wallpaperMode !== nextMode);

        wallpaperMode = nextMode;

        if (shouldPersist && Settings.hydrated && Settings.wallpaperMode !== nextMode) {
            Settings.wallpaperMode = nextMode;
            Settings.save();
        }

        if (nextMode === "touchgrid") {
            _clearBackendForTouchGrid();
        } else {
            _lastDaemonAppliedPath = "";
            if (wallpaperPath.length > 0) {
                _updateFallbackImage(wallpaperPath);
                _applyToBackend(wallpaperPath);
            }
        }
        return changed;
    }

    function activateTouchGrid() {
        return setWallpaperMode("touchgrid", true);
    }

    function setTouchGridStyle(styleId) {
        const cleaned = String(styleId || "standard").trim().toLowerCase();
        const valid = ["standard", "sky", "lilac", "sage", "butter", "mono", "dynamic"];
        const next = (valid.indexOf(cleaned) !== -1) ? cleaned : "standard";
        if (Settings.touchGridStyleId !== next) {
            Settings.touchGridStyleId = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridSpacing(val) {
        const next = Math.round(Settings.clampNumber(val, 16, 40, 26));
        if (Settings.touchGridSpacing !== next) {
            Settings.touchGridSpacing = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridDotSize(val) {
        const next = Math.round(Settings.clampNumber(val, 2, 7, 4.0) * 2.0) / 2.0;
        if (Math.abs(Settings.touchGridDotSize - next) >= 0.01) {
            Settings.touchGridDotSize = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridRadius(val) {
        const next = Math.round(Settings.clampNumber(val, 80, 220, 130));
        if (Settings.touchGridRadius !== next) {
            Settings.touchGridRadius = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridBaseOpacity(val) {
        const next = Math.round(Settings.clampNumber(val, 0.05, 0.60, 0.18) * 100.0) / 100.0;
        if (Math.abs(Settings.touchGridBaseOpacity - next) >= 0.005) {
            Settings.touchGridBaseOpacity = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridRipplesEnabled(enabled) {
        const next = !!enabled;
        if (Settings.touchGridRipplesEnabled !== next) {
            Settings.touchGridRipplesEnabled = next;
            Settings.save();
        }
        return next;
    }

    function setTouchGridHoverReactive(enabled) {
        const next = !!enabled;
        if (Settings.touchGridHoverReactive !== next) {
            Settings.touchGridHoverReactive = next;
            Settings.save();
        }
        return next;
    }

    function setWallpaper(path, persist) {
        const shouldPersist = (persist !== false);
        const clean = stripFileScheme(path);
        if (clean.length === 0) {
            return false;
        }

        const wasTouchGrid = (wallpaperMode === "touchgrid");
        const changed = (clean !== wallpaperPath) || wasTouchGrid;
        wallpaperPath = clean;

        if (wasTouchGrid) {
            wallpaperMode = "image";
            _lastDaemonAppliedPath = "";
            if (shouldPersist && Settings.hydrated && Settings.wallpaperMode !== "image") {
                Settings.wallpaperMode = "image";
            }
        }

        // Keep legacy ShellState mirror synchronized (no duplicate persistence loop)
        if (ShellState.currentWallpaper !== clean) {
            ShellState.syncWallpaperFromService(clean);
        }

        if (shouldPersist && Settings.hydrated && (Settings.wallpaperPath !== clean || wasTouchGrid)) {
            Settings.wallpaperPath = clean;
            Settings.wallpaperMode = "image";
            Settings.save();
        }

        _updateFallbackImage(clean);
        _applyToBackend(clean);
        _syncGreeterWallpaper(clean);

        if (changed) {
            wallpaperApplied(clean);
        }
        return true;
    }

    function reapplyCurrent() {
        if (wallpaperPath.length > 0) {
            _lastDaemonAppliedPath = "";
            _applyToBackend(wallpaperPath);
            return true;
        }
        return false;
    }

    function nextWallpaper() {
        if (!Array.isArray(wallpapers) || wallpapers.length === 0) {
            return false;
        }
        let idx = -1;
        for (let i = 0; i < wallpapers.length; ++i) {
            if (wallpapers[i].path === wallpaperPath) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + 1) % wallpapers.length;
        return setWallpaper(wallpapers[nextIdx].path, true);
    }

    function setWallpaperByIndex(idx) {
        if (!Array.isArray(wallpapers) || wallpapers.length === 0) {
            ensureCatalogReady();
            return false;
        }
        const n = wallpapers.length;
        const safeIdx = ((Math.floor(Number(idx) || 0) % n) + n) % n;
        return setWallpaper(wallpapers[safeIdx].path, true);
    }

    function setFirstGifWallpaper() {
        if (!Array.isArray(wallpapers) || wallpapers.length === 0) {
            ensureCatalogReady();
            return false;
        }
        // Prefer animated GIFs from user wallpaper folder first, then bundled stock GIFs
        let fallbackGif = "";
        for (let i = 0; i < wallpapers.length; ++i) {
            const item = wallpapers[i];
            if (item && item.isGif && item.path) {
                if (!item.isStock) {
                    return setWallpaper(item.path, true);
                }
                if (fallbackGif.length === 0) {
                    fallbackGif = item.path;
                }
            }
        }
        if (fallbackGif.length > 0) {
            return setWallpaper(fallbackGif, true);
        }
        return false;
    }

    // =========================================================================
    // INTERNAL LIFECYCLE & DAEMON MANAGEMENT
    // =========================================================================
    function _probeBackend() {
        if (probeProc.running) {
            return;
        }
        probeProc.command = ["sh", "-c", _probeBackendScript];
        probeProc.running = true;
    }

    function _ensureDaemonRunning() {
        if (!daemonAvailable || daemonActive || _daemonBin.length === 0) {
            return;
        }
        if (daemonStartProc.running) {
            return;
        }
        _daemonWaitAttempts = 0;
        daemonStartProc.command = [
            "sh", "-c",
            "if ! pgrep -x \"$1\" >/dev/null 2>&1; then setsid -f \"$1\" </dev/null >/dev/null 2>&1 || (nohup \"$1\" </dev/null >/dev/null 2>&1 &); fi",
            "_", _daemonBin
        ];
        daemonStartProc.running = true;
    }

    function _pollDaemonReady() {
        if (!daemonAvailable || daemonActive || _cliBin.length === 0) {
            return;
        }
        if (daemonQueryProc.running) {
            return;
        }
        daemonQueryProc.command = [_cliBin, "query"];
        daemonQueryProc.running = true;
    }

    function _updateFallbackImage(path) {
        const clean = stripFileScheme(path);
        if (clean.length === 0 || swwwActive) {
            _frame0TargetPath = "";
            if (frame0Proc.running) {
                frame0Proc.running = false;
            }
            if (clean.length === 0) {
                fallbackImagePath = "";
            }
            return;
        }

        if (!isGifPath(clean)) {
            _frame0TargetPath = "";
            if (frame0Proc.running) {
                frame0Proc.running = false;
            }
            const rendered = renderedPathFor(clean);
            fallbackImagePath = rendered.length > 0 ? rendered : clean;
            return;
        }

        // Static frame [0] PNG fallback for GIFs when swww/awww is unavailable (NEVER pass raw GIF to QML Image)
        const cachedThumb = thumbnailPathFor(clean);
        if (cachedThumb.length > 0 && fallbackImagePath.length === 0) {
            fallbackImagePath = cachedThumb;
        }
        _frame0TargetPath = clean;
        if (frame0Proc.running) {
            frame0Proc.running = false;
        }
        frame0Proc.command = ["python3", _thumbsScriptPath, "--frame0", clean];
        frame0Proc.running = true;
    }

    function _startThumbnailGeneration(items) {
        if (!Array.isArray(items) || items.length === 0) {
            _pendingWarmPaths = [];
            return;
        }
        const paths = [];
        const staticPaths = [];
        for (let i = 0; i < items.length; ++i) {
            const p = items[i].path;
            if (p && p.length > 0) {
                paths.push(p);
                if (!items[i].isGif) {
                    staticPaths.push(p);
                }
            }
        }
        _pendingWarmPaths = staticPaths;
        if (paths.length === 0) {
            return;
        }
        if (thumbProc.running) {
            thumbProc.running = false;
        }
        thumbProc.command = ["python3", _thumbsScriptPath].concat(paths);
        thumbProc.running = true;
    }

    function _startRenderedWarming(paths) {
        if (!Array.isArray(paths) || paths.length === 0) {
            return;
        }
        if (warmRenderProc.running) {
            warmRenderProc.running = false;
        }
        warmRenderProc.command = ["python3", _thumbsScriptPath, "--warm-rendered"].concat(paths);
        warmRenderProc.running = true;
    }

    function _handleRenderedLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.indexOf("RENDERED|") !== 0) {
            return;
        }
        const rest = line.slice(9);
        const sep = rest.indexOf("|");
        if (sep <= 0) {
            return;
        }
        const orig = rest.slice(0, sep).trim();
        const cached = rest.slice(sep + 1).trim();
        if (orig.length === 0 || cached.length === 0) {
            return;
        }
        renderedMap[orig] = cached;
        if (!swwwActive && orig === wallpaperPath && fallbackImagePath !== cached) {
            fallbackImagePath = cached;
        }
    }

    function _handleThumbLine(rawLine) {
        const line = String(rawLine || "").trim();
        if (line.indexOf("THUMB|") !== 0) {
            return;
        }
        const rest = line.slice(6);
        const sep = rest.indexOf("|");
        if (sep <= 0) {
            return;
        }
        const orig = rest.slice(0, sep).trim();
        const thumb = rest.slice(sep + 1).trim();
        if (orig.length === 0 || thumb.length === 0) {
            return;
        }
        if (thumbnailMap[orig] !== thumb) {
            thumbnailMap[orig] = thumb;
            thumbFlushTimer.restart();
        }
    }

    function _syncGreeterWallpaper(path) {
        if (!path || path.length === 0) {
            return;
        }
        if (greeterSyncProc.running) {
            greeterSyncProc.running = false;
        }
        greeterSyncProc.command = ["sh", "-c", _greeterSyncCmd, "_", path, _shellRootPath];
        greeterSyncProc.running = true;
    }

    function _clearBackendForTouchGrid() {
        applyRetryTimer.stop();
        _daemonApplyRetries = 0;
        _queuedApplyPath = "";
        _pendingApplyPath = "";
        _lastDaemonAppliedPath = "";
        if (applyProc.running) {
            _supersededApply = true;
            applyProc.running = false;
        }
        if (!daemonAvailable || _cliBin.length === 0 || _daemonBin.length === 0) {
            return;
        }
        const bgHex = (Settings.themeMode === "light") ? "f3f2ee" : "121212";
        if (clearProc.running) {
            clearProc.running = false;
        }
        clearProc.command = ["sh", "-c", _clearBackendScript, "_", _daemonBin, _cliBin, bgHex];
        clearProc.running = true;
    }

    function _applyToBackend(path) {
        if (!path || path.length === 0 || wallpaperMode === "touchgrid") {
            return;
        }
        if (!daemonAvailable) {
            // QML WallpaperLayer handles static fallback rendering natively
            _updateFallbackImage(path);
            return;
        }
        if (applyProc.running) {
            if (path !== _pendingApplyPath) {
                _queuedApplyPath = path;
                _supersededApply = true;
                applyProc.running = false;
            }
            return;
        }
        if (applyRetryTimer.running && path !== _pendingApplyPath) {
            applyRetryTimer.stop();
            _daemonApplyRetries = 0;
        }
        if (_lastDaemonAppliedPath === path && daemonActive && _queuedApplyPath.length === 0) {
            return;
        }

        // Verify daemon is running (`pgrep -x`) before invoking `<cli> img ...`.
        // GIFs pass straight through untouched; static images pre-composite alpha onto #000000
        // in ~/.cache/reticle/wallpaper-rendered/ and render with --filter Lanczos3.
        if (path !== _pendingApplyPath) {
            _daemonApplyRetries = 0;
        }
        _supersededApply = false;
        _pendingApplyPath = path;
        applyProc.command = [
            "sh", "-c",
            isGifPath(path) ? _applyGifScript : _applyStaticScript,
            "_", _daemonBin, _cliBin, path
        ];
        applyProc.running = true;
    }

    function _maybeHydrateInitialWallpaper() {
        if (!Settings.hydrated || !_backendProbed) {
            return;
        }

        if (_initialApplied) {
            return;
        }

        // Priority: 1. Settings.wallpaperPath -> 2. Legacy ShellState.currentWallpaper -> 3. Bundled 01-obsidian-reticle.png -> 4. First scanned wallpaper
        let candidate = stripFileScheme(Settings.wallpaperPath);
        if (candidate.length === 0 && ShellState.hydrated) {
            candidate = stripFileScheme(ShellState.currentWallpaper);
        }
        if (candidate.length === 0) {
            if (!_scanCompleted) {
                return;
            }
            candidate = defaultStockPath;
        }
        if (candidate.length === 0 && wallpapers.length > 0) {
            candidate = wallpapers[0].path;
        }

        _initialApplied = true;
        hydrated = true;

        const savedMode = (Settings.wallpaperMode === "touchgrid") ? "touchgrid" : "image";
        wallpaperMode = savedMode;

        if (savedMode === "touchgrid") {
            if (candidate.length > 0) {
                wallpaperPath = candidate;
                if (ShellState.currentWallpaper !== candidate) {
                    ShellState.syncWallpaperFromService(candidate);
                }
            }
            _clearBackendForTouchGrid();
            return;
        }

        if (candidate.length > 0) {
            const shouldPersist = (Settings.wallpaperPath.length === 0);
            setWallpaper(candidate, shouldPersist);
        }
    }

    function _parseScanOutput(rawOutput) {
        const lines = String(rawOutput || "").split("\n");
        let parsedStockDir = "";
        let parsedUserDir = Settings.resolvedWallpaperDir;
        const stockItems = [];
        const userItems = [];
        const seen = ({});

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.length === 0) {
                continue;
            }
            if (line.indexOf("STOCK_DIR|") === 0) {
                parsedStockDir = line.slice(10).trim();
                continue;
            }
            if (line.indexOf("USER_DIR|") === 0) {
                parsedUserDir = line.slice(9).trim();
                continue;
            }
            if (line.indexOf("ITEM|") === 0) {
                const rest = line.slice(5);
                const sep = rest.indexOf("|");
                if (sep <= 0) {
                    continue;
                }
                const isStockFlag = rest.slice(0, sep) === "1";
                const fpath = rest.slice(sep + 1).trim();
                if (fpath.length === 0 || seen[fpath]) {
                    continue;
                }
                seen[fpath] = true;
                const fname = baseName(fpath);
                const ext = fileExt(fpath);
                const entry = {
                    path: fpath,
                    name: fname,
                    ext: ext,
                    isGif: ext === "gif",
                    isStock: isStockFlag,
                    // Compatibility aliases for existing carousel / UI consumers
                    filePath: fpath,
                    fileName: fname,
                    fileUrl: toFileUrl(fpath)
                };
                if (isStockFlag) {
                    stockItems.push(entry);
                } else {
                    userItems.push(entry);
                }
            }
        }

        stockItems.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));
        userItems.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));

        const merged = stockItems.concat(userItems);
        stockDir = parsedStockDir;
        userDir = parsedUserDir;

        let defStock = "";
        for (let k = 0; k < stockItems.length; ++k) {
            if (stockItems[k].name === "01-obsidian-reticle.png") {
                defStock = stockItems[k].path;
                break;
            }
        }
        if (defStock.length === 0 && stockItems.length > 0) {
            defStock = stockItems[0].path;
        }
        defaultStockPath = defStock;

        wallpapers = merged;
        _scanCompleted = true;

        // Keep ShellState catalog mirrors synchronized
        ShellState.wallpaperSourceDir = parsedUserDir || parsedStockDir;
        ShellState.wallpaperList = merged;
        ShellState.wallpapersScanning = false;

        // Defer thumbnail/render generation to idle background unless user is actively browsing wallpapers
        _queuedThumbItems = merged;
        if (ShellState.wallpaperCarouselOpen || (SettingsService.windowOpen && SettingsService.activeCategoryId === "appearance")) {
            idleThumbTimer.stop();
            _startThumbnailGeneration(merged);
        } else {
            idleThumbTimer.restart();
        }
        _maybeHydrateInitialWallpaper();
    }

    function ensureCatalogReady() {
        if (!_scanCompleted && !scanProc.running) {
            idleScanTimer.stop();
            refresh();
        } else if (_queuedThumbItems.length > 0 && !thumbProc.running && Object.keys(thumbnailMap).length === 0) {
            idleThumbTimer.stop();
            _startThumbnailGeneration(_queuedThumbItems);
        }
    }

    // =========================================================================
    // CONNECTIONS & LIFECYCLE
    // =========================================================================
    Component.onCompleted: {
        transition = "none";
        _probeBackend();
        idleScanTimer.restart();
    }

    onSwwwActiveChanged: {
        if (!swwwActive && wallpaperPath.length > 0) {
            _updateFallbackImage(wallpaperPath);
        }
    }

    Connections {
        target: Settings

        function onHydratedChanged() {
            if (Settings.hydrated) {
                svc.transition = "none";
                svc._maybeHydrateInitialWallpaper();
            }
        }

        function onResolvedWallpaperDirChanged() {
            svc.refresh();
        }

        function onWallpaperTransitionChanged() {
            svc.transition = "none";
        }

        function onWallpaperPathChanged() {
            const external = svc.stripFileScheme(Settings.wallpaperPath);
            if (svc.hydrated && svc.wallpaperMode !== "touchgrid" && external.length > 0 && external !== svc.wallpaperPath) {
                svc.setWallpaper(external, false);
            }
        }

        function onWallpaperModeChanged() {
            const externalMode = (Settings.wallpaperMode === "touchgrid") ? "touchgrid" : "image";
            if (svc.hydrated && externalMode !== svc.wallpaperMode) {
                svc.setWallpaperMode(externalMode, false);
            }
        }
    }

    Connections {
        target: ShellState

        function onHydratedChanged() {
            if (ShellState.hydrated && !svc._initialApplied) {
                svc._maybeHydrateInitialWallpaper();
            }
        }

        function onWallpaperRefreshRequested() {
            idleScanTimer.stop();
            svc.refresh();
        }

        function onWallpaperCarouselOpenChanged() {
            if (ShellState.wallpaperCarouselOpen) {
                svc.ensureCatalogReady();
            }
        }

        function onWallpaperChangeRequested(path) {
            const clean = svc.stripFileScheme(path);
            if (clean.length > 0 && clean !== svc.wallpaperPath) {
                svc.setWallpaper(clean, true);
            }
        }
    }

    // =========================================================================
    // TIMERS & PROCESSES (CLEANED UP IN Component.onDestruction)
    // =========================================================================
    Timer {
        id: idleScanTimer
        interval: 2200
        repeat: false
        onTriggered: {
            if (!svc._scanCompleted && !scanProc.running) {
                svc.refresh();
            }
        }
    }

    Timer {
        id: idleThumbTimer
        interval: 1200
        repeat: false
        onTriggered: {
            if (ShellState.controlCenterOpen) {
                // Never contend with an active Control Center interaction; retry shortly
                idleThumbTimer.restart();
                return;
            }
            if (svc._queuedThumbItems.length > 0 && !thumbProc.running) {
                svc._startThumbnailGeneration(svc._queuedThumbItems);
            }
        }
    }

    Timer {
        id: daemonRetryTimer
        interval: 150
        repeat: false
        onTriggered: svc._pollDaemonReady()
    }

    Timer {
        id: applyRetryTimer
        interval: 150
        repeat: false
        onTriggered: {
            const retryPath = svc._queuedApplyPath || svc._pendingApplyPath || svc.wallpaperPath;
            svc._queuedApplyPath = "";
            if (retryPath.length > 0) {
                svc._applyToBackend(retryPath);
            }
        }
    }

    Timer {
        id: thumbFlushTimer
        interval: 30
        repeat: false
        onTriggered: svc.thumbnailRevision += 1
    }

    Process {
        id: probeProc

        stdout: StdioCollector {
            id: probeStdout
            onStreamFinished: {
                const raw = String(probeStdout.text || "").trim();
                const parts = raw.split("|");
                if (parts.length >= 4 && parts[0] !== "qml" && parts[1].length > 0) {
                    svc.backend = parts[0];
                    svc._cliBin = parts[1];
                    svc._daemonBin = parts[2];
                    svc.daemonAvailable = true;
                    svc.daemonActive = (parts[3] === "1");
                    if (!svc.daemonActive && Settings.wallpaperMode !== "touchgrid") {
                        svc._ensureDaemonRunning();
                    }
                } else {
                    svc.backend = "qml";
                    svc._cliBin = "";
                    svc._daemonBin = "";
                    svc.daemonAvailable = false;
                    svc.daemonActive = false;
                }
                svc._backendProbed = true;
                svc._maybeHydrateInitialWallpaper();
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (!svc._backendProbed) {
                svc.backend = "qml";
                svc.daemonAvailable = false;
                svc.daemonActive = false;
                svc._backendProbed = true;
                svc._maybeHydrateInitialWallpaper();
            }
        }
    }

    Process {
        id: daemonStartProc
        onExited: (exitCode, exitStatus) => {
            daemonRetryTimer.restart();
        }
    }

    Process {
        id: daemonQueryProc
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                svc.daemonActive = true;
                const pending = svc._pendingApplyPath || svc.wallpaperPath;
                if (pending.length > 0) {
                    svc._applyToBackend(pending);
                }
            } else if (svc._daemonWaitAttempts < 12) {
                svc._daemonWaitAttempts += 1;
                daemonRetryTimer.restart();
            } else {
                console.warn("[Reticle:WallpaperService] Daemon did not become ready; falling back to QML WallpaperLayer.");
                svc.daemonActive = false;
            }
        }
    }

    Process {
        id: applyProc

        stderr: StdioCollector {
            id: applyStderr
        }

        onExited: (exitCode, exitStatus) => {
            const wasSuperseded = svc._supersededApply;
            svc._supersededApply = false;

            if (wasSuperseded) {
                // Intentionally cancelled because a newer wallpaper selection arrived
                svc._daemonApplyRetries = 0;
            } else if (exitCode === 0) {
                svc.daemonActive = true;
                svc._daemonApplyRetries = 0;
                svc._lastDaemonAppliedPath = svc._pendingApplyPath;
            } else if (exitCode === 42 || svc._daemonApplyRetries < 10) {
                // Daemon was not running (just spawned detached) or socket is still binding; retry after 150ms
                svc._daemonApplyRetries += 1;
                if (exitCode === 42) {
                    svc.daemonActive = false;
                }
                applyRetryTimer.restart();
                return;
            } else {
                const errText = String(applyStderr.text || "").trim();
                console.warn("[Reticle:WallpaperService] Backend apply failed:", svc._cliBin, exitCode, errText);
                svc._daemonApplyRetries = 0;
                svc.daemonActive = false;
                svc._updateFallbackImage(svc.wallpaperPath);
            }

            if (svc._queuedApplyPath.length > 0 && svc._queuedApplyPath !== svc._pendingApplyPath) {
                const nextPath = svc._queuedApplyPath;
                svc._queuedApplyPath = "";
                svc._applyToBackend(nextPath);
            } else {
                svc._queuedApplyPath = "";
            }
        }
    }

    Process {
        id: thumbProc

        stdout: SplitParser {
            onRead: line => svc._handleThumbLine(line)
        }

        onExited: (exitCode, exitStatus) => {
            thumbFlushTimer.stop();
            svc.thumbnailRevision += 1;
            if (svc._pendingWarmPaths.length > 0) {
                svc._startRenderedWarming(svc._pendingWarmPaths);
            }
        }
    }

    Process {
        id: warmRenderProc

        stdout: SplitParser {
            onRead: line => svc._handleRenderedLine(line)
        }
    }

    Process {
        id: frame0Proc

        stdout: StdioCollector {
            id: frame0Stdout
            onStreamFinished: {
                const outPath = String(frame0Stdout.text || "").trim();
                if (outPath.length > 0 && svc._frame0TargetPath === svc.wallpaperPath) {
                    svc.fallbackImagePath = outPath;
                }
            }
        }
    }

    Process {
        id: clearProc
    }

    Process {
        id: greeterSyncProc
    }

    Process {
        id: scanProc

        stdout: StdioCollector {
            id: scanStdout
            onStreamFinished: {
                svc._parseScanOutput(scanStdout.text);
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.scanning = false;
            ShellState.wallpapersScanning = false;
            if (!svc._scanCompleted) {
                svc._scanCompleted = true;
                svc._maybeHydrateInitialWallpaper();
            }
        }
    }

    Component.onDestruction: {
        idleScanTimer.stop();
        idleThumbTimer.stop();
        daemonRetryTimer.stop();
        applyRetryTimer.stop();
        thumbFlushTimer.stop();
        probeProc.running = false;
        daemonStartProc.running = false;
        daemonQueryProc.running = false;
        applyProc.running = false;
        thumbProc.running = false;
        warmRenderProc.running = false;
        frame0Proc.running = false;
        clearProc.running = false;
        greeterSyncProc.running = false;
        scanProc.running = false;
    }
}
