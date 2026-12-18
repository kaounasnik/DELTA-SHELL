#!/usr/bin/env python3
"""Manage PipeWire/PulseAudio devices, volume/mute, mixer launch, and custom default apps."""

from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

ALLOWED_CATEGORIES = frozenset({
    "browser",
    "terminal",
    "fileManager",
    "editor",
    "audioMixer",
    "imageViewer",
    "videoPlayer",
    "audioPlayer",
    "pdfViewer",
})

WPCTL_NODE_RE = re.compile(
    r"^\s*[│|]?\s*(\*?)\s*(\d+)\.\s+(.+?)(?:\s+\[vol:[^\]]*\])?\s*$"
)


def config_path() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".config")
    return base / "reticle" / "settings.json"


def run_cmd(cmd: list[str], timeout: float = 3.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, "", str(exc)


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
    tmp.write_text(
        json.dumps(data, indent=4, sort_keys=True, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    os.replace(tmp, path)


def detect_mixer_bin() -> str:
    for candidate in ("pwvucontrol", "pavucontrol"):
        if shutil.which(candidate):
            return candidate
    return ""


def _is_monitor_source(entry: dict[str, Any]) -> bool:
    name = str(entry.get("name") or "").lower()
    if name.endswith(".monitor") or ".monitor." in name:
        return True
    if entry.get("monitor_source"):
        return True
    props = entry.get("properties")
    if isinstance(props, dict):
        if str(props.get("device.class") or "").lower() == "monitor":
            return True
    return False


def _pactl_default_names() -> tuple[str, str]:
    rc, out, _ = run_cmd(["pactl", "-f", "json", "info"])
    if rc == 0 and out:
        try:
            info = json.loads(out)
            if isinstance(info, dict):
                return (
                    str(info.get("default_sink_name") or "").strip(),
                    str(info.get("default_source_name") or "").strip(),
                )
        except json.JSONDecodeError:
            pass

    rc, out, _ = run_cmd(["pactl", "info"])
    default_sink = ""
    default_source = ""
    if rc == 0 and out:
        for line in out.splitlines():
            if line.startswith("Default Sink:"):
                default_sink = line.split(":", 1)[1].strip()
            elif line.startswith("Default Source:"):
                default_source = line.split(":", 1)[1].strip()
    return default_sink, default_source


def _pactl_status() -> tuple[list[dict[str, Any]], list[dict[str, Any]]] | None:
    rc_sinks, out_sinks, _ = run_cmd(["pactl", "-f", "json", "list", "sinks"])
    rc_srcs, out_srcs, _ = run_cmd(["pactl", "-f", "json", "list", "sources"])
    if rc_sinks != 0 or rc_srcs != 0 or not out_sinks or not out_srcs:
        return None

    try:
        raw_sinks = json.loads(out_sinks)
        raw_srcs = json.loads(out_srcs)
    except json.JSONDecodeError:
        return None

    if not isinstance(raw_sinks, list) or not isinstance(raw_srcs, list):
        return None

    def_sink_name, def_source_name = _pactl_default_names()

    def normalize(item: dict[str, Any], default_name: str) -> dict[str, Any]:
        props = item.get("properties") if isinstance(item.get("properties"), dict) else {}
        node_id = props.get("object.id", item.get("index", ""))
        name = str(item.get("name") or "").strip()
        desc = str(item.get("description") or props.get("node.nick") or name).strip()
        return {
            "id": str(node_id),
            "name": name,
            "description": desc,
            "muted": bool(item.get("mute", False)),
            "default": bool(default_name and name == default_name),
        }

    sinks = [
        normalize(item, def_sink_name)
        for item in raw_sinks
        if isinstance(item, dict)
    ]
    sources = [
        normalize(item, def_source_name)
        for item in raw_srcs
        if isinstance(item, dict) and not _is_monitor_source(item)
    ]
    return sinks, sources


def _wpctl_status() -> tuple[list[dict[str, Any]], list[dict[str, Any]]] | None:
    rc, out, _ = run_cmd(["wpctl", "status"])
    if rc != 0 or not out:
        return None

    sinks: list[dict[str, Any]] = []
    sources: list[dict[str, Any]] = []
    in_audio = False
    section = ""

    for line in out.splitlines():
        stripped = line.strip()
        if stripped in ("Audio", "Video", "Settings"):
            in_audio = stripped == "Audio"
            section = ""
            continue
        if not in_audio:
            continue
        if "Sinks:" in stripped:
            section = "sinks"
            continue
        if "Sources:" in stripped:
            section = "sources"
            continue
        if "Devices:" in stripped or "Filters:" in stripped or "Streams:" in stripped:
            section = ""
            continue

        if section not in ("sinks", "sources"):
            continue
        match = WPCTL_NODE_RE.match(line)
        if not match:
            continue
        is_default = match.group(1) == "*"
        node_id = match.group(2)
        desc = match.group(3).strip()
        if section == "sources" and ".monitor" in desc.lower():
            continue
        entry = {
            "id": node_id,
            "name": desc,
            "description": desc,
            "muted": "MUTED]" in line,
            "default": is_default,
        }
        if section == "sinks":
            sinks.append(entry)
        else:
            sources.append(entry)

    return sinks, sources


def cmd_status() -> dict[str, Any]:
    mixer_bin = detect_mixer_bin()
    parsed = _pactl_status()
    if parsed is None:
        parsed = _wpctl_status()
    if parsed is None:
        return {
            "ok": False,
            "error": "Unable to query PipeWire or PulseAudio devices",
            "sinks": [],
            "sources": [],
            "mixerBin": mixer_bin,
        }
    sinks, sources = parsed
    return {
        "ok": True,
        "sinks": sinks,
        "sources": sources,
        "mixerBin": mixer_bin,
    }


def cmd_set_default(kind: str, target_id: str) -> dict[str, Any]:
    target = target_id.strip()
    if not target:
        return {"ok": False, "error": "Missing device id"}

    if target.isdigit():
        rc, _, err = run_cmd(["wpctl", "set-default", target])
        if rc == 0:
            return {"ok": True, "id": target}
        pactl_cmd = "set-default-sink" if kind == "sink" else "set-default-source"
        rc2, _, err2 = run_cmd(["pactl", pactl_cmd, target])
        if rc2 == 0:
            return {"ok": True, "id": target}
        return {"ok": False, "error": err or err2 or f"Failed to set default {kind}"}

    pactl_cmd = "set-default-sink" if kind == "sink" else "set-default-source"
    rc, _, err = run_cmd(["pactl", pactl_cmd, target])
    if rc == 0:
        return {"ok": True, "id": target}
    return {"ok": False, "error": err or f"Failed to set default {kind}"}


def _target_for_kind(kind: str) -> str | None:
    if kind == "sink":
        return "@DEFAULT_AUDIO_SINK@"
    if kind == "source":
        return "@DEFAULT_AUDIO_SOURCE@"
    return None


def cmd_set_volume(kind: str, raw_value: str) -> dict[str, Any]:
    target = _target_for_kind(kind)
    if target is None:
        return {"ok": False, "error": f"Invalid audio target: {kind}"}

    try:
        val = float(raw_value)
    except ValueError:
        return {"ok": False, "error": f"Invalid volume value: {raw_value}"}

    if val < 0.0 or val > 150.0:
        return {"ok": False, "error": "Volume must be between 0 and 150"}

    pct = int(round(val))
    rc, _, err = run_cmd(["wpctl", "set-volume", target, f"{pct}%"])
    if rc != 0:
        return {"ok": False, "error": err or "wpctl set-volume failed"}
    return {"ok": True, "kind": kind, "volume": pct}


def cmd_toggle_mute(kind: str) -> dict[str, Any]:
    target = _target_for_kind(kind)
    if target is None:
        return {"ok": False, "error": f"Invalid audio target: {kind}"}

    rc, _, err = run_cmd(["wpctl", "set-mute", target, "toggle"])
    if rc != 0:
        return {"ok": False, "error": err or "wpctl set-mute failed"}
    return {"ok": True, "kind": kind}


def _resolve_command_argv(raw_cmd: str) -> list[str]:
    text = raw_cmd.strip()
    if not text:
        return []
    try:
        parts = shlex.split(text)
    except ValueError:
        parts = text.split()
    if not parts:
        return []
    exe = parts[0]
    if os.path.sep in exe:
        if Path(exe).is_file() and os.access(exe, os.X_OK):
            return parts
        return []
    if shutil.which(exe):
        return parts
    return []


def cmd_launch_mixer() -> dict[str, Any]:
    cfg = read_settings_json()
    default_apps = cfg.get("defaultApps")
    candidates: list[tuple[str, list[str]]] = []

    if isinstance(default_apps, dict):
        mixer_entry = default_apps.get("audioMixer")
        raw_exec = ""
        desktop_id = ""
        if isinstance(mixer_entry, str):
            raw_exec = mixer_entry.strip()
        elif isinstance(mixer_entry, dict):
            raw_exec = str(mixer_entry.get("exec") or "").strip()
            desktop_id = str(mixer_entry.get("id") or "").strip()

        if raw_exec:
            argv = _resolve_command_argv(raw_exec)
            if argv:
                candidates.append((raw_exec, argv))
        if desktop_id and desktop_id.endswith(".desktop") and shutil.which("gtk-launch"):
            candidates.append((desktop_id, ["gtk-launch", desktop_id]))

    for fallback in ("pwvucontrol", "pavucontrol"):
        if shutil.which(fallback):
            candidates.append((fallback, [fallback]))

    for label, argv in candidates:
        try:
            subprocess.Popen(
                argv,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return {"ok": True, "launched": label}
        except OSError:
            continue

    return {"ok": False, "launched": "", "error": "No audio mixer application found"}


def cmd_set_custom_app(category: str, command: str) -> dict[str, Any]:
    cat = category.strip()
    if cat not in ALLOWED_CATEGORIES:
        return {"ok": False, "error": f"Unsupported category: {cat}"}

    cmd = command.strip()
    if not cmd:
        return {"ok": False, "error": "Custom command cannot be empty"}

    cfg = read_settings_json()
    default_apps = cfg.get("defaultApps")
    if not isinstance(default_apps, dict):
        default_apps = {}

    entry = {
        "id": "",
        "name": cmd,
        "exec": cmd,
    }
    default_apps[cat] = entry
    cfg["defaultApps"] = default_apps
    write_settings_json(cfg)

    return {
        "ok": True,
        "category": cat,
        "entry": entry,
    }


def main(argv: list[str]) -> int:
    action = argv[1] if len(argv) > 1 else "status"
    if action == "status":
        payload = cmd_status()
    elif action == "set-sink":
        payload = cmd_set_default("sink", argv[2] if len(argv) > 2 else "")
    elif action == "set-source":
        payload = cmd_set_default("source", argv[2] if len(argv) > 2 else "")
    elif action == "set-volume":
        kind = argv[2] if len(argv) > 2 else ""
        val = argv[3] if len(argv) > 3 else ""
        payload = cmd_set_volume(kind, val)
    elif action == "toggle-mute":
        kind = argv[2] if len(argv) > 2 else ""
        payload = cmd_toggle_mute(kind)
    elif action == "launch-mixer":
        payload = cmd_launch_mixer()
    elif action == "set-custom-app":
        cat = argv[2] if len(argv) > 2 else ""
        cmd_str = " ".join(argv[3:]) if len(argv) > 3 else ""
        payload = cmd_set_custom_app(cat, cmd_str)
    else:
        payload = {"ok": False, "error": f"Unknown action: {action}"}

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0 if payload.get("ok") else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
