pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: hypr

    // Incremented on window/workspace IPC events so occupancy stays instantaneous
    property int eventRevision: 0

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
        Hyprland.dispatch("workspace " + target);
    }

    function stepWorkspace(delta) {
        const step = delta > 0 ? 1 : (delta < 0 ? -1 : 0);
        if (step === 0) {
            return;
        }
        const target = Math.max(1, activeWorkspaceId + step);
        if (target !== activeWorkspaceId) {
            Hyprland.dispatch("workspace " + target);
        }
    }

    Component.onCompleted: {
        Hyprland.refreshMonitors();
        Hyprland.refreshWorkspaces();
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? event.name : "";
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
