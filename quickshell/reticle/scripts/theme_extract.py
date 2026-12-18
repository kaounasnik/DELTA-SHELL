#!/usr/bin/env python3
"""Dynamic Wallpaper Color Extraction & System Theme Propagation for Reticle Shell.

Usage:
    theme_extract.py <image_or_gif_path> [--apply] [--mode obsidian|slate|light]
                                         [--dynamic true|false] [--manual-accent #HEX]
    theme_extract.py --propagate-only    [--mode obsidian|slate|light]
                                         [--dynamic true|false] [--manual-accent #HEX]

Outputs normalized Reticle theme palette JSON on stdout and atomically persists
~/.config/reticle/theme_palette.json.
"""

from __future__ import annotations

import argparse
import colorsys
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import urllib.parse
import zlib
from pathlib import Path
from typing import Any

HEX_RE = re.compile(r"^#?([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$")
TMP_GIF_FRAME = Path("/tmp/reticle-matugen-frame.png")


# =============================================================================
# PATH & I/O HELPERS
# =============================================================================
def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".config")


def reticle_config_dir() -> Path:
    return config_base_dir() / "reticle"


def palette_file_path() -> Path:
    return reticle_config_dir() / "theme_palette.json"


def atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    tmp.write_text(content, encoding="utf-8")
    os.replace(tmp, path)


def normalize_input_path(raw: str) -> Path:
    text = (raw or "").strip()
    if text.startswith("file://"):
        text = urllib.parse.unquote(text[7:])
    text = os.path.expanduser(text)
    return Path(text).resolve()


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
# COLOR MATH & CONTRAST CLAMPING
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


def hex_strip(hx: str) -> str:
    return to_hex(parse_hex(hx))[1:].lower()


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
    """Ensure accent has vibrant legibility on deep OLED dark surfaces."""
    r, g, b = (c / 255.0 for c in rgb)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    # Keep saturation tasteful (never muddy, never neon-clipped)
    if s > 0.06:
        s = max(0.38, min(0.88, s))
    l = max(0.56, min(0.78, l))
    cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    dark_bg = (10, 11, 14)
    while contrast_ratio(cand, dark_bg) < 4.6 and l < 0.86:
        l += 0.03
        cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    return cand


def ensure_light_accent(rgb: tuple[int, int, int]) -> tuple[int, int, int]:
    """Ensure accent has crisp >= 4.5:1 contrast against bright light-mode glass."""
    r, g, b = (c / 255.0 for c in rgb)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    if s > 0.06:
        s = max(0.42, min(0.85, s))
    l = max(0.28, min(0.44, l))
    cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    light_bg = (245, 245, 248)
    while contrast_ratio(cand, light_bg) < 4.6 and l > 0.16:
        l -= 0.025
        cand = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb(h, l, s))
    return cand


def pick_on_accent_text(accent_rgb: tuple[int, int, int]) -> str:
    dark_ink = (11, 12, 16)
    light_ink = (255, 255, 255)
    return to_hex(dark_ink) if contrast_ratio(accent_rgb, dark_ink) >= contrast_ratio(accent_rgb, light_ink) else to_hex(light_ink)


