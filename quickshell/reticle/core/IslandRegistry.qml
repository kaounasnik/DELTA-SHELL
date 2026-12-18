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
        "Productivity",
        "Utilities",
        "Games",
        "All"
    ]

    // Registered islands (no island belongs to Home by default)
    readonly property var islands: [
        {
            id: "clock",
            name: "Clock",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf017",
            accentToken: "neutral",
            dockedMinimalWidth: 58,
            componentUrl: Qt.resolvedUrl("../islands/clock/ClockIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "calendar",
            name: "Calendar",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf073",
            accentToken: "neutral",
            componentUrl: Qt.resolvedUrl("../islands/calendar/CalendarIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "notifications",
            name: "Notifications",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf0f3",
            accentToken: "telemetry",
            componentUrl: Qt.resolvedUrl("../islands/notifications/NotificationsIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "dnd",
            name: "Do Not Disturb",
            category: "System",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf186",
            accentToken: "focus",
            componentUrl: Qt.resolvedUrl("../islands/dnd/DndIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "battery",
            name: "Battery",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf240",
            accentToken: "positive",
            componentUrl: Qt.resolvedUrl("../islands/battery/BatteryIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "audio",
            name: "Audio",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf028",
            accentToken: "neutral",
            componentUrl: Qt.resolvedUrl("../islands/audio/AudioIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "kbdlayout",
            name: "Keyboard",
            category: "System",
            islandType: "standard",
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf11c",
            accentToken: "mutedGrey",
            componentUrl: Qt.resolvedUrl("../islands/kbdlayout/KbdLayoutIsland.qml").toString(),
            supportedStages: ["minimal"]
        },
        {
            id: "autorotate",
            name: "Auto-Rotate",
            category: "System",
            islandType: "toggle",
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf2f1",
            accentToken: "toggleActiveBlue",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "tablet-mode",
            name: "Tablet Mode",
            category: "System",
            islandType: "toggle",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf10a",
            accentToken: "toggleActiveBlue",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "touch-keyboard",
            name: "Touch KB",
            category: "System",
            islandType: "toggle",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf11c",
            accentToken: "toggleActiveBlue",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "pen",
            name: "Pen",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf303",
            accentToken: "connectivity",
            dockedMinimalWidth: 56,
            componentUrl: Qt.resolvedUrl("../islands/pen/PenIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "tray",
            name: "System Services",
            category: "System",
            islandType: "toggle",
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf085",
            accentToken: "toggleActiveBlue",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "auto-hide-bar",
            name: "Auto-Hide",
            category: "System",
            islandType: "toggle",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf077",
            accentToken: "toggleActiveBlue",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "brightness",
            name: "Brightness",
            category: "System",
            islandType: "action",
            hasExpanded: false,
            icon: "\uf185",
            accentToken: "systemAccent",
            componentUrl: "",
            supportedStages: ["minimal"]
        },
        {
            id: "power",
            name: "Power",
            category: "System",
            islandType: "action",
            controlCenterOnly: true,
            hasExpanded: false,
            icon: "\uf011",
            accentToken: "critical",
            componentUrl: "",
            supportedStages: ["minimal"]
        },
        {
            id: "reticle-settings",
            name: "Settings",
            category: "System",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf013",
            accentToken: "mutedGrey",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "reticle-center",
            name: "Reticle Center",
            category: "System",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf05b",
            accentToken: "critical",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "wifi",
            name: "Wi-Fi",
            category: "Connectivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf1eb",
            accentToken: "telemetry",
            componentUrl: Qt.resolvedUrl("../islands/wifi/WifiIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "bluetooth",
            name: "Bluetooth",
            category: "Connectivity",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf294",
            accentToken: "connectivity",
            componentUrl: Qt.resolvedUrl("../islands/bluetooth/BluetoothIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "btdevices",
            name: "Bluetooth Devices",
            category: "Connectivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf025",
            accentToken: "btDeviceGrey",
            componentUrl: Qt.resolvedUrl("../islands/btdevices/BluetoothDevicesIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "ethernet",
            name: "Ethernet",
            category: "Connectivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\udb80\ude00",
            accentToken: "positive",
            componentUrl: Qt.resolvedUrl("../islands/ethernet/EthernetIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "airplane",
            name: "Airplane Mode",
            category: "Connectivity",
            islandType: "standard",
            hasExtended: true,
            hasExpanded: false,
            icon: "\uf072",
            accentToken: "airplaneOrange",
            componentUrl: Qt.resolvedUrl("../islands/airplane/AirplaneIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "media",
            name: "Media",
            category: "Media",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf001",
            accentToken: "systemAccent",
            componentUrl: Qt.resolvedUrl("../islands/media/MediaIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "voicerec",
            name: "Voice Rec",
            category: "Media",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf130",
            accentToken: "critical",
            componentUrl: Qt.resolvedUrl("../islands/voicerec/VoiceRecIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "videorec",
            name: "Video Rec",
            category: "Media",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf03d",
            accentToken: "critical",
            componentUrl: Qt.resolvedUrl("../islands/videorec/VideoRecIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "cpu",
            name: "CPU",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf2db",
            accentToken: "amber",
            componentUrl: Qt.resolvedUrl("../islands/cpu/CpuIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "gpu",
            name: "GPU",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\udb81\ude1a",
            accentToken: "gpuGreen",
            componentUrl: Qt.resolvedUrl("../islands/gpu/GpuIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "memory",
            name: "Memory",
            category: "System",
            islandType: "standard",
            hasExpanded: true,
            icon: "\udb80\udf5b",
            accentToken: "memoryIndigo",
            componentUrl: Qt.resolvedUrl("../islands/memory/MemoryIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "netusage",
            name: "Network",
            category: "System",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf0ec",
            accentToken: "telemetry",
            componentUrl: Qt.resolvedUrl("../islands/netusage/NetUsageIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "disk",
            name: "Disk",
            category: "System",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf0a0",
            accentToken: "diskTeal",
            componentUrl: Qt.resolvedUrl("../islands/disk/DiskIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "fan",
            name: "Fan",
            category: "System",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf863",
            accentToken: "fanYellow",
            dockedMinimalWidth: 32,
            componentUrl: Qt.resolvedUrl("../islands/fan/FanIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "idle-inhibitor",
            name: "Caffeine",
            category: "System",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf0f4",
            accentToken: "caffeineAmber",
            dockedMinimalWidth: 32,
            componentUrl: Qt.resolvedUrl("../islands/idleinhibitor/IdleInhibitorIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "prodgrid",
            name: "Productivity Grid",
            category: "Productivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf00a",
            accentToken: "githubGreen",
            componentUrl: Qt.resolvedUrl("../islands/prodgrid/ProdGridIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "prodspider",
            name: "Focus Radar",
            category: "Productivity",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf126",
            accentToken: "githubGreen",
            componentUrl: Qt.resolvedUrl("../islands/prodspider/ProdSpiderIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "antigravity",
            name: "Antigravity",
            category: "Productivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf0e7",
            accentToken: "googleBlue",
            componentUrl: Qt.resolvedUrl("../islands/antigravity/AntigravityIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "pomodoro",
            name: "Pomodoro",
            category: "Productivity",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf017",
            accentToken: "pomodoroRed",
            dockedMinimalWidth: 32,
            componentUrl: Qt.resolvedUrl("../islands/pomodoro/PomodoroIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "colorpicker",
            name: "Color Picker",
            category: "Utilities",
            islandType: "action",
            controlCenterOnly: true,
            hasExpanded: false,
            icon: "\uf1fb",
            accentToken: "neutral",
            componentUrl: "",
            supportedStages: ["minimal"]
        },
        {
            id: "qr-scanner",
            name: "QR Scan",
            category: "Utilities",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf029",
            accentToken: "mutedGrey",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "text-extractor",
            name: "Text OCR",
            category: "Utilities",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf031",
            accentToken: "mutedGrey",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "clipboard",
            name: "Clipboard",
            category: "Utilities",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf328",
            accentToken: "systemAccent",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "screenshot",
            name: "Screenshot",
            category: "Utilities",
            islandType: "action",
            controlCenterOnly: true,
            hasExtended: false,
            hasExpanded: false,
            icon: "\uf030",
            accentToken: "telemetry",
            componentUrl: "",
            supportedStages: []
        },
        {
            id: "timer",
            name: "Timer",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf2f2",
            accentToken: "timerOrange",
            componentUrl: Qt.resolvedUrl("../islands/timer/TimerIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "countdown",
            name: "Countdown",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf252",
            accentToken: "countdownBlue",
            componentUrl: Qt.resolvedUrl("../islands/countdown/CountdownIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "weather",
            name: "Weather",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf0c2",
            accentToken: "weatherBlue",
            componentUrl: Qt.resolvedUrl("../islands/weather/WeatherIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "iss",
            name: "ISS Flyover",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf7bf",
            accentToken: "issTurquoise",
            componentUrl: Qt.resolvedUrl("../islands/iss/IssIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "packages",
            name: "Packages",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf466",
            accentToken: "packagePurple",
            componentUrl: Qt.resolvedUrl("../islands/packages/PackageIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "flights",
            name: "Flights",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf072",
            accentToken: "flightSkyBlue",
            componentUrl: Qt.resolvedUrl("../islands/flights/FlightIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "crypto",
            name: "Crypto",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf15a",
            accentToken: "cryptoOrange",
            componentUrl: Qt.resolvedUrl("../islands/crypto/CryptoIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "stocks",
            name: "Stocks",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf201",
            accentToken: "stocksGreen",
            componentUrl: Qt.resolvedUrl("../islands/stocks/StockIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "downloads",
            name: "Downloads",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf019",
            accentToken: "downloadYellow",
            componentUrl: Qt.resolvedUrl("../islands/downloads/DownloadsIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "water",
            name: "Water",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf043",
            accentToken: "waterBlue",
            dockedMinimalWidth: 32,
            componentUrl: Qt.resolvedUrl("../islands/water/WaterIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "cigarettes",
            name: "Cigarettes",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf06d",
            accentToken: "buckshotRed",
            componentUrl: Qt.resolvedUrl("../islands/cigarettes/CigaretteIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "wanda",
            name: "Wanda",
            category: "Utilities",
            islandType: "standard",
            hasExpanded: false,
            icon: "\uf578",
            accentToken: "wandaOrange",
            dockedMinimalWidth: 32,
            componentUrl: Qt.resolvedUrl("../islands/wanda/WandaIsland.qml").toString(),
            supportedStages: ["minimal", "extended"]
        },
        {
            id: "dino",
            name: "Dino Run",
            category: "Games",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf11b",
            accentToken: "dinoSilver",
            componentUrl: Qt.resolvedUrl("../islands/dino/DinoIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "pacman",
            name: "Pac-Man",
            category: "Games",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf11b",
            accentToken: "pacmanYellow",
            componentUrl: Qt.resolvedUrl("../islands/pacman/PacmanIsland.qml").toString(),
            supportedStages: ["minimal", "extended", "expanded"]
        },
        {
            id: "tetris",
            name: "Tetris",
            category: "Games",
            islandType: "standard",
            hasExpanded: true,
            icon: "\uf11b",
            accentToken: "tetrisCyan",
            componentUrl: Qt.resolvedUrl("../islands/tetris/TetrisIsland.qml").toString(),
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

    function isAction(id) {
        const meta = get(id);
        return meta !== null && meta.islandType === "action";
    }

    function isControlCenterOnly(id) {
        const meta = get(id);
        return meta !== null && (meta.controlCenterOnly === true || meta.islandType === "action" || meta.islandType === "toggle");
    }

    function isToggle(id) {
        const meta = get(id);
        return meta !== null && meta.islandType === "toggle";
    }

    function isStandard(id) {
        const meta = get(id);
        return meta !== null && meta.islandType === "standard" && meta.controlCenterOnly !== true;
    }

    function hasExtended(id) {
        const meta = get(id);
        return meta !== null && meta.controlCenterOnly !== true && meta.hasExtended !== false;
    }

    function supportsStage(id, stage) {
        const meta = get(id);
        if (!meta) {
            return false;
        }
        if (meta.controlCenterOnly === true && stage !== "minimal") {
            return false;
        }
        if (stage === "extended" && meta.hasExtended === false) {
            return false;
        }
        if (stage === "expanded" && meta.hasExpanded === false) {
            return false;
        }
        return meta.supportedStages.indexOf(stage) !== -1;
    }

    function minimalWidthFor(id) {
        const meta = get(id);
        if (meta && typeof meta.dockedMinimalWidth === "number" && meta.dockedMinimalWidth > 0) {
            return meta.dockedMinimalWidth;
        }
        return Theme.islandMinimalSize;
    }

    function accentColor(id) {
        const meta = get(id);
        return meta ? Theme.accentByToken(meta.accentToken) : Theme.neutral;
    }

    function defaultHomeIds() {
        return [];
    }
}
