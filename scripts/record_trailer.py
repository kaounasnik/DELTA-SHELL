#!/usr/bin/env python3
"""
Reticle Shell — Automated 1:20 (80s) Trailer Choreography Recorder.

Drives Reticle Shell deterministically via Quickshell IPC (`qs ipc -c reticle`)
and Hyprland (`hyprctl`), records 60fps MP4 with `wf-recorder`, and guarantees
full state backup + restoration in a `try ... finally` block (even on Ctrl+C).
"""

from __future__ import annotations

import json
import math
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

HOME = Path.home()
REPO_DIR = HOME / "reticle-shell"
OUTPUT_DIR = REPO_DIR / "assets" / "trailer"
OUTPUT_MP4 = OUTPUT_DIR / "reticle-trailer.mp4"
SETTINGS_PATH = HOME / ".config" / "reticle" / "settings.json"
BACKUP_PATH = Path("/tmp/reticle-trailer-backup.json")
USER_WALLPAPER_DIR = HOME / "Pictures" / "Wallpapers"

# Exact IslandRegistry.qml IDs for the 15-island rapid pinning sequence
TRAILER_ISLANDS = [
    "clock",
    "wifi",
    "battery",
    "cpu",
    "memory",
    "iss",
    "flights",
    "stocks",
    "antigravity",
    "weather",
    "water",
    "pomodoro",
    "packages",
    "wanda",
    "pacman",
]

# Visually distinct subset to flood the screen as floating windows
FLOOD_ISLANDS = [
    "clock",
    "cpu",
    "memory",
    "weather",
    "iss",
    "flights",
    "stocks",
    "antigravity",
    "pomodoro",
    "packages",
    "water",
    "pacman",
]

CC_TOUR_TABS = ["System", "Connectivity", "Media", "Productivity", "Utilities", "Games", "All"]
LAUNCHER_QUERIES = ["fire", "obs", "spot", "code"]


def log(msg: str) -> None:
    print(f"[trailer] {msg}", flush=True)


