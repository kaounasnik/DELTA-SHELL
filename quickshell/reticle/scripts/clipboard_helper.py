#!/usr/bin/env python3
"""Reticle Shell clipboard history & pinned clips helper.

Commands:
    list                    Return JSON of pinned + cliphist entries (with lazy image thumbs)
    copy-history <id>       Decode cliphist entry <id> into wl-copy cleanly
    copy-pin <pinId>        Copy persisted pinned entry into wl-copy cleanly
    pin-history <id>        Pin (or toggle unpin if already pinned) a cliphist entry
    unpin <pinId>           Remove a pinned clip
    delete-history <id>     Delete a single cliphist entry
    clear                   Wipe cliphist history while preserving pinned clips
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time


CONFIG_BASE = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
CACHE_BASE = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
RETICLE_CONFIG_DIR = os.path.join(CONFIG_BASE, "reticle")
PINNED_JSON_PATH = os.path.join(RETICLE_CONFIG_DIR, "pinned_clips.json")
PINNED_IMG_DIR = os.path.join(RETICLE_CONFIG_DIR, "pinned_images")
THUMB_CACHE_DIR = os.path.join(CACHE_BASE, "reticle", "cliphist-thumbs")

MAX_HISTORY_ITEMS = 120
MAX_LAZY_THUMBS = 36

BINARY_RE = re.compile(
    r"^\[\[\s*binary data\s+(.+?)\s+(png|jpe?g|webp|gif|bmp|tiff?)(?:\s+(\d+)x(\d+))?\s*\]\]$",
    re.IGNORECASE,
)
GENERIC_BINARY_RE = re.compile(r"^\[\[\s*binary data\b.*\]\]$", re.IGNORECASE)
URL_RE = re.compile(r"^(https?://|ftp://|file://|www\.)\S+$", re.IGNORECASE)
CODE_PATTERNS = (
    re.compile(r"^\s*#!"),
    re.compile(r"\b(import|export|function|const|let|var|def|class|return|async|await|struct|enum|pragma|readonly|property)\b"),
    re.compile(r"(=>|::|&&|\|\||!=|===|!==|\$\{|\$\()"),
    re.compile(r"^\s*(sudo|git|pacman|yay|paru|qs|hyprctl|systemctl|docker|cargo|npm|python3?|bash)\s+"),
    re.compile(r"^\s*[\{\[\<].*[\}\]\>]\s*$"),
)


def emit(payload: dict) -> int:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()
    return 0


def detect_image_meta(data: bytes) -> tuple[str | None, int, int]:
    """Inspect magic bytes for MIME type and pixel dimensions without external deps."""
    if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
        return "image/png", int(w), int(h)
    if len(data) >= 10 and data[:6] in (b"GIF87a", b"GIF89a"):
        w, h = struct.unpack("<HH", data[6:10])
        return "image/gif", int(w), int(h)
    if len(data) >= 30 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        chunk = data[12:16]
        if chunk == b"VP8X" and len(data) >= 30:
            w = 1 + int.from_bytes(data[24:27], "little")
            h = 1 + int.from_bytes(data[27:30], "little")
            return "image/webp", w, h
        if chunk == b"VP8L" and len(data) >= 25:
            bits = int.from_bytes(data[21:25], "little")
            w = (bits & 0x3FFF) + 1
            h = ((bits >> 14) & 0x3FFF) + 1
            return "image/webp", w, h
        if chunk == b"VP8 " and len(data) >= 30:
            w = struct.unpack("<H", data[26:28])[0] & 0x3FFF
            h = struct.unpack("<H", data[28:30])[0] & 0x3FFF
            return "image/webp", int(w), int(h)
        return "image/webp", 0, 0
    if len(data) >= 4 and data[:2] == b"\xff\xd8":
        i = 2
        n = len(data)
        while i + 9 < n:
            if data[i] != 0xFF:
                i += 1
                continue
            while i < n and data[i] == 0xFF:
                i += 1
            if i >= n:
                break
            marker = data[i]
            i += 1
            if marker in (0xD8, 0xD9, 0x01) or (0xD0 <= marker <= 0xD7):
                continue
            if i + 2 > n:
                break
            seg_len = struct.unpack(">H", data[i : i + 2])[0]
            if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                if i + 7 <= n:
                    h, w = struct.unpack(">HH", data[i + 3 : i + 7])
                    return "image/jpeg", int(w), int(h)
                break
            if seg_len < 2:
                break
            i += seg_len
        return "image/jpeg", 0, 0
    if len(data) >= 26 and data[:2] == b"BM":
        w, h = struct.unpack("<ii", data[18:26])
        return "image/bmp", abs(int(w)), abs(int(h))
    return None, 0, 0


def format_size(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.0f} KiB"
    return f"{num_bytes / (1024 * 1024):.1f} MiB"


def classify_text(text: str) -> str:
    stripped = text.strip()
    if not stripped:
        return "Text"
    if "\n" not in stripped and URL_RE.match(stripped):
        return "URL"
    for pat in CODE_PATTERNS:
        if pat.search(stripped):
            return "Code"
    if ("\n" in stripped) and any(sym in stripped for sym in ("{", "}", ";", "()", "[]")):
        return "Code"
    return "Text"


def clean_preview(text: str, limit: int = 220) -> str:
    lines = [line.strip() for line in text.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
    non_empty = [ln for ln in lines if ln]
    joined = "\n".join(non_empty[:3]) if non_empty else text.strip()
    if len(joined) > limit:
        return joined[: limit - 1] + "…"
    return joined


def load_pinned() -> list[dict]:
    if not os.path.isfile(PINNED_JSON_PATH):
        return []
    try:
        with open(PINNED_JSON_PATH, "r", encoding="utf-8") as fh:
            raw = json.load(fh)
        if isinstance(raw, list):
            return [x for x in raw if isinstance(x, dict) and x.get("pinId")]
    except Exception:
        pass
    return []


def save_pinned(items: list[dict]) -> None:
    os.makedirs(RETICLE_CONFIG_DIR, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(prefix="pinned_clips.", suffix=".tmp", dir=RETICLE_CONFIG_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(items, fh, ensure_ascii=False, indent=2)
            fh.write("\n")
        os.replace(tmp_path, PINNED_JSON_PATH)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def run_cliphist_list() -> list[tuple[str, str, str]]:
    if shutil.which("cliphist") is None:
        return []
    proc = subprocess.run(
        ["cliphist", "list"],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        return []
    raw = (proc.stdout or b"").decode("utf-8", errors="replace")
    rows: list[tuple[str, str, str]] = []
    for line in raw.splitlines():
        if "\t" not in line:
            continue
        clip_id, preview = line.split("\t", 1)
        clip_id = clip_id.strip()
        if not clip_id:
            continue
        rows.append((clip_id, preview, line))
        if len(rows) >= MAX_HISTORY_ITEMS:
            break
    return rows


def decode_cliphist_id(clip_id: str) -> bytes | None:
    proc = subprocess.run(
        ["cliphist", "decode", str(clip_id)],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout


def ensure_thumb(clip_id: str) -> tuple[str, int, int, int]:
    os.makedirs(THUMB_CACHE_DIR, exist_ok=True)
    thumb_path = os.path.join(THUMB_CACHE_DIR, f"{clip_id}.png")
    if os.path.isfile(thumb_path) and os.path.getsize(thumb_path) > 0:
        try:
            with open(thumb_path, "rb") as fh:
                head = fh.read(65536)
            _, w, h = detect_image_meta(head)
            return thumb_path, w, h, os.path.getsize(thumb_path)
        except OSError:
            pass

    data = decode_cliphist_id(clip_id)
    if not data:
        return "", 0, 0, 0

    _, w, h = detect_image_meta(data)
    fd, tmp_path = tempfile.mkstemp(prefix=f"{clip_id}.", suffix=".tmp", dir=THUMB_CACHE_DIR)
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
        os.replace(tmp_path, thumb_path)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        return "", w, h, len(data)
    return thumb_path, w, h, len(data)


def copy_bytes_to_wayland(data: bytes, mime: str | None = None) -> bool:
    cmd = ["wl-copy"]
    if mime:
        cmd.extend(["--type", mime])
    # Detach stdout/stderr to DEVNULL so wl-copy's forked clipboard server
    # never inherits open pipes and blocks completion.
    proc = subprocess.run(
        cmd,
        input=data,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    return proc.returncode == 0


def build_list_payload() -> dict:
    pinned_raw = load_pinned()
    history_rows = run_cliphist_list()

    pinned_source_ids = {str(p.get("sourceId", "")) for p in pinned_raw if p.get("sourceId")}
    pinned_previews = {
        str(p.get("preview", "")).strip()
        for p in pinned_raw
        if p.get("kind") == "text" and p.get("preview")
    }

    entries: list[dict] = []
    pinned_count = 0

    for idx, p in enumerate(pinned_raw):
        kind = str(p.get("kind", "text"))
        thumb_path = str(p.get("thumbPath", "")) if kind == "image" else ""
        if kind == "image" and thumb_path and not os.path.isfile(thumb_path):
            thumb_path = ""
        entries.append(
            {
                "key": f"pin:{p.get('pinId')}",
                "pinId": str(p.get("pinId", "")),
                "historyId": str(p.get("sourceId", "")),
                "pinned": True,
                "kind": kind,
                "badge": str(p.get("contentType", "Image" if kind == "image" else "Text")),
                "preview": str(p.get("preview", "")),
                "searchText": str(p.get("searchText") or p.get("preview") or ""),
                "thumbPath": thumb_path,
                "width": int(p.get("width", 0) or 0),
                "height": int(p.get("height", 0) or 0),
                "sizeLabel": str(p.get("sizeLabel", "")),
                "orderIndex": idx + 1,
            }
        )
        pinned_count += 1

    active_image_ids: set[str] = set()
    decoded_thumbs = 0
    history_count = 0

    for idx, (clip_id, raw_preview, _raw_line) in enumerate(history_rows):
        m_img = BINARY_RE.match(raw_preview.strip())
        is_generic_bin = GENERIC_BINARY_RE.match(raw_preview.strip()) is not None

        if m_img:
            active_image_ids.add(clip_id)
            if clip_id in pinned_source_ids:
                continue
            size_label = m_img.group(1).strip()
            fmt = m_img.group(2).upper()
            width = int(m_img.group(3)) if m_img.group(3) else 0
            height = int(m_img.group(4)) if m_img.group(4) else 0
            thumb_path = ""
            if decoded_thumbs < MAX_LAZY_THUMBS:
                thumb_path, tw, th, byte_len = ensure_thumb(clip_id)
                decoded_thumbs += 1
                if width == 0 and tw > 0:
                    width = tw
                if height == 0 and th > 0:
                    height = th
                if not size_label and byte_len > 0:
                    size_label = format_size(byte_len)
            res_text = f"{width}×{height}" if (width > 0 and height > 0) else fmt
            history_count += 1
            entries.append(
                {
                    "key": f"hist:{clip_id}",
                    "pinId": "",
                    "historyId": clip_id,
                    "pinned": False,
                    "kind": "image",
                    "badge": fmt,
                    "preview": f"Image · {res_text}",
                    "searchText": f"image screenshot {fmt} {width}x{height} {size_label}",
                    "thumbPath": thumb_path,
                    "width": width,
                    "height": height,
                    "sizeLabel": size_label,
                    "orderIndex": idx + 1,
                }
            )
            continue

        if is_generic_bin:
            # Skip non-image binary blobs (e.g. arbitrary binary clipboard types)
            continue

        # Text entry
        if clip_id in pinned_source_ids:
            continue
        preview = clean_preview(raw_preview)
        if not preview:
            continue
        if preview in pinned_previews:
            # Keep history entry searchable unless exact sourceId is pinned; avoid visual dup
            continue

        content_type = classify_text(raw_preview)
        history_count += 1
        entries.append(
            {
                "key": f"hist:{clip_id}",
                "pinId": "",
                "historyId": clip_id,
                "pinned": False,
                "kind": "text",
                "badge": content_type,
                "preview": preview,
                "searchText": raw_preview,
                "thumbPath": "",
                "width": 0,
                "height": 0,
                "sizeLabel": "",
                "orderIndex": idx + 1,
            }
        )

    # Prune stale thumbnails from cache directory
    if os.path.isdir(THUMB_CACHE_DIR):
        try:
            for fname in os.listdir(THUMB_CACHE_DIR):
                if not fname.endswith(".png"):
                    continue
                stem = fname[:-4]
                if stem not in active_image_ids:
                    try:
                        os.unlink(os.path.join(THUMB_CACHE_DIR, fname))
                    except OSError:
                        pass
        except OSError:
            pass

    return {
        "ok": True,
        "entries": entries,
        "pinnedCount": pinned_count,
        "historyCount": history_count,
        "totalCount": len(entries),
    }


def cmd_copy_history(clip_id: str) -> dict:
    data = decode_cliphist_id(clip_id)
    if data is None:
        return {"ok": False, "error": "decode_failed"}
    mime, w, h = detect_image_meta(data)
    if mime:
        ok = copy_bytes_to_wayland(data, mime=mime)
        preview = f"Image ({w}×{h})" if (w > 0 and h > 0) else "Image"
        return {"ok": ok, "kind": "image", "preview": preview}
    ok = copy_bytes_to_wayland(data, mime=None)
    text = data.decode("utf-8", errors="replace")
    return {"ok": ok, "kind": "text", "preview": clean_preview(text, limit=72)}


def cmd_copy_pin(pin_id: str) -> dict:
    pinned = load_pinned()
    target = next((p for p in pinned if str(p.get("pinId")) == pin_id), None)
    if target is None:
        return {"ok": False, "error": "pin_not_found"}

    if target.get("kind") == "image":
        thumb_path = str(target.get("thumbPath", ""))
        if not thumb_path or not os.path.isfile(thumb_path):
            return {"ok": False, "error": "pin_image_missing"}
        with open(thumb_path, "rb") as fh:
            data = fh.read()
        mime, w, h = detect_image_meta(data)
        ok = copy_bytes_to_wayland(data, mime=mime or "image/png")
        preview = f"Image ({w}×{h})" if (w > 0 and h > 0) else "Pinned Image"
        return {"ok": ok, "kind": "image", "preview": preview}

    full_text = str(target.get("fullText", ""))
    ok = copy_bytes_to_wayland(full_text.encode("utf-8"), mime=None)
    return {"ok": ok, "kind": "text", "preview": clean_preview(full_text, limit=72)}


def cmd_pin_history(clip_id: str) -> dict:
    pinned = load_pinned()
    existing = next((p for p in pinned if str(p.get("sourceId", "")) == clip_id), None)
    if existing is not None:
        return cmd_unpin(str(existing.get("pinId", "")))

    data = decode_cliphist_id(clip_id)
    if data is None:
        payload = build_list_payload()
        payload["ok"] = False
        payload["error"] = "decode_failed"
        return payload

    digest = hashlib.sha256(data).hexdigest()[:16]
    dup = next((p for p in pinned if str(p.get("hash", "")) == digest), None)
    if dup is not None:
        return cmd_unpin(str(dup.get("pinId", "")))

    mime, w, h = detect_image_meta(data)
    pin_id = f"{int(time.time() * 1000)}-{digest[:8]}"

    if mime:
        os.makedirs(PINNED_IMG_DIR, exist_ok=True)
        img_path = os.path.join(PINNED_IMG_DIR, f"{pin_id}.png")
        with open(img_path, "wb") as fh:
            fh.write(data)
        fmt = mime.split("/")[-1].upper()
        size_label = format_size(len(data))
        res_text = f"{w}×{h}" if (w > 0 and h > 0) else fmt
        entry = {
            "pinId": pin_id,
            "sourceId": clip_id,
            "hash": digest,
            "kind": "image",
            "contentType": fmt,
            "preview": f"Image · {res_text}",
            "searchText": f"pinned image {fmt} {w}x{h} {size_label}",
            "thumbPath": img_path,
            "width": w,
            "height": h,
            "sizeLabel": size_label,
            "pinnedAt": int(time.time()),
        }
    else:
        full_text = data.decode("utf-8", errors="replace")
        content_type = classify_text(full_text)
        preview = clean_preview(full_text)
        entry = {
            "pinId": pin_id,
            "sourceId": clip_id,
            "hash": digest,
            "kind": "text",
            "contentType": content_type,
            "preview": preview,
            "searchText": full_text[:1024],
            "fullText": full_text,
            "pinnedAt": int(time.time()),
        }

    pinned.insert(0, entry)
    save_pinned(pinned)
    payload = build_list_payload()
    payload["action"] = "pinned"
    return payload


def cmd_unpin(pin_id: str) -> dict:
    pinned = load_pinned()
    kept: list[dict] = []
    for p in pinned:
        if str(p.get("pinId")) == pin_id:
            thumb_path = str(p.get("thumbPath", ""))
            if thumb_path and thumb_path.startswith(PINNED_IMG_DIR) and os.path.isfile(thumb_path):
                try:
                    os.unlink(thumb_path)
                except OSError:
                    pass
            continue
        kept.append(p)
    save_pinned(kept)
    payload = build_list_payload()
    payload["action"] = "unpinned"
    return payload


def cmd_delete_history(clip_id: str) -> dict:
    rows = run_cliphist_list()
    target_line = next((raw_line for cid, _prev, raw_line in rows if cid == clip_id), None)
    if target_line is not None and shutil.which("cliphist"):
        subprocess.run(
            ["cliphist", "delete"],
            input=(target_line + "\n").encode("utf-8"),
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    thumb_path = os.path.join(THUMB_CACHE_DIR, f"{clip_id}.png")
    if os.path.isfile(thumb_path):
        try:
            os.unlink(thumb_path)
        except OSError:
            pass
    payload = build_list_payload()
    payload["action"] = "deleted"
    return payload


def cmd_clear() -> dict:
    if shutil.which("cliphist"):
        subprocess.run(
            ["cliphist", "wipe"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    if os.path.isdir(THUMB_CACHE_DIR):
        for fname in os.listdir(THUMB_CACHE_DIR):
            try:
                os.unlink(os.path.join(THUMB_CACHE_DIR, fname))
            except OSError:
                pass
    payload = build_list_payload()
    payload["action"] = "cleared"
    return payload


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        return emit({"ok": False, "error": "missing_command"})

    cmd = argv[1]
    if cmd == "list":
        return emit(build_list_payload())
    if cmd == "copy-history" and len(argv) >= 3:
        return emit(cmd_copy_history(argv[2]))
    if cmd == "copy-pin" and len(argv) >= 3:
        return emit(cmd_copy_pin(argv[2]))
    if cmd == "pin-history" and len(argv) >= 3:
        return emit(cmd_pin_history(argv[2]))
    if cmd == "unpin" and len(argv) >= 3:
        return emit(cmd_unpin(argv[2]))
    if cmd == "delete-history" and len(argv) >= 3:
        return emit(cmd_delete_history(argv[2]))
    if cmd == "clear":
        return emit(cmd_clear())

    return emit({"ok": False, "error": f"unknown_command:{cmd}"})


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
