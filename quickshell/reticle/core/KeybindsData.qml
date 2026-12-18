pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: kbData

    readonly property string configPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/.config/hypr/reticle-binds.lua") : "~/.config/hypr/reticle-binds.lua";
    }

    readonly property string legacyConfPath: {
        const home = Quickshell.env("HOME") || "";
        return home.length > 0 ? (home + "/.config/hypr/reticle-binds.conf") : "~/.config/hypr/reticle-binds.conf";
    }

    readonly property var categories: [
        { id: "all", label: "All" },
        { id: "shell", label: "Shell & Overlays" },
        { id: "workspaces", label: "Workspaces" },
        { id: "windows", label: "Window Management" },
        { id: "apps", label: "Applications" },
        { id: "media", label: "Capture & Media" }
    ]

    readonly property var entries: [
        // =====================================================================
        // SHELL & OVERLAYS
        // =====================================================================
        {
            id: "kb-controlcenter",
            category: "shell",
            title: "Control Center",
            description: "Tap and release Super alone to open the frosted Control Center shade and Home dashboard.",
            combos: [["Super (Tap)"]],
            keywords: "control panel shade quick toggles home super tap release"
        },
        {
            id: "kb-launcher",
            category: "shell",
            title: "Application Launcher",
            description: "Open the Reticle Pill Launcher to search apps or prefix '>' for Hot Settings.",
            combos: [["Super", "Space"]],
            keywords: "launcher apps search hot settings spotlight"
        },
        {
            id: "kb-clipboard",
            category: "shell",
            title: "Clipboard History",
            description: "Open the searchable clipboard history manager with pinned entries and image thumbnails.",
            combos: [["Super", "V"]],
            keywords: "clipboard cliphist paste history pin copy"
        },
        {
            id: "kb-emoji",
            category: "shell",
            title: "Emoji Picker",
            description: "Open the instant emoji quick-picker and copy the selected emoji directly to your clipboard.",
            combos: [["Super", "."]],
            keywords: "emoji period picker symbols unicode"
        },
        {
            id: "kb-lock",
            category: "shell",
            title: "Lock Screen",
            description: "Engage the native Wayland session lock screen immediately.",
            combos: [["Super", "L"]],
            keywords: "lock screen security pam session"
        },
        {
            id: "kb-power",
            category: "shell",
            title: "Power Options",
            description: "Open the session power overlay to lock, suspend, reboot, or shut down.",
            combos: [["Ctrl", "Alt", "Delete"]],
            keywords: "power menu shutdown reboot suspend logout"
        },
        {
            id: "kb-reload-shell",
            category: "shell",
            title: "Restart Reticle Shell",
            description: "Cleanly reload Quickshell via reticle-shell-launch while preserving your active UI scale.",
            combos: [["Ctrl", "Super", "Alt", "R"]],
            keywords: "restart reload shell quickshell refresh"
        },
        {
            id: "kb-kill-shell",
            category: "shell",
            title: "Kill Reticle Shell",
            description: "Immediately terminate the running Quickshell process (pkill -x qs).",
            combos: [["Ctrl", "Super", "Shift", "R"]],
            keywords: "kill stop quit terminate quickshell"
        },

        // =====================================================================
        // WORKSPACES
        // =====================================================================
        {
            id: "kb-ws-goto",
            category: "workspaces",
            title: "Switch to Workspace 1–10",
            description: "Jump directly to workspaces 1 through 10 (key 0 selects workspace 10).",
            combos: [["Super", "1..9 / 0"]],
            keywords: "workspace switch desktop number goto"
        },
        {
            id: "kb-ws-move",
            category: "workspaces",
            title: "Move Window to Workspace 1–10",
            description: "Send the active window to workspaces 1 through 10 and follow it.",
            combos: [["Super", "Alt", "1..9 / 0"]],
            keywords: "move window workspace number send"
        },
        {
            id: "kb-ws-next",
            category: "workspaces",
            title: "Next Workspace",
            description: "Step forward to the next workspace (including empty workspaces beyond persistent ones).",
            combos: [["Super", "Scroll ↓"], ["Ctrl", "Super", "→"], ["Super", "PgDn"]],
            keywords: "workspace next scroll mouse_down page_down right"
        },
        {
            id: "kb-ws-prev",
            category: "workspaces",
            title: "Previous Workspace",
            description: "Step backward to the previous workspace smoothly across your workspace strip.",
            combos: [["Super", "Scroll ↑"], ["Ctrl", "Super", "←"], ["Super", "PgUp"]],
            keywords: "workspace previous scroll mouse_up page_up left"
        },
        {
            id: "kb-ws-move-next",
            category: "workspaces",
            title: "Move Window to Next Workspace",
            description: "Carry the active window one workspace forward.",
            combos: [["Super", "Alt", "Scroll ↓"], ["Super", "Alt", "PgDn"], ["Ctrl", "Super", "Shift", "→"]],
            keywords: "move window next workspace scroll page_down"
        },
        {
            id: "kb-ws-move-prev",
            category: "workspaces",
            title: "Move Window to Previous Workspace",
            description: "Carry the active window one workspace backward.",
            combos: [["Super", "Alt", "Scroll ↑"], ["Super", "Alt", "PgUp"], ["Ctrl", "Super", "Shift", "←"]],
            keywords: "move window previous workspace scroll page_up"
        },
        {
            id: "kb-ws-scratchpad",
            category: "workspaces",
            title: "Toggle Special Scratchpad",
            description: "Show or hide the Special Scratchpad workspace (magic), matching the 4-finger swipe up gesture.",
            combos: [["Super", "S"]],
            keywords: "scratchpad special workspace magic overlay toggle"
        },

        // =====================================================================
        // WINDOW MANAGEMENT
        // =====================================================================
        {
            id: "kb-cycle-next",
            category: "windows",
            title: "Next Window",
            description: "Cycle focus forward through windows on the current workspace.",
            combos: [["Alt", "Tab"]],
            keywords: "switch window cycle next focus"
        },
        {
            id: "kb-cycle-prev",
            category: "windows",
            title: "Previous Window",
            description: "Cycle focus backward through windows on the current workspace.",
            combos: [["Shift", "Alt", "Tab"]],
            keywords: "switch window cycle previous back"
        },
        {
            id: "kb-focus-dir",
            category: "windows",
            title: "Focus Window in Direction",
            description: "Move keyboard focus to the neighboring window left, right, up, or down.",
            combos: [["Super", "← / → / ↑ / ↓"]],
            keywords: "focus direction arrow left right up down"
        },
        {
            id: "kb-move-dir",
            category: "windows",
            title: "Move Window in Direction",
            description: "Reposition or swap the active window in the chosen tiled direction.",
            combos: [["Super", "Shift", "← / → / ↑ / ↓"]],
            keywords: "move window swap direction arrows"
        },
        {
            id: "kb-split-left",
            category: "windows",
            title: "Move Split Left",
            description: "Shrink the active window width or shift its split divider to the left.",
            combos: [["Super", "-"], ["Super", "Alt", "←"]],
            keywords: "split resize left minus shrink width"
        },
        {
            id: "kb-split-right",
            category: "windows",
            title: "Move Split Right",
            description: "Expand the active window width or shift its split divider to the right.",
            combos: [["Super", "="], ["Super", "Alt", "→"]],
            keywords: "split resize right equal grow width"
        },
        {
            id: "kb-split-up",
            category: "windows",
            title: "Move Split Up",
            description: "Shrink the active window height or nudge its vertical split upward.",
            combos: [["Super", "Shift", "-"], ["Super", "Alt", "↑"]],
            keywords: "split resize up minus height"
        },
        {
            id: "kb-split-down",
            category: "windows",
            title: "Move Split Down",
            description: "Expand the active window height or nudge its vertical split downward.",
            combos: [["Super", "Shift", "="], ["Super", "Alt", "↓"]],
            keywords: "split resize down equal height"
        },
        {
            id: "kb-drag-move",
            category: "windows",
            title: "Move Window (Drag)",
            description: "Drag any window freely with the mouse using Super + LMB or the Super + Z + LMB hold chord.",
            combos: [["Super", "LMB"], ["Super", "Z", "LMB"]],
            keywords: "drag move mouse lmb z chord"
        },
        {
            id: "kb-drag-resize",
            category: "windows",
            title: "Resize Window (Drag)",
            description: "Resize any window smoothly with the mouse using Super + RMB or the Super + X + LMB hold chord.",
            combos: [["Super", "RMB"], ["Super", "X", "LMB"]],
            keywords: "drag resize mouse rmb x chord"
        },
        {
            id: "kb-center",
            category: "windows",
            title: "Center Floating Window",
            description: "Snap the active floating window cleanly to the exact center of the monitor.",
            combos: [["Ctrl", "Super", "\\"]],
            keywords: "center window backslash float"
        },
        {
            id: "kb-center-55-70",
            category: "windows",
            title: "Resize 55% × 70% & Center",
            description: "Float the active window if tiled, size it to 55% × 70% of the screen, and center it.",
            combos: [["Ctrl", "Super", "Alt", "\\"]],
            keywords: "resize 55 70 center float preset backslash"
        },
        {
            id: "kb-pip",
            category: "windows",
            title: "Picture-in-Picture Mode",
            description: "Toggle floating, pinned 16:9 PiP at 28% size in the bottom-right corner across all workspaces.",
            combos: [["Super", "Alt", "\\"]],
            keywords: "pip picture in picture pin float corner video backslash"
        },
        {
            id: "kb-fullscreen",
            category: "windows",
            title: "Toggle Fullscreen",
            description: "Expand the active window to true edge-to-edge fullscreen (hiding top bar).",
            combos: [["Super", "F"]],
            keywords: "fullscreen full screen"
        },
        {
            id: "kb-maximise",
            category: "windows",
            title: "Toggle Maximised",
            description: "Fill the workspace area while keeping the Reticle Dynamic Island top bar visible.",
            combos: [["Super", "Alt", "F"]],
            keywords: "maximise maximize monocle fullscreen 1"
        },
        {
            id: "kb-float",
            category: "windows",
            title: "Toggle Floating",
            description: "Switch the active window between tiled and floating modes.",
            combos: [["Super", "Alt", "Space"]],
            keywords: "float floating tile toggle"
        },
        {
            id: "kb-close",
            category: "windows",
            title: "Close Window",
            description: "Gracefully close the currently focused window.",
            combos: [["Super", "Q"]],
            keywords: "close quit killactive window"
        },

        // =====================================================================
        // APPLICATIONS
        // =====================================================================
        {
            id: "kb-app-terminal",
            category: "apps",
            title: "Terminal",
            description: "Launch your configured default terminal (defaults to foot / kitty).",
            combos: [["Super", "T"]],
            keywords: "terminal foot kitty alacritty console shell"
        },
        {
            id: "kb-app-browser",
            category: "apps",
            title: "Web Browser",
            description: "Launch your configured default web browser (defaults to Firefox).",
            combos: [["Super", "W"]],
            keywords: "browser firefox web internet"
        },
        {
            id: "kb-app-editor",
            category: "apps",
            title: "Code Editor",
            description: "Launch your configured default code or text editor (defaults to Codium / installed editor).",
            combos: [["Super", "C"]],
            keywords: "editor codium vscode code ide"
        },
        {
            id: "kb-app-files",
            category: "apps",
            title: "File Explorer",
            description: "Launch your configured default file manager (Thunar / Dolphin / Nautilus).",
            combos: [["Super", "E"]],
            keywords: "files explorer manager thunar dolphin nautilus"
        },
        {
            id: "kb-app-spotify",
            category: "apps",
            title: "Spotify",
            description: "Open Spotify music player.",
            combos: [["Super", "M"]],
            keywords: "spotify music player streaming"
        },
        {
            id: "kb-app-audio",
            category: "apps",
            title: "Audio Settings",
            description: "Open PipeWire volume mixer and routing controls (pwvucontrol).",
            combos: [["Ctrl", "Alt", "V"]],
            keywords: "audio sound mixer pwvucontrol pipewire volume"
        },
        {
            id: "kb-app-obsidian",
            category: "apps",
            title: "Obsidian",
            description: "Open Obsidian knowledge base and Markdown notes.",
            combos: [["Super", "O"]],
            keywords: "obsidian notes markdown vault"
        },

        // =====================================================================
        // CAPTURE & MEDIA
        // =====================================================================
        {
            id: "kb-screenshot-hud",
            category: "media",
            title: "Screenshot HUD",
            description: "Open the Reticle Screenshot HUD to choose Region, Window, or Fullscreen capture.",
            combos: [["Print"]],
            keywords: "screenshot print screen capture hud"
        },
        {
            id: "kb-screenshot-region",
            category: "media",
            title: "Region Screenshot",
            description: "Immediately start interactive region selection and copy/save with preview.",
            combos: [["Super", "Shift", "S"]],
            keywords: "screenshot region snip area capture"
        },
        {
            id: "kb-colorpicker",
            category: "media",
            title: "Colour Picker",
            description: "Pick any pixel color on screen with hyprpicker and copy its hex code to clipboard.",
            combos: [["Super", "Shift", "C"]],
            keywords: "color colour picker hex hyprpicker eyedropper"
        },
        {
            id: "kb-media-play",
            category: "media",
            title: "Play / Pause Media",
            description: "Toggle playback on the active MPRIS media player (works even while locked).",
            combos: [["Ctrl", "Super", "Space"]],
            keywords: "play pause media playerctl music"
        },
        {
            id: "kb-media-next",
            category: "media",
            title: "Next Track",
            description: "Skip forward to the next track via playerctl.",
            combos: [["Ctrl", "Super", "="]],
            keywords: "next track skip media equal"
        },
        {
            id: "kb-media-prev",
            category: "media",
            title: "Previous Track",
            description: "Return to the previous track via playerctl.",
            combos: [["Ctrl", "Super", "-"]],
            keywords: "previous track back media minus"
        },
        {
            id: "kb-media-stop",
            category: "media",
            title: "Stop Playback",
            description: "Stop active media playback completely via playerctl.",
            combos: [["Ctrl", "Super", "Backspace"]],
            keywords: "stop media playback backspace"
        },
        {
            id: "kb-audio-mute",
            category: "media",
            title: "Mute Volume",
            description: "Toggle mute on the default PipeWire audio output sink.",
            combos: [["Super", "Shift", "M"]],
            keywords: "mute audio volume sink wpctl silence"
        }
    ]

    function categoryLabel(catId) {
        for (let i = 0; i < categories.length; ++i) {
            if (categories[i].id === catId) {
                return categories[i].label;
            }
        }
        return "Shortcuts";
    }

    function openConfigFile() {
        // Prefer active Lua module on Hyprland 0.57.2+ Lua setups, fall back to .conf
        Quickshell.execDetached([
            "sh", "-c",
            "if [ -f \"$HOME/.config/hypr/hyprland.lua\" ] && [ -f \"$HOME/.config/hypr/reticle-binds.lua\" ]; then target=\"$HOME/.config/hypr/reticle-binds.lua\"; else target=\"$HOME/.config/hypr/reticle-binds.conf\"; fi; xdg-open \"$target\" </dev/null >/dev/null 2>&1 || true"
        ]);
    }
}
