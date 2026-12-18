#!/usr/bin/env python3
"""Reticle Shell — iPad-Style Touchscreen Gesture Daemon (Phase 10 Batch 2).

Pure Python 3 stdlib + evdev (no hyprgrass). Event-driven via selectors:
  - Auto-discovers direct multi-touch touchscreen (ABS_MT_POSITION_X/Y + INPUT_PROP_DIRECT)
  - Tracks multi-touch slots and evaluates centroids on SYN_REPORT
  - Rotates normalized coordinates using TabletService orientation (0..3)
  - Suppresses gestures automatically while stylus is in proximity (palm rejection)
  - Dispatches Reticle overlays & verified Hyprland 0.57.2+ Lua actions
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
LOCK_PATH = RUNTIME_DIR / "reticle-touch-daemon.lock"
SOCK_PATH = RUNTIME_DIR / "reticle-touch-daemon.sock"
TABLET_STATE_PATH = RUNTIME_DIR / "reticle-tablet-state.json"
STYLUS_STATE_PATH = RUNTIME_DIR / "reticle-stylus-state.json"
SETTINGS_PATH = _config_dir() / "reticle" / "settings.json"

SENSITIVITY_PRESETS: dict[str, dict[str, float]] = {
    "low": {
        "edge": 0.045,
        "edge_swipe": 0.15,
        "multi_swipe": 0.16,
        "tap_slop": 0.035,
        "tap_max_ms": 260.0,
    },
    "balanced": {
        "edge": 0.06,
        "edge_swipe": 0.11,
        "multi_swipe": 0.11,
        "tap_slop": 0.045,
        "tap_max_ms": 320.0,
    },
    "high": {
        "edge": 0.08,
        "edge_swipe": 0.08,
        "multi_swipe": 0.08,
        "tap_slop": 0.06,
        "tap_max_ms": 380.0,
    },
}

VALID_TOUCH_ACTIONS = {
    "controlcenter",
    "notifications",
    "launcher",
    "osk",
    "clipboard",
    "screenshot_region",
    "radial_menu",
    "workspace",
    "maximize_dismiss",
    "none",
}

DEFAULT_SETTINGS: dict[str, Any] = {
    "touchGesturesEnabled": True,
    "touchGestureSensitivity": "balanced",
    "touchTopRightAction": "controlcenter",
    "touchTopLeftAction": "notifications",
    "touchBottomAction": "launcher",
    "touchThreeFingerSwipe": "workspace",
    "touchThreeFingerVertical": "maximize_dismiss",
    "touchFourFingerTap": "osk",
}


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


def _load_touch_settings() -> dict[str, Any]:
    cfg = dict(DEFAULT_SETTINGS)
    if not SETTINGS_PATH.is_file():
        return cfg
    try:
        raw = json.loads(SETTINGS_PATH.read_text(encoding="utf-8", errors="replace"))
        if not isinstance(raw, dict):
            return cfg
        cfg["touchGesturesEnabled"] = bool(raw.get("touchGesturesEnabled", True))
        sens = str(raw.get("touchGestureSensitivity") or "balanced").strip().lower()
        cfg["touchGestureSensitivity"] = sens if sens in SENSITIVITY_PRESETS else "balanced"
        for key in (
            "touchTopRightAction",
            "touchTopLeftAction",
            "touchBottomAction",
            "touchThreeFingerSwipe",
            "touchThreeFingerVertical",
            "touchFourFingerTap",
        ):
            val = str(raw.get(key) or DEFAULT_SETTINGS[key]).strip().lower()
            cfg[key] = val if val in VALID_TOUCH_ACTIONS else DEFAULT_SETTINGS[key]
    except (OSError, json.JSONDecodeError):
        pass
    return cfg


def _rotate_coords(nx: float, ny: float, transform: int) -> tuple[float, float]:
    t = transform % 4
    if t == 1:
        return 1.0 - ny, nx
    if t == 2:
        return 1.0 - nx, 1.0 - ny
    if t == 3:
        return ny, 1.0 - nx
    return nx, ny


class TouchDaemon:
    def __init__(self) -> None:
        self.selector = selectors.DefaultSelector()
        self.running = True
        self.settings = _load_touch_settings()
        self._settings_mtime: float = self._read_settings_mtime()

        self.device: Any = None
        self.device_path: str = ""
        self.device_name: str = ""
        self.min_x: int = 0
        self.max_x: int = 1
        self.min_y: int = 0
        self.max_y: int = 1

        self.evdev_available: bool = False
        self._perm_warned: bool = False
        self._backoff_sec: int = 15
        self._next_scan_at: float = 0.0
        self._last_error: str = ""

        # Cached Hyprland orientation fallback (only queried if tablet-state file absent)
        self._cached_transform: int = 0
        self._cached_transform_at: float = 0.0

        # Multi-touch slot state
        self._current_slot: int = 0
        self._slots: dict[int, dict[str, float]] = {}
        self._gesture_active: bool = False
        self._gesture_start_time: float = 0.0
        self._gesture_peak_fingers: int = 0
        self._gesture_start_centroid: tuple[float, float] = (0.0, 0.0)
        self._gesture_last_centroid: tuple[float, float] = (0.0, 0.0)
        self._gesture_max_move: float = 0.0
        self._gesture_fired: bool = False
        self._gesture_suppressed: bool = False
        self._last_dispatch_at: float = 0.0

        self._sock_server: socket.socket | None = None
        self._setup_control_socket()
        self._discover_touchscreen()

    def _read_settings_mtime(self) -> float:
        try:
            return SETTINGS_PATH.stat().st_mtime
        except OSError:
            return 0.0

    def _refresh_settings_if_changed(self) -> None:
        mtime = self._read_settings_mtime()
        if mtime != self._settings_mtime:
            self._settings_mtime = mtime
            self.settings = _load_touch_settings()

    def _get_transform(self) -> int:
        now = time.monotonic()
        if TABLET_STATE_PATH.is_file():
            try:
                data = json.loads(TABLET_STATE_PATH.read_text(encoding="utf-8", errors="replace"))
                if isinstance(data, dict) and isinstance(data.get("transform"), (int, float)):
                    t = max(0, min(3, int(data["transform"])))
                    self._cached_transform = t
                    self._cached_transform_at = now
                    return t
            except (OSError, json.JSONDecodeError, ValueError):
                pass

        if now - self._cached_transform_at < 10.0:
            return self._cached_transform

        self._cached_transform_at = now
        rc, out, _ = _run_cmd(["hyprctl", "monitors", "all", "-j"], timeout=1.5)
        if rc == 0 and out:
            try:
                mons = json.loads(out)
                if isinstance(mons, list):
                    for m in mons:
                        if isinstance(m, dict) and str(m.get("name", "")).startswith("eDP"):
                            self._cached_transform = max(0, min(3, int(m.get("transform", 0))))
                            break
            except (json.JSONDecodeError, ValueError, TypeError):
                pass
        return self._cached_transform

    def _is_pen_in_proximity(self) -> bool:
        if not STYLUS_STATE_PATH.is_file():
            return False
        try:
            data = json.loads(STYLUS_STATE_PATH.read_text(encoding="utf-8", errors="replace"))
            if not isinstance(data, dict):
                return False
            if data.get("inProximity") is True:
                return True
            # Brief 250ms palm rejection cooldown after pen leaves proximity
            left_at = float(data.get("leftAt") or 0.0)
            if left_at > 0 and (time.time() - left_at) < 0.25:
                return True
        except (OSError, json.JSONDecodeError, ValueError, TypeError):
            pass
        return False

    def _close_device(self) -> None:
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

    def _discover_touchscreen(self) -> None:
        self._close_device()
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
                abs_caps = dict(caps.get(ecodes.EV_ABS, []))
                props = dev.input_props() if hasattr(dev, "input_props") else []
                has_mt = ecodes.ABS_MT_POSITION_X in abs_caps and ecodes.ABS_MT_POSITION_Y in abs_caps
                is_direct = ecodes.INPUT_PROP_DIRECT in props
                if not (has_mt and is_direct):
                    dev.close()
                    continue
                name_low = (dev.name or "").lower()
                # Ignore stylus devices that also advertise direct prop
                key_caps = caps.get(ecodes.EV_KEY, [])
                if ecodes.BTN_TOOL_PEN in key_caps and "finger" not in name_low and "touch" not in name_low:
                    dev.close()
                    continue

                score = 1
                if "finger" in name_low:
                    score += 4
                if "wacom" in name_low:
                    score += 3
                if "touchscreen" in name_low:
                    score += 2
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
            x_info = abs_caps[ecodes.ABS_MT_POSITION_X]
            y_info = abs_caps[ecodes.ABS_MT_POSITION_Y]
            self.device = best_dev
            self.device_path = best_dev.path
            self.device_name = best_dev.name or Path(best_dev.path).name
            self.min_x = int(x_info.min)
            self.max_x = max(self.min_x + 1, int(x_info.max))
            self.min_y = int(y_info.min)
            self.max_y = max(self.min_y + 1, int(y_info.max))
            self.evdev_available = True
            self._perm_warned = False
            self._backoff_sec = 15
            self._next_scan_at = 0.0
            self._last_error = ""
            self.selector.register(best_dev.fd, selectors.EVENT_READ, data="evdev")
            return

        if perm_denied:
            self._last_error = "Permission denied on /dev/input/event* (input group takes effect after reboot/re-login)"
            if not self._perm_warned:
                self._perm_warned = True
                sys.stderr.write(f"[reticle_touch_daemon] {self._last_error}\n")
                sys.stderr.flush()
            self._next_scan_at = time.monotonic() + self._backoff_sec
            self._backoff_sec = min(120, self._backoff_sec * 2)
        else:
            self._last_error = "No direct multi-touch touchscreen found"
            self._next_scan_at = time.monotonic() + 10.0

    def _reset_gesture(self) -> None:
        self._slots.clear()
        self._gesture_active = False
        self._gesture_peak_fingers = 0
        self._gesture_max_move = 0.0
        self._gesture_fired = False
        self._gesture_suppressed = False

    def _norm_slot_xy(self, slot: dict[str, float], transform: int) -> tuple[float, float]:
        nx = (slot["raw_x"] - self.min_x) / float(self.max_x - self.min_x)
        ny = (slot["raw_y"] - self.min_y) / float(self.max_y - self.min_y)
        nx = max(0.0, min(1.0, nx))
        ny = max(0.0, min(1.0, ny))
        return _rotate_coords(nx, ny, transform)

    def _dispatch_action(self, action: str, *, direction: str = "") -> None:
        now = time.monotonic()
        if (now - self._last_dispatch_at) < 0.18:
            return
        act = str(action or "none").strip().lower()
        if act == "none":
            return

        self._last_dispatch_at = now
        if act == "controlcenter":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "controlcenter", "toggle"])
        elif act == "notifications":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "island", "expand", "notifications"])
        elif act == "launcher":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "launcher", "toggle"])
        elif act == "osk":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "osk", "toggle"])
        elif act == "clipboard":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "clipboard", "toggle"])
        elif act == "screenshot_region":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "screenshot", "region"])
        elif act == "radial_menu":
            _run_detached(["qs", "-c", "reticle", "ipc", "call", "stylusmenu", "toggle"])
        elif act == "workspace":
            target = "r+1" if direction == "left" else "r-1"
            _run_detached(["hyprctl", "eval", f'hl.dispatch(hl.dsp.focus({{ workspace = "{target}" }}))'])
        elif act == "maximize_dismiss":
            if direction == "up":
                _run_detached(["hyprctl", "eval", "hl.dispatch(hl.dsp.window.fullscreen({ mode = 1 }))"])
            else:
                _run_detached(["qs", "-c", "reticle", "ipc", "call", "controlcenter", "close"])
                _run_detached(["qs", "-c", "reticle", "ipc", "call", "launcher", "close"])
                _run_detached(["qs", "-c", "reticle", "ipc", "call", "stylusmenu", "close"])

    def _on_syn_report(self) -> None:
        self._refresh_settings_if_changed()
        if not self.settings.get("touchGesturesEnabled", True):
            if not self._slots:
                self._reset_gesture()
            return

        if self._is_pen_in_proximity():
            self._gesture_suppressed = True

        active_count = len(self._slots)
        if active_count > 0:
            transform = self._get_transform()
            coords = [self._norm_slot_xy(s, transform) for s in self._slots.values()]
            cx = sum(p[0] for p in coords) / len(coords)
            cy = sum(p[1] for p in coords) / len(coords)

            if not self._gesture_active:
                self._gesture_active = True
                self._gesture_start_time = time.monotonic()
                self._gesture_peak_fingers = active_count
                self._gesture_start_centroid = (cx, cy)
                self._gesture_last_centroid = (cx, cy)
                self._gesture_max_move = 0.0
                self._gesture_fired = False
            else:
                if active_count > self._gesture_peak_fingers:
                    self._gesture_peak_fingers = active_count
                    # Re-anchor centroid when additional fingers settle quickly (within 140ms)
                    if (time.monotonic() - self._gesture_start_time) < 0.14:
                        self._gesture_start_centroid = (cx, cy)
                self._gesture_last_centroid = (cx, cy)
                dist = ((cx - self._gesture_start_centroid[0]) ** 2 + (cy - self._gesture_start_centroid[1]) ** 2) ** 0.5
                if dist > self._gesture_max_move:
                    self._gesture_max_move = dist

            if self._gesture_suppressed or self._gesture_fired:
                return

            preset = SENSITIVITY_PRESETS.get(self.settings["touchGestureSensitivity"], SENSITIVITY_PRESETS["balanced"])
            sx, sy = self._gesture_start_centroid
            dx = cx - sx
            dy = cy - sy

            # 1-finger edge swipes (never hijack normal middle-of-screen scrolling/taps)
            if self._gesture_peak_fingers == 1:
                if sy <= preset["edge"] and dy >= preset["edge_swipe"] and abs(dy) > 1.3 * abs(dx):
                    self._gesture_fired = True
                    if sx >= 0.65:
                        self._dispatch_action(self.settings["touchTopRightAction"], direction="down")
                    else:
                        self._dispatch_action(self.settings["touchTopLeftAction"], direction="down")
                    return
                if sy >= (1.0 - preset["edge"]) and dy <= -preset["edge_swipe"] and abs(dy) > 1.3 * abs(dx):
                    self._gesture_fired = True
                    self._dispatch_action(self.settings["touchBottomAction"], direction="up")
                    return

            # 3-finger horizontal / vertical swipes
            if self._gesture_peak_fingers == 3 and active_count == 3:
                if abs(dx) >= preset["multi_swipe"] and abs(dx) > 1.35 * abs(dy):
                    self._gesture_fired = True
                    self._dispatch_action(
                        self.settings["touchThreeFingerSwipe"],
                        direction="left" if dx < 0 else "right",
                    )
                    return
                if abs(dy) >= preset["multi_swipe"] and abs(dy) > 1.35 * abs(dx):
                    self._gesture_fired = True
                    self._dispatch_action(
                        self.settings["touchThreeFingerVertical"],
                        direction="up" if dy < 0 else "down",
                    )
                    return
            return

        # All fingers lifted (SYN_REPORT with 0 active slots)
        if self._gesture_active and not self._gesture_suppressed and not self._gesture_fired:
            preset = SENSITIVITY_PRESETS.get(self.settings["touchGestureSensitivity"], SENSITIVITY_PRESETS["balanced"])
            elapsed_ms = (time.monotonic() - self._gesture_start_time) * 1000.0
            if (
                self._gesture_peak_fingers == 4
                and self._gesture_max_move <= preset["tap_slop"]
                and elapsed_ms <= preset["tap_max_ms"]
            ):
                self._dispatch_action(self.settings["touchFourFingerTap"])

        self._reset_gesture()

    def _on_evdev_readable(self) -> None:
        if self.device is None:
            return
        try:
            for ev in self.device.read():
                if ev.type == ecodes.EV_ABS:
                    if ev.code == ecodes.ABS_MT_SLOT:
                        self._current_slot = int(ev.value)
                    elif ev.code == ecodes.ABS_MT_TRACKING_ID:
                        if ev.value >= 0:
                            slot = self._slots.get(self._current_slot)
                            if slot is None:
                                self._slots[self._current_slot] = {
                                    "raw_x": float(self.min_x),
                                    "raw_y": float(self.min_y),
                                }
                        else:
                            self._slots.pop(self._current_slot, None)
                    elif ev.code == ecodes.ABS_MT_POSITION_X:
                        slot = self._slots.setdefault(
                            self._current_slot,
                            {"raw_x": float(ev.value), "raw_y": float(self.min_y)},
                        )
                        slot["raw_x"] = float(ev.value)
                    elif ev.code == ecodes.ABS_MT_POSITION_Y:
                        slot = self._slots.setdefault(
                            self._current_slot,
                            {"raw_x": float(self.min_x), "raw_y": float(ev.value)},
                        )
                        slot["raw_y"] = float(ev.value)
                elif ev.type == ecodes.EV_SYN and ev.code == ecodes.SYN_REPORT:
                    self._on_syn_report()
        except BlockingIOError:
            return
        except OSError:
            self._reset_gesture()
            self._close_device()
            self._next_scan_at = time.monotonic() + 2.0

    def snapshot(self) -> dict[str, Any]:
        return {
            "daemonRunning": True,
            "evdevAvailable": self.evdev_available,
            "devicePath": self.device_path,
            "deviceName": self.device_name,
            "enabled": bool(self.settings.get("touchGesturesEnabled", True)),
            "sensitivity": self.settings.get("touchGestureSensitivity", "balanced"),
            "transform": self._get_transform(),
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
                self.settings = _load_touch_settings()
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

    def run(self) -> int:
        try:
            while self.running:
                timeout: float | None = None
                if not self.evdev_available and self._next_scan_at > 0:
                    timeout = max(0.2, self._next_scan_at - time.monotonic())
                events = self.selector.select(timeout=timeout)
                for key, _ in events:
                    if key.data == "evdev":
                        self._on_evdev_readable()
                    elif key.data == "sock":
                        self._on_sock_accept()
                if not self.evdev_available and self._next_scan_at > 0 and time.monotonic() >= self._next_scan_at:
                    self._discover_touchscreen()
        finally:
            self.shutdown()
        return 0

    def shutdown(self) -> None:
        self._close_device()
        if self._sock_server is not None:
            try:
                self.selector.unregister(self._sock_server.fileno())
            except Exception:
                pass
            try:
                self._sock_server.close()
            except OSError:
                pass
            self._sock_server = None
        try:
            if SOCK_PATH.exists():
                SOCK_PATH.unlink()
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


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Reticle Shell Touchscreen Gesture Daemon")
    parser.add_argument("--daemon", action="store_true", help="Run event-driven daemon")
    parser.add_argument("--replace", action="store_true", help="Replace running daemon instance")
    parser.add_argument("--status", action="store_true", help="Print JSON status")
    parser.add_argument("--reload-config", action="store_true", help="Reload settings.json in running daemon")
    args = parser.parse_args(argv[1:])

    if args.daemon:
        lock_fd = _acquire_lock(replace=args.replace)
        if lock_fd < 0:
            return 0
        daemon = TouchDaemon()

        def _stop(_sig: int, _frame: Any) -> None:
            daemon.running = False

        signal.signal(signal.SIGTERM, _stop)
        signal.signal(signal.SIGINT, _stop)
        try:
            return daemon.run()
        finally:
            try:
                os.close(lock_fd)
            except OSError:
                pass
            try:
                LOCK_PATH.unlink()
            except OSError:
                pass

    cmd = {"cmd": "reload_config"} if args.reload_config else {"cmd": "status"}
    resp = _send_socket_cmd(cmd)
    if resp is not None:
        print(json.dumps(resp, indent=2))
        return 0

    cfg = _load_touch_settings()
    print(json.dumps({
        "daemonRunning": False,
        "evdevAvailable": False,
        "devicePath": "",
        "deviceName": "",
        "enabled": cfg["touchGesturesEnabled"],
        "sensitivity": cfg["touchGestureSensitivity"],
        "error": "touch daemon not running",
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
