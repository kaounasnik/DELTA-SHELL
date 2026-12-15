---
name: reticle-taste
description: Apply authentic Apple Human Interface Guidelines (iOS Dynamic Island & macOS Sequoia) craft, concentric geometry, SF-style vector iconography, vibrant fills, and fluid spring motion to Reticle Shell QML UIs. Use whenever designing, polishing, or removing a "vibecoded" look from any island, overlay, lock screen, or Control Center control.
---

# Reticle Shell — Apple HIG Craft & Taste Spec

Design like iOS Dynamic Island and macOS Control Center: calm, effortless, tactile, and visually quiet. Every pixel earns its space.

## 1. Anti-Vibecode & Anti-HUD Blacklist (Reject Immediately)
Never ship any of these patterns:
- **Colored neon outlines on circles or pills:** Apple almost never puts bright colored borders (`1px` red/green/cyan rims) around buttons. Use **fill elevation** instead.
- **Nested card stacks:** Gray boxes inside black pills just to group 2 rows. Separate content with clean spacing or a single whisper-thin divider (`rgba(255, 255, 255, 0.08)`).
- **Redundant labels and tutorial chrome:** No `"Power Menu"`, `"Select an option"`, or `"Press Esc to close"`.
- **Thin wireframe icons or mismatched Nerd Font glyphs:** Avoid spidery `1px` outlines on hero controls.
- **Tactical / gamer typography:** No all-caps wide-tracked sci-fi headers on standard controls (exception: explicit mode badges like `STRADA`/`SPORT`/`CORSA`).
- **Stiff linear animations:** Never use linear easing for Dynamic Island morphs or modal overlays.

## 2. Concentric Geometry & 4px Grid
- **Strict Concentricity:** Every rounded child inside a rounded parent must satisfy `outerRadius = innerRadius + padding`. For circular controls of diameter `D` inside a capsule with padding `P`, outer capsule height is `D + 2*P` and `radius: height / 2`.
- **Generous breathing room:** Snap all gaps and padding to `4px` / `8px` multiples (`8`, `12`, `16`, `20`, `24`). Let dark OLED space frame the controls instead of crowding them.

## 3. Authentic Apple Surface & Fill System
- **Dynamic Island Capsule:** Pure `#000000` OLED surface with a subtle `1px` neutral specular edge (`Qt.rgba(1, 1, 1, 0.09)`)—no harsh gray frames.
- **Frosted Pill Wells (Idle -> Hover -> Active):**
  - **Idle button well:** Soft neutral translucent fill (`Qt.rgba(1, 1, 1, 0.10)`) with **zero colored border**, holding a crisp semantic or `#F5F5F7` glyph.
  - **Hover / Keyboard Focus:** Smoothly lift the fill—either brighter frosted glass (`Qt.rgba(1, 1, 1, 0.18)`) or a clean **solid Apple semantic fill** (`Theme.critical`, `Theme.positive`, `Theme.focus`, `Theme.telemetry`) with the icon inverting cleanly to pure `#FFFFFF` (just like iOS Control Center active toggles).
  - **Standardized Toggle-Active Blue (`Theme.toggleActiveBlue` / `Theme.connectivity`, `#0A84FF`):** All future toggleable system controls (`islandType: "toggle"` or similar on/off utility toggles without a fixed semantic color like red/orange/green) MUST use this exact System Services activated blue (`Theme.toggleActiveBlue`, `#0A84FF`) with a pure `#FFFFFF` glyph when active and the neutral frosted well (`Qt.rgba(1, 1, 1, 0.10)`) when off. Never invent one-off custom blues (e.g. `#669DF6`) for utility toggles.
  - **Active press:** Subtle tactile squeeze (`scale: 0.94`) with slight brightness dip (`0.9` opacity) on release rebound.
- **Typography:** Clean sans-serif hierarchy—`Font.DemiBold` for primary titles and numerals, `Font.Medium` for controls, `Font.Regular` for secondary `#8E8E93` metadata. Always set `font.features: ({ "tnum": 1 })` on clocks, percentages, and timers.

## 4. SF-Symbol Style Vector Iconography (`QtQuick.Shapes`)
For hero icons and action buttons, draw crisp antialiased `QtQuick.Shapes` (`preferredRendererType: Shape.CurveRenderer`):
- **Optical weight:** Use confident, slightly heavier strokes (`2.2`–`2.6px` on a `22x22` artboard) with `ShapePath.RoundCap` and `ShapePath.RoundJoin`.
- **Solid silhouettes where Apple uses them:** Fill solid forms cleanly (e.g., crescent moon, padlock body, speaker cone) rather than tracing hollow wireframes.
- **Consistent proportion:** Keep every icon optically centered inside ~`42%–46%` of its circular button diameter so sibling buttons feel balanced at a glance.

## 5. Apple Fluid Motion Physics
- **Dynamic Island morphs & modal entrances:** Fast initial acceleration with silky settle (`Easing.OutExpo` or gently damped `SpringAnimation`—e.g. `220ms–260ms`, subtle `scale: 0.92 -> 1.0`). Exits are crisp and quiet (`130ms`, `Easing.InCubic`).
- **Hover / Focus transitions:** Smooth `150ms` `Easing.OutCubic` fill + gentle `1.04` scale lift.
- **Micro-labels:** Keep icon-only modals quiet at rest; reveal a soft, centered `12px` `Font.Medium` caption smoothly beneath/beside the active item only on hover or keyboard selection.

## 6. Mandatory Pre-Edit Audit
Before editing any QML file under this skill:
1. Read the current file completely.
2. List 3–4 concrete visual defects against Apple HIG (colored rims, wireframe glyphs, crowded spacing, stiff curves).
3. State the exact concentric geometry and fill states, then apply the edits cleanly.
