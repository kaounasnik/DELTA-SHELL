#!/usr/bin/env python3
"""Reticle Shell — ThinkPad Stylus Daemon & Live Diagnostic Streamer (Phase 10 Batch 2).

Pure Python 3 stdlib + evdev. Event-driven via selectors:
  - Auto-discovers pen device matching BTN_TOOL_PEN + BTN_STYLUS (wacom-hid-5308-pen)
  - NEVER calls device.grab() so native pressure, tilt, hover cursor & drawing tools stay intact
  - Opens virtual uinput device ("Reticle Virtual Stylus Actions") for mapped actions
  - Independent Short Click / Long Press (>320ms) for BTN_STYLUS & BTN_STYLUS2
  - Automatic per-app pass-through via active window class
  - Optional disable-touch-while-pen-near with fail-safe restore on exit/SIGTERM
  - Throttled diagnostic JSON stream ONLY while diagnostic clients/mode are active
"""

from __future__ import annotations

import argparse
import fcntl
import glob
import json
import os
import selectors
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any

try:
    import evdev
    from evdev import ecodes

    HAS_EVDEV = True
except ImportError:
    evdev = None  # type: ignore[assignment]
    ecodes = None  # type: ignore[assignment]
    HAS_EVDEV = False


def _runtime_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if base and Path(base).is_dir():
        return Path(base)
    return Path(f"/run/user/{os.getuid()}") if Path(f"/run/user/{os.getuid()}").is_dir() else Path("/tmp")


def _config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(os.path.expanduser(xdg)) if xdg else (Path.home() / ".config")


RUNTIME_DIR = _runtime_dir()
LOCK_PATH = RUNTIME_DIR / "reticle-stylus-daemon.lock"
SOCK_PATH = RUNTIME_DIR / "reticle-stylus-daemon.sock"
DIAG_SOCK_PATH = RUNTIME_DIR / "reticle-stylus-diag.sock"
STATE_PATH = RUNTIME_DIR / "reticle-stylus-state.json"
SETTINGS_PATH = _config_dir() / "reticle" / "settings.json"

LONG_PRESS_SEC = 0.320

VALID_STYLUS_ACTIONS = {
    "radial_menu",
    "right_click",
    "middle_click",
    "undo",
    "redo",
    "screenshot_region",
    "toggle_osk",
    "open_launcher",
    "open_controlcenter",
    "passthrough",
}

DEFAULT_SETTINGS: dict[str, Any] = {
    "stylusHardwareProfile": "thinkpad_aes_rubber",
    "stylusHasTailEraser": False,
    "stylusLowerKeyCode": 0,
    "stylusUpperKeyCode": 0,
    "stylusLowerShort": "right_click",
    "stylusLowerLong": "passthrough",
    "stylusUpperShort": "radial_menu",
    "stylusUpperLong": "screenshot_region",
    "stylusLeftHanded": False,
    "stylusDisableTouchNearPen": True,
    "stylusMapToInternal": True,
    "stylusPassthroughApps": [
        "krita",
        "org.xournalpp.xournalpp",
        "com.github.flxzt.rnote",
        "blender",
        "gimp",
    ],
    "stylusDiagnosticActive": False,
}

KEY_NAME_MAP: dict[int, str] = {
    320: "BTN_TOOL_PEN",
    321: "BTN_TOOL_RUBBER",
    330: "BTN_TOUCH",
    331: "BTN_STYLUS",
    332: "BTN_STYLUS2",
    333: "BTN_STYLUS3",
}


def _code_name(code: int) -> str:
    if code <= 0:
        return ""
    if code in KEY_NAME_MAP:
        return KEY_NAME_MAP[code]
    if HAS_EVDEV and ecodes is not None:
        raw = ecodes.BTN.get(code) or ecodes.KEY.get(code)
        if isinstance(raw, (list, tuple)) and raw:
            return str(raw[0])
        if raw:
            return str(raw)
    return f"KEY_{code}"


def _battery_stage_from_pct(pct: int) -> int:
    if pct < 0:
        return 0
    if pct <= 15:
        return 1
    if pct <= 35:
        return 2
    if pct <= 60:
        return 3
    if pct <= 85:
        return 4
    return 5


