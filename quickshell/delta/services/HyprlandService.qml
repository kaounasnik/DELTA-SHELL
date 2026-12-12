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

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const name = event ? event.name : "";
            if (name === "openwindow"
                || name === "closewindow"
                || name === "movewindow"
                || name === "movewindowv2"
                || name === "workspace"
                || name === "workspacev2"
                || name === "createworkspace"
                || name === "destroyworkspace") {
                hypr.eventRevision += 1;
            }
        }
    }
}