def build_terminal_palette(
    accent_rgb: tuple[int, int, int],
    secondary_rgb: tuple[int, int, int],
    is_light: bool,
    base16_map: dict[str, str] | None = None,
) -> list[str]:
    """Generate a legible 16-color ANSI palette anchored to the extracted theme."""
    h_acc, _, s_acc = colorsys.rgb_to_hls(*(c / 255.0 for c in accent_rgb))
    h_sec, _, _ = colorsys.rgb_to_hls(*(c / 255.0 for c in secondary_rgb))

    def _ansi(hue_deg: float, sat: float, lum: float) -> str:
        # Gently pull hues ~12% toward theme accent for cohesion while preserving ANSI semantics
        r, g, b = colorsys.hls_to_rgb((hue_deg % 360.0) / 360.0, lum, sat)
        base = (int(round(r * 255)), int(round(g * 255)), int(round(b * 255)))
        blended = mix_rgb(base, accent_rgb, 0.10)
        return to_hex(blended)

    if not is_light:
        bg0 = to_hex(mix_rgb((10, 11, 15), accent_rgb, 0.05))
        bg8 = to_hex(mix_rgb((66, 70, 82), accent_rgb, 0.10))
        fg7 = to_hex(mix_rgb((218, 222, 232), accent_rgb, 0.06))
        fg15 = "#F5F5F7"
        pal = [
            bg0,
            _ansi(4, 0.78, 0.62),    # red
            _ansi(142, 0.62, 0.56),  # green
            _ansi(38, 0.82, 0.60),   # yellow
            to_hex(ensure_dark_accent(accent_rgb)),  # blue/primary
            _ansi((h_sec * 360.0 + 280.0) * 0.5 if s_acc > 0.1 else 280.0, 0.68, 0.66),  # magenta
            _ansi(192, 0.70, 0.60),  # cyan
            fg7,
            bg8,
            _ansi(4, 0.86, 0.70),    # bright red
            _ansi(142, 0.68, 0.66),  # bright green
            _ansi(42, 0.88, 0.68),   # bright yellow
            to_hex(clamp_hls_rgb(accent_rgb, 0.68, 0.84, 0.45, 0.90)),  # bright primary
            _ansi(284, 0.76, 0.74),  # bright magenta
            _ansi(192, 0.78, 0.70),  # bright cyan
            fg15,
        ]
    else:
        bg0 = "#1C1C1F"
        bg8 = "#54565F"
        fg7 = "#D6D8E0"
        fg15 = "#F5F5F7"
        pal = [
            bg0,
            _ansi(4, 0.72, 0.42),
            _ansi(142, 0.58, 0.36),
            _ansi(36, 0.76, 0.40),
            to_hex(ensure_light_accent(accent_rgb)),
            _ansi(282, 0.58, 0.44),
            _ansi(194, 0.66, 0.38),
            fg7,
            bg8,
            _ansi(4, 0.76, 0.50),
            _ansi(142, 0.64, 0.44),
            _ansi(38, 0.80, 0.48),
            to_hex(clamp_hls_rgb(accent_rgb, 0.38, 0.52, 0.45, 0.85)),
            _ansi(282, 0.64, 0.52),
            _ansi(194, 0.72, 0.46),
            fg15,
        ]

    # Incorporate validated chromatic matugen base16 accent slots if supplied and legible
    if base16_map:
        slot_overrides = {
            4: base16_map.get("base0d"),
            5: base16_map.get("base0e"),
            6: base16_map.get("base0c"),
        }
        ref_bg = (10, 11, 15) if not is_light else (245, 245, 248)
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
    outline_hex: str | None,
    is_light: bool,
    base16_map: dict[str, str] | None = None,
) -> dict[str, Any]:
    p_rgb = parse_hex(primary_hex, "#0A84FF")
    s_rgb = parse_hex(secondary_hex, to_hex(p_rgb)) if secondary_hex else p_rgb
    pc_rgb = parse_hex(primary_container_hex, to_hex(p_rgb)) if primary_container_hex else p_rgb
    surf_rgb = parse_hex(surface_hex, "#F5F5F7" if is_light else "#090A0E") if surface_hex else None
    sc_rgb = parse_hex(surface_container_hex, "#EAEAF0" if is_light else "#12131A") if surface_container_hex else None
    out_rgb = parse_hex(outline_hex, "#8E8E93") if outline_hex else None

    if not is_light:
        accent_rgb = ensure_dark_accent(p_rgb)
        accent_soft_rgb = clamp_hls_rgb(
            mix_rgb((16, 17, 22), pc_rgb, 0.42),
            min_l=0.12,
            max_l=0.24,
            min_s=0.14,
            max_s=0.58,
        )
        # Keep dark OLED surface tint ultra-deep (<= ~0.045 luminance) with whisper hue
        base_dark = mix_rgb((7, 8, 11), surf_rgb if surf_rgb else accent_rgb, 0.22)
        surface_tint_rgb = clamp_hls_rgb(base_dark, min_l=0.03, max_l=0.07, min_s=0.05, max_s=0.30)
        surface_rgb = clamp_hls_rgb(
            mix_rgb((10, 11, 15), surf_rgb if surf_rgb else accent_rgb, 0.28),
            min_l=0.04,
            max_l=0.09,
            min_s=0.04,
            max_s=0.28,
        )
        surface_cont_rgb = clamp_hls_rgb(
            mix_rgb((18, 19, 25), sc_rgb if sc_rgb else accent_rgb, 0.30),
            min_l=0.08,
            max_l=0.14,
            min_s=0.04,
            max_s=0.28,
        )
        border_active_rgb = ensure_dark_accent(mix_rgb(accent_rgb, s_rgb, 0.12))
        border_inactive_rgb = clamp_hls_rgb(
            mix_rgb((52, 55, 66), out_rgb if out_rgb else s_rgb, 0.30),
            min_l=0.20,
            max_l=0.32,
            min_s=0.04,
            max_s=0.24,
        )
        text_hex = "#F5F5F7"
        text_muted_hex = "#9A9CA6"
    else:
        accent_rgb = ensure_light_accent(p_rgb)
        accent_soft_rgb = clamp_hls_rgb(
            mix_rgb((244, 245, 249), pc_rgb, 0.45),
            min_l=0.84,
            max_l=0.93,
            min_s=0.18,
            max_s=0.62,
        )
        surface_tint_rgb = clamp_hls_rgb(
            mix_rgb((246, 247, 250), surf_rgb if surf_rgb else accent_rgb, 0.14),
            min_l=0.94,
            max_l=0.98,
            min_s=0.04,
            max_s=0.22,
        )
        surface_rgb = clamp_hls_rgb(
            mix_rgb((243, 244, 248), surf_rgb if surf_rgb else accent_rgb, 0.16),
            min_l=0.93,
            max_l=0.97,
            min_s=0.03,
            max_s=0.20,
        )
        surface_cont_rgb = clamp_hls_rgb(
            mix_rgb((232, 234, 240), sc_rgb if sc_rgb else accent_rgb, 0.18),
            min_l=0.88,
            max_l=0.93,
            min_s=0.04,
            max_s=0.22,
        )
        border_active_rgb = ensure_light_accent(mix_rgb(accent_rgb, s_rgb, 0.12))
        border_inactive_rgb = clamp_hls_rgb(
            mix_rgb((186, 190, 200), out_rgb if out_rgb else s_rgb, 0.25),
            min_l=0.68,
            max_l=0.78,
            min_s=0.04,
            max_s=0.20,
        )
        text_hex = "#14151A"
        text_muted_hex = "#5A5D68"

    # Prefer matugen on_primary only if it meets WCAG AA >= 4.5:1 against clamped accent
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
        "accent": to_hex(accent_rgb),
        "accentSoft": to_hex(accent_soft_rgb),
        "accentText": accent_text_hex,
        "surfaceTint": to_hex(surface_tint_rgb),
        "borderActive": to_hex(border_active_rgb),
        "borderInactive": to_hex(border_inactive_rgb),
        "surface": to_hex(surface_rgb),
        "surfaceContainer": to_hex(surface_cont_rgb),
        "text": text_hex,
        "textMuted": text_muted_hex,
        "terminalPalette": build_terminal_palette(accent_rgb, s_rgb, is_light, base16_map),
    }


