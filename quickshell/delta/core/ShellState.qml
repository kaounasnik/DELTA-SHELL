pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "."

Singleton {
    id: state

    // Docked island IDs displayed inside the top-center Dynamic Island
    property var dockedIds: []

    // Persisted island IDs pinned to the Control Center "Home" tab
    property var homeIds: []
    property bool homeIdsInitialized: false

    // Persisted desktop wallpaper path rendered natively by WallpaperLayer
    property string currentWallpaper: ""

    // Discovered wallpaper catalog: [{ fileName, filePath, fileUrl }]
    property var wallpaperList: []
    property string wallpaperSourceDir: ""
    property bool wallpapersScanning: false

    // Detached island IDs (drives Variants without recreating FloatingWindows on mode toggle)
    property var detachedIds: []

    // Lookup map: { "<id>": "extended" | "expanded" }
    property var detachedMap: ({})

    // Transient interaction state for docked islands (only one expanded at a time)
    property string hoveredId: ""
    property string expandedId: ""

    // Top-level focus-grab overlays (strictly mutually exclusive)
    property bool controlCenterOpen: false
    property bool launcherOpen: false
    property bool wallpaperCarouselOpen: false
    property string launcherInitialQuery: ""

    // Emitted when a caller injects a query (e.g. ">") while launcher is already open
    signal launcherQueryInjected(string query)

    // True once initial state.json read completes or initializes
    property bool hydrated: false

    readonly property string wallpaperScanScript: [
        "primary=\"$1\"",
        "scan_dir() {",
        "  find \"$1\" -maxdepth \"$2\" -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | LC_ALL=C sort -f",
        "}",
        "res=\"\"",
        "src=\"\"",
        "if [ -n \"$primary\" ] && [ -d \"$primary\" ]; then",
        "  res=\"$(scan_dir \"$primary\" 2)\"",
        "  if [ -n \"$res\" ]; then",
        "    src=\"$primary\"",
        "  fi",
        "fi",
        "if [ -z \"$res\" ] && [ -d \"/usr/share/wallpapers\" ]; then",
        "  res=\"$(scan_dir \"/usr/share/wallpapers\" 2)\"",
        "  if [ -z \"$res\" ]; then",
        "    res=\"$(scan_dir \"/usr/share/wallpapers\" 4)\"",
        "  fi",
        "  if [ -n \"$res\" ]; then",
        "    src=\"/usr/share/wallpapers\"",
        "  fi",
        "fi",
        "printf '%s\\n' \"$src\"",
        "if [ -n \"$res\" ]; then",
        "  printf '%s\\n' \"$res\"",
        "fi"
    ].join("\n")

    // Hard mutual-exclusion guards so two HyprlandFocusGrab layers never deadlock
    onControlCenterOpenChanged: {
        if (controlCenterOpen) {
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) {
                wallpaperCarouselOpen = false;
            }
            collapseAll();
        }
    }

    onLauncherOpenChanged: {
        if (launcherOpen) {
            if (controlCenterOpen) {
                controlCenterOpen = false;
            }
            if (wallpaperCarouselOpen) {
                wallpaperCarouselOpen = false;
            }
            collapseAll();
        }
    }

    onWallpaperCarouselOpenChanged: {
        if (wallpaperCarouselOpen) {
            if (controlCenterOpen) {
                controlCenterOpen = false;
            }
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            collapseAll();
        }
    }

    Component.onCompleted: {
        refreshWallpapers();
    }

    Connections {
        target: Settings
        function onResolvedWallpaperDirChanged() {
            state.refreshWallpapers();
        }
    }

    function resolveUserDir(rawPath) {
        const home = Quickshell.env("HOME") || "";
        const input = (typeof rawPath === "string") ? rawPath.trim() : "";
        if (input.length === 0) {
            return home + "/Pictures/Wallpapers";
        }
        if (input === "~") {
            return home;
        }
        if (input.indexOf("~/") === 0) {
            return home + input.slice(1);
        }
        if (input.indexOf("$HOME") === 0) {
            return home + input.slice(5);
        }
        return input;
    }

    function toFileUrl(filePath) {
        if (!filePath || filePath.length === 0) {
            return "";
        }
        if (filePath.indexOf("file://") === 0) {
            return filePath;
        }
        const segments = filePath.split("/");
        for (let i = 0; i < segments.length; ++i) {
            segments[i] = encodeURIComponent(segments[i]);
        }
        return "file://" + segments.join("/");
    }

    function baseName(filePath) {
        if (!filePath) {
            return "";
        }
        const idx = filePath.lastIndexOf("/");
        return idx >= 0 ? filePath.slice(idx + 1) : filePath;
    }

    function refreshWallpapers() {
        if (wallpaperScanProc.running) {
            return;
        }
        const targetDir = resolveUserDir(Settings.wallpaperDir);
        wallpaperScanProc.command = ["sh", "-c", wallpaperScanScript, "_", targetDir];
        wallpapersScanning = true;
        wallpaperScanProc.running = true;
    }

    function parseWallpaperScan(rawOutput) {
        const text = rawOutput || "";
        const lines = text.split("\n");
        const detectedSource = (lines.length > 0) ? lines[0].trim() : "";
        const items = [];

        for (let i = 1; i < lines.length; ++i) {
            const p = lines[i].trim();
            if (p.length === 0) {
                continue;
            }
            items.push({
                fileName: baseName(p),
                filePath: p,
                fileUrl: toFileUrl(p)
            });
        }

        items.sort((a, b) => a.fileName.localeCompare(b.fileName, undefined, { sensitivity: "base" }));
        wallpaperSourceDir = detectedSource;
        wallpaperList = items;
    }

    function setWallpaper(path) {
        if (typeof path !== "string") {
            return;
        }
        const trimmed = path.trim();
        if (trimmed === currentWallpaper) {
            return;
        }
        currentWallpaper = trimmed;
        persistState();
    }

    function setCurrentWallpaper(path) {
        setWallpaper(path);
    }

    function isDocked(id) {
        return dockedIds.indexOf(id) !== -1;
    }

    function isDetached(id) {
        return detachedIds.indexOf(id) !== -1;
    }

    function isActive(id) {
        return isDocked(id) || isDetached(id);
    }

    function isHome(id) {
        return homeIds.indexOf(id) !== -1;
    }

    function toggleHome(id) {
        if (!IslandRegistry.exists(id)) {
            console.warn("[Delta] Cannot toggle Home for unknown island:", id);
            return false;
        }

        const idx = homeIds.indexOf(id);
        const next = homeIds.slice();
        let added = false;
        if (idx !== -1) {
            next.splice(idx, 1);
            added = false;
        } else {
            next.push(id);
            added = true;
        }

        homeIds = next;
        homeIdsInitialized = true;
        persistState();
        return added;
    }

    function detachedMode(id) {
        return detachedMap[id] || "expanded";
    }

    function normalizeDetachMode(id, mode) {
        const candidate = (mode === "extended" || mode === "expanded") ? mode : "expanded";
        if (IslandRegistry.supportsStage(id, candidate)) {
            return candidate;
        }
        if (IslandRegistry.supportsStage(id, "expanded")) {
            return "expanded";
        }
        return "extended";
    }

    function activateIsland(id) {
        if (!IslandRegistry.exists(id)) {
            console.warn("[Delta] Unknown island id:", id);
            return false;
        }

        if (isDetached(id)) {
            return redockIsland(id);
        }

        if (!isDocked(id)) {
            const next = dockedIds.slice();
            next.push(id);
            dockedIds = next;
            persistState();
        }
        return true;
    }

    function closeIsland(id) {
        let changed = false;

        if (hoveredId === id) {
            hoveredId = "";
        }
        if (expandedId === id) {
            expandedId = "";
        }

        const dockedIdx = dockedIds.indexOf(id);
        if (dockedIdx !== -1) {
            const nextDocked = dockedIds.slice();
            nextDocked.splice(dockedIdx, 1);
            dockedIds = nextDocked;
            changed = true;
            persistState();
        }

        const detachedIdx = detachedIds.indexOf(id);
        if (detachedIdx !== -1) {
            const nextDetached = detachedIds.slice();
            nextDetached.splice(detachedIdx, 1);
            detachedIds = nextDetached;

            const nextMap = Object.assign({}, detachedMap);
            delete nextMap[id];
            detachedMap = nextMap;
            changed = true;
        }

        return changed;
    }

    function detachIsland(id, mode) {
        if (!IslandRegistry.exists(id)) {
            console.warn("[Delta] Cannot detach unknown island:", id);
            return false;
        }

        const resolvedMode = normalizeDetachMode(id, mode);

        if (hoveredId === id) {
            hoveredId = "";
        }
        if (expandedId === id) {
            expandedId = "";
        }

        const dockedIdx = dockedIds.indexOf(id);
        if (dockedIdx !== -1) {
            const nextDocked = dockedIds.slice();
            nextDocked.splice(dockedIdx, 1);
            dockedIds = nextDocked;
            persistState();
        }

        const nextMap = Object.assign({}, detachedMap);
        nextMap[id] = resolvedMode;
        detachedMap = nextMap;

        if (!isDetached(id)) {
            const nextDetached = detachedIds.slice();
            nextDetached.push(id);
            detachedIds = nextDetached;
        }
        return true;
    }

    function setDetachedMode(id, mode) {
        if (!isDetached(id)) {
            return false;
        }
        const resolvedMode = normalizeDetachMode(id, mode);
        if (detachedMap[id] === resolvedMode) {
            return true;
        }
        const nextMap = Object.assign({}, detachedMap);
        nextMap[id] = resolvedMode;
        detachedMap = nextMap;
        return true;
    }

    function toggleDetachedMode(id) {
        if (!isDetached(id)) {
            return false;
        }
        const nextMode = detachedMode(id) === "expanded" ? "extended" : "expanded";
        return setDetachedMode(id, nextMode);
    }

    function redockIsland(id) {
        if (!IslandRegistry.exists(id)) {
            return false;
        }

        const detachedIdx = detachedIds.indexOf(id);
        if (detachedIdx !== -1) {
            const nextDetached = detachedIds.slice();
            nextDetached.splice(detachedIdx, 1);
            detachedIds = nextDetached;

            const nextMap = Object.assign({}, detachedMap);
            delete nextMap[id];
            detachedMap = nextMap;
        }

        if (!isDocked(id)) {
            const nextDocked = dockedIds.slice();
            nextDocked.push(id);
            dockedIds = nextDocked;
            persistState();
        }
        return true;
    }

    function setHovered(id) {
        if (id === "" || isDocked(id)) {
            hoveredId = id;
        }
    }

    function setExpanded(id) {
        if (id === "") {
            expandedId = "";
            return;
        }
        if (!isDocked(id)) {
            return;
        }
        expandedId = (expandedId === id) ? "" : id;
        if (expandedId !== "") {
            hoveredId = id;
            controlCenterOpen = false;
            launcherOpen = false;
            wallpaperCarouselOpen = false;
        }
    }

    function collapseAll() {
        expandedId = "";
        hoveredId = "";
    }

    function toggleControlCenter() {
        if (controlCenterOpen) {
            controlCenterOpen = false;
        } else {
            launcherOpen = false;
            launcherInitialQuery = "";
            wallpaperCarouselOpen = false;
            collapseAll();
            controlCenterOpen = true;
        }
        return controlCenterOpen;
    }

    function openLauncher(initialQuery) {
        const q = (typeof initialQuery === "string") ? initialQuery : "";
        controlCenterOpen = false;
        wallpaperCarouselOpen = false;
        collapseAll();
        launcherInitialQuery = q;

        if (launcherOpen) {
            launcherQueryInjected(q);
        } else {
            launcherOpen = true;
        }
        return true;
    }

    function closeLauncher() {
        launcherOpen = false;
        launcherInitialQuery = "";
    }

    function toggleLauncher() {
        if (launcherOpen) {
            closeLauncher();
            return false;
        }
        return openLauncher("");
    }

    function openHotSettings() {
        return openLauncher(">");
    }

    function openWallpaperCarousel() {
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        collapseAll();
        refreshWallpapers();
        wallpaperCarouselOpen = true;
        return true;
    }

    function closeWallpaperCarousel() {
        wallpaperCarouselOpen = false;
    }

    function toggleWallpaperCarousel() {
        if (wallpaperCarouselOpen) {
            closeWallpaperCarousel();
            return false;
        }
        return openWallpaperCarousel();
    }

    function persistState() {
        if (!hydrated) {
            return;
        }
        stateAdapter.dockedIds = dockedIds.slice();
        stateAdapter.homeIds = homeIds.slice();
        stateAdapter.homeIdsInitialized = homeIdsInitialized;
        stateAdapter.currentWallpaper = currentWallpaper;
        stateFile.writeAdapter();
    }

    Process {
        id: wallpaperScanProc

        stdout: StdioCollector {
            id: wallpaperStdout
            onStreamFinished: {
                state.parseWallpaperScan(wallpaperStdout.text);
            }
        }

        onExited: (exitCode, exitStatus) => {
            state.wallpapersScanning = false;
        }
    }

    FileView {
        id: stateFile
        path: Quickshell.statePath("state.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const validDocked = [];
            const savedDocked = stateAdapter.dockedIds || [];
            for (let i = 0; i < savedDocked.length; ++i) {
                const id = savedDocked[i];
                if (IslandRegistry.exists(id) && validDocked.indexOf(id) === -1) {
                    validDocked.push(id);
                }
            }
            state.dockedIds = validDocked;
            state.currentWallpaper = stateAdapter.currentWallpaper || "";

            let needsPersist = false;
            if (stateAdapter.homeIdsInitialized) {
                const validHome = [];
                const savedHome = stateAdapter.homeIds || [];
                for (let j = 0; j < savedHome.length; ++j) {
                    const hid = savedHome[j];
                    if (IslandRegistry.exists(hid) && validHome.indexOf(hid) === -1) {
                        validHome.push(hid);
                    }
                }
                state.homeIds = validHome;
                state.homeIdsInitialized = true;
            } else {
                state.homeIds = IslandRegistry.defaultHomeIds();
                state.homeIdsInitialized = true;
                needsPersist = true;
            }

            state.hydrated = true;
            if (needsPersist) {
                state.persistState();
            }
        }

        onLoadFailed: error => {
            state.homeIds = IslandRegistry.defaultHomeIds();
            state.homeIdsInitialized = true;
            state.hydrated = true;

            if (error === FileViewError.FileNotFound) {
                state.persistState();
            } else {
                console.warn("[Delta] state.json load error:", FileViewError.toString(error));
            }
        }

        JsonAdapter {
            id: stateAdapter
            property list<string> dockedIds: []
            property list<string> homeIds: []
            property bool homeIdsInitialized: false
            property string currentWallpaper: ""
        }
    }
}
