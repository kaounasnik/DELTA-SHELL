#!/usr/bin/env python3
"""Reticle Shell — Unified System-Wide & App-Wide Theme Engine.

Single source of truth for Dark/Light theming with Material You wallpaper-derived
accent colors (via matugen, with deterministic offline/fallback support).

Usage:
    theme_apply.py --mode <dark|light> [--wallpaper <path>]
                   [--dynamic <true|false>] [--manual-accent <#HEX>]

Writes & synchronizes:
  1. ~/.config/reticle/theme.json (+ ~/.config/reticle/theme_palette.json)
  2. ~/.config/kdeglobals, ~/.config/dolphinrc & ~/.local/share/color-schemes/ReticleDynamic.colors
  3. ~/.config/qt6ct/colors/reticle.conf & ~/.config/qt6ct/qt6ct.conf (+ qt5ct if present)
  4. ~/.config/gtk-3.0/ & ~/.config/gtk-4.0/ (colors.css, gtk.css, settings.ini)
  5. gsettings (org.gnome.desktop.interface color-scheme, gtk-theme, icon-theme)
  6. Hyprland live & persisted border accents (~/.config/hypr/reticle-theme-colors.lua)
  7. ~/.config/reticle/terminal-colors.conf
  8. /var/lib/reticle-greeter/theme.json (if writable)
"""

from __future__ import annotations

import argparse
import colorsys
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import urllib.parse
import zlib
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

HEX_RE = re.compile(r"^#?([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$")
TMP_GIF_FRAME = Path("/tmp/reticle-matugen-frame.png")
GREETER_THEME_PATH = Path("/var/lib/reticle-greeter/theme.json")

# Clean obsidian-dark / frost-light defaults used whenever no wallpaper exists yet
DEFAULT_ACCENT_DARK = "#64B5F6"
DEFAULT_ACCENT_LIGHT = "#0A66C2"


# =============================================================================
# PATHS & ATOMIC I/O
# =============================================================================
def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".config")


def reticle_config_dir() -> Path:
    return config_base_dir() / "reticle"


def theme_json_path() -> Path:
    return reticle_config_dir() / "theme.json"


def palette_compat_path() -> Path:
    return reticle_config_dir() / "theme_palette.json"


def settings_json_path() -> Path:
    return reticle_config_dir() / "settings.json"


def atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(content, encoding="utf-8")
    os.replace(tmp, path)


def load_settings_json() -> dict[str, Any]:
    path = settings_json_path()
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def normalize_input_path(raw: str) -> Path | None:
    text = (raw or "").strip()
    if not text:
        return None
    if text.startswith("file://"):
        text = urllib.parse.unquote(text[7:])
    text = os.path.expanduser(text)
    return Path(text).resolve()


def normalize_mode(raw: str | None) -> str:
    cleaned = (raw or "dark").strip().lower()
    if cleaned == "light":
        return "light"
    # Map legacy obsidian/slate values cleanly to dark
    return "dark"


def run_cmd(cmd: list[str], timeout: float = 12.0) -> tuple[int, str, str]:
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


# =============================================================================
# COLOR MATH & CONTRAST GUARANTEES
# =============================================================================
def parse_hex(value: str | None, fallback: str = "#0A84FF") -> tuple[int, int, int]:
    raw = (value or "").strip()
    m = HEX_RE.match(raw)
    if not m:
        m = HEX_RE.match(fallback)
    hx = m.group(1) if m else "0A84FF"
    return int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16)


def to_hex(rgb: tuple[int, int, int]) -> str:
    r, g, b = (max(0, min(255, int(round(c)))) for c in rgb)
    return f"#{r:02X}{g:02X}{b:02X}"


def to_argb_hex(rgb: tuple[int, int, int]) -> str:
    r, g, b = (max(0, min(255, int(round(c)))) for c in rgb)
    return f"#ff{r:02x}{g:02x}{b:02x}"


def hex_strip(hx: str) -> str:
    return to_hex(parse_hex(hx))[1:].lower()


def rgb_csv(rgb: tuple[int, int, int]) -> str:
    return f"{rgb[0]},{rgb[1]},{rgb[2]}"


def relative_luminance(rgb: tuple[int, int, int]) -> float:
    def _lin(c: int) -> float:
        s = c / 255.0
        return s / 12.92 if s <= 0.03928 else ((s + 0.055) / 1.055) ** 2.4

    r, g, b = rgb
    return 0.2126 * _lin(r) + 0.7152 * _lin(g) + 0.0722 * _lin(b)


def contrast_ratio(rgb1: tuple[int, int, int], rgb2: tuple[int, int, int]) -> float:
    l1 = relative_luminance(rgb1)
    l2 = relative_luminance(rgb2)
    hi, lo = (l1, l2) if l1 >= l2 else (l2, l1)
    return (hi + 0.05) / (lo + 0.05)


def mix_rgb(
    a: tuple[int, int, int], b: tuple[int, int, int], t: float
) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    inv = 1.0 - t
    return (
        int(round(a[0] * inv + b[0] * t)),
        int(round(a[1] * inv + b[1] * t)),
        int(round(a[2] * inv + b[2] * t)),
    )


def clamp_hls_rgb(
    rgb: tuple[int, int, int],
    min_l: float,
    max_l: float,
    min_s: float = 0.0,
    max_s: float = 1.0,
) -> tuple[int, int, int]:
    r, g, b = (c / 255.0 for c in rgb)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    l = max(min_l, min(max_l, l))
    s = max(min_s, min(max_s, s))
    nr, ng, nb = colorsys.hls_to_rgb(h, l, s)
    return int(round(nr * 255)), int(round(ng * 255)), int(round(nb * 255))


