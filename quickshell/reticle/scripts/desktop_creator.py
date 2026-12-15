#!/usr/bin/env python3
"""Manage user .desktop application shortcuts and icon assets for Reticle Settings."""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlparse

APPS_DIR = Path.home() / ".local" / "share" / "applications"
ICONS_DIR = Path.home() / ".local" / "share" / "icons" / "reticle-apps"

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
ENV_KEY_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
FIELD_CODE_RE = re.compile(r"\s+%[fFuUdDnNickvm]")

MANAGED_KEYS = {
    "Version",
    "Type",
    "Name",
    "GenericName",
    "Comment",
    "Exec",
    "URL",
    "Icon",
    "Categories",
    "Keywords",
    "Path",
    "Terminal",
    "StartupWMClass",
    "TryExec",
    "MimeType",
    "StartupNotify",
    "PrefersNonDefaultGPU",
    "NoDisplay",
    "Hidden",
    "SingleMainWindow",
    "X-Reticle-Created",
}


def ensure_dirs() -> None:
    APPS_DIR.mkdir(parents=True, exist_ok=True)
    ICONS_DIR.mkdir(parents=True, exist_ok=True)


def strip_file_uri(raw: str) -> str:
    s = str(raw or "").strip()
    if s.startswith("file://"):
        parsed = urlparse(s)
        if parsed.scheme == "file":
            s = unquote(parsed.path)
    return s


def slugify_stem(raw: str, fallback: str = "custom-app") -> str:
    text = str(raw or "").strip().lower()
    if text.endswith(".desktop"):
        text = text[:-8]
    text = re.sub(r"[^a-z0-9._-]+", "-", text)
    text = re.sub(r"-{2,}", "-", text)
    text = text.strip(".-_")
    if not text:
        text = fallback
    return text[:96]


def sanitize_filename(raw: str, fallback_name: str = "") -> str:
    stem = slugify_stem(raw, fallback=slugify_stem(fallback_name, fallback="custom-app"))
    return f"{stem}.desktop"


def validate_app_filename(filename: str) -> Path | None:
    name = str(filename or "").strip()
    if not name or "/" in name or "\\" in name or name in (".", ".."):
        return None
    if not name.endswith(".desktop"):
        return None
    ensure_dirs()
    apps_root = APPS_DIR.resolve()
    candidate = (apps_root / name).resolve()
    if candidate.parent != apps_root:
        return None
    return candidate


def _extract_embedded_png_from_ico(src: Path) -> bytes | None:
    """Return raw PNG bytes of the largest PNG-encoded frame inside an .ico file, if any."""
    try:
        data = src.read_bytes()
    except OSError:
        return None

    if len(data) < 6:
        return None

    reserved, img_type, count = struct.unpack_from("<HHH", data, 0)
    if reserved != 0 or img_type != 1 or count == 0:
        return None

    header_end = 6 + count * 16
    if len(data) < header_end:
        return None

    entries: list[tuple[int, int, int, int, int]] = []
    for idx in range(count):
        off = 6 + idx * 16
        w_byte, h_byte, _colors, _res, _planes, bpp, size, img_offset = struct.unpack_from(
            "<BBBBHHII", data, off
        )
        w = 256 if w_byte == 0 else w_byte
        h = 256 if h_byte == 0 else h_byte
        if img_offset + size <= len(data) and size >= 8:
            entries.append((w * h, bpp, size, img_offset, size))

    if not entries:
        return None

    entries.sort(key=lambda item: (item[0], item[1], item[2]), reverse=True)
    # Check the highest-resolution frame first; if it is PNG-encoded, return it directly.
    best_area = entries[0][0]
    for area, _bpp, _sz, img_offset, size in entries:
        if area < best_area:
            break
        chunk = data[img_offset : img_offset + size]
        if chunk.startswith(PNG_SIGNATURE):
            return chunk
    return None


def _pick_largest_ico_index(src: Path) -> int:
    """Return the 0-based index of the highest-resolution frame inside an .ico header."""
    try:
        data = src.read_bytes()
        if len(data) < 6:
            return 0
        reserved, img_type, count = struct.unpack_from("<HHH", data, 0)
        if reserved != 0 or img_type != 1 or count <= 1 or len(data) < 6 + count * 16:
            return 0
        best_idx = 0
        best_score = (-1, -1, -1)
        for idx in range(count):
            off = 6 + idx * 16
            w_byte, h_byte, _c, _r, _p, bpp, size, _ioff = struct.unpack_from(
                "<BBBBHHII", data, off
            )
            w = 256 if w_byte == 0 else w_byte
            h = 256 if h_byte == 0 else h_byte
            score = (w * h, bpp, size)
            if score > best_score:
                best_score = score
                best_idx = idx
        return best_idx
    except OSError:
        return 0


