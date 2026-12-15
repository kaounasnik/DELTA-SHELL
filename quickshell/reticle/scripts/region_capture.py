#!/usr/bin/env python3
"""Reticle Shell region capture helper for QR decoding and Tesseract OCR.

Usage:
    python3 region_capture.py <qr|ocr> [--no-delay]

Outputs a single JSON object on stdout describing the outcome and copies
decoded/extracted text to the Wayland clipboard via wl-copy.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time


SLURP_CMD = ["slurp", "-b", "00000088", "-c", "FFFFFFCC", "-w", "2"]
DISMISS_DELAY_SEC = 0.16


def emit(payload: dict) -> int:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()
    return 0


def make_preview(text: str, limit: int = 60) -> str:
    single = re.sub(r"\s+", " ", text).strip()
    return single[:limit]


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


def select_region() -> str | None:
    # CRITICAL: Redirect stdin to DEVNULL. When spawned from Quickshell Process,
    # stdin is an open non-TTY pipe; without DEVNULL, slurp blocks forever in
    # read(0) waiting for predefined boxes on stdin and never opens the overlay.
    proc = subprocess.run(
        SLURP_CMD,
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


def capture_png_bytes(geometry: str) -> bytes | None:
    proc = subprocess.run(
        ["grim", "-g", geometry, "-"],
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


def main(argv: list[str]) -> int:
    args = [a for a in argv[1:] if a != "--no-delay"]
    no_delay = "--no-delay" in argv[1:]

    if len(args) != 1 or args[0] not in ("qr", "ocr"):
        emit({"status": "error", "mode": args[0] if args else "", "error": "invalid_mode"})
        return 2

    mode = args[0]

    required = ["slurp", "grim", "wl-copy", "zbarimg" if mode == "qr" else "tesseract"]
    missing = [dep for dep in required if shutil.which(dep) is None]
    if missing:
        return emit({"status": "missing_dep", "mode": mode, "missing": missing})

    if not no_delay:
        time.sleep(DISMISS_DELAY_SEC)

    geometry = select_region()
    if not geometry:
        return emit({"status": "cancelled", "mode": mode})

    png_bytes = capture_png_bytes(geometry)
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