def ensure_dark_accent(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    """Ensure vibrant, legible wallpaper accent on dark surfaces."""
    r, g, b = (c / 255.0 for c in rgb)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if s > 0.06:
        s = max(0.38, min(0.88, s))
    l = max(0.56, min(0.78, l))
    cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    dark_bg = (18, 18, 22)
    while contrast_ratio(cand, dark_bg) < 4.6 and l < 0.86:
        l += 0.03
        cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    return cand


def ensure_light_accent(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    """Ensure crisp >= 4.5:1 wallpaper accent on light surfaces."""
    r, g, b = (c / 255.0 for c in rgb)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if s > 0.06:
        s = max(0.42, min(0.85, s))
    l = max(0.28, min(0.44, l))
    cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    light_bg = (244, 244, 247)
    while contrast_ratio(cand, light_bg) < 4.6 and l > 0.16:
        l -= 0.025
        cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    return cand


def pick_on_accent_text(accent_rgb: tuple[int, int, int]) -> str:
    dark_ink = (14, 15, 20)
    light_ink = (255, 255, 255)
    return (
        to_hex(dark_ink)
        if contrast_ratio(accent_rgb, dark_ink) >= contrast_ratio(accent_rgb, light_ink)
        else to_hex(light_ink)
    )


def build_terminal_palette(
    accent_rgb: tuple[int, int, int],
    secondary_rgb: tuple[int, int, int],
    is_light: bool,
    base16_map: dict[str, str] | None = None,
) -> list[str]:
    _, _, s_acc = colorsys.rgb_to_hls(*(c / 255.0 for c in accent_rgb))
    h_sec, _, _ = colorsys.rgb_to_hls(*(c / 255.0 for c in secondary_rgb))

    def _ansi(hue_deg: float, sat: float, lum: float) -> str:
        r, g, b = colorsys.hls_to_rgb((hue_deg % 360.0) / 360.0, lum, sat)
        base = (int(round(r * 255)), int(round(g * 255)), int(round(b * 255)))
        return to_hex(mix_rgb(base, accent_rgb, 0.10))

    if not is_light:
        bg0 = to_hex(mix_rgb((12, 13, 17), accent_rgb, 0.04))
        bg8 = to_hex(mix_rgb((68, 72, 84), accent_rgb, 0.10))
        fg7 = to_hex(mix_rgb((220, 224, 234), accent_rgb, 0.05))
        fg15 = "#F5F5F7"
        pal = [
            bg0,
            _ansi(4, 0.78, 0.62),
            _ansi(142, 0.62, 0.56),
            _ansi(38, 0.82, 0.60),
            to_hex(ensure_dark_accent(accent_rgb)),
            _ansi((h_sec * 360.0 + 280.0) * 0.5 if s_acc > 0.1 else 280.0, 0.68, 0.66),
            _ansi(192, 0.70, 0.60),
            fg7,
            bg8,
            _ansi(4, 0.86, 0.70),
            _ansi(142, 0.68, 0.66),
            _ansi(42, 0.88, 0.68),
            to_hex(clamp_hls_rgb(accent_rgb, 0.68, 0.84, 0.45, 0.90)),
            _ansi(284, 0.76, 0.74),
            _ansi(192, 0.78, 0.70),
            fg15,
        ]
    else:
        pal = [
            "#18181C",
            _ansi(4, 0.72, 0.42),
            _ansi(142, 0.58, 0.36),
            _ansi(36, 0.76, 0.40),
            to_hex(ensure_light_accent(accent_rgb)),
            _ansi(282, 0.58, 0.44),
            _ansi(194, 0.66, 0.38),
            "#D6D8E0",
            "#54565F",
            _ansi(4, 0.76, 0.50),
            _ansi(142, 0.64, 0.44),
            _ansi(38, 0.80, 0.48),
            to_hex(clamp_hls_rgb(accent_rgb, 0.38, 0.52, 0.45, 0.85)),
            _ansi(282, 0.64, 0.52),
            _ansi(194, 0.72, 0.46),
            "#F5F5F7",
        ]

    if base16_map:
        slot_overrides = {
            4: base16_map.get("base0d"),
            5: base16_map.get("base0e"),
            6: base16_map.get("base0c"),
        }
        ref_bg = (18, 18, 22) if not is_light else (244, 244, 247)
        for idx, raw_hex in slot_overrides.items():
            if raw_hex and HEX_RE.match(raw_hex):
                rgb = parse_hex(raw_hex)
                _, lum, sat = colorsys.rgb_to_hls(*(c / 255.0 for c in rgb))
                if sat >= 0.22 and 0.18 <= lum <= 0.82 and contrast_ratio(rgb, ref_bg) >= 3.8:
                    pal[idx] = to_hex(rgb)
    return pal


def build_mode_tokens(
    primary_hex: str,
    on_primary_hex: str | None,
    primary_container_hex: str | None,
    secondary_hex: str | None,
    surface_hex: str | None,
    surface_container_hex: str | None,
    on_surface_hex: str | None,
    outline_hex: str | None,
    error_hex: str | None,
    is_light: bool,
    base16_map: dict[str, str] | None = None,
) -> dict[str, Any]:
    p_rgb = parse_hex(primary_hex, DEFAULT_ACCENT_LIGHT if is_light else DEFAULT_ACCENT_DARK)
    s_rgb = parse_hex(secondary_hex, to_hex(p_rgb)) if secondary_hex else p_rgb
    pc_rgb = parse_hex(primary_container_hex, to_hex(p_rgb)) if primary_container_hex else p_rgb
    surf_rgb = parse_hex(surface_hex, "#F4F4F7" if is_light else "#121216") if surface_hex else None
    sc_rgb = parse_hex(surface_container_hex, "#EAEAF0" if is_light else "#18181D") if surface_container_hex else None
    out_rgb = parse_hex(outline_hex, "#8E8E93") if outline_hex else None
    err_rgb = parse_hex(error_hex, "#D70015" if is_light else "#FF453A") if error_hex else (
        (215, 0, 21) if is_light else (255, 69, 58)
    )

    if not is_light:
        accent_rgb = ensure_dark_accent(p_rgb)
        secondary_out_rgb = ensure_dark_accent(s_rgb)
        accent_soft_rgb = clamp_hls_rgb(
            mix_rgb((22, 24, 32), pc_rgb, 0.42),
            min_l=0.14,
            max_l=0.25,
            min_s=0.14,
            max_s=0.58,
        )
        # Deep neutral obsidian surfaces with subtle wallpaper tint
        surface_tint_rgb = clamp_hls_rgb(
            mix_rgb((10, 11, 15), surf_rgb if surf_rgb else accent_rgb, 0.18),
            min_l=0.03,
            max_l=0.07,
            min_s=0.03,
            max_s=0.24,
        )
        surface_rgb = clamp_hls_rgb(
            mix_rgb((18, 18, 22), surf_rgb if surf_rgb else accent_rgb, 0.16),
            min_l=0.06,
            max_l=0.09,
            min_s=0.02,
            max_s=0.20,
        )
        surface_cont_rgb = clamp_hls_rgb(
            mix_rgb((24, 24, 29), sc_rgb if sc_rgb else accent_rgb, 0.18),
            min_l=0.09,
            max_l=0.13,
            min_s=0.02,
            max_s=0.22,
        )
        border_active_rgb = ensure_dark_accent(mix_rgb(accent_rgb, secondary_out_rgb, 0.12))
        border_inactive_rgb = clamp_hls_rgb(
            mix_rgb((58, 60, 72), out_rgb if out_rgb else s_rgb, 0.25),
            min_l=0.22,
            max_l=0.34,
            min_s=0.03,
            max_s=0.22,
        )
        text_hex = "#EBEBF0"
        text_muted_hex = "#9A9CA6"
    else:
        accent_rgb = ensure_light_accent(p_rgb)
        secondary_out_rgb = ensure_light_accent(s_rgb)
        accent_soft_rgb = clamp_hls_rgb(
            mix_rgb((238, 241, 248), pc_rgb, 0.42),
            min_l=0.84,
            max_l=0.92,
            min_s=0.18,
            max_s=0.58,
        )
        surface_tint_rgb = clamp_hls_rgb(
            mix_rgb((248, 248, 251), surf_rgb if surf_rgb else accent_rgb, 0.10),
            min_l=0.95,
            max_l=0.985,
            min_s=0.02,
            max_s=0.16,
        )
        surface_rgb = clamp_hls_rgb(
            mix_rgb((244, 244, 247), surf_rgb if surf_rgb else accent_rgb, 0.10),
            min_l=0.94,
            max_l=0.975,
            min_s=0.02,
            max_s=0.15,
        )
        surface_cont_rgb = clamp_hls_rgb(
            mix_rgb((234, 235, 240), sc_rgb if sc_rgb else accent_rgb, 0.14),
            min_l=0.89,
            max_l=0.935,
            min_s=0.02,
            max_s=0.18,
        )
        border_active_rgb = ensure_light_accent(mix_rgb(accent_rgb, secondary_out_rgb, 0.12))
        border_inactive_rgb = clamp_hls_rgb(
            mix_rgb((186, 190, 200), out_rgb if out_rgb else s_rgb, 0.22),
            min_l=0.68,
            max_l=0.78,
            min_s=0.03,
            max_s=0.18,
        )
        text_hex = "#18181C"
        text_muted_hex = "#5A5D68"

    if on_surface_hex and HEX_RE.match(on_surface_hex):
        cand_os = parse_hex(on_surface_hex)
        if contrast_ratio(cand_os, surface_rgb) >= 9.0:
            text_hex = to_hex(cand_os)

    if on_primary_hex and HEX_RE.match(on_primary_hex):
        cand_on = parse_hex(on_primary_hex)
        accent_text_hex = (
            to_hex(cand_on)
            if contrast_ratio(accent_rgb, cand_on) >= 4.5
            else pick_on_accent_text(accent_rgb)
        )
    else:
        accent_text_hex = pick_on_accent_text(accent_rgb)

    return {
        # Material You canonical keys
        "primary": to_hex(accent_rgb),
        "on_primary": accent_text_hex,
        "secondary": to_hex(secondary_out_rgb),
        "surface": to_hex(surface_rgb),
        "surface_container": to_hex(surface_cont_rgb),
        "on_surface": text_hex,
        "outline": to_hex(border_inactive_rgb),
        "error": to_hex(err_rgb),
        # Reticle QML Theme.qml keys
        "accent": to_hex(accent_rgb),
        "accentSoft": to_hex(accent_soft_rgb),
        "accentText": accent_text_hex,
        "surfaceTint": to_hex(surface_tint_rgb),
        "borderActive": to_hex(border_active_rgb),
        "borderInactive": to_hex(border_inactive_rgb),
        "surfaceContainer": to_hex(surface_cont_rgb),
        "text": text_hex,
        "textMuted": text_muted_hex,
        "terminalPalette": build_terminal_palette(accent_rgb, secondary_out_rgb, is_light, base16_map),
    }


def build_fallback_palette(accent_hex: str = "#0A84FF", source: str = "fallback", wallpaper: str = "") -> dict[str, Any]:
    rgb = parse_hex(accent_hex, "#0A84FF")
    h, l, s = colorsys.rgb_to_hls(*(c / 255.0 for c in rgb))
    sec_rgb = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb((h + 0.08) % 1.0, l, max(0.18, s * 0.72)))
    sec_hex = to_hex(sec_rgb)
    return {
        "source": source,
        "wallpaper": wallpaper,
        "dark": build_mode_tokens(to_hex(rgb), None, to_hex(rgb), sec_hex, None, None, None, None, None, is_light=False),
        "light": build_mode_tokens(to_hex(rgb), None, to_hex(rgb), sec_hex, None, None, None, None, None, is_light=True),
    }


# =============================================================================
# GIF FRAME EXTRACTION & MATUGEN EXTRACTION
# =============================================================================
def resolve_extraction_frame(image_path: Path) -> Path:
    if image_path.suffix.lower() != ".gif":
        return image_path
    magick_bin = shutil.which("magick") or shutil.which("convert")
    if magick_bin:
        rc, _, _ = run_cmd([magick_bin, f"{image_path}[0]", str(TMP_GIF_FRAME)], timeout=10.0)
        if rc == 0 and TMP_GIF_FRAME.is_file() and TMP_GIF_FRAME.stat().st_size > 0:
            return TMP_GIF_FRAME
    return image_path


def _extract_matugen_token(colors_obj: dict[str, Any], token: str, mode: str) -> str | None:
    if not isinstance(colors_obj, dict):
        return None
    # Schema A (matugen v4.x): colors.<token>.<mode>.color
    tok_val = colors_obj.get(token)
    if isinstance(tok_val, dict):
        mode_val = tok_val.get(mode) or tok_val.get("default")
        if isinstance(mode_val, dict):
            col = mode_val.get("color")
            if isinstance(col, str) and HEX_RE.match(col.strip()):
                return col.strip()
        elif isinstance(mode_val, str) and HEX_RE.match(mode_val.strip()):
            return mode_val.strip()
    # Schema B (matugen v2/v3): colors.<mode>.<token>
    mode_bucket = colors_obj.get(mode)
    if isinstance(mode_bucket, dict):
        val = mode_bucket.get(token)
        if isinstance(val, str) and HEX_RE.match(val.strip()):
            return val.strip()
        if isinstance(val, dict):
            col = val.get("color")
            if isinstance(col, str) and HEX_RE.match(col.strip()):
                return col.strip()
    return None


def _extract_matugen_base16(data: dict[str, Any], mode: str) -> dict[str, str]:
    out: dict[str, str] = {}
    b16 = data.get("base16")
    if not isinstance(b16, dict):
        return out
    for key, val in b16.items():
        if isinstance(val, dict):
            mv = val.get(mode) or val.get("default")
            if isinstance(mv, dict) and isinstance(mv.get("color"), str):
                out[key] = mv["color"].strip()
            elif isinstance(mv, str):
                out[key] = mv.strip()
        elif isinstance(val, str):
            out[key] = val.strip()
    return out


def extract_via_matugen(frame_path: Path, original_path: Path, mode: str) -> dict[str, Any] | None:
    matugen_bin = shutil.which("matugen")
    if not matugen_bin:
        return None

    attempts = [
        [matugen_bin, "image", str(frame_path), "-m", mode, "--source-color-index", "0", "--json", "hex", "--dry-run"],
        [matugen_bin, "image", str(frame_path), "-m", mode, "--source-color-index", "0", "--fallback-color", "#0A84FF", "--json", "hex", "--dry-run"],
        [matugen_bin, "image", str(frame_path), "--source-color-index", "0", "-j", "hex", "--dry-run"],
    ]

    parsed: dict[str, Any] | None = None
    for cmd in attempts:
        rc, stdout, _ = run_cmd(cmd, timeout=15.0)
        if rc != 0 or not stdout:
            continue
        json_start = stdout.find("{")
        if json_start < 0:
            continue
        try:
            obj = json.loads(stdout[json_start:])
            if isinstance(obj, dict) and isinstance(obj.get("colors"), dict):
                parsed = obj
                break
        except json.JSONDecodeError:
            continue

    if not parsed:
        return None

    colors_obj = parsed["colors"]
    dark_primary = _extract_matugen_token(colors_obj, "primary", "dark")
    light_primary = _extract_matugen_token(colors_obj, "primary", "light")
    if not dark_primary and not light_primary:
        return None

    dark_primary = dark_primary or light_primary or DEFAULT_ACCENT_DARK
    light_primary = light_primary or dark_primary or DEFAULT_ACCENT_LIGHT

    dark_tokens = build_mode_tokens(
        primary_hex=dark_primary,
        on_primary_hex=_extract_matugen_token(colors_obj, "on_primary", "dark"),
        primary_container_hex=_extract_matugen_token(colors_obj, "primary_container", "dark"),
        secondary_hex=_extract_matugen_token(colors_obj, "secondary", "dark"),
        surface_hex=_extract_matugen_token(colors_obj, "surface", "dark"),
        surface_container_hex=_extract_matugen_token(colors_obj, "surface_container", "dark"),
        on_surface_hex=_extract_matugen_token(colors_obj, "on_surface", "dark"),
        outline_hex=_extract_matugen_token(colors_obj, "outline", "dark"),
        error_hex=_extract_matugen_token(colors_obj, "error", "dark"),
        is_light=False,
        base16_map=_extract_matugen_base16(parsed, "dark"),
    )

    light_tokens = build_mode_tokens(
        primary_hex=light_primary,
        on_primary_hex=_extract_matugen_token(colors_obj, "on_primary", "light"),
        primary_container_hex=_extract_matugen_token(colors_obj, "primary_container", "light"),
        secondary_hex=_extract_matugen_token(colors_obj, "secondary", "light"),
        surface_hex=_extract_matugen_token(colors_obj, "surface", "light"),
        surface_container_hex=_extract_matugen_token(colors_obj, "surface_container", "light"),
        on_surface_hex=_extract_matugen_token(colors_obj, "on_surface", "light"),
        outline_hex=_extract_matugen_token(colors_obj, "outline", "light"),
        error_hex=_extract_matugen_token(colors_obj, "error", "light"),
        is_light=True,
        base16_map=_extract_matugen_base16(parsed, "light"),
    )

    return {
        "source": "matugen",
        "wallpaper": str(original_path),
        "dark": dark_tokens,
        "light": light_tokens,
    }


def _sample_pixels_magick(frame_path: Path) -> list[tuple[int, int, int]]:
    magick_bin = shutil.which("magick") or shutil.which("convert")
    if not magick_bin:
        return []
    try:
        proc = subprocess.run(
            [magick_bin, f"{frame_path}[0]", "-resize", "48x48!", "-alpha", "off", "-depth", "8", "rgb:-"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=10.0,
            check=False,
        )
        if proc.returncode != 0 or len(proc.stdout) < 3:
            return []
        data = proc.stdout
        return [(data[i], data[i + 1], data[i + 2]) for i in range(0, len(data) - 2, 3)]
    except (OSError, subprocess.SubprocessError):
        return []


def _sample_pixels_pure_png(frame_path: Path) -> list[tuple[int, int, int]]:
    try:
        raw = frame_path.read_bytes()
    except OSError:
        return []
    if not raw.startswith(b"\x89PNG\r\n\x1a\n"):
        return []
    pos = 8
    width = height = bit_depth = color_type = 0
    idat_chunks: list[bytes] = []
    while pos + 8 <= len(raw):
        length, ctype = struct.unpack(">I4s", raw[pos : pos + 8])
        pos += 8
        cdata = raw[pos : pos + length]
        pos += length + 4
        if ctype == b"IHDR" and len(cdata) >= 13:
            width, height, bit_depth, color_type, _, _, interlace = struct.unpack(">IIBBBBB", cdata[:13])
            if bit_depth != 8 or interlace != 0 or color_type not in (2, 6):
                return []
        elif ctype == b"IDAT":
            idat_chunks.append(cdata)
        elif ctype == b"IEND":
            break
    if width <= 0 or height <= 0 or not idat_chunks:
        return []
    bpp = 3 if color_type == 2 else 4
    stride = width * bpp
    try:
        decomp = zlib.decompress(b"".join(idat_chunks))
    except zlib.error:
        return []
    if len(decomp) < height * (stride + 1):
        return []
    prev = bytearray(stride)
    step_y = max(1, height // 48)
    step_x = max(1, width // 48)
    pixels: list[tuple[int, int, int]] = []
    off = 0
    for y in range(height):
        ftype = decomp[off]
        off += 1
        cur = bytearray(decomp[off : off + stride])
        off += stride
        if ftype == 1:
            for i in range(bpp, stride):
                cur[i] = (cur[i] + cur[i - bpp]) & 0xFF
        elif ftype == 2:
            for i in range(stride):
                cur[i] = (cur[i] + prev[i]) & 0xFF
        elif ftype == 3:
            for i in range(stride):
                left = cur[i - bpp] if i >= bpp else 0
                cur[i] = (cur[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif ftype == 4:
            for i in range(stride):
                a = cur[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                cur[i] = (cur[i] + pr) & 0xFF
        if y % step_y == 0:
            for x in range(0, width, step_x):
                idx = x * bpp
                pixels.append((cur[idx], cur[idx + 1], cur[idx + 2]))
        prev = cur
    return pixels


def extract_via_fallback(frame_path: Path, original_path: Path) -> dict[str, Any]:
    pixels = _sample_pixels_magick(frame_path) or _sample_pixels_pure_png(frame_path)
    if not pixels:
        return build_fallback_palette("#0A84FF", source="fallback", wallpaper=str(original_path))

    bucket_weights = [0.0] * 24
    bucket_sums = [[0.0, 0.0, 0.0] for _ in range(24)]
    avg_r = avg_g = avg_b = 0.0

    for r, g, b in pixels:
        avg_r += r
        avg_g += g
        avg_b += b
        h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
        if v < 0.08 or s < 0.10:
            continue
        weight = (s ** 1.6) * (0.35 + 0.65 * v)
        bidx = int(h * 24.0) % 24
        bucket_weights[bidx] += weight
        bucket_sums[bidx][0] += r * weight
        bucket_sums[bidx][1] += g * weight
        bucket_sums[bidx][2] += b * weight

    best_idx = max(range(24), key=lambda i: bucket_weights[i])
    if bucket_weights[best_idx] > 0.5:
        w = bucket_weights[best_idx]
        primary_rgb = (
            int(round(bucket_sums[best_idx][0] / w)),
            int(round(bucket_sums[best_idx][1] / w)),
            int(round(bucket_sums[best_idx][2] / w)),
        )
        sec_idx = max(
            range(24),
            key=lambda i: bucket_weights[i] if min((i - best_idx) % 24, (best_idx - i) % 24) >= 3 else 0.0,
        )
        if bucket_weights[sec_idx] > 0.25:
            sw = bucket_weights[sec_idx]
            secondary_rgb = (
                int(round(bucket_sums[sec_idx][0] / sw)),
                int(round(bucket_sums[sec_idx][1] / sw)),
                int(round(bucket_sums[sec_idx][2] / sw)),
            )
        else:
            h, l, s = colorsys.rgb_to_hls(*(c / 255.0 for c in primary_rgb))
            secondary_rgb = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb((h + 0.09) % 1.0, l, s * 0.7))
    else:
        n = max(1, len(pixels))
        primary_rgb = (int(avg_r / n), int(avg_g / n), int(avg_b / n))
        if max(primary_rgb) - min(primary_rgb) < 8:
            primary_rgb = (10, 132, 255)
        secondary_rgb = mix_rgb(primary_rgb, (160, 175, 200), 0.35)

    p_hex = to_hex(primary_rgb)
    s_hex = to_hex(secondary_rgb)
    return {
        "source": "fallback",
        "wallpaper": str(original_path),
        "dark": build_mode_tokens(p_hex, None, p_hex, s_hex, None, None, None, None, None, is_light=False),
        "light": build_mode_tokens(p_hex, None, p_hex, s_hex, None, None, None, None, None, is_light=True),
    }


# =============================================================================
# BACKEND DETECTION & INI HELPERS
# =============================================================================
def detect_qt_platform_theme() -> str:
    if Path("/usr/lib/qt6/plugins/platformthemes/libKDEPlasmaPlatformTheme6.so").is_file():
        return "kde"
    if Path("/usr/lib/qt6/plugins/platformthemes/libqt6ct.so").is_file() or shutil.which("qt6ct"):
        return "qt6ct"
    return "qt6ct"


def detect_qt_style() -> str:
    if Path("/usr/lib/qt6/plugins/styles/breeze6.so").is_file():
        return "Breeze"
    return "Fusion"


def detect_icon_theme(is_light: bool) -> str:
    if is_light:
        return "breeze" if Path("/usr/share/icons/breeze/index.theme").is_file() else "Adwaita"
    return "breeze-dark" if Path("/usr/share/icons/breeze-dark/index.theme").is_file() else "Adwaita"


def detect_gtk_theme(is_light: bool) -> str:
    if is_light:
        return "adw-gtk3" if Path("/usr/share/themes/adw-gtk3/index.theme").is_file() else "Adwaita"
    if Path("/usr/share/themes/adw-gtk3-dark/index.theme").is_file():
        return "adw-gtk3-dark"
    return "Adwaita-dark"


def _update_ini_sections(path: Path, section_updates: dict[str, dict[str, str]], strip_patterns: list[str] | None = None) -> None:
    """Idempotently update multiple INI [sections] while preserving unrelated sections/keys."""
    if path.is_file():
        raw_lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    else:
        raw_lines = []

    if strip_patterns:
        compiled = [re.compile(p, re.IGNORECASE) for p in strip_patterns]
        lines = [ln for ln in raw_lines if not any(c.search(ln) for c in compiled)]
    else:
        lines = raw_lines

    for section, updates in section_updates.items():
        target_header = f"[{section.lower()}]"
        out: list[str] = []
        in_section = False
        found_section = False
        seen_keys: set[str] = set()

        for line in lines:
            stripped = line.strip()
            if stripped.startswith("[") and stripped.endswith("]"):
                if in_section:
                    for k, v in updates.items():
                        if k not in seen_keys:
                            out.append(f"{k}={v}")
                            seen_keys.add(k)
                in_section = stripped.lower() == target_header
                if in_section:
                    found_section = True
                out.append(line)
                continue

            if in_section and "=" in line and not stripped.startswith(("#", ";")):
                key = line.split("=", 1)[0].strip()
                if key in updates:
                    out.append(f"{key}={updates[key]}")
                    seen_keys.add(key)
                    continue
            out.append(line)

        if in_section:
            for k, v in updates.items():
                if k not in seen_keys:
                    out.append(f"{k}={v}")
                    seen_keys.add(k)

        if not found_section:
            if out and out[-1].strip():
                out.append("")
            out.append(f"[{section}]")
            for k, v in updates.items():
                out.append(f"{k}={v}")

        lines = out

    atomic_write_text(path, "\n".join(lines).rstrip() + "\n")


# =============================================================================
# 2. KDE / DOLPHIN (~/.config/kdeglobals, ~/.config/dolphinrc + ReticleDynamic.colors)
# =============================================================================
def apply_kde_theme(tokens: dict[str, Any], is_light: bool) -> dict[str, Any]:
    icon_theme = detect_icon_theme(is_light)
    accent_rgb = parse_hex(tokens["accent"])
    accent_text_rgb = parse_hex(tokens["accentText"])
    error_rgb = parse_hex(tokens.get("error", "#D70015" if is_light else "#FF453A"))

    if not is_light:
        view_bg = (18, 18, 22)
        view_alt = (24, 24, 29)
        win_bg = (24, 24, 29)
        win_alt = (31, 32, 39)
        btn_bg = (32, 33, 40)
        btn_alt = (40, 41, 50)
        hdr_bg = (20, 20, 25)
        hdr_alt = (28, 29, 36)
        tip_bg = (28, 29, 36)
        fg_norm = (235, 235, 240)
        fg_muted = (148, 150, 162)
        pos_rgb = (48, 209, 88)
        neu_rgb = (255, 159, 10)
    else:
        view_bg = (252, 252, 254)
        view_alt = (244, 244, 247)
        win_bg = (244, 244, 247)
        win_alt = (234, 235, 240)
        btn_bg = (236, 237, 242)
        btn_alt = (224, 226, 233)
        hdr_bg = (240, 241, 245)
        hdr_alt = (232, 234, 240)
        tip_bg = (252, 252, 254)
        fg_norm = (24, 24, 28)
        fg_muted = (96, 98, 110)
        pos_rgb = (36, 138, 61)
        neu_rgb = (180, 96, 0)

    sel_bg = accent_rgb
    sel_fg = accent_text_rgb

    def _block(
        bg_norm: tuple[int, int, int],
        bg_alt: tuple[int, int, int],
        fg: tuple[int, int, int] = fg_norm,
        fg_inact: tuple[int, int, int] = fg_muted,
    ) -> dict[str, str]:
        return {
            "BackgroundAlternate": rgb_csv(bg_alt),
            "BackgroundNormal": rgb_csv(bg_norm),
            "DecorationFocus": rgb_csv(accent_rgb),
            "DecorationHover": rgb_csv(accent_rgb),
            "ForegroundActive": rgb_csv(accent_rgb),
            "ForegroundInactive": rgb_csv(fg_inact),
            "ForegroundLink": rgb_csv(accent_rgb),
            "ForegroundNegative": rgb_csv(error_rgb),
            "ForegroundNeutral": rgb_csv(neu_rgb),
            "ForegroundNormal": rgb_csv(fg),
            "ForegroundPositive": rgb_csv(pos_rgb),
            "ForegroundVisited": rgb_csv(accent_rgb),
        }

    wm_block = {
        "activeBackground": rgb_csv(hdr_bg),
        "activeBlend": rgb_csv(fg_norm),
        "activeForeground": rgb_csv(fg_norm),
        "inactiveBackground": rgb_csv(win_bg),
        "inactiveBlend": rgb_csv(fg_muted),
        "inactiveForeground": rgb_csv(fg_muted),
    }

    kde_sections: dict[str, dict[str, str]] = {
        "General": {
            "ColorScheme": "ReticleDynamic",
            "Name": "ReticleDynamic",
        },
        "Icons": {
            "Theme": icon_theme,
        },
        "KDE": {
            "contrast": "4",
        },
        "ColorEffects:Disabled": {
            "Color": rgb_csv(view_bg),
            "ColorAmount": "0",
            "ColorEffect": "0",
            "ContrastAmount": "0.65",
            "ContrastEffect": "1",
            "IntensityAmount": "0.1",
            "IntensityEffect": "2",
        },
        "ColorEffects:Inactive": {
            "ChangeSelectionColor": "true",
            "Color": rgb_csv(fg_muted),
            "ColorAmount": "0.025",
            "ColorEffect": "2",
            "ContrastAmount": "0.1",
            "ContrastEffect": "2",
            "Enable": "false",
            "IntensityAmount": "0",
            "IntensityEffect": "0",
        },
        "Colors:View": _block(view_bg, view_alt),
        "Colors:Window": _block(win_bg, win_alt),
        "Colors:Button": _block(btn_bg, btn_alt),
        "Colors:Selection": _block(sel_bg, sel_bg, sel_fg, sel_fg),
        "Colors:Tooltip": _block(tip_bg, win_alt),
        "Colors:Complementary": _block(win_bg, view_bg),
        "Colors:Header": _block(hdr_bg, hdr_alt),
        "Colors:Header][Inactive": _block(win_bg, hdr_bg, mix_rgb(fg_norm, fg_muted, 0.35)),
        "Colors:WM": wm_block,
        "WM": wm_block,
    }

    kdeglobals_path = config_base_dir() / "kdeglobals"
    _update_ini_sections(
        kdeglobals_path,
        kde_sections,
        strip_patterns=[r"noctalia"],
    )

    scheme_path = Path.home() / ".local" / "share" / "color-schemes" / "ReticleDynamic.colors"
    scheme_lines = [
        "[General]",
        "ColorScheme=ReticleDynamic",
        "Name=ReticleDynamic",
        "shadeSortColumn=true",
        "",
    ]
    for sec_name, kv in kde_sections.items():
        if sec_name in ("General", "Icons", "KDE"):
            continue
        scheme_lines.append(f"[{sec_name}]")
        for k, v in kv.items():
            scheme_lines.append(f"{k}={v}")
        scheme_lines.append("")
    atomic_write_text(scheme_path, "\n".join(scheme_lines))

    dolphinrc_path = config_base_dir() / "dolphinrc"
    _update_ini_sections(
        dolphinrc_path,
        {
            "UiSettings": {
                "ColorScheme": "ReticleDynamic",
            }
        },
    )

    return {
        "kdeglobals": str(kdeglobals_path),
        "dolphinrc": str(dolphinrc_path),
        "colorScheme": str(scheme_path),
        "iconTheme": icon_theme,
    }


# =============================================================================
# 3. QT6CT & QT5CT FALLBACK
# =============================================================================
def apply_qtct_theme(tokens: dict[str, Any], is_light: bool) -> dict[str, Any]:
    icon_theme = detect_icon_theme(is_light)
    qt_style = detect_qt_style()
    accent_rgb = parse_hex(tokens["accent"])
    accent_text_rgb = parse_hex(tokens["accentText"])

    if not is_light:
        base_rgb = (18, 18, 22)
        win_rgb = (24, 24, 29)
        btn_rgb = (32, 33, 40)
        alt_rgb = (22, 22, 27)
        tip_rgb = (28, 29, 36)
        fg_rgb = (235, 235, 240)
        muted_rgb = (148, 150, 162)
        bright_rgb = (255, 255, 255)
        light_rgb = (54, 56, 66)
        midlight_rgb = (42, 44, 52)
        dark_rgb = (10, 10, 13)
        mid_rgb = (28, 29, 35)
        shadow_rgb = (0, 0, 0)
    else:
        base_rgb = (252, 252, 254)
        win_rgb = (244, 244, 247)
        btn_rgb = (236, 237, 242)
        alt_rgb = (240, 241, 245)
        tip_rgb = (252, 252, 254)
        fg_rgb = (24, 24, 28)
        muted_rgb = (108, 110, 122)
        bright_rgb = (0, 0, 0)
        light_rgb = (255, 255, 255)
        midlight_rgb = (246, 247, 250)
        dark_rgb = (178, 180, 190)
        mid_rgb = (212, 214, 222)
        shadow_rgb = (120, 122, 132)

    # Complete 20-color hex Qt palette:
    # 0:WindowText, 1:Button, 2:Light, 3:Midlight, 4:Dark, 5:Mid, 6:Text,
    # 7:BrightText, 8:ButtonText, 9:Base, 10:Window, 11:Shadow, 12:Highlight,
    # 13:HighlightedText, 14:Link, 15:LinkVisited, 16:AlternateBase,
    # 17:NoRole, 18:ToolTipBase, 19:ToolTipText
    active_20 = [
        to_argb_hex(fg_rgb),
        to_argb_hex(btn_rgb),
        to_argb_hex(light_rgb),
        to_argb_hex(midlight_rgb),
        to_argb_hex(dark_rgb),
        to_argb_hex(mid_rgb),
        to_argb_hex(fg_rgb),
        to_argb_hex(bright_rgb),
        to_argb_hex(fg_rgb),
        to_argb_hex(base_rgb),
        to_argb_hex(win_rgb),
        to_argb_hex(shadow_rgb),
        to_argb_hex(accent_rgb),
        to_argb_hex(accent_text_rgb),
        to_argb_hex(accent_rgb),
        to_argb_hex(accent_rgb),
        to_argb_hex(alt_rgb),
        to_argb_hex(base_rgb),
        to_argb_hex(tip_rgb),
        to_argb_hex(fg_rgb),
    ]
    inactive_20 = list(active_20)
    inactive_20[12] = to_argb_hex(mix_rgb(win_rgb, accent_rgb, 0.45))
    inactive_20[13] = to_argb_hex(fg_rgb)

    disabled_20 = list(active_20)
    disabled_20[0] = to_argb_hex(muted_rgb)
    disabled_20[6] = to_argb_hex(muted_rgb)
    disabled_20[8] = to_argb_hex(muted_rgb)
    disabled_20[12] = to_argb_hex(btn_rgb)
    disabled_20[13] = to_argb_hex(muted_rgb)

    palette_conf = (
        "[ColorScheme]\n"
        "# Managed by Reticle Theme Engine (theme_apply.py)\n"
        f"active_colors={', '.join(active_20)}\n"
        f"disabled_colors={', '.join(disabled_20)}\n"
        f"inactive_colors={', '.join(inactive_20)}\n"
    )

    updated_dirs: list[str] = []
    targets = [(config_base_dir() / "qt6ct", "qt6ct.conf", True)]
    qt5_dir = config_base_dir() / "qt5ct"
    if qt5_dir.is_dir():
        targets.append((qt5_dir, "qt5ct.conf", False))

    for qdir, ini_name, always_create in targets:
        if not always_create and not qdir.is_dir():
            continue
        scheme_path = qdir / "colors" / "reticle.conf"
        atomic_write_text(scheme_path, palette_conf)
        ini_path = qdir / ini_name
        _update_ini_sections(
            ini_path,
            {
                "Appearance": {
                    "color_scheme_path": str(scheme_path),
                    "custom_palette": "true",
                    "icon_theme": icon_theme,
                    "standard_dialogs": "gtk3",
                    "style": qt_style,
                }
            },
            strip_patterns=[r"noctalia"],
        )
        updated_dirs.append(str(qdir))

    return {"dirs": updated_dirs, "style": qt_style, "iconTheme": icon_theme}


# =============================================================================
# 4. GTK3 & GTK4 + GSETTINGS / XDG PORTAL
# =============================================================================
def apply_gtk_and_portal(tokens: dict[str, Any], is_light: bool) -> dict[str, Any]:
    gtk_theme = detect_gtk_theme(is_light)
    icon_theme = detect_icon_theme(is_light)
    prefer_dark = "0" if is_light else "1"
    accent = tokens["accent"]
    accent_fg = tokens["accentText"]
    outline = tokens["borderInactive"]

    if not is_light:
        win_bg = "#18181D"
        view_bg = "#121216"
        header_bg = "#141419"
        card_bg = "#1F2027"
        fg = "#EBEBF0"
    else:
        win_bg = "#F4F4F7"
        view_bg = "#FCFCFE"
        header_bg = "#F0F1F5"
        card_bg = "#EAEBF0"
        fg = "#18181C"

    colors_css = (
        "/* Managed by Reticle Theme Engine (theme_apply.py) — do not hand-edit */\n"
        f"@define-color accent_color {accent};\n"
        f"@define-color accent_bg_color {accent};\n"
        f"@define-color accent_fg_color {accent_fg};\n"
        f"@define-color window_bg_color {win_bg};\n"
        f"@define-color window_fg_color {fg};\n"
        f"@define-color view_bg_color {view_bg};\n"
        f"@define-color view_fg_color {fg};\n"
        f"@define-color headerbar_bg_color {header_bg};\n"
        f"@define-color headerbar_fg_color {fg};\n"
        "@define-color headerbar_backdrop_color @window_bg_color;\n"
        f"@define-color popover_bg_color {card_bg};\n"
        f"@define-color popover_fg_color {fg};\n"
        f"@define-color card_bg_color {card_bg};\n"
        f"@define-color card_fg_color {fg};\n"
        f"@define-color dialog_bg_color {win_bg};\n"
        f"@define-color dialog_fg_color {fg};\n"
        f"@define-color sidebar_bg_color {header_bg};\n"
        f"@define-color sidebar_fg_color {fg};\n"
        "@define-color sidebar_backdrop_color @window_bg_color;\n"
        f"@define-color sidebar_border_color {outline};\n"
    )

    written: list[str] = []
    for ver in ("gtk-3.0", "gtk-4.0"):
        gdir = config_base_dir() / ver
        colors_path = gdir / "colors.css"
        atomic_write_text(colors_path, colors_css)
        # Keep reticle-colors.css synced if legacy configs reference it
        compat_colors_path = gdir / "reticle-colors.css"
        if compat_colors_path.is_file():
            atomic_write_text(compat_colors_path, colors_css)

        gtk_css_path = gdir / "gtk.css"
        existing_lines: list[str] = []
        if gtk_css_path.is_file():
            for ln in gtk_css_path.read_text(encoding="utf-8", errors="replace").splitlines():
                low = ln.strip().lower()
                if "noctalia" in low or "reticle-colors.css" in low or "colors.css" in low:
                    continue
                if ln.strip():
                    existing_lines.append(ln)
        final_css = ["@import 'colors.css';"] + existing_lines
        atomic_write_text(gtk_css_path, "\n".join(final_css) + "\n")

        _update_ini_sections(
            gdir / "settings.ini",
            {
                "Settings": {
                    "gtk-theme-name": gtk_theme,
                    "gtk-icon-theme-name": icon_theme,
                    "gtk-application-prefer-dark-theme": prefer_dark,
                }
            },
            strip_patterns=[r"noctalia"],
        )
        written.append(str(colors_path))

    scheme = "prefer-light" if is_light else "prefer-dark"
    gsettings_ok = False
    if shutil.which("gsettings"):
        rc1, _, _ = run_cmd(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", scheme], timeout=3.0)
        run_cmd(["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", gtk_theme], timeout=3.0)
        run_cmd(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", icon_theme], timeout=3.0)
        gsettings_ok = rc1 == 0

    return {
        "files": written,
        "colorScheme": scheme,
        "gtkTheme": gtk_theme,
        "iconTheme": icon_theme,
        "gsettingsApplied": gsettings_ok,
    }


# =============================================================================
# 5. HYPRLAND BORDERS, TERMINAL & GREETER SYNC
# =============================================================================
def apply_hyprland_accents(tokens: dict[str, Any], is_light: bool) -> dict[str, Any]:
    cfg_dir = config_base_dir() / "hypr"
    active_hex = hex_strip(tokens["borderActive"])
    accent_hex = hex_strip(tokens["accent"])
    inactive_hex = hex_strip(tokens["borderInactive"])
    inactive_alpha = "88" if is_light else "66"

    # Persisted color snippet sourced by reticle-theme.lua via pcall(require, "reticle-theme-colors")
    colors_lua_path = cfg_dir / "reticle-theme-colors.lua"
    colors_lua = (
        "-- Managed by Reticle Theme Engine (theme_apply.py) — dynamic border colors\n"
        "hl.config({\n"
        "    general = {\n"
        "        col = {\n"
        "            active_border = {\n"
        f'                colors = {{ "rgba({active_hex}ff)", "rgba({accent_hex}ff)" }},\n'
        "                angle = 45,\n"
        "            },\n"
        f'            inactive_border = "rgba({inactive_hex}{inactive_alpha})",\n'
        "        },\n"
        "    },\n"
        "})\n"
    )
    atomic_write_text(colors_lua_path, colors_lua)

    # Also keep Hyprlang .conf fallback synced
    conf_path = cfg_dir / "reticle-theme.conf"
    qt_backend = detect_qt_platform_theme()
    conf_content = (
        "# Managed by Reticle Theme Engine (theme_apply.py)\n"
        "env = XDG_CURRENT_DESKTOP,Hyprland\n"
        "env = XDG_SESSION_TYPE,wayland\n"
        "env = QT_QPA_PLATFORM,wayland;xcb\n"
        f"env = QT_QPA_PLATFORMTHEME,{qt_backend}\n"
        "env = ELECTRON_OZONE_PLATFORM_HINT,auto\n"
        "general {\n"
        "    resize_on_border = false\n"
        f"    col.active_border = rgb({active_hex}) rgb({accent_hex}) 45deg\n"
        f"    col.inactive_border = rgba({inactive_hex}{inactive_alpha})\n"
        "}\n"
        "misc {\n"
        "    disable_hyprland_logo = true\n"
        "    disable_splash_rendering = true\n"
        "    force_default_wallpaper = 0\n"
        "    background_color = rgb(000000)\n"
        "}\n"
    )
    atomic_write_text(conf_path, conf_content)

    live_ok = False
    live_detail = ""
    if shutil.which("hyprctl") and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        is_lua = (cfg_dir / "hyprland.lua").is_file()
        if is_lua:
            lua_expr = (
                "hl.config({ general = { col = { "
                f'active_border = {{ colors = {{ "rgba({active_hex}ff)", "rgba({accent_hex}ff)" }}, angle = 45 }}, '
                f'inactive_border = "rgba({inactive_hex}{inactive_alpha})" '
                "} } })"
            )
            rc, out, err = run_cmd(["hyprctl", "--batch", f"eval {lua_expr}"], timeout=3.0)
            low = (out + " " + err).lower()
            live_ok = rc == 0 and "error" not in low and "unknown request" not in low
            live_detail = out or err
        if not live_ok:
            rc2, out2, err2 = run_cmd(
                [
                    "hyprctl",
                    "--batch",
                    f"keyword general:col.active_border rgb({active_hex}) rgb({accent_hex}) 45deg ; "
                    f"keyword general:col.inactive_border rgba({inactive_hex}{inactive_alpha})",
                ],
                timeout=3.0,
            )
            low2 = (out2 + " " + err2).lower()
            live_ok = rc2 == 0 and "error" not in low2 and "unknown request" not in low2
            live_detail = out2 or err2

    return {
        "colorsLuaPath": str(colors_lua_path),
        "confPath": str(conf_path),
        "liveApplied": live_ok,
        "detail": live_detail,
    }


def apply_terminal_colors(tokens: dict[str, Any], is_light: bool) -> str:
    bg = "#FCFCFE" if is_light else "#121216"
    fg = "#18181C" if is_light else "#EBEBF0"
    card = "#EAEBF0" if is_light else "#1F2027"
    accent = tokens["accent"]
    accent_text = tokens["accentText"]
    border_active = tokens["borderActive"]
    border_inactive = tokens["borderInactive"]
    pal = list(tokens.get("terminalPalette") or [])
    while len(pal) < 16:
        pal.append(accent)

    lines = [
        "# Managed by Reticle Theme Engine (theme_apply.py)",
        f"foreground {fg}",
        f"background {bg}",
        f"cursor {accent}",
        f"cursor_text_color {accent_text}",
        f"selection_foreground {accent_text}",
        f"selection_background {accent}",
        f"active_border_color {border_active}",
        f"inactive_border_color {border_inactive}",
        f"active_tab_foreground {accent_text}",
        f"active_tab_background {accent}",
        f"inactive_tab_foreground {fg}",
        f"inactive_tab_background {card}",
        "",
    ]
    for idx in range(16):
        lines.append(f"color{idx} {pal[idx]}")
    lines.append("")
    term_path = reticle_config_dir() / "terminal-colors.conf"
    atomic_write_text(term_path, "\n".join(lines))
    return str(term_path)


def sync_greeter_theme(tokens: dict[str, Any], mode: str, dynamic_enabled: bool) -> dict[str, Any]:
    """Update /var/lib/reticle-greeter/theme.json directly if writable so greetd stays synced."""
    if not GREETER_THEME_PATH.parent.is_dir():
        return {"synced": False, "reason": "greeter dir absent"}
    if not os.access(GREETER_THEME_PATH.parent, os.W_OK):
        return {"synced": False, "reason": "not writable"}

    existing: dict[str, Any] = {}
    if GREETER_THEME_PATH.is_file():
        try:
            loaded = json.loads(GREETER_THEME_PATH.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                existing = loaded
        except (OSError, json.JSONDecodeError):
            existing = {}

    payload = dict(existing)
    payload.update(
        {
            "accent": tokens["accent"],
            "accentSoft": tokens["accentSoft"],
            "accentText": tokens["accentText"],
            "surfaceTint": tokens["surfaceTint"],
            "borderActive": tokens["borderActive"],
            "mode": mode,
            "dynamicThemeEnabled": dynamic_enabled,
            "updatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat(),
        }
    )
    try:
        atomic_write_text(GREETER_THEME_PATH, json.dumps(payload, indent=2) + "\n")
        os.chmod(GREETER_THEME_PATH, 0o664)
        return {"synced": True, "path": str(GREETER_THEME_PATH)}
    except OSError as exc:
        return {"synced": False, "reason": str(exc)}


# =============================================================================
# MAIN ENTRYPOINT
# =============================================================================
def parse_bool(raw: str | bool | None, default: bool = True) -> bool:
    if isinstance(raw, bool):
        return raw
    if raw is None or str(raw).strip() == "":
        return default
    return str(raw).strip().lower() not in ("0", "false", "no", "off")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description="Reticle Shell unified Dark/Light + matugen wallpaper theme engine."
    )
    parser.add_argument(
        "--mode",
        default=None,
        help="Target color mode: dark or light (also accepts legacy obsidian/slate as dark).",
    )
    parser.add_argument(
        "--wallpaper",
        default=None,
        help="Optional wallpaper image/GIF path for matugen accent generation.",
    )
    parser.add_argument(
        "--dynamic",
        default=None,
        help="true|false: whether to derive accents from wallpaper (defaults to settings.json or true).",
    )
    parser.add_argument(
        "--manual-accent",
        default=None,
        help="Fallback or manual accent #HEX color.",
    )
    parser.add_argument(
        "--accent-hex",
        default=None,
        help="Explicit accent #RRGGBB override (e.g., interactive TouchGrid wallpaper style).",
    )
    args = parser.parse_args(argv)

    saved_settings = load_settings_json()
    mode = normalize_mode(args.mode if args.mode is not None else saved_settings.get("themeMode", "dark"))
    is_light = mode == "light"
    dynamic_enabled = parse_bool(
        args.dynamic if args.dynamic is not None else saved_settings.get("dynamicThemeEnabled", True),
        default=True,
    )
    manual_accent = (
        args.manual_accent
        if args.manual_accent
        else str(saved_settings.get("manualAccent") or "#0A84FF")
    ).strip()
    if not HEX_RE.match(manual_accent):
        manual_accent = "#0A84FF"

    raw_wallpaper = args.wallpaper if args.wallpaper is not None else str(saved_settings.get("wallpaperPath") or "")
    wp_path = normalize_input_path(raw_wallpaper)
    explicit_accent = (args.accent_hex or "").strip()

    palette: dict[str, Any]
    if explicit_accent and HEX_RE.match(explicit_accent):
        palette = build_fallback_palette(
            to_hex(parse_hex(explicit_accent)),
            source="touchgrid",
            wallpaper="touchgrid",
        )
    elif dynamic_enabled and wp_path is not None and wp_path.is_file():
        frame_path = resolve_extraction_frame(wp_path)
        extracted = extract_via_matugen(frame_path, wp_path, mode)
        if extracted is None:
            extracted = extract_via_fallback(frame_path, wp_path)
        palette = extracted
    elif not dynamic_enabled:
        palette = build_fallback_palette(
            manual_accent,
            source="manual",
            wallpaper=str(wp_path) if wp_path else "",
        )
    else:
        palette = build_fallback_palette(
            DEFAULT_ACCENT_LIGHT if is_light else DEFAULT_ACCENT_DARK,
            source="fallback",
            wallpaper="",
        )

    active_tokens = palette["light" if is_light else "dark"]

    # 1. Persist ~/.config/reticle/theme.json (+ compat ~/.config/reticle/theme_palette.json)
    theme_doc: dict[str, Any] = {
        "mode": mode,
        "source": palette["source"],
        "wallpaper": palette.get("wallpaper", ""),
        "dynamicThemeEnabled": dynamic_enabled,
        "qtPlatformTheme": detect_qt_platform_theme(),
        "primary": active_tokens["primary"],
        "on_primary": active_tokens["on_primary"],
        "secondary": active_tokens["secondary"],
        "surface": active_tokens["surface"],
        "surface_container": active_tokens["surface_container"],
        "on_surface": active_tokens["on_surface"],
        "outline": active_tokens["outline"],
        "error": active_tokens["error"],
        "active": active_tokens,
        "dark": palette["dark"],
        "light": palette["light"],
    }
    atomic_write_text(theme_json_path(), json.dumps(theme_doc, indent=2) + "\n")
    atomic_write_text(
        palette_compat_path(),
        json.dumps(
            {
                "source": palette["source"],
                "wallpaper": palette.get("wallpaper", ""),
                "dark": palette["dark"],
                "light": palette["light"],
            },
            indent=2,
        )
        + "\n",
    )

    # 2..8. Propagate system-wide
    kde_res = apply_kde_theme(active_tokens, is_light)
    qtct_res = apply_qtct_theme(active_tokens, is_light)
    gtk_res = apply_gtk_and_portal(active_tokens, is_light)
    hypr_res = apply_hyprland_accents(active_tokens, is_light)
    term_path = apply_terminal_colors(active_tokens, is_light)
    greeter_res = sync_greeter_theme(active_tokens, mode, dynamic_enabled)

    output = dict(theme_doc)
    output["propagated"] = {
        "kde": kde_res,
        "qtct": qtct_res,
        "gtk": gtk_res,
        "hyprland": hypr_res,
        "terminal": term_path,
        "greeter": greeter_res,
    }
    print(json.dumps(output, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
