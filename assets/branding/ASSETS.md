# Reticle Shell Branding Assets

Drop custom branding and media assets into this directory (`assets/branding/`). Reticle Shell Center resolves these files automatically at runtime relative to the repository root and falls back gracefully when any file is absent.

## Expected Files

| File | Purpose | Fallback Behavior |
| --- | --- | --- |
| `reticle-wordmark.svg` / `reticle-wordmark.png` | Primary header logotype in **Reticle Shell Center** | Renders a bespoke `QtQuick.Shapes` optical crosshair mark + `RETICLE` wordmark |
| `reticle-mark.svg` / `reticle-mark.png` | Standalone emblem mark (Control Center, splash, HUD) | Renders a precision geometric reticle vector emblem |
| `reticle-app-icon.svg` | `.desktop` launcher icon (`reticle-center`) | Falls back to a generated dark obsidian squircle with optical reticle crosshair |
| `trailer.mp4` | Centerpiece `16:9` hero trailer in **Reticle Shell Center → Overview** | Renders the animated vsync-smooth Reticle Optical HUD Standby canvas |

## Notes

- Dropping or replacing `trailer.mp4` takes effect the next time **Reticle Shell Center** opens—no shell restart required.
- Video playback is isolated inside `quickshell/reticle/center/TrailerVideoPlayer.qml` and dynamically loaded strictly while the window is open on the `Overview` tab (`0%` background CPU when closed).
