#!/usr/bin/env python3
"""Reticle Shell — Zero-Dependency Power Management & Hypridle Orchestrator.

Subcommands:
  status
  set-profile <power-saver|balanced|performance>
  set-thresholds <start> <end>
  top-up-once
  generate-hypridle [--ac | --battery] [--no-restart]
  guarded-exec --kind <dim|screensaver|lock|suspend>
  guarded-resume --kind <dim>
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import shlex
import signal
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

UDEV_RULE_TARGET = Path("/etc/udev/rules.d/99-reticle-battery-thresholds.rules")
POWER_SUPPLY_ROOT = Path("/sys/class/power_supply")
VALID_PROFILES = ("power-saver", "balanced", "performance")

DEFAULT_POWER_SETTINGS: dict[str, Any] = {
    "powerManagementEnabled": True,
    "ac": {
        "dimSeconds": 300,
        "screensaverSeconds": 600,
        "lockSeconds": 660,
        "suspendSeconds": 0,
    },
    "battery": {
        "dimSeconds": 180,
        "screensaverSeconds": 300,
        "lockSeconds": 360,
        "suspendSeconds": 900,
    },
    "screensaverGraceEnabled": True,
    "screensaverGraceSeconds": 20,
    "lockBeforeSuspend": True,
    "inhibitOnAC": False,
    "inhibitFullscreen": True,
    "inhibitAudio": True,
    "chargeLimitEnabled": True,
    "chargeStartThreshold": 75,
    "chargeEndThreshold": 80,
    "topUpOnceActive": False,
    "topUpSavedStart": 75,
    "topUpSavedEnd": 80,
}


def config_base_dir() -> Path:
    xdg = os.environ.get("XDG_CONFIG_HOME", "").strip()
    if xdg:
        return Path(os.path.expanduser(xdg))
    return Path.home() / ".config"


def settings_json_path() -> Path:
    return config_base_dir() / "reticle" / "settings.json"


def hypridle_conf_path() -> Path:
    return config_base_dir() / "hypr" / "reticle-idle.conf"


def dim_marker_path() -> Path:
    uid = os.getuid() if hasattr(os, "getuid") else 0
    return Path(f"/tmp/reticle-idle-dimmed-{uid}")


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return ""


def _read_int(path: Path) -> int | None:
    raw = _read_text(path)
    if not raw:
        return None
    try:
        return int(raw)
    except ValueError:
        return None


def find_primary_battery() -> Path | None:
    if not POWER_SUPPLY_ROOT.is_dir():
        return None
    candidates: list[Path] = []
    for entry in sorted(POWER_SUPPLY_ROOT.iterdir()):
        if not entry.is_dir():
            continue
        name = entry.name
        stype = _read_text(entry / "type")
        if name.startswith("BAT") or stype == "Battery":
            candidates.append(entry)
    if not candidates:
        return None
    # Prefer a battery that exposes charge_control thresholds
    for bat in candidates:
        if (bat / "charge_control_start_threshold").exists() and (bat / "charge_control_end_threshold").exists():
            return bat
    return candidates[0]


def detect_ac_online() -> bool:
    if not POWER_SUPPLY_ROOT.is_dir():
        return True
    found_supply = False
    for entry in sorted(POWER_SUPPLY_ROOT.iterdir()):
        if not entry.is_dir():
            continue
        name = entry.name
        stype = _read_text(entry / "type")
        if (
            name.startswith(("AC", "ADP", "ucsi-source-psy-"))
            or stype in {"Mains", "USB", "USB_PD", "USB_C"}
        ):
            found_supply = True
            if _read_text(entry / "online") == "1":
                return True
    # If AC/Mains/USB-PD supply entries exist and none report online=1, definitively on battery
    if found_supply:
        return False
    # Desktop without AC/battery supply entries -> treated as AC online
    bat = find_primary_battery()
    if bat is None:
        return True
    # Fallback only when no AC supply sysfs entry exists
    status = _read_text(bat / "status")
    if status in {"Charging", "Full", "Not charging"}:
        return True
    return False


def get_power_profiles_status() -> dict[str, Any]:
    if not shutil.which("powerprofilesctl"):
        return {
            "available": False,
            "activeProfile": "balanced",
            "availableProfiles": [],
        }
    try:
        proc = subprocess.run(
            ["powerprofilesctl", "list"],
            capture_output=True,
            text=True,
            timeout=3,
        )
    except Exception:
        return {
            "available": False,
            "activeProfile": "balanced",
            "availableProfiles": [],
        }

    if proc.returncode != 0:
        return {
            "available": False,
            "activeProfile": "balanced",
            "availableProfiles": [],
        }

    active = "balanced"
    avail: list[str] = []
    for line in proc.stdout.splitlines():
        s = line.strip()
        is_active = s.startswith("*")
        if is_active:
            s = s[1:].strip()
        if s.endswith(":"):
            prof = s[:-1].strip()
            if prof in VALID_PROFILES:
                avail.append(prof)
                if is_active:
                    active = prof

    if not avail:
        try:
            g = subprocess.run(["powerprofilesctl", "get"], capture_output=True, text=True, timeout=2)
            if g.returncode == 0 and g.stdout.strip() in VALID_PROFILES:
                active = g.stdout.strip()
                avail = [active]
        except Exception:
            pass

    return {
        "available": len(avail) > 0,
        "activeProfile": active,
        "availableProfiles": avail,
    }


def find_hypridle_pids() -> list[int]:
    pids: list[int] = []
    my_pid = os.getpid()
    for proc_dir in glob.glob("/proc/[0-9]*"):
        pid_str = os.path.basename(proc_dir)
        try:
            pid = int(pid_str)
        except ValueError:
            continue
        if pid == my_pid:
            continue
        try:
            comm = Path(proc_dir, "comm").read_text(encoding="utf-8", errors="replace").strip()
            if comm != "hypridle":
                continue
            # Only manage processes belonging to our UID
            st = os.stat(proc_dir)
            if st.st_uid != os.getuid():
                continue
            pids.append(pid)
        except OSError:
            continue
    return pids


def stop_hypridle() -> bool:
    pids = find_hypridle_pids()
    if not pids:
        return True
    for pid in pids:
        try:
            os.kill(pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        except PermissionError:
            return False

    deadline = time.monotonic() + 1.5
    while time.monotonic() < deadline:
        alive = [p for p in pids if Path(f"/proc/{p}").exists()]
        if not alive:
            return True
        time.sleep(0.05)

    for pid in pids:
        try:
            if Path(f"/proc/{pid}").exists():
                os.kill(pid, signal.SIGKILL)
        except OSError:
            pass
    time.sleep(0.05)
    return len(find_hypridle_pids()) == 0


def start_hypridle(conf_path: Path) -> tuple[bool, str]:
    if not shutil.which("hypridle"):
        return False, "hypridle binary not found"
    stop_hypridle()
    try:
        with open(os.devnull, "rb") as devnull_in, open(os.devnull, "wb") as devnull_out:
            subprocess.Popen(
                ["hypridle", "-c", str(conf_path)],
                stdin=devnull_in,
                stdout=devnull_out,
                stderr=devnull_out,
                start_new_session=True,
                close_fds=True,
            )
    except Exception as exc:
        return False, f"Failed to launch hypridle: {exc}"

    # Verify hypridle stayed alive briefly
    time.sleep(0.15)
    if find_hypridle_pids():
        return True, ""
    return False, "hypridle exited immediately after launch"


def load_power_settings() -> dict[str, Any]:
    merged = json.loads(json.dumps(DEFAULT_POWER_SETTINGS))
    path = settings_json_path()
    if not path.is_file():
        return merged
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return merged
    if not isinstance(data, dict):
        return merged
    raw_power = data.get("power")
    if not isinstance(raw_power, dict):
        return merged

    for key in (
        "powerManagementEnabled",
        "screensaverGraceEnabled",
        "lockBeforeSuspend",
        "inhibitOnAC",
        "inhibitFullscreen",
        "inhibitAudio",
        "chargeLimitEnabled",
        "topUpOnceActive",
    ):
        if isinstance(raw_power.get(key), bool):
            merged[key] = raw_power[key]

    for key in (
        "screensaverGraceSeconds",
        "chargeStartThreshold",
        "chargeEndThreshold",
        "topUpSavedStart",
        "topUpSavedEnd",
    ):
        val = raw_power.get(key)
        if isinstance(val, (int, float)) and not isinstance(val, bool):
            merged[key] = int(round(val))

    for bucket in ("ac", "battery"):
        raw_b = raw_power.get(bucket)
        if isinstance(raw_b, dict):
            for tkey in ("dimSeconds", "screensaverSeconds", "lockSeconds", "suspendSeconds"):
                tval = raw_b.get(tkey)
                if isinstance(tval, (int, float)) and not isinstance(tval, bool):
                    merged[bucket][tkey] = max(0, int(round(tval)))

    return merged


def get_battery_threshold_info() -> dict[str, Any]:
    bat = find_primary_battery()
    if bat is None:
        return {
            "hasBattery": False,
            "batteryName": "",
            "batteryCapacity": 100,
            "batteryStatus": "AC",
            "supportsChargeThresholds": False,
            "chargeStartThreshold": 0,
            "chargeEndThreshold": 100,
            "chargeThresholdWritable": False,
            "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
            "startPath": "",
            "endPath": "",
        }

    start_path = bat / "charge_control_start_threshold"
    end_path = bat / "charge_control_end_threshold"
    supports = start_path.exists() and end_path.exists()
    start_val = _read_int(start_path) if supports else 0
    end_val = _read_int(end_path) if supports else 100
    writable = bool(supports and os.access(start_path, os.W_OK) and os.access(end_path, os.W_OK))
    cap = _read_int(bat / "capacity")
    status = _read_text(bat / "status") or "Unknown"

    return {
        "hasBattery": True,
        "batteryName": bat.name,
        "batteryCapacity": cap if cap is not None else 0,
        "batteryStatus": status,
        "supportsChargeThresholds": supports,
        "chargeStartThreshold": start_val if start_val is not None else 0,
        "chargeEndThreshold": end_val if end_val is not None else 100,
        "chargeThresholdWritable": writable,
        "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
        "startPath": str(start_path) if supports else "",
        "endPath": str(end_path) if supports else "",
    }


def write_thresholds_sysfs(start_val: int, end_val: int) -> dict[str, Any]:
    info = get_battery_threshold_info()
    if not info["supportsChargeThresholds"]:
        return {
            "ok": False,
            "error": "Battery charge thresholds are not supported by this hardware.",
            "supportsChargeThresholds": False,
        }

    if not (0 <= start_val <= 99 and 1 <= end_val <= 100 and start_val < end_val):
        return {
            "ok": False,
            "error": f"Invalid thresholds: start ({start_val}) must be less than end ({end_val}) within 0..100.",
            "supportsChargeThresholds": True,
        }

    start_path = Path(info["startPath"])
    end_path = Path(info["endPath"])
    cur_start = int(info["chargeStartThreshold"])
    cur_end = int(info["chargeEndThreshold"])

    # Order-safe write sequence so the kernel never returns EINVAL (start >= end) mid-transition:
    # If new_start >= cur_end, raise end first, then write start.
    # Otherwise, write start first, then write end.
    if start_val >= cur_end:
        steps = [(end_path, end_val), (start_path, start_val)]
    else:
        steps = [(start_path, start_val), (end_path, end_val)]

    direct_writable = os.access(start_path, os.W_OK) and os.access(end_path, os.W_OK)
    if direct_writable:
        try:
            for path, val in steps:
                path.write_text(f"{val}\n", encoding="utf-8")
            return {
                "ok": True,
                "start": _read_int(start_path) if _read_int(start_path) is not None else start_val,
                "end": _read_int(end_path) if _read_int(end_path) is not None else end_val,
                "previousStart": cur_start,
                "previousEnd": cur_end,
                "usedPkexec": False,
                "chargeThresholdWritable": True,
                "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
            }
        except OSError as exc:
            return {
                "ok": False,
                "error": f"Direct sysfs write failed: {exc}",
                "chargeThresholdWritable": False,
                "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
            }

    # Graceful fallback via pkexec tee when udev rule is not yet installed in /etc/udev/rules.d/
    if not shutil.which("pkexec"):
        return {
            "ok": False,
            "error": "Sysfs threshold files are not writable and pkexec is unavailable. Install udev rule via scripts/reticle-sync-configs --install-system.",
            "chargeThresholdWritable": False,
            "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
        }

    shell_cmds = " && ".join(
        f"printf '%s\\n' {shlex.quote(str(val))} | tee {shlex.quote(str(path))} >/dev/null"
        for path, val in steps
    )
    try:
        proc = subprocess.run(
            ["pkexec", "sh", "-c", shell_cmds],
            capture_output=True,
            text=True,
            timeout=60,
        )
    except subprocess.TimeoutExpired:
        return {
            "ok": False,
            "error": "Authentication timed out while updating battery thresholds.",
            "usedPkexec": True,
            "chargeThresholdWritable": False,
            "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
        }
    except Exception as exc:
        return {
            "ok": False,
            "error": f"Failed to invoke pkexec: {exc}",
            "usedPkexec": True,
            "chargeThresholdWritable": False,
            "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
        }

    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "").strip()
        if proc.returncode in (126, 127):
            err = "Authentication dismissed or denied."
        return {
            "ok": False,
            "error": err or f"pkexec exited with code {proc.returncode}",
            "usedPkexec": True,
            "chargeThresholdWritable": False,
            "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
        }

    return {
        "ok": True,
        "start": _read_int(start_path) if _read_int(start_path) is not None else start_val,
        "end": _read_int(end_path) if _read_int(end_path) is not None else end_val,
        "previousStart": cur_start,
        "previousEnd": cur_end,
        "usedPkexec": True,
        "chargeThresholdWritable": False,
        "udevRuleInstalled": UDEV_RULE_TARGET.is_file(),
    }


def is_fullscreen_active() -> bool:
    if not shutil.which("hyprctl"):
        return False
    try:
        proc = subprocess.run(
            ["hyprctl", "activewindow", "-j"],
            capture_output=True,
            text=True,
            timeout=2,
        )
        if proc.returncode != 0 or not proc.stdout.strip():
            return False
        win = json.loads(proc.stdout)
        if not isinstance(win, dict):
            return False
        fs = win.get("fullscreen", 0)
        fsc = win.get("fullscreenClient", 0)
        if isinstance(fs, bool) and fs:
            return True
        if isinstance(fs, int) and fs > 0:
            return True
        if isinstance(fsc, int) and fsc > 0:
            return True
    except Exception:
        return False
    return False


def is_audio_playing() -> bool:
    if shutil.which("pactl"):
        try:
            proc = subprocess.run(
                ["pactl", "list", "sink-inputs"],
                capture_output=True,
                text=True,
                timeout=2,
            )
            if proc.returncode == 0:
                in_block = False
                corked = True
                for line in proc.stdout.splitlines():
                    s = line.strip()
                    if s.startswith("Sink Input #"):
                        if in_block and not corked:
                            return True
                        in_block = True
                        corked = True
                    elif s.startswith("Corked:"):
                        corked = s.split(":", 1)[1].strip().lower() == "yes"
                if in_block and not corked:
                    return True
                return False
        except Exception:
            pass

    # Fallback: ALSA active playback subdevices
    for status_file in glob.glob("/proc/asound/card*/pcm*p/sub*/status"):
        if "RUNNING" in _read_text(Path(status_file)):
            return True
    return False


def should_inhibit_action(kind: str, cfg: dict[str, Any]) -> tuple[bool, str]:
    if kind == "suspend" and cfg.get("inhibitOnAC", False) and detect_ac_online():
        return True, "inhibitOnAC"
    if cfg.get("inhibitFullscreen", True) and is_fullscreen_active():
        return True, "inhibitFullscreen"
    if cfg.get("inhibitAudio", True) and is_audio_playing():
        return True, "inhibitAudio"
    return False, ""


def render_hypridle_config(cfg: dict[str, Any], ac_online: bool) -> tuple[str, bool, dict[str, int]]:
    enabled = bool(cfg.get("powerManagementEnabled", True))
    bucket_key = "ac" if ac_online else "battery"
    timers_raw = cfg.get(bucket_key, {}) if isinstance(cfg.get(bucket_key), dict) else {}

    dim_s = max(0, int(timers_raw.get("dimSeconds", 0) or 0))
    saver_s = max(0, int(timers_raw.get("screensaverSeconds", 0) or 0))
    lock_s = max(0, int(timers_raw.get("lockSeconds", 0) or 0))
    suspend_s = max(0, int(timers_raw.get("suspendSeconds", 0) or 0))

    if ac_online and cfg.get("inhibitOnAC", False):
        suspend_s = 0

    grace_enabled = bool(cfg.get("screensaverGraceEnabled", True))
    grace_s = max(5, min(300, int(cfg.get("screensaverGraceSeconds", 20) or 20)))

    # Conflict-free grace math: lock listener is emitted ONLY when lockSeconds > 0.
    # When screensaver & grace are active, guarantee at least (screensaverSeconds + graceSeconds)
    # unlocked screensaver time before arming lockSilent.
    effective_lock_s = 0
    if enabled and lock_s > 0:
        if saver_s > 0 and grace_enabled:
            effective_lock_s = max(lock_s, saver_s + grace_s)
        else:
            effective_lock_s = lock_s

    lock_before_suspend = bool(cfg.get("lockBeforeSuspend", True))
    should_lock_before_sleep = enabled and (lock_s > 0 or (suspend_s > 0 and lock_before_suspend))

    script_abs = str(Path(__file__).resolve())
    py_cmd = f"python3 {shlex.quote(script_abs)}"
    source_label = "Plugged In (AC)" if ac_online else "On Battery"

    general_lines = [
        "general {",
        "    lock_cmd = qs -c reticle ipc call lock lock",
    ]
    if should_lock_before_sleep:
        general_lines.append("    before_sleep_cmd = qs -c reticle ipc call lock lock")
    general_lines.extend([
        "    after_sleep_cmd = hyprctl dispatch dpms on",
        "    ignore_dbus_inhibit = false",
        "    ignore_systemd_inhibit = false",
        "}",
    ])

    lines: list[str] = [
        "# Reticle Shell — Managed Hypridle Configuration",
        "# Generated automatically by quickshell/reticle/scripts/power_manager.py",
        f"# Active Power Source: {source_label}",
        f"# Automation Enabled: {'yes' if enabled else 'no'}",
        "",
        *general_lines,
        "",
    ]

    effective_timers = {
        "dimSeconds": dim_s if enabled else 0,
        "screensaverSeconds": saver_s if enabled else 0,
        "lockSeconds": effective_lock_s if enabled else 0,
        "suspendSeconds": suspend_s if enabled else 0,
    }

    has_any_listener = False

    if enabled and dim_s > 0:
        has_any_listener = True
        lines.extend([
            f"# Dim display after {dim_s}s",
            "listener {",
            f"    timeout = {dim_s}",
            f"    on-timeout = {py_cmd} guarded-exec --kind dim",
            f"    on-resume = {py_cmd} guarded-resume --kind dim",
            "}",
            "",
        ])

    if enabled and saver_s > 0:
        has_any_listener = True
        lines.extend([
            f"# Start Reticle full-screen screensaver (screensaver start) after {saver_s}s",
            "listener {",
            f"    timeout = {saver_s}",
            f"    on-timeout = {py_cmd} guarded-exec --kind screensaver",
            "}",
            "",
        ])

    if enabled and effective_lock_s > 0:
        has_any_listener = True
        grace_note = (
            f" (includes {grace_s}s screensaver grace)"
            if (saver_s > 0 and grace_enabled and effective_lock_s > lock_s)
            else ""
        )
        lines.extend([
            f"# Arm Reticle lock screen silently (lock lockSilent) after {effective_lock_s}s{grace_note}",
            "listener {",
            f"    timeout = {effective_lock_s}",
            f"    on-timeout = {py_cmd} guarded-exec --kind lock",
            "}",
            "",
        ])

    if enabled and suspend_s > 0:
        has_any_listener = True
        lines.extend([
            f"# Suspend system after {suspend_s}s",
            "listener {",
            f"    timeout = {suspend_s}",
            f"    on-timeout = {py_cmd} guarded-exec --kind suspend",
            "}",
            "",
        ])

    if not has_any_listener:
        lines.extend([
            "# All idle timers are currently disabled (Everything Off).",
            "# hypridle daemon is kept stopped until at least one timer is enabled.",
            "",
        ])

    return "\n".join(lines), (enabled and has_any_listener), effective_timers


def cmd_status() -> int:
    pp = get_power_profiles_status()
    bat = get_battery_threshold_info()
    ac_online = detect_ac_online()
    pids = find_hypridle_pids()
    payload = {
        "ok": True,
        "powerProfilesAvailable": pp["available"],
        "activeProfile": pp["activeProfile"],
        "availableProfiles": pp["availableProfiles"],
        "acOnline": ac_online,
        "hasBattery": bat["hasBattery"],
        "batteryName": bat["batteryName"],
        "batteryCapacity": bat["batteryCapacity"],
        "batteryStatus": bat["batteryStatus"],
        "supportsChargeThresholds": bat["supportsChargeThresholds"],
        "chargeStartThreshold": bat["chargeStartThreshold"],
        "chargeEndThreshold": bat["chargeEndThreshold"],
        "chargeThresholdWritable": bat["chargeThresholdWritable"],
        "udevRuleInstalled": bat["udevRuleInstalled"],
        "hypridleInstalled": bool(shutil.which("hypridle")),
        "hypridleRunning": len(pids) > 0,
        "hypridlePids": pids,
        "hypridleConfigPath": str(hypridle_conf_path()),
    }
    print(json.dumps(payload, indent=2))
    return 0


def cmd_set_profile(profile: str) -> int:
    prof = profile.strip().lower()
    if prof not in VALID_PROFILES:
        print(json.dumps({"ok": False, "error": f"Invalid profile '{profile}'"}))
        return 2
    if not shutil.which("powerprofilesctl"):
        print(json.dumps({"ok": False, "error": "powerprofilesctl not installed"}))
        return 1
    try:
        proc = subprocess.run(["powerprofilesctl", "set", prof], capture_output=True, text=True, timeout=5)
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        return 1
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "").strip() or f"powerprofilesctl exited with {proc.returncode}"
        print(json.dumps({"ok": False, "error": err}))
        return 1
    print(json.dumps({"ok": True, "activeProfile": prof}))
    return 0


def cmd_set_thresholds(start_val: int, end_val: int) -> int:
    res = write_thresholds_sysfs(start_val, end_val)
    print(json.dumps(res))
    return 0 if res.get("ok") else 1


def cmd_top_up_once() -> int:
    info = get_battery_threshold_info()
    if not info["supportsChargeThresholds"]:
        print(json.dumps({"ok": False, "error": "Battery charge thresholds are not supported on this machine."}))
        return 1

    saved_start = int(info["chargeStartThreshold"])
    saved_end = int(info["chargeEndThreshold"])
    res = write_thresholds_sysfs(95, 100)
    res["savedStart"] = saved_start
    res["savedEnd"] = saved_end
    res["topUpOnceActive"] = bool(res.get("ok"))
    print(json.dumps(res))
    return 0 if res.get("ok") else 1


def cmd_generate_hypridle(force_source: str | None, no_restart: bool) -> int:
    cfg = load_power_settings()
    if force_source == "ac":
        ac_online = True
    elif force_source == "battery":
        ac_online = False
    else:
        ac_online = detect_ac_online()

    conf_text, should_run, effective_timers = render_hypridle_config(cfg, ac_online)
    conf_path = hypridle_conf_path()
    conf_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = conf_path.with_suffix(".conf.tmp")
    tmp_path.write_text(conf_text, encoding="utf-8")
    tmp_path.replace(conf_path)

    error_msg = ""
    running = len(find_hypridle_pids()) > 0
    if not no_restart:
        if should_run:
            ok, err = start_hypridle(conf_path)
            running = ok
            error_msg = err
        else:
            stop_hypridle()
            running = len(find_hypridle_pids()) > 0

    payload = {
        "ok": error_msg == "",
        "enabled": should_run,
        "activeSource": "ac" if ac_online else "battery",
        "timers": effective_timers,
        "configPath": str(conf_path),
        "hypridleRunning": running,
        "error": error_msg,
    }
    print(json.dumps(payload, indent=2))
    return 0 if payload["ok"] else 1


def cmd_guarded_exec(kind: str) -> int:
    cfg = load_power_settings()
    if not cfg.get("powerManagementEnabled", True):
        return 0
    inhibited, _reason = should_inhibit_action(kind, cfg)
    if inhibited:
        return 0

    if kind == "dim":
        if shutil.which("brightnessctl"):
            subprocess.run(["brightnessctl", "-s", "set", "20%"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                dim_marker_path().write_text("1\n", encoding="utf-8")
            except OSError:
                pass
    elif kind == "screensaver":
        if shutil.which("qs"):
            subprocess.run(["qs", "-c", "reticle", "ipc", "call", "screensaver", "start"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif kind == "lock":
        if shutil.which("qs"):
            subprocess.run(["qs", "-c", "reticle", "ipc", "call", "lock", "lockSilent"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif kind == "suspend":
        if shutil.which("systemctl"):
            subprocess.run(["systemctl", "suspend"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


def cmd_guarded_resume(kind: str) -> int:
    if kind == "dim":
        marker = dim_marker_path()
        if marker.exists():
            try:
                marker.unlink()
            except OSError:
                pass
            if shutil.which("brightnessctl"):
                subprocess.run(["brightnessctl", "-r"], check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Reticle Shell Power Manager & Hypridle Orchestrator")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("status", help="Return JSON status for power profiles, battery thresholds, and hypridle")

    p_prof = sub.add_parser("set-profile", help="Set active power profile via powerprofilesctl")
    p_prof.add_argument("profile", choices=VALID_PROFILES)

    p_thr = sub.add_parser("set-thresholds", help="Set battery charge start and end thresholds (order-safe)")
    p_thr.add_argument("start", type=int)
    p_thr.add_argument("end", type=int)

    sub.add_parser("top-up-once", help="Temporarily raise thresholds to 95/100 to top up battery to 100%%")

    p_gen = sub.add_parser("generate-hypridle", help="Render ~/.config/hypr/reticle-idle.conf and sync hypridle")
    src_grp = p_gen.add_mutually_exclusive_group()
    src_grp.add_argument("--ac", action="store_true", help="Force AC timer profile")
    src_grp.add_argument("--battery", action="store_true", help="Force Battery timer profile")
    p_gen.add_argument("--no-restart", action="store_true", help="Write config only without restarting hypridle")

    p_exec = sub.add_parser("guarded-exec", help="Execute an idle action after checking inhibition rules")
    p_exec.add_argument("--kind", required=True, choices=("dim", "screensaver", "lock", "suspend"))

    p_res = sub.add_parser("guarded-resume", help="Restore state on idle resume")
    p_res.add_argument("--kind", required=True, choices=("dim",))

    args = parser.parse_args(argv[1:])

    if args.command == "status":
        return cmd_status()
    if args.command == "set-profile":
        return cmd_set_profile(args.profile)
    if args.command == "set-thresholds":
        return cmd_set_thresholds(args.start, args.end)
    if args.command == "top-up-once":
        return cmd_top_up_once()
    if args.command == "generate-hypridle":
        force_src = "ac" if args.ac else ("battery" if args.battery else None)
        return cmd_generate_hypridle(force_src, args.no_restart)
    if args.command == "guarded-exec":
        return cmd_guarded_exec(args.kind)
    if args.command == "guarded-resume":
        return cmd_guarded_resume(args.kind)
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
