#!/usr/bin/env python3
"""One-shot branding, README, and hardware profile probe for Reticle Shell Center."""

from __future__ import annotations

import json
import os
import platform
import re
import subprocess
import sys
from pathlib import Path
from typing import Any


def read_text(path: str | Path) -> str:
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace").strip()
    except OSError:
        return ""


def read_int(path: str | Path, default: int = 0) -> int:
    raw = read_text(path)
    if not raw:
        return default
    try:
        return int(raw)
    except ValueError:
        return default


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


def get_dmi() -> dict[str, Any]:
    dmi = Path("/sys/class/dmi/id")
    vendor = normalize_vendor(read_text(dmi / "sys_vendor"))
    product_name = read_text(dmi / "product_name")
    product_ver = read_text(dmi / "product_version")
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

    short_model = chosen or model
    is_convertible_chassis = chassis in {30, 31, 32}
    is_laptop_chassis = chassis in {8, 9, 10, 14, 30, 31, 32}
    return {
        "vendor": vendor,
        "model": model,
        "shortModel": short_model,
        "chassisType": chassis,
        "isConvertibleChassis": is_convertible_chassis,
        "isLaptopChassis": is_laptop_chassis,
    }


def get_os_pretty() -> str:
    raw = read_text("/etc/os-release")
    for line in raw.splitlines():
        if line.startswith("PRETTY_NAME="):
            return line.split("=", 1)[1].strip().strip('"')
    return "CachyOS Linux"


def get_battery() -> dict[str, Any]:
    ps_dir = Path("/sys/class/power_supply")
    if not ps_dir.is_dir():
        return {"present": False, "name": "", "capacity": -1, "status": ""}
    try:
        for entry in sorted(ps_dir.iterdir()):
            if entry.name.startswith("BAT"):
                cap = read_int(entry / "capacity", -1)
                status = read_text(entry / "status") or "Present"
                return {
                    "present": True,
                    "name": entry.name,
                    "capacity": cap,
                    "status": status,
                }
    except OSError:
        pass
    return {"present": False, "name": "", "capacity": -1, "status": ""}


def get_keyboard_backlight() -> dict[str, Any]:
    leds_dir = Path("/sys/class/leds")
    if not leds_dir.is_dir():
        return {"present": False, "device": "", "maxBrightness": 0}
    try:
        for entry in sorted(leds_dir.iterdir()):
            if "kbd_backlight" in entry.name.lower():
                max_b = read_int(entry / "max_brightness", 0)
                return {
                    "present": True,
                    "device": entry.name,
                    "maxBrightness": max_b,
                }
    except OSError:
        pass
    return {"present": False, "device": "", "maxBrightness": 0}


def parse_input_devices() -> dict[str, Any]:
    raw = read_text("/proc/bus/input/devices")
    has_tablet_switch = False
    tablet_switch_device = ""
    has_wacom = False
    wacom_device = ""
    has_touchscreen = False
    touchscreen_device = ""

    blocks = raw.split("\n\n") if raw else []
    for block in blocks:
        name = ""
        sw_bits = 0
        prop_bits = 0
        for line in block.splitlines():
            if line.startswith("N: Name="):
                name = line.split("=", 1)[1].strip().strip('"')
            elif line.startswith("B: SW="):
                hex_part = line.split("=", 1)[1].strip().split()[-1]
                try:
                    sw_bits = int(hex_part, 16)
                except ValueError:
                    sw_bits = 0
            elif line.startswith("B: PROP="):
                hex_part = line.split("=", 1)[1].strip().split()[-1]
                try:
                    prop_bits = int(hex_part, 16)
                except ValueError:
                    prop_bits = 0

        low = name.lower()
        # SW_TABLET_MODE is bit 1 (0x2)
        if (sw_bits & 0x2) != 0:
            has_tablet_switch = True
            if not tablet_switch_device:
                tablet_switch_device = name

        # Wacom / Stylus / Pen digitizer
        if ("wacom" in low and "finger" not in low) or any(
            k in low for k in ("stylus", " pen", "digitizer", "eraser")
        ):
            if "touchpad" not in low:
                has_wacom = True
                if not wacom_device:
                    wacom_device = name

        # Touchscreen: direct-input finger/touchscreen (exclude touchpad/trackpoint/pen)
        is_direct = (prop_bits & 0x2) != 0
        if "touchpad" not in low and "trackpoint" not in low and "pen" not in low and "stylus" not in low:
            if (
                "touchscreen" in low
                or ("wacom" in low and "finger" in low)
                or ("elan" in low and "touch" in low)
                or ("goodix" in low and "touch" in low)
                or (is_direct and ("touch" in low or "finger" in low or "hid" in low))
            ):
                has_touchscreen = True
                if not touchscreen_device:
                    touchscreen_device = name

    return {
        "hasTabletSwitch": has_tablet_switch,
        "tabletSwitchDevice": tablet_switch_device,
        "hasWacom": has_wacom,
        "wacomDevice": wacom_device,
        "hasTouchscreen": has_touchscreen,
        "touchscreenDevice": touchscreen_device,
    }


