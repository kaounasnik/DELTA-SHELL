#!/usr/bin/env python3
"""Fast, zero-dependency system telemetry, config sync audit, and backup helper for Reticle Settings."""

from __future__ import annotations

import concurrent.futures
from datetime import datetime
import json
import os
from pathlib import Path
import re
import socket
import subprocess
import sys
import tarfile
from typing import Any


def resolve_repo_root() -> Path:
    candidate = Path(__file__).resolve().parents[3]
    if (candidate / ".git").exists():
        return candidate
    fallback = Path.home() / "reticle-shell"
    if (fallback / ".git").exists() or fallback.is_dir():
        return fallback
    return candidate


REPO_ROOT = resolve_repo_root()


def read_text(path: str | Path) -> str:
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return ""


def read_int(path: str | Path, default: int = -1) -> int:
    raw = read_text(path)
    if not raw:
        return default
    try:
        return int(raw)
    except ValueError:
        return default


def run_cmd(cmd: list[str], timeout: float = 2.0, cwd: Path | None = None) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(cwd) if cwd else None,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, "", str(exc)


def run_stdout(cmd: list[str], timeout: float = 2.0, cwd: Path | None = None) -> str:
    rc, out, _ = run_cmd(cmd, timeout=timeout, cwd=cwd)
    return out if rc == 0 else ""


def normalize_vendor(vendor: str) -> str:
    v = vendor.strip()
    low = v.lower()
    if low == "lenovo":
        return "Lenovo"
    if low.startswith("dell"):
        return "Dell"
    if low.startswith("hewlett-packard") or low == "hp":
        return "HP"
    if low.startswith("asustek") or low == "asus":
        return "ASUS"
    if low.startswith("micro-star") or low == "msi":
        return "MSI"
    if low.startswith("apple"):
        return "Apple"
    if low.startswith("framework"):
        return "Framework"
    return v


def is_placeholder(val: str) -> bool:
    low = val.strip().lower()
    return (
        not low
        or low in {"none", "n/a", "not specified", "default string", "system product name", "system version"}
        or "to be filled" in low
        or "o.e.m" in low
    )


def get_dmi_info() -> tuple[str, str, bool]:
    dmi = Path("/sys/class/dmi/id")
    vendor = normalize_vendor(read_text(dmi / "sys_vendor"))
    product_name = read_text(dmi / "product_name")
    product_ver = read_text(dmi / "product_version")
    bios_ver = re.sub(r"\s+", " ", read_text(dmi / "bios_version")).strip()
    bios_ver = re.sub(r"\s+\)", ")", bios_ver)
    chassis = read_int(dmi / "chassis_type", 0)

    chosen = ""
    if not is_placeholder(product_ver) and len(product_ver) >= 4 and not re.fullmatch(r"[\d.]+", product_ver):
        chosen = product_ver
    elif not is_placeholder(product_name):
        chosen = product_name
    elif not is_placeholder(product_ver):
        chosen = product_ver

    if vendor and chosen:
        model = chosen if chosen.lower().startswith(vendor.lower()) else f"{vendor} {chosen}"
    else:
        model = chosen or vendor or "Linux PC"

    is_laptop_chassis = chassis in {8, 9, 10, 14, 30, 31, 32}
    return model, bios_ver or "--", is_laptop_chassis


def get_os_name() -> str:
    raw = read_text("/etc/os-release")
    pretty = ""
    name = ""
    for line in raw.splitlines():
        if line.startswith("PRETTY_NAME="):
            pretty = line.split("=", 1)[1].strip().strip('"')
        elif line.startswith("NAME="):
            name = line.split("=", 1)[1].strip().strip('"')
    return pretty or name or "Linux"