def _convert_ico_to_png(src: Path, dst: Path) -> tuple[bool, str]:
    """Convert .ico to highest-resolution .png using pure Python PNG extraction or system fallbacks."""
    ensure_dirs()

    # 1. Pure-Python embedded PNG extraction (zero external dependencies)
    png_bytes = _extract_embedded_png_from_ico(src)
    if png_bytes:
        try:
            dst.write_bytes(png_bytes)
            return True, ""
        except OSError as exc:
            return False, f"Failed to write extracted PNG icon: {exc}"

    best_idx = _pick_largest_ico_index(src)
    errors: list[str] = []

    # 2. ImageMagick (`magick` or legacy `convert`)
    for tool in ("magick", "convert"):
        exe = shutil.which(tool)
        if not exe:
            continue
        for frame_spec in (f"{src}[{best_idx}]", f"{src}[0]"):
            try:
                proc = subprocess.run(
                    [exe, frame_spec, str(dst)],
                    capture_output=True,
                    text=True,
                    timeout=10.0,
                    check=False,
                )
                if proc.returncode == 0 and dst.is_file() and dst.stat().st_size > 0:
                    return True, ""
                err = (proc.stderr or proc.stdout or "").strip()
                if err:
                    errors.append(f"{tool}: {err}")
            except (OSError, subprocess.SubprocessError) as exc:
                errors.append(f"{tool}: {exc}")

    # 3. Python PIL / Pillow (handles multi-frame BMP ICOs natively and selects largest frame)
    try:
        from PIL import Image  # type: ignore

        with Image.open(src) as img:
            if hasattr(img, "ico") and hasattr(img.ico, "sizes"):
                sizes = sorted(img.ico.sizes(), key=lambda s: (s[0] * s[1], s[0]), reverse=True)
                if sizes:
                    frame = img.ico.getimage(sizes[0])
                    frame.save(dst, format="PNG")
                    if dst.is_file() and dst.stat().st_size > 0:
                        return True, ""
            img.save(dst, format="PNG")
            if dst.is_file() and dst.stat().st_size > 0:
                return True, ""
    except ImportError:
        pass
    except Exception as exc:
        errors.append(f"PIL: {exc}")

    # 4. ffmpeg fallback
    ffmpeg_exe = shutil.which("ffmpeg")
    if ffmpeg_exe:
        try:
            proc = subprocess.run(
                [ffmpeg_exe, "-y", "-loglevel", "error", "-i", str(src), "-frames:v", "1", str(dst)],
                capture_output=True,
                text=True,
                timeout=10.0,
                check=False,
            )
            if proc.returncode == 0 and dst.is_file() and dst.stat().st_size > 0:
                return True, ""
            err = (proc.stderr or "").strip()
            if err:
                errors.append(f"ffmpeg: {err}")
        except (OSError, subprocess.SubprocessError) as exc:
            errors.append(f"ffmpeg: {exc}")

    if errors:
        return False, "Failed to convert .ico icon (" + "; ".join(errors[:2]) + ")"
    return (
        False,
        "Cannot convert legacy BMP .ico: install imagemagick (magick), ffmpeg, or python-pillow.",
    )


def find_theme_icon_path(icon_name: str) -> str:
    """Best-effort lookup of a Freedesktop icon theme name to an absolute file path for preview."""
    name = str(icon_name or "").strip()
    if not name:
        return ""
    if name.startswith("/") or name.startswith("~"):
        p = Path(name).expanduser()
        return str(p) if p.is_file() else ""

    exts = (".svg", ".png", ".xpm")
    # Fast direct checks in user reticle-apps icons and pixmaps
    direct_dirs = [
        ICONS_DIR,
        Path.home() / ".local" / "share" / "icons",
        Path("/usr/share/pixmaps"),
    ]
    for d in direct_dirs:
        if not d.is_dir():
            continue
        for ext in exts:
            cand = d / f"{name}{ext}"
            if cand.is_file():
                return str(cand)

    # Search standard hicolor + common icon themes (high-res & scalable first)
    icon_roots = [
        Path.home() / ".local" / "share" / "icons",
        Path("/usr/share/icons"),
    ]
    preferred_themes = ("hicolor", "breeze-dark", "breeze", "Papirus-Dark", "Papirus", "Adwaita")
    size_dirs = (
        "scalable/apps",
        "512x512/apps",
        "256x256/apps",
        "128x128/apps",
        "64x64/apps",
        "48x48/apps",
        "32x32/apps",
        "scalable/categories",
        "scalable/places",
        "scalable/mimetypes",
        "48x48/categories",
        "48x48/places",
        "apps/48",
        "apps/64",
        "apps/scalable",
    )

    for root in icon_roots:
        if not root.is_dir():
            continue
        themes: list[Path] = []
        seen: set[str] = set()
        for t in preferred_themes:
            tp = root / t
            if tp.is_dir():
                themes.append(tp)
                seen.add(t)
        try:
            for child in sorted(root.iterdir()):
                if child.is_dir() and child.name not in seen:
                    themes.append(child)
        except OSError:
            pass

        for theme_dir in themes[:10]:
            for rel in size_dirs:
                sub = theme_dir / rel
                if not sub.is_dir():
                    continue
                for ext in exts:
                    cand = sub / f"{name}{ext}"
                    if cand.is_file():
                        return str(cand)
    return ""