def _atomic_write(target: Path, content: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{target.name}.", dir=str(target.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _resolve_hyprland_env() -> dict[str, str]:
    env = os.environ.copy()
    hypr_root = RUNTIME_DIR / "hypr"
    cur_sig = env.get("HYPRLAND_INSTANCE_SIGNATURE", "").strip()
    if cur_sig and (hypr_root / cur_sig / ".socket.sock").exists():
        return env

    best_sig = ""
    best_mtime = -1.0
    if hypr_root.is_dir():
        for sock in hypr_root.glob("*/.socket.sock"):
            try:
                st = sock.stat()
                if st.st_mtime > best_mtime:
                    best_mtime = st.st_mtime
                    best_sig = sock.parent.name
            except OSError:
                continue
    if best_sig:
        env["HYPRLAND_INSTANCE_SIGNATURE"] = best_sig
    return env


def _run_detached(cmd: list[str]) -> None:
    try:
        subprocess.Popen(
            cmd,
            env=_resolve_hyprland_env(),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
    except OSError:
        pass


def _run_cmd(cmd: list[str], timeout: float = 2.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            env=_resolve_hyprland_env(),
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, "", str(exc)


def _lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "")
    )


def _acquire_lock(replace: bool) -> int:
    LOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(str(LOCK_PATH), os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        if not replace:
            os.close(fd)
            return -1
        try:
            os.lseek(fd, 0, os.SEEK_SET)
            raw_pid = os.read(fd, 32).decode("ascii", errors="ignore").strip()
            old_pid = int(raw_pid) if raw_pid.isdigit() else 0
            if old_pid > 1 and old_pid != os.getpid():
                os.kill(old_pid, signal.SIGTERM)
        except OSError:
            pass
        deadline = time.monotonic() + 1.5
        acquired = False
        while time.monotonic() < deadline:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                acquired = True
                break
            except BlockingIOError:
                time.sleep(0.05)
        if not acquired:
            os.close(fd)
            return -1

    os.ftruncate(fd, 0)
    os.lseek(fd, 0, os.SEEK_SET)
    os.write(fd, f"{os.getpid()}\n".encode("ascii"))
    return fd


def _load_stylus_settings() -> dict[str, Any]:
    cfg = dict(DEFAULT_SETTINGS)
    if not SETTINGS_PATH.is_file():
        return cfg
    try:
        raw = json.loads(SETTINGS_PATH.read_text(encoding="utf-8", errors="replace"))
        if not isinstance(raw, dict):
            return cfg
        prof = str(raw.get("stylusHardwareProfile") or "thinkpad_aes_rubber").strip().lower()
        cfg["stylusHardwareProfile"] = prof if prof in ("thinkpad_aes_rubber", "standard") else "thinkpad_aes_rubber"
        cfg["stylusHasTailEraser"] = bool(raw.get("stylusHasTailEraser", False))
        for code_key in ("stylusLowerKeyCode", "stylusUpperKeyCode"):
            try:
                val_int = int(raw.get(code_key, 0) or 0)
            except (TypeError, ValueError):
                val_int = 0
            cfg[code_key] = val_int if 0 <= val_int <= 767 else 0
        for key in ("stylusLowerShort", "stylusLowerLong", "stylusUpperShort", "stylusUpperLong"):
            val = str(raw.get(key) or DEFAULT_SETTINGS[key]).strip().lower()
            cfg[key] = val if val in VALID_STYLUS_ACTIONS else DEFAULT_SETTINGS[key]
        cfg["stylusLeftHanded"] = bool(raw.get("stylusLeftHanded", False))
        cfg["stylusDisableTouchNearPen"] = bool(raw.get("stylusDisableTouchNearPen", True))
        cfg["stylusMapToInternal"] = bool(raw.get("stylusMapToInternal", True))
        apps = raw.get("stylusPassthroughApps")
        if isinstance(apps, list):
            cleaned: list[str] = []
            seen: set[str] = set()
            for a in apps:
                s = str(a or "").strip()
                k = s.lower()
                if s and k not in seen:
                    seen.add(k)
                    cleaned.append(s)
            cfg["stylusPassthroughApps"] = cleaned
        cfg["stylusDiagnosticActive"] = bool(raw.get("stylusDiagnosticActive", False))
    except (OSError, json.JSONDecodeError):
        pass
    return cfg


class StylusDaemon:
    def __init__(self) -> None:
        self.selector = selectors.DefaultSelector()
        self.running = True
        self.settings = _load_stylus_settings()
        self._settings_mtime: float = self._read_settings_mtime()

        self.device: Any = None
        self.device_path: str = ""
        self.device_name: str = ""
        self.pressure_min: int = 0
        self.pressure_max: int = 4096

        self.evdev_available: bool = False
        self._evdev_perm_warned: bool = False
        self._evdev_backoff_sec: int = 15
        self._next_scan_at: float = 0.0
        self._last_error: str = ""

        self.uinput: Any = None
        self.uinput_writable: bool = False
        self._uinput_warned: bool = False
        self._next_uinput_at: float = 0.0
        self._uinput_backoff_sec: int = 30

        # Live pen telemetry
        self.in_proximity: bool = False
        self._tool_pen_raw: bool = False
        self._tool_rubber_raw: bool = False
        self.tip_down: bool = False
        self.eraser_mode: bool = False
        self.btn_lower: bool = False
        self.btn_upper: bool = False
        self.last_key_code: int = 0
        self.last_key_name: str = ""
        self.calibrating: bool = False
        self.pressure_raw: int = 0
        self.pressure_pct: int = 0
        self.session_passthrough: bool = False

        # Pen battery telemetry (real sysfs / UPower only; never fabricated)
        self.battery_available: bool = False
        self.battery_pct: int = -1
        self.battery_stage: int = 0
        self.battery_charging: bool = False
        self.battery_status: str = "Unavailable"
        self._last_battery_check: float = 0.0

        # Barrel button short/long press tracking
        self._btn_state: dict[str, dict[str, Any]] = {
            "lower": {"pressed": False, "pressed_at": 0.0, "long_fired": False, "passthrough": False},
            "upper": {"pressed": False, "pressed_at": 0.0, "long_fired": False, "passthrough": False},
        }

        # Touch device suppression state
        self._touch_devices_cache: list[str] = []
        self._touch_cache_at: float = 0.0
        self._touch_disabled_by_pen: list[str] = []

        # Sockets
        self._sock_server: socket.socket | None = None
        self._diag_server: socket.socket | None = None
        self._diag_clients: list[socket.socket] = []
        self._last_diag_emit_at: float = 0.0
        self._diag_dirty: bool = False

        self._setup_control_socket()
        self._setup_diag_socket()
        self._init_uinput()
        self._discover_pen()
        self._read_pen_battery(force=True)
        self._write_proximity_state(left=False)

    def _read_settings_mtime(self) -> float:
        try:
            return SETTINGS_PATH.stat().st_mtime
        except OSError:
            return 0.0

    def _refresh_settings_if_changed(self) -> None:
        mtime = self._read_settings_mtime()
        if mtime != self._settings_mtime:
            self._settings_mtime = mtime
            prev_disable = bool(self.settings.get("stylusDisableTouchNearPen", True))
            self.settings = _load_stylus_settings()
            if prev_disable and not self.settings.get("stylusDisableTouchNearPen", True):
                self._restore_touch_devices()

    def _resolve_button_codes(self) -> tuple[int, int]:
        profile = str(self.settings.get("stylusHardwareProfile") or "thinkpad_aes_rubber").strip().lower()
        if profile == "standard":
            default_lower = int(ecodes.BTN_STYLUS) if HAS_EVDEV else 331
            default_upper = int(ecodes.BTN_STYLUS2) if HAS_EVDEV else 332
        else:
            # ThinkPad X1 Yoga Gen 7 Wacom AES: lower barrel switches tool to BTN_TOOL_RUBBER, upper emits BTN_STYLUS
            default_lower = int(ecodes.BTN_TOOL_RUBBER) if HAS_EVDEV else 321
            default_upper = int(ecodes.BTN_STYLUS) if HAS_EVDEV else 331
        custom_lower = int(self.settings.get("stylusLowerKeyCode") or 0)
        custom_upper = int(self.settings.get("stylusUpperKeyCode") or 0)
        return (
            custom_lower if custom_lower > 0 else default_lower,
            custom_upper if custom_upper > 0 else default_upper,
        )

    def _read_pen_battery(self, *, force: bool = False) -> None:
        now = time.monotonic()
        if not force and (now - self._last_battery_check) < 20.0:
            return
        self._last_battery_check = now

        ps_root = Path("/sys/class/power_supply")
        if ps_root.is_dir():
            for entry in sorted(ps_root.iterdir()):
                name_low = entry.name.lower()
                scope = ""
                model = ""
                try:
                    scope = (entry / "scope").read_text(encoding="utf-8", errors="ignore").strip().lower()
                except OSError:
                    pass
                try:
                    model = (entry / "model_name").read_text(encoding="utf-8", errors="ignore").strip().lower()
                except OSError:
                    pass
                is_pen = any(k in name_low for k in ("wacom", "stylus", "pen")) or (
                    scope == "device" and any(k in model for k in ("wacom", "stylus", "pen"))
                )
                if not is_pen:
                    continue
                cap_path = entry / "capacity"
                if not cap_path.is_file():
                    continue
                try:
                    present = (entry / "present").read_text(encoding="utf-8", errors="ignore").strip()
                    if present == "0":
                        continue
                except OSError:
                    pass
                try:
                    pct = max(0, min(100, int(cap_path.read_text(encoding="utf-8", errors="ignore").strip())))
                except (OSError, ValueError):
                    continue
                status = "Unknown"
                try:
                    status = (entry / "status").read_text(encoding="utf-8", errors="ignore").strip() or "Unknown"
                except OSError:
                    pass
                self.battery_available = True
                self.battery_pct = pct
                self.battery_stage = _battery_stage_from_pct(pct)
                self.battery_charging = status.lower() == "charging"
                self.battery_status = status
                return

        # Fallback: one-shot upower -d scan for Wacom/stylus battery node
        rc, out, _ = _run_cmd(["upower", "-d"], timeout=1.5)
        if rc == 0 and out:
            blocks = out.split("\nDevice: ")
            for blk in blocks:
                low = blk.lower()
                if not any(k in low for k in ("wacom", "stylus", "pen")):
                    continue
                pct_val = -1
                state_val = "Unknown"
                for ln in blk.splitlines():
                    s = ln.strip()
                    if s.startswith("percentage:"):
                        num = s.split(":", 1)[1].strip().rstrip("%").strip()
                        try:
                            pct_val = max(0, min(100, int(round(float(num)))))
                        except ValueError:
                            pass
                    elif s.startswith("state:"):
                        state_val = s.split(":", 1)[1].strip()
                if pct_val >= 0:
                    self.battery_available = True
                    self.battery_pct = pct_val
                    self.battery_stage = _battery_stage_from_pct(pct_val)
                    self.battery_charging = state_val.lower() == "charging"
                    self.battery_status = state_val
                    return

        self.battery_available = False
        self.battery_pct = -1
        self.battery_stage = 0
        self.battery_charging = False
        self.battery_status = "Unavailable"

    def _write_proximity_state(self, *, left: bool) -> None:
        lower_code, upper_code = self._resolve_button_codes()
        payload: dict[str, Any] = {
            "inProximity": self.in_proximity,
            "tip": self.tip_down,
            "eraser": self.eraser_mode,
            "deviceName": self.device_name,
            "passthroughActive": self.session_passthrough,
            "batteryAvailable": self.battery_available,
            "batteryPct": self.battery_pct,
            "batteryStage": self.battery_stage,
            "batteryCharging": self.battery_charging,
            "batteryStatus": self.battery_status,
            "lowerRawCode": _code_name(lower_code),
            "upperRawCode": _code_name(upper_code),
            "ts": time.time(),
        }
        if left:
            payload["leftAt"] = time.time()
        try:
            _atomic_write(STATE_PATH, json.dumps(payload, separators=(",", ":")) + "\n")
        except OSError:
            pass

    def _init_uinput(self) -> None:
        if self.uinput is not None or not HAS_EVDEV:
            return
        try:
            caps = {
                ecodes.EV_KEY: [
                    ecodes.BTN_LEFT,
                    ecodes.BTN_RIGHT,
                    ecodes.BTN_MIDDLE,
                    ecodes.KEY_LEFTCTRL,
                    ecodes.KEY_Z,
                    ecodes.KEY_Y,
                ]
            }
            self.uinput = evdev.UInput(caps, name="Reticle Virtual Stylus Actions")
            self.uinput_writable = True
            self._uinput_warned = False
            self._uinput_backoff_sec = 30
            self._next_uinput_at = 0.0
        except Exception as exc:
            self.uinput = None
            self.uinput_writable = False
            msg = f"Cannot open /dev/uinput for writing ({exc}); input group + udev rule require reboot/re-login."
            if not self._last_error:
                self._last_error = msg
            if not self._uinput_warned:
                self._uinput_warned = True
                sys.stderr.write(f"[reticle_stylus_daemon] {msg}\n")
                sys.stderr.flush()
            self._next_uinput_at = time.monotonic() + self._uinput_backoff_sec
            self._uinput_backoff_sec = min(120, self._uinput_backoff_sec * 2)

    def _close_pen(self) -> None:
        if self.device is not None:
            try:
                self.selector.unregister(self.device.fd)
            except Exception:
                pass
            try:
                self.device.close()
            except Exception:
                pass
            self.device = None
        self.evdev_available = False

    def _discover_pen(self) -> None:
        self._close_pen()
        if not HAS_EVDEV:
            self._last_error = "python-evdev not installed"
            return

        perm_denied = False
        best_dev: Any = None
        best_score = -1

        for path in sorted(glob.glob("/dev/input/event*")):
            try:
                dev = evdev.InputDevice(path)
            except PermissionError:
                perm_denied = True
                continue
            except OSError:
                continue

            try:
                caps = dev.capabilities(absinfo=True)
                key_caps = set(caps.get(ecodes.EV_KEY, []))
                if not (ecodes.BTN_TOOL_PEN in key_caps and ecodes.BTN_STYLUS in key_caps):
                    dev.close()
                    continue
                name_low = (dev.name or "").lower()
                score = 1
                if "pen" in name_low:
                    score += 3
                if "wacom" in name_low:
                    score += 3
                if score > best_score:
                    if best_dev is not None:
                        best_dev.close()
                    best_dev = dev
                    best_score = score
                else:
                    dev.close()
            except Exception:
                try:
                    dev.close()
                except Exception:
                    pass

        if best_dev is not None:
            caps = best_dev.capabilities(absinfo=True)
            abs_caps = dict(caps.get(ecodes.EV_ABS, []))
            if ecodes.ABS_PRESSURE in abs_caps:
                p_info = abs_caps[ecodes.ABS_PRESSURE]
                self.pressure_min = int(p_info.min)
                self.pressure_max = max(self.pressure_min + 1, int(p_info.max))
            self.device = best_dev
            self.device_path = best_dev.path
            self.device_name = best_dev.name or Path(best_dev.path).name
            self.evdev_available = True
            self._evdev_perm_warned = False
            self._evdev_backoff_sec = 15
            self._next_scan_at = 0.0
            if self.uinput_writable:
                self._last_error = ""
            # NEVER call best_dev.grab()! Keep native Wacom pressure, tilt, and hover cursor intact.
            self.selector.register(best_dev.fd, selectors.EVENT_READ, data="evdev")
            return

        if perm_denied:
            self._last_error = "Permission denied on /dev/input/event* (input group takes effect after reboot/re-login)"
            if not self._evdev_perm_warned:
                self._evdev_perm_warned = True
                sys.stderr.write(f"[reticle_stylus_daemon] {self._last_error}\n")
                sys.stderr.flush()
            self._next_scan_at = time.monotonic() + self._evdev_backoff_sec
            self._evdev_backoff_sec = min(120, self._evdev_backoff_sec * 2)
        else:
            self._last_error = "No Wacom/stylus evdev device detected"
            self._next_scan_at = time.monotonic() + 10.0

    def _get_touch_device_names(self) -> list[str]:
        now = time.monotonic()
        if self._touch_devices_cache and (now - self._touch_cache_at) < 30.0:
            return self._touch_devices_cache
        rc, out, _ = _run_cmd(["hyprctl", "devices", "-j"], timeout=1.5)
        names: list[str] = []
        if rc == 0 and out:
            try:
                devs = json.loads(out)
                if isinstance(devs, dict):
                    for t in devs.get("touch") or []:
                        if isinstance(t, dict) and t.get("name"):
                            names.append(str(t["name"]))
            except json.JSONDecodeError:
                pass
        self._touch_devices_cache = names
        self._touch_cache_at = now
        return names

    def _disable_touch_devices(self) -> None:
        if not self.settings.get("stylusDisableTouchNearPen", True):
            return
        if self._touch_disabled_by_pen:
            return
        names = self._get_touch_device_names()
        if not names:
            return
        batch = " ; ".join(
            f'eval hl.device({{ name = "{_lua_escape(n)}", enabled = false }})' for n in names
        )
        rc, _, _ = _run_cmd(["hyprctl", "--batch", batch], timeout=1.5)
        if rc == 0:
            self._touch_disabled_by_pen = list(names)

    def _restore_touch_devices(self) -> None:
        if not self._touch_disabled_by_pen:
            return
        batch = " ; ".join(
            f'eval hl.device({{ name = "{_lua_escape(n)}", enabled = true }})'
            for n in self._touch_disabled_by_pen
        )
        _run_cmd(["hyprctl", "--batch", batch], timeout=1.5)
        self._touch_disabled_by_pen.clear()

    def _is_active_window_passthrough(self) -> bool:
        if self.session_passthrough:
            return True
        apps = [str(a).strip().lower() for a in self.settings.get("stylusPassthroughApps", []) if str(a).strip()]
        if not apps:
            return False
        rc, out, _ = _run_cmd(["hyprctl", "activewindow", "-j"], timeout=1.2)
        if rc != 0 or not out or out == "{}":
            return False
        try:
            win = json.loads(out)
            if not isinstance(win, dict):
                return False
            cls = str(win.get("class") or "").strip().lower()
            init_cls = str(win.get("initialClass") or "").strip().lower()
            for app in apps:
                if app == cls or app == init_cls or (app in cls) or (app in init_cls):
                    return True
        except json.JSONDecodeError:
            pass
        return False

    def _inject_key(self, code: int) -> None:
        if self.uinput is None:
            self._init_uinput()
        if self.uinput is None:
            return
        try:
            self.uinput.write(ecodes.EV_KEY, code, 1)
            self.uinput.syn()
            time.sleep(0.012)
            self.uinput.write(ecodes.EV_KEY, code, 0)
            self.uinput.syn()
        except OSError:
            pass

    def _inject_ctrl_chord(self, key_code: int) -> None:
        if self.uinput is None:
            self._init_uinput()
        if self.uinput is None:
            return
        try:
            self.uinput.write(ecodes.EV_KEY, ecodes.KEY_LEFTCTRL, 1)
            self.uinput.syn()
            time.sleep(0.008)
            self.uinput.write(ecodes.EV_KEY, key_code, 1)
            self.uinput.syn()
            time.sleep(0.012)
            self.uinput.write(ecodes.EV_KEY, key_code, 0)
            self.uinput.syn()
            time.sleep(0.008)
            self.uinput.write(ecodes.EV_KEY, ecodes.KEY_LEFTCTRL, 0)
            self.uinput.syn()
        except OSError:
            pass

    def execute_action(self, action: str) -> bool:
        act = str(action or "passthrough").strip().lower()
        if act == "passthrough":
            return True
        if act == "radial_menu":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "stylusmenu", "toggle"])
            return True
        if act == "right_click":
            if HAS_EVDEV:
                self._inject_key(ecodes.BTN_RIGHT)
            return self.uinput_writable
        if act == "middle_click":
            if HAS_EVDEV:
                self._inject_key(ecodes.BTN_MIDDLE)
            return self.uinput_writable
        if act == "undo":
            if HAS_EVDEV:
                self._inject_ctrl_chord(ecodes.KEY_Z)
            return self.uinput_writable
        if act == "redo":
            if HAS_EVDEV:
                self._inject_ctrl_chord(ecodes.KEY_Y)
            return self.uinput_writable
        if act == "screenshot_region":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "screenshot", "region"])
            return True
        if act == "toggle_osk":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "toggle"])
            return True
        if act == "open_launcher":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "launcher", "toggle"])
            return True
        if act == "open_controlcenter":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "controlcenter", "toggle"])
            return True
        return False

    def _handle_barrel_button(self, which: str, pressed: bool) -> None:
        st = self._btn_state[which]
        if pressed:
            self._refresh_settings_if_changed()
            st["pressed"] = True
            st["pressed_at"] = time.monotonic()
            st["long_fired"] = False
            st["passthrough"] = self.calibrating or self._is_active_window_passthrough()
        else:
            was_pressed = bool(st["pressed"])
            was_long = bool(st["long_fired"])
            was_pt = bool(st["passthrough"])
            st["pressed"] = False
            st["long_fired"] = False
            st["passthrough"] = False
            if was_pressed and not was_long and not was_pt and not self.calibrating:
                key = "stylusLowerShort" if which == "lower" else "stylusUpperShort"
                self.execute_action(self.settings.get(key, "passthrough"))

    def _clear_pressed_buttons(self) -> None:
        self.btn_lower = False
        self.btn_upper = False
        for st in self._btn_state.values():
            st["pressed"] = False
            st["long_fired"] = False
            st["passthrough"] = False

    def _check_long_press_timers(self) -> None:
        now = time.monotonic()
        for which, st in self._btn_state.items():
            if st["pressed"] and not st["long_fired"] and not st["passthrough"] and not self.calibrating:
                if (now - st["pressed_at"]) >= LONG_PRESS_SEC:
                    st["long_fired"] = True
                    key = "stylusLowerLong" if which == "lower" else "stylusUpperLong"
                    self.execute_action(self.settings.get(key, "passthrough"))

    def _diagnostic_payload(self) -> dict[str, Any]:
        lower_code, upper_code = self._resolve_button_codes()
        return {
            "event": "diagnostic",
            "proximity": self.in_proximity,
            "tip": self.tip_down,
            "eraser": self.eraser_mode,
            "btnStylus": self.btn_lower,
            "btnStylus2": self.btn_upper,
            "lowerPressed": self.btn_lower,
            "upperPressed": self.btn_upper,
            "lowerRawCode": _code_name(lower_code),
            "upperRawCode": _code_name(upper_code),
            "lastKeyCode": self.last_key_code,
            "lastKeyName": self.last_key_name,
            "calibrating": self.calibrating,
            "batteryAvailable": self.battery_available,
            "batteryPct": self.battery_pct,
            "batteryStage": self.battery_stage,
            "batteryCharging": self.battery_charging,
            "pressure": self.pressure_pct,
            "deviceName": self.device_name,
            "evdevAvailable": self.evdev_available,
            "uinputWritable": self.uinput_writable,
            "passthroughActive": self.session_passthrough,
            "error": self._last_error,
        }

    def _diagnostic_enabled(self) -> bool:
        return bool(self._diag_clients) or bool(self.settings.get("stylusDiagnosticActive", False))

    def _broadcast_diagnostic(self, *, force: bool = False) -> None:
        if not self._diag_clients:
            self._diag_dirty = False
            return
        now = time.monotonic()
        if not force and (now - self._last_diag_emit_at) < 0.04:
            self._diag_dirty = True
            return
        self._last_diag_emit_at = now
        self._diag_dirty = False
        line = (json.dumps(self._diagnostic_payload(), separators=(",", ":")) + "\n").encode("utf-8")
        dead: list[socket.socket] = []
        for cli in self._diag_clients:
            try:
                cli.sendall(line)
            except OSError:
                dead.append(cli)
        for cli in dead:
            self._remove_diag_client(cli)

    def _remove_diag_client(self, cli: socket.socket) -> None:
        if cli in self._diag_clients:
            self._diag_clients.remove(cli)
        try:
            self.selector.unregister(cli.fileno())
        except Exception:
            pass
        try:
            cli.close()
        except OSError:
            pass

    def _on_evdev_readable(self) -> None:
        if self.device is None:
            return
        self._refresh_settings_if_changed()
        lower_code, upper_code = self._resolve_button_codes()
        has_tail_eraser = bool(self.settings.get("stylusHasTailEraser", False))
        rubber_code = int(ecodes.BTN_TOOL_RUBBER)
        pen_code = int(ecodes.BTN_TOOL_PEN)
        touch_code = int(ecodes.BTN_TOUCH)

        prox_changed = False
        left_prox = False
        edge_changed = False
        pressure_changed = False

        try:
            for ev in self.device.read():
                if ev.type == ecodes.EV_KEY:
                    code = int(ev.code)
                    val = bool(ev.value)
                    if code == pen_code:
                        self._tool_pen_raw = val
                    elif code == rubber_code:
                        self._tool_rubber_raw = val
                    elif code == touch_code:
                        if val != self.tip_down:
                            self.tip_down = val
                            edge_changed = True
                            if not val:
                                self.pressure_raw = 0
                                self.pressure_pct = 0

                    if code not in (pen_code, touch_code) and ev.value in (0, 1):
                        if ev.value == 1:
                            self.last_key_code = code
                            self.last_key_name = _code_name(code)
                            edge_changed = True

                    if code == lower_code:
                        if val != self.btn_lower:
                            self.btn_lower = val
                            edge_changed = True
                            self._handle_barrel_button("lower", val)
                    elif code == upper_code:
                        if val != self.btn_upper:
                            self.btn_upper = val
                            edge_changed = True
                            self._handle_barrel_button("upper", val)

                    if code == rubber_code:
                        tail_eraser = has_tail_eraser and (lower_code != rubber_code) and (upper_code != rubber_code)
                        next_eraser = val if tail_eraser else False
                        if next_eraser != self.eraser_mode:
                            self.eraser_mode = next_eraser
                            edge_changed = True
                elif ev.type == ecodes.EV_ABS and ev.code == ecodes.ABS_PRESSURE:
                    span = max(1, self.pressure_max - self.pressure_min)
                    pct = int(round(((ev.value - self.pressure_min) / float(span)) * 100.0))
                    pct = max(0, min(100, pct))
                    if pct != self.pressure_pct:
                        self.pressure_raw = int(ev.value)
                        self.pressure_pct = pct
                        pressure_changed = True
                elif ev.type == ecodes.EV_SYN and ev.code == ecodes.SYN_REPORT:
                    new_prox = self._tool_pen_raw or self._tool_rubber_raw
                    if new_prox != self.in_proximity:
                        self.in_proximity = new_prox
                        prox_changed = True
                        edge_changed = True
                        if new_prox:
                            self._read_pen_battery(force=True)
                            self._disable_touch_devices()
                        else:
                            left_prox = True
                            self.tip_down = False
                            self.eraser_mode = False
                            self.pressure_raw = 0
                            self.pressure_pct = 0
                            self._clear_pressed_buttons()
                            self._restore_touch_devices()
                            self._read_pen_battery(force=False)
        except BlockingIOError:
            pass
        except OSError:
            self.in_proximity = False
            self._tool_pen_raw = False
            self._tool_rubber_raw = False
            self.tip_down = False
            self.eraser_mode = False
            self._clear_pressed_buttons()
            self.pressure_pct = 0
            self._restore_touch_devices()
            self._write_proximity_state(left=True)
            self._close_pen()
            self._next_scan_at = time.monotonic() + 2.0
            if self._diagnostic_enabled():
                self._broadcast_diagnostic(force=True)
            return

        if prox_changed:
            self._write_proximity_state(left=left_prox)
        if self._diagnostic_enabled():
            if edge_changed:
                self._broadcast_diagnostic(force=True)
            elif pressure_changed:
                self._broadcast_diagnostic(force=False)

    def snapshot(self) -> dict[str, Any]:
        lower_code, upper_code = self._resolve_button_codes()
        return {
            "daemonRunning": True,
            "evdevAvailable": self.evdev_available,
            "uinputWritable": self.uinput_writable,
            "devicePath": self.device_path,
            "deviceName": self.device_name,
            "inProximity": self.in_proximity,
            "tip": self.tip_down,
            "eraser": self.eraser_mode,
            "btnStylus": self.btn_lower,
            "btnStylus2": self.btn_upper,
            "lowerPressed": self.btn_lower,
            "upperPressed": self.btn_upper,
            "lowerRawCode": _code_name(lower_code),
            "upperRawCode": _code_name(upper_code),
            "lastKeyCode": self.last_key_code,
            "lastKeyName": self.last_key_name,
            "calibrating": self.calibrating,
            "batteryAvailable": self.battery_available,
            "batteryPct": self.battery_pct,
            "batteryStage": self.battery_stage,
            "batteryCharging": self.battery_charging,
            "batteryStatus": self.battery_status,
            "pressure": self.pressure_pct,
            "passthroughActive": self.session_passthrough,
            "diagnosticActive": self._diagnostic_enabled(),
            "error": self._last_error,
        }

    def _setup_control_socket(self) -> None:
        try:
            if SOCK_PATH.exists():
                SOCK_PATH.unlink()
        except OSError:
            pass
        SOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(str(SOCK_PATH))
        os.chmod(str(SOCK_PATH), 0o600)
        srv.listen(8)
        srv.setblocking(False)
        self._sock_server = srv
        self.selector.register(srv.fileno(), selectors.EVENT_READ, data="sock")

    def _setup_diag_socket(self) -> None:
        try:
            if DIAG_SOCK_PATH.exists():
                DIAG_SOCK_PATH.unlink()
        except OSError:
            pass
        DIAG_SOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
        srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        srv.bind(str(DIAG_SOCK_PATH))
        os.chmod(str(DIAG_SOCK_PATH), 0o600)
        srv.listen(4)
        srv.setblocking(False)
        self._diag_server = srv
        self.selector.register(srv.fileno(), selectors.EVENT_READ, data="diag_accept")

    def _on_sock_accept(self) -> None:
        if not self._sock_server:
            return
        try:
            conn, _ = self._sock_server.accept()
        except OSError:
            return
        try:
            conn.settimeout(1.0)
            data = conn.recv(4096).decode("utf-8", errors="replace").strip()
            cmd = json.loads(data) if data else {"cmd": "status"}
            op = str((cmd if isinstance(cmd, dict) else {}).get("cmd") or "status").lower()
            if op == "reload_config":
                self._settings_mtime = self._read_settings_mtime()
                prev_disable = bool(self.settings.get("stylusDisableTouchNearPen", True))
                self.settings = _load_stylus_settings()
                if prev_disable and not self.settings.get("stylusDisableTouchNearPen", True):
                    self._restore_touch_devices()
                self._write_proximity_state(left=False)
            elif op == "toggle_passthrough":
                self.session_passthrough = not self.session_passthrough
                self._write_proximity_state(left=False)
                self._broadcast_diagnostic(force=True)
            elif op == "set_diagnostic":
                self.settings["stylusDiagnosticActive"] = bool(cmd.get("value", False))
                self._broadcast_diagnostic(force=True)
            elif op == "set_calibrating":
                self.calibrating = bool(cmd.get("value", False))
                if self.calibrating:
                    self.last_key_code = 0
                    self.last_key_name = ""
                self._broadcast_diagnostic(force=True)
            elif op == "refresh_battery":
                self._read_pen_battery(force=True)
                self._write_proximity_state(left=False)
                self._broadcast_diagnostic(force=True)
            elif op == "inject":
                act = str(cmd.get("action") or "")
                ok = self.execute_action(act)
                resp = self.snapshot()
                resp["ok"] = ok
                conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
                return
            resp = self.snapshot()
            conn.sendall((json.dumps(resp) + "\n").encode("utf-8"))
        except Exception as exc:
            try:
                conn.sendall((json.dumps({"ok": False, "error": str(exc)}) + "\n").encode("utf-8"))
            except OSError:
                pass
        finally:
            try:
                conn.close()
            except OSError:
                pass

    def _on_diag_accept(self) -> None:
        if not self._diag_server:
            return
        try:
            cli, _ = self._diag_server.accept()
        except OSError:
            return
        cli.setblocking(False)
        self._diag_clients.append(cli)
        self.selector.register(cli.fileno(), selectors.EVENT_READ, data=("diag_client", cli))
        try:
            line = (json.dumps(self._diagnostic_payload(), separators=(",", ":")) + "\n").encode("utf-8")
            cli.sendall(line)
        except OSError:
            self._remove_diag_client(cli)

    def _next_timeout(self) -> float | None:
        now = time.monotonic()
        waits: list[float] = []
        for st in self._btn_state.values():
            if st["pressed"] and not st["long_fired"] and not st["passthrough"]:
                waits.append(max(0.01, (st["pressed_at"] + LONG_PRESS_SEC) - now))
        if self._diag_dirty and self._diag_clients:
            waits.append(max(0.01, 0.04 - (now - self._last_diag_emit_at)))
        if not self.evdev_available and self._next_scan_at > 0:
            waits.append(max(0.2, self._next_scan_at - now))
        if self.uinput is None and self._next_uinput_at > 0:
            waits.append(max(0.5, self._next_uinput_at - now))
        return min(waits) if waits else None

    def run(self) -> int:
        try:
            while self.running:
                timeout = self._next_timeout()
                events = self.selector.select(timeout=timeout)
                for key, _ in events:
                    if key.data == "evdev":
                        self._on_evdev_readable()
                    elif key.data == "sock":
                        self._on_sock_accept()
                    elif key.data == "diag_accept":
                        self._on_diag_accept()
                    elif isinstance(key.data, tuple) and key.data[0] == "diag_client":
                        cli = key.data[1]
                        try:
                            chunk = cli.recv(256)
                            if not chunk:
                                self._remove_diag_client(cli)
                        except OSError:
                            self._remove_diag_client(cli)

                self._check_long_press_timers()
                if self._diag_dirty:
                    self._broadcast_diagnostic(force=False)
                now = time.monotonic()
                if not self.evdev_available and self._next_scan_at > 0 and now >= self._next_scan_at:
                    self._discover_pen()
                if self.uinput is None and self._next_uinput_at > 0 and now >= self._next_uinput_at:
                    self._init_uinput()
        finally:
            self.shutdown()
        return 0

    def shutdown(self) -> None:
        self._restore_touch_devices()
        self.in_proximity = False
        self.tip_down = False
        self.eraser_mode = False
        self._write_proximity_state(left=True)
        self._close_pen()

        for cli in list(self._diag_clients):
            self._remove_diag_client(cli)

        if self.uinput is not None:
            try:
                self.uinput.close()
            except Exception:
                pass
            self.uinput = None

        for srv in (self._sock_server, self._diag_server):
            if srv is not None:
                try:
                    self.selector.unregister(srv.fileno())
                except Exception:
                    pass
                try:
                    srv.close()
                except OSError:
                    pass
        self._sock_server = None
        self._diag_server = None

        for p in (SOCK_PATH, DIAG_SOCK_PATH):
            try:
                if p.exists():
                    p.unlink()
            except OSError:
                pass
        try:
            self.selector.close()
        except Exception:
            pass


