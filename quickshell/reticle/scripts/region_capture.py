#!/usr/bin/env python3
"""Reticle Shell region capture helper for QR decoding, Tesseract OCR, and Screenshots.

Usage:
    python3 region_capture.py <qr|ocr> [--no-delay]
    python3 region_capture.py screenshot-region [--accent RRGGBB] [--delay SEC] [--no-delay]
    python3 region_capture.py screenshot-window [--immediate] [--accent RRGGBB] [--delay SEC] [--no-delay]
    python3 region_capture.py screenshot-full [--all] [--delay SEC] [--no-delay]

Outputs a single JSON object on stdout describing the outcome and copies
decoded/extracted text or captured PNG screenshots to the Wayland clipboard via wl-copy.
"""

from __future__ import annotations

import datetime
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time


DEFAULT_SLURP_BORDER = "FFFFFFCC"
SLURP_BG = "00000088"
DISMISS_DELAY_SEC = 0.16


def emit(payload: dict) -> int:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()
    return 0


def make_preview(text: str, limit: int = 60) -> str:
    single = re.sub(r"\s+", " ", text).strip()
    return single[:limit]


def normalize_hex_rgb(raw: str | None) -> str:
    if not raw:
        return ""
    cleaned = raw.strip().lstrip("#")
    if re.fullmatch(r"[0-9A-Fa-f]{6}", cleaned):
        return cleaned.upper()
    if re.fullmatch(r"[0-9A-Fa-f]{8}", cleaned):
        return cleaned[:6].upper()
    return ""


def build_slurp_cmd(accent_hex: str | None = None, restrict_boxes: bool = False) -> list[str]:
    rgb = normalize_hex_rgb(accent_hex)
    border = f"{rgb}EE" if rgb else DEFAULT_SLURP_BORDER
    cmd = ["slurp"]
    if restrict_boxes:
        cmd.append("-r")
    cmd.extend(["-b", SLURP_BG, "-c", border, "-w", "2"])
    return cmd


