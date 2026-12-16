# Reticle Shell Roadmap & Current State

## Project Vision
Replace the stock CachyOS Noctalia setup with a custom, zero-bloat, Apple-inspired Dynamic Island desktop shell built in Quickshell v0.3+ and Hyprland 0.57.2+ Lua. All active minimal islands live grouped inside a single top `#000000` capsule reserving a fixed non-overlapping exclusive zone, with seamless hover (`extended`), click (`expanded`), and floating (`DetachedHost`) transitions.

## Architecture Map
- `quickshell/reticle/shell.qml` — Root entrypoint; instantiates hosts, overlays, Reticle Settings, Reticle Shell Center, and eager services (`PolkitService`, `NetworkService`, `NotifService`, `AudioService`, `PowerService`, `AirplaneService`, `AutoRotateService`, `BluetoothService`, `ProductivityService`, `DownloadService`, `WaterService`, `PomodoroService`, `CaptureToolsService`, `IdleInhibitorService`, `SettingsService`, `HomeProfilesService`, `CenterService`).
- `quickshell/reticle/core/` — `Theme.qml`, `Settings.qml`, `ShellState.qml`, `IslandRegistry.qml`, `IslandHost.qml`, `DetachedHost.qml`, `WorkspaceDots.qml`, `IpcRouter.qml`, `PolkitOverlay.qml`, `PowerOverlay.qml`, `BrightnessOverlay.qml`, `LockScreen.qml`.
- `quickshell/reticle/settings/` — Translucent macOS Sequoia-style **Reticle Settings** (`ReticleSettingsWindow.qml`, Home dashboard profiles studio, Display & Qt UI Scale, Wi-Fi, Default Apps, App Shortcuts, Language & Region).
- `quickshell/reticle/center/` — Translucent obsidian **Reticle Shell Center** (`ReticleCenterWindow.qml`, `TrailerStage.qml`, crash-proof dynamic `TrailerVideoPlayer.qml`, `ReticleBrandLogo.qml`, `MarkdownViewer.qml`).
- `quickshell/reticle/components/` — Reusable primitives (`PillSurface.qml`, `IconGlyph.qml`, `RingProgress.qml`, `ReticleSlider.qml`, `AppleCapsuleSlider.qml`, `IslandChrome.qml`, `SparklineGraph.qml`, `AirplaneIcon.qml`, `AutoRotateIcon.qml`, `AutoHideBarIcon.qml`, `ColorPickerIcon.qml`, `TimerGaugeIcon.qml`, `VideoCameraIcon.qml`, `VoiceRecIcon.qml`, `SpiderWebIcon.qml`, `BluetoothDeviceIcon.qml`, `WeatherIcon.qml`, `IssIcon.qml`, `AntigravityLogo.qml`, `PackageBoxIcon.qml`, `FlightMap.qml`, `MarketChart.qml`, `SettingsGearIcon.qml`, `QrCodeIcon.qml`, `TextOcrIcon.qml`, `FanGlyph.qml`, `CaffeineIcon.qml`).
- `quickshell/reticle/services/` — Native singletons (`SystemService`, `HyprlandService`, `PowerService`, `AudioService`, `NetworkService`, `BluetoothService`, `NotifService`, `PolkitService`, `TelemetryService`, `MediaService`, `AirplaneService`, `AutoRotateService`, `RecordingService`, `TimerService`, `ProductivityService`, `LocationService`, `WeatherService`, `IssService`, `AntigravityService`, `PackageService`, `FlightService`, `CryptoService`, `StockService`, `DownloadsService`, `GameAudioService`, `WaterService`, `CigaretteService`, `PomodoroService`, `CaptureToolsService`, `WandaService`, `FanService`, `IdleInhibitorService`, `SettingsService`, `HomeProfilesService`, `KeyboardLayoutService`, `DesktopShortcutsService`, `CenterService`).
- `quickshell/reticle/islands/` — Pluggable island modules.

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
- **Phase 3 (Deferred to Phase 7):** Noctalia eviction and modular Hyprland Lua config migration are intentionally skipped for now and folded into the endgame Phase 7 system-aware installer.

