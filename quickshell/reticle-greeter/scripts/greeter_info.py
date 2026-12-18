#!/usr/bin/env python3
"""Zero-dependency system discovery & runtime helper for Reticle Greeter.

Usage:
  greeter_info.py                  -> JSON bundle (users, sessions, wallpaper, theme, keyboard, capsLock)
  greeter_info.py --kb-only        -> JSON { keyboardLayout, capsLock }
  greeter_info.py --switch-kb      -> Cycle Hyprland keyboard layout & print updated JSON
"""

from __future__ import annotations

import json
import os
import pwd
import shlex
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

GREETER_ROOT = Path(__file__).resolve().parent.parent
LIVE_STATE_DIR = Path("/var/lib/reticle-greeter")
SYSTEM_SHARE_DIR = Path("/usr/share/reticle-greeter")

INVALID_SHELL_SUFFIXES = (
    "/nologin",
    "/false",
    "/sync",
    "/halt",
    "/shutdown",
    "/git-shell",
)

LAYOUT_CODE_MAP = {
    "english": "US",
    "us": "US",
    "greek": "GR",
    "gr": "GR",
    "german": "DE",
    "de": "DE",
    "french": "FR",
    "fr": "FR",
    "spanish": "ES",
    "es": "ES",
    "italian": "IT",
    "it": "IT",
    "uk": "UK",
    "gb": "UK",
    "russian": "RU",
    "ru": "RU",
    "japanese": "JP",
    "jp": "JP",
    "korean": "KR",
    "kr": "KR",
    "portuguese": "PT",
    "pt": "PT",
    "dutch": "NL",
    "nl": "NL",
    "swedish": "SE",
    "se": "SE",
    "polish": "PL",
    "pl": "PL",
    "turkish": "TR",
    "tr": "TR",
    "ukrainian": "UA",
    "ua": "UA",
}


def discover_users() -> list[dict[str, Any]]:
    users: list[dict[str, Any]] = []
    for entry in sorted(pwd.getpwall(), key=lambda p: p.pw_uid):
        if entry.pw_uid < 1000 or entry.pw_uid > 60000:
            continue
        shell = (entry.pw_shell or "").strip()
        if not shell or any(shell.endswith(sfx) for sfx in INVALID_SHELL_SUFFIXES):
            continue
        gecos = (entry.pw_gecos or "").split(",")[0].strip()
        display = gecos if gecos else entry.pw_name
        initial = (display[0] if display else entry.pw_name[0]).upper()
        users.append(
            {
                "username": entry.pw_name,
                "fullName": display,
                "uid": entry.pw_uid,
                "home": entry.pw_dir,
                "initial": initial,
            }
        )
    return users


def _parse_desktop_file(path: Path) -> dict[str, Any] | None:
    in_entry = False
    name = ""
    exec_cmd = ""
    try_exec = ""
    desktop_names = ""
    hidden = False

    try:
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return None

    for raw in lines:
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            in_entry = line == "[Desktop Entry]"
            continue
        if not in_entry or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if key == "Name" and not name:
            name = val
        elif key == "Exec" and not exec_cmd:
            exec_cmd = val
        elif key == "TryExec" and not try_exec:
            try_exec = val
        elif key == "DesktopNames" and not desktop_names:
            desktop_names = val
        elif key in ("Hidden", "NoDisplay") and val.lower() == "true":
            hidden = True

    if hidden or not name or not exec_cmd:
        return None
    if try_exec and not (Path(try_exec).is_file() or shutil.which(try_exec)):
        return None

    try:
        argv = shlex.split(exec_cmd)
    except ValueError:
        argv = exec_cmd.split()
    if not argv:
        return None

    # Normalize bare Hyprland invocation to start-hyprland when available
    if Path(argv[0]).name == "Hyprland":
        start_hypr = shutil.which("start-hyprland") or (
            "/usr/bin/start-hyprland" if Path("/usr/bin/start-hyprland").is_file() else ""
        )
        if start_hypr:
            argv = [start_hypr] + (["--"] + argv[1:] if len(argv) > 1 else [])
            exec_cmd = " ".join(shlex.quote(a) for a in argv)

    desktop = desktop_names.split(";")[0].strip() if desktop_names else name
    return {
        "id": path.stem,
        "name": name,
        "exec": exec_cmd,
        "argv": argv,
        "desktopName": desktop or "Hyprland",
    }


def _session_priority(session: dict[str, Any]) -> tuple[int, str]:
    sid = session["id"].lower()
    sname = session["name"].lower()
    if sid == "hyprland":
        return (0, sname)
    if sid == "hyprland-uwsm":
        return (1, sname)
    if "hyprland" in sid or "hyprland" in sname:
        return (2, sname)
    return (10, sname)


def discover_sessions() -> list[dict[str, Any]]:
    sessions_dir = Path("/usr/share/wayland-sessions")
    sessions: list[dict[str, Any]] = []
    if sessions_dir.is_dir():
        for desktop_file in sorted(sessions_dir.glob("*.desktop")):
            parsed = _parse_desktop_file(desktop_file)
            if parsed:
                sessions.append(parsed)
    sessions.sort(key=_session_priority)
    if not sessions:
        hypr_bin = shutil.which("start-hyprland") or "/usr/bin/start-hyprland"
        sessions.append(
            {
                "id": "hyprland",
                "name": "Hyprland",
                "exec": hypr_bin,
                "argv": [hypr_bin],
                "desktopName": "Hyprland",
            }
        )
    return sessions


def resolve_wallpaper() -> str:
    candidates = [
        LIVE_STATE_DIR / "wallpaper.png",
        SYSTEM_SHARE_DIR / "wallpaper.png",
        GREETER_ROOT / "wallpaper.png",
        GREETER_ROOT / "assets" / "01-obsidian-reticle.png",
    ]
    for path in candidates:
        try:
            if path.is_file() and path.stat().st_size > 0 and os.access(path, os.R_OK):
                return str(path)
        except OSError:
            continue
    return ""


