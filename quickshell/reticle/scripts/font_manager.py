#!/usr/bin/env python3
"""Reticle Shell — System-Wide Font Manager (Shell + Fontconfig + GTK + Qt6).

Pure Python 3 standard library.

Subcommands:
  list
      Query fontconfig (`fc-list`) and emit deduplicated, case-insensitively
      sorted JSON:
        { "sans": [...], "monospace": [...] }

  apply '<json>'
      Accepts JSON `{ "uiFont": "...", "monoFont": "..." }` (positional arg or
      stdin). Empty string means system default. Updates:
        1. ~/.config/reticle/settings.json (`uiFont`, `monoFont`)
        2. ~/.config/fontconfig/conf.d/99-reticle-fonts.conf (+ async fc-cache -f)
        3. GTK3/GTK4 via `gsettings` (font-name / monospace-font-name)
        4. Qt6 via ~/.config/qt6ct/qt6ct.conf ([Fonts] general= / fixed=)
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any
from xml.sax.saxutils import escape as xml_escape


# =============================================================================
# PATHS & ATOMIC IO
# =============================================================================
def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return Path(xdg).expanduser()
    return Path.home() / ".config"


def reticle_settings_path() -> Path:
    return config_base_dir() / "reticle" / "settings.json"


def fontconfig_rule_path() -> Path:
    return config_base_dir() / "fontconfig" / "conf.d" / "99-reticle-fonts.conf"


def qt6ct_conf_path() -> Path:
    return config_base_dir() / "qt6ct" / "qt6ct.conf"


def atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def sanitize_font_name(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    cleaned = re.sub(r"[\r\n\t\x00-\x1f\x7f]+", " ", raw).strip()
    cleaned = cleaned.replace('"', "").replace("'", "")
    return cleaned[:128].strip()


# =============================================================================
# FONT DISCOVERY (`list`)
# =============================================================================
_EXCLUDED_SUBSTRINGS = (
    "emoji",
    "dingbat",
    "d050000l",
    "symbol",
    "webdings",
    "wingdings",
    "marlett",
    "opensymbol",
    "fontawesome",
    "font awesome",
    "material icons",
    "material symbols",
    "codicon",
    "octicon",
    "pomicons",
    "pomodoro",
    "icomoon",
    "boxicon",
    "powerlinesymbols",
    "powerline symbols",
    "weather icons",
    "devicons",
    "feather",
    "remixicon",
    "lastresort",
    "braille",
    "signwriting",
    "math",
    "music",
    "cursor",
    "xfree86",
    "bitmap",
    "terminus",
    "unifont",
    "miscfixed",
    "fixedsys",
    "wst_",
)

_MONO_HINTS = (
    "mono",
    "code",
    "console",
    "terminal",
    "courier",
    "hack",
    "iosevka",
    "menlo",
    "meslo",
    "inconsolata",
    "fantasque",
    "jetbrains",
    "cascadia",
    "victor",
    "maple",
    "berkeley",
    "anonymous pro",
    "agave",
    "hermit",
    "mononoki",
    "monoid",
    "hasklig",
    "lilex",
    "geist mono",
    "commitmono",
    "intelone",
    "intel one",
    "0xproto",
    "blex",
    "caskaydia",
    "droidsansm",
    "fira",
    "gohu",
    "heavydata",
    "hurmit",
    "imwriting",
    "lekton",
    "mplus",
    "overpassm",
    "profont",
    "proggy",
    "roboto mono",
    "share tech mono",
    "source code",
    "space mono",
    "ubuntu mono",
)


def _is_excluded_family(name: str) -> bool:
    low = name.lower()
    if not low or low.startswith("."):
        return True
    for needle in _EXCLUDED_SUBSTRINGS:
        if needle in low:
            return True
    return False


def _is_monospace_family(name: str, spacing_vals: set[int]) -> bool:
    low = name.lower()
    # Proportional Nerd Font variants belong in sans/UI, not monospace
    if "propo" in low:
        return False
    if 100 in spacing_vals or 90 in spacing_vals or 110 in spacing_vals:
        return True
    if "nerd font" in low:
        return True
    for hint in _MONO_HINTS:
        if hint in low:
            # Exclude proportional families like "Fira Sans" or "Ubuntu"
            if hint == "fira" and "sans" in low and "mono" not in low and "code" not in low:
                continue
            return True
    return False


def _run_fc_list(pattern: str) -> str:
    if not shutil.which("fc-list"):
        return ""
    try:
        proc = subprocess.run(
            ["fc-list", pattern, "family", "spacing", "outline"],
            capture_output=True,
            text=True,
            timeout=6.0,
            check=False,
        )
        if proc.returncode == 0:
            return proc.stdout
    except Exception:
        pass
    return ""


def list_fonts() -> dict[str, list[str]]:
    # Prefer Latin-capable fonts (`:lang=en`) to keep the dropdown crisp and avoid
    # hundreds of single-script ancient/regional Noto subsets; fall back to `:` if empty.
    raw = _run_fc_list(":lang=en")
    if not raw.strip():
        raw = _run_fc_list(":")

    # Map canonical lowercase key -> { "name": displayName, "spacings": set[int], "outline": bool }
    families: dict[str, dict[str, Any]] = {}

    for line in raw.splitlines():
        line = line.strip()
        if not line:
            continue
        parts = line.split(":")
        raw_family = parts[0].strip()
        if not raw_family:
            continue

        # Take the primary family name before any localized/subfamily comma aliases
        primary = raw_family.split(",")[0].strip()
        if not primary or _is_excluded_family(primary):
            continue

        spacing_val: int | None = None
        is_outline = True
        for attr in parts[1:]:
            attr = attr.strip()
            if attr.startswith("spacing="):
                try:
                    spacing_val = int(attr.split("=", 1)[1].split(",")[0].strip())
                except ValueError:
                    pass
            elif attr.startswith("outline="):
                val = attr.split("=", 1)[1].strip().lower()
                if val in ("false", "0", "no"):
                    is_outline = False

        key = primary.lower()
        entry = families.get(key)
        if entry is None:
            entry = {"name": primary, "spacings": set(), "outline": is_outline}
            families[key] = entry
        else:
            if is_outline:
                entry["outline"] = True

        if spacing_val is not None:
            entry["spacings"].add(spacing_val)

    sans_list: list[str] = []
    mono_list: list[str] = []

    for entry in families.values():
        if not entry["outline"]:
            continue
        name = entry["name"]
        if _is_monospace_family(name, entry["spacings"]):
            mono_list.append(name)
        else:
            sans_list.append(name)

    sans_list.sort(key=lambda s: s.lower())
    mono_list.sort(key=lambda s: s.lower())

    return {
        "sans": sans_list,
        "monospace": mono_list,
    }


# =============================================================================
# SYSTEM APPLICATION (`apply`)
# =============================================================================
def update_reticle_settings(ui_font: str, mono_font: str) -> bool:
    path = reticle_settings_path()
    data: dict[str, Any] = {}
    if path.is_file():
        try:
            loaded = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                data = loaded
        except Exception:
            data = {}

    data["uiFont"] = ui_font
    data["monoFont"] = mono_font

    try:
        atomic_write_text(path, json.dumps(data, indent=4, sort_keys=True) + "\n")
        return True
    except Exception:
        return False


def update_fontconfig(ui_font: str, mono_font: str) -> dict[str, Any]:
    rule_path = fontconfig_rule_path()
    changed = False

    if not ui_font and not mono_font:
        if rule_path.exists():
            try:
                rule_path.unlink()
                changed = True
            except OSError:
                pass
    else:
        blocks: list[str] = [
            '<?xml version="1.0"?>',
            '<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">',
            "<fontconfig>",
            "  <!-- Managed by Reticle Shell Font Manager -->",
        ]
        if ui_font:
            esc_ui = xml_escape(ui_font)
            blocks.extend(
                [
                    "  <alias>",
                    "    <family>sans-serif</family>",
                    "    <prefer>",
                    f"      <family>{esc_ui}</family>",
                    "      <family>Noto Color Emoji</family>",
                    "      <family>emoji</family>",
                    "    </prefer>",
                    "  </alias>",
                ]
            )
        if mono_font:
            esc_mono = xml_escape(mono_font)
            blocks.extend(
                [
                    "  <alias>",
                    "    <family>monospace</family>",
                    "    <prefer>",
                    f"      <family>{esc_mono}</family>",
                    "      <family>Noto Color Emoji</family>",
                    "      <family>emoji</family>",
                    "    </prefer>",
                    "  </alias>",
                ]
            )
        blocks.append("</fontconfig>")
        atomic_write_text(rule_path, "\n".join(blocks) + "\n")
        changed = True

    fc_cache_spawned = False
    if changed and shutil.which("fc-cache"):
        try:
            subprocess.Popen(
                ["fc-cache", "-f"],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            fc_cache_spawned = True
        except Exception:
            pass

    return {
        "path": str(rule_path),
        "active": bool(ui_font or mono_font),
        "fcCacheSpawned": fc_cache_spawned,
    }


def _run_gsettings(args: list[str]) -> bool:
    try:
        proc = subprocess.run(
            ["gsettings", *args],
            capture_output=True,
            text=True,
            timeout=3.0,
            check=False,
        )
        return proc.returncode == 0
    except Exception:
        return False


def update_gsettings(ui_font: str, mono_font: str) -> dict[str, Any]:
    if not shutil.which("gsettings"):
        return {"available": False, "uiApplied": False, "monoApplied": False}

    schema = "org.gnome.desktop.interface"
    if ui_font:
        ui_ok = _run_gsettings(["set", schema, "font-name", f"{ui_font} 11"])
    else:
        ui_ok = _run_gsettings(["reset", schema, "font-name"])

    if mono_font:
        mono_ok = _run_gsettings(["set", schema, "monospace-font-name", f"{mono_font} 10"])
    else:
        mono_ok = _run_gsettings(["reset", schema, "monospace-font-name"])

    return {
        "available": True,
        "uiApplied": ui_ok,
        "monoApplied": mono_ok,
    }


def _format_qt6_font(family: str, point_size: int) -> str:
    return f'"{family},{point_size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1"'


def update_qt6ct(ui_font: str, mono_font: str) -> dict[str, Any]:
    conf = qt6ct_conf_path()
    if not conf.is_file():
        return {"exists": False, "updated": False}

    try:
        raw = conf.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return {"exists": True, "updated": False}

    lines = raw.splitlines()
    out_lines: list[str] = []
    in_fonts = False
    saw_fonts_section = False
    wrote_general = False
    wrote_fixed = False

    def flush_missing_font_keys() -> None:
        nonlocal wrote_general, wrote_fixed
        if mono_font and not wrote_fixed:
            out_lines.append(f"fixed={_format_qt6_font(mono_font, 10)}")
            wrote_fixed = True
        if ui_font and not wrote_general:
            out_lines.append(f"general={_format_qt6_font(ui_font, 11)}")
            wrote_general = True

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_fonts:
                flush_missing_font_keys()
            in_fonts = stripped.lower() == "[fonts]"
            if in_fonts:
                saw_fonts_section = True
            out_lines.append(line)
            continue

        if in_fonts:
            if stripped.startswith("fixed="):
                if mono_font:
                    out_lines.append(f"fixed={_format_qt6_font(mono_font, 10)}")
                    wrote_fixed = True
                # When mono_font is empty, drop the custom override cleanly
                continue
            if stripped.startswith("general="):
                if ui_font:
                    out_lines.append(f"general={_format_qt6_font(ui_font, 11)}")
                    wrote_general = True
                # When ui_font is empty, drop the custom override cleanly
                continue

        out_lines.append(line)

    if in_fonts:
        flush_missing_font_keys()
    elif not saw_fonts_section and (ui_font or mono_font):
        if out_lines and out_lines[-1].strip() != "":
            out_lines.append("")
        out_lines.append("[Fonts]")
        flush_missing_font_keys()

    try:
        atomic_write_text(conf, "\n".join(out_lines) + "\n")
        return {"exists": True, "updated": True, "path": str(conf)}
    except OSError:
        return {"exists": True, "updated": False, "path": str(conf)}


def apply_fonts(payload: dict[str, Any]) -> dict[str, Any]:
    ui_font = sanitize_font_name(payload.get("uiFont", ""))
    mono_font = sanitize_font_name(payload.get("monoFont", ""))

    settings_ok = update_reticle_settings(ui_font, mono_font)
    fc_res = update_fontconfig(ui_font, mono_font)
    gtk_res = update_gsettings(ui_font, mono_font)
    qt6_res = update_qt6ct(ui_font, mono_font)

    return {
        "ok": True,
        "uiFont": ui_font,
        "monoFont": mono_font,
        "settingsSaved": settings_ok,
        "fontconfig": fc_res,
        "gsettings": gtk_res,
        "qt6ct": qt6_res,
    }


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(json.dumps({"ok": False, "error": "Usage: font_manager.py <list|apply> [json]"}))
        return 2

    cmd = argv[1].strip().lower()
    if cmd == "list":
        print(json.dumps(list_fonts(), ensure_ascii=False))
        return 0

    if cmd == "apply":
        raw_json = ""
        if len(argv) >= 3 and argv[2] != "-":
            raw_json = argv[2]
        else:
            raw_json = sys.stdin.read()

        try:
            payload = json.loads(raw_json) if raw_json.strip() else {}
            if not isinstance(payload, dict):
                raise ValueError("Expected JSON object")
        except Exception as exc:
            print(json.dumps({"ok": False, "error": f"Invalid JSON payload: {exc}"}))
            return 2

        result = apply_fonts(payload)
        print(json.dumps(result, ensure_ascii=False))
        return 0

    print(json.dumps({"ok": False, "error": f"Unknown subcommand: {cmd}"}))
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