def _send_socket_cmd(payload: dict[str, Any]) -> dict[str, Any] | None:
    if not SOCK_PATH.exists():
        return None
    cli = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        cli.settimeout(2.0)
        cli.connect(str(SOCK_PATH))
        cli.sendall((json.dumps(payload) + "\n").encode("utf-8"))
        chunks: list[bytes] = []
        while True:
            part = cli.recv(4096)
            if not part:
                break
            chunks.append(part)
            if b"\n" in part:
                break
        txt = b"".join(chunks).decode("utf-8", errors="replace").strip()
        if not txt:
            return None
        parsed = json.loads(txt)
        return parsed if isinstance(parsed, dict) else None
    except (OSError, json.JSONDecodeError):
        return None
    finally:
        try:
            cli.close()
        except OSError:
            pass


def _stream_diagnostic() -> int:
    running = True

    def _stop(_sig: int, _frame: Any) -> None:
        nonlocal running
        running = False

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    while running:
        if DIAG_SOCK_PATH.exists():
            cli = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            try:
                cli.settimeout(1.0)
                cli.connect(str(DIAG_SOCK_PATH))
                buf = ""
                while running:
                    try:
                        chunk = cli.recv(4096)
                        if not chunk:
                            break
                        buf += chunk.decode("utf-8", errors="replace")
                        while "\n" in buf:
                            line, buf = buf.split("\n", 1)
                            s = line.strip()
                            if s:
                                sys.stdout.write(s + "\n")
                                sys.stdout.flush()
                    except socket.timeout:
                        continue
            except OSError:
                pass
            finally:
                try:
                    cli.close()
                except OSError:
                    pass

        if not running:
            break
        uinput_ok = os.access("/dev/uinput", os.W_OK)
        snap = {
            "event": "diagnostic",
            "proximity": False,
            "tip": False,
            "eraser": False,
            "btnStylus": False,
            "btnStylus2": False,
            "pressure": 0,
            "deviceName": "wacom-hid-5308-pen",
            "evdevAvailable": False,
            "uinputWritable": uinput_ok,
            "passthroughActive": False,
            "error": "Stylus daemon not connected; awaiting input group / reboot if /dev/uinput is root-only"
            if not uinput_ok
            else "Waiting for stylus daemon...",
        }
        sys.stdout.write(json.dumps(snap, separators=(",", ":")) + "\n")
        sys.stdout.flush()
        time.sleep(1.5)
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Reticle Shell ThinkPad Stylus Daemon")
    parser.add_argument("--daemon", action="store_true", help="Run event-driven daemon")
    parser.add_argument("--replace", action="store_true", help="Replace running daemon instance")
    parser.add_argument("--status", action="store_true", help="Print JSON status")
    parser.add_argument("--reload-config", action="store_true", help="Reload settings.json")
    parser.add_argument("--toggle-passthrough", action="store_true", help="Toggle session pass-through")
    parser.add_argument("--set-diagnostic", metavar="BOOL", help="Toggle diagnostic flag (true|false)")
    parser.add_argument("--set-calibrating", metavar="BOOL", help="Toggle calibration capture mode (true|false)")
    parser.add_argument("--refresh-battery", action="store_true", help="Refresh pen battery telemetry")
    parser.add_argument("--inject", metavar="ACTION", help="Inject stylus action immediately")
    parser.add_argument("--diagnostic", action="store_true", help="Stream live diagnostic JSON lines")
    args = parser.parse_args(argv[1:])

    if args.diagnostic:
        return _stream_diagnostic()

    if args.daemon:
        lock_fd = _acquire_lock(replace=args.replace)
        if lock_fd < 0:
            return 0
        daemon = StylusDaemon()
        wake_r, wake_w = os.pipe()
        os.set_blocking(wake_r, False)
        os.set_blocking(wake_w, False)
        daemon.selector.register(wake_r, selectors.EVENT_READ, data="wake")
        signal.set_wakeup_fd(wake_w, warn_on_full_buffer=False)

        def _stop(_sig: int, _frame: Any) -> None:
            daemon.running = False

        signal.signal(signal.SIGTERM, _stop)
        signal.signal(signal.SIGINT, _stop)
        try:
            return daemon.run()
        finally:
            signal.set_wakeup_fd(-1)
            for fd in (wake_r, wake_w):
                try:
                    daemon.selector.unregister(fd)
                except Exception:
                    pass
                try:
                    os.close(fd)
                except OSError:
                    pass
            try:
                os.close(lock_fd)
            except OSError:
                pass
            try:
                LOCK_PATH.unlink()
            except OSError:
                pass

    cmd: dict[str, Any] = {"cmd": "status"}
    if args.reload_config:
        cmd = {"cmd": "reload_config"}
    elif args.toggle_passthrough:
        cmd = {"cmd": "toggle_passthrough"}
    elif args.set_diagnostic is not None:
        val = str(args.set_diagnostic).strip().lower() in ("1", "true", "yes", "on")
        cmd = {"cmd": "set_diagnostic", "value": val}
    elif args.set_calibrating is not None:
        val = str(args.set_calibrating).strip().lower() in ("1", "true", "yes", "on")
        cmd = {"cmd": "set_calibrating", "value": val}
    elif args.refresh_battery:
        cmd = {"cmd": "refresh_battery"}
    elif args.inject:
        cmd = {"cmd": "inject", "action": args.inject}

    resp = _send_socket_cmd(cmd)
    if resp is not None:
        print(json.dumps(resp, indent=2))
        return 0

    print(json.dumps({
        "daemonRunning": False,
        "evdevAvailable": False,
        "uinputWritable": os.access("/dev/uinput", os.W_OK),
        "devicePath": "",
        "deviceName": "wacom-hid-5308-pen",
        "inProximity": False,
        "tip": False,
        "eraser": False,
        "btnStylus": False,
        "btnStylus2": False,
        "pressure": 0,
        "passthroughActive": False,
        "diagnosticActive": False,
        "error": "stylus daemon not running",
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
