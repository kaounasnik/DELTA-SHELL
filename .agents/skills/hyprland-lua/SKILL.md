---
name: hyprland-lua
description: Edit, debug, or author Hyprland 0.57.2+ Lua configuration files, keybinds, layer rules, workspace rules, or Noctalia eviction changes in ~/.config/hypr/ or ~/reticle-shell/hypr/.
---

# Hyprland 0.57.2+ Lua Config Workflow

## Strict Syntax Rules
- This machine runs **Hyprland Lua config** (`hl.bind`, `hl.dsp.*`, `hl.layer_rule`, `hl.workspace_rule`). NEVER output legacy `hyprland.conf` `bind = ...` syntax unless specifically asked.
- **Workspace cycling:** Always use relative empty-inclusive dispatchers (`"r+1"` / `"r-1"`) rather than `"m+1"` / `"e+1"` so navigation moves smoothly past persistent workspaces into pages `6–10+`.
- **Hardware controls:** Bind media, audio, and brightness directly to `wpctl`, `brightnessctl`, and `playerctl` (`{ locked = true, repeating = true }` where appropriate)—never reference `noctCall` or Noctalia IPC scripts.
- **Layer blur rules:** Match Reticle Shell overlay namespaces (`reticle-polkit-overlay`, `reticle-power-overlay`, etc.) with `hl.layer_rule({ namespace = "...", blur = true, ignore_alpha = 0 })`.
- **Runtime IPC mutations (`eval`, NEVER `keyword`):** Hyprland's Lua config provider rejects `hyprctl keyword`. NEVER use `hyprctl keyword` on Lua sessions; always use `hyprctl eval 'hl.monitor(...)'` / `hyprctl eval 'hl.config(...)'` (or `hyprctl --batch 'eval ... ; eval ...'`) for runtime compositor updates.

## Verification Loop
1. Read the existing Lua file before editing to match variable names (`mainMod`, `digitCode`, `MONITOR1`, etc.).
2. After edits, ask to run `hyprctl reload` and verify zero config errors in the output.
