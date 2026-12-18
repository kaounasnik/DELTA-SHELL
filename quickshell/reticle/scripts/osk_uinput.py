#!/usr/bin/env python3
"""Reticle Shell — Virtual Keyboard (uinput) Bridge for TouchKeyboardOverlay.

Reads JSON keystroke commands on stdin:
  {"key": "KEY_A", "mods": ["KEY_LEFTSHIFT"]}
Emits initial JSON status on stdout:
  {"event": "status", "writable": true}
  or {"event": "status", "writable": false, "error": "..."}
"""

from __future__ import annotations

import json
import signal
import sys
import time
from typing import Any

try:
    import evdev
    from evdev import ecodes

    HAS_EVDEV = True
except ImportError:
    evdev = None  # type: ignore[assignment]
    ecodes = None  # type: ignore[assignment]
    HAS_EVDEV = False

SUPPORTED_KEYS = [
    "KEY_ESC", "KEY_1", "KEY_2", "KEY_3", "KEY_4", "KEY_5", "KEY_6", "KEY_7", "KEY_8", "KEY_9", "KEY_0",
    "KEY_MINUS", "KEY_EQUAL", "KEY_BACKSPACE", "KEY_TAB",
    "KEY_Q", "KEY_W", "KEY_E", "KEY_R", "KEY_T", "KEY_Y", "KEY_U", "KEY_I", "KEY_O", "KEY_P",
    "KEY_LEFTBRACE", "KEY_RIGHTBRACE", "KEY_ENTER",
    "KEY_A", "KEY_S", "KEY_D", "KEY_F", "KEY_G", "KEY_H", "KEY_J", "KEY_K", "KEY_L",
    "KEY_SEMICOLON", "KEY_APOSTROPHE", "KEY_GRAVE", "KEY_BACKSLASH",
    "KEY_Z", "KEY_X", "KEY_C", "KEY_V", "KEY_B", "KEY_N", "KEY_M",
    "KEY_COMMA", "KEY_DOT", "KEY_SLASH",
    "KEY_SPACE", "KEY_CAPSLOCK",
    "KEY_LEFTSHIFT", "KEY_RIGHTSHIFT", "KEY_LEFTCTRL", "KEY_LEFTALT", "KEY_LEFTMETA",
    "KEY_UP", "KEY_DOWN", "KEY_LEFT", "KEY_RIGHT", "KEY_DELETE", "KEY_HOME", "KEY_END",
]


def _emit(obj: dict[str, Any]) -> None:
    try:
        sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def main() -> int:
    if not HAS_EVDEV:
        _emit({"event": "status", "writable": False, "error": "python-evdev not installed"})
        for _ in sys.stdin:
            pass
        return 0

    key_codes: list[int] = []
    for name in SUPPORTED_KEYS:
        code = getattr(ecodes, name, None)
        if isinstance(code, int):
            key_codes.append(code)

    ui = None
    try:
        ui = evdev.UInput({ecodes.EV_KEY: key_codes}, name="reticle-virtual-keyboard")
        _emit({"event": "status", "writable": True})
    except Exception as exc:
        _emit({"event": "status", "writable": False, "error": str(exc)})
        # Stay alive reading stdin cleanly so Process does not crash-loop
        for _ in sys.stdin:
            pass
        return 0

    running = True

    def _stop(_sig: int, _frame: Any) -> None:
        nonlocal running
        running = False

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    try:
        for raw_line in sys.stdin:
            if not running:
                break
            text = raw_line.strip()
            if not text:
                continue
            try:
                msg = json.loads(text)
            except json.JSONDecodeError:
                continue
            if not isinstance(msg, dict):
                continue

            key_name = str(msg.get("key") or "").strip()
            code = getattr(ecodes, key_name, None)
            if not isinstance(code, int):
                continue

            raw_mods = msg.get("mods") or []
            mod_codes: list[int] = []
            if isinstance(raw_mods, list):
                for m in raw_mods:
                    mc = getattr(ecodes, str(m).strip(), None)
                    if isinstance(mc, int) and mc not in mod_codes:
                        mod_codes.append(mc)

            for mc in mod_codes:
                ui.write(ecodes.EV_KEY, mc, 1)
            if mod_codes:
                ui.syn()
                time.sleep(0.004)

            ui.write(ecodes.EV_KEY, code, 1)
            ui.syn()
            time.sleep(0.006)
            ui.write(ecodes.EV_KEY, code, 0)
            ui.syn()

            if mod_codes:
                time.sleep(0.004)
                for mc in reversed(mod_codes):
                    ui.write(ecodes.EV_KEY, mc, 0)
                ui.syn()
    finally:
        if ui is not None:
            try:
                ui.close()
            except Exception:
                pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
