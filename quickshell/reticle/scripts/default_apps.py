#!/usr/bin/env python3
"""Scan installed desktop applications and manage high-level default app categories."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

CATEGORIES = [
    "browser",
    "terminal",
    "fileManager",
    "editor",
    "audioMixer",
    "imageViewer",
    "videoPlayer",
    "audioPlayer",
    "pdfViewer",
]

FIELD_CODE_RE = re.compile(r"\s+%[fFuUdDnNickvm]")


def config_path() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".config")
    return base / "reticle" / "settings.json"


def run_cmd(cmd: list[str], timeout: float = 2.0) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip()
    except (OSError, subprocess.SubprocessError):
        return 1, ""


def clean_exec(raw_exec: str) -> str:
    cleaned = FIELD_CODE_RE.sub("", raw_exec).strip()
    cleaned = cleaned.replace("%%", "%")
    return cleaned


def parse_desktop_file(path: Path) -> dict[str, Any] | None:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None

    in_main = False
    entry: dict[str, str] = {}
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            if in_main:
                break
            in_main = line == "[Desktop Entry]"
            continue
        if not in_main or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        # Keep unlocalized canonical keys only
        if "[" in key:
            continue
        entry[key] = val.strip()

    if entry.get("Type") != "Application":
        return None
    if entry.get("NoDisplay", "").lower() == "true":
        return None
    if entry.get("Hidden", "").lower() == "true":
        return None

    name = entry.get("Name", "").strip()
    raw_exec = entry.get("Exec", "").strip()
    if not name or not raw_exec:
        return None

    cats = {c.strip() for c in entry.get("Categories", "").split(";") if c.strip()}
    mimes = {m.strip().lower() for m in entry.get("MimeType", "").split(";") if m.strip()}
    keywords = {k.strip().lower() for k in entry.get("Keywords", "").split(";") if k.strip()}

    return {
        "id": path.name,
        "name": name,
        "genericName": entry.get("GenericName", "").strip(),
        "exec": clean_exec(raw_exec),
        "icon": entry.get("Icon", "").strip(),
        "categories": cats,
        "mimes": mimes,
        "keywords": keywords,
    }


def scan_desktop_entries() -> dict[str, dict[str, Any]]:
    search_dirs = [
        Path("/usr/share/applications"),
        Path("/usr/local/share/applications"),
        Path.home() / ".local/share/applications",
    ]
    apps: dict[str, dict[str, Any]] = {}
    for directory in search_dirs:
        if not directory.is_dir():
            continue
        try:
            files = sorted(directory.glob("*.desktop"))
        except OSError:
            continue
        for fpath in files:
            parsed = parse_desktop_file(fpath)
            if parsed is None:
                # If a user override sets NoDisplay/Hidden=true, respect hiding system entry
                if directory == (Path.home() / ".local/share/applications") and fpath.name in apps:
                    del apps[fpath.name]
                continue
            apps[parsed["id"]] = parsed
    return apps


def categorize_apps(apps: dict[str, dict[str, Any]]) -> dict[str, list[dict[str, str]]]:
    buckets: dict[str, list[dict[str, str]]] = {cat: [] for cat in CATEGORIES}

    for app in apps.values():
        cats: set[str] = app["categories"]
        mimes: set[str] = app["mimes"]
        name_low = app["name"].lower()
        id_low = app["id"].lower()
        gen_low = app["genericName"].lower()

        is_browser = (
            "WebBrowser" in cats
            or "x-scheme-handler/http" in mimes
            or "x-scheme-handler/https" in mimes
        )
        is_terminal = (
            "TerminalEmulator" in cats
            or any(t in id_low for t in ("kitty", "alacritty", "foot", "wezterm", "ghostty", "konsole", "gnome-terminal"))
        )
        is_file_mgr = (
            "FileManager" in cats
            or "inode/directory" in mimes
        ) and not is_browser and not is_terminal

        is_editor = (
            "TextEditor" in cats
            or "IDE" in cats
            or (
                "text/plain" in mimes
                and not is_browser
                and not is_file_mgr
                and "Office" not in cats
            )
            or any(k in id_low for k in ("code", "vscodium", "zed", "antigravity", "nvim", "neovim", "kate", "sublime", "micro", "helix", "cursor"))
        )

        has_img_mime = any(m.startswith("image/") for m in mimes)
        is_image_viewer = (
            not is_browser
            and (
                ("Viewer" in cats and ("Graphics" in cats or "Photography" in cats or has_img_mime))
                or ("2DGraphics" in cats and "Viewer" in cats)
                or (has_img_mime and any(w in (name_low + " " + gen_low + " " + id_low) for w in ("view", "loupe", "imv", "feh", "sxiv", "nsxiv", "gwenview", "eog", "ristretto", "qimgv", "nomacs", "swayimg", "shotwell", "image")))
            )
        )

        has_vid_mime = any(m.startswith("video/") for m in mimes)
        is_video_player = (
            not is_browser
            and (
                ("Video" in cats and "Player" in cats)
                or ("AudioVideo" in cats and "Player" in cats and has_vid_mime)
                or (has_vid_mime and any(w in (name_low + " " + id_low) for w in ("mpv", "vlc", "celluloid", "totem", "haruna", "smplayer", "clapper", "showtime", "dragon", "video")))
            )
        )

        has_aud_mime = any(m.startswith("audio/") for m in mimes)
        is_audio_player = (
            not is_browser
            and (
                ("Audio" in cats and "Player" in cats)
                or ("Music" in cats and ("Audio" in cats or "AudioVideo" in cats or "Player" in cats))
                or (has_aud_mime and any(w in (name_low + " " + id_low) for w in ("spotify", "amberol", "rhythmbox", "elisa", "audacious", "lollypop", "clementine", "strawberry", "deadbeef", "mpv", "vlc", "music", "audio")))
            )
        )

        is_pdf_viewer = (
            "application/pdf" in mimes
            or any(w in (name_low + " " + id_low) for w in ("okular", "zathura", "evince", "papers", "mupdf", "sioyek", "atril", "xreader", "pdf"))
        )

        is_audio_mixer = (
            "AudioVideo" in cats and "Mixer" in cats
        ) or any(
            w in (name_low + " " + id_low)
            for w in ("pwvucontrol", "pavucontrol", "qpwgraph", "helvum", "easyeffects", "alsamixer")
        )

        item = {
            "id": app["id"],
            "name": app["name"],
            "exec": app["exec"],
            "icon": app["icon"],
            "genericName": app["genericName"],
        }

        if is_browser:
            buckets["browser"].append(item)
        if is_terminal:
            buckets["terminal"].append(item)
        if is_file_mgr:
            buckets["fileManager"].append(item)
        if is_editor:
            buckets["editor"].append(item)
        if is_image_viewer:
            buckets["imageViewer"].append(item)
        if is_video_player:
            buckets["videoPlayer"].append(item)
        if is_audio_player:
            buckets["audioPlayer"].append(item)
        if is_pdf_viewer:
            buckets["pdfViewer"].append(item)
        if is_audio_mixer:
            buckets["audioMixer"].append(item)

    for cat in CATEGORIES:
        buckets[cat].sort(key=lambda x: x["name"].lower())

    return buckets


def read_settings_json() -> dict[str, Any]:
    path = config_path()
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def write_settings_json(data: dict[str, Any]) -> None:
    path = config_path()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".json.tmp")
    tmp.write_text(json.dumps(data, indent=4, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def read_mimeapps_defaults() -> dict[str, str]:
    """Fast stdlib reader for XDG mimeapps.list (avoids spawning 7 xdg-mime processes)."""
    xdg_cfg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    cfg_dir = Path(xdg_cfg) if xdg_cfg else (Path.home() / ".config")
    candidates = [
        cfg_dir / "mimeapps.list",
        Path.home() / ".local/share/applications/mimeapps.list",
        Path("/etc/xdg/mimeapps.list"),
        Path("/usr/share/applications/mimeapps.list"),
    ]
    defaults: dict[str, str] = {}
    for path in candidates:
        if not path.is_file():
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        in_default = False
        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#"):
                continue
            if line.startswith("[") and line.endswith("]"):
                in_default = line == "[Default Applications]"
                continue
            if not in_default or "=" not in line:
                continue
            mime, val = line.split("=", 1)
            mime = mime.strip().lower()
            first_id = val.split(";")[0].strip()
            if mime and first_id and mime not in defaults:
                defaults[mime] = first_id
    return defaults


def detect_xdg_default(
    category: str,
    apps: dict[str, dict[str, Any]],
    mime_defaults: dict[str, str],
) -> str:
    if category == "browser":
        for m in ("x-scheme-handler/https", "x-scheme-handler/http", "text/html"):
            if m in mime_defaults and mime_defaults[m] in apps:
                return mime_defaults[m]
        rc, out = run_cmd(["xdg-settings", "get", "default-web-browser"])
        if rc == 0 and out.endswith(".desktop"):
            return out
        return ""

    mime_map = {
        "fileManager": "inode/directory",
        "editor": "text/plain",
        "imageViewer": "image/png",
        "videoPlayer": "video/mp4",
        "audioPlayer": "audio/mpeg",
        "pdfViewer": "application/pdf",
    }
    if category in mime_map:
        m = mime_map[category]
        if m in mime_defaults and mime_defaults[m] in apps:
            return mime_defaults[m]
        return ""

    if category == "terminal":
        env_term = os.path.basename(os.environ.get("TERMINAL", "").strip())
        if env_term:
            for app in apps.values():
                if app["id"].lower().startswith(env_term.lower()) or env_term.lower() in app["exec"].lower():
                    return app["id"]
        for preferred in ("kitty.desktop", "ghostty.desktop", "alacritty.desktop", "foot.desktop", "org.kde.konsole.desktop"):
            if preferred in apps:
                return preferred
    elif category == "audioMixer":
        for preferred in ("com.saivert.pwvucontrol.desktop", "pwvucontrol.desktop", "org.pulseaudio.pavucontrol.desktop", "pavucontrol.desktop"):
            if preferred in apps:
                return preferred
    return ""


def build_defaults(
    apps: dict[str, dict[str, Any]],
    buckets: dict[str, list[dict[str, str]]],
) -> dict[str, dict[str, str]]:
    saved_root = read_settings_json()
    saved_defaults = saved_root.get("defaultApps")
    if not isinstance(saved_defaults, dict):
        saved_defaults = {}

    mime_defaults = read_mimeapps_defaults()
    defaults: dict[str, dict[str, str]] = {}
    for cat in CATEGORIES:
        saved_entry = saved_defaults.get(cat)
        desktop_id = ""
        custom_exec = ""
        custom_name = ""
        if isinstance(saved_entry, dict):
            desktop_id = str(saved_entry.get("id") or "").strip()
            custom_exec = str(saved_entry.get("exec") or "").strip()
            custom_name = str(saved_entry.get("name") or "").strip()
        elif isinstance(saved_entry, str):
            raw_str = saved_entry.strip()
            if raw_str.endswith(".desktop"):
                desktop_id = raw_str
            else:
                custom_exec = raw_str
                custom_name = raw_str

        if not desktop_id and custom_exec:
            defaults[cat] = {
                "id": "",
                "name": custom_name or custom_exec,
                "exec": custom_exec,
            }
            continue

        if not desktop_id or desktop_id not in apps:
            detected = detect_xdg_default(cat, apps, mime_defaults)
            if detected and detected in apps:
                desktop_id = detected
            elif buckets[cat]:
                desktop_id = buckets[cat][0]["id"]

        if desktop_id and desktop_id in apps:
            a = apps[desktop_id]
            # Ensure the resolved default is always present in its dropdown bucket
            if not any(item["id"] == desktop_id for item in buckets[cat]):
                buckets[cat].insert(0, {
                    "id": a["id"],
                    "name": a["name"],
                    "exec": a["exec"],
                    "icon": a["icon"],
                    "genericName": a["genericName"],
                })
            defaults[cat] = {
                "id": a["id"],
                "name": a["name"],
                "exec": a["exec"],
            }
        else:
            defaults[cat] = {"id": "", "name": "Not Set", "exec": ""}

    return defaults


def cmd_list() -> dict[str, Any]:
    apps = scan_desktop_entries()
    buckets = categorize_apps(apps)
    defaults = build_defaults(apps, buckets)
    return {
        "ok": True,
        "categories": buckets,
        "defaults": defaults,
    }


def cmd_set(category: str, desktop_id: str) -> dict[str, Any]:
    if category not in CATEGORIES:
        return {"ok": False, "error": f"Unsupported category: {category}"}

    apps = scan_desktop_entries()
    if desktop_id not in apps:
        return {"ok": False, "error": f"Desktop entry not found: {desktop_id}"}

    app = apps[desktop_id]

    # Update ~/.config/reticle/settings.json without touching unrelated keys
    cfg = read_settings_json()
    cur_defaults = cfg.get("defaultApps")
    if not isinstance(cur_defaults, dict):
        cur_defaults = {}

    cur_defaults[category] = {
        "id": app["id"],
        "name": app["name"],
        "exec": app["exec"],
    }
    cfg["defaultApps"] = cur_defaults
    write_settings_json(cfg)

    # Apply ONLY core XDG defaults cleanly (leave individual file extensions to Dolphin)
    xdg_applied = False
    if category == "browser":
        rc, _ = run_cmd(["xdg-settings", "set", "default-web-browser", app["id"]], timeout=3.0)
        if rc != 0:
            rc, _ = run_cmd(
                ["xdg-mime", "default", app["id"], "x-scheme-handler/http", "x-scheme-handler/https"],
                timeout=3.0,
            )
        xdg_applied = rc == 0
    elif category == "fileManager":
        rc, _ = run_cmd(["xdg-mime", "default", app["id"], "inode/directory"], timeout=3.0)
        xdg_applied = rc == 0

    return {
        "ok": True,
        "category": category,
        "entry": cur_defaults[category],
        "xdgApplied": xdg_applied,
    }


def main(argv: list[str]) -> int:
    action = argv[1] if len(argv) > 1 else "list"
    if action == "list":
        payload = cmd_list()
    elif action == "set":
        cat = argv[2] if len(argv) > 2 else ""
        desk_id = argv[3] if len(argv) > 3 else ""
        payload = cmd_set(cat, desk_id)
    else:
        payload = {"ok": False, "error": f"Unknown action: {action}"}

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