def build_palette_from_single_accent(accent_hex: str, source: str = "manual", wallpaper: str = "") -> dict[str, Any]:
    rgb = parse_hex(accent_hex, "#0A84FF")
    h, l, s = colorsys.rgb_to_hls(*(c / 255.0 for c in rgb))
    sec_rgb = tuple(int(round(c * 255)) for c in colorsys.hls_to_rgb((h + 0.08) % 1.0, l, max(0.18, s * 0.72)))
    sec_hex = to_hex(sec_rgb)
    return {
        "source": source,
        "wallpaper": wallpaper,
        "dark": build_mode_tokens(to_hex(rgb), None, to_hex(rgb), sec_hex, None, None, None, is_light=False),
        "light": build_mode_tokens(to_hex(rgb), None, to_hex(rgb), sec_hex, None, None, None, is_light=True),
    }


# =============================================================================
# GIF FRAME EXTRACTION
# =============================================================================
def resolve_extraction_frame(image_path: Path) -> Path:
    """If wallpaper is a GIF, extract frame [0] to /tmp/reticle-matugen-frame.png."""
    if image_path.suffix.lower() != ".gif":
        return image_path

    magick_bin = shutil.which("magick") or shutil.which("convert")
    if magick_bin:
        rc, _, _ = run_cmd([magick_bin, f"{image_path}[0]", str(TMP_GIF_FRAME)], timeout=10.0)
        if rc == 0 and TMP_GIF_FRAME.is_file() and TMP_GIF_FRAME.stat().st_size > 0:
            return TMP_GIF_FRAME
    return image_path


# =============================================================================
# PRIMARY ENGINE: MATUGEN
# =============================================================================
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


def extract_via_matugen(frame_path: Path, original_path: Path) -> dict[str, Any] | None:
    matugen_bin = shutil.which("matugen")
    if not matugen_bin:
        return None

    attempts = [
        [matugen_bin, "image", str(frame_path), "--source-color-index", "0", "-j", "hex", "--dry-run"],
        [matugen_bin, "image", str(frame_path), "--source-color-index", "0", "--fallback-color", "#0A84FF", "-j", "hex", "--dry-run"],
        [matugen_bin, "image", str(frame_path), "-j", "hex", "--dry-run"],
    ]

    parsed: dict[str, Any] | None = None
    for cmd in attempts:
        rc, stdout, _ = run_cmd(cmd, timeout=15.0)
        if rc != 0 or not stdout:
            continue
        # Guard against any non-JSON log lines preceding the JSON payload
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

    dark_primary = dark_primary or light_primary or "#0A84FF"
    light_primary = light_primary or dark_primary

    dark_tokens = build_mode_tokens(
        primary_hex=dark_primary,
        on_primary_hex=_extract_matugen_token(colors_obj, "on_primary", "dark"),
        primary_container_hex=_extract_matugen_token(colors_obj, "primary_container", "dark"),
        secondary_hex=_extract_matugen_token(colors_obj, "secondary", "dark"),
        surface_hex=_extract_matugen_token(colors_obj, "surface", "dark"),
        surface_container_hex=_extract_matugen_token(colors_obj, "surface_container", "dark"),
        outline_hex=_extract_matugen_token(colors_obj, "outline", "dark"),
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
        outline_hex=_extract_matugen_token(colors_obj, "outline", "light"),
        is_light=True,
        base16_map=_extract_matugen_base16(parsed, "light"),
    )

    return {
        "source": "matugen",
        "wallpaper": str(original_path),
        "dark": dark_tokens,
        "light": light_tokens,
    }


# =============================================================================
# FALLBACK ENGINE: 48x48 PIXEL SAMPLER (MAGICK OR PURE PYTHON PNG)
# =============================================================================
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
    """Zero-dependency pure-Python PNG pixel sampler (subsampled to ~48x48)."""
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

    # Reconstruct scanlines (PNG filters 0..4)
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
    pixels = _sample_pixels_magick(frame_path)
    if not pixels:
        pixels = _sample_pixels_pure_png(frame_path)

    if not pixels:
        return build_palette_from_single_accent("#0A84FF", source="fallback", wallpaper=str(original_path))

    # 24-bucket saturation/value weighted hue scoring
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
        # Find distinct secondary bucket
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
        # Monochrome / ultra-dark fallback
        n = max(1, len(pixels))
        primary_rgb = (int(avg_r / n), int(avg_g / n), int(avg_b / n))
        if max(primary_rgb) - min(primary_rgb) < 8:
            primary_rgb = (10, 132, 255)  # Reticle Apple blue fallback
        secondary_rgb = mix_rgb(primary_rgb, (160, 175, 200), 0.35)

    p_hex = to_hex(primary_rgb)
    s_hex = to_hex(secondary_rgb)
    return {
        "source": "fallback",
        "wallpaper": str(original_path),
        "dark": build_mode_tokens(p_hex, None, p_hex, s_hex, None, None, None, is_light=False),
        "light": build_mode_tokens(p_hex, None, p_hex, s_hex, None, None, None, is_light=True),
    }


