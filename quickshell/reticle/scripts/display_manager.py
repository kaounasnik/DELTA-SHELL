#!/usr/bin/env python3
"""Reticle Shell — Zero-Dependency Display & Night Light Manager.

Subcommands:
    list
    write-lua [json]
    apply <json> [--preview]
    nightlight <on|off> [kelvin]
    restore
"""

from __future__ import annotations

import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

MODE_RE = re.compile(r"^(\d+)x(\d+)@([0-9]+(?:\.[0-9]+)?)(?:Hz)?$", re.IGNORECASE)
MONITOR_NAME_RE = re.compile(r"^[A-Za-z0-9_.:-]+$")
POSITION_RE = re.compile(r"^(auto|auto-left|auto-right|auto-up|auto-down|-?\d+x-?\d+)$")

DEFAULT_KELVIN = 4200
MIN_KELVIN = 2500
MAX_KELVIN = 6000


def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return Path(os.path.expanduser(xdg))
    return Path.home() / ".config"


def settings_json_path() -> Path:
    return config_base_dir() / "reticle" / "settings.json"


def hypr_config_dir() -> Path:
    return config_base_dir() / "hypr"


def monitors_lua_path() -> Path:
    return hypr_config_dir() / "reticle-monitors.lua"


def is_lua_session() -> bool:
    return (hypr_config_dir() / "hyprland.lua").is_file()


def lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "")
    )