- **Phase 4 (Done):** Wave 2 Islands — 9 Island Batches:
  - **Batch 1 (Done):**
    - **Batch 1A (Done):** Hardware Telemetry Suite (`TelemetryService`, `SparklineGraph`, CPU, GPU, Memory, Network Usage, Disk)
    - **Batch 1B (Done):** Native MPRIS Media Player (`MediaService`, `MediaIsland` with album-art dynamic accent & Spotify pill)
    - **Batch 1C (Done):** Keyboard Layout (minimal-only), Airplane Mode (`AirplaneService`, 2-stage), 2-in-1 Automatic Rotation Toggle (`AutoRotateService`, Control Center toggle), Native System Services / Tray (`SystemTrayStrip` + Wayland `TrayContextMenu`)
  - **Batch 2 (Done):** Color Picker (`hyprpicker`), Stopwatch (`TimerIsland`), Countdown (`CountdownIsland`), Voice Recorder (`VoiceRecIsland`), Screen & Camera Recorder (`VideoRecIsland` + `RecordingService`)
  - **Batch 3 (Done):**
    - **Batch 3A (Done):** Productivity Suite (`ProductivityService`, `ProdGridIsland` activity grid, `ProdSpiderIsland` Focus Radar)
    - **Batch 3B (Done):** Control Center category consolidation (`Home`, `System`, `Connectivity`, `Media`, `Productivity`, `Utilities`, `All`) + global search fix, Apple-style Bluetooth Devices (`BluetoothDeviceIcon` simplistic grey vector library, `BluetoothService` auto-classification & connect event detection, `BluetoothDevicesIsland` with Dynamic Island hot connect banner, extended stats, and expanded per-device settings). *(MEGAsync intentionally dropped in favor of running natively inside `SystemTrayStrip` / System Services.)*
  - **Batch 4 (Done):**
    - **Batch 4A (Done):** Weather (`LocationService`, `WeatherService`, `WeatherIcon`, `WeatherIsland`) and ISS Flyover (`IssService`, `scripts/iss_passes.py`, `IssIcon`, `IssIsland`)
    - **Batch 4B (Done):** Antigravity Token Usage (`AntigravityService`, `scripts/antigravity_quota.py`, `AntigravityLogo`, `AntigravityIsland` with 4-color Google gradient ring & quota bars) and Package Tracking (`PackageService`, `scripts/package_tracker.py`, `PackageBoxIcon`, `PackageIsland` with light purple parcel icon, 3-step roadmap, automatic Greek/English checkpoint scraper, and Wayland clipboard + link launcher)
  - **Batch 5 (Done):**
    - **Batch 5A (Done):** Live Flight Tracker (`FlightService`, `scripts/flight_tracker.py`, `FlightMap`, `FlightIsland` with Flighty boarding card, ADS-B telemetry, great-circle dark map, and aircraft specs)
    - **Batch 5B (Done):** Shared Zero-Key Market Data Engine (`scripts/market_data.py`), Interactive Apple Stocks Chart (`MarketChart`), Crypto Analytics (`CryptoService`, `CryptoIsland` with USD/EUR toggle, sparkline watchlist, live pointer scrubbing & inline add-ticker), and Stock Analytics (`StockService`, `StockIsland` with market session badge, multi-currency US/EU/ETF support, live scrubbing & inline add-ticker)
  - **Batch 6 (Done):** On-Demand Downloads (`DownloadsService`, `DownloadsIsland` with yellow progress ring, live download telemetry & abort)
  - **Batch 7 (Done):** Games Suite (`scripts/gen_game_sfx.py`, `GameAudioService` lazy synthesized 8-bit WAV SFX & persistent high-score store):
    - **Batch 7A (Done):** Chrome Dino Run (`DinoIsland` 1:1 pixel T-Rex runner with day/night cycle & pterodactyls) and Namco Pac-Man (`PacmanIsland`, `PacmanGame` 1:1 28×31 maze, authentic ghost AI & Blinky minimal idling animation)
    - **Batch 7B (Done):** OLED Guideline Tetris (`TetrisEngine.js`, `TetrisIsland` with 10×20+2 matrix, 7-bag randomizer, full SRS + JLSTZ/I wall-kick tables, 3-corner T-Spin/B2B/Combo scoring, DAS/ARR, 500ms lock delay w/ 15-move reset cap, jewel-bevel OLED renderer, hard-drop light beam, line-clear shockwave & sparks, and live pause/resume snapshot)
  - **Batch 8 (Done):** Lifestyle & Focus Suite (`WaterService`, `CigaretteService`, `PomodoroService`):
    - **Batch 8A (Done):** Hydration Tracker (`WaterGlassSprite`, `WaterIsland` with cel-shaded comic tumblers, dynamic hydration reminder & 7-day history) and Cigarette Counter (`BuckshotCigSprite`, `CigaretteIsland` with Buckshot CRT tracker & pacing cooldown)
    - **Batch 8B (Done):** Pomodoro Study Timer (`PomodoroService` wall-clock timer & synthesized `pomodoro_done.wav` completion chime, shared `TomatoIcon`, `PomodoroIsland` with ringed tomato minimal slot, 1:1 full-capsule extended pill with inline play/pause toggle & session dots, and expanded study presets/steppers/toggles)
  - **Batch 9 (Done):** System Utilities & Quick Capture Suite:
    - **Batch 9A (Done):** Settings Gear action tile (`SettingsGearIcon`), Region QR Scanner (`QrCodeIcon`), and Live-Text OCR Extractor (`TextOcrIcon`, `CaptureToolsService`, `scripts/region_capture.py`)
    - **Batch 9B (Done):** Wanda the Fish Quote Island (`WandaService`, animated `ClownfishSprite`, `WandaIsland` with `fortune -s` & `wl-copy`), Cooling Fan Telemetry (`FanService` multi-hardware hwmon + ThinkPad ACPI reader, spinning `FanGlyph`, `FanIsland` 270° radial arc gauge & multi-fan strip), and Caffeine Idle Inhibitor (`IdleInhibitorService` dual-layer Wayland `IdleInhibitor` + `systemd-inhibit` lock with timed presets, steaming `CaffeineIcon`, `IdleInhibitorIsland`)