# =============================================================================
# SYSTEM PROPAGATION (HYPRLAND, GTK3/4, QT6CT, TERMINAL DROP-IN)
# =============================================================================
def _ensure_line_in_file(path: Path, pattern: str, line_to_append: str, header_comment: str = "") -> None:
    if path.is_file():
        existing = path.read_text(encoding="utf-8", errors="replace")
        if re.search(pattern, existing, flags=re.MULTILINE):
            return
        prefix = "" if (not existing or existing.endswith("\n")) else "\n"
        block = f"{prefix}\n{header_comment}\n{line_to_append}\n" if header_comment else f"{prefix}{line_to_append}\n"
        with path.open("a", encoding="utf-8") as fh:
            fh.write(block)
    else:
        block = f"{header_comment}\n{line_to_append}\n" if header_comment else f"{line_to_append}\n"
        atomic_write_text(path, block)


def _detect_qt_platform_theme() -> str:
    if Path("/usr/lib/qt6/plugins/platformthemes/libKDEPlasmaPlatformTheme6.so").is_file():
        return "kde"
    return "qt6ct"


def _detect_gtk_theme_name(is_light: bool) -> str:
    if is_light:
        if Path("/usr/share/themes/adw-gtk3/index.theme").is_file():
            return "adw-gtk3"
        return "Adwaita"
    if Path("/usr/share/themes/adw-gtk3-dark/index.theme").is_file():
        return "adw-gtk3-dark"
    return "Adwaita:dark"


def _detect_icon_theme_name(is_light: bool) -> str:
    if is_light:
        if Path("/usr/share/icons/breeze/index.theme").is_file():
            return "breeze"
        return "Adwaita"
    if Path("/usr/share/icons/breeze-dark/index.theme").is_file():
        return "breeze-dark"
    return "Adwaita"


def _update_ini_section_keys(path: Path, section: str, updates: dict[str, str]) -> None:
    """Idempotently set key=value pairs inside an INI [section] while preserving all other lines."""
    if path.is_file():
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    else:
        lines = [f"[{section}]"]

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

    atomic_write_text(path, "\n".join(out) + "\n")


