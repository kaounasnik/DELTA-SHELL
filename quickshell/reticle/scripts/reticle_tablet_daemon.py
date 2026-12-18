#!/usr/bin/env python3
"""Reticle Shell — 2-in-1 Tablet Mode & Auto-Rotation Daemon (Phase 10 Batch 1).

Event-driven (zero polling) daemon bridging:
  1. SW_TABLET_MODE hinge detection via evdev (/dev/input/event*)
  2. iio-sensor-proxy accelerometer orientation via D-Bus (net.hadess.SensorProxy)
  3. Verified Hyprland 0.57.2+ Lua runtime rotation (`hyprctl --batch eval ...`)
     on the built-in eDP-* panel + touch/tablet devices only, plus persistence
     in ~/.config/hypr/reticle-tablet-orientation.lua across `hyprctl reload`.
"""

from __future__ import annotations

import argparse
import errno
import fcntl
import glob
import json
import os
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

try:
    import dbus
    import dbus.mainloop.glib
    from gi.repository import GLib

    HAS_DBUS_GLIB = True
except ImportError:
    dbus = None  # type: ignore[assignment]
    GLib = None  # type: ignore[assignment]
    HAS_DBUS_GLIB = False

SENSOR_BUS_NAME = "net.hadess.SensorProxy"
SENSOR_OBJ_PATH = "/net/hadess/SensorProxy"
SENSOR_IFACE = "net.hadess.SensorProxy"
DBUS_PROPS_IFACE = "org.freedesktop.DBus.Properties"
LOGIN1_BUS_NAME = "org.freedesktop.login1"
LOGIN1_OBJ_PATH = "/org/freedesktop/login1"
LOGIN1_IFACE = "org.freedesktop.login1.Manager"

ORIENT_TO_TRANSFORM = {
    "normal": 0,
    "left-up": 1,
    "bottom-up": 2,
    "right-up": 3,
}
TRANSFORM_TO_ORIENT = {v: k for k, v in ORIENT_TO_TRANSFORM.items()}


def _runtime_dir() -> Path:
    base = os.environ.get("XDG_RUNTIME_DIR", "").strip()
    if base and Path(base).is_dir():
        return Path(base)
    return Path("/tmp")


def _config_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    return Path(os.path.expanduser(xdg)) if xdg else (Path.home() / ".config")


LOCK_PATH = _runtime_dir() / "reticle-tablet-daemon.lock"
SOCK_PATH = _runtime_dir() / "reticle-tablet-daemon.sock"
STATE_PATH = _runtime_dir() / "reticle-tablet-state.json"
SETTINGS_PATH = _config_dir() / "reticle" / "settings.json"
HYPR_DIR = _config_dir() / "hypr"
ORIENTATION_LUA_PATH = HYPR_DIR / "reticle-tablet-orientation.lua"


def _emit(obj: dict[str, Any]) -> None:
    try:
        sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def _parse_bool(raw: Any, default: bool = False) -> bool:
    if isinstance(raw, bool):
        return raw
    s = str(raw or "").strip().lower()
    if s in ("1", "true", "yes", "on"):
        return True
    if s in ("0", "false", "no", "off"):
        return False
    return default


def _lua_escape(value: str) -> str:
    return (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "")
    )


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


def _run_cmd(cmd: list[str], timeout: float = 3.0) -> tuple[int, str, str]:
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


def _is_lua_session() -> bool:
    return (HYPR_DIR / "hyprland.lua").is_file()


def _detect_panel_and_devices() -> dict[str, Any]:
    panel: dict[str, Any] | None = None
    rc, out, _ = _run_cmd(["hyprctl", "monitors", "all", "-j"])
    if rc == 0 and out:
        try:
            mons = json.loads(out)
            if isinstance(mons, list):
                for m in mons:
                    if not isinstance(m, dict):
                        continue
                    name = str(m.get("name") or "")
                    if name.startswith("eDP"):
                        panel = {
                            "name": name,
                            "width": int(m.get("width") or 1920),
                            "height": int(m.get("height") or 1200),
                            "refreshRate": float(m.get("refreshRate") or 60.0),
                            "x": int(m.get("x") or 0),
                            "y": int(m.get("y") or 0),
                            "scale": float(m.get("scale") or 1.0),
                            "transform": int(m.get("transform") or 0),
                            "disabled": bool(m.get("disabled", False)),
                        }
                        break
        except json.JSONDecodeError:
            pass

    touch_devices: list[str] = []
    tablet_devices: list[str] = []
    rc_d, out_d, _ = _run_cmd(["hyprctl", "devices", "-j"])
    if rc_d == 0 and out_d:
        try:
            devs = json.loads(out_d)
            if isinstance(devs, dict):
                for t in devs.get("touch") or []:
                    if isinstance(t, dict) and t.get("name"):
                        touch_devices.append(str(t["name"]))
                for tb in devs.get("tablets") or []:
                    if isinstance(tb, dict) and tb.get("name"):
                        tablet_devices.append(str(tb["name"]))
        except json.JSONDecodeError:
            pass

    return {
        "panel": panel,
        "touch_devices": touch_devices,
        "tablet_devices": tablet_devices,
    }