def prepare_icon(
    path_or_name: str,
    import_icon: bool = True,
    slug: str = "",
) -> dict[str, Any]:
    raw = strip_file_uri(path_or_name)
    if not raw:
        return {
            "ok": True,
            "resolvedPath": "",
            "previewUrl": "",
            "convertedFromIco": False,
        }

    looks_like_path = (
        raw.startswith("/")
        or raw.startswith("~")
        or raw.startswith("./")
        or raw.startswith("../")
        or ("/" in raw)
    )
    candidate = Path(raw).expanduser()

    if looks_like_path or candidate.is_file():
        if not candidate.is_file():
            return {"ok": False, "error": f"Icon file not found: {candidate}"}

        resolved_src = candidate.resolve()
        ext = resolved_src.suffix.lower()
        target_slug = slugify_stem(slug or resolved_src.stem, fallback="app-icon")

        if ext == ".ico":
            ensure_dirs()
            dst = ICONS_DIR / f"{target_slug}.png"
            ok, err = _convert_ico_to_png(resolved_src, dst)
            if not ok:
                return {"ok": False, "error": err}
            return {
                "ok": True,
                "resolvedPath": str(dst),
                "previewUrl": f"file://{dst}",
                "convertedFromIco": True,
            }

        if ext in (".png", ".svg", ".xpm", ".jpg", ".jpeg", ".webp"):
            if import_icon:
                ensure_dirs()
                dst = (ICONS_DIR / f"{target_slug}{ext}").resolve()
                try:
                    if resolved_src != dst:
                        shutil.copy2(resolved_src, dst)
                except OSError as exc:
                    return {"ok": False, "error": f"Failed to import icon: {exc}"}
                return {
                    "ok": True,
                    "resolvedPath": str(dst),
                    "previewUrl": f"file://{dst}",
                    "convertedFromIco": False,
                }
            return {
                "ok": True,
                "resolvedPath": str(resolved_src),
                "previewUrl": f"file://{resolved_src}",
                "convertedFromIco": False,
            }

        return {"ok": False, "error": f"Unsupported icon format '{ext or 'unknown'}' (use .png, .svg, or .ico)."}

    # System icon theme name: preserve directly without copying
    found = find_theme_icon_path(raw)
    return {
        "ok": True,
        "resolvedPath": raw,
        "previewUrl": f"file://{found}" if found else "",
        "convertedFromIco": False,
    }


def _parse_exec_and_env(raw_exec: str) -> tuple[str, list[str]]:
    """Split leading `env KEY=VAL ...` prefix from Exec without mangling the remaining command."""
    s = str(raw_exec or "").strip()
    if not s:
        return "", []

    # Fast check: must start with `env ` (or `env\t`)
    if not re.match(r"^env\s+", s):
        return s, []

    # Tokenize with character offsets so the remainder command keeps original formatting/quoting.
    n = len(s)
    pos = 3
    while pos < n and s[pos].isspace():
        pos += 1

    env_vars: list[str] = []
    while pos < n:
        tok_start = pos
        chars: list[str] = []
        in_quote = ""
        escaped = False
        while pos < n:
            ch = s[pos]
            if escaped:
                chars.append(ch)
                escaped = False
                pos += 1
                continue
            if ch == "\\" and in_quote != "'":
                escaped = True
                pos += 1
                continue
            if in_quote:
                if ch == in_quote:
                    in_quote = ""
                else:
                    chars.append(ch)
                pos += 1
                continue
            if ch in ('"', "'"):
                in_quote = ch
                pos += 1
                continue
            if ch.isspace():
                break
            chars.append(ch)
            pos += 1

        token = "".join(chars)
        if "=" in token:
            key, val = token.split("=", 1)
            if ENV_KEY_RE.match(key):
                env_vars.append(f"{key}={val}")
                while pos < n and s[pos].isspace():
                    pos += 1
                continue

        # First non-KEY=VAL token marks start of the actual command
        remainder = s[tok_start:].strip()
        if env_vars:
            return remainder, env_vars
        return s, []

    if env_vars:
        return "", env_vars
    return s, []