def load_theme() -> dict[str, Any]:
    defaults: dict[str, Any] = {
        "accent": "#0A84FF",
        "accentSoft": "#16243A",
        "accentText": "#FFFFFF",
        "surfaceTint": "#07080B",
        "borderActive": "#0A84FF",
        "mode": "obsidian",
        "lastUser": "",
        "kbLayout": "",
        "kbVariant": "",
        "kbOptions": "",
    }
    candidates = [
        LIVE_STATE_DIR / "theme.json",
        SYSTEM_SHARE_DIR / "theme.json",
        GREETER_ROOT / "theme.json",
    ]
    for path in candidates:
        try:
            if path.is_file() and os.access(path, os.R_OK):
                data = json.loads(path.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    merged = dict(defaults)
                    merged.update({k: v for k, v in data.items() if v is not None})
                    return merged
        except (OSError, json.JSONDecodeError):
            continue
    return defaults


def read_caps_lock() -> bool:
    leds_dir = Path("/sys/class/leds")
    if not leds_dir.is_dir():
        return False
    for led in leds_dir.glob("*::capslock"):
        bright = led / "brightness"
        try:
            if bright.is_file() and bright.read_text(encoding="utf-8").strip() == "1":
                return True
        except OSError:
            continue
    return False


def _abbreviate_keymap(name: str) -> str:
    raw = (name or "").strip()
    if not raw:
        return "US"
    low = raw.lower()
    for key, code in LAYOUT_CODE_MAP.items():
        if low == key or low.startswith(key + " ") or low.startswith(key + "(") or f"({key})" in low:
            return code
    token = raw.split("(")[0].strip().split()[0]
    return token[:2].upper() if len(token) >= 2 else "US"


def read_keyboard_layout() -> str:
    if not shutil.which("hyprctl") or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return "US"
    try:
        proc = subprocess.run(
            ["hyprctl", "devices", "-j"],
            capture_output=True,
            text=True,
            timeout=2.0,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return "US"
        data = json.loads(proc.stdout)
        keyboards = data.get("keyboards") or []
        main_kb = next((k for k in keyboards if k.get("main")), None)
        if main_kb and main_kb.get("active_keymap"):
            return _abbreviate_keymap(str(main_kb["active_keymap"]))
        for kb in keyboards:
            if kb.get("active_keymap"):
                return _abbreviate_keymap(str(kb["active_keymap"]))
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        pass
    return "US"


def _lua_quote(val: str) -> str:
    return '"' + val.replace("\\", "\\\\").replace('"', '\\"') + '"'


def apply_synced_keyboard_layout(theme: dict[str, Any]) -> None:
    """Apply user-synced Hyprland kb_layout inside the isolated greeter compositor."""
    if not os.environ.get("GREETD_SOCK"):
        return
    if not shutil.which("hyprctl") or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return
    kb_layout = str(theme.get("kbLayout") or "").strip()
    if not kb_layout:
        return
    kb_variant = str(theme.get("kbVariant") or "").strip()
    kb_options = str(theme.get("kbOptions") or "").strip()
    lua_fields = [f"kb_layout = {_lua_quote(kb_layout)}"]
    if kb_variant:
        lua_fields.append(f"kb_variant = {_lua_quote(kb_variant)}")
    if kb_options:
        lua_fields.append(f"kb_options = {_lua_quote(kb_options)}")
    lua_expr = "hl.config({ input = { " + ", ".join(lua_fields) + " } })"
    try:
        proc = subprocess.run(
            ["hyprctl", "eval", lua_expr],
            capture_output=True,
            text=True,
            timeout=2.0,
            check=False,
        )
        if proc.returncode == 0 and "error" not in (proc.stdout + proc.stderr).lower():
            return
        # Fallback for non-Lua Hyprland builds
        batch = [f"keyword input:kb_layout {kb_layout}"]
        if kb_variant:
            batch.append(f"keyword input:kb_variant {kb_variant}")
        if kb_options:
            batch.append(f"keyword input:kb_options {kb_options}")
        subprocess.run(
            ["hyprctl", "--batch", " ; ".join(batch)],
            capture_output=True,
            timeout=2.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def switch_keyboard_layout() -> None:
    if not shutil.which("hyprctl") or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return
    try:
        subprocess.run(
            ["hyprctl", "switchxkblayout", "all", "next"],
            capture_output=True,
            timeout=2.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def main(argv: list[str]) -> int:
    if "--kb-only" in argv:
        print(
            json.dumps(
                {
                    "keyboardLayout": read_keyboard_layout(),
                    "capsLock": read_caps_lock(),
                }
            )
        )
        return 0

    if "--switch-kb" in argv:
        switch_keyboard_layout()
        print(
            json.dumps(
                {
                    "keyboardLayout": read_keyboard_layout(),
                    "capsLock": read_caps_lock(),
                }
            )
        )
        return 0

    theme = load_theme()
    apply_synced_keyboard_layout(theme)
    users = discover_users()
    sessions = discover_sessions()

    default_user_idx = 0
    last_user = str(theme.get("lastUser") or "").strip()
    if last_user:
        for idx, u in enumerate(users):
            if u["username"] == last_user:
                default_user_idx = idx
                break

    payload = {
        "users": users,
        "defaultUserIndex": default_user_idx,
        "sessions": sessions,
        "defaultSessionIndex": 0,
        "wallpaper": resolve_wallpaper(),
        "theme": theme,
        "keyboardLayout": read_keyboard_layout(),
        "capsLock": read_caps_lock(),
    }
    print(json.dumps(payload))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