def get_display_info() -> dict[str, Any]:
    try:
        proc = subprocess.run(
            ["hyprctl", "monitors", "-j"],
            capture_output=True,
            text=True,
            timeout=1.5,
            check=False,
        )
        if proc.returncode == 0 and proc.stdout.strip():
            monitors = json.loads(proc.stdout)
            if isinstance(monitors, list) and monitors:
                focused = next((m for m in monitors if m.get("focused")), monitors[0])
                w = int(focused.get("width", 0))
                h = int(focused.get("height", 0))
                hz = round(float(focused.get("refreshRate", 60.0)))
                scale = round(float(focused.get("scale", 1.0)), 2)
                return {
                    "name": str(focused.get("name", "")),
                    "resolution": f"{w}×{h} @ {hz}Hz" if w > 0 and h > 0 else "--",
                    "monitorScale": scale,
                    "monitorCount": len(monitors),
                }
    except (OSError, subprocess.SubprocessError, ValueError, json.JSONDecodeError):
        pass
    return {"name": "", "resolution": "--", "monitorScale": 1.0, "monitorCount": 1}


def build_hardware_summary() -> dict[str, Any]:
    dmi = get_dmi()
    bat = get_battery()
    kbd = get_keyboard_backlight()
    inp = parse_input_devices()
    disp = get_display_info()

    is_2in1 = (
        dmi["isConvertibleChassis"]
        or inp["hasTabletSwitch"]
        or (inp["hasWacom"] and inp["hasTouchscreen"])
        or ("yoga" in dmi["model"].lower())
    )
    is_laptop = bat["present"] or dmi["isLaptopChassis"] or is_2in1

    if is_2in1:
        form_factor = "2-in-1"
        short = dmi["shortModel"]
        if "yoga" in short.lower() and "thinkpad" in short.lower():
            badge = "ThinkPad Yoga · 2-in-1"
        elif len(short) <= 22:
            badge = f"{short} · 2-in-1"
        else:
            badge = "Convertible · 2-in-1"
    elif is_laptop:
        form_factor = "laptop"
        short = dmi["shortModel"]
        badge = f"{short} · Laptop" if len(short) <= 22 else "Mobile · Laptop"
    else:
        form_factor = "desktop"
        short = dmi["shortModel"]
        badge = f"{short} · Desktop" if len(short) <= 22 else "Workstation · Desktop"

    tips: list[dict[str, str]] = []
    if is_2in1:
        tips.append({
            "title": "2-in-1 Orientation & Pen",
            "detail": "Toggle Auto-Rotate from Control Center (Super) when folding into tent or tablet mode; Wacom stylus and touch gestures work natively on Wayland.",
        })
    if kbd["present"]:
        tips.append({
            "title": "Keyboard Backlight Sync",
            "detail": f"Hardware keys sync live with {kbd['device']} via UPower and surface in the Brightness island.",
        })
    if bat["present"]:
        tips.append({
            "title": "STRADA / SPORT / CORSA Power Modes",
            "detail": "Click the Battery island to switch PowerProfiles instantly between balanced mobility and full performance.",
        })
    else:
        tips.append({
            "title": "Workstation Telemetry & Fan Control",
            "detail": "Pin CPU, GPU, Memory, and Fan islands from Control Center (Super) for zero-bloat live hardware telemetry.",
        })
    tips.append({
        "title": "Quick Shell Navigation",
        "detail": "Tap Super for Control Center, Super+Space for the Pill Launcher, and '>' inside the launcher for Hot Settings.",
    })
    if disp["monitorScale"] > 1.05:
        tips.append({
            "title": "HiDPI Shell Scaling",
            "detail": f"Monitor scale is {disp['monitorScale']}×. Fine-tune Reticle's independent Qt scale safely in Reticle Settings → Appearance & Scale.",
        })

    return {
        "model": dmi["model"],
        "vendor": dmi["vendor"],
        "osName": get_os_pretty(),
        "kernel": platform.release(),
        "formFactor": form_factor,
        "profileBadge": badge,
        "hasBattery": bat["present"],
        "batteryName": bat["name"],
        "batteryCapacity": bat["capacity"],
        "batteryStatus": bat["status"],
        "hasTouchscreen": inp["hasTouchscreen"],
        "touchscreenDevice": inp["touchscreenDevice"],
        "hasWacom": inp["hasWacom"],
        "wacomDevice": inp["wacomDevice"],
        "hasTabletSwitch": inp["hasTabletSwitch"],
        "tabletSwitchDevice": inp["tabletSwitchDevice"],
        "hasKbdBacklight": kbd["present"],
        "kbdBacklightDevice": kbd["device"],
        "displayName": disp["name"],
        "displayResolution": disp["resolution"],
        "monitorScale": disp["monitorScale"],
        "monitorCount": disp["monitorCount"],
        "tips": tips,
    }


