-- Managed by Reticle Settings — Input & Pointer
-- Default Hyprland 0.57.2+ Lua template; overwritten by input_manager.py.

hl.config({
    input = {
        kb_layout = "us,gr",
        kb_options = "grp:ctrl_space_toggle",
        repeat_rate = 25,
        repeat_delay = 600,
        numlock_by_default = false,
        sensitivity = 0.0,
        accel_profile = "flat",
        left_handed = false,
        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
            disable_while_typing = true,
            scroll_factor = 1.0,
        },
    },
    misc = {
        middle_click_paste = false,
    },
})

hl.device({ name = "syna8017:00-06cb:ceb2-touchpad", sensitivity = 0.0 })

hl.device({ name = "wacom-hid-5308-pen", output = "eDP-1", left_handed = false })

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
