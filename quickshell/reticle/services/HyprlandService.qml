pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: hypr

    // Incremented on window/workspace IPC events so occupancy stays instantaneous
    property int eventRevision: 0

    // Keyboard layout reactive state (zero polling: one-shot startup + Hyprland activelayout event)
    property string activeKeymap: "English (US)"
    property string mainKeyboardName: ""
    readonly property string activeLayoutName: activeKeymap
    readonly property string activeLayoutCode: mapKeymapToCode(activeKeymap)

    readonly property int activeWorkspaceId: {
        const ws = Hyprland.focusedWorkspace;
        return (ws && ws.id > 0) ? ws.id : 1;
    }

    // Reactive lookup map { [workspaceId]: true } for any workspace with >= 1 toplevel
    readonly property var occupiedMap: {
        const _rev = eventRevision;
        const map = ({});

        const toplevels = (Hyprland.toplevels && Hyprland.toplevels.values)
            ? Hyprland.toplevels.values
            : [];
        for (let i = 0; i < toplevels.length; ++i) {
            const tl = toplevels[i];
            if (tl && tl.workspace && tl.workspace.id > 0) {
                map[tl.workspace.id] = true;
            }
        }

        const workspaces = (Hyprland.workspaces && Hyprland.workspaces.values)
            ? Hyprland.workspaces.values
            : [];
        for (let j = 0; j < workspaces.length; ++j) {
            const ws = workspaces[j];
            if (ws && ws.id > 0 && ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0) {
                map[ws.id] = true;
            }
        }

        return map;
    }

    function isWorkspaceOccupied(id) {
        return occupiedMap[id] === true;
    }

    // Reactive per-screen fullscreen lookup (zero polling; tracks monitor activeWorkspace + focusedWorkspace)
    function isScreenFullscreen(screenName) {
        const _rev = eventRevision;
        const targetName = (typeof screenName === "string") ? screenName : "";

        const monitors = (Hyprland.monitors && Hyprland.monitors.values)
            ? Hyprland.monitors.values
            : [];

        if (targetName.length > 0) {
            for (let i = 0; i < monitors.length; ++i) {
                const mon = monitors[i];
                if (mon && mon.name === targetName) {
                    if (mon.activeWorkspace) {
                        return mon.activeWorkspace.hasFullscreen === true;
                    }
                    const workspaces = (Hyprland.workspaces && Hyprland.workspaces.values)
                        ? Hyprland.workspaces.values
                        : [];
                    for (let j = 0; j < workspaces.length; ++j) {
                        const ws = workspaces[j];
                        if (ws && ws.active && ws.monitor && ws.monitor.name === targetName) {
                            return ws.hasFullscreen === true;
                        }
                    }
                    break;
                }
            }
        }

        // Fallback for single-monitor setups or initial monitor hydration
        if (monitors.length <= 1 || targetName.length === 0) {
            const focusedWs = Hyprland.focusedWorkspace;
            return !!(focusedWs && focusedWs.hasFullscreen === true);
        }

        return false;
    }

    function switchWorkspace(id) {
        const target = Math.max(1, Math.floor(Number(id) || 1));
        if (target === activeWorkspaceId) {
            return;
        }
        Hyprland.dispatch('hl.dsp.focus({ workspace = ' + target + ' })');
    }

    function stepWorkspace(delta) {
        const step = delta > 0 ? 1 : (delta < 0 ? -1 : 0);
        if (step === 0) {
            return;
        }
        const target = Math.max(1, activeWorkspaceId + step);
        if (target !== activeWorkspaceId) {
            Hyprland.dispatch('hl.dsp.focus({ workspace = ' + target + ' })');
        }
    }

    function mapKeymapToCode(keymap) {
        const raw = String(keymap || "").trim();
        if (raw.length === 0) {
            return "US";
        }
        const lower = raw.toLowerCase();

        if (lower.indexOf("greek") !== -1 || lower.indexOf("hellenic") !== -1) return "EL";
        if (lower.indexOf("english") !== -1) {
            if (lower.indexOf("(uk)") !== -1 || lower.indexOf("british") !== -1 || lower.indexOf("gb") !== -1) {
                return "GB";
            }
            return "US";
        }
        if (lower.indexOf("us") === 0 || lower.indexOf("(us)") !== -1) return "US";
        if (lower.indexOf("german") !== -1 || lower.indexOf("deutsch") !== -1) return "DE";
        if (lower.indexOf("french") !== -1 || lower.indexOf("français") !== -1) return "FR";
        if (lower.indexOf("spanish") !== -1 || lower.indexOf("español") !== -1) return "ES";
        if (lower.indexOf("italian") !== -1 || lower.indexOf("italiano") !== -1) return "IT";
        if (lower.indexOf("portuguese") !== -1) return "PT";
        if (lower.indexOf("russian") !== -1) return "RU";
        if (lower.indexOf("ukrainian") !== -1) return "UA";
        if (lower.indexOf("japanese") !== -1) return "JA";
        if (lower.indexOf("korean") !== -1) return "KO";
        if (lower.indexOf("chinese") !== -1) return "ZH";
        if (lower.indexOf("polish") !== -1) return "PL";
        if (lower.indexOf("dutch") !== -1) return "NL";
        if (lower.indexOf("swedish") !== -1) return "SV";
        if (lower.indexOf("norwegian") !== -1) return "NO";
        if (lower.indexOf("danish") !== -1) return "DA";
        if (lower.indexOf("finnish") !== -1) return "FI";
        if (lower.indexOf("czech") !== -1) return "CS";
        if (lower.indexOf("turkish") !== -1) return "TR";
        if (lower.indexOf("arabic") !== -1) return "AR";
        if (lower.indexOf("hebrew") !== -1) return "HE";

        const letters = raw.replace(/[^A-Za-z]/g, "").toUpperCase();
        if (letters.length >= 2) {
            return letters.slice(0, 2);
        }
        return letters.length === 1 ? letters : "US";
    }

    function parseDevicesJson(rawJson) {
        const text = (rawJson || "").trim();
        if (text.length === 0) {
            return;
        }
        try {
            const parsed = JSON.parse(text);
            const keyboards = (parsed && Array.isArray(parsed.keyboards)) ? parsed.keyboards : [];
            let chosen = null;
            for (let i = 0; i < keyboards.length; ++i) {
                const kb = keyboards[i];
                if (!kb) continue;
                if (kb.main === true) {
                    chosen = kb;
                    break;
                }
                if (chosen === null && typeof kb.active_keymap === "string" && kb.active_keymap.trim().length > 0) {
                    chosen = kb;
                }
            }
            if (chosen) {
                if (typeof chosen.name === "string" && chosen.name.trim().length > 0) {
                    mainKeyboardName = chosen.name.trim();
                }
                if (typeof chosen.active_keymap === "string" && chosen.active_keymap.trim().length > 0) {
                    activeKeymap = chosen.active_keymap.trim();
                }
            }
        } catch (e) {
            console.warn("[Reticle] HyprlandService failed to parse hyprctl devices:", e);
        }
    }

    function refreshKeyboardLayout() {
        if (devicesProc.running) {
            return;
        }
        devicesProc.command = ["hyprctl", "-j", "devices"];
        devicesProc.running = true;
    }

    function cycleKeyboardLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
    }

    Component.onCompleted: {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
        refreshKeyboardLayout();
    }

    Component.onDestruction: {
        devicesProc.running = false;
    }

    Process {
        id: devicesProc
        stdout: StdioCollector {
            id: devicesStdout
            onStreamFinished: {
                hypr.parseDevicesJson(devicesStdout.text);
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? event.name : "";
            if (name === "activelayout") {
                const rawData = event ? String(event.data || "") : "";
                const commaIdx = rawData.indexOf(",");
                const layout = (commaIdx >= 0 ? rawData.slice(commaIdx + 1) : rawData).trim();
                if (layout.length > 0) {
                    hypr.activeKeymap = layout;
                }
                return;
            }
            if (name === "fullscreen"
                || name === "workspace"
                || name === "workspacev2"
                || name === "focusedmon"
                || name === "focusedmonv2"
                || name === "movewindow"
                || name === "movewindowv2"
                || name === "moveworkspace"
                || name === "moveworkspacev2"
                || name === "openwindow"
                || name === "closewindow"
                || name === "createworkspace"
                || name === "destroyworkspace"
                || name === "monitoradded"
                || name === "monitorremoved") {
                if (name === "focusedmon"
                    || name === "focusedmonv2"
                    || name === "moveworkspace"
                    || name === "moveworkspacev2"
                    || name === "monitoradded"
                    || name === "monitorremoved") {
                    Hyprland.refreshMonitors();
                }
                Hyprland.refreshWorkspaces();
                hypr.eventRevision += 1;
            }
        }
    }
}
