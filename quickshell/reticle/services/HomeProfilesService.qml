pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: store

    readonly property string configDir: Settings.configDir
    readonly property string storeFilePath: configDir + "/home_profiles.json"
    readonly property real minItemScale: 0.65
    readonly property real maxItemScale: 1.60

    // Reactive persistent state
    property string activeProfileId: "default"
    property var profiles: [
        {
            id: "default",
            name: "Default",
            items: []
        }
    ]
    property bool hydrated: false
    property bool dirEnsured: false
    property bool _settingsBoardVisible: false
    property bool _controlCenterBoardVisible: false
    readonly property bool anyBoardVisible: _settingsBoardVisible || _controlCenterBoardVisible
    property bool _saveInFlight: false
    property bool _saveQueued: false
    property int _saveRetryCount: 0
    property int _uidCounter: 1

    readonly property var activeProfile: {
        for (let i = 0; i < profiles.length; ++i) {
            if (profiles[i].id === activeProfileId) {
                return profiles[i];
            }
        }
        return profiles.length > 0 ? profiles[0] : { id: "default", name: "Default", items: [] };
    }

    readonly property string activeProfileName: activeProfile ? String(activeProfile.name || "Default") : "Default"
    readonly property var activeItems: (activeProfile && Array.isArray(activeProfile.items)) ? activeProfile.items : []

    // =========================================================================
    // ISLAND CAPABILITY HELPERS (HONORS IslandRegistry.qml)
    // =========================================================================
    function isHostable(islandId) {
        const id = String(islandId || "").trim();
        if (id.length === 0 || id === "reticle-settings") {
            return false;
        }
        return IslandRegistry.exists(id);
    }

    function supportedStagesFor(islandId) {
        if (!isHostable(islandId)) {
            return [];
        }
        const meta = IslandRegistry.get(islandId);
        if (!meta) {
            return [];
        }
        if (meta.controlCenterOnly === true || meta.islandType === "action" || meta.islandType === "toggle") {
            return ["minimal"];
        }
        const stages = ["minimal"];
        if (IslandRegistry.supportsStage(islandId, "extended")) {
            stages.push("extended");
        }
        if (IslandRegistry.supportsStage(islandId, "expanded")) {
            stages.push("expanded");
        }
        return stages;
    }

    function normalizeStage(islandId, requestedStage) {
        const stages = supportedStagesFor(islandId);
        if (stages.length === 0) {
            return "minimal";
        }
        const req = String(requestedStage || "").trim().toLowerCase();
        if (stages.indexOf(req) !== -1) {
            return req;
        }
        // Default to "extended" for standard islands when supported, otherwise "minimal"
        if (stages.indexOf("extended") !== -1) {
            return "extended";
        }
        return stages[0];
    }

    function defaultStageFor(islandId) {
        const stages = supportedStagesFor(islandId);
        if (stages.indexOf("extended") !== -1) {
            return "extended";
        }
        return "minimal";
    }

    function normalizeScale(scaleVal, stage) {
        const st = String(stage || "").trim().toLowerCase();
        if (st !== "extended" && st !== "expanded") {
            return 1.0;
        }
        if (scaleVal === undefined || scaleVal === null || scaleVal === "") {
            return 1.0;
        }
        const n = Number(scaleVal);
        if (!isFinite(n) || isNaN(n)) {
            return 1.0;
        }
        const clamped = Math.max(minItemScale, Math.min(maxItemScale, n));
        return Math.round(clamped * 100) / 100;
    }

    function estimatedCardSize(islandId, stage, scale) {
        const st = normalizeStage(islandId, stage);
        const meta = IslandRegistry.get(islandId);
        if (!meta || meta.controlCenterOnly === true || meta.islandType === "action" || meta.islandType === "toggle") {
            return { w: 58, h: 58 };
        }
        if (st === "minimal") {
            const mw = Math.max(Theme.islandMinimalSize, IslandRegistry.minimalWidthFor(islandId));
            return { w: mw + 24, h: Theme.islandMinimalSize + 18 };
        }
        const sc = normalizeScale(scale, st);
        if (st === "extended") {
            return {
                w: Math.round((Theme.islandExtendedWidth + 28) * sc),
                h: Math.round((Theme.islandExtendedHeight + 24) * sc)
            };
        }
        return {
            w: Math.round((Theme.islandExpandedWidth + 32) * sc),
            h: Math.round((Theme.islandExpandedHeight + 28) * sc)
        };
    }

    // =========================================================================
    // BOARD LIFECYCLE SYNC (ZERO IDLE CPU WHEN CLOSED / OTHER TAB)
    // =========================================================================
    function setSettingsBoardVisible(visible) {
        const next = !!visible;
        if (_settingsBoardVisible === next) {
            return;
        }
        _settingsBoardVisible = next;
        _syncHostedToShellState();
    }

    function setBoardVisible(visible) {
        setSettingsBoardVisible(visible);
    }

    function setControlCenterBoardVisible(visible) {
        const next = !!visible;
        if (_controlCenterBoardVisible === next) {
            return;
        }
        _controlCenterBoardVisible = next;
        _syncHostedToShellState();
    }

    function _syncHostedToShellState() {
        if (!anyBoardVisible) {
            ShellState.setHostedBoardItems([]);
            return;
        }
        ShellState.setHostedBoardItems(activeItems);
    }

    // =========================================================================
    // PROFILE CRUD
    // =========================================================================
    function _slugifyProfileId(name) {
        let base = String(name || "profile")
            .trim()
            .toLowerCase()
            .replace(/[^a-z0-9]+/g, "-")
            .replace(/^-+|-+$/g, "");
        if (base.length === 0) {
            base = "profile";
        }
        let candidate = base;
        let suffix = 2;
        while (_profileIndexById(candidate) !== -1) {
            candidate = base + "-" + suffix;
            suffix++;
        }
        return candidate;
    }

    function _profileIndexById(profileId) {
        for (let i = 0; i < profiles.length; ++i) {
            if (profiles[i].id === profileId) {
                return i;
            }
        }
        return -1;
    }

    function _nextUid() {
        const used = {};
        for (let p = 0; p < profiles.length; ++p) {
            const list = profiles[p].items || [];
            for (let i = 0; i < list.length; ++i) {
                used[list[i].uid] = true;
            }
        }
        while (used["item-" + _uidCounter]) {
            _uidCounter++;
        }
        const uid = "item-" + _uidCounter;
        _uidCounter++;
        return uid;
    }

    function _cloneItems(itemsList, rekeyUids) {
        const out = [];
        const src = Array.isArray(itemsList) ? itemsList : [];
        for (let i = 0; i < src.length; ++i) {
            const it = src[i];
            if (!it || !isHostable(it.islandId)) {
                continue;
            }
            const normStage = normalizeStage(it.islandId, it.stage);
            out.push({
                uid: rekeyUids ? _nextUid() : String(it.uid || _nextUid()),
                islandId: String(it.islandId),
                stage: normStage,
                x: Math.max(12, Math.round(Number(it.x) || 24)),
                y: Math.max(12, Math.round(Number(it.y) || 24)),
                scale: normalizeScale(it.scale, normStage)
            });
        }
        return out;
    }

    function _cloneProfiles() {
        const out = [];
        for (let i = 0; i < profiles.length; ++i) {
            const p = profiles[i];
            out.push({
                id: String(p.id),
                name: String(p.name),
                items: _cloneItems(p.items, false)
            });
        }
        return out;
    }

    function switchProfile(profileId) {
        const id = String(profileId || "").trim();
        if (_profileIndexById(id) === -1) {
            return false;
        }
        if (activeProfileId === id) {
            return true;
        }
        activeProfileId = id;
        SettingsService.setActiveHomeProfileId(id);
        _syncHostedToShellState();
        persist();
        return true;
    }

    function cycleProfile() {
        if (!Array.isArray(profiles) || profiles.length <= 1) {
            return false;
        }
        const curIdx = _profileIndexById(activeProfileId);
        const nextIdx = (curIdx >= 0 ? (curIdx + 1) : 0) % profiles.length;
        return switchProfile(profiles[nextIdx].id);
    }

    function createProfile(name, duplicateFromId) {
        const cleanName = String(name || "").trim();
        const resolvedName = cleanName.length > 0 ? cleanName : ("Profile " + (profiles.length + 1));
        const newId = _slugifyProfileId(resolvedName);

        let initialItems = [];
        if (duplicateFromId && String(duplicateFromId).length > 0) {
            const srcIdx = _profileIndexById(String(duplicateFromId));
            if (srcIdx !== -1) {
                initialItems = _cloneItems(profiles[srcIdx].items, true);
            }
        }

        const nextProfiles = _cloneProfiles();
        nextProfiles.push({
            id: newId,
            name: resolvedName,
            items: initialItems
        });
        profiles = nextProfiles;
        activeProfileId = newId;
        SettingsService.setActiveHomeProfileId(newId);
        _syncHostedToShellState();
        persist();
        return newId;
    }

    function duplicateProfile(profileId) {
        const idx = _profileIndexById(String(profileId || activeProfileId));
        if (idx === -1) {
            return "";
        }
        const src = profiles[idx];
        return createProfile(src.name + " Copy", src.id);
    }

    function renameProfile(profileId, newName) {
        const idx = _profileIndexById(String(profileId || ""));
        const cleanName = String(newName || "").trim();
        if (idx === -1 || cleanName.length === 0) {
            return false;
        }
        if (profiles[idx].name === cleanName) {
            return true;
        }
        const nextProfiles = _cloneProfiles();
        nextProfiles[idx].name = cleanName;
        profiles = nextProfiles;
        persist();
        return true;
    }

    function deleteProfile(profileId) {
        if (profiles.length <= 1) {
            return false;
        }
        const idx = _profileIndexById(String(profileId || ""));
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const removedId = nextProfiles[idx].id;
        nextProfiles.splice(idx, 1);
        profiles = nextProfiles;

        if (activeProfileId === removedId) {
            activeProfileId = nextProfiles[0].id;
            SettingsService.setActiveHomeProfileId(activeProfileId);
        }
        _syncHostedToShellState();
        persist();
        return true;
    }

    // =========================================================================
    // BOARD ITEM CRUD (ACTIVE PROFILE)
    // =========================================================================
    function _findSmartPosition(items, stage, islandId, canvasWidth) {
        const usableW = Math.max(420, Math.round(Number(canvasWidth) || 680));
        const est = estimatedCardSize(islandId, stage);
        const stepX = 24;
        const stepY = 24;
        const gap = 16;

        // Scan neat rows looking for first non-overlapping spot
        for (let rowY = 24; rowY < 1600; rowY += 40) {
            for (let colX = 24; colX + est.w <= usableW - 16 || colX === 24; colX += 40) {
                let overlaps = false;
                for (let i = 0; i < items.length; ++i) {
                    const existing = items[i];
                    const exEst = estimatedCardSize(existing.islandId, existing.stage, existing.scale);
                    const noOverlap = (colX + est.w + gap <= existing.x)
                        || (existing.x + exEst.w + gap <= colX)
                        || (rowY + est.h + gap <= existing.y)
                        || (existing.y + exEst.h + gap <= rowY);
                    if (!noOverlap) {
                        overlaps = true;
                        break;
                    }
                }
                if (!overlaps) {
                    return { x: colX, y: rowY };
                }
            }
        }
        return {
            x: 24 + ((items.length * stepX) % Math.max(120, usableW - est.w - 32)),
            y: 24 + items.length * stepY
        };
    }

    function addItem(islandId, stage, x, y, canvasWidth) {
        if (!isHostable(islandId)) {
            return "";
        }
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return "";
        }
        const resolvedStage = (stage && String(stage).length > 0)
            ? normalizeStage(islandId, stage)
            : defaultStageFor(islandId);

        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;

        let posX = x;
        let posY = y;
        if (typeof posX !== "number" || isNaN(posX) || typeof posY !== "number" || isNaN(posY)) {
            const smart = _findSmartPosition(items, resolvedStage, islandId, canvasWidth);
            posX = smart.x;
            posY = smart.y;
        } else {
            posX = Math.max(12, Math.round(posX / 8) * 8);
            posY = Math.max(12, Math.round(posY / 8) * 8);
        }

        const uid = _nextUid();
        items.push({
            uid: uid,
            islandId: String(islandId),
            stage: resolvedStage,
            x: posX,
            y: posY,
            scale: 1.0
        });

        profiles = nextProfiles;
        _syncHostedToShellState();
        persist();
        return uid;
    }

    function moveItem(uid, x, y, deferSave) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        let found = false;
        for (let i = 0; i < items.length; ++i) {
            if (items[i].uid === uid) {
                items[i].x = Math.max(12, Math.round(Number(x) || 12));
                items[i].y = Math.max(12, Math.round(Number(y) || 12));
                found = true;
                break;
            }
        }
        if (!found) {
            return false;
        }
        profiles = nextProfiles;
        if (!deferSave) {
            persist();
        }
        return true;
    }

    function setItemStage(uid, stage) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        let changed = false;
        for (let i = 0; i < items.length; ++i) {
            if (items[i].uid === uid) {
                const norm = normalizeStage(items[i].islandId, stage);
                if (items[i].stage !== norm) {
                    items[i].stage = norm;
                    if (norm === "minimal") {
                        items[i].scale = 1.0;
                    } else {
                        items[i].scale = normalizeScale(items[i].scale, norm);
                    }
                    changed = true;
                }
                break;
            }
        }
        if (!changed) {
            return false;
        }
        profiles = nextProfiles;
        _syncHostedToShellState();
        persist();
        return true;
    }

    function setItemScale(uid, scale) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        let changed = false;
        for (let i = 0; i < items.length; ++i) {
            if (items[i].uid === uid) {
                const normScale = normalizeScale(scale, items[i].stage);
                const curScale = normalizeScale(items[i].scale, items[i].stage);
                if (Math.abs(curScale - normScale) >= 0.001 || items[i].scale !== normScale) {
                    items[i].scale = normScale;
                    changed = true;
                }
                break;
            }
        }
        if (!changed) {
            return false;
        }
        profiles = nextProfiles;
        persist();
        return true;
    }

    function bringToFront(uid) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const currentItems = profiles[idx].items;
        if (!Array.isArray(currentItems) || currentItems.length <= 1) {
            return false;
        }
        if (currentItems[currentItems.length - 1].uid === uid) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        for (let i = 0; i < items.length; ++i) {
            if (items[i].uid === uid) {
                const [picked] = items.splice(i, 1);
                items.push(picked);
                profiles = nextProfiles;
                persist();
                return true;
            }
        }
        return false;
    }

    function removeItem(uid) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        for (let i = 0; i < items.length; ++i) {
            if (items[i].uid === uid) {
                items.splice(i, 1);
                profiles = nextProfiles;
                _syncHostedToShellState();
                persist();
                return true;
            }
        }
        return false;
    }

    function clearActiveBoard() {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        if (!profiles[idx].items || profiles[idx].items.length === 0) {
            return true;
        }
        const nextProfiles = _cloneProfiles();
        nextProfiles[idx].items = [];
        profiles = nextProfiles;
        _syncHostedToShellState();
        persist();
        return true;
    }

    function autoArrangeActiveBoard(canvasWidth, measuredSizesMap) {
        const idx = _profileIndexById(activeProfileId);
        if (idx === -1) {
            return false;
        }
        const nextProfiles = _cloneProfiles();
        const items = nextProfiles[idx].items;
        if (items.length === 0) {
            return true;
        }
        const maxW = Math.max(440, Math.round(Number(canvasWidth) || 680));
        const margin = 20;
        const gap = 18;
        let curX = margin;
        let curY = margin;
        let rowMaxH = 0;

        for (let i = 0; i < items.length; ++i) {
            const it = items[i];
            const measured = (measuredSizesMap && measuredSizesMap[it.uid]) ? measuredSizesMap[it.uid] : null;
            const est = measured || estimatedCardSize(it.islandId, it.stage, it.scale);
            const w = Math.max(48, Math.ceil(est.w));
            const h = Math.max(48, Math.ceil(est.h));

            if (curX > margin && curX + w > maxW - margin) {
                curX = margin;
                curY += rowMaxH + gap;
                rowMaxH = 0;
            }

            it.x = curX;
            it.y = curY;
            curX += w + gap;
            rowMaxH = Math.max(rowMaxH, h);
        }

        profiles = nextProfiles;
        persist();
        return true;
    }

    function autoArrangeActiveProfile(canvasWidth, measuredSizesMap) {
        return autoArrangeActiveBoard(canvasWidth, measuredSizesMap);
    }

    function stageSummaryForProfile(profile) {
        const list = (profile && Array.isArray(profile.items)) ? profile.items : [];
        let m = 0, e = 0, x = 0;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].stage === "expanded") x++;
            else if (list[i].stage === "extended") e++;
            else m++;
        }
        const parts = [];
        if (m > 0) parts.push(m + " minimal");
        if (e > 0) parts.push(e + " extended");
        if (x > 0) parts.push(x + " expanded");
        return parts.length > 0 ? parts.join(" · ") : "Empty canvas";
    }

    // =========================================================================
    // DISK PERSISTENCE (~/.config/reticle/home_profiles.json)
    // =========================================================================
    function _serializePayload() {
        return JSON.stringify({
            activeProfileId: activeProfileId,
            profiles: profiles
        }, null, 2) + "\n";
    }

    function _flushWriteNow() {
        if (!dirEnsured) {
            _saveQueued = true;
            if (!ensureDirProc.running) {
                ensureDirProc.running = true;
            }
            return;
        }
        _saveInFlight = true;
        _saveQueued = false;
        saveWatchdogTimer.restart();
        profilesFile.setText(_serializePayload());
    }

    function persist() {
        if (!dirEnsured) {
            _saveQueued = true;
            if (!ensureDirProc.running) {
                ensureDirProc.running = true;
            }
            return;
        }
        if (_saveInFlight) {
            _saveQueued = true;
            return;
        }
        _flushWriteNow();
    }

    function _hydrateFromJson(rawText) {
        const text = String(rawText || "").trim();
        if (text.length === 0) {
            _ensureDefaultProfile();
            hydrated = true;
            return;
        }
        try {
            const parsed = JSON.parse(text);
            const rawProfiles = (parsed && Array.isArray(parsed.profiles)) ? parsed.profiles : [];
            const validProfiles = [];
            const seenProfileIds = {};
            let maxUidNum = 0;

            for (let i = 0; i < rawProfiles.length; ++i) {
                const rp = rawProfiles[i];
                if (!rp || typeof rp !== "object") {
                    continue;
                }
                const pid = String(rp.id || "").trim();
                const pname = String(rp.name || "").trim();
                if (pid.length === 0 || seenProfileIds[pid]) {
                    continue;
                }
                seenProfileIds[pid] = true;

                const cleanItems = [];
                const rawItems = Array.isArray(rp.items) ? rp.items : [];
                const seenUids = {};
                for (let k = 0; k < rawItems.length; ++k) {
                    const ri = rawItems[k];
                    if (!ri || !isHostable(ri.islandId)) {
                        continue;
                    }
                    let uid = String(ri.uid || "").trim();
                    if (uid.length === 0 || seenUids[uid]) {
                        uid = "item-" + (++maxUidNum);
                    }
                    seenUids[uid] = true;
                    const m = /^item-(\d+)$/.exec(uid);
                    if (m) {
                        maxUidNum = Math.max(maxUidNum, parseInt(m[1], 10));
                    }
                    const normStage = normalizeStage(ri.islandId, ri.stage);
                    cleanItems.push({
                        uid: uid,
                        islandId: String(ri.islandId),
                        stage: normStage,
                        x: Math.max(12, Math.round(Number(ri.x) || 24)),
                        y: Math.max(12, Math.round(Number(ri.y) || 24)),
                        scale: normalizeScale(ri.scale, normStage)
                    });
                }

                validProfiles.push({
                    id: pid,
                    name: pname.length > 0 ? pname : pid,
                    items: cleanItems
                });
            }

            _uidCounter = Math.max(1, maxUidNum + 1);

            if (validProfiles.length === 0) {
                _ensureDefaultProfile();
            } else {
                profiles = validProfiles;
                const wantedId = String(parsed.activeProfileId || Settings.activeHomeProfileId || "default").trim();
                const foundIdx = _profileIndexById(wantedId);
                activeProfileId = foundIdx !== -1 ? wantedId : validProfiles[0].id;
            }

            SettingsService.setActiveHomeProfileId(activeProfileId);
            _syncHostedToShellState();
        } catch (e) {
            console.warn("[Reticle:HomeProfiles] Failed to parse home_profiles.json:", e);
            _ensureDefaultProfile();
        }
        hydrated = true;
    }

    function _ensureDefaultProfile() {
        profiles = [
            {
                id: "default",
                name: "Default",
                items: []
            }
        ];
        activeProfileId = "default";
        SettingsService.setActiveHomeProfileId("default");
        _syncHostedToShellState();
    }

    Connections {
        target: SettingsService
        function onWindowOpenChanged() {
            if (!SettingsService.windowOpen) {
                store.setSettingsBoardVisible(false);
            }
        }
        function onActiveCategoryIdChanged() {
            if (SettingsService.activeCategoryId !== "islands") {
                store.setSettingsBoardVisible(false);
            }
        }
    }

    Connections {
        target: ShellState
        function onControlCenterOpenChanged() {
            if (!ShellState.controlCenterOpen) {
                store.setControlCenterBoardVisible(false);
            }
        }
    }

    Timer {
        id: saveWatchdogTimer
        interval: 800
        repeat: false
        onTriggered: {
            if (store._saveInFlight) {
                store._saveInFlight = false;
                if (store._saveQueued) {
                    store._flushWriteNow();
                }
            }
        }
    }

    Process {
        id: ensureDirProc
        command: ["mkdir", "-p", store.configDir]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                store.dirEnsured = true;
                if (store._saveQueued || !store._saveInFlight) {
                    store._flushWriteNow();
                }
            } else {
                store._saveInFlight = false;
                console.warn("[Reticle:HomeProfiles] Failed to create directory:", store.configDir);
            }
        }
    }

    FileView {
        id: profilesFile
        path: store.storeFilePath
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            if (store.hydrated) {
                return;
            }
            store.dirEnsured = true;
            store._hydrateFromJson(profilesFile.text());
        }

        onLoadFailed: error => {
            if (store.hydrated) {
                return;
            }
            if (error !== FileViewError.FileNotFound) {
                console.warn("[Reticle:HomeProfiles] Load error:", FileViewError.toString(error));
            }
            store._ensureDefaultProfile();
            store.hydrated = true;
            // Seed clean default file on first boot
            store.persist();
        }

        onSaved: {
            saveWatchdogTimer.stop();
            store._saveInFlight = false;
            store._saveRetryCount = 0;
            if (store._saveQueued) {
                store._flushWriteNow();
            }
        }

        onSaveFailed: error => {
            saveWatchdogTimer.stop();
            store._saveInFlight = false;
            console.warn("[Reticle:HomeProfiles] Save failed:", FileViewError.toString(error), "path:", store.storeFilePath);
            if (store._saveRetryCount < 2) {
                store._saveRetryCount += 1;
                store.dirEnsured = false;
                store._saveQueued = true;
                if (!ensureDirProc.running) {
                    ensureDirProc.running = true;
                }
            }
        }
    }

    Component.onDestruction: {
        saveWatchdogTimer.stop();
        ensureDirProc.running = false;
        ShellState.setHostedBoardItems([]);
    }
}
