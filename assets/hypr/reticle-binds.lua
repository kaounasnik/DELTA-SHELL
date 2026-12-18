-- Reticle Shell — Managed Hyprland Keybinds (Phase 8 Batch 2)
-- Active Lua module loaded at the end of ~/.config/hypr/hyprland.lua
-- Safely unbinds colliding defaults before registering the canonical Reticle keymap.

local function safe_unbind(combo)
    pcall(hl.unbind, combo)
end

-- Physical number-row keycodes so workspace binds work on US, Greek, AZERTY, etc.
-- Digit d -> evdev keycode: 1..9 => 10..18, 0 => 19
local function digitCode(d)
    return "code:" .. (d == 0 and 19 or (9 + d))
end

local home = os.getenv("HOME") or ""
local binDir = home .. "/.local/bin"

-- =============================================================================
-- 0. LAYER BLUR RULE FOR BUILT-IN EMOJI PICKER OVERLAY
-- =============================================================================
hl.layer_rule({
    name = "reticle-emoji-blur",
    match = { namespace = "^reticle-emoji$" },
    blur = true,
    ignore_alpha = 0.2,
    no_anim = true,
})

hl.layer_rule({
    name = "reticle-stylus-menu-blur",
    match = { namespace = "^reticle-stylus-menu$" },
    blur = true,
    ignore_alpha = 0.2,
    no_anim = true,
})

-- =============================================================================
-- 1. UNBIND COLLIDING DEFAULTS FROM EARLIER CONFIGS
-- =============================================================================
local colliding = {
    -- Shell & Overlays
    "Super_L",
    "SUPER + space",
    "SUPER + Space",
    "SUPER + V",
    "SUPER + period",
    "SUPER + L",
    "CONTROL + ALT + Delete",
    "CONTROL + SUPER + ALT + R",
    "CONTROL + SUPER + SHIFT + R",
    -- Workspaces
    "SUPER + mouse_down",
    "SUPER + mouse_up",
    "SUPER + Page_Down",
    "SUPER + Page_Up",
    "SUPER + ALT + mouse_down",
    "SUPER + ALT + mouse_up",
    "SUPER + ALT + Page_Down",
    "SUPER + ALT + Page_Up",
    "SUPER + CONTROL + Right",
    "SUPER + CONTROL + Left",
    "CONTROL + SUPER + Right",
    "CONTROL + SUPER + Left",
    "SUPER + CONTROL + SHIFT + Right",
    "SUPER + CONTROL + SHIFT + Left",
    "CONTROL + SUPER + SHIFT + Right",
    "CONTROL + SUPER + SHIFT + Left",
    "SUPER + S",
    -- Window focus, movement, splits & modes
    "ALT + Tab",
    "SHIFT + ALT + Tab",
    "SUPER + Left",
    "SUPER + Right",
    "SUPER + Up",
    "SUPER + Down",
    "SUPER + SHIFT + Left",
    "SUPER + SHIFT + Right",
    "SUPER + SHIFT + Up",
    "SUPER + SHIFT + Down",
    "SUPER + Minus",
    "SUPER + minus",
    "SUPER + Equal",
    "SUPER + equal",
    "SUPER + SHIFT + Minus",
    "SUPER + SHIFT + minus",
    "SUPER + SHIFT + Equal",
    "SUPER + SHIFT + equal",
    "SUPER + ALT + Left",
    "SUPER + ALT + Right",
    "SUPER + ALT + Up",
    "SUPER + ALT + Down",
    "SUPER + mouse:272",
    "SUPER + mouse:273",
    "SUPER + Z",
    "SUPER + X",
    "CONTROL + SUPER + backslash",
    "CONTROL + SUPER + ALT + backslash",
    "SUPER + ALT + backslash",
    "SUPER + F",
    "SUPER + ALT + F",
    "SUPER + ALT + Space",
    "SUPER + ALT + space",
    "SUPER + Q",
    -- Applications & utilities (only Super + T launches terminal)
    "SUPER + Return",
    "SUPER + KP_Enter",
    "SUPER + T",
    "SUPER + W",
    "SUPER + C",
    "SUPER + E",
    "SUPER + M",
    "CONTROL + ALT + V",
    "SUPER + O",
    "Print",
    "SUPER + SHIFT + S",
    "SUPER + SHIFT + C",
    -- Legacy CachyOS shell bindings (evicted cleanly even if upstream defaults reload)
    "SUPER + Tab",
    "SUPER + ALT + C",
    "SUPER + Print",
    "SUPER + SHIFT + W",
    "SUPER + A",
    -- Media & audio
    "CONTROL + SUPER + space",
    "CONTROL + SUPER + Space",
    "CONTROL + SUPER + equal",
    "CONTROL + SUPER + minus",
    "CONTROL + SUPER + BackSpace",
    "SUPER + SHIFT + M",
}

for _, combo in ipairs(colliding) do
    safe_unbind(combo)
