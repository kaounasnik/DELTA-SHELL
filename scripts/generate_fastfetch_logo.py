#!/usr/bin/env python3
"""Generate a compact 11-line ANSI-colored Fastfetch logo for Reticle Shell.

Renders assets/branding/reticle-mark.png at 9 lines tall (using crisp truecolor
Unicode half-blocks by default, with optional Braille or jp2a modes) centered
above a clean 2-line ultra-bold RETICLE block banner (9 + 2 = 11 lines total,
27 visible columns wide) so it aligns top-to-bottom with the 12-line bordered
Fastfetch system card.

Outputs:
  - <repo>/assets/fastfetch/reticle.txt
  - ~/.config/fastfetch/reticle.txt (symlinked to repo copy by default)
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")

# 27-column, 2-line ultra-bold RETICLE block banner (matches seriffed I & rounded C
# in assets/branding/reticle-wordmark.png; 27 + 3 pad + 37 card = 67 cols < 70).
RETICLE_WORDMARK = [
    "█▀█ █▀▀ ▀█▀ ▀█▀ ▄▀▀ █   █▀▀",
    "█▀▄ ██▄  █  ▄█▄ ▀▄▄ █▄▄ ██▄",
]


def visible_len(text: str) -> int:
    return len(ANSI_RE.sub("", text))


def sample_brand_rgb(png_path: Path) -> tuple[int, int, int]:
    """Sample the dominant opaque RGB color from the brand mark PNG."""
    magick = shutil.which("magick") or shutil.which("convert")
    if not magick:
        return (255, 0, 0)

    cmd = [
        magick,
        str(png_path),
        "-alpha",
        "on",
        "-resize",
        "32x32!",
        "-depth",
        "8",
        "rgba:-",
    ]
    proc = subprocess.run(cmd, capture_output=True, check=True)
    raw = proc.stdout
    r_sum = g_sum = b_sum = count = 0
    for i in range(0, len(raw) - 3, 4):
        r, g, b, a = raw[i], raw[i + 1], raw[i + 2], raw[i + 3]
        if a >= 180:
            r_sum += r
            g_sum += g
            b_sum += b
            count += 1
    if count == 0:
        return (255, 0, 0)
    return (r_sum // count, g_sum // count, b_sum // count)


def sample_alpha_grid(
    png_path: Path,
    canvas_w: int,
    canvas_h: int,
    fit_h: int | None = None,
) -> list[list[int]]:
    """Extract a trimmed, aspect-preserved alpha mask grid (0..255) via ImageMagick."""
    magick = shutil.which("magick") or shutil.which("convert")
    if not magick:
        raise RuntimeError("ImageMagick ('magick' or 'convert') is required to sample PNG pixels")

    resize_h = fit_h if fit_h is not None else canvas_h
    cmd = [
        magick,
        str(png_path),
        "-alpha",
        "extract",
        "-trim",
        "+repage",
        "-filter",
        "Box",
        "-resize",
        f"{canvas_w}x{resize_h}",
        "-background",
        "black",
        "-gravity",
        "north",
        "-extent",
        f"{canvas_w}x{canvas_h}",
        "-depth",
        "8",
        "gray:-",
    ]
    proc = subprocess.run(cmd, capture_output=True, check=True)
    raw = proc.stdout
    expected = canvas_w * canvas_h
    if len(raw) < expected:
        raise RuntimeError(f"Unexpected gray buffer length: {len(raw)} < {expected}")

    return [list(raw[y * canvas_w : (y + 1) * canvas_w]) for y in range(canvas_h)]


def render_halfblock(grid: list[list[int]], threshold: int = 75) -> list[str]:
    """Convert pixel grid into crisp Unicode half-blocks (▀▄█)."""
    h = len(grid)
    w = len(grid[0]) if h else 0
    lines: list[str] = []
    for y in range(0, h, 2):
        top_row = grid[y]
        bot_row = grid[y + 1] if (y + 1) < h else [0] * w
        chars: list[str] = []
        for x in range(w):
            t = top_row[x] >= threshold
            b = bot_row[x] >= threshold
            if t and b:
                chars.append("█")
            elif t:
                chars.append("▀")
            elif b:
                chars.append("▄")
            else:
                chars.append(" ")
        lines.append("".join(chars))
    return lines


def render_braille(grid: list[list[int]], threshold: int = 80) -> list[str]:
    """Convert pixel grid into crisp 2x4 Unicode Braille cells."""
    h = len(grid)
    w = len(grid[0]) if h else 0
    dot_bits = (
        (0, 0, 0x01),
        (0, 1, 0x02),
        (0, 2, 0x04),
        (1, 0, 0x08),
        (1, 1, 0x10),
        (1, 2, 0x20),
        (0, 3, 0x40),
        (1, 3, 0x80),
    )
    lines: list[str] = []
    for y in range(0, h, 4):
        chars: list[str] = []
        for x in range(0, w, 2):
            bits = 0
            for dx, dy, mask in dot_bits:
                py, px = y + dy, x + dx
                if py < h and px < w and grid[py][px] >= threshold:
                    bits |= mask
            chars.append(" " if bits == 0 else chr(0x2800 + bits))
        lines.append("".join(chars))
    return lines


def render_jp2a(png_path: Path, height: int = 9) -> list[str]:
    """Render colored ASCII art via jp2a at the exact target line height."""
    jp2a = shutil.which("jp2a")
    if not jp2a:
        raise RuntimeError("jp2a is not installed")
    cmd = [
        jp2a,
        "--colors",
        "--color-depth=24",
        "--background=dark",
        f"--height={height}",
        str(png_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=True)
    lines = proc.stdout.splitlines()
    return lines[:height]


def colorize_line(line: str, ansi_fg: str) -> str:
    """Wrap a fixed-width line with ANSI foreground color and clean reset."""
    return f"{ansi_fg}{line}\x1b[0m"


def build_logo(png_path: Path, mode: str = "halfblock", mark_height: int = 9) -> str:
    r, g, b = sample_brand_rgb(png_path)
    mark_fg = f"\x1b[38;2;{r};{g};{b}m"
    word_fg = f"\x1b[1;38;2;{r};{g};{b}m"
    canvas_w = max(len(line) for line in RETICLE_WORDMARK)

    if mode == "jp2a":
        raw_mark = render_jp2a(png_path, height=mark_height)
        mark_width = max((visible_len(line) for line in raw_mark), default=0)
        total_w = max(canvas_w, mark_width)
        out_lines: list[str] = []
        for line in raw_mark:
            vlen = visible_len(line)
            pad_left = max(0, (total_w - vlen) // 2)
            pad_right = max(0, total_w - vlen - pad_left)
            out_lines.append((" " * pad_left) + line + "\x1b[0m" + (" " * pad_right))
        for line in RETICLE_WORDMARK:
            pad_left = max(0, (total_w - len(line)) // 2)
            pad_right = max(0, total_w - len(line) - pad_left)
            out_lines.append(colorize_line((" " * pad_left) + line + (" " * pad_right), word_fg))
        return "\n".join(out_lines) + "\n"

    if mode == "braille":
        # 2x4 subpixels per char cell; leave bottom 2 subpixel rows empty on final line
        # so the mark has subtle vertical breathing room above RETICLE.
        grid = sample_alpha_grid(
            png_path,
            canvas_w=canvas_w * 2,
            canvas_h=mark_height * 4,
            fit_h=mark_height * 4 - 2,
        )
        mark_lines = render_braille(grid, threshold=80)
    else:
        # Half-block mode: 1x2 subpixels per char cell.
        # Fit the mark into (mark_height * 2 - 1) subpixels north-aligned inside
        # (mark_height * 2) rows so row 9 terminates cleanly on a top half-block `▀`,
        # giving a crisp half-cell gap before the 2-line RETICLE banner (9 + 2 = 11 lines).
        grid = sample_alpha_grid(
            png_path,
            canvas_w=canvas_w,
            canvas_h=mark_height * 2,
            fit_h=mark_height * 2 - 1,
        )
        mark_lines = render_halfblock(grid, threshold=75)

    out_lines = [colorize_line(line.ljust(canvas_w)[:canvas_w], mark_fg) for line in mark_lines[:mark_height]]
    for line in RETICLE_WORDMARK:
        out_lines.append(colorize_line(line.center(canvas_w), word_fg))

    return "\n".join(out_lines) + "\n"


def main(argv: list[str]) -> int:
    repo_root = Path(__file__).resolve().parent.parent
    default_png = repo_root / "assets" / "branding" / "reticle-mark.png"
    default_repo_out = repo_root / "assets" / "fastfetch" / "reticle.txt"
    default_user_out = Path.home() / ".config" / "fastfetch" / "reticle.txt"

    parser = argparse.ArgumentParser(description="Generate compact 11-line Reticle Fastfetch logo")
    parser.add_argument("--input", type=Path, default=default_png)
    parser.add_argument("--mode", choices=("halfblock", "braille", "jp2a"), default="halfblock")
    parser.add_argument("--mark-height", type=int, default=9)
    parser.add_argument("--repo-out", type=Path, default=default_repo_out)
    parser.add_argument("--user-out", type=Path, default=default_user_out)
    parser.add_argument("--no-install", action="store_true")
    args = parser.parse_args(argv[1:])

    if not args.input.is_file():
        sys.stderr.write(f"[generate_fastfetch_logo] Input PNG not found: {args.input}\n")
        return 1

    logo_text = build_logo(args.input, mode=args.mode, mark_height=args.mark_height)

    args.repo_out.parent.mkdir(parents=True, exist_ok=True)
    args.repo_out.write_text(logo_text, encoding="utf-8")

    if not args.no_install:
        args.user_out.parent.mkdir(parents=True, exist_ok=True)
        if not (args.user_out.exists() and args.user_out.resolve() == args.repo_out.resolve()):
            args.user_out.write_text(logo_text, encoding="utf-8")

    sys.stdout.write(logo_text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
