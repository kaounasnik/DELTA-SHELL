#!/usr/bin/env python3
"""Lightweight cached static thumbnail, opaque render cache & GIF frame-[0] generator for Reticle Shell.

Generates:
  1. 320x180 opaque #000000 PNG thumbnails in ~/.cache/reticle/wallpaper-thumbs/
     using ImageMagick with alpha flattened onto pure #000000 and Lanczos filtering,
     ensuring QML NEVER decodes animated GIFs or raw multi-megabyte wallpapers in
     texture memory and PNG cutouts never show dark/white fringe halos.
  2. Full-resolution opaque #000000 PNG24 pre-composited static wallpapers in
     ~/.cache/reticle/wallpaper-rendered/<sha256_of_path_and_mtime>.png so swww/awww
     renders transparent/cutout PNG edges with clean anti-aliasing instead of jagged
     alpha stair-stepping.

Usage:
    wallpaper_thumbs.py --stdin                 # Read newline-delimited paths, print THUMB|<src>|<thumb>
    wallpaper_thumbs.py <path1> [path2 ...]     # Generate thumbnails for given paths
    wallpaper_thumbs.py --warm-rendered <...>   # Warm opaque #000000 render cache, print RENDERED|<src>|<cached>
    wallpaper_thumbs.py --render <path>         # Ensure single opaque #000000 render cache PNG, print path
    wallpaper_thumbs.py --frame0 <gif_path>     # Extract static frame [0] PNG fallback, print path
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import threading
import urllib.parse

STATIC_IMAGE_EXTS = {".png", ".webp", ".jpg", ".jpeg"}


def _cache_root() -> Path:
    xdg = os.environ.get("XDG_CACHE_HOME", "").strip()
    return Path(xdg) if xdg else (Path.home() / ".cache")


def cache_dir() -> Path:
    d = _cache_root() / "reticle" / "wallpaper-thumbs"
    d.mkdir(parents=True, exist_ok=True)
    return d


def rendered_cache_dir() -> Path:
    d = _cache_root() / "reticle" / "wallpaper-rendered"
    d.mkdir(parents=True, exist_ok=True)
    return d


def normalize_path(raw: str) -> Path | None:
    text = (raw or "").strip()
    if not text:
        return None
    if text.startswith("file://"):
        text = urllib.parse.unquote(text[7:])
    text = os.path.expanduser(text)
    p = Path(text)
    if not p.is_file():
        return None
    return p


def thumb_key(path: Path, prefix: str = "thumb") -> str:
    st = path.stat()
    resolved = str(path.resolve())
    # v2-black: flattened onto #000000 with Lanczos filtering (invalidates legacy alpha thumbs)
    payload = f"v2-black|{resolved}|{st.st_mtime_ns}|{st.st_size}".encode("utf-8", errors="surrogateescape")
    digest = hashlib.sha256(payload).hexdigest()[:24]
    return f"{prefix}-{digest}.png"


def rendered_key(path: Path) -> str:
    st = path.stat()
    resolved = str(path.resolve())
    # Matches shell: printf '%s|%s' "$(readlink -f "$src")" "$(stat -Lc '%Y' "$src")" | sha256sum
    mtime_sec = st.st_mtime_ns // 1_000_000_000
    payload = f"{resolved}|{mtime_sec}".encode("utf-8", errors="surrogateescape")
    digest = hashlib.sha256(payload).hexdigest()
    return f"{digest}.png"


def find_magick() -> str | None:
    return shutil.which("magick") or shutil.which("convert")


def run_magick(cmd: list[str], timeout: float = 20.0) -> bool:
    try:
        proc = subprocess.run(
            cmd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=timeout,
            check=False,
        )
        return proc.returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def _tmp_path(out_dir: Path, target_name: str) -> Path:
    return out_dir / f".{target_name}.tmp.{os.getpid()}.{threading.get_ident()}.png"


def ensure_thumbnail(raw_path: str, out_dir: Path, magick_bin: str | None) -> tuple[str, str]:
    src = normalize_path(raw_path)
    if src is None:
        return raw_path, ""

    target = out_dir / thumb_key(src, "thumb")
    if target.is_file() and target.stat().st_size > 0:
        return raw_path, str(target)

    tmp = _tmp_path(out_dir, target.name)

    ok = False
    if magick_bin:
        cmd = [
            magick_bin,
            f"{src}[0]",
            "-auto-orient",
            "-background",
            "#000000",
            "-alpha",
            "remove",
            "-alpha",
            "off",
            "-filter",
            "Lanczos",
            "-thumbnail",
            "320x180^",
            "-gravity",
            "center",
            "-extent",
            "320x180",
            "-colorspace",
            "sRGB",
            f"PNG24:{tmp}",
        ]
        ok = run_magick(cmd, timeout=20.0)

    if not ok:
        ffmpeg_bin = shutil.which("ffmpeg")
        if ffmpeg_bin:
            cmd = [
                ffmpeg_bin,
                "-y",
                "-v",
                "error",
                "-i",
                str(src),
                "-frames:v",
                "1",
                "-vf",
                "split[a][b];[a]drawbox=c=black:t=fill[bg];[bg][b]overlay=shortest=1,scale=320:180:force_original_aspect_ratio=increase:flags=lanczos,crop=320:180,format=rgb24",
                str(tmp),
            ]
            ok = run_magick(cmd, timeout=20.0)

    if ok and tmp.is_file() and tmp.stat().st_size > 0:
        try:
            os.replace(tmp, target)
            return raw_path, str(target)
        except OSError:
            pass

    try:
        if tmp.exists():
            tmp.unlink()
    except OSError:
        pass

    return raw_path, ""


def ensure_rendered(raw_path: str, out_dir: Path, magick_bin: str | None) -> tuple[str, str]:
    src = normalize_path(raw_path)
    if src is None:
        return raw_path, ""

    if src.suffix.lower() not in STATIC_IMAGE_EXTS:
        return raw_path, ""

    target = out_dir / rendered_key(src)
    if target.is_file() and target.stat().st_size > 0:
        return raw_path, str(target)

    if not magick_bin:
        return raw_path, ""

    tmp = _tmp_path(out_dir, target.name)
    cmd = [
        magick_bin,
        f"{src}[0]",
        "-auto-orient",
        "-background",
        "#000000",
        "-alpha",
        "remove",
        "-alpha",
        "off",
        "-colorspace",
        "sRGB",
        f"PNG24:{tmp}",
    ]
    ok = run_magick(cmd, timeout=30.0)

    if ok and tmp.is_file() and tmp.stat().st_size > 0:
        try:
            os.replace(tmp, target)
            return raw_path, str(target)
        except OSError:
            pass

    try:
        if tmp.exists():
            tmp.unlink()
    except OSError:
        pass

    return raw_path, ""


def ensure_frame0(raw_path: str, out_dir: Path, magick_bin: str | None) -> str:
    src = normalize_path(raw_path)
    if src is None:
        return ""

    if src.suffix.lower() != ".gif":
        return str(src)

    target = out_dir / thumb_key(src, "frame0")
    if target.is_file() and target.stat().st_size > 0:
        return str(target)

    tmp = _tmp_path(out_dir, target.name)
    ok = False
    if magick_bin:
        ok = run_magick(
            [
                magick_bin,
                f"{src}[0]",
                "-auto-orient",
                "-background",
                "#000000",
                "-alpha",
                "remove",
                "-alpha",
                "off",
                "-colorspace",
                "sRGB",
                f"PNG24:{tmp}",
            ],
            timeout=20.0,
        )

    if not ok:
        ffmpeg_bin = shutil.which("ffmpeg")
        if ffmpeg_bin:
            ok = run_magick(
                [
                    ffmpeg_bin,
                    "-y",
                    "-v",
                    "error",
                    "-i",
                    str(src),
                    "-frames:v",
                    "1",
                    "-vf",
                    "split[a][b];[a]drawbox=c=black:t=fill[bg];[bg][b]overlay=shortest=1,format=rgb24",
                    str(tmp),
                ],
                timeout=20.0,
            )

    if ok and tmp.is_file() and tmp.stat().st_size > 0:
        try:
            os.replace(tmp, target)
            return str(target)
        except OSError:
            pass

    try:
        if tmp.exists():
            tmp.unlink()
    except OSError:
        pass

    return ""


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description="Generate cached 320x180 static PNG wallpaper thumbnails and opaque #000000 rendered cache."
    )
    parser.add_argument("paths", nargs="*", help="Wallpaper file paths.")
    parser.add_argument("--stdin", action="store_true", help="Read newline-delimited wallpaper paths from stdin.")
    parser.add_argument("--frame0", default="", help="Extract static frame [0] PNG for a single GIF wallpaper.")
    parser.add_argument("--render", default="", help="Pre-composite a single static wallpaper onto #000000.")
    parser.add_argument(
        "--warm-rendered",
        action="store_true",
        help="Warm ~/.cache/reticle/wallpaper-rendered/ for static wallpapers in background.",
    )
    args = parser.parse_args(argv)

    magick_bin = find_magick()

    if args.frame0:
        out_path = ensure_frame0(args.frame0, cache_dir(), magick_bin)
        if out_path:
            print(out_path, flush=True)
            return 0
        return 1

    if args.render:
        _, out_path = ensure_rendered(args.render, rendered_cache_dir(), magick_bin)
        if out_path:
            print(out_path, flush=True)
            return 0
        return 1

    inputs: list[str] = list(args.paths)
    if args.stdin:
        for line in sys.stdin:
            item = line.strip()
            if item:
                inputs.append(item)

    # Deduplicate preserving order
    unique_inputs = list(dict.fromkeys(inputs))
    if not unique_inputs:
        return 0

    if args.warm_rendered:
        try:
            os.nice(10)
        except OSError:
            pass
        render_dir = rendered_cache_dir()
        max_workers = min(2, max(1, os.cpu_count() or 2))
        with ThreadPoolExecutor(max_workers=max_workers) as pool:
            futures = [pool.submit(ensure_rendered, p, render_dir, magick_bin) for p in unique_inputs]
            for fut in as_completed(futures):
                orig, rendered = fut.result()
                if rendered:
                    print(f"RENDERED|{orig}|{rendered}", flush=True)
        return 0

    out_dir = cache_dir()
    max_workers = min(4, max(1, os.cpu_count() or 2))
    with ThreadPoolExecutor(max_workers=max_workers) as pool:
        futures = [pool.submit(ensure_thumbnail, p, out_dir, magick_bin) for p in unique_inputs]
        for fut in as_completed(futures):
            orig, thumb = fut.result()
            if thumb:
                print(f"THUMB|{orig}|{thumb}", flush=True)

    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
