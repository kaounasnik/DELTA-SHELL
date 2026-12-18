import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import "../core"
import "../components"
import "../services"
import "./components"
import "./pages"

FloatingWindow {
    id: settingsWin

    visible: SettingsService.windowOpen
    title: "Reticle Settings"
    color: "transparent"

    implicitWidth: 1040
    implicitHeight: 700
    minimumSize: Qt.size(700, 480)

    onClosed: SettingsService.closeSettings()

    property string searchQuery: ""
    property int selectedSearchIndex: 0
    readonly property bool isSearching: searchQuery.trim().length > 0

    // Canonical sidebar categories (grouped into mainstream OS Settings sections)
    readonly property var categories: [
        // APPEARANCE & DISPLAY
        {
            id: "appearance",
            group: "APPEARANCE & DISPLAY",
            label: "Appearance",
            title: "Appearance",
            icon: "appearance",
            external: false
        },
        {
            id: "displays",
            group: "APPEARANCE & DISPLAY",
            label: "Displays",
            title: "Displays & Night Light",
            icon: "displays",
            external: false
        },
        {
            id: "accessibility",
            group: "APPEARANCE & DISPLAY",
            label: "Accessibility",
            title: "Accessibility & Ergonomics",
            icon: "accessibility",
            external: false
        },
        // INPUT & DEVICES
        {
            id: "input",
            group: "INPUT & DEVICES",
            label: "Input & Pointer",
            title: "Input & Pointer",
            icon: "input",
            external: false
        },
        {
            id: "tablet-stylus",
            group: "INPUT & DEVICES",
            label: "Tablet & Stylus",
            title: "Tablet, Touch & Stylus",
            icon: "tablet-stylus",
            external: false
        },
        {
            id: "audio-defaults",
            group: "INPUT & DEVICES",
            label: "Audio & Default Apps",
            title: "Audio & Default Apps",
            icon: "audio-defaults",
            external: false
        },
        {
            id: "power",
            group: "INPUT & DEVICES",
            label: "Power",
            title: "Power Management",
            icon: "power",
            external: false
        },
        {
            id: "wifi",
            group: "INPUT & DEVICES",
            label: "Wi-Fi",
            title: "Wi-Fi",
            icon: "wifi",
            external: false
        },
        {
            id: "bluetooth",
            group: "INPUT & DEVICES",
            label: "Bluetooth",
            title: "Bluetooth",
            icon: "bluetooth",
            external: true
        },
        // WORKSPACE & SHELL
        {
            id: "islands",
            group: "WORKSPACE & SHELL",
            label: "Islands",
            title: "Islands",
            icon: "islands",
            external: false
        },
        {
            id: "keybinds",
            group: "WORKSPACE & SHELL",
            label: "Keybinds",
            title: "Keybinds",
            icon: "keybinds",
            external: false
        },
        {
            id: "app-shortcuts",
            group: "WORKSPACE & SHELL",
            label: "App Shortcuts",
            title: "App Shortcuts",
            icon: "app-shortcuts",
            external: false
        },
        {
            id: "language-region",
            group: "WORKSPACE & SHELL",
            label: "Language & Region",
            title: "Language & Region",
            icon: "language-region",
            external: false
        },
        // SYSTEM
        {
            id: "about",
            group: "SYSTEM",
            label: "System & About",
            title: "System & About " + SettingsService.hostname,
            icon: "about",
            external: false
        }
    ]

    // Structured Settings Search Index (categories, subsections, settings & power-user keywords)
    readonly property var searchIndex: [
        // System & About
        { categoryId: "about", categoryLabel: "System & About", section: "Hardware", title: "Processor & CPU", settingKey: "about-cpu", keywords: "about cpu processor cores threads ghz intel amd hardware specs" },
        { categoryId: "about", categoryLabel: "System & About", section: "Hardware", title: "Graphics / GPU", settingKey: "about-gpu", keywords: "about gpu graphics video card intel iris nvidia amd lspci hardware" },
        { categoryId: "about", categoryLabel: "System & About", section: "Hardware", title: "Memory & Swap", settingKey: "about-memory", keywords: "about ram memory swap gib usage hardware" },
        { categoryId: "about", categoryLabel: "System & About", section: "Hardware", title: "Displays & Monitors", settingKey: "about-display", keywords: "about display monitor screen resolution refresh hz scale edp hardware" },
        { categoryId: "about", categoryLabel: "System & About", section: "Hardware", title: "Firmware / BIOS", settingKey: "about-bios", keywords: "about bios firmware uefi version motherboard dmi hardware" },
        { categoryId: "about", categoryLabel: "System & About", section: "Storage", title: "Storage & Disks", settingKey: "about-storage", keywords: "about disk storage drive nvme ssd btrfs mount space capacity" },
        { categoryId: "about", categoryLabel: "System & About", section: "Battery Health", title: "Battery Health & Cycles", settingKey: "about-battery", keywords: "about battery health capacity cycles wh charging adapter usb-c pd" },
        { categoryId: "about", categoryLabel: "System & About", section: "Software & Versions", title: "OS, Kernel, Hyprland & Reticle Version", settingKey: "about-version", keywords: "about os kernel linux cachyos hyprland quickshell fish shell pacman packages uptime version commit git" },
        { categoryId: "about", categoryLabel: "System & About", section: "Software & Versions", title: "Local IP Address", settingKey: "about-ip", keywords: "about ip local network address hostname" },
        { categoryId: "about", categoryLabel: "System & About", section: "Config Health & Reproducibility", title: "Config Sync Health (reticle-sync-configs)", settingKey: "system-sync", keywords: "about sync diff drift config health manifest hyprland lua" },
        { categoryId: "about", categoryLabel: "System & About", section: "Config Health & Reproducibility", title: "Export Config Backup Archive", settingKey: "system-backup", keywords: "about backup export tar archive restore config" },
        { categoryId: "about", categoryLabel: "System & About", section: "Config Health & Reproducibility", title: "Check hyprctl configerrors & Repo", settingKey: "system-tools", keywords: "about configerrors hyprctl repo diagnostics version" },

        // Displays & Night Light
        { categoryId: "displays", categoryLabel: "Displays", section: "Display Configuration", title: "Monitor Resolution & Refresh Rate", settingKey: "display-resolution", keywords: "display monitor resolution refresh hz rate mode edp hdmi dp" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Display Configuration", title: "Display Refresh Rate (Hz)", settingKey: "display-refresh", keywords: "display monitor refresh rate hz 60 120 144" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Display Configuration", title: "Fractional Display Scale", settingKey: "display-scale", keywords: "display monitor scale fractional hidpi 1.0 1.25 1.5 1.75 2.0" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Display Configuration", title: "Display Orientation / Rotation", settingKey: "display-rotation", keywords: "display monitor rotation orientation portrait landscape 90 180 270 transform" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Display Configuration", title: "Variable Refresh Rate (VRR)", settingKey: "display-vrr", keywords: "display monitor vrr freesync adaptive sync fullscreen" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Night Light", title: "Night Light & Color Temperature", settingKey: "display-nightlight", keywords: "display night light warmth hyprsunset blue light kelvin temperature 4200k" },
        { categoryId: "displays", categoryLabel: "Displays", section: "Night Light", title: "Night Light Warmth Slider", settingKey: "display-nightlight-temp", keywords: "display night light warmth hyprsunset kelvin 2500k 6000k slider" },

        // Accessibility & Ergonomics
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Motion", title: "Reduce Motion", settingKey: "a11y-reduce-motion", keywords: "accessibility reduce motion animations touchgrid transitions calm" },
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Display & Clarity", title: "UI Text Size Scale", settingKey: "a11y-text-scale", keywords: "accessibility font size text size ui scale 90 100 115 125 gtk" },
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Display & Clarity", title: "High Contrast Borders", settingKey: "a11y-high-contrast", keywords: "accessibility high contrast border width visibility" },
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Display & Clarity", title: "Keyboard Focus Ring", settingKey: "a11y-focus-ring", keywords: "accessibility focus ring keyboard outline navigation" },
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Pointer & Cursor", title: "Cursor Size & Theme", settingKey: "a11y-cursor-size", keywords: "accessibility cursor size theme pointer bibata adwaita" },
        { categoryId: "accessibility", categoryLabel: "Accessibility", section: "Pointer & Cursor", title: "Cursor Theme Picker", settingKey: "a11y-cursor-theme", keywords: "accessibility cursor theme icon pointer" },

        // Input & Pointer
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Trackpad", title: "Natural Scroll", settingKey: "input-natural-scroll", keywords: "input trackpad touchpad natural scroll reverse direction" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Trackpad", title: "Tap-to-Click", settingKey: "input-tap-to-click", keywords: "input trackpad touchpad tap to click tap-to-click" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Trackpad", title: "Disable Trackpad While Typing", settingKey: "input-dwt", keywords: "input trackpad touchpad disable while typing palm rejection" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Trackpad", title: "Trackpad Sensitivity & Scroll Speed", settingKey: "input-touchpad-speed", keywords: "input trackpad touchpad sensitivity speed scroll factor" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Trackpad", title: "3-Finger Workspace Swipe", settingKey: "input-swipe", keywords: "input trackpad touchpad 3 finger swipe workspace gesture" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Mouse & Pointer", title: "Mouse Sensitivity & Acceleration Profile", settingKey: "input-mouse-speed", keywords: "input mouse pointer sensitivity acceleration flat adaptive" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Mouse & Pointer", title: "Left-Handed Buttons & Middle-Click Paste", settingKey: "input-left-handed", keywords: "input mouse left handed button swap middle click paste" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Keyboard", title: "Keyboard Layouts (US, Greek, etc.)", settingKey: "input-kb-layout", keywords: "input keyboard layout greek us gr de fr comma xkb" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Keyboard", title: "Layout Switch Shortcut", settingKey: "input-kb-shortcut", keywords: "input keyboard layout switch shortcut alt shift ctrl space" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Keyboard", title: "Caps Lock Behavior", settingKey: "input-capslock", keywords: "input keyboard caps lock escape ctrl swap xkb" },
        { categoryId: "input", categoryLabel: "Input & Pointer", section: "Keyboard", title: "Key Repeat Rate, Delay & NumLock", settingKey: "input-repeat-rate", keywords: "input keyboard repeat rate delay speed numlock" },

        // Tablet & Stylus (2-in-1, iPad Touch Gestures, OSK, ThinkPad Wacom Stylus & Radial Menu)
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "2-in-1 & Auto-Rotation", title: "Tablet Mode & Auto-Rotation Policy", settingKey: "tablet-rotate-policy", keywords: "tablet ipad rotate rotation auto rotate hinge sw_tablet_mode edp-1" },
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "2-in-1 & Auto-Rotation", title: "Home Indicator Pill & Window Mode", settingKey: "tablet-home-pill", keywords: "tablet ipad home pill bottom bar maximize gesture" },
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "iPad Touch Gestures", title: "Touch Gestures, Edge Swipes & Sensitivity", settingKey: "touch-gestures-enabled", keywords: "touch gesture edge swipe three finger four finger palm rejection ipad" },
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "On-Screen Keyboard", title: "On-Screen Keyboard (OSK / wvkbd)", settingKey: "tablet-osk-backend", keywords: "keyboard osk wvkbd virtual uinput greek english" },
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "ThinkPad Stylus Buttons", title: "Stylus Barrel Buttons, Radial Menu & Pass-Through", settingKey: "stylus-upper-short", keywords: "stylus pen wacom barrel button radial menu palm rejection passthrough krita xournal rnote left handed" },
        { categoryId: "tablet-stylus", categoryLabel: "Tablet & Stylus", section: "Live Stylus Diagnostic Tester", title: "Live Stylus Diagnostic & Pressure Tester", settingKey: "stylus-pressure-bar", keywords: "stylus pen wacom diagnostic pressure proximity eraser tip" },

        // Audio & Default Apps
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Audio Devices", title: "Default Output Device & Speaker Volume", settingKey: "audio-output-device", keywords: "audio speaker output volume mute sink pipewire wpctl" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Audio Devices", title: "Default Input Device & Mic Level", settingKey: "audio-input-device", keywords: "audio mic microphone input volume mute source pipewire" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Default Applications", title: "Terminal Emulator (Super + T)", settingKey: "app-terminal", keywords: "default apps terminal foot kitty ghostty alacritty konsole" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Default Applications", title: "Web Browser (Super + W)", settingKey: "app-browser", keywords: "default apps browser web http https firefox chrome brave zen" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Default Applications", title: "Code & Text Editor (Super + C)", settingKey: "app-editor", keywords: "default apps editor code text ide codium vscode nvim kate" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Default Applications", title: "File Manager (Super + E)", settingKey: "app-filemanager", keywords: "default apps file manager files folder directory dolphin nautilus thunar" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Default Applications", title: "Audio Mixer (Ctrl + Alt + V)", settingKey: "app-audiomixer", keywords: "default apps audio mixer pwvucontrol pavucontrol" },
        { categoryId: "audio-defaults", categoryLabel: "Audio & Default Apps", section: "Media & Documents", title: "Image, Video, Audio & PDF Viewers", settingKey: "app-image", keywords: "default apps image viewer video player audio player pdf okular mpv vlc" },

        // Wi-Fi
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Wireless", title: "Wi-Fi Power & Status", settingKey: "wifi-radio", keywords: "wifi wireless radio toggle ssid internet network" },
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Connection Details", title: "IPv4 Address & Gateway", settingKey: "wifi-ipv4", keywords: "ipv4 ip address cidr subnet router gateway" },
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Connection Details", title: "DNS Servers", settingKey: "wifi-dns", keywords: "dns nameserver resolver network" },
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Connection Details", title: "IPv6 & MAC Address", settingKey: "wifi-mac", keywords: "ipv6 mac hwaddr bssid interface wlan link speed channel frequency band 5ghz 2.4ghz 6ghz" },
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Other Network", title: "Join Hidden Network", settingKey: "wifi-hidden", keywords: "hidden network other ssid manual connect" },
        { categoryId: "wifi", categoryLabel: "Wi-Fi", section: "Saved Networks", title: "Saved Networks & Auto-Connect", settingKey: "wifi-saved", keywords: "saved networks known profiles autoconnect forget nmcli" },

        // Bluetooth
        { categoryId: "bluetooth", categoryLabel: "Bluetooth", section: "External Manager", title: "Bluetooth & Blueman Manager", settingKey: "bluetooth-power", keywords: "bluetooth blueman manager pair headphones earbuds mouse keyboard adapter" },

        // Islands
        { categoryId: "islands", categoryLabel: "Islands", section: "Home Board", title: "Home Drag-and-Drop Board", settingKey: "islands-home", keywords: "islands dynamic island home board drag drop live widgets canvas minimal extended expanded" },
        { categoryId: "islands", categoryLabel: "Islands", section: "Home Profiles", title: "Home Profiles Switcher & Manager", settingKey: "islands-profiles", keywords: "profiles home profiles layout presets switch create rename duplicate delete" },

        // Appearance (Wallpapers, Dynamic Theme, Fonts, Screensaver, Display Scale & Glass)
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Wallpaper & GIFs", title: "Wallpaper & Playable GIF Gallery", settingKey: "appearance-wallpaper", keywords: "appearance wallpaper background gif animated gallery image picture swww awww" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Dynamic Theme & Colors", title: "Sync Colors with Wallpaper (Matugen)", settingKey: "appearance-dynamic-theme", keywords: "appearance theme matugen dynamic wallpaper color palette sync material you" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "System Theme", title: "System Theme (Dark / Light)", settingKey: "appearance-theme-mode", keywords: "appearance system theme mode dark light dolphin qt gtk portal color accent" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Dynamic Theme & Colors", title: "Accent Color & Custom Hex", settingKey: "appearance-accent", keywords: "appearance accent color hex cobalt cyan emerald amber crimson titanium" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "System-Wide Fonts", title: "Interface Font (Shell, GTK & Qt)", settingKey: "appearance-ui-font", keywords: "appearance font typeface sans ui gtk qt fontconfig" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "System-Wide Fonts", title: "Monospace Font", settingKey: "appearance-mono-font", keywords: "appearance font typeface monospace code terminal nerd font" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Screensaver", title: "Screensaver Style & Live Preview", settingKey: "appearance-screensaver", keywords: "appearance screensaver radar datarain orbital oled hypridle idle" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Display Scale, Glass & Top Bar", title: "Global Shell UI Scale", settingKey: "display-scale-slider", keywords: "appearance scale ui scale dpi size small zoom display monitor magnification qt_scale_factor" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Display Scale, Glass & Top Bar", title: "Quick Scale Presets (100%–150%)", settingKey: "display-scale-presets", keywords: "appearance scale ui scale dpi size small zoom presets 100 115 125 135 150" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Display Scale, Glass & Top Bar", title: "Settings Glass Opacity", settingKey: "window-opacity", keywords: "appearance opacity transparency glass blur translucency window" },
        { categoryId: "appearance", categoryLabel: "Appearance", section: "Display Scale, Glass & Top Bar", title: "Auto-Hide Main Island", settingKey: "auto-hide-bar", keywords: "appearance auto-hide autohide hide bar top bar island fullscreen hover tuck overlay" },

        // Power Management (Hypridle, Profiles, Battery Charge Thresholds, Top-Up & Screensaver Grace)
        { categoryId: "power", categoryLabel: "Power", section: "Idle & Sleep Automation", title: "Enable Idle & Sleep Automation", settingKey: "power-master", keywords: "power sleep suspend idle hypridle automation pause off defaults screensaver preview" },
        { categoryId: "power", categoryLabel: "Power", section: "Power Profile", title: "Active Power Profile", settingKey: "power-profile", keywords: "power profile performance balanced power-saver strada sport corsa powerprofilesctl" },
        { categoryId: "power", categoryLabel: "Power", section: "Idle & Sleep Timers", title: "Dim Display, Screensaver, Lock & Suspend Timers", settingKey: "power-dim", keywords: "power sleep suspend idle dim screensaver lock battery ac plugged hypridle timer" },
        { categoryId: "power", categoryLabel: "Power", section: "Screensaver Grace & Inhibition", title: "Screensaver Grace Period", settingKey: "power-grace", keywords: "power screensaver grace period countdown wake lock password idle" },
        { categoryId: "power", categoryLabel: "Power", section: "Screensaver Grace & Inhibition", title: "Inhibition Rules & Caffeine", settingKey: "power-caffeine", keywords: "power sleep inhibit fullscreen audio media ac caffeine awake idle inhibitor" },
        { categoryId: "power", categoryLabel: "Power", section: "Battery Health", title: "Battery Charge Thresholds & Limit", settingKey: "power-charge-limit", keywords: "power battery threshold charge limit health thinkpad cap start stop 75 80" },
        { categoryId: "power", categoryLabel: "Power", section: "Battery Health", title: "Top Up to 100% Once", settingKey: "power-top-up", keywords: "power battery top up 100 charge threshold cap once travel full" },

        // App Shortcuts (.desktop Creator & Manager)
        { categoryId: "app-shortcuts", categoryLabel: "App Shortcuts", section: "Library", title: "User .desktop Shortcuts Library", settingKey: "shortcuts-library", keywords: "desktop .desktop shortcut launcher create app custom app ico icon script exec wmclass applications" },
        { categoryId: "app-shortcuts", categoryLabel: "App Shortcuts", section: "Creator", title: "Create Custom App Shortcut", settingKey: "shortcuts-create", keywords: "desktop .desktop shortcut launcher create app custom app ico png svg icon script exec env wmclass terminal" },

        // Keybinds (Hyprland Managed Shortcuts Reference)
        { categoryId: "keybinds", categoryLabel: "Keybinds", section: "Shell & Overlays", title: "Shell, Launcher, Clipboard & Emoji Keybinds", settingKey: "kb-launcher", keywords: "keybinds shortcuts hotkeys super space clipboard emoji lock power reload shell" },
        { categoryId: "keybinds", categoryLabel: "Keybinds", section: "Workspaces", title: "Workspace Switching & Moving Shortcuts", settingKey: "kb-ws-goto", keywords: "keybinds shortcuts hotkeys workspaces switch move scroll page_down page_up" },
        { categoryId: "keybinds", categoryLabel: "Keybinds", section: "Window Management", title: "Splits, Drag, Center & Window Tiling", settingKey: "kb-split-left", keywords: "keybinds shortcuts hotkeys split resize drag focus move fullscreen maximise float close" },
        { categoryId: "keybinds", categoryLabel: "Keybinds", section: "Window Management", title: "Picture-in-Picture (PiP) & 55%×70% Center", settingKey: "kb-pip", keywords: "keybinds shortcuts hotkeys pip picture in picture pin float backslash center 55 70" },
        { categoryId: "keybinds", categoryLabel: "Keybinds", section: "Capture & Media", title: "Screenshots, Colour Picker & Media Controls", settingKey: "kb-screenshot-hud", keywords: "keybinds shortcuts hotkeys screenshot print region color colour picker hyprpicker play pause next prev mute" },

        // Language & Region
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Keyboard Layouts", title: "Keyboard Layouts & Input Sources", settingKey: "region-kbd-layouts", keywords: "keyboard layout language input source greek german variant xkb add remove reorder" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Keyboard Layouts", title: "Switch Layout Shortcut", settingKey: "region-kbd-shortcut", keywords: "keyboard layout switch shortcut alt shift super space caps lock xkb toggle language" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Time & Date", title: "24-Hour Time", settingKey: "region-24h", keywords: "24h 24 hour 12 hour am pm clock time format" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Time & Date", title: "Show Clock Seconds", settingKey: "region-seconds", keywords: "seconds clock minimal pill time" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Time & Date", title: "Date Format", settingKey: "region-date-format", keywords: "date format dmy mdy iso yyyy mm dd calendar" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Time & Date", title: "Timezone & NTP Sync", settingKey: "region-timezone", keywords: "timezone region ntp timedatectl clock" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Measurement Units", title: "Unit System (Metric / Imperial)", settingKey: "region-unit-system", keywords: "metric imperial units measurement system" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Measurement Units", title: "Temperature Unit (°C / °F)", settingKey: "region-temp-unit", keywords: "temperature celsius fahrenheit weather degrees" },
        { categoryId: "language-region", categoryLabel: "Language & Region", section: "Measurement Units", title: "Wind Speed Unit", settingKey: "region-wind-unit", keywords: "wind speed km/h m/s mph weather" }
    ]

    readonly property var searchResults: {
        const q = searchQuery.trim().toLowerCase();
        if (q.length === 0) {
            return [];
        }
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const matches = [];
        for (let i = 0; i < searchIndex.length; ++i) {
            const entry = searchIndex[i];
            const hay = (
                entry.title + " " + entry.categoryLabel + " " + entry.section + " " + entry.keywords
            ).toLowerCase();
            let allMatch = true;
            for (let t = 0; t < tokens.length; ++t) {
                if (hay.indexOf(tokens[t]) === -1) {
                    allMatch = false;
                    break;
                }
            }
            if (allMatch) {
                matches.push(entry);
            }
        }
        return matches;
    }

    readonly property var activeCategoryMeta: {
        for (let i = 0; i < categories.length; ++i) {
            if (categories[i].id === SettingsService.activeCategoryId) {
                return categories[i];
            }
        }
        return categories[0];
    }

    function activateSearchResult(entry) {
        if (!entry) {
            return;
        }
        searchInput.text = "";
        searchQuery = "";
        selectedSearchIndex = 0;
        rootFocusScope.forceActiveFocus();
        SettingsService.jumpToSetting(entry.categoryId, entry.settingKey);
    }

    function focusSearchBar() {
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    onSearchQueryChanged: selectedSearchIndex = 0

    onVisibleChanged: {
        if (visible) {
            searchInput.text = "";
            searchQuery = "";
            detailFlick.contentY = 0;
            Qt.callLater(() => rootFocusScope.forceActiveFocus());
        }
    }

    Component.onCompleted: {
        if (visible) {
            searchInput.text = "";
            searchQuery = "";
            detailFlick.contentY = 0;
            Qt.callLater(() => rootFocusScope.forceActiveFocus());
        }
    }

    Connections {
        target: SettingsService
        function onActiveCategoryIdChanged() {
            detailFlick.contentY = 0;
        }
    }

    // Outer translucent rounded macOS Sequoia window frame (native Hyprland blur shines through)
    Rectangle {
        id: windowShell
        anchors.fill: parent
        radius: 16
        color: "transparent"
        clip: true
        antialiasing: true

        FocusScope {
            id: rootFocusScope
            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                // Ctrl+F / Ctrl+K focuses the distinguished sidebar Search bar
                if ((event.modifiers & Qt.ControlModifier)
                    && (event.key === Qt.Key_F || event.key === Qt.Key_K)) {
                    settingsWin.focusSearchBar();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Escape) {
                    if (settingsWin.isSearching || searchInput.activeFocus) {
                        searchInput.text = "";
                        settingsWin.searchQuery = "";
                        rootFocusScope.forceActiveFocus();
                        event.accepted = true;
                    } else {
                        SettingsService.closeSettings();
                        event.accepted = true;
                    }
                    return;
                }
            }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // =============================================================
                // LEFT FROSTED SIDEBAR (width: 248)
                // =============================================================
                Rectangle {
                    id: sidebarPane
                    Layout.preferredWidth: 248
                    Layout.fillHeight: true
                    color: Qt.rgba(20 / 255.0, 20 / 255.0, 24 / 255.0, SettingsService.windowOpacity)

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.topMargin: 14
                        anchors.bottomMargin: 14
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Top Window Header: macOS close button + micro-title + quick opacity cue
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            Layout.rightMargin: 4
                            spacing: 10

                            // macOS-inspired close button (×)
                            Rectangle {
                                id: closeBtn
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                radius: 8
                                color: closeArea.pressed
                                    ? Qt.darker("#FF5F57", 1.15)
                                    : (closeArea.containsMouse ? "#FF5F57" : Qt.rgba(1, 1, 1, 0.16))
                                antialiasing: true

                                Behavior on color {
                                    ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                }

                                Shape {
                                    anchors.centerIn: parent
                                    width: 8
                                    height: 8
                                    opacity: closeArea.containsMouse ? 0.95 : 0.65
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: closeArea.containsMouse ? "#4D0000" : "#FFFFFF"
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap
                                        startX: 1.4; startY: 1.4
                                        PathLine { x: 6.6; y: 6.6 }
                                    }
                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: closeArea.containsMouse ? "#4D0000" : "#FFFFFF"
                                        strokeWidth: 1.5
                                        capStyle: ShapePath.RoundCap
                                        startX: 6.6; startY: 1.4
                                        PathLine { x: 1.4; y: 6.6 }
                                    }
                                }

                                MouseArea {
                                    id: closeArea
                                    anchors.fill: parent
                                    anchors.margins: -3
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: SettingsService.closeSettings()
                                }
                            }

                            SettingsGearIcon {
                                Layout.alignment: Qt.AlignVCenter
                                iconSize: 14
                                iconColor: Qt.rgba(1, 1, 1, 0.66)
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Reticle Settings"
                                color: Qt.rgba(1, 1, 1, 0.68)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                textFormat: Text.PlainText
                            }

                            // Compact quick opacity cue (click to cycle 70% / 86% / 96%)
                            Rectangle {
                                Layout.preferredWidth: opCueTxt.implicitWidth + 12
                                Layout.preferredHeight: 20
                                radius: 10
                                color: opCueArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07)
                                antialiasing: true

                                Text {
                                    id: opCueTxt
                                    anchors.centerIn: parent
                                    text: Math.round(SettingsService.windowOpacity * 100) + "%"
                                    color: opCueArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.52)
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                    font.features: ({ "tnum": 1 })
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: opCueArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const cur = SettingsService.windowOpacity;
                                        if (cur < 0.78) SettingsService.setWindowOpacity(0.86);
                                        else if (cur < 0.92) SettingsService.setWindowOpacity(0.96);
                                        else SettingsService.setWindowOpacity(0.72);
                                    }
                                }
                            }
                        }

                        // =====================================================
                        // 1ST DISTINGUISHED ENTRY: SEARCH SETTINGS PILL
                        // =====================================================
                        Rectangle {
                            id: searchPill
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            radius: 10
                            color: searchInput.activeFocus
                                ? Qt.rgba(1, 1, 1, 0.12)
                                : (searchHover.containsMouse ? Qt.rgba(1, 1, 1, 0.095) : Qt.rgba(1, 1, 1, 0.075))
                            border.width: (Theme.focusRingEnabled && searchInput.activeFocus) ? 1.5 : 1
                            border.color: searchInput.activeFocus
                                ? (Theme.focusRingEnabled ? Theme.focusRingColor : Theme.accentSurface(Theme.toggleActiveBlue, 0.75))
                                : Qt.rgba(1, 1, 1, 0.10)
                            antialiasing: true

                            Behavior on color {
                                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Theme.scaledDuration(140); easing.type: Easing.OutCubic }
                            }

                            MouseArea {
                                id: searchHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.IBeamCursor
                                onClicked: searchInput.forceActiveFocus()
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 8

                                // Crisp SF magnifying glass vector glyph
                                Shape {
                                    Layout.preferredWidth: 14
                                    Layout.preferredHeight: 14
                                    preferredRendererType: Shape.CurveRenderer
                                    antialiasing: true

                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: searchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.52)
                                        strokeWidth: 1.7
                                        PathAngleArc {
                                            centerX: 5.8; centerY: 5.8
                                            radiusX: 4.4; radiusY: 4.4
                                            startAngle: 0; sweepAngle: 360
                                        }
                                    }
                                    ShapePath {
                                        fillColor: "transparent"
                                        strokeColor: searchInput.activeFocus ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.52)
                                        strokeWidth: 1.8
                                        capStyle: ShapePath.RoundCap
                                        startX: 9.2; startY: 9.2
                                        PathLine { x: 12.6; y: 12.6 }
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchInput.text.length === 0
                                        text: "Search settings..."
                                        color: Qt.rgba(1, 1, 1, 0.42)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        textFormat: Text.PlainText
                                    }

                                    TextInput {
                                        id: searchInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: "#FFFFFF"
                                        selectionColor: Theme.accentSurface(Theme.toggleActiveBlue, 0.42)
                                        selectedTextColor: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 12
                                        clip: true

                                        onTextChanged: settingsWin.searchQuery = text

                                        Keys.onEscapePressed: event => {
                                            if (text.length > 0) {
                                                text = "";
                                                settingsWin.searchQuery = "";
                                            } else {
                                                rootFocusScope.forceActiveFocus();
                                            }
                                            event.accepted = true;
                                        }
                                        Keys.onDownPressed: event => {
                                            if (settingsWin.searchResults.length > 0) {
                                                settingsWin.selectedSearchIndex = (settingsWin.selectedSearchIndex + 1) % settingsWin.searchResults.length;
                                            }
                                            event.accepted = true;
                                        }
                                        Keys.onUpPressed: event => {
                                            if (settingsWin.searchResults.length > 0) {
                                                settingsWin.selectedSearchIndex = (settingsWin.selectedSearchIndex - 1 + settingsWin.searchResults.length) % settingsWin.searchResults.length;
                                            }
                                            event.accepted = true;
                                        }
                                        Keys.onReturnPressed: event => {
                                            if (settingsWin.searchResults.length > 0) {
                                                const idx = Math.max(0, Math.min(settingsWin.searchResults.length - 1, settingsWin.selectedSearchIndex));
                                                settingsWin.activateSearchResult(settingsWin.searchResults[idx]);
                                            }
                                            event.accepted = true;
                                        }
                                        Keys.onEnterPressed: event => {
                                            if (settingsWin.searchResults.length > 0) {
                                                const idx = Math.max(0, Math.min(settingsWin.searchResults.length - 1, settingsWin.selectedSearchIndex));
                                                settingsWin.activateSearchResult(settingsWin.searchResults[idx]);
                                            }
                                            event.accepted = true;
                                        }
                                    }
                                }

                                // Clear search × button
                                Rectangle {
                                    visible: searchInput.text.length > 0
                                    Layout.preferredWidth: 16
                                    Layout.preferredHeight: 16
                                    radius: 8
                                    color: clearSearchArea.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.14)
                                    antialiasing: true

                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"
                                        color: "#FFFFFF"
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        textFormat: Text.PlainText
                                    }

                                    MouseArea {
                                        id: clearSearchArea
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            searchInput.text = "";
                                            settingsWin.searchQuery = "";
                                            rootFocusScope.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Clean divider separating Search from Category List
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            Layout.rightMargin: 4
                            Layout.preferredHeight: 1
                            color: Qt.rgba(1, 1, 1, 0.08)
                        }

                        // =====================================================
                        // SIDEBAR CATEGORY LIST OR LIVE SEARCH RESULTS
                        // =====================================================
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            // Normal Category List (grouped into mainstream sections)
                            ListView {
                                id: categoryList
                                visible: !settingsWin.isSearching
                                anchors.fill: parent
                                spacing: 2
                                boundsBehavior: Flickable.StopAtBounds
                                model: settingsWin.categories

                                section.property: "group"
                                section.criteria: ViewSection.FullString
                                section.delegate: Item {
                                    required property string section
                                    width: categoryList.width
                                    height: 26

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 8
                                        anchors.bottomMargin: 4
                                        text: parent.section
                                        color: Qt.rgba(1, 1, 1, 0.38)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.7
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                    }
                                }

                                delegate: Rectangle {
                                    id: catRow
                                    required property var modelData
                                    readonly property bool isActive: SettingsService.activeCategoryId === modelData.id
                                    readonly property string wifiSubtitle: {
                                        if (modelData.id !== "wifi") return "";
                                        if (!NetworkService.wifiEnabled) return "Off";
                                        return NetworkService.wifiConnected ? NetworkService.wifiSsid : "Not Connected";
                                    }

                                    width: categoryList.width
                                    height: wifiSubtitle.length > 0 ? 44 : 38
                                    radius: 9
                                    color: isActive
                                        ? Theme.toggleActiveBlue
                                        : (catArea.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent")
                                    antialiasing: true

                                    Behavior on color {
                                        ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        SettingsCategoryIcon {
                                            kind: catRow.modelData.icon
                                            badgeSize: 24
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: catRow.modelData.label
                                                color: catRow.isActive ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.90)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 13
                                                font.weight: catRow.isActive ? Font.DemiBold : Font.Medium
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }

                                            Text {
                                                visible: catRow.wifiSubtitle.length > 0
                                                Layout.fillWidth: true
                                                text: catRow.wifiSubtitle
                                                color: catRow.isActive ? Qt.rgba(1, 1, 1, 0.80) : Qt.rgba(1, 1, 1, 0.45)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }

                                        // Subtle external-launch arrow badge for Bluetooth
                                        Text {
                                            visible: catRow.modelData.external === true
                                            text: "↗"
                                            color: catRow.isActive ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.42)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            textFormat: Text.PlainText
                                        }
                                    }

                                    MouseArea {
                                        id: catArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: SettingsService.selectCategory(catRow.modelData.id)
                                    }
                                }
                            }

                            // Instant Live Search Results List
                            ListView {
                                id: searchResultList
                                visible: settingsWin.isSearching && settingsWin.searchResults.length > 0
                                anchors.fill: parent
                                spacing: 4
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: settingsWin.searchResults

                                delegate: Rectangle {
                                    id: srRow
                                    required property var modelData
                                    required property int index
                                    readonly property bool selected: index === settingsWin.selectedSearchIndex || srArea.containsMouse

                                    width: searchResultList.width
                                    height: 46
                                    radius: 9
                                    color: selected ? Theme.toggleActiveBlue : Qt.rgba(1, 1, 1, 0.04)
                                    antialiasing: true

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 10
                                        spacing: 9

                                        SettingsCategoryIcon {
                                            kind: srRow.modelData.categoryId
                                            badgeSize: 22
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 1

                                            Text {
                                                Layout.fillWidth: true
                                                text: srRow.modelData.title
                                                color: "#FFFFFF"
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }

                                            Text {
                                                Layout.fillWidth: true
                                                text: srRow.modelData.categoryLabel + " › " + srRow.modelData.section
                                                color: srRow.selected ? Qt.rgba(1, 1, 1, 0.82) : Qt.rgba(1, 1, 1, 0.48)
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                                textFormat: Text.PlainText
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: srArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: settingsWin.selectedSearchIndex = srRow.index
                                        onClicked: settingsWin.activateSearchResult(srRow.modelData)
                                    }
                                }
                            }

                            // Quiet no-results state
                            Text {
                                visible: settingsWin.isSearching && settingsWin.searchResults.length === 0
                                anchors.top: parent.top
                                anchors.topMargin: 24
                                anchors.left: parent.left
                                anchors.right: parent.right
                                horizontalAlignment: Text.AlignHCenter
                                text: "No matching settings"
                                color: Qt.rgba(1, 1, 1, 0.42)
                                font.family: Theme.fontFamily
                                font.pixelSize: 12
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }

                // Crisp 1px vertical hairline divider between sidebar & content pane
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: Qt.rgba(1, 1, 1, 0.09)
                }

                // =============================================================
                // RIGHT DETAIL PANE
                // =============================================================
                Rectangle {
                    id: detailPane
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: Qt.rgba(
                        10 / 255.0,
                        10 / 255.0,
                        14 / 255.0,
                        Math.min(0.96, SettingsService.windowOpacity + 0.06)
                    )

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Sticky macOS Sequoia category header bar
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 54

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 24
                                anchors.rightMargin: 24
                                spacing: 11

                                SettingsCategoryIcon {
                                    kind: settingsWin.activeCategoryMeta.icon
                                    badgeSize: 24
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: settingsWin.activeCategoryMeta.title
                                    color: "#FFFFFF"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: Qt.rgba(1, 1, 1, 0.07)
                            }
                        }

                        // Prominent high-contrast 10-second Shell UI Scale safety confirmation banner
                        Rectangle {
                            id: scaleConfirmBanner
                            visible: SettingsService.scaleConfirmPending
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.topMargin: 16
                            Layout.preferredHeight: visible ? (bannerCol.implicitHeight + 22) : 0
                            radius: 12
                            color: Qt.rgba(10 / 255.0, 132 / 255.0, 255 / 255.0, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(10 / 255.0, 132 / 255.0, 255 / 255.0, 0.44)
                            clip: true
                            antialiasing: true

                            ColumnLayout {
                                id: bannerCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    SettingsCategoryIcon {
                                        kind: "display"
                                        badgeSize: 26
                                        customColor: Theme.toggleActiveBlue
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Text {
                                            Layout.fillWidth: true
                                            text: "Keep " + Math.round(SettingsService.activeUiScale * 100) + "% Shell Scale?"
                                            color: "#FFFFFF"
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            font.features: ({ "tnum": 1 })
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: SettingsService.scaleReloadInProgress
                                                ? "Reverting to " + Math.round(SettingsService.lastConfirmedScale * 100) + "%..."
                                                : ("Reverting in " + SettingsService.scaleConfirmSecondsLeft + "s...")
                                            color: Qt.rgba(1, 1, 1, 0.76)
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            font.features: ({ "tnum": 1 })
                                            elide: Text.ElideRight
                                            textFormat: Text.PlainText
                                        }
                                    }

                                    RowLayout {
                                        visible: scaleConfirmBanner.width >= 440
                                        spacing: 8

                                        SettingsPillButton {
                                            label: "Revert Now"
                                            onTriggered: SettingsService.revertPendingUiScale(true)
                                        }

                                        SettingsPillButton {
                                            label: "Keep Scale"
                                            primary: true
                                            onTriggered: SettingsService.confirmPendingUiScale()
                                        }
                                    }
                                }

                                RowLayout {
                                    visible: scaleConfirmBanner.width < 440
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Item { Layout.fillWidth: true }

                                    SettingsPillButton {
                                        label: "Revert Now"
                                        onTriggered: SettingsService.revertPendingUiScale(true)
                                    }

                                    SettingsPillButton {
                                        label: "Keep Scale"
                                        primary: true
                                        onTriggered: SettingsService.confirmPendingUiScale()
                                    }
                                }
                            }

                            // Smooth live countdown progress bar along bottom edge
                            Rectangle {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                height: 2
                                width: Math.max(0, Math.round(parent.width * SettingsService.scaleConfirmProgress))
                                color: Theme.toggleActiveBlue
                                opacity: 0.90

                                Behavior on width {
                                    NumberAnimation { duration: 190; easing.type: Easing.Linear }
                                }
                            }
                        }

                        // Scrollable frosted content area (generous 24px margins, max readable width 680px centered)
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true

                            Flickable {
                                id: detailFlick
                                anchors.fill: parent
                                contentWidth: width
                                contentHeight: Math.max(height, pageContainer.implicitHeight + 48)
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: !(pageLoader.item && pageLoader.item["draggingBoardItem"] === true)
                                clip: true

                                Item {
                                    id: pageContainer
                                    readonly property bool widePage: SettingsService.activeCategoryId === "islands"
                                    x: widePage ? 20 : Math.max(24, Math.round((detailFlick.width - width) * 0.5))
                                    y: widePage ? 18 : 24
                                    width: widePage
                                        ? Math.max(360, detailFlick.width - 40)
                                        : Math.min(680, Math.max(200, detailFlick.width - 48))
                                    implicitHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
                                    height: implicitHeight

                                    Loader {
                                        id: pageLoader
                                        width: parent.width
                                        active: settingsWin.visible
                                        asynchronous: false
                                        sourceComponent: {
                                            switch (SettingsService.activeCategoryId) {
                                            case "wifi": return wifiPageComp;
                                            case "bluetooth": return bluetoothPageComp;
                                            case "islands": return islandsPageComp;
                                            case "appearance": return appearancePageComp;
                                            case "displays":
                                            case "display": return displaysPageComp;
                                            case "accessibility": return accessibilityPageComp;
                                            case "input": return inputPageComp;
                                            case "tablet-stylus": return tabletStylusPageComp;
                                            case "audio-defaults":
                                            case "default-apps": return audioDefaultsPageComp;
                                            case "power": return powerPageComp;
                                            case "app-shortcuts": return appShortcutsPageComp;
                                            case "keybinds": return keybindsPageComp;
                                            case "language-region": return languageRegionPageComp;
                                            default: return systemAboutPageComp;
                                            }
                                        }

                                        onLoaded: {
                                            if (item && item.hasOwnProperty("overlayHost")) {
                                                item.overlayHost = windowOverlayHost;
                                            }
                                            if (item && item.hasOwnProperty("hostWindowRef")) {
                                                item.hostWindowRef = settingsWin;
                                            }
                                        }
                                    }
                                }
                            }

                            // Clean custom thin macOS overlay scrollbar
                            Rectangle {
                                visible: detailFlick.contentHeight > detailFlick.height + 2
                                anchors.right: parent.right
                                anchors.rightMargin: 5
                                width: 4
                                radius: 2
                                y: Math.max(4, Math.round(detailFlick.visibleArea.yPosition * (detailFlick.height - 8)) + 4)
                                height: Math.max(30, Math.round(detailFlick.visibleArea.heightRatio * (detailFlick.height - 8)))
                                color: Qt.rgba(1, 1, 1, 0.24)
                                antialiasing: true
                            }
                        }
                    }
                }
            }
        }

        // Top-level overlay host for custom frosted dropdown menus (zero Wayland popups)
        Item {
            id: windowOverlayHost
            anchors.fill: parent
            z: 500
        }

        // Crisp 1px rgba(255,255,255,0.12) outer specular window border
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
            z: 999
            antialiasing: true
        }
    }

    // Category page templates (loaded strictly while window is open)
    Component { id: aboutPageComp; AboutPage {} }
    Component { id: systemAboutPageComp; SystemAboutPage {} }
    Component { id: wifiPageComp; WifiPage {} }
    Component { id: bluetoothPageComp; BluetoothPage {} }
    Component { id: islandsPageComp; IslandsPage {} }
    Component { id: appearancePageComp; AppearancePage {} }
    Component { id: displaysPageComp; DisplaysPage {} }
    Component { id: accessibilityPageComp; AccessibilityPage {} }
    Component { id: inputPageComp; InputPage {} }
    Component { id: tabletStylusPageComp; TabletStylusPage {} }
    Component { id: audioDefaultsPageComp; AudioDefaultsPage {} }
    Component { id: powerPageComp; PowerPage {} }
    Component { id: defaultAppsPageComp; DefaultAppsPage {} }
    Component { id: appShortcutsPageComp; AppShortcutsPage {} }
    Component { id: keybindsPageComp; KeybindsPage {} }
    Component { id: languageRegionPageComp; LanguageRegionPage {} }
}