def run_cmd(cmd: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except Exception as exc:
        return 1, "", str(exc)


def qs_ipc(target: str, fn: str, *args: Any, timeout: float = 3.0) -> tuple[bool, str]:
    cmd = ["qs", "ipc", "-c", "reticle", "call", target, fn] + [str(a) for a in args]
    rc, out, _ = run_cmd(cmd, timeout=timeout)
    return rc == 0, out


def parse_ipc_json(raw: str) -> Any:
    if not raw:
        return None
    try:
        parsed = json.loads(raw)
        # Quickshell IPC sometimes returns a JSON-encoded string literal
        if isinstance(parsed, str):
            return json.loads(parsed)
        return parsed
    except Exception:
        return None


def hyprctl_dispatch(*args: str) -> None:
    run_cmd(["hyprctl", "dispatch", *args], timeout=2.0)


def get_active_monitor_geometry() -> tuple[int, int]:
    rc, out, _ = run_cmd(["hyprctl", "monitors", "-j"], timeout=3.0)
    if rc == 0 and out:
        try:
            monitors = json.loads(out)
            if isinstance(monitors, list) and monitors:
                focused = next((m for m in monitors if m.get("focused")), monitors[0])
                scale = float(focused.get("scale", 1.0) or 1.0)
                w = int(round(float(focused.get("width", 1920)) / scale))
                h = int(round(float(focused.get("height", 1080)) / scale))
                if w >= 640 and h >= 480:
                    return w, h
        except Exception:
            pass
    return 1920, 1080


def backup_user_state() -> dict[str, Any]:
    settings_raw: str | None = None
    if SETTINGS_PATH.exists():
        settings_raw = SETTINGS_PATH.read_text(encoding="utf-8")

    _, wp_raw = qs_ipc("wallpaper", "status")
    wp_status = parse_ipc_json(wp_raw) or {}
    active_wallpaper = wp_status.get("wallpaperPath", "") if isinstance(wp_status, dict) else ""

    _, isl_raw = qs_ipc("island", "status")
    isl_status = parse_ipc_json(isl_raw) or {}
    docked_ids = isl_status.get("dockedIds", []) if isinstance(isl_status, dict) else []
    detached_ids = isl_status.get("detachedIds", []) if isinstance(isl_status, dict) else []

    backup = {
        "timestamp": time.time(),
        "settings_path": str(SETTINGS_PATH),
        "settings_raw": settings_raw,
        "wallpaper_path": active_wallpaper,
        "docked_ids": list(docked_ids),
        "detached_ids": list(detached_ids),
    }
    BACKUP_PATH.write_text(json.dumps(backup, indent=2), encoding="utf-8")
    log(
        f"Backed up state -> {BACKUP_PATH} "
        f"(docked={len(docked_ids)}, detached={len(detached_ids)}, "
        f"wallpaper={Path(active_wallpaper).name if active_wallpaper else 'none'})"
    )
    return backup


def restore_user_state(backup: dict[str, Any]) -> None:
    log("Restoring user state from backup...")
    try:
        close_all_overlays()
    except Exception:
        pass

    settings_raw = backup.get("settings_raw")
    if isinstance(settings_raw, str):
        try:
            SETTINGS_PATH.parent.mkdir(parents=True, exist_ok=True)
            tmp_path = SETTINGS_PATH.with_suffix(".json.trailer-restore")
            tmp_path.write_text(settings_raw, encoding="utf-8")
            os.replace(tmp_path, SETTINGS_PATH)
        except Exception as exc:
            log(f"Warning: failed to restore settings.json: {exc}")

    orig_wp = backup.get("wallpaper_path") or ""
    if orig_wp:
        qs_ipc("wallpaper", "setPath", orig_wp)

    qs_ipc("island", "unpinAll")
    time.sleep(0.15)
    for island_id in backup.get("docked_ids", []):
        qs_ipc("island", "pin", island_id)
    for island_id in backup.get("detached_ids", []):
        qs_ipc("island", "setFloating", island_id, "true")

    log("User state restored.")


def close_all_overlays() -> None:
    qs_ipc("controlcenter", "close")
    qs_ipc("launcher", "close")
    qs_ipc("wallpaper", "closeCarousel")
    qs_ipc("settings", "close")
    qs_ipc("screensaver", "stop")
    qs_ipc("island", "collapse", "")


def pick_terminal_cmd() -> list[str]:
    fish_bin = shutil.which("fish")
    has_fastfetch = shutil.which("fastfetch") is not None
    has_btop = shutil.which("btop") is not None
    has_cava = shutil.which("cava") is not None

    if has_fastfetch and has_btop:
        inner = "fastfetch; sleep 2.2; btop"
    elif has_fastfetch and has_cava:
        inner = "fastfetch; sleep 2.2; cava"
    elif has_fastfetch:
        inner = "fastfetch; sleep 8"
    elif has_btop:
        inner = "btop"
    elif has_cava:
        inner = "cava"
    else:
        inner = "uname -a; sleep 8"

    shell_cmd = [fish_bin, "-c", inner] if fish_bin else ["sh", "-c", inner]

    if shutil.which("foot"):
        return ["foot", "--title", "reticle-trailer-term", *shell_cmd]
    if shutil.which("kitty"):
        return ["kitty", "--title", "reticle-trailer-term", "-e", *shell_cmd]
    if shutil.which("alacritty"):
        return ["alacritty", "--title", "reticle-trailer-term", "-e", *shell_cmd]
    raise RuntimeError("No supported terminal emulator found (foot, kitty, alacritty)")


def start_recorder() -> subprocess.Popen[bytes]:
    if not shutil.which("wf-recorder"):
        raise RuntimeError("wf-recorder is not installed or not in PATH")
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    if OUTPUT_MP4.exists():
        OUTPUT_MP4.unlink()

    cmd = ["wf-recorder", "-r", "60", "-f", str(OUTPUT_MP4)]
    log(f"Starting recorder: {' '.join(cmd)}")
    return subprocess.Popen(
        cmd,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def stop_recorder(proc: subprocess.Popen[bytes] | None) -> None:
    if proc is None:
        return
    if proc.poll() is not None:
        return
    log("Stopping wf-recorder cleanly (SIGINT) to finalize MP4 moov atom...")
    try:
        os.killpg(proc.pid, signal.SIGINT)
    except ProcessLookupError:
        return
    except Exception:
        proc.send_signal(signal.SIGINT)
    try:
        proc.wait(timeout=12.0)
    except subprocess.TimeoutExpired:
        log("wf-recorder did not exit after SIGINT; sending SIGTERM...")
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except Exception:
            proc.terminate()
        try:
            proc.wait(timeout=4.0)
        except subprocess.TimeoutExpired:
            proc.kill()


def stop_process(proc: subprocess.Popen[Any] | None, window_title: str = "") -> None:
    if window_title:
        hyprctl_dispatch("closewindow", f"title:^{window_title}$")
    if proc is None or proc.poll() is not None:
        return
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except Exception:
        try:
            proc.terminate()
        except Exception:
            pass
    try:
        proc.wait(timeout=2.0)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except Exception:
            proc.kill()


def probe_video_duration(path: Path) -> str:
    if not path.exists() or not shutil.which("ffprobe"):
        return "unknown"
    rc, out, _ = run_cmd(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        timeout=5.0,
    )
    if rc == 0 and out:
        try:
            secs = float(out)
            mins = int(secs // 60)
            rem = secs - (mins * 60)
            return f"{secs:.2f}s ({mins}:{rem:05.2f})"
        except ValueError:
            return out
    return "unknown"


def choose_wallpaper_sequence() -> tuple[list[int], str | None]:
    """Return up to 4 distinct static wallpaper indices and an optional direct GIF path."""
    _, raw = qs_ipc("wallpaper", "list")
    items = parse_ipc_json(raw)
    static_indices: list[int] = []
    gif_path: str | None = None

    # Prefer user-supplied GIF in ~/Pictures/Wallpapers if present
    if USER_WALLPAPER_DIR.is_dir():
        user_gifs = sorted(
            p for p in USER_WALLPAPER_DIR.rglob("*")
            if p.is_file() and p.suffix.lower() == ".gif"
        )
        if user_gifs:
            gif_path = str(user_gifs[0])

    if isinstance(items, list) and items:
        non_gif = [int(it["index"]) for it in items if not it.get("isGif")]
        if len(non_gif) <= 4:
            static_indices = non_gif
        else:
            step = max(1, len(non_gif) // 4)
            static_indices = [non_gif[(i * step) % len(non_gif)] for i in range(4)]

        if gif_path is None:
            for it in items:
                if it.get("isGif") and it.get("path"):
                    gif_path = str(it["path"])
                    break

    if not static_indices:
        static_indices = [0, 1, 2, 3]

    return static_indices, gif_path


def compute_flood_positions(count: int, screen_w: int, screen_h: int) -> list[tuple[int, int]]:
    """Compute a dynamic staggered grid + cascade layout filling the screen cleanly."""
    cols = 4
    rows = max(1, math.ceil(count / cols))
    margin_x = max(40, int(screen_w * 0.04))
    margin_top = 86
    margin_bottom = max(60, int(screen_h * 0.08))

    usable_w = max(400, screen_w - (margin_x * 2) - 260)
    usable_h = max(300, screen_h - margin_top - margin_bottom - 180)

    positions: list[tuple[int, int]] = []
    for idx in range(count):
        col = idx % cols
        row = idx // cols
        x_frac = col / max(1, cols - 1)
        y_frac = row / max(1, rows - 1) if rows > 1 else 0.5
        # Subtle organic stagger so the flood feels energetic rather than stiff
        stagger_x = 22 if (row % 2 == 1) else -14
        stagger_y = 18 if (col % 2 == 1) else -10
        x = int(max(24, min(screen_w - 300, margin_x + x_frac * usable_w + stagger_x)))
        y = int(max(68, min(screen_h - 210, margin_top + y_frac * usable_h + stagger_y)))
        positions.append((x, y))
    return positions


class Pacer:
    """Monotonic-clock choreography pacer so total runtime lands cleanly at 80s."""

    def __init__(self) -> None:
        self.t0 = time.monotonic()

    def elapsed(self) -> float:
        return time.monotonic() - self.t0

    def wait_until(self, target_sec: float) -> None:
        remaining = target_sec - self.elapsed()
        if remaining > 0:
            time.sleep(remaining)

    def sleep(self, sec: float) -> None:
        if sec > 0:
            time.sleep(sec)


def main() -> int:
    # Convert SIGTERM into KeyboardInterrupt so try/finally always runs
    def _handle_sigterm(_signum: int, _frame: Any) -> None:
        raise KeyboardInterrupt("SIGTERM received")

    signal.signal(signal.SIGTERM, _handle_sigterm)

    backup = backup_user_state()
    recorder: subprocess.Popen[bytes] | None = None
    term_proc: subprocess.Popen[Any] | None = None

    try:
        screen_w, screen_h = get_active_monitor_geometry()
        log(f"Detected logical monitor geometry: {screen_w}x{screen_h}")

        # Pre-flight clean canvas before starting recorder
        close_all_overlays()
        qs_ipc("island", "unpinAll")
        qs_ipc("wallpaper", "refresh")
        time.sleep(0.45)

        # =====================================================================
        # ACT 1 (0:00–0:03) — Clean Canvas & Start Recorder
        # =====================================================================
        recorder = start_recorder()
        pacer = Pacer()
        log("0:00–0:03 | Act 1: Clean canvas")
        pacer.wait_until(3.0)

        # =====================================================================
        # ACT 2 (0:03–0:15) — Rapid Island Pinning
        # =====================================================================
        log("0:03–0:15 | Act 2: Control Center tour & rapid island pinning")
        qs_ipc("controlcenter", "open")
        pacer.wait_until(3.55)

        # Crisp zero-twitch tab tour
        for i, tab in enumerate(CC_TOUR_TABS):
            qs_ipc("controlcenter", "setTab", tab)
            pacer.wait_until(3.55 + (i + 1) * 0.36)

        # Rapidly pin all 15 islands (~0.30s each)
        pin_start = max(pacer.elapsed(), 6.1)
        for i, island_id in enumerate(TRAILER_ISLANDS):
            qs_ipc("island", "pin", island_id)
            pacer.wait_until(pin_start + (i + 1) * 0.30)

        # Hold briefly to show active badge + populated bar, then close Control Center
        pacer.wait_until(13.8)
        qs_ipc("controlcenter", "close")
        pacer.wait_until(15.0)

        # =====================================================================
        # ACT 3 (0:15–0:36) — Island Playground & Screen Flood
        # =====================================================================
        log("0:15–0:36 | Act 3: Extended/expanded island tour & floating screen flood")

        # Extended stage previews
        for i, island_id in enumerate(["clock", "cpu", "weather", "wanda"]):
            qs_ipc("island", "extend", island_id)
            pacer.wait_until(15.0 + (i + 1) * 0.75)

        # Expanded stage previews
        for i, island_id in enumerate(["iss", "flights", "stocks", "pacman"]):
            qs_ipc("island", "expand", island_id)
            pacer.wait_until(18.0 + (i + 1) * 1.15)

        qs_ipc("island", "collapse", "")
        pacer.wait_until(23.0)

        # Pop islands out into floating windows and cascade them across the screen
        positions = compute_flood_positions(len(FLOOD_ISLANDS), screen_w, screen_h)
        flood_start = pacer.elapsed()
        for i, (island_id, (px, py)) in enumerate(zip(FLOOD_ISLANDS, positions)):
            qs_ipc("island", "setFloating", island_id, "true")
            time.sleep(0.18)
            hyprctl_dispatch(
                "movewindowpixel",
                f"exact {px} {py},title:^reticle-island:{island_id}$",
            )
            pacer.wait_until(flood_start + (i + 1) * 0.55)

        # Second positioning pass in case any LazyLoader window resized slightly after map
        for island_id, (px, py) in zip(FLOOD_ISLANDS, positions):
            hyprctl_dispatch(
                "movewindowpixel",
                f"exact {px} {py},title:^reticle-island:{island_id}$",
            )

        # Hold the full dynamic floating flood for visual punch
        pacer.wait_until(33.6)

        # Cleanly dismiss floating windows and unpin
        qs_ipc("island", "closeAllFloating")
        pacer.wait_until(34.5)
        qs_ipc("island", "unpinAll")
        pacer.wait_until(36.0)

        # =====================================================================
        # ACT 4 (0:36–0:46) — Terminal & Rice Showcase
        # =====================================================================
        log("0:36–0:46 | Act 4: Terminal & rice showcase (fastfetch -> btop)")
        try:
            term_cmd = pick_terminal_cmd()
            term_proc = subprocess.Popen(
                term_cmd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except Exception as exc:
            log(f"Warning: terminal launch skipped: {exc}")

        pacer.wait_until(45.3)
        stop_process(term_proc, window_title="reticle-trailer-term")
        term_proc = None
        pacer.wait_until(46.0)

        # =====================================================================
        # ACT 5 (0:46–0:54) — App Launcher Tour
        # =====================================================================
        log("0:46–0:54 | Act 5: App Launcher search tour")
        qs_ipc("launcher", "open")
        pacer.wait_until(46.8)

        for i, query in enumerate(LAUNCHER_QUERIES):
            qs_ipc("launcher", "setQuery", query)
            pacer.wait_until(46.8 + (i + 1) * 1.62)

        qs_ipc("launcher", "close")
        pacer.wait_until(54.0)

        # =====================================================================
        # ACT 6 (0:54–1:06) — Wallpaper Carousel & Playable GIF
        # =====================================================================
        log("0:54–1:06 | Act 6: Wallpaper carousel, matugen shifts & full-screen GIF")
        static_indices, gif_path = choose_wallpaper_sequence()

        qs_ipc("wallpaper", "openCarousel")
        pacer.wait_until(54.8)

        for i, idx in enumerate(static_indices[:4]):
            qs_ipc("wallpaper", "setByIndex", idx)
            pacer.wait_until(54.8 + (i + 1) * 1.45)

        # Switch to animated GIF wallpaper and dismiss carousel for 4s+ full-screen playback
        if gif_path:
            qs_ipc("wallpaper", "setPath", gif_path)
        else:
            qs_ipc("wallpaper", "setFirstGif")
        pacer.wait_until(61.4)
        qs_ipc("wallpaper", "closeCarousel")
        pacer.wait_until(66.0)

        # =====================================================================
        # ACT 7 (1:06–1:19) — Reticle Settings Showcase
        # =====================================================================
        log("1:06–1:19 | Act 7: Reticle Settings tour (Appearance -> Power -> Keybinds -> Appearance)")
        qs_ipc("settings", "openCategory", "appearance")
        pacer.wait_until(69.8)

        qs_ipc("settings", "openCategory", "power")
        pacer.wait_until(72.6)

        qs_ipc("settings", "openCategory", "keybinds")
        pacer.wait_until(75.4)

        qs_ipc("settings", "openCategory", "appearance")
        pacer.wait_until(78.2)

        qs_ipc("settings", "close")
        pacer.wait_until(79.0)

        # =====================================================================
        # ACT 8 (1:19–1:20) — Clean Finale & Stop
        # =====================================================================
        log("1:19–1:20 | Act 8: Clean desktop finale")
        pacer.wait_until(80.0)

    except KeyboardInterrupt:
        log("Interrupted by user — finalizing video and restoring state...")
    finally:
        stop_process(term_proc, window_title="reticle-trailer-term")
        stop_recorder(recorder)
        restore_user_state(backup)

    duration_str = probe_video_duration(OUTPUT_MP4)
    log(f"Output video : {OUTPUT_MP4}")
    log(f"Video duration: {duration_str}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
