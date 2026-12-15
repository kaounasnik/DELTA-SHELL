#!/usr/bin/env python3
"""Lightweight nmcli helper for deep Wi-Fi telemetry & saved profiles in Reticle Settings."""

from __future__ import annotations

import datetime
import json
import re
import subprocess
import sys
from typing import Any


def run_nmcli(args: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(
            ["nmcli", *args],
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, (proc.stdout or "").strip(), (proc.stderr or "").strip()
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, "", str(exc)


def split_terse(line: str) -> list[str]:
    """Split an nmcli -t line respecting backslash-escaped colons (\\:)."""
    parts: list[str] = []
    cur: list[str] = []
    escaped = False
    for ch in line:
        if escaped:
            cur.append(ch)
            escaped = False
        elif ch == "\\":
            escaped = True
        elif ch == ":":
            parts.append("".join(cur))
            cur = []
        else:
            cur.append(ch)
    parts.append("".join(cur))
    return parts


def parse_kv_terse(raw: str) -> dict[str, list[str]]:
    data: dict[str, list[str]] = {}
    for line in raw.splitlines():
        if not line.strip():
            continue
        # Split on first unescaped colon
        idx = -1
        escaped = False
        for i, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if ch == "\\":
                escaped = True
            elif ch == ":":
                idx = i
                break
        if idx <= 0:
            continue
        key = line[:idx].strip()
        val = line[idx + 1 :].replace("\\:", ":").replace("\\\\", "\\").strip()
        if not val or val == "--":
            continue
        data.setdefault(key, []).append(val)
    return data


def freq_to_band(freq_mhz: int) -> str:
    if freq_mhz >= 5925:
        return "6 GHz"
    if freq_mhz >= 4900:
        return "5 GHz"
    if freq_mhz >= 2400:
        return "2.4 GHz"
    return "--"


def get_wifi_status() -> dict[str, Any]:
    result: dict[str, Any] = {
        "connected": False,
        "interface": "",
        "ssid": "",
        "bssid": "--",
        "security": "--",
        "band": "--",
        "freqMhz": 0,
        "channel": 0,
        "linkRate": "--",
        "signal": 0,
        "ipv4": "--",
        "ipv4Cidr": "--",
        "gateway": "--",
        "dns": "--",
        "ipv6": "--",
        "mac": "--",
        "mtu": "--",
        "metered": "Unknown",
        "profileName": "",
        "profileUuid": "",
    }

    rc, out, _ = run_nmcli(["-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"])
    if rc != 0 or not out:
        return result

    wifi_iface = ""
    conn_name = ""
    for line in out.splitlines():
        cols = split_terse(line)
        if len(cols) >= 4 and cols[1] == "wifi":
            wifi_iface = cols[0]
            if cols[2].startswith("connected"):
                conn_name = cols[3]
                result["connected"] = True
                break

    result["interface"] = wifi_iface
    result["profileName"] = conn_name
    if not wifi_iface:
        return result

    # Device details (IP, DNS, MAC, MTU, metered, connection UUID)
    rc_dev, out_dev, _ = run_nmcli(["-t", "device", "show", wifi_iface])
    if rc_dev == 0 and out_dev:
        kv = parse_kv_terse(out_dev)
        if "GENERAL.HWADDR" in kv:
            result["mac"] = kv["GENERAL.HWADDR"][0]
        if "GENERAL.MTU" in kv:
            result["mtu"] = kv["GENERAL.MTU"][0]
        if "GENERAL.CON-UUID" in kv:
            result["profileUuid"] = kv["GENERAL.CON-UUID"][0]
        if "GENERAL.METERED" in kv:
            raw_m = kv["GENERAL.METERED"][0]
            result["metered"] = raw_m.split("(")[0].strip().capitalize()

        for k, vals in kv.items():
            if k.startswith("IP4.ADDRESS") and result["ipv4Cidr"] == "--":
                cidr = vals[0]
                result["ipv4Cidr"] = cidr
                result["ipv4"] = cidr.split("/")[0]
            elif k == "IP4.GATEWAY" and result["gateway"] == "--":
                result["gateway"] = vals[0]
            elif k.startswith("IP6.ADDRESS") and result["ipv6"] == "--":
                # Prefer global/ULA IPv6 over fe80 link-local if available
                addr = vals[0].split("/")[0]
                if not addr.lower().startswith("fe80:"):
                    result["ipv6"] = addr

        # Fallback to link-local IPv6 if no global IPv6 found
        if result["ipv6"] == "--":
            for k, vals in kv.items():
                if k.startswith("IP6.ADDRESS"):
                    result["ipv6"] = vals[0].split("/")[0]
                    break

        dns_list: list[str] = []
        for k, vals in kv.items():
            if k.startswith("IP4.DNS"):
                for v in vals:
                    if v not in dns_list:
                        dns_list.append(v)
        if dns_list:
            result["dns"] = ", ".join(dns_list[:3])

    if not result["connected"]:
        return result

    # Active AP radio telemetry (BSSID, freq, channel, rate, signal, security)
    rc_ap, out_ap, _ = run_nmcli([
        "-t",
        "-f",
        "ACTIVE,SSID,BSSID,FREQ,CHAN,RATE,SIGNAL,SECURITY",
        "device",
        "wifi",
        "list",
        "ifname",
        wifi_iface,
        "--rescan",
        "no",
    ])
    if rc_ap == 0 and out_ap:
        for line in out_ap.splitlines():
            cols = split_terse(line)
            if len(cols) >= 8 and cols[0] == "yes":
                result["ssid"] = cols[1] or conn_name
                result["bssid"] = cols[2] or "--"
                m_freq = re.search(r"(\d+)", cols[3])
                if m_freq:
                    fmhz = int(m_freq.group(1))
                    result["freqMhz"] = fmhz
                    result["band"] = freq_to_band(fmhz)
                if cols[4].isdigit():
                    result["channel"] = int(cols[4])
                result["linkRate"] = cols[5] or "--"
                if cols[6].isdigit():
                    result["signal"] = int(cols[6])
                result["security"] = cols[7] or "Open"
                break

    if not result["ssid"]:
        result["ssid"] = conn_name

    return result


def format_timestamp(ts: int) -> str:
    if ts <= 0:
        return "Never"
    try:
        dt = datetime.datetime.fromtimestamp(ts)
        now = datetime.datetime.now()
        diff = now - dt
        if diff.days == 0:
            return dt.strftime("Today, %H:%M")
        if diff.days == 1:
            return "Yesterday"
        if diff.days < 30:
            return f"{diff.days}d ago"
        return dt.strftime("%Y-%m-%d")
    except (OSError, OverflowError, ValueError):
        return "--"


def get_saved_networks() -> list[dict[str, Any]]:
    rc, out, _ = run_nmcli([
        "-t",
        "-f",
        "NAME,UUID,TYPE,AUTOCONNECT,TIMESTAMP,ACTIVE",
        "connection",
        "show",
    ])
    if rc != 0 or not out:
        return []

    saved: list[dict[str, Any]] = []
    for line in out.splitlines():
        cols = split_terse(line)
        if len(cols) < 6:
            continue
        name, uuid, ctype, auto_s, ts_s, active_s = cols[:6]
        if ctype not in {"802-11-wireless", "wifi"}:
            continue
        ts = int(ts_s) if ts_s.isdigit() else 0
        active = active_s.lower() == "yes"
        saved.append({
            "name": name,
            "uuid": uuid,
            "autoconnect": auto_s.lower() == "yes",
            "timestamp": ts,
            "lastUsed": "Connected" if active else format_timestamp(ts),
            "active": active,
        })

    saved.sort(key=lambda item: (0 if item["active"] else 1, -item["timestamp"], item["name"].lower()))
    return saved


def cmd_forget(uuid: str) -> dict[str, Any]:
    if not uuid:
        return {"ok": False, "error": "Missing profile UUID"}
    rc, _out, err = run_nmcli(["connection", "delete", "uuid", uuid], timeout=8.0)
    return {"ok": rc == 0, "error": err if rc != 0 else ""}


def cmd_autoconnect(uuid: str, state: str) -> dict[str, Any]:
    if not uuid or state not in {"yes", "no"}:
        return {"ok": False, "error": "Invalid autoconnect arguments"}
    rc, _out, err = run_nmcli(
        ["connection", "modify", "uuid", uuid, "connection.autoconnect", state],
        timeout=8.0,
    )
    return {"ok": rc == 0, "error": err if rc != 0 else ""}


def cmd_connect_hidden(ssid: str, password: str) -> dict[str, Any]:
    ssid = ssid.strip()
    if not ssid:
        return {"ok": False, "error": "Network SSID is required"}
    args = ["device", "wifi", "connect", ssid, "hidden", "yes"]
    if password:
        args.extend(["password", password])
    rc, out, err = run_nmcli(args, timeout=20.0)
    if rc == 0:
        return {"ok": True, "message": out, "error": ""}
    return {"ok": False, "error": err or out or "Failed to connect to hidden network"}


def main(argv: list[str]) -> int:
    action = argv[1] if len(argv) > 1 else "all"

    if action == "status":
        payload: Any = get_wifi_status()
    elif action == "saved":
        payload = {"saved": get_saved_networks()}
    elif action == "all":
        status = get_wifi_status()
        saved = get_saved_networks()
        if not status.get("profileUuid"):
            for item in saved:
                if item.get("active"):
                    status["profileUuid"] = item.get("uuid", "")
                    break
        payload = {
            "status": status,
            "saved": saved,
        }
    elif action == "forget":
        uuid = argv[2] if len(argv) > 2 else ""
        payload = cmd_forget(uuid)
    elif action == "autoconnect":
        uuid = argv[2] if len(argv) > 2 else ""
        state = argv[3].lower() if len(argv) > 3 else ""
        payload = cmd_autoconnect(uuid, state)
    elif action == "connect-hidden":
        ssid = argv[2] if len(argv) > 2 else ""
        password = argv[3] if len(argv) > 3 else ""
        payload = cmd_connect_hidden(ssid, password)
    else:
        payload = {"ok": False, "error": f"Unknown action: {action}"}

    sys.stdout.write(json.dumps(payload, ensure_ascii=False))
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