def _format_hz(hz: float) -> str:
    if hz <= 0:
        return "60"
    rounded = round(hz, 3)
    if abs(rounded - round(rounded)) < 0.0005:
        return str(int(round(rounded)))
    return f"{rounded:.3f}".rstrip("0").rstrip(".")


def _format_scale(scale: float) -> str:
    if scale <= 0:
        return "1.0"
    rounded = round(scale, 2)
    if abs(rounded - round(rounded)) < 0.005:
        return f"{int(round(rounded))}.0"
    return f"{rounded:.2f}".rstrip("0").rstrip(".")


def _build_transform_batch(
    panel: dict[str, Any],
    touch_devices: list[str],
    tablet_devices: list[str],
    transform: int,
) -> tuple[str, str]:
    t = max(0, min(3, int(transform)))
    safe_name = _lua_escape(panel["name"])
    mode = f"{panel['width']}x{panel['height']}@{_format_hz(panel['refreshRate'])}"
    pos = f"{panel['x']}x{panel['y']}"
    scale = _format_scale(panel["scale"])

    evals = [
        f'eval hl.monitor({{ output = "{safe_name}", mode = "{mode}", position = "{pos}", scale = {scale}, transform = {t} }})',
        f'eval hl.config({{ input = {{ touchdevice = {{ transform = {t}, output = "{safe_name}" }}, tablet = {{ transform = {t}, output = "{safe_name}" }} }} }})',
    ]
    seen: set[str] = set()
    for dev_name in [*touch_devices, *tablet_devices]:
        clean = str(dev_name or "").strip()
        if not clean or clean in seen:
            continue
        seen.add(clean)
        safe_dev = _lua_escape(clean)
        evals.append(f'eval hl.device({{ name = "{safe_dev}", transform = {t}, output = "{safe_name}" }})')

    return " ; ".join(evals), scale


def _render_orientation_lua(
    panel: dict[str, Any] | None,
    transform: int,
    touch_devices: list[str] | None = None,
    tablet_devices: list[str] | None = None,
) -> str:
    if not panel:
        return ""
    t = max(0, min(3, int(transform)))
    name = _lua_escape(panel["name"])
    dev_lines: list[str] = []
    seen: set[str] = set()
    for dev_name in [*(touch_devices or []), *(tablet_devices or [])]:
        clean = str(dev_name or "").strip()
        if not clean or clean in seen:
            continue
        seen.add(clean)
        safe_dev = _lua_escape(clean)
        dev_lines.append(f'hl.device({{ name = "{safe_dev}", transform = {t}, output = "{name}" }})')
    dev_block = ("\n" + "\n".join(dev_lines) + "\n") if dev_lines else ""

    if t == 0:
        return (
            "-- Managed by reticle_tablet_daemon.py (normal upright orientation)\n"
            'hl.config({ input = { touchdevice = { transform = 0 }, tablet = { transform = 0 } } })\n'
            + dev_block
        )

    mode = f"{panel['width']}x{panel['height']}@{_format_hz(panel['refreshRate'])}"
    pos = f"{panel['x']}x{panel['y']}"
    scale = _format_scale(panel["scale"])
    return (
        "-- Managed by reticle_tablet_daemon.py — preserves built-in panel rotation across hyprctl reload\n"
        "hl.monitor({\n"
        f'    output = "{name}",\n'
        f'    mode = "{mode}",\n'
        f'    position = "{pos}",\n'
        f"    scale = {scale},\n"
        f"    transform = {t},\n"
        "})\n\n"
        "hl.config({\n"
        "    input = {\n"
        "        touchdevice = {\n"
        f"            transform = {t},\n"
        f'            output = "{name}",\n'
        "        },\n"
        "        tablet = {\n"
        f"            transform = {t},\n"
        f'            output = "{name}",\n'
        "        },\n"
        "    },\n"
        "})\n"
        + dev_block
    )


def _write_orientation_lua(
    panel: dict[str, Any] | None,
    transform: int,
    touch_devices: list[str] | None = None,
    tablet_devices: list[str] | None = None,
) -> None:
    if not _is_lua_session() or not panel:
        return
    content = _render_orientation_lua(panel, transform, touch_devices, tablet_devices)
    if content:
        _atomic_write(ORIENTATION_LUA_PATH, content)