def _quote_desktop_arg(arg: str) -> str:
    """Quote an Exec argument according to the Freedesktop Desktop Entry specification."""
    if not arg:
        return '""'
    needs_quote = any(c in arg for c in ' \t\n"\'\\><~|&;$*?#()`')
    if not needs_quote:
        return arg
    escaped = arg.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$").replace("`", "\\`")
    return f'"{escaped}"'


def _normalize_exec_command(exec_cmd: str) -> str:
    """Quote bare file paths containing spaces while leaving structured command lines intact."""
    cmd = str(exec_cmd or "").strip()
    if not cmd:
        return ""
    # If the entire command is an existing file path with spaces and no quotes, quote it cleanly
    if " " in cmd and not (cmd.startswith('"') or cmd.startswith("'")):
        expanded = Path(cmd).expanduser()
        if expanded.exists():
            return _quote_desktop_arg(cmd)
    return cmd


def _build_full_exec(exec_cmd: str, env_vars: list[str]) -> str:
    clean_cmd = _normalize_exec_command(exec_cmd)
    valid_envs: list[str] = []
    for item in env_vars:
        line = str(item or "").strip()
        if not line or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        if not ENV_KEY_RE.match(key):
            continue
        valid_envs.append(f"{key}={_quote_desktop_arg(val) if val else ''}")
    if valid_envs:
        return f"env {' '.join(valid_envs)} {clean_cmd}".strip()
    return clean_cmd


def _parse_bool(val: str | None, default: bool = False) -> bool:
    if val is None or val == "":
        return default
    return str(val).strip().lower() == "true"


def _split_semicolon_list(val: str) -> list[str]:
    return [part.strip() for part in str(val or "").split(";") if part.strip()]


def _parse_desktop_structure(text: str) -> tuple[dict[str, str], list[str], list[str], list[str]]:
    """
    Parse a .desktop file without configparser interpolation.
    Returns:
      - canonical unlocalized keys in [Desktop Entry]
      - header comment lines before [Desktop Entry]
      - preserved unknown / localized lines inside [Desktop Entry]
      - extra section lines (e.g., [Desktop Action ...])
    """
    entries: dict[str, str] = {}
    header_comments: list[str] = []
    unknown_lines: list[str] = []
    extra_sections: list[str] = []

    state = "before"  # "before" | "main" | "other"
    for raw_line in text.splitlines():
        stripped = raw_line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if stripped == "[Desktop Entry]":
                state = "main"
            else:
                state = "other"
                extra_sections.append(raw_line)
            continue

        if state == "before":
            if stripped.startswith("#"):
                header_comments.append(raw_line)
            continue

        if state == "other":
            extra_sections.append(raw_line)
            continue

        # state == "main"
        if not stripped:
            continue
        if stripped.startswith("#"):
            unknown_lines.append(raw_line)
            continue
        if "=" not in raw_line:
            unknown_lines.append(raw_line)
            continue

        key, val = raw_line.split("=", 1)
        key_clean = key.strip()
        if "[" in key_clean or key_clean not in MANAGED_KEYS:
            unknown_lines.append(raw_line)
            continue
        entries[key_clean] = val.strip()

    return entries, header_comments, unknown_lines, extra_sections


