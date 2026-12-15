#!/usr/bin/env python3
"""Manage XKB keyboard layouts live in Hyprland and persist cleanly across reboots.

Subcommands:
    catalog                 Return system XKB layouts, variants, and toggle options JSON.
    status                  Return live Hyprland keyboard layout config and active keymap JSON.
    apply [json]            Apply layouts & toggle option live and persist to Hyprland drop-in.
                            Reads JSON payload from argv[2] or stdin.
    switch <index>          Switch active keyboard layout index immediately via hyprctl.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

XKB_RULES_CANDIDATES = [
    Path("/usr/share/X11/xkb/rules/evdev.lst"),
    Path("/usr/share/X11/xkb/rules/base.lst"),
    Path("/usr/share/xkeyboard-config-2/rules/evdev.lst"),
    Path("/usr/share/xkeyboard-config-2/rules/base.lst"),
]

# Curated common XKB switch shortcuts validated against the system XKB rules file.
CURATED_TOGGLE_OPTIONS: list[tuple[str, str]] = [
    ("", "None (Custom Bind)"),
    ("grp:alt_shift_toggle", "Alt + Shift"),
    ("grp:win_space_toggle", "Super + Space"),
    ("grp:alt_space_toggle", "Alt + Space"),
    ("grp:ctrl_shift_toggle", "Ctrl + Shift"),
    ("grp:ctrl_space_toggle", "Ctrl + Space"),
    ("grp:caps_toggle", "Caps Lock"),
    ("grp:shifts_toggle", "Both Shifts"),
    ("grp:alt_caps_toggle", "Alt + Caps Lock"),
    ("grp:lalt_lshift_toggle", "Left Alt + Left Shift"),
]

LAYOUT_CODE_RE = re.compile(r"^[A-Za-z0-9_+-]+$")
OPTION_CODE_RE = re.compile(r"^[A-Za-z0-9_:+/-]+$")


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


def hypr_config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    base = Path(xdg) if xdg else (Path.home() / ".config")
    return base / "hypr"


def detect_hypr_config_mode() -> str:
    """Return 'lua' if ~/.config/hypr/hyprland.lua exists, otherwise 'conf'."""
    cfg_dir = hypr_config_dir()
    if (cfg_dir / "hyprland.lua").is_file():
        return "lua"
    return "conf"


def lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "")
    )


def find_xkb_rules_file() -> Path | None:
    for candidate in XKB_RULES_CANDIDATES:
        if candidate.is_file():
            return candidate
    return None


def parse_xkb_catalog() -> dict[str, Any]:
    """Parse system XKB rules table into layouts, variants, and curated toggle options."""
    layouts_map: dict[str, str] = {}
    variants_map: dict[str, list[dict[str, str]]] = {}
    all_options: dict[str, str] = {}

    rules_path = find_xkb_rules_file()
    if rules_path is not None:
        section = ""
        try:
            text = rules_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            text = ""

        for raw_line in text.splitlines():
            stripped = raw_line.strip()
            if not stripped:
                continue
            if stripped.startswith("!"):
                section = stripped[1:].strip().lower()
                continue

            parts = stripped.split(None, 1)
            if len(parts) < 2:
                continue
            code, desc = parts[0].strip(), parts[1].strip()

            if section == "layout":
                if code and desc and code not in layouts_map:
                    layouts_map[code] = desc
            elif section == "variant":
                # Format: "<variant_code>  <layout_code>: <variant description>"
                if ":" not in desc:
                    continue
                layout_code, var_desc = desc.split(":", 1)
                layout_code = layout_code.strip()
                var_desc = var_desc.strip()
                if not layout_code or not code:
                    continue
                bucket = variants_map.setdefault(layout_code, [])
                if not any(v["code"] == code for v in bucket):
                    bucket.append({"code": code, "name": var_desc or code})
            elif section == "option":
                if code and code not in all_options:
                    all_options[code] = desc

    # Fallback to localectl if rules file wasn't found or produced nothing
    if not layouts_map:
        rc, out, _ = run_cmd(["localectl", "list-x11-keymap-layouts"], timeout=3.0)
        if rc == 0 and out:
            for line in out.splitlines():
                code = line.strip()
                if code:
                    layouts_map[code] = code.upper()

    if not layouts_map:
        layouts_map["us"] = "English (US)"

    layouts = sorted(
        [{"code": code, "name": name} for code, name in layouts_map.items()],
        key=lambda item: (item["name"].lower(), item["code"].lower()),
    )

    for layout_code, vlist in variants_map.items():
        vlist.sort(key=lambda item: (item["name"].lower(), item["code"].lower()))

    toggle_options: list[dict[str, str]] = []
    for opt_code, opt_label in CURATED_TOGGLE_OPTIONS:
        if opt_code == "" or not all_options or opt_code in all_options:
            toggle_options.append({"code": opt_code, "label": opt_label})

    return {
        "ok": True,
        "rulesFile": str(rules_path) if rules_path else "",
        "layouts": layouts,
        "variants": variants_map,
        "toggleOptions": toggle_options,
        "allOptions": all_options,
    }


def _clean_hypr_option_str(raw: Any) -> str:
    if raw is None:
        return ""
    text = str(raw).strip()
    if text == "[[EMPTY]]":
        return ""
    return text


def get_hypr_option(option_name: str) -> str:
    rc, out, _ = run_cmd(["hyprctl", "getoption", option_name, "-j"])
    if rc != 0 or not out:
        return ""
    try:
        parsed = json.loads(out)
        return _clean_hypr_option_str(parsed.get("str", ""))
    except json.JSONDecodeError:
        return ""


def get_hypr_keyboards() -> list[dict[str, Any]]:
    rc, out, _ = run_cmd(["hyprctl", "devices", "-j"])
    if rc != 0 or not out:
        return []
    try:
        parsed = json.loads(out)
        keyboards = parsed.get("keyboards", [])
        return keyboards if isinstance(keyboards, list) else []
    except json.JSONDecodeError:
        return []


def pick_main_keyboard(keyboards: list[dict[str, Any]]) -> dict[str, Any] | None:
    for kb in keyboards:
        if isinstance(kb, dict) and kb.get("main") is True:
            return kb
    for kb in keyboards:
        if isinstance(kb, dict) and str(kb.get("active_keymap", "")).strip():
            return kb
    return keyboards[0] if keyboards else None


def build_status(catalog: dict[str, Any] | None = None) -> dict[str, Any]:
    if catalog is None:
        catalog = parse_xkb_catalog()

    layout_names = {item["code"]: item["name"] for item in catalog["layouts"]}
    variants_map: dict[str, list[dict[str, str]]] = catalog["variants"]
    all_options: dict[str, str] = catalog.get("allOptions", {})

    raw_layout = get_hypr_option("input:kb_layout")
    raw_variant = get_hypr_option("input:kb_variant")
    raw_options = get_hypr_option("input:kb_options")

    keyboards = get_hypr_keyboards()
    main_kb = pick_main_keyboard(keyboards)

    # Fallback to main keyboard's reported layout/variant/options if hyprctl getoption was empty
    if not raw_layout and main_kb:
        raw_layout = _clean_hypr_option_str(main_kb.get("layout", ""))
        if not raw_variant:
            raw_variant = _clean_hypr_option_str(main_kb.get("variant", ""))
        if not raw_options:
            raw_options = _clean_hypr_option_str(main_kb.get("options", ""))

    layout_codes = [part.strip() for part in raw_layout.split(",") if part.strip()]
    if not layout_codes:
        layout_codes = ["us"]

    variant_codes = [part.strip() for part in raw_variant.split(",")] if raw_variant else []
    while len(variant_codes) < len(layout_codes):
        variant_codes.append("")
    variant_codes = variant_codes[: len(layout_codes)]

    configured: list[dict[str, str]] = []
    for code, variant in zip(layout_codes, variant_codes):
        label = layout_names.get(code, code.upper())
        variant_label = "Default"
        if variant:
            variant_label = variant
            for v_entry in variants_map.get(code, []):
                if v_entry["code"] == variant:
                    variant_label = v_entry["name"]
                    break
        configured.append(
            {
                "layout": code,
                "variant": variant,
                "label": label,
                "variantLabel": variant_label,
            }
        )

    option_tokens = [tok.strip() for tok in raw_options.split(",") if tok.strip()]
    toggle_option = ""
    other_options: list[str] = []
    for tok in option_tokens:
        if tok.startswith("grp:"):
            # Track the active group toggle option (if multiple, keep the last effective one)
            toggle_option = tok
        else:
            if tok not in other_options:
                other_options.append(tok)

    active_index = 0
    active_keymap = configured[0]["label"]
    main_kb_name = ""
    if main_kb:
        main_kb_name = str(main_kb.get("name", "")).strip()
        try:
            idx = int(main_kb.get("active_layout_index", 0))
            if 0 <= idx < len(configured):
                active_index = idx
        except (TypeError, ValueError):
            active_index = 0
        km = str(main_kb.get("active_keymap", "")).strip()
        if km:
            active_keymap = km

    toggle_label = ""
    for item in catalog["toggleOptions"]:
        if item["code"] == toggle_option:
            toggle_label = item["label"]
            break
    if not toggle_label and toggle_option:
        toggle_label = all_options.get(toggle_option, toggle_option)

    cfg_mode = detect_hypr_config_mode()
    cfg_dir = hypr_config_dir()
    drop_in_path = (
        cfg_dir / "reticle-keyboard.lua"
        if cfg_mode == "lua"
        else cfg_dir / "reticle-keyboard.conf"
    )

    return {
        "ok": True,
        "layouts": configured,
        "activeLayoutIndex": active_index,
        "activeKeymap": active_keymap,
        "mainKeyboard": main_kb_name,
        "toggleOption": toggle_option,
        "toggleOptionLabel": toggle_label,
        "otherOptions": other_options,
        "raw": {
            "kb_layout": ",".join(item["layout"] for item in configured),
            "kb_variant": ",".join(item["variant"] for item in configured),
            "kb_options": ",".join(other_options + ([toggle_option] if toggle_option else [])),
        },
        "configMode": cfg_mode,
        "configFile": str(drop_in_path),
    }


def atomic_write_text(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.with_suffix(path.suffix + ".tmp")
    tmp_path.write_text(content, encoding="utf-8")
    os.replace(tmp_path, path)


def persist_hyprland_config(kb_layout: str, kb_variant: str, kb_options: str) -> tuple[str, Path]:
    """Write dedicated Reticle keyboard drop-in and ensure main Hyprland config includes it."""
    cfg_dir = hypr_config_dir()
    mode = detect_hypr_config_mode()

    if mode == "lua":
        drop_in = cfg_dir / "reticle-keyboard.lua"
        main_cfg = cfg_dir / "hyprland.lua"
        drop_in_content = (
            "-- Managed by Reticle Settings — Language & Region\n"
            "hl.config({\n"
            "    input = {\n"
            f'        kb_layout = "{lua_escape(kb_layout)}",\n'
            f'        kb_variant = "{lua_escape(kb_variant)}",\n'
            f'        kb_options = "{lua_escape(kb_options)}",\n'
            "    },\n"
            "})\n"
        )
        atomic_write_text(drop_in, drop_in_content)

        if main_cfg.is_file():
            existing = main_cfg.read_text(encoding="utf-8", errors="replace")
            has_require = re.search(
                r"""(?m)^\s*require\s*\(\s*['"]reticle-keyboard['"]\s*\)""",
                existing,
            )
            if not has_require:
                prefix = "" if (not existing or existing.endswith("\n")) else "\n"
                addition = (
                    f"{prefix}\n"
                    "-- Reticle Settings managed keyboard layouts\n"
                    'require("reticle-keyboard")\n'
                )
                with main_cfg.open("a", encoding="utf-8") as fh:
                    fh.write(addition)
        return mode, drop_in

    # Legacy Hyprlang .conf fallback
    drop_in = cfg_dir / "reticle-keyboard.conf"
    main_cfg = cfg_dir / "hyprland.conf"
    drop_in_content = (
        "# Managed by Reticle Settings — Language & Region\n"
        "input {\n"
        f"    kb_layout = {kb_layout}\n"
        f"    kb_variant = {kb_variant}\n"
        f"    kb_options = {kb_options}\n"
        "}\n"
    )
    atomic_write_text(drop_in, drop_in_content)

    if main_cfg.is_file():
        existing = main_cfg.read_text(encoding="utf-8", errors="replace")
        has_source = re.search(
            r"(?m)^\s*source\s*=\s*.*reticle-keyboard\.conf\b",
            existing,
        )
        if not has_source:
            prefix = "" if (not existing or existing.endswith("\n")) else "\n"
            addition = (
                f"{prefix}\n"
                "# Reticle Settings managed keyboard layouts\n"
                "source = ~/.config/hypr/reticle-keyboard.conf\n"
            )
            with main_cfg.open("a", encoding="utf-8") as fh:
                fh.write(addition)
    return mode, drop_in


def apply_live_hyprland(kb_layout: str, kb_variant: str, kb_options: str) -> tuple[bool, str]:
    """Apply kb_layout/kb_variant/kb_options live via Hyprland IPC without restart."""
    mode = detect_hypr_config_mode()

    lua_expr = (
        "hl.config({ input = { "
        f'kb_layout = "{lua_escape(kb_layout)}", '
        f'kb_variant = "{lua_escape(kb_variant)}", '
        f'kb_options = "{lua_escape(kb_options)}" '
        "} })"
    )
    batch_expr = (
        f"keyword input:kb_layout {kb_layout}; "
        f"keyword input:kb_variant {kb_variant}; "
        f"keyword input:kb_options {kb_options}"
    )

    attempts = (
        [(["hyprctl", "eval", lua_expr], "eval"), (["hyprctl", "--batch", batch_expr], "batch")]
        if mode == "lua"
        else [(["hyprctl", "--batch", batch_expr], "batch"), (["hyprctl", "eval", lua_expr], "eval")]
    )

    last_error = ""
    for cmd, kind in attempts:
        rc, out, err = run_cmd(cmd, timeout=3.0)
        low_out = out.lower()
        if rc == 0 and "unknown request" not in low_out and "error" not in low_out:
            return True, ""
        last_error = f"hyprctl {kind} failed: {out or err or f'exit {rc}'}"

    return False, last_error or "Failed to apply keyboard layout in Hyprland"


def cmd_catalog() -> int:
    catalog = parse_xkb_catalog()
    output = {
        "ok": True,
        "rulesFile": catalog["rulesFile"],
        "layouts": catalog["layouts"],
        "variants": catalog["variants"],
        "toggleOptions": catalog["toggleOptions"],
    }
    print(json.dumps(output, ensure_ascii=False))
    return 0


def cmd_status() -> int:
    print(json.dumps(build_status(), ensure_ascii=False))
    return 0


def cmd_apply(raw_arg: str | None) -> int:
    raw_payload = raw_arg
    if raw_payload is None:
        raw_payload = sys.stdin.read()

    raw_payload = (raw_payload or "").strip()
    if not raw_payload:
        print(json.dumps({"ok": False, "error": "Missing JSON payload for apply"}))
        return 1

    try:
        payload = json.loads(raw_payload)
    except json.JSONDecodeError as exc:
        print(json.dumps({"ok": False, "error": f"Invalid JSON payload: {exc}"}))
        return 1

    if not isinstance(payload, dict):
        print(json.dumps({"ok": False, "error": "Apply payload must be a JSON object"}))
        return 1

    raw_items = payload.get("layouts")
    if not isinstance(raw_items, list) or len(raw_items) == 0:
        print(json.dumps({"ok": False, "error": "At least one keyboard layout is required"}))
        return 1

    cleaned_items: list[dict[str, str]] = []
    for entry in raw_items:
        if not isinstance(entry, dict):
            continue
        code = str(entry.get("layout", "")).strip()
        variant = str(entry.get("variant", "")).strip()
        if not code or not LAYOUT_CODE_RE.match(code):
            print(json.dumps({"ok": False, "error": f"Invalid layout code: {code!r}"}))
            return 1
        if variant and not LAYOUT_CODE_RE.match(variant):
            print(json.dumps({"ok": False, "error": f"Invalid variant code: {variant!r}"}))
            return 1
        cleaned_items.append({"layout": code, "variant": variant})

    if not cleaned_items:
        print(json.dumps({"ok": False, "error": "At least one keyboard layout is required"}))
        return 1

    # Always read current non-grp:* options from live Hyprland so external user options are never lost
    live_raw_options = get_hypr_option("input:kb_options")
    live_other_options = [
        tok.strip()
        for tok in live_raw_options.split(",")
        if tok.strip() and not tok.strip().startswith("grp:")
    ]

    # Merge any explicitly passed non-grp:* options with live ones while preserving order
    merged_other: list[str] = []
    passed_other = payload.get("otherOptions")
    source_other = passed_other if isinstance(passed_other, list) and live_other_options == [] else live_other_options
    if isinstance(passed_other, list):
        for opt in live_other_options + [str(o).strip() for o in passed_other]:
            if opt and not opt.startswith("grp:") and OPTION_CODE_RE.match(opt) and opt not in merged_other:
                merged_other.append(opt)
    else:
        for opt in source_other:
            if opt and not opt.startswith("grp:") and OPTION_CODE_RE.match(opt) and opt not in merged_other:
                merged_other.append(opt)

    toggle_option = str(payload.get("toggleOption", "")).strip()
    if toggle_option and (not toggle_option.startswith("grp:") or not OPTION_CODE_RE.match(toggle_option)):
        print(json.dumps({"ok": False, "error": f"Invalid toggle option: {toggle_option!r}"}))
        return 1

    kb_layout = ",".join(item["layout"] for item in cleaned_items)
    # Strict positional alignment: empty string for Default variants (e.g., ",extended" for "us,gr")
    if any(item["variant"] for item in cleaned_items):
        kb_variant = ",".join(item["variant"] for item in cleaned_items)
    elif len(cleaned_items) > 1:
        kb_variant = ",".join("" for _ in cleaned_items)
    else:
        kb_variant = ""

    final_options = list(merged_other)
    if toggle_option:
        final_options.append(toggle_option)
    kb_options = ",".join(final_options)

    live_ok, live_err = apply_live_hyprland(kb_layout, kb_variant, kb_options)
    if not live_ok:
        print(json.dumps({"ok": False, "error": live_err}))
        return 1

    try:
        mode, drop_in_path = persist_hyprland_config(kb_layout, kb_variant, kb_options)
    except OSError as exc:
        print(
            json.dumps(
                {
                    "ok": False,
                    "error": f"Applied live, but failed to persist config: {exc}",
                }
            )
        )
        return 1

    status = build_status()
    status["persisted"] = True
    status["configMode"] = mode
    status["configFile"] = str(drop_in_path)
    print(json.dumps(status, ensure_ascii=False))
    return 0


def cmd_switch(raw_index: str) -> int:
    try:
        index = int(str(raw_index).strip())
    except ValueError:
        print(json.dumps({"ok": False, "error": f"Invalid layout index: {raw_index!r}"}))
        return 1

    if index < 0:
        print(json.dumps({"ok": False, "error": "Layout index must be non-negative"}))
        return 1

    rc, out, err = run_cmd(["hyprctl", "switchxkblayout", "current", str(index)])
    switched = rc == 0 and "ok" in out.lower()

    if not switched:
        keyboards = get_hypr_keyboards()
        targets = [
            str(kb.get("name", "")).strip()
            for kb in keyboards
            if isinstance(kb, dict) and kb.get("main") is True and str(kb.get("name", "")).strip()
        ]
        if not targets:
            targets = ["all"]
        for name in targets:
            rc2, out2, err2 = run_cmd(["hyprctl", "switchxkblayout", name, str(index)])
            if rc2 == 0 and "ok" in out2.lower():
                switched = True
            else:
                err = err2 or out2 or err

    if not switched:
        print(json.dumps({"ok": False, "error": f"Failed to switch keyboard layout: {err or out}"}))
        return 1

    status = build_status()
    print(json.dumps(status, ensure_ascii=False))
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(
            json.dumps(
                {
                    "ok": False,
                    "error": "Usage: keyboard_layouts.py <catalog|status|apply|switch> [args]",
                }
            )
        )
        return 1

    subcmd = argv[1].strip().lower()
    if subcmd == "catalog":
        return cmd_catalog()
    if subcmd == "status":
        return cmd_status()
    if subcmd == "apply":
        return cmd_apply(argv[2] if len(argv) >= 3 else None)
    if subcmd == "switch":
        if len(argv) < 3:
            print(json.dumps({"ok": False, "error": "Usage: keyboard_layouts.py switch <index>"}))
            return 1
        return cmd_switch(argv[2])

    print(json.dumps({"ok": False, "error": f"Unknown subcommand: {subcmd}"}))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