def apply_hyprland_transform(transform: int, *, dry_run: bool = False) -> tuple[bool, str, dict[str, Any]]:
    """Apply transform (0..3) exclusively to built-in eDP-* panel + touch/tablet devices."""
    t = max(0, min(3, int(transform)))
    hw = _detect_panel_and_devices()
    panel = hw["panel"]
    if not panel:
        return False, "No built-in eDP-* panel detected via hyprctl", hw

    mode = f"{panel['width']}x{panel['height']}@{_format_hz(panel['refreshRate'])}"
    pos = f"{panel['x']}x{panel['y']}"
    touch_devs = hw.get("touch_devices", [])
    tablet_devs = hw.get("tablet_devices", [])

    if _is_lua_session():
        batch_str, scale = _build_transform_batch(panel, touch_devs, tablet_devs, t)
        lua_preview = _render_orientation_lua(panel, t, touch_devs, tablet_devs)
        hw["dryRun"] = {
            "batch": batch_str,
            "lua": lua_preview,
            "scale": scale,
            "transform": t,
        }
        if dry_run:
            return True, "", hw
        rc, out, err = _run_cmd(["hyprctl", "--batch", batch_str], timeout=4.0)
        lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
        ok = rc == 0 and not err and all(ln == "ok" for ln in lines) and len(lines) > 0
        if not ok:
            return False, err or out or f"hyprctl --batch eval failed (rc={rc})", hw
        _write_orientation_lua(panel, t, touch_devs, tablet_devs)
        return True, "", hw

    scale = _format_scale(panel["scale"])
    if dry_run:
        hw["dryRun"] = {
            "spec": f"{panel['name']},{mode},{pos},{scale},transform,{t}",
            "transform": t,
        }
        return True, "", hw

    # Legacy hyprland.conf fallback (only if hyprland.lua is absent)
    spec = f"{panel['name']},{mode},{pos},{scale},transform,{t}"
    rc1, out1, err1 = _run_cmd(["hyprctl", "keyword", "monitor", spec])
    if rc1 != 0:
        return False, err1 or out1 or "hyprctl keyword monitor failed", hw
    _run_cmd(["hyprctl", "keyword", "input:touchdevice:transform", str(t)])
    _run_cmd(["hyprctl", "keyword", "input:tablet:transform", str(t)])
    return True, "", hw


def _load_persisted_settings() -> dict[str, Any]:
    defaults = {
        "tabletModeManual": False,
        "rotationLocked": False,
        "autoRotatePolicy": "tablet_only",
        "invertRotation": False,
    }
    if not SETTINGS_PATH.is_file():
        return defaults
    try:
        raw = json.loads(SETTINGS_PATH.read_text(encoding="utf-8", errors="replace"))
        if not isinstance(raw, dict):
            return defaults
        defaults["tabletModeManual"] = bool(raw.get("tabletModeManual", False))
        defaults["rotationLocked"] = bool(raw.get("rotationLocked", False))
        pol = str(raw.get("autoRotatePolicy") or "tablet_only").strip().lower()
        defaults["autoRotatePolicy"] = pol if pol in ("tablet_only", "always", "locked") else "tablet_only"
        defaults["invertRotation"] = bool(raw.get("invertRotation", False))
    except (OSError, json.JSONDecodeError):
        pass
    return defaults