- **Phase 5 (Done — `v0.7-baseline`):** Reticle Shell Settings App (`ReticleSettingsWindow`, `SettingsService`, `HomeProfilesService`, `KeyboardLayoutService`, `DesktopShortcutsService`, native Qt 6 `QT_SCALE_FACTOR` UI scaling with 10-second revert safety via `reticle-shell-launch`, Auto-Hide Main Island toggle, Wi-Fi telemetry, Default Apps, `.desktop` shortcut creator, and Language & Region).
- **Phase 6 (Done):** Reticle Shell Center (`quickshell/reticle/center/`, `CenterService`, `scripts/center_probe.py`, `ReticleCenterWindow.qml` translucent obsidian welcome & command hub with crash-proof dynamic `TrailerVideoPlayer.qml` + animated Optical HUD Standby Canvas, `assets/branding/` safe asset fallback, `by KAOUNASNIK` header, GitHub/Instagram/Email pills, 2×2 action grid with interactive `pacman -Syu` launcher, scrollable Markdown README viewer, hardware profile detector, `target: "center"` IPC, Control Center tile, `.desktop` app launcher entry, Hyprland float/center rule, and persistent `launchWelcomeOnStartup` startup hook in `scripts/reticle-shell-launch`).

## Master Plan: Upcoming Phases (Phases 7–12)
- **Phase 7:** Native System Utilities & Caelestia-Style Tools:
  - Wayland Clipboard History pill (`cliphist` / `wl-paste` event-driven viewer with instant paste & image preview)
  - Screenshot & Annotation Studio (region / window / monitor capture with quick copy, save, and OCR handoff)
  - Quick Terminal scratchpad & custom Hyprland keybind integration
- **Phase 8:** Hardware & 2-in-1 Yoga Modes:
  - ThinkPad X1 Yoga 2-in-1 tablet/orientation mode switcher in Hot Settings & Control Center (`SW_TABLET_MODE` aware)
  - Stylus / Wacom & touchscreen gesture ergonomics, on-screen keyboard handoff, and display profile presets
- **Phase 9:** Audio, Display & Notification Polish:
  - Per-application PipeWire volume mixer inside expanded Audio island
  - Multi-monitor layout & refresh/scale profiles in Reticle Settings
  - Rich Notification grouping, inline actions, and persistent Do Not Disturb schedules
- **Phase 10:** Theme, Typography & Motion Studio:
  - Curated monochrome & obsidian-glass presets, live accent token editor, and wallpaper-derived adaptive accents
  - Expanded Settings preview & exportable/importable `settings.json` + Home profile bundles
- **Phase 11:** Modular Hyprland 0.57.2+ Lua Config & Noctalia Eviction:
  - Clean modular `~/reticle-shell/hypr/` Lua configuration (keybinds, layer blur rules, window rules, autostart, monitors, workspaces)
  - Canonical config templates & declarative upgrade manifest (`assets/INSTALL_MANIFEST.json`) synced idempotently via `scripts/reticle-sync-configs` (`--install` / `--upgrade` / `--diff`) for `install.sh` and `sudo pacman -Syu` post-upgrade hooks
  - Zero-remnant Noctalia eviction (`strip_legacy: ["noctalia"]`), `resize_on_border = false`, and clean `reticle-shell-launch` session bootstrap
- **Phase 12 (Endgame):** System-Aware CachyOS Installer & Public Release (`v1.0`):
  - Interactive hardware-aware installer detecting Workstation vs. Laptop vs. 2-in-1 Yoga
  - Automated dependency check, icon/desktop/CLI deployment, `README.md` showcase with branding & trailer, and release tagging
