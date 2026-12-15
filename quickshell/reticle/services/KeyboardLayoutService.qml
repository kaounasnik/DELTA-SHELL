pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: svc

    // =========================================================================
    // REACTIVE STATE (LAZY-LOADED WHEN LANGUAGE & REGION OPENS — 0% POLLING)
    // =========================================================================
    property var configuredLayouts: []
    property int activeLayoutIndex: 0
    property string activeKeymapName: HyprlandService.activeKeymap
    property string toggleOption: ""
    property string toggleOptionLabel: ""
    property var otherOptions: []

    property var catalogLayouts: []
    property var catalogVariants: ({})
    property var catalogToggleOptions: []
    property bool catalogLoaded: false

    property bool loading: false
    property bool applying: false
    property string lastError: ""
    property string configMode: "lua"
    property string configFile: ""

    property bool _statusLoaded: false
    property bool _pendingStatusAfterCatalog: false

    readonly property string scriptPath: decodeURIComponent(
        Qt.resolvedUrl("../scripts/keyboard_layouts.py").toString().replace(/^file:\/\//, "")
    )

    readonly property bool isPageActive: SettingsService.windowOpen
        && SettingsService.activeCategoryId === "language-region"

    // =========================================================================
    // PUBLIC API
    // =========================================================================
    function refresh() {
        lastError = "";
        if (!catalogLoaded) {
            _loadCatalog();
        }
        _loadStatus();
    }

    function variantsForLayout(layoutCode) {
        const code = String(layoutCode || "").trim();
        const result = [{ value: "", label: "Default" }];
        const list = (catalogVariants && Array.isArray(catalogVariants[code]))
            ? catalogVariants[code]
            : [];
        for (let i = 0; i < list.length; ++i) {
            const item = list[i];
            if (item && item.code) {
                result.push({
                    value: String(item.code),
                    label: String(item.name || item.code)
                });
            }
        }
        return result;
    }

    function toggleDropdownOptions() {
        const result = [];
        let foundCurrent = false;
        const current = String(toggleOption || "");
        const source = Array.isArray(catalogToggleOptions) ? catalogToggleOptions : [];

        for (let i = 0; i < source.length; ++i) {
            const item = source[i];
            if (!item) continue;
            const val = String(item.code !== undefined ? item.code : (item.value || ""));
            const lbl = String(item.label || val || "None (Custom Bind)");
            if (val === current) {
                foundCurrent = true;
            }
            result.push({ value: val, label: lbl });
        }

        if (result.length === 0) {
            result.push({ value: "", label: "None (Custom Bind)" });
            if (current === "") {
                foundCurrent = true;
            }
        }

        if (!foundCurrent && current.length > 0) {
            result.push({
                value: current,
                label: toggleOptionLabel.length > 0 ? toggleOptionLabel : current
            });
        }
        return result;
    }

    function addLayout(layoutCode, variantCode) {
        if (applying) {
            return false;
        }
        const code = String(layoutCode || "").trim();
        const variant = String(variantCode || "").trim();
        if (code.length === 0) {
            lastError = "Please select a keyboard layout.";
            return false;
        }

        const next = _cloneLayoutSpecs(configuredLayouts);
        for (let i = 0; i < next.length; ++i) {
            if (next[i].layout === code && next[i].variant === variant) {
                lastError = "That layout and variant combination is already configured.";
                return false;
            }
        }

        next.push({ layout: code, variant: variant });
        _applyPayload(next, toggleOption);
        return true;
    }

    function updateLayout(index, layoutCode, variantCode) {
        if (applying) {
            return false;
        }
        const idx = Math.floor(Number(index));
        const code = String(layoutCode || "").trim();
        const variant = String(variantCode || "").trim();
        if (idx < 0 || idx >= configuredLayouts.length || code.length === 0) {
            return false;
        }

        const next = _cloneLayoutSpecs(configuredLayouts);
        for (let i = 0; i < next.length; ++i) {
            if (i !== idx && next[i].layout === code && next[i].variant === variant) {
                lastError = "Another slot already uses that layout and variant.";
                return false;
            }
        }

        next[idx] = { layout: code, variant: variant };
        _applyPayload(next, toggleOption);
        return true;
    }

    function removeLayout(index) {
        if (applying) {
            return false;
        }
        const idx = Math.floor(Number(index));
        if (configuredLayouts.length <= 1 || idx < 0 || idx >= configuredLayouts.length) {
            return false;
        }

        const next = _cloneLayoutSpecs(configuredLayouts);
        next.splice(idx, 1);
        _applyPayload(next, toggleOption);
        return true;
    }

    function moveLayout(fromIndex, toIndex) {
        if (applying) {
            return false;
        }
        const from = Math.floor(Number(fromIndex));
        const to = Math.floor(Number(toIndex));
        if (from === to
            || from < 0 || from >= configuredLayouts.length
            || to < 0 || to >= configuredLayouts.length) {
            return false;
        }

        const next = _cloneLayoutSpecs(configuredLayouts);
        const moved = next.splice(from, 1)[0];
        next.splice(to, 0, moved);
        _applyPayload(next, toggleOption);
        return true;
    }

    function setToggleOption(opt) {
        if (applying) {
            return false;
        }
        const normalized = String(opt || "").trim();
        if (normalized === toggleOption) {
            return true;
        }
        const next = _cloneLayoutSpecs(configuredLayouts);
        if (next.length === 0) {
            next.push({ layout: "us", variant: "" });
        }
        _applyPayload(next, normalized);
        return true;
    }

    function switchActiveLayout(index) {
        const idx = Math.floor(Number(index));
        if (idx < 0 || idx >= configuredLayouts.length || switchProc.running) {
            return;
        }
        lastError = "";
        switchProc.command = ["python3", scriptPath, "switch", String(idx)];
        switchProc.running = true;
    }

    // =========================================================================
    // INTERNAL HELPERS
    // =========================================================================
    function _cloneLayoutSpecs(list) {
        const out = [];
        const src = Array.isArray(list) ? list : [];
        for (let i = 0; i < src.length; ++i) {
            const item = src[i];
            if (item && item.layout) {
                out.push({
                    layout: String(item.layout).trim(),
                    variant: String(item.variant || "").trim()
                });
            }
        }
        return out;
    }

    function _loadCatalog() {
        if (catalogProc.running) {
            return;
        }
        loading = true;
        catalogProc.command = ["python3", scriptPath, "catalog"];
        catalogProc.running = true;
    }

    function _loadStatus() {
        if (statusProc.running) {
            return;
        }
        loading = true;
        statusProc.command = ["python3", scriptPath, "status"];
        statusProc.running = true;
    }

    function _applyPayload(layoutSpecs, nextToggle) {
        if (applyProc.running) {
            return;
        }
        applying = true;
        lastError = "";
        const payload = JSON.stringify({
            layouts: layoutSpecs,
            toggleOption: String(nextToggle || "").trim(),
            otherOptions: Array.isArray(otherOptions) ? otherOptions : []
        });
        applyProc.command = ["python3", scriptPath, "apply", payload];
        applyProc.running = true;
    }

    function _ingestStatus(parsed) {
        if (!parsed || parsed.ok !== true) {
            if (parsed && parsed.error) {
                lastError = String(parsed.error);
            }
            return;
        }

        if (Array.isArray(parsed.layouts)) {
            configuredLayouts = parsed.layouts;
        }
        if (parsed.activeLayoutIndex !== undefined) {
            const idx = Number(parsed.activeLayoutIndex);
            activeLayoutIndex = (!isNaN(idx) && isFinite(idx) && idx >= 0) ? Math.floor(idx) : 0;
        }
        if (typeof parsed.activeKeymap === "string" && parsed.activeKeymap.trim().length > 0) {
            activeKeymapName = parsed.activeKeymap.trim();
        }
        if (parsed.toggleOption !== undefined) {
            toggleOption = String(parsed.toggleOption || "");
        }
        if (parsed.toggleOptionLabel !== undefined) {
            toggleOptionLabel = String(parsed.toggleOptionLabel || "");
        }
        if (Array.isArray(parsed.otherOptions)) {
            otherOptions = parsed.otherOptions;
        }
        if (typeof parsed.configMode === "string") {
            configMode = parsed.configMode;
        }
        if (typeof parsed.configFile === "string") {
            configFile = parsed.configFile;
        }
        _statusLoaded = true;
        lastError = "";
    }

    function _syncLoadingFlag() {
        loading = catalogProc.running || statusProc.running;
    }

    // Event-driven sync when the user cycles layouts via XKB shortcut while Settings is open
    Connections {
        target: HyprlandService

        function onActiveKeymapChanged() {
            svc.activeKeymapName = HyprlandService.activeKeymap;
            if (svc.isPageActive && !svc.applying) {
                liveSyncDebounce.restart();
            }
        }
    }

    Timer {
        id: liveSyncDebounce
        interval: 90
        repeat: false
        onTriggered: {
            if (svc.isPageActive && !svc.applying) {
                svc._loadStatus();
            }
        }
    }

    // =========================================================================
    // PROCESSES (CLEANED UP IN Component.onDestruction)
    // =========================================================================
    Process {
        id: catalogProc

        stdout: StdioCollector {
            id: catalogStdout
            onStreamFinished: {
                const raw = String(catalogStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc.catalogLayouts = Array.isArray(parsed.layouts) ? parsed.layouts : [];
                        svc.catalogVariants = (parsed.variants && typeof parsed.variants === "object") ? parsed.variants : ({});
                        svc.catalogToggleOptions = Array.isArray(parsed.toggleOptions) ? parsed.toggleOptions : [];
                        svc.catalogLoaded = true;
                    } else if (parsed && parsed.error) {
                        svc.lastError = String(parsed.error);
                    }
                } catch (e) {
                    svc.lastError = "Failed to parse XKB keyboard catalog";
                    console.warn("[Reticle:KeyboardLayoutService] catalog parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && !svc.catalogLoaded && svc.lastError.length === 0) {
                svc.lastError = "Unable to read system XKB layout catalog";
            }
            svc._syncLoadingFlag();
        }
    }

    Process {
        id: statusProc

        stdout: StdioCollector {
            id: statusStdout
            onStreamFinished: {
                const raw = String(statusStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    svc._ingestStatus(parsed);
                } catch (e) {
                    svc.lastError = "Failed to read live Hyprland keyboard state";
                    console.warn("[Reticle:KeyboardLayoutService] status parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0 && svc.lastError.length === 0) {
                svc.lastError = "Unable to query Hyprland keyboard layout state";
            }
            svc._syncLoadingFlag();
        }
    }

    Process {
        id: applyProc

        stdout: StdioCollector {
            id: applyStdout
            onStreamFinished: {
                const raw = String(applyStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc._ingestStatus(parsed);
                    } else {
                        svc.lastError = String((parsed && parsed.error) || "Failed to apply keyboard layout");
                    }
                } catch (e) {
                    svc.lastError = "Unexpected response while applying keyboard layout";
                    console.warn("[Reticle:KeyboardLayoutService] apply parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            svc.applying = false;
            if (exitCode !== 0 && svc.lastError.length === 0) {
                svc.lastError = "Failed to apply keyboard layout in Hyprland";
            }
            HyprlandService.refreshKeyboardLayout();
        }
    }

    Process {
        id: switchProc

        stdout: StdioCollector {
            id: switchStdout
            onStreamFinished: {
                const raw = String(switchStdout.text || "").trim();
                if (raw.length === 0) {
                    return;
                }
                try {
                    const parsed = JSON.parse(raw);
                    if (parsed && parsed.ok === true) {
                        svc._ingestStatus(parsed);
                    } else if (parsed && parsed.error) {
                        svc.lastError = String(parsed.error);
                    }
                } catch (e) {
                    console.warn("[Reticle:KeyboardLayoutService] switch parse error:", e);
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            HyprlandService.refreshKeyboardLayout();
        }
    }

    Component.onDestruction: {
        liveSyncDebounce.stop();
        catalogProc.running = false;
        statusProc.running = false;
        applyProc.running = false;
        switchProc.running = false;
    }
}