def _acquire_lock(replace: bool) -> int:
    LOCK_PATH.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(str(LOCK_PATH), os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        if not replace:
            os.close(fd)
            return -1
        # Terminate existing holder gracefully and acquire lock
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


class TabletDaemon:
    def __init__(self) -> None:
        if not HAS_DBUS_GLIB:
            raise RuntimeError("python-dbus and PyGObject (GLib) are required")

        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        self.loop = GLib.MainLoop()
        self.bus = dbus.SystemBus()

        saved = _load_persisted_settings()
        self.hardware_tablet_mode: bool = False
        self.manual_tablet_mode: bool = saved["tabletModeManual"]
        self.rotation_locked: bool = saved["rotationLocked"]
        self.policy: str = saved["autoRotatePolicy"]
        self.invert_rotation: bool = saved["invertRotation"]

        self.current_transform: int = 0
        self.current_orientation: str = "normal"
        self.sensor_orientation: str = "normal"
        self.has_accelerometer: bool = False
        self.accel_claimed: bool = False
        self.evdev_available: bool = False
        self._evdev_perm_warned: bool = False
        self._evdev_backoff_sec: int = 15
        self._evdev_retry_id: int = 0

        self.panel_name: str = ""
        self.touch_devices: list[str] = []
        self.tablet_devices: list[str] = []

        self._evdev_devices: dict[int, tuple[Any, int]] = {}  # fd -> (InputDevice, watch_id)
        self._sock_server: socket.socket | None = None
        self._sock_watch_id: int = 0
        self._stdin_watch_id: int = 0
        self._stdin_buf: str = ""
        self._sensor_proxy: Any = None

        self._sync_hardware_snapshot()
        self._write_runtime_state()
        self._setup_dbus_signals()
        self._setup_control_socket()
        self._setup_stdin_watch()
        self._scan_evdev_switches()
        self._reconcile_sensor_claim(force_apply=False)

    @property
    def effective_tablet_mode(self) -> bool:
        return bool(self.hardware_tablet_mode or self.manual_tablet_mode)

    @property
    def auto_rotate_active(self) -> bool:
        if self.rotation_locked or self.policy == "locked":
            return False
        if self.policy == "always":
            return True
        return self.effective_tablet_mode

    def snapshot(self) -> dict[str, Any]:
        return {
            "event": "state",
            "hardwareTabletMode": self.hardware_tablet_mode,
            "manualTabletMode": self.manual_tablet_mode,
            "tabletMode": self.effective_tablet_mode,
            "rotationLocked": self.rotation_locked,
            "policy": self.policy,
            "autoRotateActive": self.auto_rotate_active,
            "invertRotation": self.invert_rotation,
            "orientation": self.current_orientation,
            "sensorOrientation": self.sensor_orientation,
            "transform": self.current_transform,
            "hasAccelerometer": self.has_accelerometer,
            "accelClaimed": self.accel_claimed,
            "evdevAvailable": self.evdev_available,
            "panelName": self.panel_name,
            "touchDevices": self.touch_devices,
            "tabletDevices": self.tablet_devices,
        }

    def _sync_hardware_snapshot(self) -> None:
        hw = _detect_panel_and_devices()
        panel = hw["panel"]
        if panel:
            self.panel_name = panel["name"]
            t = int(panel.get("transform", 0))
            self.current_transform = max(0, min(3, t))
            self.current_orientation = TRANSFORM_TO_ORIENT.get(self.current_transform, "normal")
        self.touch_devices = hw["touch_devices"]
        self.tablet_devices = hw["tablet_devices"]

    def _write_runtime_state(self) -> None:
        payload = {
            "transform": self.current_transform,
            "orientation": self.current_orientation,
            "tabletMode": self.effective_tablet_mode,
            "panelName": self.panel_name,
            "ts": time.time(),
        }
        try:
            _atomic_write(STATE_PATH, json.dumps(payload, separators=(",", ":")) + "\n")
        except OSError:
            pass

    def _close_evdev_watches(self) -> None:
        for fd, (dev, wid) in list(self._evdev_devices.items()):
            try:
                GLib.source_remove(wid)
            except Exception:
                pass
            try:
                dev.close()
            except Exception:
                pass
            self._evdev_devices.pop(fd, None)

    def _schedule_evdev_rescan(self, delay_sec: int) -> None:
        if self._evdev_retry_id:
            GLib.source_remove(self._evdev_retry_id)
            self._evdev_retry_id = 0

        def _retry() -> bool:
            self._evdev_retry_id = 0
            self._scan_evdev_switches()
            return False

        self._evdev_retry_id = GLib.timeout_add_seconds(max(1, delay_sec), _retry)

    def _scan_evdev_switches(self) -> None:
        if not HAS_EVDEV:
            self.evdev_available = False
            return

        self._close_evdev_watches()
        perm_denied = False
        found_switch = False
        any_tablet_active = False

        for path in sorted(glob.glob("/dev/input/event*")):
            try:
                dev = evdev.InputDevice(path)
            except PermissionError:
                perm_denied = True
                continue
            except OSError:
                continue

            try:
                caps = dev.capabilities()
                sw_caps = caps.get(ecodes.EV_SW, [])
                if ecodes.SW_TABLET_MODE not in sw_caps:
                    dev.close()
                    continue
                found_switch = True
                try:
                    if ecodes.SW_TABLET_MODE in dev.switches():
                        any_tablet_active = True
                except Exception:
                    pass
                fd = dev.fd
                wid = GLib.io_add_watch(
                    fd,
                    GLib.IO_IN | GLib.IO_ERR | GLib.IO_HUP,
                    self._on_evdev_readable,
                    fd,
                )
                self._evdev_devices[fd] = (dev, wid)
            except Exception:
                try:
                    dev.close()
                except Exception:
                    pass

        if found_switch:
            self.evdev_available = True
            self._evdev_perm_warned = False
            self._evdev_backoff_sec = 15
            changed = (self.hardware_tablet_mode != any_tablet_active)
            self.hardware_tablet_mode = any_tablet_active
            if changed:
                self._write_runtime_state()
                _emit({
                    "event": "tablet_mode",
                    "active": self.hardware_tablet_mode,
                    "source": "hardware",
                    "effective": self.effective_tablet_mode,
                })
                self._reconcile_sensor_claim(force_apply=True)
            return

        if perm_denied:
            self.evdev_available = False
            if not self._evdev_perm_warned:
                self._evdev_perm_warned = True
                msg = "Permission denied on /dev/input/event*; add user to input group and reboot/re-login for hardware SW_TABLET_MODE hinge detection."
                sys.stderr.write(f"[reticle_tablet_daemon] {msg}\n")
                sys.stderr.flush()
                _emit({"event": "warning", "code": "evdev_permission", "message": msg})
            self._schedule_evdev_rescan(self._evdev_backoff_sec)
            self._evdev_backoff_sec = min(120, self._evdev_backoff_sec * 2)
        else:
            # No SW_TABLET_MODE device present (e.g. workstation or suspended bus)
            self.evdev_available = False

    def _on_evdev_readable(self, source_fd: int, condition: int, fd: int) -> bool:
        entry = self._evdev_devices.get(fd)
        if not entry:
            return False
        dev, _ = entry
        if condition & (GLib.IO_ERR | GLib.IO_HUP):
            self._close_evdev_watches()
            self._schedule_evdev_rescan(2)
            return False

        try:
            for ev in dev.read():
                if ev.type == ecodes.EV_SW and ev.code == ecodes.SW_TABLET_MODE:
                    active = bool(ev.value)
                    if self.hardware_tablet_mode != active:
                        self.hardware_tablet_mode = active
                        self._write_runtime_state()
                        _emit({
                            "event": "tablet_mode",
                            "active": active,
                            "source": "hardware",
                            "effective": self.effective_tablet_mode,
                        })
                        self._reconcile_sensor_claim(force_apply=True)
                        _emit(self.snapshot())
        except BlockingIOError:
            return True
        except OSError:
            self._close_evdev_watches()
            self._schedule_evdev_rescan(2)
            return False
        return True

    def _setup_dbus_signals(self) -> None:
        self.bus.add_signal_receiver(
            self._on_sensor_props_changed,
            dbus_interface=DBUS_PROPS_IFACE,
            signal_name="PropertiesChanged",
            bus_name=SENSOR_BUS_NAME,
            path=SENSOR_OBJ_PATH,
        )
        self.bus.add_signal_receiver(
            self._on_sensor_name_owner_changed,
            dbus_interface="org.freedesktop.DBus",
            signal_name="NameOwnerChanged",
            arg0=SENSOR_BUS_NAME,
        )
        self.bus.add_signal_receiver(
            self._on_prepare_for_sleep,
            dbus_interface=LOGIN1_IFACE,
            signal_name="PrepareForSleep",
            bus_name=LOGIN1_BUS_NAME,
            path=LOGIN1_OBJ_PATH,
        )
        self._refresh_sensor_proxy_state()

    def _refresh_sensor_proxy_state(self) -> None:
        try:
            obj = self.bus.get_object(SENSOR_BUS_NAME, SENSOR_OBJ_PATH)
            self._sensor_proxy = dbus.Interface(obj, SENSOR_IFACE)
            props = dbus.Interface(obj, DBUS_PROPS_IFACE)
            self.has_accelerometer = bool(props.Get(SENSOR_IFACE, "HasAccelerometer"))
            orient = str(props.Get(SENSOR_IFACE, "AccelerometerOrientation") or "normal")
            if orient in ORIENT_TO_TRANSFORM:
                self.sensor_orientation = orient
        except Exception:
            self._sensor_proxy = None
            self.has_accelerometer = False
            self.accel_claimed = False

    def _on_sensor_name_owner_changed(self, _name: str, _old: str, new_owner: str) -> None:
        self.accel_claimed = False
        if new_owner:
            self._refresh_sensor_proxy_state()
            self._reconcile_sensor_claim(force_apply=False)
        else:
            self._sensor_proxy = None
            self.has_accelerometer = False
        _emit(self.snapshot())

    def _on_prepare_for_sleep(self, sleeping: bool) -> None:
        if not bool(sleeping):
            # Resume from suspend: reconnect evdev switches & sensor claim cleanly
            self._evdev_backoff_sec = 15
            self._schedule_evdev_rescan(1)
            GLib.timeout_add_seconds(1, self._post_resume_sensor_sync)

    def _post_resume_sensor_sync(self) -> bool:
        self._refresh_sensor_proxy_state()
        self._reconcile_sensor_claim(force_apply=True)
        _emit(self.snapshot())
        return False

    def _map_orientation_to_transform(self, orient: str) -> int:
        base = ORIENT_TO_TRANSFORM.get(str(orient).lower(), 0)
        if self.invert_rotation:
            if base == 1:
                return 3
            if base == 3:
                return 1
        return base

    def _apply_transform_and_emit(self, target_transform: int) -> bool:
        t = max(0, min(3, int(target_transform)))
        ok, err, hw = apply_hyprland_transform(t)
        if hw.get("panel"):
            self.panel_name = hw["panel"]["name"]
        self.touch_devices = hw.get("touch_devices", [])
        self.tablet_devices = hw.get("tablet_devices", [])
        if ok:
            self.current_transform = t
            self.current_orientation = TRANSFORM_TO_ORIENT.get(t, "normal")
            self._write_runtime_state()
            _emit({
                "event": "orientation",
                "orientation": self.current_orientation,
                "transform": self.current_transform,
                "panel": self.panel_name,
            })
            return True
        _emit({"event": "error", "message": err})
        return False

    def _reconcile_sensor_claim(self, *, force_apply: bool) -> None:
        want_claim = self.auto_rotate_active
        if want_claim and not self.accel_claimed:
            if self._sensor_proxy is None:
                self._refresh_sensor_proxy_state()
            if self._sensor_proxy is not None and self.has_accelerometer:
                try:
                    self._sensor_proxy.ClaimAccelerometer()
                    self.accel_claimed = True
                    props = dbus.Interface(
                        self.bus.get_object(SENSOR_BUS_NAME, SENSOR_OBJ_PATH),
                        DBUS_PROPS_IFACE,
                    )
                    orient = str(props.Get(SENSOR_IFACE, "AccelerometerOrientation") or "normal")
                    if orient in ORIENT_TO_TRANSFORM:
                        self.sensor_orientation = orient
                except Exception as exc:
                    _emit({"event": "error", "message": f"ClaimAccelerometer failed: {exc}"})
                    self.accel_claimed = False
        elif not want_claim and self.accel_claimed:
            self.release_accelerometer()

        if want_claim and force_apply and self.sensor_orientation in ORIENT_TO_TRANSFORM:
            target = self._map_orientation_to_transform(self.sensor_orientation)
            if target != self.current_transform:
                self._apply_transform_and_emit(target)

    def release_accelerometer(self) -> None:
        if self.accel_claimed and self._sensor_proxy is not None:
            try:
                self._sensor_proxy.ReleaseAccelerometer()
            except Exception:
                pass
        self.accel_claimed = False

    def _on_sensor_props_changed(
        self, iface: str, changed: dict[str, Any], _invalidated: list[str]
    ) -> None:
        if iface != SENSOR_IFACE:
            return
        if "HasAccelerometer" in changed:
            self.has_accelerometer = bool(changed["HasAccelerometer"])
        if "AccelerometerOrientation" in changed:
            orient = str(changed["AccelerometerOrientation"] or "normal").lower()
            if orient in ORIENT_TO_TRANSFORM:
                self.sensor_orientation = orient
                if self.auto_rotate_active:
                    target = self._map_orientation_to_transform(orient)
                    if target != self.current_transform:
                        self._apply_transform_and_emit(target)
                        _emit(self.snapshot())

    def handle_command(self, cmd: dict[str, Any]) -> dict[str, Any]:
        op = str(cmd.get("cmd") or "").strip().lower()
        if op == "status":
            self._sync_hardware_snapshot()
            return self.snapshot()
        if op == "set_lock":
            self.rotation_locked = _parse_bool(cmd.get("value"), self.rotation_locked)
            self._reconcile_sensor_claim(force_apply=True)
        elif op == "set_policy":
            pol = str(cmd.get("value") or "tablet_only").strip().lower()
            if pol in ("tablet_only", "always", "locked"):
                self.policy = pol
                self._reconcile_sensor_claim(force_apply=True)
        elif op == "set_tablet":
            self.manual_tablet_mode = _parse_bool(cmd.get("value"), self.manual_tablet_mode)
            self._write_runtime_state()
            self._reconcile_sensor_claim(force_apply=True)
        elif op == "invert":
            self.invert_rotation = _parse_bool(cmd.get("value"), self.invert_rotation)
            if self.auto_rotate_active and self.sensor_orientation in ORIENT_TO_TRANSFORM:
                target = self._map_orientation_to_transform(self.sensor_orientation)
                self._apply_transform_and_emit(target)
        elif op == "rotate":
            try:
                t = int(cmd.get("value", 0))
            except (TypeError, ValueError):
                return {"ok": False, "error": "Invalid transform value"}
            self._apply_transform_and_emit(t)
        else:
            return {"ok": False, "error": f"Unknown command: {op}"}

        snap = self.snapshot()
        _emit(snap)
        return snap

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
        self._sock_watch_id = GLib.io_add_watch(srv.fileno(), GLib.IO_IN, self._on_sock_accept)

    def _on_sock_accept(self, _fd: int, _cond: int) -> bool:
        if not self._sock_server:
            return False
        try:
            conn, _ = self._sock_server.accept()
        except OSError:
            return True
        try:
            conn.settimeout(1.0)
            data = conn.recv(4096).decode("utf-8", errors="replace").strip()
            resp: dict[str, Any]
            if data:
                payload = json.loads(data)
                resp = self.handle_command(payload if isinstance(payload, dict) else {})
            else:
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
        return True

    def _setup_stdin_watch(self) -> None:
        try:
            if sys.stdin.isatty():
                return
            fd = sys.stdin.fileno()
            flags = fcntl.fcntl(fd, fcntl.F_GETFL)
            fcntl.fcntl(fd, fcntl.F_SETFL, flags | os.O_NONBLOCK)
            self._stdin_watch_id = GLib.io_add_watch(
                fd, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, self._on_stdin_readable
            )
        except Exception:
            pass

    def _on_stdin_readable(self, fd: int, condition: int) -> bool:
        if condition & (GLib.IO_ERR | GLib.IO_HUP):
            return False
        try:
            chunk = os.read(fd, 4096)
        except BlockingIOError:
            return True
        except OSError:
            return False
        if not chunk:
            return False
        self._stdin_buf += chunk.decode("utf-8", errors="replace")
        while "\n" in self._stdin_buf:
            line, self._stdin_buf = self._stdin_buf.split("\n", 1)
            text = line.strip()
            if not text:
                continue
            try:
                payload = json.loads(text)
                if isinstance(payload, dict):
                    self.handle_command(payload)
            except json.JSONDecodeError:
                pass
        return True

    def run(self) -> int:
        _emit(self.snapshot())
        try:
            self.loop.run()
        finally:
            self.shutdown()
        return 0

    def shutdown(self) -> None:
        if self._evdev_retry_id:
            try:
                GLib.source_remove(self._evdev_retry_id)
            except Exception:
                pass
            self._evdev_retry_id = 0
        self._close_evdev_watches()
        self.release_accelerometer()
        if self._sock_watch_id:
            try:
                GLib.source_remove(self._sock_watch_id)
            except Exception:
                pass
            self._sock_watch_id = 0
        if self._sock_server:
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


def _send_socket_command(cmd: dict[str, Any]) -> dict[str, Any] | None:
    if not SOCK_PATH.exists():
        return None
    cli = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        cli.settimeout(2.5)
        cli.connect(str(SOCK_PATH))
        cli.sendall((json.dumps(cmd) + "\n").encode("utf-8"))
        chunks: list[bytes] = []
        while True:
            part = cli.recv(4096)
            if not part:
                break
            chunks.append(part)
            if b"\n" in part:
                break
        text = b"".join(chunks).decode("utf-8", errors="replace").strip()
        if not text:
            return None
        parsed = json.loads(text)
        return parsed if isinstance(parsed, dict) else None
    except (OSError, json.JSONDecodeError):
        return None
    finally:
        try:
            cli.close()
        except OSError:
            pass


def _offline_status() -> dict[str, Any]:
    saved = _load_persisted_settings()
    hw = _detect_panel_and_devices()
    panel = hw["panel"]
    transform = int(panel.get("transform", 0)) if panel else 0
    transform = max(0, min(3, transform))

    evdev_ok = False
    hw_tablet = False
    if HAS_EVDEV:
        for path in sorted(glob.glob("/dev/input/event*")):
            try:
                dev = evdev.InputDevice(path)
                try:
                    caps = dev.capabilities()
                    if ecodes.SW_TABLET_MODE in caps.get(ecodes.EV_SW, []):
                        evdev_ok = True
                        if ecodes.SW_TABLET_MODE in dev.switches():
                            hw_tablet = True
                finally:
                    dev.close()
            except Exception:
                continue

    has_accel = False
    sensor_orient = "normal"
    if HAS_DBUS_GLIB:
        try:
            bus = dbus.SystemBus()
            obj = bus.get_object(SENSOR_BUS_NAME, SENSOR_OBJ_PATH)
            props = dbus.Interface(obj, DBUS_PROPS_IFACE)
            has_accel = bool(props.Get(SENSOR_IFACE, "HasAccelerometer"))
            sensor_orient = str(props.Get(SENSOR_IFACE, "AccelerometerOrientation") or "normal")
        except Exception:
            pass

    manual = saved["tabletModeManual"]
    effective = bool(hw_tablet or manual)
    locked = saved["rotationLocked"]
    policy = saved["autoRotatePolicy"]
    auto_active = (not locked) and (policy == "always" or (policy == "tablet_only" and effective))

    return {
        "daemonRunning": False,
        "hardwareTabletMode": hw_tablet,
        "manualTabletMode": manual,
        "tabletMode": effective,
        "rotationLocked": locked,
        "policy": policy,
        "autoRotateActive": auto_active,
        "invertRotation": saved["invertRotation"],
        "orientation": TRANSFORM_TO_ORIENT.get(transform, "normal"),
        "sensorOrientation": sensor_orient,
        "transform": transform,
        "hasAccelerometer": has_accel,
        "evdevAvailable": evdev_ok,
        "panelName": panel["name"] if panel else "",
        "touchDevices": hw["touch_devices"],
        "tabletDevices": hw["tablet_devices"],
    }


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Reticle Shell 2-in-1 Tablet & Auto-Rotation Daemon")
    parser.add_argument("--daemon", action="store_true", help="Run event-driven daemon")
    parser.add_argument("--replace", action="store_true", help="Replace any running daemon instance")
    parser.add_argument("--status", action="store_true", help="Print JSON status")
    parser.add_argument("--set-lock", metavar="BOOL", help="Lock/unlock auto-rotation (true|false)")
    parser.add_argument("--set-policy", choices=["tablet_only", "always", "locked"], help="Set auto-rotate policy")
    parser.add_argument("--rotate", type=int, choices=[0, 1, 2, 3], help="Rotate built-in panel to transform 0..3")
    parser.add_argument("--invert", metavar="BOOL", help="Invert 90/270 accelerometer mapping (true|false)")
    parser.add_argument("--set-tablet", metavar="BOOL", help="Set manual tablet mode override (true|false)")
    parser.add_argument("--dry-run", action="store_true", help="Print interpolated Hyprland Lua batch/file without applying")
    args = parser.parse_args(argv[1:])

    if args.dry_run:
        target_t = args.rotate if args.rotate is not None else 0
        ok, err, hw = apply_hyprland_transform(target_t, dry_run=True)
        print(json.dumps({
            "ok": ok,
            "error": err,
            "panel": hw.get("panel"),
            "touchDevices": hw.get("touch_devices", []),
            "tabletDevices": hw.get("tablet_devices", []),
            "dryRun": hw.get("dryRun", {}),
        }, indent=2))
        return 0 if ok else 1

    if args.daemon:
        lock_fd = _acquire_lock(replace=args.replace)
        if lock_fd < 0:
            _emit({"event": "info", "message": "reticle_tablet_daemon already running"})
            return 0
        daemon = TabletDaemon()

        def _handle_sig(_signum: int, _frame: Any) -> None:
            if daemon.loop.is_running():
                GLib.idle_add(daemon.loop.quit)

        signal.signal(signal.SIGTERM, _handle_sig)
        signal.signal(signal.SIGINT, _handle_sig)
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

    cmds: list[dict[str, Any]] = []
    if args.set_lock is not None:
        cmds.append({"cmd": "set_lock", "value": _parse_bool(args.set_lock)})
    if args.set_policy is not None:
        cmds.append({"cmd": "set_policy", "value": args.set_policy})
    if args.invert is not None:
        cmds.append({"cmd": "invert", "value": _parse_bool(args.invert)})
    if args.set_tablet is not None:
        cmds.append({"cmd": "set_tablet", "value": _parse_bool(args.set_tablet)})
    if args.rotate is not None:
        cmds.append({"cmd": "rotate", "value": args.rotate})
    if args.status or not cmds:
        cmds.append({"cmd": "status"})

    last_resp: dict[str, Any] | None = None
    for cmd in cmds:
        resp = _send_socket_command(cmd)
        if resp is None:
            last_resp = None
            break
        resp["daemonRunning"] = True
        last_resp = resp

    if last_resp is not None:
        print(json.dumps(last_resp, indent=2))
        return 0

    # Offline fallback when daemon isn't running
    if args.rotate is not None:
        ok, err, _ = apply_hyprland_transform(args.rotate)
        if not ok:
            print(json.dumps({"ok": False, "error": err}, indent=2))
            return 1
    status = _offline_status()
    print(json.dumps(status, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
