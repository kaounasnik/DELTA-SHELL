#!/usr/bin/env python3
"""Reticle Shell — Accessibility & Ergonomics backend.

Persists accessibility preferences into ~/.config/reticle/settings.json,
writes ~/.config/hypr/reticle-a11y.lua (Hyprland 0.57.2+ Lua syntax),
and applies live compositor + gsettings updates.

Subcommands:
    a11y_apply.py status
    a11y_apply.py write-lua [json_or_-]
    a11y_apply.py apply [json_or_-]
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

DEFAULT_TEXT_SCALE = 1.0
MIN_TEXT_SCALE = 0.85
MAX_TEXT_SCALE = 1.35

DEFAULT_CURSOR_SIZE = 24
MIN_CURSOR_SIZE = 18
MAX_CURSOR_SIZE = 48

DEFAULT_CURSOR_THEME = ""
DEFAULT_HIGH_CONTRAST_BORDERS = False
DEFAULT_FOCUS_RING = False
DEFAULT_REDUCE_MOTION = False


def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".config")


def settings_json_path() -> Path:
    return config_base_dir() / "reticle" / "settings.json"


def hypr_config_dir() -> Path:
    return config_base_dir() / "hypr"


def a11y_lua_path() -> Path:
    return hypr_config_dir() / "reticle-a11y.lua"


def atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(content, encoding="utf-8")
    os.replace(tmp, path)


def run_cmd(cmd: list[str], timeout: float = 3.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, "", str(exc)


def load_settings_json() -> dict[str, Any]:
    path = settings_json_path()
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def save_settings_json(data: dict[str, Any]) -> None:
    atomic_write_text(
        settings_json_path(),
        json.dumps(data, indent=2, ensure_ascii=False) + "\n",
    )


def clamp_text_scale(val: Any) -> float:
    try:
        num = float(val)
    except (TypeError, ValueError):
        return DEFAULT_TEXT_SCALE
    if num != num:  # NaN check
        return DEFAULT_TEXT_SCALE
    clamped = max(MIN_TEXT_SCALE, min(MAX_TEXT_SCALE, num))
    return round(clamped, 2)


def clamp_cursor_size(val: Any) -> int:
    try:
        num = int(round(float(val)))
    except (TypeError, ValueError):
        return DEFAULT_CURSOR_SIZE
    return max(MIN_CURSOR_SIZE, min(MAX_CURSOR_SIZE, num))


def as_bool(val: Any, default: bool = False) -> bool:
    if isinstance(val, bool):
        return val
    if isinstance(val, (int, float)):
        return bool(val)
    if isinstance(val, str):
        low = val.strip().lower()
        if low in ("true", "1", "yes", "on"):
            return True
        if low in ("false", "0", "no", "off"):
            return False
    return default


def lua_escape(val: str) -> str:
    return (
        val.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )


def scan_cursor_themes() -> list[str]:
    themes: set[str] = set()
    icon_roots = [
        Path("/usr/share/icons"),
        Path.home() / ".local" / "share" / "icons",
    ]
    for root in icon_roots:
        if not root.is_dir():
            continue
        try:
            for entry in root.iterdir():
                try:
                    if entry.is_dir() and (entry / "cursors").is_dir():
                        themes.add(entry.name)
                except OSError:
                    continue
        except OSError:
            continue
    return sorted(themes, key=lambda s: (s.lower(), s))


def gsettings_get(key: str) -> str | None:
    if not shutil.which("gsettings"):
        return None
    rc, out, _ = run_cmd(
        ["gsettings", "get", "org.gnome.desktop.interface", key],
        timeout=2.5,
    )
    if rc != 0 or not out:
        return None
    cleaned = out.strip()
    if len(cleaned) >= 2 and cleaned[0] == "'" and cleaned[-1] == "'":
        cleaned = cleaned[1:-1]
    return cleaned.strip("'")


def resolve_config(
    settings: dict[str, Any] | None = None,
    use_gsettings_fallback: bool = True,
) -> dict[str, Any]:
    data = settings if settings is not None else load_settings_json()
    raw_a11y = data.get("accessibility")
    a11y = raw_a11y if isinstance(raw_a11y, dict) else {}

    reduce_motion = as_bool(data.get("reduceMotion"), DEFAULT_REDUCE_MOTION)

    if "textScale" in a11y and a11y["textScale"] is not None:
        text_scale = clamp_text_scale(a11y["textScale"])
    elif use_gsettings_fallback:
        gs_scale = gsettings_get("text-scaling-factor")
        text_scale = clamp_text_scale(gs_scale) if gs_scale is not None else DEFAULT_TEXT_SCALE
    else:
        text_scale = DEFAULT_TEXT_SCALE

    if "cursorSize" in a11y and a11y["cursorSize"] is not None:
        cursor_size = clamp_cursor_size(a11y["cursorSize"])
    elif use_gsettings_fallback:
        gs_size = gsettings_get("cursor-size")
        cursor_size = clamp_cursor_size(gs_size) if gs_size is not None else DEFAULT_CURSOR_SIZE
    else:
        cursor_size = DEFAULT_CURSOR_SIZE

    cursor_theme = str(a11y.get("cursorTheme") or "").strip()
    if not cursor_theme and use_gsettings_fallback:
        gs_theme = gsettings_get("cursor-theme")
        if gs_theme:
            cursor_theme = gs_theme.strip()

    high_contrast = as_bool(
        a11y.get("highContrastBorders"),
        DEFAULT_HIGH_CONTRAST_BORDERS,
    )
    focus_ring = as_bool(a11y.get("focusRing"), DEFAULT_FOCUS_RING)

    return {
        "reduceMotion": reduce_motion,
        "textScale": text_scale,
        "cursorSize": cursor_size,
        "cursorTheme": cursor_theme,
        "highContrastBorders": high_contrast,
        "focusRing": focus_ring,
    }


def parse_payload_arg(payload_arg: str | None) -> dict[str, Any] | None:
    if payload_arg is None:
        return None
    raw = sys.stdin.read() if payload_arg == "-" else payload_arg
    raw = raw.strip()
    if not raw:
        return None
    parsed = json.loads(raw)
    if not isinstance(parsed, dict):
        raise ValueError("JSON payload must be an object")
    return parsed


def merge_settings(payload: dict[str, Any] | None) -> dict[str, Any]:
    settings = load_settings_json()
    cfg = resolve_config(settings, use_gsettings_fallback=True)

    if payload is not None:
        nested = payload.get("accessibility")
        nested_a11y = nested if isinstance(nested, dict) else {}

        if "reduceMotion" in payload:
            cfg["reduceMotion"] = as_bool(payload["reduceMotion"], cfg["reduceMotion"])

        if "textScale" in payload:
            cfg["textScale"] = clamp_text_scale(payload["textScale"])
        elif "textScale" in nested_a11y:
            cfg["textScale"] = clamp_text_scale(nested_a11y["textScale"])

        if "cursorSize" in payload:
            cfg["cursorSize"] = clamp_cursor_size(payload["cursorSize"])
        elif "cursorSize" in nested_a11y:
            cfg["cursorSize"] = clamp_cursor_size(nested_a11y["cursorSize"])

        if "cursorTheme" in payload:
            cfg["cursorTheme"] = str(payload["cursorTheme"] or "").strip()
        elif "cursorTheme" in nested_a11y:
            cfg["cursorTheme"] = str(nested_a11y["cursorTheme"] or "").strip()

        if "highContrastBorders" in payload:
            cfg["highContrastBorders"] = as_bool(
                payload["highContrastBorders"],
                cfg["highContrastBorders"],
            )
        elif "highContrastBorders" in nested_a11y:
            cfg["highContrastBorders"] = as_bool(
                nested_a11y["highContrastBorders"],
                cfg["highContrastBorders"],
            )

        if "focusRing" in payload:
            cfg["focusRing"] = as_bool(payload["focusRing"], cfg["focusRing"])
        elif "focusRing" in nested_a11y:
            cfg["focusRing"] = as_bool(nested_a11y["focusRing"], cfg["focusRing"])

        settings["reduceMotion"] = cfg["reduceMotion"]
        settings["accessibility"] = {
            "textScale": cfg["textScale"],
            "cursorSize": cfg["cursorSize"],
            "cursorTheme": cfg["cursorTheme"],
            "highContrastBorders": cfg["highContrastBorders"],
            "focusRing": cfg["focusRing"],
        }
        save_settings_json(settings)

    return cfg


def render_a11y_lua(cfg: dict[str, Any]) -> str:
    animations_enabled = "false" if cfg["reduceMotion"] else "true"
    border_size = 3 if cfg["highContrastBorders"] else 2
    cursor_size = int(cfg["cursorSize"])
    cursor_theme = str(cfg["cursorTheme"] or "").strip()

    lines = [
        "-- Managed by Reticle Shell Accessibility Engine (a11y_apply.py)",
        "-- Loaded from ~/.config/hypr/hyprland.lua via pcall(require, \"reticle-a11y\")",
        "",
        f'hl.env("XCURSOR_SIZE", "{cursor_size}")',
        f'hl.env("HYPRCURSOR_SIZE", "{cursor_size}")',
    ]
    if cursor_theme:
        lines.append(f'hl.env("XCURSOR_THEME", "{lua_escape(cursor_theme)}")')

    lines.extend([
        "",
        "hl.config({",
        "    animations = {",
        f"        enabled = {animations_enabled},",
        "    },",
        "    general = {",
        f"        border_size = {border_size},",
    ])

    if cfg["highContrastBorders"]:
        lines.extend([
            "        col = {",
            "            active_border = {",
            '                colors = { "rgba(ffffffff)", "rgba(e5e5eaff)" },',
            "                angle = 45,",
            "            },",
            '            inactive_border = "rgba(8e8e93aa)",',
            "        },",
        ])

    lines.extend([
        "    },",
        "})",
        "",
    ])
    return "\n".join(lines)


def write_a11y_lua(cfg: dict[str, Any]) -> Path:
    dest = a11y_lua_path()
    atomic_write_text(dest, render_a11y_lua(cfg))
    return dest


def apply_hyprland_live(cfg: dict[str, Any]) -> None:
    if not shutil.which("hyprctl") or not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return

    cfg_dir = hypr_config_dir()
    hyprland_lua = cfg_dir / "hyprland.lua"
    animations_enabled = "false" if cfg["reduceMotion"] else "true"
    border_size = 3 if cfg["highContrastBorders"] else 2
    cursor_size = int(cfg["cursorSize"])
    cursor_theme = str(cfg["cursorTheme"] or "").strip()

    if hyprland_lua.is_file():
        if cfg["highContrastBorders"]:
            lua_expr = (
                f"hl.config({{ animations = {{ enabled = {animations_enabled} }}, "
                f"general = {{ border_size = {border_size}, col = {{ "
                'active_border = { colors = { "rgba(ffffffff)", "rgba(e5e5eaff)" }, angle = 45 }, '
                'inactive_border = "rgba(8e8e93aa)" } } })'
            )
        else:
            lua_expr = (
                f"hl.config({{ animations = {{ enabled = {animations_enabled} }}, "
                f"general = {{ border_size = {border_size} }} }})"
            )

        run_cmd(["hyprctl", "eval", lua_expr], timeout=3.0)

        if not cfg["highContrastBorders"]:
            theme_colors_lua = cfg_dir / "reticle-theme-colors.lua"
            if theme_colors_lua.is_file():
                run_cmd(
                    [
                        "hyprctl",
                        "eval",
                        'pcall(dofile, (os.getenv("HOME") or "") .. "/.config/hypr/reticle-theme-colors.lua")',
                    ],
                    timeout=3.0,
                )
    else:
        anim_int = "0" if cfg["reduceMotion"] else "1"
        batch_parts = [
            f"keyword animations:enabled {anim_int}",
            f"keyword general:border_size {border_size}",
        ]
        if cfg["highContrastBorders"]:
            batch_parts.append(
                "keyword general:col.active_border rgba(ffffffff) rgba(e5e5eaff) 45deg"
            )
            batch_parts.append("keyword general:col.inactive_border rgba(8e8e93aa)")
        run_cmd(["hyprctl", "--batch", " ; ".join(batch_parts)], timeout=3.0)

    if cursor_theme:
        run_cmd(["hyprctl", "setcursor", cursor_theme, str(cursor_size)], timeout=3.0)


def apply_gsettings_live(cfg: dict[str, Any]) -> None:
    if not shutil.which("gsettings"):
        return

    schema = "org.gnome.desktop.interface"
    text_scale_str = str(clamp_text_scale(cfg["textScale"]))
    cursor_size_str = str(int(cfg["cursorSize"]))
    cursor_theme = str(cfg["cursorTheme"] or "").strip()
    enable_anim_str = "false" if cfg["reduceMotion"] else "true"

    run_cmd(["gsettings", "set", schema, "text-scaling-factor", text_scale_str], timeout=2.5)
    run_cmd(["gsettings", "set", schema, "cursor-size", cursor_size_str], timeout=2.5)
    if cursor_theme:
        run_cmd(["gsettings", "set", schema, "cursor-theme", cursor_theme], timeout=2.5)
    run_cmd(["gsettings", "set", schema, "enable-animations", enable_anim_str], timeout=2.5)


def cmd_status() -> int:
    cfg = resolve_config(use_gsettings_fallback=True)
    themes = scan_cursor_themes()
    print(
        json.dumps(
            {
                "ok": True,
                "cursorThemes": themes,
                "config": cfg,
            },
            ensure_ascii=False,
        )
    )
    return 0


def cmd_write_lua(payload_arg: str | None) -> int:
    payload = parse_payload_arg(payload_arg)
    cfg = merge_settings(payload)
    lua_path = write_a11y_lua(cfg)
    print(
        json.dumps(
            {
                "ok": True,
                "luaPath": str(lua_path),
                "config": cfg,
            },
            ensure_ascii=False,
        )
    )
    return 0


def cmd_apply(payload_arg: str | None) -> int:
    payload = parse_payload_arg(payload_arg)
    cfg = merge_settings(payload)
    write_a11y_lua(cfg)
    apply_hyprland_live(cfg)
    apply_gsettings_live(cfg)
    themes = scan_cursor_themes()
    print(
        json.dumps(
            {
                "ok": True,
                "applied": True,
                "cursorThemes": themes,
                "config": cfg,
            },
            ensure_ascii=False,
        )
    )
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="a11y_apply.py",
        description="Reticle Shell Accessibility & Ergonomics manager",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("status", help="Inspect cursor themes and accessibility configuration")

    p_write = sub.add_parser("write-lua", help="Merge optional JSON and write reticle-a11y.lua")
    p_write.add_argument("payload", nargs="?", default=None, help="JSON string or '-' for stdin")

    p_apply = sub.add_parser("apply", help="Persist, write Lua, and apply live Hyprland/gsettings")
    p_apply.add_argument("payload", nargs="?", default=None, help="JSON string or '-' for stdin")

    args = parser.parse_args(argv)
    try:
        if args.command == "status":
            return cmd_status()
        if args.command == "write-lua":
            return cmd_write_lua(args.payload)
        if args.command == "apply":
            return cmd_apply(args.payload)
    except (ValueError, json.JSONDecodeError, OSError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)}, ensure_ascii=False))
        return 1
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