def probe_assets(repo_root: Path) -> dict[str, Any]:
    bdir = repo_root / "assets" / "branding"
    files = {
        "wordmarkSvg": bdir / "reticle-wordmark.svg",
        "wordmarkPng": bdir / "reticle-wordmark.png",
        "markSvg": bdir / "reticle-mark.svg",
        "markPng": bdir / "reticle-mark.png",
        "appIconSvg": bdir / "reticle-app-icon.svg",
        "trailerMp4": bdir / "trailer.mp4",
    }
    exists_map: dict[str, bool] = {}
    paths_map: dict[str, str] = {}
    for key, fpath in files.items():
        ok = fpath.is_file() and fpath.stat().st_size > 0
        exists_map[key] = ok
        paths_map[key] = str(fpath)

    readme_path = repo_root / "README.md"
    readme_found = readme_path.is_file()
    readme_content = ""
    if readme_found:
        try:
            readme_content = readme_path.read_text(encoding="utf-8", errors="replace")
        except OSError:
            readme_found = False

    return {
        "repoRoot": str(repo_root),
        "brandingDir": str(bdir),
        "assetsExists": exists_map,
        "assetsPaths": paths_map,
        "readmePath": str(readme_path),
        "readmeFound": readme_found,
        "readmeContent": readme_content,
    }


def main(argv: list[str]) -> int:
    repo_root_str = ""
    mode = "all"
    i = 1
    while i < len(argv):
        if argv[i] == "--repo-root" and i + 1 < len(argv):
            repo_root_str = argv[i + 1]
            i += 2
        elif argv[i] == "--mode" and i + 1 < len(argv):
            mode = argv[i + 1]
            i += 2
        else:
            i += 1

    if repo_root_str:
        repo_root = Path(repo_root_str).expanduser().resolve()
    else:
        repo_root = Path(__file__).resolve().parents[3]

    payload: dict[str, Any] = {"ok": True}
    if mode in ("all", "assets", "readme"):
        payload.update(probe_assets(repo_root))
    if mode in ("all", "hardware"):
        payload["hardware"] = build_hardware_summary()

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