def parse_user_desktop_file(path: Path) -> dict[str, Any] | None:
    try:
        raw_text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None

    entries, _headers, _unknown, _extra = _parse_desktop_structure(raw_text)
    raw_exec = entries.get("Exec", "")
    exec_clean, env_vars = _parse_exec_and_env(raw_exec)
    icon = entries.get("Icon", "")
    icon_preview = ""
    if icon:
        if icon.startswith("/") or icon.startswith("~"):
            ip = Path(icon).expanduser()
            icon_preview = str(ip) if ip.is_file() else ""
        else:
            icon_preview = find_theme_icon_path(icon)

    entry_type = entries.get("Type", "Application") or "Application"
    if entry_type not in ("Application", "Link"):
        entry_type = "Application"

    return {
        "filename": path.name,
        "fullPath": str(path),
        "isReticleCreated": _parse_bool(entries.get("X-Reticle-Created"), False),
        "name": entries.get("Name", "") or path.stem,
        "genericName": entries.get("GenericName", ""),
        "comment": entries.get("Comment", ""),
        "exec": exec_clean,
        "rawExec": raw_exec,
        "envVars": env_vars,
        "icon": icon,
        "iconPreviewPath": icon_preview,
        "categories": _split_semicolon_list(entries.get("Categories", "")),
        "keywords": _split_semicolon_list(entries.get("Keywords", "")),
        "path": entries.get("Path", ""),
        "terminal": _parse_bool(entries.get("Terminal"), False),
        "startupWMClass": entries.get("StartupWMClass", ""),
        "tryExec": entries.get("TryExec", ""),
        "mimeTypes": _split_semicolon_list(entries.get("MimeType", "")),
        "startupNotify": _parse_bool(entries.get("StartupNotify"), False),
        "prefersNonDefaultGPU": _parse_bool(entries.get("PrefersNonDefaultGPU"), False),
        "noDisplay": _parse_bool(entries.get("NoDisplay"), False),
        "hidden": _parse_bool(entries.get("Hidden"), False),
        "singleMainWindow": _parse_bool(entries.get("SingleMainWindow"), False),
        "type": entry_type,
        "url": entries.get("URL", ""),
        "rawText": raw_text,
    }