def atomic_write_text(target: Path, content: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", dir=str(target.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def run_cmd(cmd: list[str], timeout: float = 4.0) -> tuple[int, str, str]:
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


def clamp_kelvin(val: Any, default: int = DEFAULT_KELVIN) -> int:
    try:
        num = int(round(float(val)))
    except (TypeError, ValueError):
        return default
    return max(MIN_KELVIN, min(MAX_KELVIN, num))


def clamp_vrr(val: Any, default: int = 0) -> int:
    try:
        num = int(val)
    except (TypeError, ValueError):
        return default
    return max(0, min(2, num))


def clamp_transform(val: Any, default: int = 0) -> int:
    try:
        num = int(val)
    except (TypeError, ValueError):
        return default
    return max(0, min(7, num))


def format_scale(val: Any, default: float = 1.0) -> float:
    try:
        num = float(val)
    except (TypeError, ValueError):
        return default
    if not math.isfinite(num) or num <= 0:
        return default
    num = max(0.5, min(4.0, num))
    return round(num, 2)


def format_scale_lua(scale: float) -> str:
    rounded = round(float(scale), 2)
    if abs(rounded - round(rounded)) < 0.005:
        return f"{int(round(rounded))}.0"
    text = f"{rounded:.2f}".rstrip("0").rstrip(".")
    return text


def compute_aspect_ratio(width: int, height: int) -> str:
    if width <= 0 or height <= 0:
        return ""
    g = math.gcd(width, height)
    rw = width // g
    rh = height // g
    if rw == 8 and rh == 5:
        rw, rh = 16, 10
    elif rw == 5 and rh == 8:
        rw, rh = 10, 16
    return f"{rw}:{rh}"


def default_displays_config() -> dict[str, Any]:
    return {
        "monitors": {},
        "vrrMode": 0,
        "nightLightEnabled": False,
        "nightLightKelvin": DEFAULT_KELVIN,
    }


def load_all_settings() -> dict[str, Any]:
    path = settings_json_path()
    if not path.is_file():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8", errors="replace"))
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def load_displays_config() -> dict[str, Any]:
    all_cfg = load_all_settings()
    raw = all_cfg.get("displays")
    cfg = default_displays_config()
    if not isinstance(raw, dict):
        return cfg

    monitors = raw.get("monitors")
    if isinstance(monitors, dict):
        cleaned_monitors: dict[str, Any] = {}
        for mon_name, mon_cfg in monitors.items():
            if not isinstance(mon_name, str) or not MONITOR_NAME_RE.match(mon_name):
                continue
            if not isinstance(mon_cfg, dict):
                continue
            cleaned_monitors[mon_name] = {
                "mode": str(mon_cfg.get("mode") or "preferred").strip() or "preferred",
                "scale": format_scale(mon_cfg.get("scale", 1.0)),
                "transform": clamp_transform(mon_cfg.get("transform", 0)),
                "position": str(mon_cfg.get("position") or "auto").strip() or "auto",
                "vrr": clamp_vrr(mon_cfg.get("vrr", raw.get("vrrMode", 0))),
                "disabled": bool(mon_cfg.get("disabled", False)),
            }
        cfg["monitors"] = cleaned_monitors

    cfg["vrrMode"] = clamp_vrr(raw.get("vrrMode", 0))
    cfg["nightLightEnabled"] = bool(raw.get("nightLightEnabled", False))
    cfg["nightLightKelvin"] = clamp_kelvin(raw.get("nightLightKelvin", DEFAULT_KELVIN))
    return cfg


def save_displays_config(displays_cfg: dict[str, Any]) -> None:
    all_cfg = load_all_settings()
    all_cfg["displays"] = displays_cfg
    text = json.dumps(all_cfg, indent=4, sort_keys=True) + "\n"
    atomic_write_text(settings_json_path(), text)


def parse_available_modes(
    raw_modes: list[Any],
    cur_width: int,
    cur_height: int,
    cur_rate: float,
) -> tuple[list[str], dict[str, list[dict[str, str]]]]:
    resolutions: list[str] = []
    modes_by_res: dict[str, list[dict[str, str]]] = {}
    seen_rates: dict[str, set[str]] = {}

    for item in raw_modes:
        text = str(item or "").strip()
        match = MODE_RE.match(text)
        if not match:
            continue
        w_str, h_str, rate_str = match.group(1), match.group(2), match.group(3)
        res = f"{w_str}x{h_str}"
        if res not in modes_by_res:
            resolutions.append(res)
            modes_by_res[res] = []
            seen_rates[res] = set()
        if rate_str not in seen_rates[res]:
            seen_rates[res].add(rate_str)
            modes_by_res[res].append({
                "rate": rate_str,
                "label": f"{rate_str} Hz",
                "mode": f"{res}@{rate_str}",
            })

    if cur_width > 0 and cur_height > 0:
        cur_res = f"{cur_width}x{cur_height}"
        if cur_res not in modes_by_res:
            resolutions.insert(0, cur_res)
            rate_str = f"{cur_rate:.2f}" if cur_rate > 0 else "60.00"
            modes_by_res[cur_res] = [{
                "rate": rate_str,
                "label": f"{rate_str} Hz",
                "mode": f"{cur_res}@{rate_str}",
            }]

    return resolutions, modes_by_res


def get_current_vrr_mode(fallback: int = 0) -> int:
    rc, out, _ = run_cmd(["hyprctl", "getoption", "misc:vrr", "-j"], timeout=2.5)
    if rc == 0 and out:
        try:
            data = json.loads(out)
            if isinstance(data, dict) and "int" in data:
                return clamp_vrr(data["int"], fallback)
        except json.JSONDecodeError:
            pass
    return clamp_vrr(fallback, 0)


def is_hyprsunset_running() -> bool:
    rc, _, _ = run_cmd(["pgrep", "-x", "hyprsunset"], timeout=2.0)
    return rc == 0


def build_monitor_lua_call(name: str, mon_cfg: dict[str, Any]) -> str:
    safe_name = lua_escape(name)
    if bool(mon_cfg.get("disabled", False)):
        return f'hl.monitor({{ output = "{safe_name}", disabled = true }})'

    mode = lua_escape(str(mon_cfg.get("mode") or "preferred").strip() or "preferred")
    pos = str(mon_cfg.get("position") or "auto").strip() or "auto"
    if not POSITION_RE.match(pos):
        pos = "auto"
    safe_pos = lua_escape(pos)
    scale_str = format_scale_lua(format_scale(mon_cfg.get("scale", 1.0)))
    transform = clamp_transform(mon_cfg.get("transform", 0))
    return (
        f'hl.monitor({{ output = "{safe_name}", mode = "{mode}", '
        f'position = "{safe_pos}", scale = {scale_str}, transform = {transform} }})'
    )


def render_monitors_lua(displays_cfg: dict[str, Any]) -> str:
    lines: list[str] = ["-- Managed by Reticle Settings — Displays"]
    monitors = displays_cfg.get("monitors") or {}
    if isinstance(monitors, dict):
        for name in sorted(monitors.keys()):
            mon_cfg = monitors.get(name)
            if not isinstance(mon_cfg, dict) or not MONITOR_NAME_RE.match(name):
                continue
            if bool(mon_cfg.get("disabled", False)):
                lines.extend([
                    "hl.monitor({",
                    f'    output = "{lua_escape(name)}",',
                    "    disabled = true,",
                    "})",
                    "",
                ])
            else:
                mode = lua_escape(str(mon_cfg.get("mode") or "preferred").strip() or "preferred")
                pos = str(mon_cfg.get("position") or "auto").strip() or "auto"
                if not POSITION_RE.match(pos):
                    pos = "auto"
                scale_str = format_scale_lua(format_scale(mon_cfg.get("scale", 1.0)))
                transform = clamp_transform(mon_cfg.get("transform", 0))
                lines.extend([
                    "hl.monitor({",
                    f'    output = "{lua_escape(name)}",',
                    f'    mode = "{mode}",',
                    f'    position = "{lua_escape(pos)}",',
                    f"    scale = {scale_str},",
                    f"    transform = {transform},",
                    "})",
                    "",
                ])

    vrr_mode = clamp_vrr(displays_cfg.get("vrrMode", 0))
    lines.extend([
        "hl.config({",
        "    misc = {",
        f"        vrr = {vrr_mode},",
        "    },",
        "})",
        "",
        "-- Source live tablet orientation override written by reticle_tablet_daemon.py",
        'pcall(require, "reticle-tablet-orientation")',
        "",
    ])
    return "\n".join(lines)


def write_monitors_lua_file(displays_cfg: dict[str, Any]) -> Path:
    target = monitors_lua_path()
    atomic_write_text(target, render_monitors_lua(displays_cfg))
    return target


def read_json_arg(raw_arg: str | None) -> dict[str, Any]:
    if raw_arg is not None and raw_arg.strip():
        data = json.loads(raw_arg)
    else:
        stdin_text = sys.stdin.read() if not sys.stdin.isatty() else ""
        if not stdin_text.strip():
            raise ValueError("Missing JSON payload")
        data = json.loads(stdin_text)
    if not isinstance(data, dict):
        raise ValueError("JSON payload must be an object")
    return data


def cmd_list() -> int:
    rc, out, err = run_cmd(["hyprctl", "monitors", "all", "-j"], timeout=4.0)
    if rc != 0 or not out:
        print(json.dumps({
            "ok": False,
            "error": err or "Failed to query hyprctl monitors",
            "monitors": [],
            "vrrMode": 0,
            "nightLight": {
                "enabled": False,
                "kelvin": DEFAULT_KELVIN,
                "installed": bool(shutil.which("hyprsunset")),
                "running": False,
            },
        }))
        return 1

    try:
        raw_monitors = json.loads(out)
    except json.JSONDecodeError as exc:
        print(json.dumps({
            "ok": False,
            "error": f"Invalid monitor JSON: {exc}",
            "monitors": [],
        }))
        return 1

    if not isinstance(raw_monitors, list):
        raw_monitors = []

    saved_cfg = load_displays_config()
    vrr_mode = get_current_vrr_mode(saved_cfg.get("vrrMode", 0))

    monitors_out: list[dict[str, Any]] = []
    for mon in raw_monitors:
        if not isinstance(mon, dict):
            continue
        width = int(mon.get("width") or 0)
        height = int(mon.get("height") or 0)
        rate_val = round(float(mon.get("refreshRate") or 0.0), 2)
        hw_details = mon.get("hardwareDetails")
        vrr_capable = bool(hw_details.get("vrrCapable", False)) if isinstance(hw_details, dict) else False
        raw_avail = mon.get("availableModes")
        avail_list = [str(x) for x in raw_avail] if isinstance(raw_avail, list) else []
        resolutions, modes_by_res = parse_available_modes(avail_list, width, height, rate_val)

        monitors_out.append({
            "name": str(mon.get("name") or ""),
            "description": str(mon.get("description") or ""),
            "make": str(mon.get("make") or ""),
            "model": str(mon.get("model") or ""),
            "width": width,
            "height": height,
            "refreshRate": rate_val,
            "scale": round(float(mon.get("scale") or 1.0), 2),
            "transform": clamp_transform(mon.get("transform", 0)),
            "vrr": bool(mon.get("vrr", False)),
            "vrrCapable": vrr_capable,
            "disabled": bool(mon.get("disabled", False)),
            "focused": bool(mon.get("focused", False)),
            "x": int(mon.get("x") or 0),
            "y": int(mon.get("y") or 0),
            "aspectRatio": compute_aspect_ratio(width, height),
            "availableModes": avail_list,
            "resolutions": resolutions,
            "modesByResolution": modes_by_res,
        })

    installed = bool(shutil.which("hyprsunset"))
    running = is_hyprsunset_running() if installed else False
    kelvin = clamp_kelvin(saved_cfg.get("nightLightKelvin", DEFAULT_KELVIN))

    print(json.dumps({
        "ok": True,
        "monitors": monitors_out,
        "vrrMode": vrr_mode,
        "nightLight": {
            "enabled": running,
            "kelvin": kelvin,
            "installed": installed,
            "running": running,
        },
    }))
    return 0


def cmd_write_lua(args: list[str]) -> int:
    cfg = load_displays_config()
    if args:
        try:
            payload = read_json_arg(args[0])
        except (ValueError, json.JSONDecodeError) as exc:
            print(json.dumps({"ok": False, "error": str(exc)}))
            return 1
        if "monitors" in payload and isinstance(payload["monitors"], dict):
            cfg["monitors"] = payload["monitors"]
        if "vrrMode" in payload:
            cfg["vrrMode"] = clamp_vrr(payload["vrrMode"], cfg["vrrMode"])
        save_displays_config(cfg)

    path = write_monitors_lua_file(cfg)
    print(json.dumps({"ok": True, "path": str(path)}))
    return 0


def apply_hypr_live(monitor_name: str, mon_cfg: dict[str, Any], vrr_mode: int) -> tuple[bool, str]:
    if is_lua_session():
        mon_lua = build_monitor_lua_call(monitor_name, mon_cfg)
        vrr_lua = f"hl.config({{ misc = {{ vrr = {vrr_mode} }} }})"
        for expr in (mon_lua, vrr_lua):
            rc, out, err = run_cmd(["hyprctl", "eval", expr], timeout=4.0)
            if rc != 0:
                return False, err or out or f"hyprctl eval failed for {expr}"
            if out and out != "ok":
                return False, out
        return True, ""

    # Non-Lua fallback (hyprland.conf sessions only)
    if bool(mon_cfg.get("disabled", False)):
        mon_spec = f"{monitor_name},disable"
    else:
        mode = str(mon_cfg.get("mode") or "preferred").strip() or "preferred"
        pos = str(mon_cfg.get("position") or "auto").strip() or "auto"
        scale_str = format_scale_lua(format_scale(mon_cfg.get("scale", 1.0)))
        transform = clamp_transform(mon_cfg.get("transform", 0))
        mon_spec = f"{monitor_name},{mode},{pos},{scale_str},transform,{transform}"

    rc1, out1, err1 = run_cmd(["hyprctl", "keyword", "monitor", mon_spec], timeout=4.0)
    if rc1 != 0:
        return False, err1 or out1 or "hyprctl keyword monitor failed"
    rc2, out2, err2 = run_cmd(["hyprctl", "keyword", "misc:vrr", str(vrr_mode)], timeout=4.0)
    if rc2 != 0:
        return False, err2 or out2 or "hyprctl keyword misc:vrr failed"
    return True, ""


def cmd_apply(args: list[str]) -> int:
    preview = False
    positional: list[str] = []
    for arg in args:
        if arg == "--preview":
            preview = True
        else:
            positional.append(arg)

    try:
        payload = read_json_arg(positional[0] if positional else None)
    except (ValueError, json.JSONDecodeError) as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1

    monitor_name = str(payload.get("monitor") or "").strip()
    if not monitor_name or not MONITOR_NAME_RE.match(monitor_name):
        print(json.dumps({"ok": False, "error": "Invalid monitor name"}))
        return 1

    mode = str(payload.get("mode") or "preferred").strip() or "preferred"
    if mode != "preferred" and not MODE_RE.match(mode):
        print(json.dumps({"ok": False, "error": f"Invalid mode format: {mode}"}))
        return 1

    position = str(payload.get("position") or "auto").strip() or "auto"
    if not POSITION_RE.match(position):
        position = "auto"

    scale = format_scale(payload.get("scale", 1.0))
    transform = clamp_transform(payload.get("transform", 0))
    vrr_mode = clamp_vrr(payload.get("vrrMode", 0))
    disabled = bool(payload.get("disabled", False))

    mon_cfg: dict[str, Any] = {
        "mode": mode,
        "scale": scale,
        "transform": transform,
        "position": position,
        "vrr": vrr_mode,
        "disabled": disabled,
    }

    ok, err = apply_hypr_live(monitor_name, mon_cfg, vrr_mode)
    if not ok:
        print(json.dumps({
            "ok": False,
            "preview": preview,
            "monitor": monitor_name,
            "vrrMode": vrr_mode,
            "error": err,
        }))
        return 1

    if not preview:
        cfg = load_displays_config()
        monitors = cfg.setdefault("monitors", {})
        monitors[monitor_name] = mon_cfg
        cfg["vrrMode"] = vrr_mode
        save_displays_config(cfg)
        write_monitors_lua_file(cfg)

    print(json.dumps({
        "ok": True,
        "preview": preview,
        "monitor": monitor_name,
        "vrrMode": vrr_mode,
    }))
    return 0


def stop_hyprsunset() -> None:
    subprocess.run(["pkill", "-x", "hyprsunset"], capture_output=True, check=False)
    for _ in range(15):
        if not is_hyprsunset_running():
            return
        time.sleep(0.02)


def start_hyprsunset(kelvin: int) -> bool:
    try:
        proc = subprocess.Popen(
            ["hyprsunset", "-t", str(kelvin)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        return False
    time.sleep(0.08)
    return proc.poll() is None or is_hyprsunset_running()


def cmd_nightlight(args: list[str]) -> int:
    if not args or args[0] not in ("on", "off"):
        print(json.dumps({"ok": False, "error": "Usage: nightlight <on|off> [kelvin]"}))
        return 1

    action = args[0]
    cfg = load_displays_config()
    saved_kelvin = clamp_kelvin(cfg.get("nightLightKelvin", DEFAULT_KELVIN))
    kelvin = clamp_kelvin(args[1], saved_kelvin) if len(args) > 1 else saved_kelvin

    if not shutil.which("hyprsunset"):
        print(json.dumps({
            "ok": False,
            "installed": False,
            "enabled": False,
            "kelvin": kelvin,
            "error": "hyprsunset is not installed",
        }))
        return 1

    stop_hyprsunset()
    enabled = action == "on"
    running = False
    if enabled:
        running = start_hyprsunset(kelvin)

    cfg["nightLightEnabled"] = enabled
    cfg["nightLightKelvin"] = kelvin
    save_displays_config(cfg)

    print(json.dumps({
        "ok": True,
        "installed": True,
        "enabled": enabled,
        "kelvin": kelvin,
        "running": running,
    }))
    return 0


def cmd_restore() -> int:
    cfg = load_displays_config()
    enabled = bool(cfg.get("nightLightEnabled", False))
    kelvin = clamp_kelvin(cfg.get("nightLightKelvin", DEFAULT_KELVIN))
    if enabled and shutil.which("hyprsunset"):
        stop_hyprsunset()
        running = start_hyprsunset(kelvin)
        print(json.dumps({
            "ok": True,
            "restored": running,
            "kelvin": kelvin,
        }))
        return 0

    print(json.dumps({
        "ok": True,
        "restored": False,
    }))
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(json.dumps({"ok": False, "error": "Missing subcommand"}))
        return 1

    sub = argv[1]
    rest = argv[2:]
    if sub == "list":
        return cmd_list()
    if sub == "write-lua":
        return cmd_write_lua(rest)
    if sub == "apply":
        return cmd_apply(rest)
    if sub == "nightlight":
        return cmd_nightlight(rest)
    if sub == "restore":
        return cmd_restore()

    print(json.dumps({"ok": False, "error": f"Unknown subcommand: {sub}"}))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
