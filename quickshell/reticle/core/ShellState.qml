pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "."

Singleton {
    id: state

    // Docked standard island IDs displayed inside the top-center Dynamic Island
    property var dockedIds: []
    readonly property var activeIds: dockedIds

    // Persisted island IDs pinned to the Control Center "Home" tab (starts empty by default)
    property var homeIds: []

    // Persisted desktop wallpaper path rendered natively by WallpaperLayer
    property string currentWallpaper: ""

    // Persisted Do Not Disturb state
    property bool dndEnabled: false

    // Persisted Batch 1C toggle states
    property bool autoRotateEnabled: false
    property bool trayEnabled: true
    property bool airplaneEnabled: false

    // Persisted Batch 3B Auto-Hide Main Island state (backed by ~/.config/reticle/settings.json)
    readonly property bool autoHideBar: Settings.autoHideBar

    // Discovered wallpaper catalog: [{ fileName, filePath, fileUrl }]
    property var wallpaperList: []
    property string wallpaperSourceDir: ""
    property bool wallpapersScanning: false

    // Detached island IDs (drives Variants without recreating FloatingWindows on mode toggle)
    property var detachedIds: []

    // Lookup map: { "<id>": "extended" | "expanded" }
    property var detachedMap: ({})

    // Transient hosted islands mounted inside Reticle Settings → Islands → Home (never persisted, never docked)
    property var hostedIds: []
    property var hostedExpandedIds: []

    // Transient interaction state for docked islands (only one expanded at a time)
    property string hoveredId: ""
    property string hoveredScreen: ""
    property string expandedId: ""
    property string stagedExtendedId: ""
    property string reorderingId: ""
    property bool penAutoDocked: false

    onExpandedIdChanged: {
        if (hoveredId !== "") {
            hoveredId = "";
            hoveredScreen = "";
        }
        if (expandedId !== "" && stagedExtendedId !== "") {
            stagedExtendedId = "";
        }
    }

    onReorderingIdChanged: {
        if (reorderingId !== "" && hoveredId !== "") {
            hoveredId = "";
            hoveredScreen = "";
        }
        if (reorderingId !== "" && stagedExtendedId !== "") {
            stagedExtendedId = "";
        }
    }

    // True strictly while an expanded docked island has an active text input (e.g. Wi-Fi PSK)
    property bool islandNeedsKeyboard: false

    // Top-level focus-grab / exclusive overlays (strictly mutually exclusive)
    property bool controlCenterOpen: false
    property bool launcherOpen: false
    property bool wallpaperCarouselOpen: false
    property bool powerOverlayOpen: false
    property bool brightnessOverlayOpen: false
    property bool clipboardOverlayOpen: false
    property bool screenshotHudOpen: false
    property bool emojiOverlayOpen: false
    property string launcherInitialQuery: ""
    property string controlCenterTab: "Home"

    // Transient Wayland session lock & Polkit overlay state (never persisted to state.json)
    property bool screenLocked: false
    property bool lockScreensaverMode: false
    property bool polkitOpen: false

    // Unified Hot Appearing Island state ("", "audio", "battery", "brightness", "notifications", "btdevices", "water", "pomodoro", "idle-inhibitor", or "pen")
    property string hotIslandId: ""
    property bool hotIslandPaused: false
    property var _hotPauseSources: ({})

    // Emitted when a caller injects a query (e.g. ">") while launcher is already open
    signal launcherQueryInjected(string query)

    // Emitted when IPC/caller selects a Control Center category tab
    signal controlCenterTabRequested(string tab)

    // Emitted when a capture action ("qr" | "ocr") is triggered via IPC / ShellState
    signal captureActionRequested(string mode)

    // Emitted when the Reticle Settings window is requested via Control Center / IPC / ShellState
    signal settingsOpenRequested(string categoryId)

    // Emitted to delegate wallpaper catalog scanning & updates to WallpaperService (single owner)
    signal wallpaperRefreshRequested()
    signal wallpaperChangeRequested(string path)

    // Color Picker process coordination state (transient, never persisted)
    property bool _pickerExited: false
    property bool _pickerStdoutDone: false
    property int _pickerExitCode: 0

    // True once initial state.json read completes or initializes
    property bool hydrated: false

    // Hard mutual-exclusion guards so two focus-grab / exclusive layers never deadlock
    onControlCenterOpenChanged: {
        if (controlCenterOpen) {
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onLauncherOpenChanged: {
        if (launcherOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onWallpaperCarouselOpenChanged: {
        if (wallpaperCarouselOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onPowerOverlayOpenChanged: {
        if (powerOverlayOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onBrightnessOverlayOpenChanged: {
        if (brightnessOverlayOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onClipboardOverlayOpenChanged: {
        if (clipboardOverlayOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onScreenshotHudOpenChanged: {
        if (screenshotHudOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (emojiOverlayOpen) emojiOverlayOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onEmojiOverlayOpenChanged: {
        if (emojiOverlayOpen) {
            if (controlCenterOpen) controlCenterOpen = false;
            if (launcherOpen) {
                launcherOpen = false;
                launcherInitialQuery = "";
            }
            if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
            if (powerOverlayOpen) powerOverlayOpen = false;
            if (brightnessOverlayOpen) brightnessOverlayOpen = false;
            if (clipboardOverlayOpen) clipboardOverlayOpen = false;
            if (screenshotHudOpen) screenshotHudOpen = false;
            clearHotIsland();
            collapseAll();
        }
    }

    onScreenLockedChanged: {
        if (screenLocked) {
            clearHotIsland();
            closeAllOverlays();
        } else {
            lockScreensaverMode = false;
        }
    }

    onPolkitOpenChanged: {
        if (polkitOpen) {
            clearHotIsland();
        }
    }

    onHotIslandPausedChanged: {
        if (hotIslandId === "") {
            hotHideTimer.stop();
            return;
        }
        if (hotIslandPaused) {
            hotHideTimer.stop();
        } else {
            hotHideTimer.interval = 1200;
            hotHideTimer.restart();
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
        wallpaperRefreshRequested();
    }

    function syncWallpaperFromService(path) {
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
        wallpaperChangeRequested(trimmed);
    }

    function setCurrentWallpaper(path) {
        setWallpaper(path);
    }

    function setDndEnabled(val) {
        const next = !!val;
        if (dndEnabled === next) {
            return;
        }
        dndEnabled = next;
        persistState();
    }

    function toggleDnd() {
        setDndEnabled(!dndEnabled);
        return dndEnabled;
    }

    function setAutoRotateEnabled(val) {
        const next = !!val;
        if (autoRotateEnabled === next) {
            return;
        }
        autoRotateEnabled = next;
        persistState();
    }

    function toggleAutoRotate() {
        setAutoRotateEnabled(!autoRotateEnabled);
        return autoRotateEnabled;
    }

    function setTrayEnabled(val) {
        const next = !!val;
        if (trayEnabled === next) {
            return;
        }
        trayEnabled = next;
        persistState();
    }

    function toggleTray() {
        setTrayEnabled(!trayEnabled);
        return trayEnabled;
    }

    function setAutoHideBar(val) {
        const next = !!val;
        if (Settings.autoHideBar === next) {
            return;
        }
        Settings.autoHideBar = next;
        Settings.save();
    }

    function toggleAutoHideBar() {
        setAutoHideBar(!Settings.autoHideBar);
        return Settings.autoHideBar;
    }

    function setAirplaneEnabled(val) {
        const next = !!val;
        if (airplaneEnabled === next) {
            return;
        }
        airplaneEnabled = next;
        persistState();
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

    function isHosted(id) {
        return hostedIds.indexOf(id) !== -1;
    }

    function isHostedExpanded(id) {
        return hostedExpandedIds.indexOf(id) !== -1;
    }

    function isLive(id) {
        return isDocked(id) || isDetached(id) || isHosted(id);
    }

    function setHostedBoardItems(items) {
        const nextIds = [];
        const nextExp = [];
        const list = Array.isArray(items) ? items : [];
        for (let i = 0; i < list.length; ++i) {
            const it = list[i];
            if (!it || !it.islandId) {
                continue;
            }
            const id = String(it.islandId);
            if (nextIds.indexOf(id) === -1) {
                nextIds.push(id);
            }
            if (it.stage === "expanded" && nextExp.indexOf(id) === -1) {
                nextExp.push(id);
            }
        }
        nextIds.sort();
        nextExp.sort();
        if (nextIds.join(",") !== hostedIds.join(",")) {
            hostedIds = nextIds;
        }
        if (nextExp.join(",") !== hostedExpandedIds.join(",")) {
            hostedExpandedIds = nextExp;
        }
    }

    function isHome(id) {
        return homeIds.indexOf(id) !== -1;
    }

    function isTransientOnly(id) {
        return id === "voicerec" || id === "downloads";
    }

    function dockTransientIsland(id) {
        if (!IslandRegistry.exists(id) || !IslandRegistry.isStandard(id)) {
            return false;
        }
        if (isDetached(id)) {
            return redockIsland(id);
        }
        if (!isDocked(id)) {
            const next = dockedIds.slice();
            next.push(id);
            dockedIds = next;
            if (!isTransientOnly(id)) {
                persistState();
            }
        }
        return true;
    }

    function toggleHome(id) {
        if (!IslandRegistry.exists(id)) {
            console.warn("[Reticle] Cannot toggle Home for unknown island:", id);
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

    function openSettingsApp(categoryId) {
        if (screenLocked) {
            return false;
        }
        settingsOpenRequested(typeof categoryId === "string" ? categoryId : "");
        return true;
    }

    function triggerActionIsland(id) {
        if (id === "power") {
            return openPowerOverlay();
        }
        if (id === "brightness") {
            return openBrightnessOverlay();
        }
        if (id === "colorpicker") {
            return launchColorPicker();
        }
        if (id === "reticle-settings") {
            return openSettingsApp();
        }
        if (id === "qr-scanner") {
            captureActionRequested("qr");
            return true;
        }
        if (id === "text-extractor") {
            captureActionRequested("ocr");
            return true;
        }
        if (id === "clipboard") {
            return openClipboardOverlay();
        }
        if (id === "screenshot") {
            return openScreenshotHud();
        }
        console.warn("[Reticle] Unhandled action island:", id);
        return false;
    }

    function launchColorPicker() {
        if (screenLocked) {
            return false;
        }
        closeAllOverlays();
        colorPickerDelayTimer.restart();
        return true;
    }

    function maybeNotifyColorPicker() {
        if (!_pickerExited || !_pickerStdoutDone) {
            return;
        }
        const raw = String(colorPickerStdout.text || "").trim();
        const match = /#[0-9A-Fa-f]{6}\b/.exec(raw);
        if (_pickerExitCode === 0 && match && match.length > 0) {
            const hex = match[0].toUpperCase();
            colorNotifyProc.running = false;
            colorNotifyProc.command = ["notify-send", "-a", "Reticle Shell", "Color Copied", hex];
            colorNotifyProc.running = true;
        }
    }

    function showPenAutoMinimal() {
        if (screenLocked || polkitOpen || powerOverlayOpen) {
            return false;
        }
        if (isDocked("pen") || isDetached("pen")) {
            return false;
        }
        penAutoDocked = true;
        const next = dockedIds.slice();
        next.push("pen");
        dockedIds = next;
        return true;
    }

    function hidePenAutoMinimal() {
        if (!penAutoDocked) {
            return false;
        }
        if (expandedId === "pen" || stagedExtendedId === "pen") {
            return false;
        }
        penAutoDocked = false;
        if (hoveredId === "pen") {
            hoveredId = "";
            hoveredScreen = "";
        }
        const idx = dockedIds.indexOf("pen");
        if (idx !== -1) {
            const next = dockedIds.slice();
            next.splice(idx, 1);
            dockedIds = next;
        }
        return true;
    }

    function activateIsland(id) {
        if (!IslandRegistry.exists(id)) {
            console.warn("[Reticle] Unknown island id:", id);
            return false;
        }

        if (IslandRegistry.isAction(id)) {
            return triggerActionIsland(id);
        }

        if (IslandRegistry.isControlCenterOnly(id) || IslandRegistry.isToggle(id)) {
            return false;
        }

        if (isDetached(id)) {
            return redockIsland(id);
        }

        if (id === "pen" && penAutoDocked) {
            penAutoDocked = false;
            if (!isTransientOnly(id)) {
                persistState();
            }
            return true;
        }

        if (!isDocked(id)) {
            const next = dockedIds.slice();
            next.push(id);
            dockedIds = next;
            if (!isTransientOnly(id)) {
                persistState();
            }
        }
        return true;
    }

    function closeIsland(id) {
        let changed = false;

        if (id === "pen" && penAutoDocked) {
            penAutoDocked = false;
        }

        if (hoveredId === id) {
            hoveredId = "";
            hoveredScreen = "";
        }
        if (expandedId === id) {
            expandedId = "";
            islandNeedsKeyboard = false;
        }
        if (stagedExtendedId === id) {
            stagedExtendedId = "";
        }
        if (reorderingId === id) {
            reorderingId = "";
        }
        if (hotIslandId === id) {
            clearHotIsland();
        }
        if (id === "pen" && penAutoDocked) {
            penAutoDocked = false;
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

    function unpinAllIslands() {
        clearHotIsland();
        collapseAll();
        dockedIds = [];
        detachedIds = [];
        detachedMap = ({});
        persistState();
    }

    function expandIsland(id) {
        if (!IslandRegistry.exists(id) || !IslandRegistry.supportsStage(id, "expanded")) {
            return false;
        }
        if (isDetached(id)) {
            return setDetachedMode(id, "expanded");
        }
        if (!isDocked(id) && IslandRegistry.isStandard(id)) {
            activateIsland(id);
        }
        if (expandedId === id) {
            return true;
        }
        setExpanded(id);
        return expandedId === id;
    }

    function floatAllPinnedIslands() {
        const snapshot = dockedIds.slice();
        let floated = 0;
        for (let i = 0; i < snapshot.length; ++i) {
            const id = snapshot[i];
            if (detachIsland(id, "expanded")) {
                floated += 1;
            }
        }
        return floated;
    }

    function closeAllFloatingIslands() {
        const count = detachedIds.length;
        if (count > 0) {
            detachedIds = [];
            detachedMap = ({});
        }
        return count;
    }

    function setControlCenterTab(name) {
        const needle = String(name || "").trim().toLowerCase();
        if (needle.length === 0) {
            return false;
        }
        const cats = IslandRegistry.categories;
        let resolved = "";
        for (let i = 0; i < cats.length; ++i) {
            if (cats[i].toLowerCase() === needle) {
                resolved = cats[i];
                break;
            }
        }
        if (resolved.length === 0) {
            return false;
        }
        controlCenterTab = resolved;
        controlCenterTabRequested(resolved);
        return true;
    }

    function detachIsland(id, mode) {
        if (!IslandRegistry.exists(id) || !IslandRegistry.isStandard(id)) {
            console.warn("[Reticle] Cannot detach non-standard or unknown island:", id);
            return false;
        }
        if (!IslandRegistry.supportsStage(id, "extended") && !IslandRegistry.supportsStage(id, "expanded")) {
            return false;
        }

        const resolvedMode = normalizeDetachMode(id, mode);

        if (hoveredId === id) {
            hoveredId = "";
            hoveredScreen = "";
        }
        if (expandedId === id) {
            expandedId = "";
            islandNeedsKeyboard = false;
        }
        if (stagedExtendedId === id) {
            stagedExtendedId = "";
        }
        if (reorderingId === id) {
            reorderingId = "";
        }
        if (hotIslandId === id) {
            clearHotIsland();
        }
        if (id === "pen" && penAutoDocked) {
            penAutoDocked = false;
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
        if (!IslandRegistry.exists(id) || !IslandRegistry.isStandard(id)) {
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

    function reorderIsland(id, targetIndex, deferPersist) {
        const fromIdx = dockedIds.indexOf(id);
        if (fromIdx === -1) {
            return false;
        }
        const clamped = Math.max(0, Math.min(dockedIds.length - 1, Math.round(targetIndex)));
        if (fromIdx === clamped) {
            return false;
        }

        const nextDocked = dockedIds.slice();
        nextDocked.splice(fromIdx, 1);
        nextDocked.splice(clamped, 0, id);
        dockedIds = nextDocked;

        // Keep matching relative order in homeIds for pinned islands while preserving non-docked slots
        if (homeIds.length > 1) {
            const dockedPositions = [];
            const dockedInHome = [];
            for (let i = 0; i < homeIds.length; ++i) {
                if (nextDocked.indexOf(homeIds[i]) !== -1) {
                    dockedPositions.push(i);
                    dockedInHome.push(homeIds[i]);
                }
            }
            if (dockedInHome.length > 1) {
                dockedInHome.sort((a, b) => nextDocked.indexOf(a) - nextDocked.indexOf(b));
                const nextHome = homeIds.slice();
                let homeChanged = false;
                for (let k = 0; k < dockedPositions.length; ++k) {
                    const pos = dockedPositions[k];
                    if (nextHome[pos] !== dockedInHome[k]) {
                        nextHome[pos] = dockedInHome[k];
                        homeChanged = true;
                    }
                }
                if (homeChanged) {
                    homeIds = nextHome;
                }
            }
        }

        if (!deferPersist) {
            persistState();
        }
        return true;
    }

    function beginReorder(id) {
        if (!isDocked(id)) {
            return false;
        }
        if (hotIslandId !== "") {
            clearHotIsland();
        }
        if (expandedId !== "") {
            expandedId = "";
            islandNeedsKeyboard = false;
        }
        if (hoveredId !== "") {
            hoveredId = "";
            hoveredScreen = "";
        }
        reorderingId = id;
        return true;
    }

    function endReorder(id) {
        if (reorderingId === "" || (id && reorderingId !== id)) {
            return false;
        }
        reorderingId = "";
        persistState();
        return true;
    }

    function setHotPauseSource(sourceKey, paused) {
        const key = String(sourceKey || "");
        if (key.length === 0) {
            return;
        }
        const hasKey = _hotPauseSources[key] === true;
        if (!!paused === hasKey) {
            return;
        }
        const next = Object.assign({}, _hotPauseSources);
        if (paused) {
            next[key] = true;
        } else {
            delete next[key];
        }
        _hotPauseSources = next;
        hotIslandPaused = Object.keys(next).length > 0;
    }

    function triggerHotIsland(id, durationMs) {
        if (id !== "audio" && id !== "battery" && id !== "brightness" && id !== "notifications" && id !== "btdevices" && id !== "water" && id !== "pomodoro" && id !== "idle-inhibitor" && id !== "pen") {
            return false;
        }
        if (screenLocked || polkitOpen || powerOverlayOpen || controlCenterOpen || clipboardOverlayOpen || screenshotHudOpen || emojiOverlayOpen || reorderingId !== "") {
            return false;
        }
        if (id === "brightness" && brightnessOverlayOpen) {
            return false;
        }
        if (expandedId === id) {
            return false;
        }

        if (hoveredId !== "" && hoveredId !== id) {
            hoveredId = "";
            hoveredScreen = "";
        }

        const defaultMs = (id === "water" || id === "pomodoro" || id === "pen")
            ? 4500
            : ((id === "btdevices" || id === "battery")
                ? 4000
                : ((id === "notifications")
                    ? 4000
                    : ((id === "idle-inhibitor") ? 2800 : 2200)));
        const resolvedMs = (typeof durationMs === "number" && durationMs > 0)
            ? Math.round(durationMs)
            : defaultMs;

        if (hotIslandId !== id) {
            hotHideTimer.stop();
            _hotPauseSources = ({});
            if (hotIslandPaused) {
                hotIslandPaused = false;
            }
            hotIslandId = id;
        }

        if (!hotIslandPaused) {
            hotHideTimer.interval = resolvedMs;
            hotHideTimer.restart();
        }
        return true;
    }

    function clearHotIsland() {
        hotHideTimer.stop();
        _hotPauseSources = ({});
        if (hotIslandPaused) {
            hotIslandPaused = false;
        }
        if (hotIslandId !== "") {
            hotIslandId = "";
        }
    }

    function setHovered(id, screenName) {
        if (id === "") {
            hoveredId = "";
            hoveredScreen = "";
            return;
        }
        if (reorderingId !== "" || expandedId !== "" || stagedExtendedId !== "") {
            return;
        }
        if (isDocked(id) && IslandRegistry.supportsStage(id, "extended")) {
            if (hotIslandId !== "" && hotIslandId !== id) {
                clearHotIsland();
            }
            hoveredScreen = (typeof screenName === "string") ? screenName : "";
            hoveredId = id;
        }
    }

    function setStagedExtended(id) {
        if (id === "") {
            stagedExtendedId = "";
            return;
        }
        if (!IslandRegistry.exists(id) || !IslandRegistry.supportsStage(id, "extended")) {
            return;
        }
        if (controlCenterOpen) controlCenterOpen = false;
        if (launcherOpen) {
            launcherOpen = false;
            launcherInitialQuery = "";
        }
        if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
        if (powerOverlayOpen) powerOverlayOpen = false;
        if (brightnessOverlayOpen) brightnessOverlayOpen = false;
        if (clipboardOverlayOpen) clipboardOverlayOpen = false;
        if (screenshotHudOpen) screenshotHudOpen = false;
        if (emojiOverlayOpen) emojiOverlayOpen = false;
        if (hotIslandId !== "") clearHotIsland();
        expandedId = "";
        islandNeedsKeyboard = false;
        hoveredId = "";
        hoveredScreen = "";
        if (!isDocked(id)) {
            dockTransientIsland(id);
        }
        stagedExtendedId = id;
    }

    function clearStagedExtended() {
        if (stagedExtendedId !== "") {
            stagedExtendedId = "";
        }
    }

    function setExpanded(id) {
        if (id === "") {
            expandedId = "";
            islandNeedsKeyboard = false;
            return;
        }
        const allowTransient = (hotIslandId === id || expandedId === id);
        if ((!isDocked(id) && !allowTransient) || !IslandRegistry.supportsStage(id, "expanded")) {
            return;
        }
        if (hotIslandId !== "") {
            clearHotIsland();
        }
        expandedId = (expandedId === id) ? "" : id;
        if (expandedId === "") {
            islandNeedsKeyboard = false;
        } else {
            hoveredId = "";
            hoveredScreen = "";
            controlCenterOpen = false;
            launcherOpen = false;
            wallpaperCarouselOpen = false;
            powerOverlayOpen = false;
            brightnessOverlayOpen = false;
            clipboardOverlayOpen = false;
            screenshotHudOpen = false;
            emojiOverlayOpen = false;
        }
    }

    function collapseAll() {
        expandedId = "";
        stagedExtendedId = "";
        hoveredId = "";
        hoveredScreen = "";
        reorderingId = "";
        islandNeedsKeyboard = false;
    }

    function closeAllOverlays() {
        if (controlCenterOpen) controlCenterOpen = false;
        if (launcherOpen) launcherOpen = false;
        if (launcherInitialQuery.length > 0) launcherInitialQuery = "";
        if (wallpaperCarouselOpen) wallpaperCarouselOpen = false;
        if (powerOverlayOpen) powerOverlayOpen = false;
        if (brightnessOverlayOpen) brightnessOverlayOpen = false;
        if (clipboardOverlayOpen) clipboardOverlayOpen = false;
        if (screenshotHudOpen) screenshotHudOpen = false;
        if (emojiOverlayOpen) emojiOverlayOpen = false;
        clearHotIsland();
        collapseAll();
    }

    function toggleControlCenter() {
        if (screenLocked) {
            return false;
        }
        if (controlCenterOpen) {
            controlCenterOpen = false;
        } else {
            launcherOpen = false;
            launcherInitialQuery = "";
            wallpaperCarouselOpen = false;
            powerOverlayOpen = false;
            brightnessOverlayOpen = false;
            collapseAll();
            controlCenterOpen = true;
        }
        return controlCenterOpen;
    }

    function openLauncher(initialQuery) {
        if (screenLocked) {
            return false;
        }
        const q = (typeof initialQuery === "string") ? initialQuery : "";
        controlCenterOpen = false;
        wallpaperCarouselOpen = false;
        powerOverlayOpen = false;
        brightnessOverlayOpen = false;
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
        if (screenLocked) {
            return false;
        }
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
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        powerOverlayOpen = false;
        brightnessOverlayOpen = false;
        collapseAll();
        refreshWallpapers();
        wallpaperCarouselOpen = true;
        return true;
    }

    function closeWallpaperCarousel() {
        wallpaperCarouselOpen = false;
    }

    function toggleWallpaperCarousel() {
        if (screenLocked) {
            return false;
        }
        if (wallpaperCarouselOpen) {
            closeWallpaperCarousel();
            return false;
        }
        return openWallpaperCarousel();
    }

    function openPowerOverlay() {
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        wallpaperCarouselOpen = false;
        brightnessOverlayOpen = false;
        collapseAll();
        powerOverlayOpen = true;
        return true;
    }

    function closePowerOverlay() {
        powerOverlayOpen = false;
    }

    function togglePowerOverlay() {
        if (screenLocked) {
            return false;
        }
        if (powerOverlayOpen) {
            closePowerOverlay();
            return false;
        }
        return openPowerOverlay();
    }

    function openBrightnessOverlay() {
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        wallpaperCarouselOpen = false;
        powerOverlayOpen = false;
        collapseAll();
        brightnessOverlayOpen = true;
        return true;
    }

    function closeBrightnessOverlay() {
        brightnessOverlayOpen = false;
    }

    function toggleBrightnessOverlay() {
        if (screenLocked) {
            return false;
        }
        if (brightnessOverlayOpen) {
            closeBrightnessOverlay();
            return false;
        }
        return openBrightnessOverlay();
    }

    function openClipboardOverlay() {
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        wallpaperCarouselOpen = false;
        powerOverlayOpen = false;
        brightnessOverlayOpen = false;
        screenshotHudOpen = false;
        collapseAll();
        clipboardOverlayOpen = true;
        return true;
    }

    function closeClipboardOverlay() {
        clipboardOverlayOpen = false;
    }

    function toggleClipboardOverlay() {
        if (screenLocked) {
            return false;
        }
        if (clipboardOverlayOpen) {
            closeClipboardOverlay();
            return false;
        }
        return openClipboardOverlay();
    }

    function openScreenshotHud() {
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        wallpaperCarouselOpen = false;
        powerOverlayOpen = false;
        brightnessOverlayOpen = false;
        clipboardOverlayOpen = false;
        collapseAll();
        screenshotHudOpen = true;
        return true;
    }

    function closeScreenshotHud() {
        screenshotHudOpen = false;
    }

    function toggleScreenshotHud() {
        if (screenLocked) {
            return false;
        }
        if (screenshotHudOpen) {
            closeScreenshotHud();
            return false;
        }
        return openScreenshotHud();
    }

    function openEmojiOverlay() {
        if (screenLocked) {
            return false;
        }
        controlCenterOpen = false;
        launcherOpen = false;
        launcherInitialQuery = "";
        wallpaperCarouselOpen = false;
        powerOverlayOpen = false;
        brightnessOverlayOpen = false;
        clipboardOverlayOpen = false;
        screenshotHudOpen = false;
        collapseAll();
        emojiOverlayOpen = true;
        return true;
    }

    function closeEmojiOverlay() {
        emojiOverlayOpen = false;
    }

    function toggleEmojiOverlay() {
        if (screenLocked) {
            return false;
        }
        if (emojiOverlayOpen) {
            closeEmojiOverlay();
            return false;
        }
        return openEmojiOverlay();
    }

    function persistState() {
        if (!hydrated) {
            return;
        }
        const persistedDocked = [];
        for (let i = 0; i < dockedIds.length; ++i) {
            const id = dockedIds[i];
            if (isTransientOnly(id)) {
                continue;
            }
            if (id === "pen" && penAutoDocked) {
                continue;
            }
            persistedDocked.push(id);
        }
        stateAdapter.dockedIds = persistedDocked;
        stateAdapter.homeIds = homeIds.slice();
        stateAdapter.currentWallpaper = currentWallpaper;
        stateAdapter.dndEnabled = dndEnabled;
        stateAdapter.autoRotateEnabled = autoRotateEnabled;
        stateAdapter.trayEnabled = trayEnabled;
        stateAdapter.airplaneEnabled = airplaneEnabled;
        stateFile.writeAdapter();
    }

    Timer {
        id: hotHideTimer
        interval: 2200
        repeat: false
        onTriggered: {
            if (!state.hotIslandPaused) {
                state.clearHotIsland();
            }
        }
    }

    Timer {
        id: colorPickerDelayTimer
        interval: 150
        repeat: false
        onTriggered: {
            state._pickerExited = false;
            state._pickerStdoutDone = false;
            state._pickerExitCode = 0;
            colorPickerProc.running = false;
            colorPickerProc.command = ["hyprpicker", "-a", "-f", "hex"];
            colorPickerProc.running = true;
        }
    }

    Process {
        id: colorPickerProc

        stdout: StdioCollector {
            id: colorPickerStdout
            onStreamFinished: {
                state._pickerStdoutDone = true;
                state.maybeNotifyColorPicker();
            }
        }

        onExited: (exitCode, exitStatus) => {
            state._pickerExitCode = exitCode;
            state._pickerExited = true;
            state.maybeNotifyColorPicker();
        }
    }

    Process {
        id: colorNotifyProc
    }

    Component.onDestruction: {
        colorPickerDelayTimer.stop();
        hotHideTimer.stop();
        colorPickerProc.running = false;
        colorNotifyProc.running = false;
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
                if (IslandRegistry.isStandard(id) && !state.isTransientOnly(id) && validDocked.indexOf(id) === -1) {
                    validDocked.push(id);
                }
            }
            state.dockedIds = validDocked;
            state.currentWallpaper = stateAdapter.currentWallpaper || "";
            state.dndEnabled = stateAdapter.dndEnabled === true;
            state.autoRotateEnabled = stateAdapter.autoRotateEnabled === true;
            state.trayEnabled = stateAdapter.trayEnabled !== false;
            state.airplaneEnabled = stateAdapter.airplaneEnabled === true;

            const validHome = [];
            const savedHome = stateAdapter.homeIds || [];
            for (let j = 0; j < savedHome.length; ++j) {
                const hid = savedHome[j];
                if (IslandRegistry.exists(hid) && validHome.indexOf(hid) === -1) {
                    validHome.push(hid);
                }
            }
            state.homeIds = validHome;

            state.hydrated = true;

            if (validDocked.length !== savedDocked.length || validHome.length !== savedHome.length) {
                state.persistState();
            }
        }

        onLoadFailed: error => {
            state.dockedIds = [];
            state.homeIds = [];
            state.dndEnabled = false;
            state.autoRotateEnabled = false;
            state.trayEnabled = true;
            state.airplaneEnabled = false;
            state.hydrated = true;

            if (error === FileViewError.FileNotFound) {
                state.persistState();
            } else {
                console.warn("[Reticle] state.json load error:", FileViewError.toString(error));
            }
        }

        JsonAdapter {
            id: stateAdapter
            property list<string> dockedIds: []
            property list<string> homeIds: []
            property string currentWallpaper: ""
            property bool dndEnabled: false
            property bool autoRotateEnabled: false
            property bool trayEnabled: true
            property bool airplaneEnabled: false
        }
    }
}