def _refresh_desktop_database() -> None:
    exe = shutil.which("update-desktop-database")
    if not exe:
        return
    try:
        subprocess.run(
            [exe, str(APPS_DIR)],
            capture_output=True,
            text=True,
            timeout=5.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        pass


def _validate_desktop_file(path: Path) -> tuple[bool, list[str]]:
    exe = shutil.which("desktop-file-validate")
    if not exe:
        return True, []
    try:
        proc = subprocess.run(
            [exe, str(path)],
            capture_output=True,
            text=True,
            timeout=5.0,
            check=False,
        )
        out = "\n".join(filter(None, [(proc.stdout or "").strip(), (proc.stderr or "").strip()]))
        lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
        return proc.returncode == 0, lines
    except (OSError, subprocess.SubprocessError):
        return True, []


def _normalize_list_field(raw: Any) -> list[str]:
    if isinstance(raw, list):
        items = [str(x).strip() for x in raw]
    elif isinstance(raw, str):
        items = [x.strip() for x in re.split(r"[,;]+", raw)]
    else:
        items = []
    out: list[str] = []
    seen: set[str] = set()
    for item in items:
        if item and item not in seen:
            seen.add(item)
            out.append(item)
    return out


def _normalize_env_field(raw: Any) -> list[str]:
    if isinstance(raw, list):
        lines = [str(x).strip() for x in raw]
    elif isinstance(raw, str):
        lines = [ln.strip() for ln in raw.splitlines()]
    else:
        lines = []
    return [ln for ln in lines if ln and "=" in ln and ENV_KEY_RE.match(ln.split("=", 1)[0].strip())]


def cmd_list() -> list[dict[str, Any]]:
    ensure_dirs()
    results: list[dict[str, Any]] = []
    try:
        files = sorted(APPS_DIR.glob("*.desktop"))
    except OSError:
        return []
    for fpath in files:
        if not fpath.is_file():
            continue
        parsed = parse_user_desktop_file(fpath)
        if parsed is not None:
            results.append(parsed)
    results.sort(key=lambda item: (item["name"].lower(), item["filename"].lower()))
    return results


def cmd_prepare_icon(argv: list[str]) -> dict[str, Any]:
    if not argv:
        return {"ok": False, "error": "Missing icon path or theme name."}
    path_or_name = argv[0]
    import_icon = True
    slug = ""
    i = 1
    while i < len(argv):
        arg = argv[i]
        if arg == "--import" and i + 1 < len(argv):
            import_icon = argv[i + 1].strip().lower() not in ("0", "false", "no")
            i += 2
        elif arg == "--slug" and i + 1 < len(argv):
            slug = argv[i + 1]
            i += 2
        else:
            i += 1
    return prepare_icon(path_or_name, import_icon=import_icon, slug=slug)


def cmd_save(payload: dict[str, Any]) -> dict[str, Any]:
    ensure_dirs()

    name = str(payload.get("name") or "").strip()
    if not name:
        return {"ok": False, "error": "App Name is required."}

    entry_type = str(payload.get("type") or "Application").strip()
    if entry_type not in ("Application", "Link"):
        entry_type = "Application"

    exec_cmd = str(payload.get("exec") or "").strip()
    url_val = str(payload.get("url") or "").strip()
    env_vars = _normalize_env_field(payload.get("envVars"))

    if entry_type == "Application" and not exec_cmd:
        return {"ok": False, "error": "Command / Script Path (Exec) is required for Application entries."}
    if entry_type == "Link" and not url_val:
        return {"ok": False, "error": "URL is required for Link entries."}

    original_filename = str(payload.get("originalFilename") or "").strip()
    requested_filename = str(payload.get("filename") or "").strip()

    original_path: Path | None = None
    if original_filename:
        original_path = validate_app_filename(original_filename)
        if original_path is None:
            return {"ok": False, "error": f"Invalid original filename: {original_filename}"}

    if requested_filename:
        if original_path is not None and requested_filename == original_path.name:
            target_filename = original_path.name
        else:
            target_filename = sanitize_filename(requested_filename, fallback_name=name)
    elif original_path is not None:
        target_filename = original_path.name
    else:
        target_filename = sanitize_filename(name, fallback_name=name)

    target_path = validate_app_filename(target_filename)
    if target_path is None:
        return {"ok": False, "error": f"Invalid target filename: {target_filename}"}

    # Read existing structure to preserve unknown keys, localized keys, and extra groups
    source_for_preserve = original_path if (original_path and original_path.is_file()) else (
        target_path if target_path.is_file() else None
    )
    existing_entries: dict[str, str] = {}
    header_comments: list[str] = []
    unknown_lines: list[str] = []
    extra_sections: list[str] = []
    if source_for_preserve is not None:
        try:
            old_text = source_for_preserve.read_text(encoding="utf-8", errors="replace")
            existing_entries, header_comments, unknown_lines, extra_sections = _parse_desktop_structure(
                old_text
            )
        except OSError:
            pass

    # Prepare icon (handles .ico -> .png conversion and optional import to ~/.local/share/icons/reticle-apps/)
    raw_icon = str(payload.get("icon") or "").strip()
    import_icon = payload.get("importIcon", True)
    if isinstance(import_icon, str):
        import_icon = import_icon.strip().lower() not in ("0", "false", "no")
    else:
        import_icon = bool(import_icon)

    resolved_icon = ""
    converted_from_ico = False
    if raw_icon:
        icon_res = prepare_icon(raw_icon, import_icon=import_icon, slug=target_path.stem)
        if not icon_res.get("ok"):
            return {"ok": False, "error": str(icon_res.get("error") or "Failed to process icon.")}
        resolved_icon = str(icon_res.get("resolvedPath") or "")
        converted_from_ico = bool(icon_res.get("convertedFromIco"))

    # Build spec-compliant [Desktop Entry]
    lines: list[str] = []
    if header_comments:
        lines.extend(header_comments)
    lines.append("[Desktop Entry]")
    lines.append("Version=1.5")
    lines.append(f"Type={entry_type}")
    lines.append(f"Name={name}")

    generic_name = str(payload.get("genericName") or "").strip()
    if generic_name:
        lines.append(f"GenericName={generic_name}")

    comment = str(payload.get("comment") or "").strip()
    if comment:
        lines.append(f"Comment={comment}")

    if entry_type == "Link":
        lines.append(f"URL={url_val}")
    else:
        full_exec = _build_full_exec(exec_cmd, env_vars)
        lines.append(f"Exec={full_exec}")

    if resolved_icon:
        lines.append(f"Icon={resolved_icon}")

    work_dir = strip_file_uri(str(payload.get("path") or ""))
    if work_dir and entry_type == "Application":
        lines.append(f"Path={work_dir}")

    try_exec = strip_file_uri(str(payload.get("tryExec") or ""))
    if try_exec and entry_type == "Application":
        lines.append(f"TryExec={try_exec}")

    if entry_type == "Application":
        terminal = bool(payload.get("terminal", False))
        lines.append(f"Terminal={'true' if terminal else 'false'}")

    categories = _normalize_list_field(payload.get("categories"))
    if categories:
        lines.append(f"Categories={';'.join(categories)};")

    keywords = _normalize_list_field(payload.get("keywords"))
    if keywords:
        lines.append(f"Keywords={';'.join(keywords)};")

    mime_types = _normalize_list_field(payload.get("mimeTypes"))
    if mime_types and entry_type == "Application":
        lines.append(f"MimeType={';'.join(mime_types)};")

    wm_class = str(payload.get("startupWMClass") or "").strip()
    if wm_class and entry_type == "Application":
        lines.append(f"StartupWMClass={wm_class}")

    if entry_type == "Application":
        startup_notify = bool(payload.get("startupNotify", False))
        if startup_notify or "StartupNotify" in existing_entries:
            lines.append(f"StartupNotify={'true' if startup_notify else 'false'}")

        prefers_dgpu = bool(payload.get("prefersNonDefaultGPU", False))
        if prefers_dgpu:
            lines.append("PrefersNonDefaultGPU=true")

        single_main = bool(payload.get("singleMainWindow", False))
        if single_main:
            lines.append("SingleMainWindow=true")

    no_display = bool(payload.get("noDisplay", False))
    if no_display:
        lines.append("NoDisplay=true")

    hidden = bool(payload.get("hidden", False))
    if hidden:
        lines.append("Hidden=true")

    # Preserve X-Reticle-Created=true on newly created entries or entries already created here
    is_new_entry = original_path is None and not target_path.is_file()
    was_reticle = _parse_bool(existing_entries.get("X-Reticle-Created"), False)
    explicit_reticle = payload.get("isReticleCreated")
    if is_new_entry or was_reticle or explicit_reticle is True:
        lines.append("X-Reticle-Created=true")

    if unknown_lines:
        lines.extend(unknown_lines)

    content = "\n".join(lines) + "\n"
    if extra_sections:
        content += "\n" + "\n".join(extra_sections).strip() + "\n"

    # Atomic write to target_path
    tmp_path: Path | None = None
    try:
        fd, tmp_name = tempfile.mkstemp(prefix=".reticle-desktop-", suffix=".tmp", dir=str(APPS_DIR))
        tmp_path = Path(tmp_name)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
        mode = 0o755 if bool(payload.get("executable", False)) else 0o644
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, target_path)
        tmp_path = None
    except OSError as exc:
        if tmp_path is not None:
            try:
                tmp_path.unlink(missing_ok=True)
            except OSError:
                pass
        return {"ok": False, "error": f"Failed to write desktop file: {exc}"}

    # Safe rename cleanup: remove old file only after new file has written cleanly
    if original_path is not None and original_path != target_path and original_path.is_file():
        try:
            original_path.unlink()
        except OSError:
            pass

    _refresh_desktop_database()
    val_ok, val_warnings = _validate_desktop_file(target_path)
    parsed_entry = parse_user_desktop_file(target_path)

    return {
        "ok": True,
        "entry": parsed_entry,
        "filename": target_path.name,
        "fullPath": str(target_path),
        "convertedFromIco": converted_from_ico,
        "validationOk": val_ok,
        "validationWarnings": val_warnings,
    }


