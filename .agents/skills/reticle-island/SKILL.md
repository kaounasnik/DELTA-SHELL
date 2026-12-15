---
name: reticle-island
description: Build, modify, or debug a Reticle Shell island, overlay, or shared QML service/component. Use whenever creating a new island, editing visual stages (minimal, extended, expanded), wiring IslandRegistry, or fixing DetachedHost sizing.
---

# Reticle Shell Island Implementation Guide

## 1. Inspect Before Editing
Before creating or modifying an island, read:
- `quickshell/reticle/core/Theme.qml` (tokens and standard stage sizes)
- `quickshell/reticle/core/IslandRegistry.qml` (registration schema)
- One existing island of the same type (e.g., `islands/battery/BatteryIsland.qml` for standard 3-stage, `core/BrightnessOverlay.qml` for action overlays)

## 2. Island Types & Registration
Register every island in `quickshell/reticle/core/IslandRegistry.qml`:
- `"standard"`: Docks inside the top main pill (`minimal` -> `extended` -> `expanded`), supports `IslandChrome` (Pin/Detach/Close). Set `hasExpanded: false` for 2-stage islands (like DND).
- `"action"`: Appears only in Control Center; clicking closes Control Center and triggers a dedicated overlay (`visible: false` when closed, mutually exclusive in `ShellState.qml`).
- Never hardcode islands into `Home` by default (`ShellState.homeIds` stays user-managed).

## 3. Shared Primitives & Sizing
- Reuse `RingProgress.qml` (continuous or `segments > 0`) and `ReticleSlider.qml` instead of writing duplicate rings or sliders.
- Keep minimal icons crisp (`pixelSize: 16–17` inside `32x32` containers) and interactive row icons clearly legible (`pixelSize: 20–22`).
- Declare explicit preferred dimensions for `minimal`, `extended`, and `expanded` so `DetachedHost` spawns floating windows at exact size without clipping.
- Keep all live subscriptions and state inside `quickshell/reticle/services/` singletons so Docking/Detaching (`LazyLoader` reload) never drops state.

## 4. Service & File Hygiene
- Add any new singleton or component to its folder's `qmldir`.
- If a service needs to listen from startup (auto-appear hardware or D-Bus server), instantiate it eagerly in `quickshell/reticle/shell.qml`.
- If a docked island needs text input (e.g., Wi-Fi password), toggle `ShellState.islandNeedsKeyboard` while focused and reset it to `false` on blur/collapse.