def copy_to_clipboard(text: str) -> None:
    # Detach stdout/stderr to DEVNULL so wl-copy's background clipboard server
    # never inherits open pipes and blocks subprocess completion.
    subprocess.run(
        ["wl-copy"],
        input=text.encode("utf-8"),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def copy_png_to_clipboard(png_bytes: bytes) -> None:
    subprocess.run(
        ["wl-copy", "--type", "image/png"],
        input=png_bytes,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def png_dimensions(png_bytes: bytes) -> tuple[int, int]:
    if len(png_bytes) >= 24 and png_bytes[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", png_bytes[16:24])
        return int(w), int(h)
    return 0, 0


def select_region(accent_hex: str | None = None) -> str | None:
    # CRITICAL: Redirect stdin to DEVNULL. When spawned from Quickshell Process,
    # stdin is an open non-TTY pipe; without DEVNULL, slurp blocks forever in
    # read(0) waiting for predefined boxes on stdin and never opens the overlay.
    proc = subprocess.run(
        build_slurp_cmd(accent_hex=accent_hex, restrict_boxes=False),
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        err = (proc.stderr or "").strip()
        if err and "cancelled" not in err.lower():
            sys.stderr.write(f"slurp error (rc={proc.returncode}): {err}\n")
            sys.stderr.flush()
        return None
    geometry = (proc.stdout or "").strip()
    return geometry if geometry else None


def hyprctl_json(subcmd: str):
    if shutil.which("hyprctl") is None:
        return None
    proc = subprocess.run(
        ["hyprctl", subcmd, "-j"],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0 or not proc.stdout:
        return None
    try:
        return json.loads(proc.stdout)
    except Exception:
        return None


def get_focused_monitor_name() -> str | None:
    monitors = hyprctl_json("monitors")
    if not isinstance(monitors, list):
        return None
    for mon in monitors:
        if isinstance(mon, dict) and mon.get("focused") is True and mon.get("name"):
            return str(mon["name"])
    for mon in monitors:
        if isinstance(mon, dict) and mon.get("name"):
            return str(mon["name"])
    return None


def get_active_window_geometry() -> str | None:
    win = hyprctl_json("activewindow")
    if not isinstance(win, dict):
        return None
    at = win.get("at")
    size = win.get("size")
    if (
        isinstance(at, list)
        and len(at) == 2
        and isinstance(size, list)
        and len(size) == 2
        and int(size[0]) > 0
        and int(size[1]) > 0
    ):
        return f"{int(at[0])},{int(at[1])} {int(size[0])}x{int(size[1])}"
    return None


def select_window_geometry(accent_hex: str | None = None, immediate: bool = False) -> str | None:
    if immediate:
        return get_active_window_geometry()

    monitors = hyprctl_json("monitors")
    clients = hyprctl_json("clients")
    active_ws_ids: set[int] = set()
    if isinstance(monitors, list):
        for mon in monitors:
            if not isinstance(mon, dict):
                continue
            aw = mon.get("activeWorkspace")
            if isinstance(aw, dict) and aw.get("id") is not None:
                active_ws_ids.add(int(aw["id"]))
            sw = mon.get("specialWorkspace")
            if isinstance(sw, dict) and sw.get("id") not in (None, 0):
                active_ws_ids.add(int(sw["id"]))

    boxes: list[str] = []
    if isinstance(clients, list):
        for client in clients:
            if not isinstance(client, dict):
                continue
            if not client.get("mapped") or client.get("hidden"):
                continue
            ws = client.get("workspace")
            ws_id = int(ws["id"]) if isinstance(ws, dict) and ws.get("id") is not None else None
            if active_ws_ids and ws_id not in active_ws_ids:
                continue
            at = client.get("at")
            size = client.get("size")
            if not (
                isinstance(at, list)
                and len(at) == 2
                and isinstance(size, list)
                and len(size) == 2
            ):
                continue
            w, h = int(size[0]), int(size[1])
            if w <= 0 or h <= 0:
                continue
            x, y = int(at[0]), int(at[1])
            label = str(client.get("class") or client.get("title") or "window").replace("\n", " ").strip()
            boxes.append(f"{x},{y} {w}x{h} {label}")

    if not boxes:
        return get_active_window_geometry() or select_region(accent_hex=accent_hex)

    proc = subprocess.run(
        build_slurp_cmd(accent_hex=accent_hex, restrict_boxes=True),
        input=("\n".join(boxes) + "\n"),
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        err = (proc.stderr or "").strip()
        if err and "cancelled" not in err.lower():
            sys.stderr.write(f"slurp window error (rc={proc.returncode}): {err}\n")
            sys.stderr.flush()
        return None
    geometry = (proc.stdout or "").strip()
    return geometry if geometry else None


def capture_png_bytes(geometry: str | None = None, output_name: str | None = None) -> bytes | None:
    cmd = ["grim"]
    if geometry:
        cmd.extend(["-g", geometry])
    elif output_name:
        cmd.extend(["-o", output_name])
    cmd.append("-")

    proc = subprocess.run(
        cmd,
        stdin=subprocess.DEVNULL,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0 or not proc.stdout:
        err = (proc.stderr or b"").decode("utf-8", errors="replace").strip()
        if err:
            sys.stderr.write(f"grim error (rc={proc.returncode}): {err}\n")
            sys.stderr.flush()
        return None
    return proc.stdout


def save_screenshot_png(png_bytes: bytes) -> tuple[str, str]:
    screenshots_dir = os.path.join(os.path.expanduser("~"), "Pictures", "Screenshots")
    os.makedirs(screenshots_dir, exist_ok=True)

    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    base_name = f"reticle-{stamp}.png"
    target_path = os.path.join(screenshots_dir, base_name)
    counter = 1
    while os.path.exists(target_path):
        base_name = f"reticle-{stamp}-{counter}.png"
        target_path = os.path.join(screenshots_dir, base_name)
        counter += 1

    fd, tmp_path = tempfile.mkstemp(prefix=".reticle-shot-", suffix=".png", dir=screenshots_dir)
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(png_bytes)
        os.replace(tmp_path, target_path)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise

    return target_path, base_name


def decode_qr(png_bytes: bytes) -> str:
    # Prefer pure in-memory stdin decoding via "-" (zero temp files on disk).
    proc = subprocess.run(
        ["zbarimg", "--quiet", "--raw", "-"],
        input=png_bytes,
        capture_output=True,
        check=False,
    )
    # zbarimg exit codes: 0 = decoded, 4 = no barcode found in image.
    if proc.returncode in (0, 4):
        return (proc.stdout or b"").decode("utf-8", errors="replace").rstrip("\r\n")

    # Fallback for zbarimg builds where "-" stdin is unsupported.
    with tempfile.NamedTemporaryFile(suffix=".png", delete=True) as tmp:
        tmp.write(png_bytes)
        tmp.flush()
        fallback = subprocess.run(
            ["zbarimg", "--quiet", "--raw", tmp.name],
            capture_output=True,
            check=False,
        )
        if fallback.returncode in (0, 4):
            return (fallback.stdout or b"").decode("utf-8", errors="replace").rstrip("\r\n")

    return ""


def detect_tesseract_langs() -> list[str]:
    proc = subprocess.run(
        ["tesseract", "--list-langs"],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        check=False,
    )
    combined = f"{proc.stdout or ''}\n{proc.stderr or ''}"
    langs: set[str] = set()
    for line in combined.splitlines():
        token = line.strip()
        if not token or token.lower().startswith("list of available"):
            continue
        langs.add(token)

    if "eng" in langs and "ell" in langs:
        return ["-l", "eng+ell"]
    if "eng" in langs:
        return ["-l", "eng"]
    return []


def clean_ocr_text(raw: str) -> str:
    normalized = raw.replace("\r\n", "\n").replace("\r", "\n")
    lines = [line.rstrip() for line in normalized.split("\n")]
    joined = "\n".join(lines).strip()
    return re.sub(r"\n{3,}", "\n\n", joined)


def extract_ocr(png_bytes: bytes) -> str:
    lang_args = detect_tesseract_langs()
    cmd = ["tesseract", "stdin", "stdout", *lang_args, "--psm", "6"]
    proc = subprocess.run(
        cmd,
        input=png_bytes,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        return ""
    raw = (proc.stdout or b"").decode("utf-8", errors="replace")
    return clean_ocr_text(raw)


def parse_args(argv: list[str]) -> tuple[str, dict]:
    opts = {
        "no_delay": False,
        "immediate": False,
        "all_outputs": False,
        "accent": "",
        "delay": 0.0,
    }
    positional: list[str] = []
    i = 1
    while i < len(argv):
        arg = argv[i]
        if arg == "--no-delay":
            opts["no_delay"] = True
            i += 1
        elif arg == "--immediate":
            opts["immediate"] = True
            i += 1
        elif arg == "--all":
            opts["all_outputs"] = True
            i += 1
        elif arg == "--accent" and i + 1 < len(argv):
            opts["accent"] = argv[i + 1]
            i += 2
        elif arg == "--delay" and i + 1 < len(argv):
            try:
                opts["delay"] = max(0.0, min(15.0, float(argv[i + 1])))
            except ValueError:
                opts["delay"] = 0.0
            i += 2
        else:
            positional.append(arg)
            i += 1
    mode = positional[0] if len(positional) == 1 else ""
    return mode, opts


def run_screenshot(mode: str, opts: dict) -> int:
    short_mode = mode.replace("screenshot-", "")
    required = ["grim", "wl-copy"]
    if mode in ("screenshot-region", "screenshot-window") and not opts["immediate"]:
        required.append("slurp")

    missing = [dep for dep in required if shutil.which(dep) is None]
    if missing:
        return emit({"status": "missing_dep", "mode": short_mode, "missing": missing})

    if not opts["no_delay"]:
        time.sleep(DISMISS_DELAY_SEC)

    png_bytes: bytes | None = None

    if mode == "screenshot-region":
        geometry = select_region(accent_hex=opts["accent"])
        if not geometry:
            return emit({"status": "cancelled", "mode": "region"})
        if opts["delay"] > 0:
            time.sleep(opts["delay"])
        png_bytes = capture_png_bytes(geometry=geometry)
    elif mode == "screenshot-window":
        if opts["immediate"] and opts["delay"] > 0:
            time.sleep(opts["delay"])
        geometry = select_window_geometry(
            accent_hex=opts["accent"],
            immediate=opts["immediate"],
        )
        if not geometry:
            return emit({"status": "cancelled", "mode": "window"})
        if not opts["immediate"] and opts["delay"] > 0:
            time.sleep(opts["delay"])
        png_bytes = capture_png_bytes(geometry=geometry)
    elif mode == "screenshot-full":
        if opts["delay"] > 0:
            time.sleep(opts["delay"])
        output_name = None if opts["all_outputs"] else get_focused_monitor_name()
        png_bytes = capture_png_bytes(output_name=output_name)

    if not png_bytes:
        return emit({"status": "error", "mode": short_mode, "error": "capture_failed"})

    try:
        saved_path, filename = save_screenshot_png(png_bytes)
    except Exception as exc:
        return emit({"status": "error", "mode": short_mode, "error": f"save_failed:{exc}"})

    copy_png_to_clipboard(png_bytes)
    width, height = png_dimensions(png_bytes)

    return emit(
        {
            "status": "ok",
            "mode": short_mode,
            "path": saved_path,
            "filename": filename,
            "width": width,
            "height": height,
            "fileSize": len(png_bytes),
        }
    )


def main(argv: list[str]) -> int:
    mode, opts = parse_args(argv)

    if mode in ("screenshot-region", "screenshot-window", "screenshot-full"):
        return run_screenshot(mode, opts)

    if mode not in ("qr", "ocr"):
        emit({"status": "error", "mode": mode, "error": "invalid_mode"})
        return 2

    required = ["slurp", "grim", "wl-copy", "zbarimg" if mode == "qr" else "tesseract"]
    missing = [dep for dep in required if shutil.which(dep) is None]
    if missing:
        return emit({"status": "missing_dep", "mode": mode, "missing": missing})

    if not opts["no_delay"]:
        time.sleep(DISMISS_DELAY_SEC)

    geometry = select_region(accent_hex=opts["accent"])
    if not geometry:
        return emit({"status": "cancelled", "mode": mode})

    png_bytes = capture_png_bytes(geometry=geometry)
    if not png_bytes:
        return emit({"status": "error", "mode": mode, "error": "capture_failed"})

    if mode == "qr":
        decoded = decode_qr(png_bytes)
        if not decoded.strip():
            return emit({"status": "empty", "mode": "qr", "preview": ""})
        copy_to_clipboard(decoded)
        return emit({
            "status": "ok",
            "mode": "qr",
            "preview": make_preview(decoded),
        })

    extracted = extract_ocr(png_bytes)
    if not extracted:
        return emit({"status": "empty", "mode": "ocr", "preview": "", "charCount": 0})
    copy_to_clipboard(extracted)
    return emit({
        "status": "ok",
        "mode": "ocr",
        "preview": make_preview(extracted),
        "charCount": len(extracted),
    })


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