def _icon_is_referenced_elsewhere(icon_path: Path, exclude_filename: str) -> bool:
    target = str(icon_path.resolve())
    for fpath in APPS_DIR.glob("*.desktop"):
        if fpath.name == exclude_filename:
            continue
        parsed = parse_user_desktop_file(fpath)
        if not parsed:
            continue
        other_icon = str(parsed.get("icon") or "").strip()
        if not other_icon:
            continue
        try:
            if other_icon == target or (
                (other_icon.startswith("/") or other_icon.startswith("~"))
                and str(Path(other_icon).expanduser().resolve()) == target
            ):
                return True
        except OSError:
            continue
    return False


def cmd_delete(filename: str) -> dict[str, Any]:
    target_path = validate_app_filename(filename)
    if target_path is None:
        return {"ok": False, "error": f"Invalid desktop filename: {filename}"}
    if not target_path.is_file():
        return {"ok": False, "error": f"Desktop entry not found: {filename}"}

    parsed = parse_user_desktop_file(target_path)
    icon_to_check = str((parsed or {}).get("icon") or "").strip()

    try:
        target_path.unlink()
    except OSError as exc:
        return {"ok": False, "error": f"Failed to delete desktop file: {exc}"}

    cleaned_icon = ""
    if icon_to_check and (icon_to_check.startswith("/") or icon_to_check.startswith("~")):
        try:
            icon_path = Path(icon_to_check).expanduser().resolve()
            icons_root = ICONS_DIR.resolve()
            if icon_path.parent == icons_root and icon_path.is_file():
                if not _icon_is_referenced_elsewhere(icon_path, target_path.name):
                    icon_path.unlink()
                    cleaned_icon = str(icon_path)
        except OSError:
            pass

    _refresh_desktop_database()
    return {
        "ok": True,
        "deleted": target_path.name,
        "cleanedIcon": cleaned_icon,
    }


