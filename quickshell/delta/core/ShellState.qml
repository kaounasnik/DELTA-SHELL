pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "."

Singleton {
    id: state

    // Docked island IDs displayed inside the top-center Dynamic Island
    property var dockedIds: []

    // Detached island IDs (drives Variants without recreating FloatingWindows on mode toggle)
    property var detachedIds: []

    // Lookup map: { "<id>": "extended" | "expanded" }
    property var detachedMap: ({})

    // Transient interaction state for docked islands (only one expanded at a time)
    property string hoveredId: ""
    property string expandedId: ""

    // Control Center flag (wired in Prompt #1B)
    property bool controlCenterOpen: false

    // True once initial state.json read completes or initializes
    property bool hydrated: false

    function isDocked(id) {
        return dockedIds.indexOf(id) !== -1;
    }

    function isDetached(id) {
        return detachedIds.indexOf(id) !== -1;
    }

    function isActive(id) {
        return isDocked(id) || isDetached(id);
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
        }
    }

    function collapseAll() {
        expandedId = "";
        hoveredId = "";
    }

    function toggleControlCenter() {
        controlCenterOpen = !controlCenterOpen;
        if (controlCenterOpen) {
            collapseAll();
        }
        return controlCenterOpen;
    }

    function persistState() {
        if (!hydrated) {
            return;
        }
        stateAdapter.dockedIds = dockedIds.slice();
        stateFile.writeAdapter();
    }

    FileView {
        id: stateFile
        path: Quickshell.statePath("state.json")
        atomicWrites: true
        blockLoading: false
        watchChanges: false

        onLoaded: {
            const valid = [];
            const saved = stateAdapter.dockedIds || [];
            for (let i = 0; i < saved.length; ++i) {
                const id = saved[i];
                if (IslandRegistry.exists(id) && valid.indexOf(id) === -1) {
                    valid.push(id);
                }
            }
            state.dockedIds = valid;
            state.hydrated = true;
        }

        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                state.hydrated = true;
                state.persistState();
            } else {
                console.warn("[Delta] state.json load error:", FileViewError.toString(error));
                state.hydrated = true;
            }
        }

        JsonAdapter {
            id: stateAdapter
            property list<string> dockedIds: []
        }
    }
}
