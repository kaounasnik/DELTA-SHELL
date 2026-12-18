-- Managed by Reticle Theme Engine
-- Canonical Reticle dark-theme session environment (persists across greetd / non-UWSM logins)
local function _reticle_path_exists(path)
    if type(io) ~= "table" or type(io.open) ~= "function" then
        return false
    end
    local ok, fh = pcall(io.open, path, "r")
    if ok and fh then
        fh:close()
        return true
    end
    return false
end

local _qtPlatformTheme = _reticle_path_exists("/usr/lib/qt6/plugins/platformthemes/libKDEPlasmaPlatformTheme6.so")
    and "kde"
    or (_reticle_path_exists("/usr/lib/qt6/plugins/platformthemes/libqt6ct.so") and "qt6ct" or "qt6ct")

hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", _qtPlatformTheme)
hl.env("QS_NO_RELOAD_POPUP", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

hl.config({
    general = {
        resize_on_border = false,
        col = {
            active_border = {
                colors = { "rgba(99bff5ff)", "rgba(96bff8ff)" },
                angle = 45,
            },
            inactive_border = "rgba(4b4e5866)",
        },
    },
    decoration = {
        blur = {
            enabled = true,
            size = 5,
            passes = 2,
            new_optimizations = true,
        },
    },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        background_color = "rgb(000000)",
    },
})

-- Reticle Shell Quickshell layer rules:
-- Disable compositor animations on QML-animated surfaces so Hyprland never fights QML GPU transforms,
-- and use Hyprland's hardware compositor blur (2 passes + new_optimizations) for obsidian glass overlays.
local reticleGlassLayers = {
    { name = "reticle-layer-control-center",     ns = "^reticle-control-center$",     ignore_alpha = 0.2 },
    { name = "reticle-layer-launcher",           ns = "^reticle-launcher$",           ignore_alpha = 0.2 },
    { name = "reticle-layer-wallpaper-carousel", ns = "^reticle-wallpaper-carousel$", ignore_alpha = 0.2 },
    { name = "reticle-layer-clipboard",          ns = "^reticle-clipboard$",          ignore_alpha = 0.2 },
    { name = "reticle-layer-screenshot-hud",     ns = "^reticle-screenshot-hud$",     ignore_alpha = 0.2 },
    { name = "reticle-layer-screenshot-preview", ns = "^reticle-screenshot-preview$", ignore_alpha = 0.2 },
    { name = "reticle-layer-emoji",              ns = "^reticle-emoji$",              ignore_alpha = 0.2 },
    { name = "reticle-layer-touch-osk",          ns = "^reticle-touch-osk$",          ignore_alpha = 0.2 },
    { name = "reticle-layer-power-overlay",      ns = "^reticle-power-overlay$",      ignore_alpha = 0.0 },
    { name = "reticle-layer-polkit-prompt",      ns = "^reticle-polkit-prompt$",      ignore_alpha = 0.0 },
}

for _, rule in ipairs(reticleGlassLayers) do
    hl.layer_rule({
        name = rule.name,
        match = { namespace = rule.ns },
        blur = true,
        ignore_alpha = rule.ignore_alpha,
        no_anim = true,
    })
end

local reticleOpaqueLayers = {
    { name = "reticle-layer-island",             ns = "^reticle-island$" },
    { name = "reticle-layer-brightness-overlay", ns = "^reticle-brightness-overlay$" },
    { name = "reticle-layer-screensaver",        ns = "^reticle-screensaver$" },
    { name = "reticle-layer-wallpaper",          ns = "^reticle-wallpaper$" },
    { name = "reticle-layer-home-pill",          ns = "^reticle-home-pill$" },
}

for _, rule in ipairs(reticleOpaqueLayers) do
    hl.layer_rule({
        name = rule.name,
        match = { namespace = rule.ns },
        blur = false,
        no_anim = true,
    })
end

-- Source live wallpaper/mode border accent snippet written by theme_apply.py
pcall(require, "reticle-theme-colors")