def cmd_launch(filename: str) -> dict[str, Any]:
    target_path = validate_app_filename(filename)
    if target_path is None or not target_path.is_file():
        return {"ok": False, "error": f"Desktop entry not found: {filename}"}

    parsed = parse_user_desktop_file(target_path)
    if not parsed:
        return {"ok": False, "error": f"Could not parse desktop entry: {filename}"}

    if parsed["type"] == "Link" and parsed["url"]:
        opener = shutil.which("xdg-open")
        if not opener:
            return {"ok": False, "error": "xdg-open is not available to open Link entries."}
        try:
            subprocess.Popen(
                [opener, parsed["url"]],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return {"ok": True, "launched": target_path.name, "method": "xdg-open"}
        except OSError as exc:
            return {"ok": False, "error": f"Failed to open link: {exc}"}

    # Prefer gtk-launch for full Freedesktop spec handling (Terminal, Path, StartupNotify, etc.)
    gtk_launch = shutil.which("gtk-launch")
    if gtk_launch and not parsed["terminal"]:
        try:
            subprocess.Popen(
                [gtk_launch, target_path.name],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return {"ok": True, "launched": target_path.name, "method": "gtk-launch"}
        except OSError:
            pass

    # Fallback (or Terminal=true direct launch so Hyprland terminal emulator opens reliably)
    raw_exec = FIELD_CODE_RE.sub("", parsed["rawExec"]).replace("%%", "%").strip()
    if not raw_exec:
        return {"ok": False, "error": "Desktop entry has an empty Exec command."}

    try:
        argv = shlex.split(raw_exec)
    except ValueError as exc:
        return {"ok": False, "error": f"Invalid Exec syntax: {exc}"}

    if not argv:
        return {"ok": False, "error": "Desktop entry has an empty Exec command."}

    if parsed["terminal"]:
        term = os.environ.get("TERMINAL", "").strip()
        term_exe = shutil.which(term) if term else None
        if not term_exe:
            for cand in ("kitty", "ghostty", "alacritty", "foot", "wezterm", "konsole"):
                term_exe = shutil.which(cand)
                if term_exe:
                    break
        if term_exe:
            argv = [term_exe, "-e", *argv]

    cwd = parsed["path"] if parsed["path"] and Path(parsed["path"]).is_dir() else None
    try:
        subprocess.Popen(
            argv,
            cwd=cwd,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return {"ok": True, "launched": target_path.name, "method": "exec"}
    except OSError as exc:
        return {"ok": False, "error": f"Failed to launch entry: {exc}"}


def cmd_window_classes() -> dict[str, Any]:
    hyprctl = shutil.which("hyprctl")
    if not hyprctl:
        return {"ok": True, "windows": []}
    try:
        proc = subprocess.run(
            [hyprctl, "clients", "-j"],
            capture_output=True,
            text=True,
            timeout=2.5,
            check=False,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return {"ok": True, "windows": []}
        clients = json.loads(proc.stdout)
        if not isinstance(clients, list):
            return {"ok": True, "windows": []}
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError):
        return {"ok": True, "windows": []}

    seen: dict[str, dict[str, str]] = {}
    for client in clients:
        if not isinstance(client, dict):
            continue
        cls = str(client.get("class") or client.get("initialClass") or "").strip()
        if not cls:
            continue
        title = str(client.get("title") or client.get("initialTitle") or "").strip()
        if cls not in seen or (not seen[cls]["title"] and title):
            seen[cls] = {"class": cls, "title": title}

    windows = sorted(seen.values(), key=lambda w: w["class"].lower())
    return {"ok": True, "windows": windows}


def main(argv: list[str]) -> int:
    action = argv[1] if len(argv) > 1 else "list"

    if action == "list":
        result: Any = cmd_list()
    elif action == "prepare-icon":
        result = cmd_prepare_icon(argv[2:])
    elif action == "save":
        raw_in = ""
        if not sys.stdin.isatty():
            raw_in = sys.stdin.read()
        elif len(argv) > 2:
            raw_in = argv[2]
        if not raw_in.strip():
            result = {"ok": False, "error": "Empty JSON payload on stdin."}
        else:
            try:
                payload = json.loads(raw_in)
                if not isinstance(payload, dict):
                    result = {"ok": False, "error": "Expected JSON object payload."}
                else:
                    result = cmd_save(payload)
            except json.JSONDecodeError as exc:
                result = {"ok": False, "error": f"Invalid JSON payload: {exc}"}
    elif action == "delete":
        fname = argv[2] if len(argv) > 2 else ""
        result = cmd_delete(fname)
    elif action == "launch":
        fname = argv[2] if len(argv) > 2 else ""
        result = cmd_launch(fname)
    elif action == "window-classes":
        result = cmd_window_classes()
    else:
        result = {"ok": False, "error": f"Unknown action: {action}"}

    sys.stdout.write(json.dumps(result, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
