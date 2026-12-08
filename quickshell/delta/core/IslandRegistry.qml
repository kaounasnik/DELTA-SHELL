pragma Singleton

import QtQuick
import Quickshell
import "."

Singleton {
    id: registry

    // Canonical Control Center filter categories (Home first, All last)
    readonly property var categories: [
        "Home",
        "System",
        "Connectivity",
        "Media",
        "Telemetry",
        "Utilities",
        "Security",
        "All"
    ]

    readonly property var islands: [
        {
            id: "sandbox",
            name: "Sandbox",
            category: "System",
            home: true,
            icon: "\uf0c3",
            accentToken: "telemetry",
            componentUrl: Qt.resolvedUrl("../islands/sandbox/SandboxIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        }
    ]

    function get(id) {
        for (let i = 0; i < islands.length; ++i) {
            if (islands[i].id === id) {
                return islands[i];
            }
        }
        return null;
    }

    function exists(id) {
        return get(id) !== null;
    }

    function supportsStage(id, stage) {
        const meta = get(id);
        return meta !== null && meta.supportedStages.indexOf(stage) !== -1;
    }

    function accentColor(id) {
        const meta = get(id);
        return meta ? Theme.accentByToken(meta.accentToken) : Theme.neutral;
    }

    function defaultHomeIds() {
        const defaults = [];
        for (let i = 0; i < islands.length; ++i) {
            if (islands[i].home === true) {
                defaults.push(islands[i].id);
            }
        }
        return defaults;
    }
}