def propagate_hyprland(tokens: dict[str, Any], is_light: bool) -> dict[str, Any]:
    cfg_dir = config_base_dir() / "hypr"
    active_hex = hex_strip(tokens["borderActive"])
    accent_hex = hex_strip(tokens["accent"])
    inactive_hex = hex_strip(tokens["borderInactive"])
    inactive_alpha = "66" if not is_light else "88"
    qt_platform_theme = _detect_qt_platform_theme()
    gtk_theme_env = _detect_gtk_theme_name(is_light)

    # Always write Hyprlang drop-in (~/.config/hypr/reticle-theme.conf) including pure #000000 canvas
    conf_path = cfg_dir / "reticle-theme.conf"
    conf_content = (
        "# Managed by Reticle Theme Engine\n"
        "env = XDG_CURRENT_DESKTOP,Hyprland\n"
        "env = XDG_SESSION_TYPE,wayland\n"
        "env = QT_QPA_PLATFORM,wayland;xcb\n"
        f"env = QT_QPA_PLATFORMTHEME,{qt_platform_theme}\n"
        f"env = GTK_THEME,{gtk_theme_env}\n"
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

    is_lua = (cfg_dir / "hyprland.lua").is_file()
    lua_path = cfg_dir / "reticle-theme.lua"
    live_ok = False
    live_detail = ""

    if is_lua:
        lua_content = (
            "-- Managed by Reticle Theme Engine\n"
            "-- Canonical Reticle theme session environment (persists across greetd / non-UWSM logins)\n"
            'hl.env("XDG_CURRENT_DESKTOP", "Hyprland")\n'
            'hl.env("XDG_SESSION_TYPE", "wayland")\n'
            'hl.env("QT_QPA_PLATFORM", "wayland;xcb")\n'
            f'hl.env("QT_QPA_PLATFORMTHEME", "{qt_platform_theme}")\n'
            f'hl.env("GTK_THEME", "{gtk_theme_env}")\n'
            'hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")\n'
            "\n"
            "hl.config({\n"
            "    general = {\n"
            "        resize_on_border = false,\n"
            "        col = {\n"
            "            active_border = {\n"
            f'                colors = {{ "rgba({active_hex}ff)", "rgba({accent_hex}ff)" }},\n'
            "                angle = 45,\n"
            "            },\n"
            f'            inactive_border = "rgba({inactive_hex}{inactive_alpha})",\n'
            "        },\n"
            "    },\n"
            "    decoration = {\n"
            "        blur = {\n"
            "            enabled = true,\n"
            "            size = 5,\n"
            "            passes = 2,\n"
            "            new_optimizations = true,\n"
            "        },\n"
            "    },\n"
            "    misc = {\n"
            "        disable_hyprland_logo = true,\n"
            "        disable_splash_rendering = true,\n"
            "        force_default_wallpaper = 0,\n"
            '        background_color = "rgb(000000)",\n'
            "    },\n"
            "})\n"
            "\n"
            "-- Reticle Shell Quickshell layer rules:\n"
            "-- Disable compositor animations on QML-animated surfaces so Hyprland never fights QML GPU transforms,\n"
            "-- and use Hyprland's hardware compositor blur (2 passes + new_optimizations) for obsidian glass overlays.\n"
            "local reticleGlassLayers = {\n"
            '    { name = "reticle-layer-control-center",     ns = "^reticle-control-center$",     ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-launcher",           ns = "^reticle-launcher$",           ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-wallpaper-carousel", ns = "^reticle-wallpaper-carousel$", ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-clipboard",          ns = "^reticle-clipboard$",          ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-screenshot-hud",     ns = "^reticle-screenshot-hud$",     ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-screenshot-preview", ns = "^reticle-screenshot-preview$", ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-emoji",              ns = "^reticle-emoji$",              ignore_alpha = 0.2 },\n'
            '    { name = "reticle-layer-power-overlay",      ns = "^reticle-power-overlay$",      ignore_alpha = 0.0 },\n'
            '    { name = "reticle-layer-polkit-prompt",      ns = "^reticle-polkit-prompt$",      ignore_alpha = 0.0 },\n'
            "}\n"
            "\n"
            "for _, rule in ipairs(reticleGlassLayers) do\n"
            "    hl.layer_rule({\n"
            "        name = rule.name,\n"
            "        match = { namespace = rule.ns },\n"
            "        blur = true,\n"
            "        ignore_alpha = rule.ignore_alpha,\n"
            "        no_anim = true,\n"
            "    })\n"
            "end\n"
            "\n"
            "local reticleOpaqueLayers = {\n"
            '    { name = "reticle-layer-island",             ns = "^reticle-island$" },\n'
            '    { name = "reticle-layer-brightness-overlay", ns = "^reticle-brightness-overlay$" },\n'
            '    { name = "reticle-layer-screensaver",        ns = "^reticle-screensaver$" },\n'
            '    { name = "reticle-layer-wallpaper",          ns = "^reticle-wallpaper$" },\n'
            "}\n"
            "\n"
            "for _, rule in ipairs(reticleOpaqueLayers) do\n"
            "    hl.layer_rule({\n"
            "        name = rule.name,\n"
            "        match = { namespace = rule.ns },\n"
            "        blur = false,\n"
            "        no_anim = true,\n"
            "    })\n"
            "end\n"
        )
        atomic_write_text(lua_path, lua_content)
        _ensure_line_in_file(
            cfg_dir / "hyprland.lua",
            r"""^\s*require\s*\(\s*['"]reticle-theme['"]\s*\)""",
            'require("reticle-theme")',
            "-- Reticle Theme Engine dynamic borders",
        )
        lua_expr = (
            "hl.config({ general = { resize_on_border = false, col = { "
            f'active_border = {{ colors = {{ "rgba({active_hex}ff)", "rgba({accent_hex}ff)" }}, angle = 45 }}, '
            f'inactive_border = "rgba({inactive_hex}{inactive_alpha})" '
            "} }, decoration = { blur = { enabled = true, size = 5, passes = 2, new_optimizations = true } }, misc = { "
            "disable_hyprland_logo = true, "
            "disable_splash_rendering = true, "
            "force_default_wallpaper = 0, "
            'background_color = "rgb(000000)" '
            "} })"
        )
        rc, out, err = run_cmd(["hyprctl", "--batch", f"eval {lua_expr}"], timeout=3.0)
        low = (out + " " + err).lower()
        if rc == 0 and "error" not in low and "unknown request" not in low:
            live_ok = True
        else:
            rc2, out2, err2 = run_cmd(["hyprctl", "eval", lua_expr], timeout=3.0)
            low2 = (out2 + " " + err2).lower()
            live_ok = rc2 == 0 and "error" not in low2 and "unknown request" not in low2
            live_detail = out2 or err2 or out or err
    else:
        hypr_conf = cfg_dir / "hyprland.conf"
        if hypr_conf.is_file():
            _ensure_line_in_file(
                hypr_conf,
                r"^\s*source\s*=\s*.*reticle-theme\.conf\b",
                "source = ~/.config/hypr/reticle-theme.conf",
                "# Reticle Theme Engine dynamic borders",
            )
        batch = (
            "keyword general:resize_on_border false ; "
            f"keyword general:col.active_border rgb({active_hex}) rgb({accent_hex}) 45deg ; "
            f"keyword general:col.inactive_border rgba({inactive_hex}{inactive_alpha}) ; "
            "keyword misc:disable_hyprland_logo true ; "
            "keyword misc:disable_splash_rendering true ; "
            "keyword misc:force_default_wallpaper 0 ; "
            "keyword misc:background_color rgb(000000)"
        )
        rc, out, err = run_cmd(["hyprctl", "--batch", batch], timeout=3.0)
        low = (out + " " + err).lower()
        live_ok = rc == 0 and "error" not in low and "unknown request" not in low
        live_detail = out or err

    return {
        "mode": "lua" if is_lua else "conf",
        "confPath": str(conf_path),
        "luaPath": str(lua_path) if is_lua else "",
        "liveApplied": live_ok,
        "detail": live_detail,
    }


def propagate_gtk(tokens: dict[str, Any], theme_mode: str) -> dict[str, Any]:
    is_light = theme_mode == "light"
    is_slate = theme_mode == "slate"

    if is_light:
        win_bg = tokens.get("surface", "#F5F5F7")
        view_bg = "#FFFFFF"
        card_bg = tokens.get("surfaceContainer", "#EAEAF0")
        fg = tokens.get("text", "#14151A")
    elif is_slate:
        win_bg = to_hex(mix_rgb((24, 26, 32), parse_hex(tokens["accent"]), 0.08))
        view_bg = to_hex(mix_rgb((20, 22, 28), parse_hex(tokens["accent"]), 0.06))
        card_bg = to_hex(mix_rgb((34, 37, 46), parse_hex(tokens["accent"]), 0.09))
        fg = tokens.get("text", "#F5F5F7")
    else:  # obsidian
        win_bg = tokens.get("surface", "#0B0C10")
        view_bg = tokens.get("surfaceTint", "#07080B")
        card_bg = tokens.get("surfaceContainer", "#14151C")
        fg = tokens.get("text", "#F5F5F7")

    accent = tokens["accent"]
    accent_fg = tokens["accentText"]
    border = tokens["borderInactive"]

    css_content = (
        "/* Managed by Reticle Theme Engine — do not hand-edit */\n"
        f"@define-color accent_color {accent};\n"
        f"@define-color accent_bg_color {accent};\n"
        f"@define-color accent_fg_color {accent_fg};\n"
        f"@define-color window_bg_color {win_bg};\n"
        f"@define-color window_fg_color {fg};\n"
        f"@define-color view_bg_color {view_bg};\n"
        f"@define-color view_fg_color {fg};\n"
        f"@define-color headerbar_bg_color {card_bg};\n"
        f"@define-color headerbar_fg_color {fg};\n"
        "@define-color headerbar_backdrop_color @window_bg_color;\n"
        f"@define-color popover_bg_color {card_bg};\n"
        f"@define-color popover_fg_color {fg};\n"
        f"@define-color card_bg_color {card_bg};\n"
        f"@define-color card_fg_color {fg};\n"
        f"@define-color dialog_bg_color {win_bg};\n"
        f"@define-color dialog_fg_color {fg};\n"
        f"@define-color sidebar_bg_color {card_bg};\n"
        f"@define-color sidebar_fg_color {fg};\n"
        "@define-color sidebar_backdrop_color @window_bg_color;\n"
        f"@define-color sidebar_border_color {border};\n"
    )

    written: list[str] = []
    gtk_theme_setting = "adw-gtk3" if is_light else ("adw-gtk3-dark" if Path("/usr/share/themes/adw-gtk3-dark/index.theme").is_file() else "Adwaita")
    icon_theme = _detect_icon_theme_name(is_light)
    prefer_dark_val = "0" if is_light else "1"

    for ver in ("gtk-3.0", "gtk-4.0"):
        gdir = config_base_dir() / ver
        colors_file = gdir / "reticle-colors.css"
        atomic_write_text(colors_file, css_content)
        _ensure_line_in_file(
            gdir / "gtk.css",
            r"""^\s*@import\s+url\s*\(\s*['"]reticle-colors\.css['"]\s*\)\s*;""",
            '@import url("reticle-colors.css");',
        )
        _update_ini_section_keys(
            gdir / "settings.ini",
            "Settings",
            {
                "gtk-theme-name": gtk_theme_setting,
                "gtk-icon-theme-name": icon_theme,
                "gtk-application-prefer-dark-theme": prefer_dark_val,
            },
        )
        written.append(str(colors_file))

    scheme = "prefer-light" if is_light else "prefer-dark"
    gsettings_ok = False
    if shutil.which("gsettings"):
        rc1, _, _ = run_cmd(
            ["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", scheme],
            timeout=3.0,
        )
        run_cmd(
            ["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme", gtk_theme_setting],
            timeout=3.0,
        )
        run_cmd(
            ["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", icon_theme],
            timeout=3.0,
        )
        gsettings_ok = rc1 == 0

    return {"files": written, "colorScheme": scheme, "gtkTheme": gtk_theme_setting, "gsettingsApplied": gsettings_ok}


def propagate_terminal_and_qt6ct(tokens: dict[str, Any], theme_mode: str) -> dict[str, Any]:
    is_light = theme_mode == "light"
    is_slate = theme_mode == "slate"

    if is_light:
        bg = tokens.get("surface", "#F5F5F7")
        fg = tokens.get("text", "#14151A")
        card = tokens.get("surfaceContainer", "#EAEAF0")
    elif is_slate:
        bg = to_hex(mix_rgb((22, 24, 30), parse_hex(tokens["accent"]), 0.08))
        fg = tokens.get("text", "#F5F5F7")
        card = to_hex(mix_rgb((34, 37, 46), parse_hex(tokens["accent"]), 0.08))
    else:
        bg = tokens.get("surfaceTint", "#07080B")
        fg = tokens.get("text", "#F5F5F7")
        card = tokens.get("surfaceContainer", "#14151C")

    accent = tokens["accent"]
    accent_soft = tokens["accentSoft"]
    accent_text = tokens["accentText"]
    border_active = tokens["borderActive"]
    border_inactive = tokens["borderInactive"]
    pal = tokens.get("terminalPalette") or []
    while len(pal) < 16:
        pal.append(accent)

    # Terminal drop-in (~/.config/reticle/terminal-colors.conf)
    # Kitty/Foot/Alacritty-friendly key-value format
    term_lines = [
        "# Managed by Reticle Theme Engine",
        "# Compatible with Kitty (include ~/.config/reticle/terminal-colors.conf) and parsed by Foot/Alacritty helpers",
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
        term_lines.append(f"color{idx} {pal[idx]}")
    term_lines.append("")

    term_path = reticle_config_dir() / "terminal-colors.conf"
    atomic_write_text(term_path, "\n".join(term_lines))

    # Qt6ct color palette update (create ~/.config/qt6ct cleanly if missing)
    qt6ct_dir = config_base_dir() / "qt6ct"
    qt6ct_updated = False
    qt6ct_scheme_path = qt6ct_dir / "colors" / "reticle.conf"
    icon_theme = _detect_icon_theme_name(is_light)

    fg_rgb = parse_hex(fg)
    bg_rgb = parse_hex(bg)
    card_rgb = parse_hex(card)
    muted_rgb = parse_hex(tokens.get("textMuted", "#8E8E93"))
    accent_rgb = parse_hex(accent)
    accent_soft_rgb = parse_hex(accent_soft)
    light_rgb = mix_rgb(card_rgb, (255, 255, 255), 0.25 if not is_light else 0.65)
    midlight_rgb = mix_rgb(card_rgb, (255, 255, 255), 0.14 if not is_light else 0.40)
    dark_rgb = mix_rgb(bg_rgb, (0, 0, 0), 0.35 if not is_light else 0.14)
    mid_rgb = mix_rgb(bg_rgb, card_rgb, 0.50)

    # 22 Qt6 QPalette roles:
    # windowText, button, light, midlight, dark, mid, text, brightText, buttonText,
    # base, window, shadow, highlight, highlightedText, link, linkVisited,
    # alternateBase, noRole, toolTipBase, toolTipText, placeholderText, accent
    active_22 = [
        fg,
        card,
        to_hex(light_rgb),
        to_hex(midlight_rgb),
        to_hex(dark_rgb),
        to_hex(mid_rgb),
        fg,
        "#FFFFFF" if not is_light else "#000000",
        fg,
        bg,
        card,
        "#000000",
        accent_soft if not is_light else accent,
        fg if not is_light else accent_text,
        accent,
        accent,
        card,
        bg,
        card,
        fg,
        to_hex(muted_rgb),
        accent,
    ]
    disabled_22 = list(active_22)
    disabled_22[0] = to_hex(muted_rgb)
    disabled_22[6] = to_hex(muted_rgb)
    disabled_22[8] = to_hex(muted_rgb)

    qt_conf = (
        "[ColorScheme]\n"
        "# Managed by Reticle Theme Engine\n"
        f"active_colors={', '.join(active_22)}\n"
        f"disabled_colors={', '.join(disabled_22)}\n"
        f"inactive_colors={', '.join(active_22)}\n"
    )
    atomic_write_text(qt6ct_scheme_path, qt_conf)

    qt6ct_ini = qt6ct_dir / "qt6ct.conf"
    if not qt6ct_ini.is_file():
        atomic_write_text(
            qt6ct_ini,
            (
                "[Appearance]\n"
                f"color_scheme_path={qt6ct_scheme_path}\n"
                "custom_palette=true\n"
                f"icon_theme={icon_theme}\n"
                "standard_dialogs=gtk3\n"
                "style=Fusion\n"
                "\n"
                "[Fonts]\n"
            ),
        )
    else:
        _update_ini_section_keys(
            qt6ct_ini,
            "Appearance",
            {
                "color_scheme_path": str(qt6ct_scheme_path),
                "custom_palette": "true",
                "icon_theme": icon_theme,
            },
        )
    qt6ct_updated = True

    # KDE / Dolphin KColorScheme propagation (~/.config/kdeglobals & ~/.local/share/color-schemes/ReticleDark.colors)
    def _rgb_csv(rgb: tuple[int, int, int]) -> str:
        return f"{rgb[0]},{rgb[1]},{rgb[2]}"

    kde_scheme_name = "ReticleLight" if is_light else "ReticleDark"
    win_bg_rgb = parse_hex(tokens.get("surface", "#0B0C10" if not is_light else "#F5F5F7"))
    btn_bg_rgb = mix_rgb(card_rgb, (255, 255, 255) if not is_light else (0, 0, 0), 0.06)
    sel_bg_rgb = accent_soft_rgb if not is_light else accent_rgb
    sel_fg_rgb = fg_rgb if not is_light else parse_hex(accent_text)
    neg_rgb = (255, 69, 58) if not is_light else (215, 0, 21)
    neu_rgb = (255, 159, 10) if not is_light else (180, 96, 0)
    pos_rgb = (48, 209, 88) if not is_light else (36, 138, 61)

    def _kde_color_block(bg_norm: tuple[int, int, int], bg_alt: tuple[int, int, int], fg_norm: tuple[int, int, int] = fg_rgb) -> dict[str, str]:
        return {
            "BackgroundAlternate": _rgb_csv(bg_alt),
            "BackgroundNormal": _rgb_csv(bg_norm),
            "DecorationFocus": _rgb_csv(accent_rgb),
            "DecorationHover": _rgb_csv(accent_rgb),
            "ForegroundActive": _rgb_csv(accent_rgb),
            "ForegroundInactive": _rgb_csv(muted_rgb),
            "ForegroundLink": _rgb_csv(accent_rgb),
            "ForegroundNegative": _rgb_csv(neg_rgb),
            "ForegroundNeutral": _rgb_csv(neu_rgb),
            "ForegroundNormal": _rgb_csv(fg_norm),
            "ForegroundPositive": _rgb_csv(pos_rgb),
            "ForegroundVisited": _rgb_csv(accent_rgb),
        }

    kde_sections: dict[str, dict[str, str]] = {
        "General": {"ColorScheme": kde_scheme_name, "Name": kde_scheme_name},
        "Icons": {"Theme": icon_theme},
        "Colors:Button": _kde_color_block(btn_bg_rgb, card_rgb),
        "Colors:Complementary": _kde_color_block(win_bg_rgb, bg_rgb),
        "Colors:Header": _kde_color_block(card_rgb, win_bg_rgb),
        "Colors:Header][Inactive": _kde_color_block(bg_rgb, win_bg_rgb, mix_rgb(fg_rgb, muted_rgb, 0.35)),
        "Colors:Selection": _kde_color_block(sel_bg_rgb, sel_bg_rgb, sel_fg_rgb),
        "Colors:Tooltip": _kde_color_block(card_rgb, card_rgb),
        "Colors:View": _kde_color_block(bg_rgb, win_bg_rgb),
        "Colors:Window": _kde_color_block(win_bg_rgb, card_rgb),
        "WM": {
            "activeBackground": _rgb_csv(card_rgb),
            "activeBlend": _rgb_csv(fg_rgb),
            "activeForeground": _rgb_csv(fg_rgb),
            "inactiveBackground": _rgb_csv(win_bg_rgb),
            "inactiveBlend": _rgb_csv(muted_rgb),
            "inactiveForeground": _rgb_csv(muted_rgb),
        },
    }

    kdeglobals_path = config_base_dir() / "kdeglobals"
    for sec_name, kv in kde_sections.items():
        _update_ini_section_keys(kdeglobals_path, sec_name, kv)

    scheme_dir = Path.home() / ".local" / "share" / "color-schemes"
    scheme_path = scheme_dir / f"{kde_scheme_name}.colors"
    scheme_lines = [
        "[General]",
        f"ColorScheme={kde_scheme_name}",
        f"Name={kde_scheme_name}",
        "shadeSortColumn=true",
        "",
    ]
    for sec_name, kv in kde_sections.items():
        if sec_name in ("General", "Icons"):
            continue
        scheme_lines.append(f"[{sec_name}]")
        for k, v in kv.items():
            scheme_lines.append(f"{k}={v}")
        scheme_lines.append("")
    atomic_write_text(scheme_path, "\n".join(scheme_lines))

    return {
        "terminalColorsPath": str(term_path),
        "qt6ctUpdated": qt6ct_updated,
        "qt6ctSchemePath": str(qt6ct_scheme_path) if qt6ct_updated else "",
        "kdeGlobalsPath": str(kdeglobals_path),
        "kdeColorScheme": kde_scheme_name,
    }


def propagate_greeter() -> dict[str, Any]:
    """Trigger reticle-greeter-sync so /var/lib/reticle-greeter/theme.json stays in sync."""
    script_dir = Path(__file__).resolve().parent
    candidates = [
        Path.home() / ".local" / "bin" / "reticle-greeter-sync",
        script_dir.parent.parent.parent / "scripts" / "reticle-greeter-sync",
    ]
    for cand in candidates:
        if cand.is_file():
            rc, _, err = run_cmd(["python3", str(cand)], timeout=8.0)
            return {"synced": rc == 0, "script": str(cand), "detail": err}
    return {"synced": False, "script": "", "detail": "reticle-greeter-sync not found"}


def propagate_system(palette: dict[str, Any], theme_mode: str, dynamic_enabled: bool, manual_accent: str) -> dict[str, Any]:
    mode = theme_mode if theme_mode in ("obsidian", "slate", "light") else "obsidian"
    is_light = mode == "light"

    if dynamic_enabled:
        active_tokens = palette.get("light" if is_light else "dark") or palette["dark"]
    else:
        manual_pal = build_palette_from_single_accent(manual_accent or "#0A84FF", source="manual", wallpaper=palette.get("wallpaper", ""))
        active_tokens = manual_pal["light" if is_light else "dark"]

    return {
        "mode": mode,
        "dynamicEnabled": dynamic_enabled,
        "hyprland": propagate_hyprland(active_tokens, is_light),
        "gtk": propagate_gtk(active_tokens, mode),
        "desktop": propagate_terminal_and_qt6ct(active_tokens, mode),
        "greeter": propagate_greeter(),
    }


# =============================================================================
# CLI ENTRYPOINT
# =============================================================================
def parse_bool_flag(raw: str) -> bool:
    return (raw or "").strip().lower() not in ("0", "false", "no", "off")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Extract and apply dynamic Reticle wallpaper palette.")
    parser.add_argument("image_path", nargs="?", default="", help="Path (or file:// URL) to wallpaper image or GIF.")
    parser.add_argument("--apply", action="store_true", help="Propagate extracted palette to Hyprland, GTK, Qt6ct, and terminal.")
    parser.add_argument("--propagate-only", action="store_true", help="Propagate existing palette or manual accent without re-extracting.")
    parser.add_argument("--mode", default="obsidian", choices=["obsidian", "slate", "light"])
    parser.add_argument("--dynamic", default="true", help="true|false: use extracted wallpaper palette or manual accent.")
    parser.add_argument("--manual-accent", default="#0A84FF", help="Fallback manual accent hex.")
    args = parser.parse_args(argv)

    dynamic_enabled = parse_bool_flag(args.dynamic)

    if args.propagate_only:
        pal_path = palette_file_path()
        palette: dict[str, Any]
        if pal_path.is_file():
            try:
                loaded = json.loads(pal_path.read_text(encoding="utf-8"))
                if isinstance(loaded, dict) and isinstance(loaded.get("dark"), dict):
                    palette = loaded
                else:
                    palette = build_palette_from_single_accent(args.manual_accent, source="manual")
            except (OSError, json.JSONDecodeError):
                palette = build_palette_from_single_accent(args.manual_accent, source="manual")
        else:
            palette = build_palette_from_single_accent(args.manual_accent, source="manual")

        prop = propagate_system(palette, args.mode, dynamic_enabled, args.manual_accent)
        output = dict(palette)
        output["propagated"] = prop
        print(json.dumps(output, indent=2))
        return 0

    if not args.image_path:
        print(json.dumps({"error": "Missing image_or_gif_path argument"}))
        return 2

    img_path = normalize_input_path(args.image_path)
    if not img_path.is_file():
        print(json.dumps({"error": f"Wallpaper file not found: {img_path}"}))
        return 1

    frame_path = resolve_extraction_frame(img_path)
    palette = extract_via_matugen(frame_path, img_path)
    if palette is None:
        palette = extract_via_fallback(frame_path, img_path)

    atomic_write_text(palette_file_path(), json.dumps(palette, indent=2) + "\n")

    output = dict(palette)
    if args.apply:
        output["propagated"] = propagate_system(palette, args.mode, dynamic_enabled, args.manual_accent)

    print(json.dumps(output, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
