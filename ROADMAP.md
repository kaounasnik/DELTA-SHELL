# Delta Shell Roadmap & Current State

## Project Vision
Replace the stock CachyOS Noctalia setup with a custom, zero-bloat, Apple-inspired Dynamic Island desktop shell built in Quickshell v0.3+ and Hyprland 0.57.2+ Lua. All active minimal islands live grouped inside a single top `#000000` capsule reserving a fixed non-overlapping exclusive zone, with seamless hover (`extended`), click (`expanded`), and floating (`DetachedHost`) transitions.

## Architecture Map
- `quickshell/delta/shell.qml` — Root entrypoint; instantiates hosts, overlays, and eager services (`NetworkService`, `NotifService`).
- `quickshell/delta/core/` — `Theme.qml`, `Settings.qml`, `ShellState.qml`, `IslandRegistry.qml`, `IslandHost.qml`, `DetachedHost.qml`, `ControlCenter.qml`, `WorkspaceDots.qml`, `IpcRouter.qml`, `PolkitOverlay.qml`, `PowerOverlay.qml`, `BrightnessOverlay.qml`.
- `quickshell/delta/components/` — Reusable primitives (`PillSurface.qml`, `IconGlyph.qml`, `RingProgress.qml`, `DeltaSlider.qml`, `IslandChrome.qml`, `IslandTile.qml`).
- `quickshell/delta/services/` — Native singletons (`SystemService`, `HyprlandService`, `PowerService`, `AudioService`, `NetworkService`, `BluetoothService`, `NotifService`).
- `quickshell/delta/islands/` — Pluggable island modules.

## Completed Phases
- **Phase 1 (Done):** Core engine (`IslandHost`, `DetachedHost`, `ShellState`, `IslandRegistry`), Polkit auth overlay (half-blur scrim), App Launcher, Control Center shade (empty user-configurable `Home`), Wallpaper Carousel.
- **Phase 2 (Done — `v0.2-pre-antigravity`):** Wave 1 Daily-Driver System Islands:
  - Permanent 5-dot paginated Workspace Manager (`WorkspaceDots`, `r+1`/`r-1` Hyprland stepping)
  - Clock (half-pill `HH:MM` -> `HH:MM:SS`)
  - Power Overlay (4-button half-blur modal: Power Off / Restart / Sleep / Lock)
  - Brightness & Keyboard Brightness Overlay (sun + split-sun icons, live ThinkPad `Fn+Space` UPower D-Bus sync)
  - Battery (`STRADA` / `SPORT` / `CORSA` via `PowerProfiles`, charging lightning bolt)
  - Volume & Audio Input/Output Switcher (PipeWire + native `wpctl`/`brightnessctl`/`playerctl` hardware keys)
  - Wi-Fi (4-segment ring, inline PSK entry), Bluetooth (`Discoverable` toggle), Auto-appear Ethernet
  - Calendar (red Sundays, week strip, monthly grid), Notifications (live 4s toast + feed), Do Not Disturb (2-stage purple half-moon)

## Upcoming Phases
- **Phase 3 (Next):** Evict Noctalia completely; build clean modular `~/delta-shell/hypr/` Lua config (window modes keybinds, layer rules, autostart, lockscreen) symlinked to `~/.config/hypr/`; verify zero Noctalia leftovers.
- **Phase 4:** Wave 2 Islands (Media/MPRIS, System Telemetry/Resources, Clipboard, Screenshot/Screenrecord, Timer/Stopwatch, etc. — exact specs TBD).
- **Phase 5:** Delta Shell Settings App (configure `Home` dock islands, `systemAccent`, wallpaper paths, behavior toggles) + repo install/bootstrap script.
