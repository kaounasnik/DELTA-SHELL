#!/usr/bin/env python3
"""Reticle Shell — Hyprland 0.57.2+ Input & Pointer Manager.

Subcommands:
  status
  write-lua [json|-]
  apply [json|-]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

DEFAULT_INPUT_CONFIG: dict[str, Any] = {
    "naturalScroll": True,
    "tapToClick": True,
    "disableWhileTyping": True,
    "touchpadSensitivity": 0.0,
    "touchpadScrollFactor": 1.0,
    "swipe3FingerWorkspace": True,
    "mouseSensitivity": 0.0,
    "accelProfile": "flat",
    "leftHanded": False,
    "middleClickPaste": False,
    "kbLayout": "us,gr",
    "kbSwitchShortcut": "grp:alt_shift_toggle",
    "capsLockBehavior": "default",
    "repeatRate": 25,
    "repeatDelay": 600,
    "numlockByDefault": False,
}

CAPS_BEHAVIOR_TO_OPTION: dict[str, str] = {
    "default": "",
    "escape": "caps:escape",
    "ctrl": "caps:ctrl_modifier",
    "swap_esc": "caps:swapescape",
}

OPTION_TO_CAPS_BEHAVIOR: dict[str, str] = {
    v: k for k, v in CAPS_BEHAVIOR_TO_OPTION.items() if v
}

VALID_ACCEL_PROFILES = ("adaptive", "flat")
VALID_CAPS_BEHAVIORS = ("default", "escape", "ctrl", "swap_esc")
FORBIDDEN_SHORTCUT = "grp:win_space_toggle"
SAFE_XKB_TOKEN_RE = re.compile(r"^[A-Za-z0-9_:\-]+$")
SAFE_KB_LAYOUT_RE = re.compile(r"^[A-Za-z0-9_,\-]+$")


def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return Path(os.path.expanduser(xdg))
    return Path.home() / ".config"


def settings_json_path() -> Path:
    return config_base_dir() / "reticle" / "settings.json"


def hypr_config_dir() -> Path:
    return config_base_dir() / "hypr"


def hyprland_lua_path() -> Path:
    return hypr_config_dir() / "hyprland.lua"


def reticle_input_lua_path() -> Path:
    return hypr_config_dir() / "reticle-input.lua"


def _atomic_write_text(target: Path, content: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{target.name}.",
        suffix=".tmp",
        dir=str(target.parent),
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(content)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _run_hyprctl(args: list[str], timeout: float = 3.0) -> tuple[int, str, str]:
    if not shutil.which("hyprctl"):
        return 127, "", "hyprctl not found"
    try:
        proc = subprocess.run(
            ["hyprctl", *args],
            capture_output=True,
            text=True,
            timeout=timeout,
        )
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except Exception as exc:
        return 1, "", str(exc)


def _query_devices() -> dict[str, Any]:
    rc, out, _ = _run_hyprctl(["devices", "-j"])
    if rc != 0 or not out:
        return {}
    try:
        parsed = json.loads(out)
        return parsed if isinstance(parsed, dict) else {}
    except json.JSONDecodeError:
        return {}


def _detect_internal_panel() -> str:
    rc, out, _ = _run_hyprctl(["monitors", "all", "-j"])
    if rc == 0 and out:
        try:
            mons = json.loads(out)
            if isinstance(mons, list):
                for m in mons:
                    if isinstance(m, dict):
                        name = str(m.get("name", "")).strip()
                        if name.startswith("eDP"):
                            return name
        except json.JSONDecodeError:
            pass
    return "eDP-1"


def _extract_device_info(devices: dict[str, Any]) -> dict[str, Any]:
    mice_raw = devices.get("mice", [])
    touchpads: list[str] = []
    mice: list[str] = []
    tablets: list[str] = []
    first_tp_speed: float | None = None

    if isinstance(mice_raw, list):
        for entry in mice_raw:
            if not isinstance(entry, dict):
                continue
            name = str(entry.get("name", "")).strip()
            if not name:
                continue
            if "touchpad" in name.lower():
                if name not in touchpads:
                    touchpads.append(name)
                if first_tp_speed is None and isinstance(entry.get("defaultSpeed"), (int, float)):
                    first_tp_speed = float(entry["defaultSpeed"])
            else:
                if name not in mice:
                    mice.append(name)

    tablets_raw = devices.get("tablets", [])
    if isinstance(tablets_raw, list):
        for entry in tablets_raw:
            if not isinstance(entry, dict):
                continue
            name = str(entry.get("name", "")).strip()
            if name and name not in tablets:
                tablets.append(name)

    keyboards_raw = devices.get("keyboards", [])
    main_kb: dict[str, Any] = {}
    if isinstance(keyboards_raw, list):
        for kb in keyboards_raw:
            if isinstance(kb, dict) and kb.get("main") is True:
                main_kb = kb
                break
        if not main_kb:
            for kb in keyboards_raw:
                if isinstance(kb, dict):
                    main_kb = kb
                    break

    return {
        "hasTouchpad": len(touchpads) > 0,
        "touchpads": touchpads,
        "mice": mice,
        "tablets": tablets,
        "internalPanel": _detect_internal_panel(),
        "firstTouchpadSpeed": first_tp_speed,
        "activeLayout": str(main_kb.get("layout", "")).strip(),
        "activeKeymap": str(main_kb.get("active_keymap", "")).strip(),
    }


def _query_hypr_option(option_name: str) -> dict[str, Any] | None:
    rc, out, _ = _run_hyprctl(["getoption", option_name, "-j"])
    if rc != 0 or not out:
        return None
    try:
        parsed = json.loads(out)
        return parsed if isinstance(parsed, dict) else None
    except json.JSONDecodeError:
        return None


def _parse_kb_options(raw_opts: str) -> tuple[str | None, str | None, list[str]]:
    """Split an XKB options string into (grp_token, caps_token, unrelated_tokens)."""
    grp_token: str | None = None
    caps_token: str | None = None
    extra_tokens: list[str] = []
    seen_extra: set[str] = set()

    for part in (raw_opts or "").split(","):
        tok = part.strip()
        if not tok:
            continue
        if tok.startswith("grp:"):
            if tok == FORBIDDEN_SHORTCUT:
                if grp_token is None:
                    grp_token = DEFAULT_INPUT_CONFIG["kbSwitchShortcut"]
            elif grp_token is None and SAFE_XKB_TOKEN_RE.match(tok):
                grp_token = tok
        elif tok.startswith("caps:"):
            if tok in OPTION_TO_CAPS_BEHAVIOR and caps_token is None:
                caps_token = OPTION_TO_CAPS_BEHAVIOR[tok]
            elif caps_token is None and tok not in OPTION_TO_CAPS_BEHAVIOR:
                if SAFE_XKB_TOKEN_RE.match(tok) and tok not in seen_extra:
                    seen_extra.add(tok)
                    extra_tokens.append(tok)
        else:
            if SAFE_XKB_TOKEN_RE.match(tok) and tok not in seen_extra:
                seen_extra.add(tok)
                extra_tokens.append(tok)

    return grp_token, caps_token, extra_tokens


def _bootstrap_from_live_hyprland(dev_info: dict[str, Any]) -> dict[str, Any]:
    cfg = dict(DEFAULT_INPUT_CONFIG)

    opt_bool_map = {
        "input:touchpad:natural_scroll": "naturalScroll",
        "input:touchpad:tap_to_click": "tapToClick",
        "input:touchpad:disable_while_typing": "disableWhileTyping",
        "input:left_handed": "leftHanded",
        "misc:middle_click_paste": "middleClickPaste",
        "input:numlock_by_default": "numlockByDefault",
    }
    for opt_name, key in opt_bool_map.items():
        data = _query_hypr_option(opt_name)
        if data is not None and "bool" in data:
            cfg[key] = bool(data["bool"])

    tp_scroll = _query_hypr_option("input:touchpad:scroll_factor")
    if tp_scroll is not None and isinstance(tp_scroll.get("float"), (int, float)):
        cfg["touchpadScrollFactor"] = float(tp_scroll["float"])

    if isinstance(dev_info.get("firstTouchpadSpeed"), (int, float)):
        cfg["touchpadSensitivity"] = float(dev_info["firstTouchpadSpeed"])

    mouse_sens = _query_hypr_option("input:sensitivity")
    if mouse_sens is not None and isinstance(mouse_sens.get("float"), (int, float)):
        cfg["mouseSensitivity"] = float(mouse_sens["float"])

    accel = _query_hypr_option("input:accel_profile")
    if accel is not None and isinstance(accel.get("str"), str):
        val = accel["str"].strip().lower()
        if val in VALID_ACCEL_PROFILES:
            cfg["accelProfile"] = val

    rate = _query_hypr_option("input:repeat_rate")
    if rate is not None and isinstance(rate.get("int"), int):
        cfg["repeatRate"] = rate["int"]

    delay = _query_hypr_option("input:repeat_delay")
    if delay is not None and isinstance(delay.get("int"), int):
        cfg["repeatDelay"] = delay["int"]

    kb_layout = _query_hypr_option("input:kb_layout")
    if kb_layout is not None and isinstance(kb_layout.get("str"), str) and kb_layout["str"].strip():
        cfg["kbLayout"] = kb_layout["str"].strip()
    elif dev_info.get("activeLayout"):
        cfg["kbLayout"] = str(dev_info["activeLayout"])

    kb_opts = _query_hypr_option("input:kb_options")
    if kb_opts is not None and isinstance(kb_opts.get("str"), str):
        raw_str = kb_opts["str"].strip()
        grp_tok, caps_tok, _ = _parse_kb_options(raw_str)
        if grp_tok is not None:
            cfg["kbSwitchShortcut"] = grp_tok
        elif kb_opts.get("set") is True and raw_str == "":
            cfg["kbSwitchShortcut"] = ""
        if caps_tok is not None:
            cfg["capsLockBehavior"] = caps_tok

    return validate_input_config(cfg)


def _as_bool(value: Any, default: bool) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, (int, float)):
        return bool(value)
    if isinstance(value, str):
        low = value.strip().lower()
        if low in {"true", "1", "yes", "on"}:
            return True
        if low in {"false", "0", "no", "off"}:
            return False
    return default


def _as_float(value: Any, default: float, min_val: float, max_val: float, decimals: int = 2) -> float:
    try:
        num = float(value)
    except (TypeError, ValueError):
        num = default
    if num != num:  # NaN guard
        num = default
    clamped = max(min_val, min(max_val, num))
    return round(clamped, decimals)


def _as_int(value: Any, default: int, min_val: int, max_val: int) -> int:
    try:
        num = int(round(float(value)))
    except (TypeError, ValueError):
        num = default
    return max(min_val, min(max_val, num))


def _sanitize_kb_layout(value: Any, default: str = "us,gr") -> str:
    if not isinstance(value, str):
        return default
    parts = [p.strip() for p in value.split(",") if p.strip()]
    cleaned = ",".join(parts)
    if not cleaned or not SAFE_KB_LAYOUT_RE.match(cleaned):
        return default
    return cleaned


def _sanitize_kb_shortcut(value: Any, default: str = "grp:alt_shift_toggle") -> str:
    if not isinstance(value, str):
        return default
    cleaned = value.strip()
    if cleaned == "":
        return ""
    if cleaned == FORBIDDEN_SHORTCUT:
        return "grp:alt_shift_toggle"
    if not SAFE_XKB_TOKEN_RE.match(cleaned) or not cleaned.startswith("grp:"):
        return default
    return cleaned


def validate_input_config(raw: dict[str, Any] | None, base: dict[str, Any] | None = None) -> dict[str, Any]:
    seed = dict(DEFAULT_INPUT_CONFIG)
    if isinstance(base, dict):
        seed.update(base)
    if isinstance(raw, dict):
        seed.update(raw)

    accel = str(seed.get("accelProfile", DEFAULT_INPUT_CONFIG["accelProfile"])).strip().lower()
    if accel not in VALID_ACCEL_PROFILES:
        accel = str(DEFAULT_INPUT_CONFIG["accelProfile"])

    caps = str(seed.get("capsLockBehavior", DEFAULT_INPUT_CONFIG["capsLockBehavior"])).strip().lower()
    if caps not in VALID_CAPS_BEHAVIORS:
        caps = str(DEFAULT_INPUT_CONFIG["capsLockBehavior"])

    return {
        "naturalScroll": _as_bool(seed.get("naturalScroll"), True),
        "tapToClick": _as_bool(seed.get("tapToClick"), True),
        "disableWhileTyping": _as_bool(seed.get("disableWhileTyping"), True),
        "touchpadSensitivity": _as_float(seed.get("touchpadSensitivity"), 0.0, -1.0, 1.0, 2),
        "touchpadScrollFactor": _as_float(seed.get("touchpadScrollFactor"), 1.0, 0.3, 2.0, 2),
        "swipe3FingerWorkspace": _as_bool(seed.get("swipe3FingerWorkspace"), True),
        "mouseSensitivity": _as_float(seed.get("mouseSensitivity"), 0.0, -1.0, 1.0, 2),
        "accelProfile": accel,
        "leftHanded": _as_bool(seed.get("leftHanded"), False),
        "middleClickPaste": _as_bool(seed.get("middleClickPaste"), False),
        "kbLayout": _sanitize_kb_layout(seed.get("kbLayout"), "us,gr"),
        "kbSwitchShortcut": _sanitize_kb_shortcut(seed.get("kbSwitchShortcut"), "grp:alt_shift_toggle"),
        "capsLockBehavior": caps,
        "repeatRate": _as_int(seed.get("repeatRate"), 25, 15, 60),
        "repeatDelay": _as_int(seed.get("repeatDelay"), 600, 150, 600),
        "numlockByDefault": _as_bool(seed.get("numlockByDefault"), False),
    }


def load_settings_doc() -> dict[str, Any]:
    path = settings_json_path()
    if not path.is_file():
        return {}
    try:
        raw = path.read_text(encoding="utf-8")
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def resolve_current_input_config(dev_info: dict[str, Any]) -> tuple[dict[str, Any], dict[str, Any], bool]:
    """Return (full_settings_doc, validated_input_cfg, had_input_section)."""
    doc = load_settings_doc()
    existing = doc.get("input")
    if isinstance(existing, dict):
        return doc, validate_input_config(existing), True
    bootstrapped = _bootstrap_from_live_hyprland(dev_info)
    return doc, bootstrapped, False


def compose_kb_options(cfg: dict[str, Any]) -> str:
    tokens: list[str] = []
    shortcut = _sanitize_kb_shortcut(cfg.get("kbSwitchShortcut"), "grp:alt_shift_toggle")
    if shortcut:
        tokens.append(shortcut)

    caps_opt = CAPS_BEHAVIOR_TO_OPTION.get(str(cfg.get("capsLockBehavior", "default")), "")
    if caps_opt:
        tokens.append(caps_opt)

    live_opts = _query_hypr_option("input:kb_options")
    if live_opts is not None and isinstance(live_opts.get("str"), str):
        _, _, extra_tokens = _parse_kb_options(live_opts["str"])
        for tok in extra_tokens:
            if tok not in tokens:
                tokens.append(tok)

    return ",".join(tokens)


def _lua_str(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )
    return f'"{escaped}"'


def _lua_bool(value: bool) -> str:
    return "true" if value else "false"


def _lua_float(value: float) -> str:
    txt = f"{value:.2f}".rstrip("0").rstrip(".")
    if "." not in txt:
        txt += ".0"
    if txt == "-0.0":
        txt = "0.0"
    return txt


def build_hl_config_expr(cfg: dict[str, Any], kb_options: str, multiline: bool = True) -> str:
    if multiline:
        return (
            "hl.config({\n"
            "    input = {\n"
            f"        kb_layout = {_lua_str(cfg['kbLayout'])},\n"
            f"        kb_options = {_lua_str(kb_options)},\n"
            f"        repeat_rate = {cfg['repeatRate']},\n"
            f"        repeat_delay = {cfg['repeatDelay']},\n"
            f"        numlock_by_default = {_lua_bool(cfg['numlockByDefault'])},\n"
            f"        sensitivity = {_lua_float(cfg['mouseSensitivity'])},\n"
            f"        accel_profile = {_lua_str(cfg['accelProfile'])},\n"
            f"        left_handed = {_lua_bool(cfg['leftHanded'])},\n"
            "        touchpad = {\n"
            f"            natural_scroll = {_lua_bool(cfg['naturalScroll'])},\n"
            f"            tap_to_click = {_lua_bool(cfg['tapToClick'])},\n"
            f"            disable_while_typing = {_lua_bool(cfg['disableWhileTyping'])},\n"
            f"            scroll_factor = {_lua_float(cfg['touchpadScrollFactor'])},\n"
            "        },\n"
            "    },\n"
            "    misc = {\n"
            f"        middle_click_paste = {_lua_bool(cfg['middleClickPaste'])},\n"
            "    },\n"
            "})"
        )
    return (
        "hl.config({ "
        "input = { "
        f"kb_layout = {_lua_str(cfg['kbLayout'])}, "
        f"kb_options = {_lua_str(kb_options)}, "
        f"repeat_rate = {cfg['repeatRate']}, "
        f"repeat_delay = {cfg['repeatDelay']}, "
        f"numlock_by_default = {_lua_bool(cfg['numlockByDefault'])}, "
        f"sensitivity = {_lua_float(cfg['mouseSensitivity'])}, "
        f"accel_profile = {_lua_str(cfg['accelProfile'])}, "
        f"left_handed = {_lua_bool(cfg['leftHanded'])}, "
        "touchpad = { "
        f"natural_scroll = {_lua_bool(cfg['naturalScroll'])}, "
        f"tap_to_click = {_lua_bool(cfg['tapToClick'])}, "
        f"disable_while_typing = {_lua_bool(cfg['disableWhileTyping'])}, "
        f"scroll_factor = {_lua_float(cfg['touchpadScrollFactor'])}"
        " } }, "
        "misc = { "
        f"middle_click_paste = {_lua_bool(cfg['middleClickPaste'])}"
        " } })"
    )


def render_reticle_input_lua(
    cfg: dict[str, Any],
    kb_options: str,
    touchpads: list[str],
    tablets: list[str] | None = None,
    stylus_map_internal: bool = True,
    stylus_left_handed: bool = False,
    internal_panel: str = "eDP-1",
    preserve_gesture: bool = False,
) -> str:
    lines: list[str] = [
        "-- Managed by Reticle Settings — Input & Pointer",
        "-- Do not edit manually; changes are overwritten by input_manager.py.",
        "",
        build_hl_config_expr(cfg, kb_options, multiline=True),
    ]
    for tp in touchpads:
        lines.append("")
        lines.append(
            f"hl.device({{ name = {_lua_str(tp)}, sensitivity = {_lua_float(cfg['touchpadSensitivity'])} }})"
        )
    for tb in (tablets or []):
        lines.append("")
        fields = [f"name = {_lua_str(tb)}"]
        if stylus_map_internal and internal_panel:
            fields.append(f"output = {_lua_str(internal_panel)}")
        fields.append(f"left_handed = {_lua_bool(stylus_left_handed)}")
        lines.append(f"hl.device({{ {', '.join(fields)} }})")
    if cfg["swipe3FingerWorkspace"] or preserve_gesture:
        lines.append("")
        lines.append('hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })')
    lines.append('hl.gesture({ fingers = 3, direction = "up", action = "fullscreen" })')
    lines.append('hl.gesture({ fingers = 3, direction = "down", action = "float" })')
    lines.append('hl.gesture({ fingers = 4, direction = "left", action = { finish = function() hl.dispatch(hl.dsp.window.move({ workspace = "r+1" })) end } })')
    lines.append('hl.gesture({ fingers = 4, direction = "right", action = { finish = function() hl.dispatch(hl.dsp.window.move({ workspace = "r-1" })) end } })')
    lines.append('hl.gesture({ fingers = 4, direction = "up", action = "special", workspace_name = "magic" })')
    lines.append('hl.gesture({ fingers = 4, direction = "down", action = "close" })')
    lines.append("")
    return "\n".join(lines)


def _parse_json_payload(raw_arg: str | None) -> dict[str, Any] | None:
    if raw_arg is None:
        return None
    text = sys.stdin.read() if raw_arg == "-" else raw_arg
    text = text.strip()
    if not text:
        return None
    parsed = json.loads(text)
    if not isinstance(parsed, dict):
        raise ValueError("JSON payload must be an object")
    return parsed


def perform_write_lua(payload: dict[str, Any] | None, dev_info: dict[str, Any]) -> tuple[dict[str, Any], str]:
    doc, current_cfg, _ = resolve_current_input_config(dev_info)
    cfg = validate_input_config(payload, base=current_cfg)

    if payload is not None or "input" not in doc or not isinstance(doc.get("input"), dict):
        doc["input"] = cfg
        _atomic_write_text(settings_json_path(), json.dumps(doc, indent=4, sort_keys=False) + "\n")

    stylus_map_internal = bool(doc.get("stylusMapToInternal", True))
    stylus_left_handed = bool(doc.get("stylusLeftHanded", False))
    preserve_gesture = False
    if payload is None and reticle_input_lua_path().is_file():
        try:
            existing_lua = reticle_input_lua_path().read_text(encoding="utf-8", errors="replace")
            if "hl.gesture(" in existing_lua:
                preserve_gesture = True
        except OSError:
            pass

    kb_options = compose_kb_options(cfg)
    lua_content = render_reticle_input_lua(
        cfg,
        kb_options,
        dev_info.get("touchpads", []),
        tablets=dev_info.get("tablets", []),
        stylus_map_internal=stylus_map_internal,
        stylus_left_handed=stylus_left_handed,
        internal_panel=str(dev_info.get("internalPanel") or "eDP-1"),
        preserve_gesture=preserve_gesture,
    )
    _atomic_write_text(reticle_input_lua_path(), lua_content)
    return cfg, kb_options


def _apply_live_keyword_fallback(cfg: dict[str, Any], kb_options: str, touchpads: list[str]) -> None:
    pairs = [
        ("input:kb_layout", cfg["kbLayout"]),
        ("input:kb_options", kb_options),
        ("input:repeat_rate", str(cfg["repeatRate"])),
        ("input:repeat_delay", str(cfg["repeatDelay"])),
        ("input:numlock_by_default", _lua_bool(cfg["numlockByDefault"])),
        ("input:sensitivity", _lua_float(cfg["mouseSensitivity"])),
        ("input:accel_profile", cfg["accelProfile"]),
        ("input:left_handed", _lua_bool(cfg["leftHanded"])),
        ("input:touchpad:natural_scroll", _lua_bool(cfg["naturalScroll"])),
        ("input:touchpad:tap-to-click", _lua_bool(cfg["tapToClick"])),
        ("input:touchpad:disable_while_typing", _lua_bool(cfg["disableWhileTyping"])),
        ("input:touchpad:scroll_factor", _lua_float(cfg["touchpadScrollFactor"])),
        ("misc:middle_click_paste", _lua_bool(cfg["middleClickPaste"])),
    ]
    for key, val in pairs:
        _run_hyprctl(["keyword", key, val])
    for tp in touchpads:
        _run_hyprctl(["keyword", f"device[{tp}]:sensitivity", _lua_float(cfg["touchpadSensitivity"])])


def cmd_status() -> dict[str, Any]:
    devices = _query_devices()
    dev_info = _extract_device_info(devices)
    _, cfg, _ = resolve_current_input_config(dev_info)
    return {
        "ok": True,
        "hasTouchpad": dev_info["hasTouchpad"],
        "touchpads": dev_info["touchpads"],
        "mice": dev_info["mice"],
        "activeLayout": dev_info["activeLayout"] or cfg["kbLayout"],
        "activeKeymap": dev_info["activeKeymap"],
        "config": cfg,
    }


def cmd_write_lua(raw_json: str | None) -> dict[str, Any]:
    payload = _parse_json_payload(raw_json)
    devices = _query_devices()
    dev_info = _extract_device_info(devices)
    cfg, kb_options = perform_write_lua(payload, dev_info)
    return {
        "ok": True,
        "written": True,
        "luaPath": str(reticle_input_lua_path()),
        "kbOptions": kb_options,
        "hasTouchpad": dev_info["hasTouchpad"],
        "touchpads": dev_info["touchpads"],
        "config": cfg,
    }


def cmd_apply(raw_json: str | None) -> dict[str, Any]:
    payload = _parse_json_payload(raw_json)
    devices = _query_devices()
    dev_info = _extract_device_info(devices)

    _, prev_cfg, _ = resolve_current_input_config(dev_info)
    prev_swipe = bool(prev_cfg.get("swipe3FingerWorkspace", False))

    cfg, kb_options = perform_write_lua(payload, dev_info)
    touchpads: list[str] = dev_info["touchpads"]
    tablets: list[str] = dev_info.get("tablets", [])
    internal_panel: str = str(dev_info.get("internalPanel") or "eDP-1")
    doc_after = load_settings_doc()
    stylus_map_internal = bool(doc_after.get("stylusMapToInternal", True))
    stylus_left_handed = bool(doc_after.get("stylusLeftHanded", False))
    swipe_changed = bool(cfg["swipe3FingerWorkspace"]) != prev_swipe
    reloaded = False

    if hyprland_lua_path().is_file():
        config_expr = build_hl_config_expr(cfg, kb_options, multiline=False)
        _run_hyprctl(["eval", config_expr])
        for tp in touchpads:
            tp_expr = (
                f"hl.device({{ name = {_lua_str(tp)}, "
                f"sensitivity = {_lua_float(cfg['touchpadSensitivity'])} }})"
            )
            _run_hyprctl(["eval", tp_expr])
        for tb in tablets:
            tb_fields = [f"name = {_lua_str(tb)}"]
            if stylus_map_internal and internal_panel:
                tb_fields.append(f"output = {_lua_str(internal_panel)}")
            else:
                tb_fields.append('output = ""')
            tb_fields.append(f"left_handed = {_lua_bool(stylus_left_handed)}")
            _run_hyprctl(["eval", f"hl.device({{ {', '.join(tb_fields)} }})"])
        if swipe_changed:
            rc, _, _ = _run_hyprctl(["reload"], timeout=5.0)
            reloaded = rc == 0
    else:
        _apply_live_keyword_fallback(cfg, kb_options, touchpads)

    refreshed_info = _extract_device_info(_query_devices())
    return {
        "ok": True,
        "applied": True,
        "reloaded": reloaded,
        "hasTouchpad": refreshed_info["hasTouchpad"] or dev_info["hasTouchpad"],
        "activeLayout": refreshed_info["activeLayout"] or cfg["kbLayout"],
        "activeKeymap": refreshed_info["activeKeymap"] or dev_info["activeKeymap"],
        "config": cfg,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Reticle Input & Pointer Manager")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("status", help="Query input devices and current settings")

    p_write = sub.add_parser("write-lua", help="Write settings.json[input] and reticle-input.lua")
    p_write.add_argument("json", nargs="?", default=None, help="Optional JSON object or '-' for stdin")

    p_apply = sub.add_parser("apply", help="Write config and apply live via Hyprland")
    p_apply.add_argument("json", nargs="?", default=None, help="Optional JSON object or '-' for stdin")

    args = parser.parse_args(argv)
    try:
        if args.command == "status":
            result = cmd_status()
        elif args.command == "write-lua":
            result = cmd_write_lua(args.json)
        elif args.command == "apply":
            result = cmd_apply(args.json)
        else:
            raise ValueError(f"Unknown command: {args.command}")
        print(json.dumps(result))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
