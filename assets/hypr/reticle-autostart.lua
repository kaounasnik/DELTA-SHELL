-- Reticle Shell — Canonical Hyprland 0.57.2+ Lua Session Autostart (Phase 9 Batch 2)
-- Deployed to ~/.config/hypr/reticle-autostart.lua via scripts/reticle-sync-configs
-- Loaded from ~/.config/hypr/hyprland.lua via require("reticle-autostart")

local home = os.getenv("HOME") or ""
local launchScript = home .. "/.local/bin/reticle-shell-launch"
local envVars = "WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE QT_QPA_PLATFORM QT_QPA_PLATFORMTHEME ELECTRON_OZONE_PLATFORM_HINT"

hl.on("hyprland.start", function()
    -- Propagate Wayland/Hyprland and dark-theme session environment immediately for portals, Dolphin, GTK/Qt apps, and PipeWire
    hl.exec_cmd("dbus-update-activation-environment --systemd " .. envVars)
    hl.exec_cmd("systemctl --user import-environment " .. envVars)

    -- Launch Reticle Shell cleanly (ensures wallpaper daemon, cliphist, hypridle, and qs -c reticle without duplicates)
    hl.exec_cmd(launchScript)
end)