end

for i = 1, 10 do
    local key = i % 10
    safe_unbind("SUPER + " .. digitCode(key))
    safe_unbind("SUPER + " .. tostring(key))
    safe_unbind("SUPER + ALT + " .. digitCode(key))
    safe_unbind("SUPER + ALT + " .. tostring(key))
end

-- =============================================================================
-- 2. SHELL & CONTROL
-- =============================================================================
hl.bind("Super_L",                     hl.dsp.exec_cmd("qs -c reticle ipc call controlcenter toggle"), { release = true })
hl.bind("SUPER + space",               hl.dsp.exec_cmd("qs -c reticle ipc call launcher toggle"))
hl.bind("SUPER + V",                   hl.dsp.exec_cmd("qs -c reticle ipc call clipboard toggle"))
hl.bind("SUPER + period",              hl.dsp.exec_cmd("qs -c reticle ipc call emoji toggle"))
hl.bind("SUPER + L",                   hl.dsp.exec_cmd("qs -c reticle ipc call lock lock"))
hl.bind("CONTROL + ALT + Delete",      hl.dsp.exec_cmd("qs -c reticle ipc call power toggle"))
hl.bind("CONTROL + SUPER + ALT + R",   hl.dsp.exec_cmd(binDir .. "/reticle-shell-launch --reload"))
hl.bind("CONTROL + SUPER + SHIFT + R", hl.dsp.exec_cmd("pkill -x qs"))

-- =============================================================================
-- 3. WORKSPACES (EMPTY-INCLUSIVE r+1 / r-1 + LAYOUT-INDEPENDENT DIGIT CODES)
-- =============================================================================
for i = 1, 10 do
    local key = i % 10
    hl.bind("SUPER + " .. digitCode(key),       hl.dsp.focus({ workspace = i }))
    hl.bind("SUPER + ALT + " .. digitCode(key), hl.dsp.window.move({ workspace = i }))
end

-- Move active window to next / previous workspace
hl.bind("SUPER + ALT + mouse_down",      hl.dsp.window.move({ workspace = "r+1" }))
hl.bind("SUPER + ALT + Page_Down",       hl.dsp.window.move({ workspace = "r+1" }))
hl.bind("CONTROL + SUPER + SHIFT + Right", hl.dsp.window.move({ workspace = "r+1" }))

hl.bind("SUPER + ALT + mouse_up",        hl.dsp.window.move({ workspace = "r-1" }))
hl.bind("SUPER + ALT + Page_Up",         hl.dsp.window.move({ workspace = "r-1" }))
hl.bind("CONTROL + SUPER + SHIFT + Left", hl.dsp.window.move({ workspace = "r-1" }))

-- Switch to next / previous workspace
hl.bind("SUPER + mouse_down",            hl.dsp.focus({ workspace = "r+1" }))
hl.bind("CONTROL + SUPER + Right",       hl.dsp.focus({ workspace = "r+1" }))
hl.bind("SUPER + Page_Down",             hl.dsp.focus({ workspace = "r+1" }))

hl.bind("SUPER + mouse_up",              hl.dsp.focus({ workspace = "r-1" }))
hl.bind("CONTROL + SUPER + Left",        hl.dsp.focus({ workspace = "r-1" }))
hl.bind("SUPER + Page_Up",               hl.dsp.focus({ workspace = "r-1" }))

-- Special scratchpad workspace ("magic", matching 4-finger swipe up gesture)
hl.bind("SUPER + S",                     hl.dsp.workspace.toggle_special("magic"))

-- =============================================================================
-- 4. WINDOW FOCUS, MOVEMENT, SPLITS & MODES
-- =============================================================================
hl.bind("ALT + Tab",         hl.dsp.window.cycle_next())
hl.bind("SHIFT + ALT + Tab", hl.dsp.window.cycle_next({ prev = true }))

-- Directional focus
hl.bind("SUPER + Left",  hl.dsp.focus({ direction = "left" }))
hl.bind("SUPER + Right", hl.dsp.focus({ direction = "right" }))
hl.bind("SUPER + Up",    hl.dsp.focus({ direction = "up" }))
hl.bind("SUPER + Down",  hl.dsp.focus({ direction = "down" }))

-- Directional window move
hl.bind("SUPER + SHIFT + Left",  hl.dsp.window.move({ direction = "l" }))
hl.bind("SUPER + SHIFT + Right", hl.dsp.window.move({ direction = "r" }))
hl.bind("SUPER + SHIFT + Up",    hl.dsp.window.move({ direction = "u" }))
hl.bind("SUPER + SHIFT + Down",  hl.dsp.window.move({ direction = "d" }))

