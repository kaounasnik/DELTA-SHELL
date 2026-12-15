# Reticle Shell — Project Rules

## Stack & Live Environment
- **OS / WM:** CachyOS Linux, Hyprland 0.57.2+ using **Lua config** (`~/.config/hypr/`), Fish shell.
- **Shell:** Quickshell v0.3+ (Qt 6 / QML), live-linked from `~/.config/quickshell/reticle` -> `~/reticle-shell/quickshell/reticle`.
- **Hardware:** Dell Precision 7520 workstation & Lenovo ThinkPad X1 Yoga Gen 7 (`tpacpi::kbd_backlight`, PipeWire, NetworkManager, BlueZ, UPower, PowerProfiles).
- **Project Scope & Phase Status:** See @ROADMAP.md before planning new features or phases.

## Non-Negotiable Aesthetic Laws
- **Apple-minimalist monochrome:** Pure `#000000` capsules/pills, crisp `Theme.qml` tokens, sharp typography, tight vertical rhythm.
- **Zero "vibe-coded" bloat:** No nested card stacks inside pills, no synthetic glow gradients, no decorative filler text, no dead empty vertical gaps.
- **Unified tokens:** Always use `Theme.qml` colors (`systemAccent`, `neutral`, `positive`, `critical`, `telemetry`, `connectivity`, `focus`) and standardized stage dimensions (`islandMinimalSize`, `islandExtendedWidth/Height`, `islandExpandedWidth/Height`).

## Hard Quickshell v0.3+ & Qt 6 Invariants
- **NEVER assign read-only `implicitWidth` or `implicitHeight`** on `RowLayout`, `ColumnLayout`, or `GridLayout` (use `Layout.preferredWidth/Height`, `width/height`, or let layouts self-size).
- **Zero background polling:** Use native Quickshell services (`SystemClock`, `Hyprland`, `Pipewire` with `PwObjectTracker`, `UPower`, `PowerProfiles`, `Networking`, `Bluetooth`, `Notifications`) or event-driven listeners (`gdbus monitor` only while an overlay is open).
- **Safe `LazyLoader`:** Always set `activeAsync: true` and guard `.item` access behind `active === true`.
- **Click-through overlays:** Overlay `PanelWindow`s MUST set `visible: false` when closed and only request `WlrKeyboardFocus` while actively open.
- **No Wayland popups:** Never use Qt `ComboBox` or `Menu` popups inside layer-shell surfaces; build inline collapsible drawers instead.
- **Top bar exclusive zone:** `IslandHost` uses a fixed `exclusiveZone` matching only the minimal pill height—never bind `exclusiveZone` to animated hover/expanded heights.
- **Module registration:** Every new `.qml` file inside a directory with a `qmldir` (`components/`, `services/`, `core/`) MUST be registered in that `qmldir`, or declared as a root-level inline `component`.
- **Process cleanup:** Terminate any `Quickshell.Io.Process` cleanly in `Component.onDestruction`.