def get_uptime() -> tuple[str, int]:
    raw = read_text("/proc/uptime")
    if not raw:
        return "--", 0
    try:
        secs = int(float(raw.split()[0]))
    except (ValueError, IndexError):
        return "--", 0

    days, rem = divmod(secs, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60

    parts: list[str] = []
    if days > 0:
        parts.append(f"{days}d")
    if hours > 0 or days > 0:
        parts.append(f"{hours}h")
    parts.append(f"{mins}m")
    return " ".join(parts), secs


def get_cpu_info() -> dict[str, Any]:
    raw = read_text("/proc/cpuinfo")
    model = ""
    threads = 0
    core_pairs: set[tuple[str, str]] = set()
    cur_phys = "0"
    cur_core = ""
    fallback_mhz = 0.0

    for line in raw.splitlines():
        if not line.strip():
            if cur_core:
                core_pairs.add((cur_phys, cur_core))
            cur_phys = "0"
            cur_core = ""
            continue
        if ":" not in line:
            continue
        key, val = line.split(":", 1)
        key = key.strip()
        val = val.strip()
        if key == "processor":
            threads += 1
        elif key == "model name" and not model:
            model = val
        elif key == "physical id":
            cur_phys = val
        elif key == "core id":
            cur_core = val
        elif key == "cpu MHz":
            try:
                mhz = float(val)
                if mhz > fallback_mhz:
                    fallback_mhz = mhz
            except ValueError:
                pass
    if cur_core:
        core_pairs.add((cur_phys, cur_core))

    model = re.sub(r"\(R\)|\(TM\)|CPU\s+", "", model)
    model = re.sub(r"\s+", " ", model).strip()

    max_khz = 0
    cpu_dir = Path("/sys/devices/system/cpu")
    try:
        for entry in cpu_dir.iterdir():
            if entry.name.startswith("cpu") and entry.name[3:].isdigit():
                khz = read_int(entry / "cpufreq/cpuinfo_max_freq", 0)
                if khz > max_khz:
                    max_khz = khz
    except OSError:
        pass

    max_mhz = round(max_khz / 1000.0) if max_khz > 0 else round(fallback_mhz)
    cores = len(core_pairs) if core_pairs else max(1, threads)
    return {
        "cpuModel": model or "Unknown CPU",
        "cpuCores": cores,
        "cpuThreads": max(1, threads),
        "cpuMaxMhz": int(max_mhz),
    }


def get_memory_info() -> dict[str, Any]:
    raw = read_text("/proc/meminfo")
    vals: dict[str, int] = {}
    for line in raw.splitlines():
        if ":" not in line:
            continue
        k, v = line.split(":", 1)
        parts = v.strip().split()
        if parts and parts[0].isdigit():
            vals[k.strip()] = int(parts[0])

    total_kb = vals.get("MemTotal", 0)
    avail_kb = vals.get("MemAvailable", vals.get("MemFree", 0))
    used_kb = max(0, total_kb - avail_kb)

    swap_total_kb = vals.get("SwapTotal", 0)
    swap_free_kb = vals.get("SwapFree", 0)
    swap_used_kb = max(0, swap_total_kb - swap_free_kb)

    gib = 1024.0 * 1024.0
    total_gb = round(total_kb / gib, 2)
    used_gb = round(used_kb / gib, 2)
    pct = round((used_kb / total_kb) * 100) if total_kb > 0 else 0

    return {
        "memoryTotalGb": total_gb,
        "memoryUsedGb": used_gb,
        "memoryPercent": int(pct),
        "swapTotalGb": round(swap_total_kb / gib, 2),
        "swapUsedGb": round(swap_used_kb / gib, 2),
    }


def get_battery_info() -> dict[str, Any] | None:
    ps_dir = Path("/sys/class/power_supply")
    if not ps_dir.is_dir():
        return None

    bat_dirs: list[Path] = []
    ac_online = False
    pd_watts = 0.0

    try:
        entries = sorted(ps_dir.iterdir(), key=lambda p: p.name)
    except OSError:
        return None

    for entry in entries:
        name = entry.name
        if name.startswith("BAT"):
            bat_dirs.append(entry)
        elif name.startswith(("AC", "ADP")):
            if read_int(entry / "online", 0) == 1:
                ac_online = True
        elif name.startswith("ucsi-source-psy"):
            if read_int(entry / "online", 0) == 1:
                ac_online = True
                v_max = read_int(entry / "voltage_max", 0)
                c_max = read_int(entry / "current_max", 0)
                v_now = read_int(entry / "voltage_now", 0)
                c_now = read_int(entry / "current_now", 0)
                w = (v_max * c_max) / 1e12 if (v_max > 0 and c_max > 0) else 0.0
                if w <= 0 and v_now > 0 and c_now > 0:
                    w = (v_now * c_now) / 1e12
                if w > pd_watts:
                    pd_watts = w

    if not bat_dirs:
        return None

    bat = bat_dirs[0]
    status = read_text(bat / "status") or "Unknown"
    capacity = read_int(bat / "capacity", -1)
    cycles = read_int(bat / "cycle_count", -1)

    e_full = read_int(bat / "energy_full", -1)
    e_design = read_int(bat / "energy_full_design", -1)
    e_now = read_int(bat / "energy_now", -1)

    if e_full > 0 and e_design > 0:
        cur_wh = e_full / 1e6
        design_wh = e_design / 1e6
        now_wh = (e_now / 1e6) if e_now >= 0 else 0.0
    else:
        c_full = read_int(bat / "charge_full", -1)
        c_design = read_int(bat / "charge_full_design", -1)
        c_now = read_int(bat / "charge_now", -1)
        v_design = read_int(bat / "voltage_min_design", read_int(bat / "voltage_now", 0))
        if c_full > 0 and c_design > 0 and v_design > 0:
            cur_wh = (c_full * v_design) / 1e12
            design_wh = (c_design * v_design) / 1e12
            now_wh = ((c_now * v_design) / 1e12) if c_now >= 0 else 0.0
        else:
            cur_wh = 0.0
            design_wh = 0.0
            now_wh = 0.0

    health_pct = round((cur_wh / design_wh) * 100.0, 1) if (cur_wh > 0 and design_wh > 0) else -1.0
    if health_pct > 100.0:
        health_pct = 100.0

    plugged = ac_online or status.lower() in {"charging", "full", "not charging"}

    return {
        "present": True,
        "name": bat.name,
        "capacity": capacity,
        "healthPercent": health_pct,
        "cycleCount": cycles,
        "currentWh": round(cur_wh, 2),
        "designWh": round(design_wh, 2),
        "energyNowWh": round(now_wh, 2),
        "status": status,
        "pluggedIn": plugged,
        "adapterWatts": round(pd_watts) if pd_watts > 0 else 0,
    }


def get_gpus() -> list[str]:
    slots: list[str] = []
    drm_dir = Path("/sys/class/drm")
    if drm_dir.is_dir():
        try:
            for card in sorted(drm_dir.iterdir(), key=lambda p: p.name):
                if not re.fullmatch(r"card\d+", card.name):
                    continue
                uevent = read_text(card / "device/uevent")
                for line in uevent.splitlines():
                    if line.startswith("PCI_SLOT_NAME="):
                        slot = line.split("=", 1)[1].strip()
                        if slot and slot not in slots:
                            slots.append(slot)
        except OSError:
            pass

    lines: list[str] = []
    if slots:
        for slot in slots:
            out = run_stdout(["lspci", "-s", slot, "-mm"])
            if out:
                lines.extend(out.splitlines())
    else:
        out = run_stdout(["lspci", "-mm"])
        if out:
            lines = [
                ln for ln in out.splitlines()
                if any(k in ln for k in ("VGA compatible controller", "3D controller", "Display controller"))
            ]

    gpus: list[str] = []
    for line in lines:
        parts = re.findall(r'"([^"]*)"', line)
        if len(parts) >= 3:
            vendor = parts[1].strip()
            device = parts[2].strip()
            vendor = re.sub(r"\s*Corporation$|\s*Inc\.$", "", vendor).strip()
            if vendor.lower().startswith("intel"):
                vendor = "Intel"
            elif vendor.lower().startswith("nvidia"):
                vendor = "NVIDIA"
            elif "amd" in vendor.lower() or "ati" in vendor.lower():
                vendor = "AMD"
            bracket = re.search(r"\[([^\]]+)\]", device)
            if bracket and not re.fullmatch(r"[0-9a-fA-F:]+", bracket.group(1)):
                clean_dev = bracket.group(1).strip()
            else:
                clean_dev = re.sub(r"\s*\(rev [^)]+\)", "", device).strip()
            label = clean_dev if clean_dev.lower().startswith(vendor.lower()) else f"{vendor} {clean_dev}".strip()
            if label and label not in gpus:
                gpus.append(label)
    if not gpus:
        plain = run_stdout(["lspci"])
        for line in plain.splitlines():
            if any(k in line for k in ("VGA compatible controller:", "3D controller:", "Display controller:")):
                desc = line.split(":", 2)[-1].strip()
                desc = re.sub(r"\s*\(rev [^)]+\)", "", desc).strip()
                if desc and desc not in gpus:
                    gpus.append(desc)
    return gpus or ["Integrated Graphics"]


def get_disks() -> list[dict[str, Any]]:
    out = run_stdout(["df", "-B1", "-P", "-T", "-x", "tmpfs", "-x", "devtmpfs", "-x", "squashfs", "-x", "overlay", "-x", "efivarfs"])
    if not out:
        return []

    disks: list[dict[str, Any]] = []
    seen_devs: set[str] = set()
    candidates: list[dict[str, Any]] = []

    for line in out.splitlines()[1:]:
        parts = line.split(None, 6)
        if len(parts) < 7:
            continue
        dev, fstype, total_s, used_s, _avail_s, pct_s, mount = parts
        if not dev.startswith("/dev/") or dev.startswith(("/dev/loop", "/dev/zram")):
            continue
        if mount.startswith(("/boot/efi", "/efi", "/var/cache", "/var/log", "/var/tmp", "/.snapshots")):
            continue
        try:
            total_b = int(total_s)
            used_b = int(used_s)
        except ValueError:
            continue
        if total_b < 512 * 1024 * 1024:
            continue
        pct_num = int(pct_s.rstrip("%")) if pct_s.rstrip("%").isdigit() else round((used_b / total_b) * 100)
        candidates.append({
            "device": dev,
            "mount": mount,
            "fs": fstype,
            "usedGb": round(used_b / (1024.0 ** 3), 1),
            "totalGb": round(total_b / (1024.0 ** 3), 1),
            "percent": int(pct_num),
        })

    def mount_rank(item: dict[str, Any]) -> tuple[int, int, str]:
        m = item["mount"]
        if m == "/":
            return (0, 0, m)
        if m == "/home":
            return (1, 0, m)
        if m == "/boot":
            return (3, 0, m)
        return (2, len(m), m)

    candidates.sort(key=mount_rank)
    for item in candidates:
        if item["device"] in seen_devs:
            continue
        seen_devs.add(item["device"])
        disks.append(item)

    return disks


def get_hyprland_version() -> str:
    raw = run_stdout(["hyprctl", "version"])
    if raw:
        first_line = raw.splitlines()[0].strip()
        m = re.match(r"^(Hyprland\s+v?[\d.]+(?:-[^\s]+)?)", first_line)
        if m:
            return m.group(1)
    ver_json = run_stdout(["hyprctl", "version", "-j"])
    if ver_json:
        try:
            data = json.loads(ver_json)
            tag = str(data.get("version") or data.get("tag") or "").lstrip("v").strip()
            if tag:
                return f"Hyprland {tag}"
        except json.JSONDecodeError:
            pass
    return "Hyprland"


def get_displays() -> list[dict[str, Any]]:
    mon_raw = run_stdout(["hyprctl", "monitors", "-j"])
    displays: list[dict[str, Any]] = []
    if not mon_raw:
        return displays
    try:
        mons = json.loads(mon_raw)
        if isinstance(mons, list):
            for m in mons:
                if not isinstance(m, dict):
                    continue
                w = int(m.get("width") or 0)
                h = int(m.get("height") or 0)
                hz = round(float(m.get("refreshRate") or 0.0), 1)
                scale = round(float(m.get("scale") or 1.0), 2)
                make = str(m.get("make") or "").strip()
                model = str(m.get("model") or "").strip()
                desc = f"{make} {model}".strip() if (make and model and not model.startswith(make)) else (model or make or str(m.get("description") or ""))
                displays.append({
                    "name": str(m.get("name") or ""),
                    "model": desc,
                    "width": w,
                    "height": h,
                    "res": f"{w}×{h}",
                    "refreshHz": hz,
                    "scale": scale,
                    "focused": bool(m.get("focused")),
                })
    except (json.JSONDecodeError, ValueError, TypeError):
        pass
    return displays


def get_quickshell_version() -> str:
    raw = run_stdout(["qs", "--version"], timeout=2.5)
    if raw:
        line = raw.splitlines()[0].strip()
        line = re.sub(r"\(revision\s*,\s*([^)]+)\)", r"(\1)", line)
        line = re.sub(r"\s*\(revision\s*\)", "", line).strip()
        return line or "Quickshell"
    pacman_local = Path("/var/lib/pacman/local")
    if pacman_local.is_dir():
        try:
            for prefix in ("quickshell-", "noctalia-qs-"):
                for entry in pacman_local.iterdir():
                    if entry.is_dir() and entry.name.startswith(prefix):
                        ver = re.sub(r"-\d+$", "", entry.name[len(prefix):])
                        return f"{prefix.rstrip('-')} {ver}"
        except OSError:
            pass
    return "Quickshell"


def get_git_info() -> dict[str, str]:
    if not (REPO_ROOT / ".git").exists():
        return {
            "reticleVersion": "v0.9",
            "gitCommit": "--",
            "gitBranch": "--",
        }
    tag = run_stdout(["git", "describe", "--tags", "--abbrev=0"], cwd=REPO_ROOT) or "v0.9"
    commit = run_stdout(["git", "rev-parse", "--short", "HEAD"], cwd=REPO_ROOT) or "--"
    branch = run_stdout(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=REPO_ROOT) or "--"
    return {
        "reticleVersion": tag,
        "gitCommit": commit,
        "gitBranch": branch,
    }


def get_packages_count() -> int:
    out = run_stdout(["pacman", "-Qq"])
    if out:
        return len(out.splitlines())
    pacman_local = Path("/var/lib/pacman/local")
    if pacman_local.is_dir():
        try:
            return sum(1 for p in pacman_local.iterdir() if p.is_dir())
        except OSError:
            pass
    return 0


def get_local_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.settimeout(0.1)
            s.connect(("1.1.1.1", 80))
            ip = s.getsockname()[0]
            if ip and not ip.startswith("127."):
                return ip
    except OSError:
        pass
    return "--"


def cmd_info() -> dict[str, Any]:
    uname = os.uname()
    hostname = socket.gethostname() or uname.nodename or "linux"
    device_model, bios_version, is_laptop_chassis = get_dmi_info()
    os_name = get_os_name()
    uptime_str, _uptime_secs = get_uptime()
    cpu_info = get_cpu_info()
    mem_info = get_memory_info()
    battery = get_battery_info()
    local_ip = get_local_ip()
    shell_name = os.path.basename(os.environ.get("SHELL", "").strip()) or "sh"

    with concurrent.futures.ThreadPoolExecutor(max_workers=7) as pool:
        fut_git = pool.submit(get_git_info)
        fut_gpus = pool.submit(get_gpus)
        fut_disks = pool.submit(get_disks)
        fut_hypr = pool.submit(get_hyprland_version)
        fut_displays = pool.submit(get_displays)
        fut_qs = pool.submit(get_quickshell_version)
        fut_pkgs = pool.submit(get_packages_count)

        git_info = fut_git.result()
        gpus = fut_gpus.result()
        disks = fut_disks.result()
        hypr_ver = fut_hypr.result()
        displays = fut_displays.result()
        qs_ver = fut_qs.result()
        packages_count = fut_pkgs.result()

    return {
        "ok": True,
        **git_info,
        "repoPath": str(REPO_ROOT),
        "hostname": hostname,
        "osName": os_name,
        "kernel": uname.release,
        "arch": uname.machine,
        "deviceModel": device_model,
        "biosVersion": bios_version,
        "isLaptop": bool(battery is not None or is_laptop_chassis),
        **cpu_info,
        "gpus": gpus,
        **mem_info,
        "hyprlandVersion": hypr_ver,
        "quickshellVersion": qs_ver,
        "shell": shell_name,
        "uptime": uptime_str,
        "localIp": local_ip,
        "packagesCount": packages_count,
        "disks": disks,
        "displays": displays,
        "battery": battery,
    }


def cmd_sync_diff() -> dict[str, Any]:
    sync_script = REPO_ROOT / "scripts" / "reticle-sync-configs"
    if not sync_script.is_file():
        return {
            "ok": False,
            "error": f"Sync script not found: {sync_script}",
            "synced": False,
            "okCount": 0,
            "driftCount": 0,
            "items": [],
            "exitCode": 1,
        }

    try:
        proc = subprocess.run(
            ["python3", str(sync_script), "--diff"],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            timeout=15.0,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as exc:
        return {
            "ok": False,
            "error": str(exc),
            "synced": False,
            "okCount": 0,
            "driftCount": 0,
            "items": [],
            "exitCode": 1,
        }

    items: list[dict[str, str]] = []
    bracket_re = re.compile(r"^(OK|DIFF|MISS|DRIFT|STALE)\s+\[([^\]]+)\]\s*(.*)$")
    bare_drift_re = re.compile(r"^(DRIFT|DIFF|MISS|STALE)\s+(.+)$")

    for raw_line in (proc.stdout or "").splitlines():
        if not raw_line.strip() or raw_line[0].isspace():
            continue
        m = bracket_re.match(raw_line)
        if m:
            items.append({
                "status": m.group(1),
                "id": m.group(2).strip(),
                "detail": m.group(3).strip(),
            })
            continue
        m2 = bare_drift_re.match(raw_line)
        if m2:
            items.append({
                "status": m2.group(1),
                "id": "legacy-drift",
                "detail": m2.group(2).strip(),
            })

    ok_count = sum(1 for item in items if item["status"] == "OK")
    drift_count = sum(1 for item in items if item["status"] != "OK")

    return {
        "ok": True,
        "synced": bool(drift_count == 0 and proc.returncode == 0),
        "okCount": ok_count,
        "driftCount": drift_count,
        "items": items,
        "exitCode": proc.returncode,
    }


def cmd_backup() -> dict[str, Any]:
    home = Path.home()
    stamp = datetime.now().strftime("%Y%m%d-%H%M")
    out_path = home / f"reticle-backup-{stamp}.tar.gz"
    tmp_path = home / f".reticle-backup-{stamp}.tar.gz.tmp"

    reticle_dir = home / ".config" / "reticle"
    backups_dir = (reticle_dir / "backups").resolve()
    hypr_dir = home / ".config" / "hypr"

    candidates: list[Path] = []
    seen: set[Path] = set()

    def add_candidate(p: Path) -> None:
        if not (p.is_file() or p.is_symlink()):
            return
        try:
            abs_p = Path(os.path.abspath(p))
        except OSError:
            return
        if abs_p not in seen:
            seen.add(abs_p)
            candidates.append(abs_p)

    if reticle_dir.is_dir():
        for root, dirs, files in os.walk(reticle_dir, followlinks=False):
            root_path = Path(root)
            # Exclude ~/.config/reticle/backups from recursive archiving
            dirs[:] = sorted(
                d for d in dirs
                if (root_path / d).resolve() != backups_dir
            )
            for fname in sorted(files):
                add_candidate(root_path / fname)

    if hypr_dir.is_dir():
        add_candidate(hypr_dir / "hyprland.lua")
        for p in sorted(hypr_dir.glob("reticle-*.lua")):
            add_candidate(p)
        for p in sorted(hypr_dir.glob("reticle-*.conf")):
            add_candidate(p)
        hypr_sub = hypr_dir / "config"
        if hypr_sub.is_dir():
            for p in sorted(hypr_sub.glob("*.lua")):
                add_candidate(p)

    file_count = 0
    try:
        with tarfile.open(tmp_path, "w:gz") as tar:
            for file_path in candidates:
                try:
                    arcname = file_path.relative_to(home).as_posix()
                except ValueError:
                    arcname = file_path.name
                tar.add(file_path, arcname=arcname, recursive=False)
                file_count += 1
        tmp_path.replace(out_path)
    except OSError as exc:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        return {"ok": False, "error": str(exc)}

    return {
        "ok": True,
        "path": str(out_path),
        "folder": str(out_path.parent),
        "filename": out_path.name,
        "sizeBytes": out_path.stat().st_size,
        "fileCount": file_count,
    }


def cmd_config_errors() -> dict[str, Any]:
    rc, out, err = run_cmd(["hyprctl", "configerrors"], timeout=2.5)
    if rc != 0 and err:
        return {
            "ok": False,
            "hasErrors": True,
            "errors": [err],
        }
    lines = [ln.strip() for ln in out.splitlines() if ln.strip()]
    return {
        "ok": True,
        "hasErrors": len(lines) > 0,
        "errors": lines,
    }


def main(argv: list[str]) -> int:
    subcmd = argv[1].strip() if len(argv) > 1 else "info"
    if subcmd == "info":
        payload = cmd_info()
    elif subcmd == "sync-diff":
        payload = cmd_sync_diff()
    elif subcmd == "backup":
        payload = cmd_backup()
    elif subcmd == "config-errors":
        payload = cmd_config_errors()
    else:
        payload = {"ok": False, "error": f"Unknown subcommand: {subcmd}"}
        sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
        return 1

    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    return 0 if payload.get("ok", True) else 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