-- Window split / active resize
hl.bind("SUPER + minus",         hl.dsp.window.resize({ x = -40, y = 0, relative = true }), { repeating = true })
hl.bind("SUPER + ALT + Left",    hl.dsp.window.resize({ x = -40, y = 0, relative = true }), { repeating = true })
hl.bind("SUPER + equal",         hl.dsp.window.resize({ x = 40,  y = 0, relative = true }), { repeating = true })
hl.bind("SUPER + ALT + Right",   hl.dsp.window.resize({ x = 40,  y = 0, relative = true }), { repeating = true })
hl.bind("SUPER + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -40, relative = true }), { repeating = true })
hl.bind("SUPER + ALT + Up",      hl.dsp.window.resize({ x = 0, y = -40, relative = true }), { repeating = true })
hl.bind("SUPER + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 40,  relative = true }), { repeating = true })
hl.bind("SUPER + ALT + Down",    hl.dsp.window.resize({ x = 0, y = 40,  relative = true }), { repeating = true })

-- Mouse drag move & resize (direct + Super+Z / Super+X hold-chord submaps)
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.define_submap("reticle_move", function()
    hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
    hl.bind("mouse:272",         hl.dsp.window.drag(), { mouse = true })
    hl.bind("SUPER + Z",         hl.dsp.submap("reset"), { release = true })
    hl.bind("Z",                 hl.dsp.submap("reset"), { release = true })
    hl.bind("Super_L",           hl.dsp.submap("reset"), { release = true })
    hl.bind("Escape",            hl.dsp.submap("reset"))
end)
hl.bind("SUPER + Z", hl.dsp.submap("reticle_move"))

hl.define_submap("reticle_resize", function()
    hl.bind("SUPER + mouse:272", hl.dsp.window.resize(), { mouse = true })
    hl.bind("mouse:272",         hl.dsp.window.resize(), { mouse = true })
    hl.bind("SUPER + X",         hl.dsp.submap("reset"), { release = true })
    hl.bind("X",                 hl.dsp.submap("reset"), { release = true })
    hl.bind("Super_L",           hl.dsp.submap("reset"), { release = true })
    hl.bind("Escape",            hl.dsp.submap("reset"))
end)
hl.bind("SUPER + X", hl.dsp.submap("reticle_resize"))

-- Center, 55% x 70% Centered Float, and Picture-in-Picture
hl.bind("CONTROL + SUPER + backslash", hl.dsp.window.center())

hl.bind("CONTROL + SUPER + ALT + backslash", function()
    local win = hl.get_active_window()
    if not win then return end
    local mon = win.monitor or hl.get_active_monitor()
    if not mon then return end
    local scale = (mon.scale and mon.scale > 0) and mon.scale or 1.0
    local monW = mon.width / scale
    local monH = mon.height / scale
    if mon.transform == 1 or mon.transform == 3 or mon.transform == 5 or mon.transform == 7 then
        monW, monH = monH, monW
    end
    local targetW = math.floor(monW * 0.55 + 0.5)
    local targetH = math.floor(monH * 0.70 + 0.5)
    if not win.floating then
        hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    end
    hl.dispatch(hl.dsp.window.resize({ x = targetW, y = targetH }))
    hl.dispatch(hl.dsp.window.center())
end)

hl.bind("SUPER + ALT + backslash", hl.dsp.exec_cmd(binDir .. "/reticle-pip"))

-- Fullscreen, Maximised, Floating & Close
hl.bind("SUPER + F",           hl.dsp.window.fullscreen({ mode = 0 }))
hl.bind("SUPER + ALT + F",     hl.dsp.window.fullscreen({ mode = 1 }))
hl.bind("SUPER + ALT + space", hl.dsp.window.float({ action = "toggle" }))
hl.bind("SUPER + Q",           hl.dsp.window.close())

-- =============================================================================
-- 5. APPLICATIONS & UTILITIES
-- =============================================================================
hl.bind("SUPER + T",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app terminal"))
hl.bind("SUPER + W",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app browser"))
hl.bind("SUPER + C",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app editor"))
hl.bind("SUPER + E",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app files"))
hl.bind("SUPER + M",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app spotify"))
hl.bind("CONTROL + ALT + V", hl.dsp.exec_cmd(binDir .. "/reticle-launch-app audio"))
hl.bind("SUPER + O",         hl.dsp.exec_cmd(binDir .. "/reticle-launch-app obsidian"))
hl.bind("Print",             hl.dsp.exec_cmd("qs -c reticle ipc call screenshot open"))
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("qs -c reticle ipc call screenshot region"))
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("qs -c reticle ipc call colorpicker pick"))

-- =============================================================================
-- 6. MEDIA & AUDIO
-- =============================================================================
hl.bind("CONTROL + SUPER + space",     hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("CONTROL + SUPER + equal",     hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("CONTROL + SUPER + minus",     hl.dsp.exec_cmd("playerctl previous"),   { locked = true })
hl.bind("CONTROL + SUPER + BackSpace", hl.dsp.exec_cmd("playerctl stop"),       { locked = true })
hl.bind("SUPER + SHIFT + M",           hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
