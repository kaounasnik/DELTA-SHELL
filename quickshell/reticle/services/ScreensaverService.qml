pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: svc

    // =========================================================================
    // PATHS & PUBLIC REACTIVE STATE
    // =========================================================================
    readonly property string builtinDir: decodeURIComponent(
        Qt.resolvedUrl("../screensavers").toString().replace(/^file:\/\//, "")
    ).replace(/\/+$/, "")

    readonly property string userDir: Settings.configDir + "/screensavers"

    // Catalog: [{ id, name, path, kind, source, ext, badge, fileName }]
    property var screensavers: []
    property string selectedId: Settings.screensaverStyle || "radar"
    readonly property var selectedScreensaver: {
        const list = Array.isArray(screensavers) ? screensavers : [];
        if (list.length === 0) {
            return null;
        }
        for (let i = 0; i < list.length; ++i) {
            if (list[i].id === selectedId) {
                return list[i];
            }
        }
        for (let j = 0; j < list.length; ++j) {
            if (list[j].id === "radar") {
                return list[j];
            }
        }
        return list[0];
    }

    property int reloadRevision: 0
    property bool scanning: false
    property bool busy: false
    property string errorMessage: ""
    property bool hydrated: false

    // Phase 9: Full-screen unlocked ScreensaverOverlay state (0% idle CPU when inactive).
    // Locking is decoupled and governed exclusively by hypridle -> lock lockSilent.
    property bool overlayActive: false
    property bool previewMode: false

    property string _pendingSelectId: ""
    property string _pendingImportTargetId: ""
    property bool _rescanQueued: false

    readonly property var _builtinMeta: ({
        "radar.qml":    { id: "radar",    name: "Tactical Radar", order: 0 },
        "datarain.qml": { id: "datarain", name: "Data Rain",      order: 1 },
        "orbital.qml":  { id: "orbital",  name: "Orbital HUD",    order: 2 },
        "oled.qml":     { id: "oled",     name: "OLED Standby",   order: 3 }
    })

    readonly property string _templateQmlContent: [
        "import QtQuick",
        "",
        "// Reticle Shell — Custom QML Screensaver Template",
        "// Drop any .qml, .mp4, .webm, .gif, .png, or .jpg into ~/.config/reticle/screensavers/",
        "//",
        "// Standard Reticle Screensaver Contract:",
        "//   running     (bool)  — Bind all timers/animations to `running` for 0% idle CPU",
        "//   accentColor (color) — Live system/wallpaper accent color",
        "//   isPreview   (bool)  — True in the 16:9 Settings preview, false in full-screen",
        "Item {",
        "    id: root",
        "",
        "    property bool running: false",
        "    property color accentColor: \"#0A84FF\"",
        "    property bool isPreview: false",
        "",
        "    anchors.fill: parent",
        "",
        "    Canvas {",
        "        id: canvas",
        "        anchors.fill: parent",
        "        renderStrategy: Canvas.Cooperative",
        "        antialiasing: true",
        "",
        "        property real phase: 0.0",
        "",
        "        FrameAnimation {",
        "            running: root.running && root.visible",
        "            onTriggered: {",
        "                canvas.phase += Math.min(0.05, frameTime);",
        "                canvas.requestPaint();",
        "            }",
        "        }",
        "",
        "        onWidthChanged: if (width > 0 && height > 0) requestPaint()",
        "        onHeightChanged: if (width > 0 && height > 0) requestPaint()",
        "        Component.onCompleted: if (width > 0 && height > 0) requestPaint()",
        "",
        "        onPaint: {",
        "            const ctx = getContext(\"2d\");",
        "            const w = width;",
        "            const h = height;",
        "            if (w <= 0 || h <= 0) return;",
        "",
        "            const acc = root.accentColor;",
        "            const r = Math.round(acc.r * 255);",
        "            const g = Math.round(acc.g * 255);",
        "            const b = Math.round(acc.b * 255);",
        "            const t = phase;",
        "            const sc = root.isPreview ? 1.0 : Math.max(1.4, Math.min(3.0, Math.min(w, h) / 360.0));",
        "",
        "            // Pure OLED black backdrop",
        "            ctx.fillStyle = \"#000000\";",
        "            ctx.fillRect(0, 0, w, h);",
        "",
        "            const cx = w * 0.5;",
        "            const cy = h * 0.5;",
        "            const baseR = Math.min(w, h) * 0.30;",
        "            const breathe = 1.0 + 0.04 * Math.sin(t * 1.4);",
        "",
        "            // Concentric breathing rings",
        "            ctx.strokeStyle = \"rgba(\" + r + \",\" + g + \",\" + b + \",0.26)\";",
        "            ctx.lineWidth = 1.4 * sc;",
        "            ctx.beginPath();",
        "            ctx.arc(cx, cy, baseR * breathe, 0, Math.PI * 2);",
        "            ctx.stroke();",
        "",
        "            ctx.strokeStyle = \"rgba(255,255,255,0.12)\";",
        "            ctx.lineWidth = 1.0 * sc;",
        "            ctx.beginPath();",
        "            ctx.arc(cx, cy, baseR * 1.32, 0, Math.PI * 2);",
        "            ctx.stroke();",
        "",
        "            // Orbiting pulse beacon",
        "            const angle = t * 0.9;",
        "            const bx = cx + Math.cos(angle) * baseR * breathe;",
        "            const by = cy + Math.sin(angle) * baseR * breathe;",
        "            ctx.fillStyle = \"rgba(\" + r + \",\" + g + \",\" + b + \",0.95)\";",
        "            ctx.beginPath();",
        "            ctx.arc(bx, by, 3.2 * sc, 0, Math.PI * 2);",
        "            ctx.fill();",
        "",
        "            // Centered live clock",
        "            const now = Qt.formatDateTime(new Date(), \"HH:mm\");",
        "            const fontPx = root.isPreview ? 16 : Math.max(36, Math.round(baseR * 0.42));",
        "            ctx.fillStyle = \"rgba(255,255,255,0.90)\";",
        "            ctx.font = \"600 \" + fontPx + \"px monospace\";",
        "            ctx.textAlign = \"center\";",
        "            ctx.textBaseline = \"middle\";",
        "            ctx.fillText(now, cx, cy);",
        "        }",
        "    }",
        "",
        "    onAccentColorChanged: canvas.requestPaint()",
        "    onIsPreviewChanged: canvas.requestPaint()",
        "}",
        ""
    ].join("\n")

    // =========================================================================
    // POSIX SH SCRIPTS (ZERO BACKGROUND POLLING)
    // =========================================================================
    readonly property string _scanScript: [
        "builtin_dir=\"$1\"",
        "user_dir=\"$2\"",
        "if [ -n \"$user_dir\" ]; then",
        "  mkdir -p \"$user_dir\" 2>/dev/null || true",
        "fi",
        "scan_one() {",
        "  tag=\"$1\"; dir=\"$2\"",
        "  [ -n \"$dir\" ] && [ -d \"$dir\" ] || return 0",
        "  find \"$dir\" -maxdepth 1 -type f \\( -iname '*.qml' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.gif' -o -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' \\) 2>/dev/null | LC_ALL=C sort -f | while IFS= read -r f; do",
        "    [ -n \"$f\" ] && printf 'ITEM|%s|%s\\n' \"$tag\" \"$f\"",
        "  done",
        "}",
        "scan_one builtin \"$builtin_dir\"",
        "scan_one user \"$user_dir\""
    ].join("\n")

    readonly property string _importScript: [
        "src=\"$1\"",
        "dst_dir=\"$2\"",
        "dst_name=\"$3\"",
        "mkdir -p \"$dst_dir\" || exit 1",
        "[ -f \"$src\" ] || exit 2",
        "dst=\"$dst_dir/$dst_name\"",
        "real_src=\"$(readlink -f \"$src\" 2>/dev/null || printf '%s' \"$src\")\"",
        "real_dst=\"$(readlink -f \"$dst\" 2>/dev/null || printf '%s' \"$dst\")\"",
        "if [ \"$real_src\" != \"$real_dst\" ]; then",
        "  cp -f \"$src\" \"$dst\" || exit 3",
        "fi",
        "printf 'OK|%s\\n' \"$dst\""
    ].join("\n")

    readonly property string _writeTemplateScript: [
        "dst_dir=\"$1\"",
        "content=\"$2\"",
        "mkdir -p \"$dst_dir\" || exit 1",
        "dst=\"$dst_dir/custom-template.qml\"",
        "tmp=\"$dst_dir/.custom-template.qml.tmp.$$\"",
        "printf '%s' \"$content\" > \"$tmp\" && mv -f \"$tmp\" \"$dst\" || { rm -f \"$tmp\"; exit 2; }",
        "printf 'OK|%s\\n' \"$dst\""
    ].join("\n")

    // =========================================================================
    // HELPERS
    // =========================================================================
    function stripFileScheme(rawPath) {
        if (rawPath === undefined || rawPath === null) {
            return "";
        }
        let s = String(rawPath).trim();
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

    function kindForExt(ext) {
        if (ext === "qml") return "qml";
        if (ext === "mp4" || ext === "webm") return "video";
        if (ext === "gif") return "gif";
        if (ext === "png" || ext === "jpg" || ext === "jpeg") return "image";
        return "";
    }

    function badgeForExt(ext) {
        if (ext === "jpeg") return "JPG";
        return String(ext || "").toUpperCase();
    }

    function formatDisplayName(fileName, sourceTag) {
        if (sourceTag === "builtin") {
            const lower = fileName.toLowerCase();
            if (_builtinMeta[lower]) {
                return _builtinMeta[lower].name;
            }
            const dot = fileName.lastIndexOf(".");
            const stem = dot > 0 ? fileName.slice(0, dot) : fileName;
            return stem.replace(/[-_]+/g, " ").replace(/\b\w/g, ch => ch.toUpperCase());
        }
        return fileName;
    }

    // =========================================================================
    // PUBLIC API
    // =========================================================================
    function scanScreensavers() {
        if (scanProc.running) {
            _rescanQueued = true;
            return;
        }
        scanning = true;
        scanProc.command = ["sh", "-c", _scanScript, "_", builtinDir, userDir];
        scanProc.running = true;
    }

    function selectScreensaver(id) {
        const cleaned = String(id || "").trim();
        if (cleaned.length === 0) {
            return false;
        }
        errorMessage = "";
        selectedId = cleaned;
        if (Settings.screensaverStyle !== cleaned) {
            Settings.screensaverStyle = cleaned;
            Settings.save();
        }
        return true;
    }

    function importScreensaver(sourcePath) {
        const clean = stripFileScheme(sourcePath);
        if (clean.length === 0) {
            return false;
        }
        const ext = fileExt(clean);
        const kind = kindForExt(ext);
        if (kind.length === 0) {
            errorMessage = "Unsupported file type (." + (ext || "?") + "). Use .qml, .mp4, .webm, .gif, .png, or .jpg.";
            return false;
        }
        if (importProc.running) {
            return false;
        }
        const fname = baseName(clean);
        if (fname.length === 0) {
            return false;
        }
        errorMessage = "";
        busy = true;
        _pendingImportTargetId = "user:" + fname;
        importProc.command = ["sh", "-c", _importScript, "_", clean, userDir, fname];
        importProc.running = true;
        return true;
    }

    function createTemplateQml() {
        if (templateProc.running) {
            return false;
        }
        errorMessage = "";
        busy = true;
        templateProc.command = ["sh", "-c", _writeTemplateScript, "_", userDir, _templateQmlContent];
        templateProc.running = true;
        return true;
    }

    function openUserFolder() {
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$1\" && exec xdg-open \"$1\"",
            "_", userDir
        ]);
    }

    // =========================================================================
    // PHASE 9: FULL-SCREEN UNLOCKED SCREENSAVER OVERLAY
    // =========================================================================
    function startScreensaver() {
        if (ShellState.screenLocked) {
            return false;
        }
        ShellState.closeAllOverlays();
        if (!hydrated || !Array.isArray(screensavers) || screensavers.length === 0) {
            scanScreensavers();
        }
        previewMode = false;
        overlayActive = true;
        return true;
    }

    function previewScreensaver() {
        if (ShellState.screenLocked) {
            return false;
        }
        ShellState.closeAllOverlays();
        if (!hydrated || !Array.isArray(screensavers) || screensavers.length === 0) {
            scanScreensavers();
        }
        previewMode = true;
        overlayActive = true;
        return true;
    }

    function stopScreensaver() {
        previewMode = false;
        overlayActive = false;
    }

    function toggleScreensaver() {
        if (overlayActive) {
            stopScreensaver();
            return false;
        }
        return startScreensaver();
    }

    // =========================================================================
    // INTERNAL PARSING & SYNC
    // =========================================================================
    function _parseScanOutput(rawOutput) {
        const lines = String(rawOutput || "").split("\n");
        const builtins = [];
        const users = [];
        const seen = ({});

        for (let i = 0; i < lines.length; ++i) {
            const line = lines[i].trim();
            if (line.indexOf("ITEM|") !== 0) {
                continue;
            }
            const rest = line.slice(5);
            const sep = rest.indexOf("|");
            if (sep <= 0) {
                continue;
            }
            const sourceTag = rest.slice(0, sep).trim();
            const fpath = rest.slice(sep + 1).trim();
            if (fpath.length === 0 || seen[fpath]) {
                continue;
            }
            const fname = baseName(fpath);
            const ext = fileExt(fpath);
            const kind = kindForExt(ext);
            if (kind.length === 0) {
                continue;
            }
            seen[fpath] = true;

            let itemId = "";
            let order = 100;
            if (sourceTag === "builtin") {
                const lower = fname.toLowerCase();
                if (_builtinMeta[lower]) {
                    itemId = _builtinMeta[lower].id;
                    order = _builtinMeta[lower].order;
                } else {
                    const dot = fname.lastIndexOf(".");
                    itemId = dot > 0 ? fname.slice(0, dot).toLowerCase() : fname.toLowerCase();
                }
            } else {
                itemId = "user:" + fname;
            }

            const entry = {
                id: itemId,
                name: formatDisplayName(fname, sourceTag),
                path: fpath,
                kind: kind,
                source: sourceTag,
                ext: ext,
                badge: badgeForExt(ext),
                fileName: fname,
                _order: order
            };

            if (sourceTag === "builtin") {
                builtins.push(entry);
            } else {
                users.push(entry);
            }
        }

        builtins.sort((a, b) => {
            if (a._order !== b._order) return a._order - b._order;
            return a.name.localeCompare(b.name, undefined, { sensitivity: "base" });
        });
        users.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }));

        const merged = builtins.concat(users);
        screensavers = merged;
        reloadRevision += 1;
        hydrated = true;

        if (_pendingSelectId.length > 0) {
            const want = _pendingSelectId;
            _pendingSelectId = "";
            selectScreensaver(want);
            return;
        }

        // Reconcile persisted selection if a custom file was removed externally
        if (merged.length > 0) {
            let found = false;
            for (let k = 0; k < merged.length; ++k) {
                if (merged[k].id === selectedId) {
                    found = true;
                    break;
                }
            }
            if (!found && Settings.hydrated) {
                selectedId = merged[0].id;
            }
        }
    }

    // =========================================================================
    // LIFECYCLE & PROCESSES
    // =========================================================================
    Timer {
        id: startupScanTimer
        interval: 2100
        repeat: false
        onTriggered: svc.scanScreensavers()
    }

    Component.onCompleted: {
        if (Settings.screensaverStyle && Settings.screensaverStyle.length > 0) {
            selectedId = Settings.screensaverStyle;
        }
        startupScanTimer.restart();
    }

    Component.onDestruction: {
        startupScanTimer.stop();
        if (scanProc.running) scanProc.running = false;
        if (importProc.running) importProc.running = false;
        if (templateProc.running) templateProc.running = false;
    }

    Connections {
        target: ShellState

        function onScreenLockedChanged() {
            if (ShellState.screenLocked && svc.overlayActive) {
                svc.stopScreensaver();
            }
        }
    }

    Connections {
        target: Settings

        function onHydratedChanged() {
            if (Settings.hydrated && Settings.screensaverStyle && Settings.screensaverStyle.length > 0) {
                svc.selectedId = Settings.screensaverStyle;
            }
        }

        function onScreensaverStyleChanged() {
            const next = String(Settings.screensaverStyle || "").trim();
            if (next.length > 0 && next !== svc.selectedId) {
                svc.selectedId = next;
            }
        }
    }

    Process {
        id: scanProc

        stdout: StdioCollector {
            id: scanStdout
        }

        onExited: (exitCode, exitStatus) => {
            svc.scanning = false;
            svc._parseScanOutput(scanStdout.text || "");
            if (svc._rescanQueued) {
                svc._rescanQueued = false;
                svc.scanScreensavers();
            }
        }
    }

    Process {
        id: importProc

        stderr: StdioCollector {
            id: importStderr
        }

        onExited: (exitCode, exitStatus) => {
            svc.busy = false;
            if (exitCode === 0) {
                svc._pendingSelectId = svc._pendingImportTargetId;
                svc._pendingImportTargetId = "";
                svc.scanScreensavers();
            } else {
                svc._pendingImportTargetId = "";
                const err = String(importStderr.text || "").trim();
                svc.errorMessage = err.length > 0 ? ("Import failed: " + err) : "Failed to import screensaver file.";
            }
        }
    }

    Process {
        id: templateProc

        stderr: StdioCollector {
            id: templateStderr
        }

        onExited: (exitCode, exitStatus) => {
            svc.busy = false;
            if (exitCode === 0) {
                svc._pendingSelectId = "user:custom-template.qml";
                svc.scanScreensavers();
            } else {
                const err = String(templateStderr.text || "").trim();
                svc.errorMessage = err.length > 0 ? ("Template creation failed: " + err) : "Failed to create custom-template.qml.";
            }
        }
    }
}
