#!/usr/bin/env python3
"""Safe, zero-dependency Antigravity quota probe for Reticle Shell.

Queries Antigravity quota strictly via non-billable commands in priority order:
  1. `agy usage --json`
  2. `agy -p /usage --output-format json` ONLY if `agy --version` >= 1.1.11
  3. `antigravity-usage --json` or `agy-cli-usage --json` if present on PATH

Prints a normalized JSON object to stdout and always exits cleanly.
"""

from __future__ import annotations

import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import time
from typing import Any, Dict, List, Optional, Tuple


MIN_SLASH_USAGE_VERSION = (1, 1, 11)
CMD_TIMEOUT_SEC = 10


def now_ms() -> int:
    return int(time.time() * 1000)


def find_binary(name: str) -> Optional[str]:
    found = shutil.which(name)
    if found:
        return found
    home = os.path.expanduser("~")
    candidates = [
        os.path.join(home, ".local", "bin", name),
        os.path.join(home, ".gemini", "antigravity", "bin", name),
        os.path.join(home, ".config", "Antigravity", "bin", name),
        os.path.join("/usr/local/bin", name),
        os.path.join("/usr/bin", name),
    ]
    for path in candidates:
        if os.path.isfile(path) and os.access(path, os.X_OK):
            return path
    return None


def run_cmd(args: List[str], timeout: int = CMD_TIMEOUT_SEC) -> Tuple[int, str, str]:
    try:
        proc = subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return proc.returncode, proc.stdout or "", proc.stderr or ""
    except (OSError, subprocess.SubprocessError) as exc:
        return 127, "", str(exc)


def parse_semver(raw: str) -> Optional[Tuple[int, int, int]]:
    match = re.search(r"(\d+)\.(\d+)\.(\d+)", raw or "")
    if not match:
        return None
    return int(match.group(1)), int(match.group(2)), int(match.group(3))


def is_unauthenticated_text(text: str) -> bool:
    low = (text or "").lower()
    markers = (
        "not logged in",
        "unauthenticated",
        "not authenticated",
        "authentication required",
        "please sign in",
        "please log in",
        "run 'agy login'",
        'run "agy login"',
        "agy login",
        "no credentials",
        "missing credentials",
        "invalid credentials",
        "token expired",
    )
    return any(m in low for m in markers)


def extract_json_payload(stdout: str) -> Optional[Any]:
    text = (stdout or "").strip()
    if not text:
        return None
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        pass
    # Handle cases where CLI emits preamble lines before a JSON object/array
    for start_char, end_char in (("{", "}"), ("[", "]")):
        idx = text.find(start_char)
        end = text.rfind(end_char)
        if idx != -1 and end > idx:
            try:
                return json.loads(text[idx : end + 1])
            except json.JSONDecodeError:
                continue
    return None


def shorten_group_name(name: str) -> str:
    clean = (name or "").strip()
    if not clean:
        return "Quota"
    low = clean.lower()
    if "gemini" in low:
        return "Gemini"
    if "claude" in low and "gpt" in low:
        return "Claude / GPT"
    if "claude" in low:
        return "Claude"
    if "gpt" in low:
        return "GPT"
    clean = re.sub(r"\s+models?\s*$", "", clean, flags=re.IGNORECASE).strip()
    return clean or "Quota"


def normalize_window(raw_window: str, raw_name: str = "") -> Tuple[str, str, int]:
    """Return (window_key, display_short, sort_rank)."""
    combined = f"{raw_window} {raw_name}".lower()
    if "5h" in combined or "five hour" in combined or "5-hour" in combined or "5 hour" in combined:
        return "5h", "5h", 0
    if "week" in combined or "7d" in combined:
        return "weekly", "Weekly", 1
    if "day" in combined or "24h" in combined or "daily" in combined:
        return "daily", "24h", 2
    if "month" in combined or "30d" in combined:
        return "monthly", "Monthly", 3
    key = (raw_window or raw_name or "limit").strip()
    short = key if len(key) <= 10 else key[:10]
    return key.lower(), short, 9


def parse_remaining_pct(entry: Dict[str, Any]) -> Optional[int]:
    for key in ("remaining_fraction", "remainingFraction"):
        if key in entry and entry[key] is not None:
            try:
                val = float(entry[key])
                if val <= 1.0:
                    val *= 100.0
                return max(0, min(100, int(round(val))))
            except (TypeError, ValueError):
                pass

    for key in (
        "remainingPct",
        "remaining_pct",
        "remainingPercent",
        "remaining_percent",
        "remaining",
        "percentage",
        "percent",
    ):
        if key in entry and entry[key] is not None:
            raw = entry[key]
            try:
                if isinstance(raw, str):
                    raw = raw.strip().rstrip("%")
                val = float(raw)
                if 0.0 <= val <= 1.0 and key in ("remaining",):
                    val *= 100.0
                return max(0, min(100, int(round(val))))
            except (TypeError, ValueError):
                pass

    for key in ("used_fraction", "usedFraction"):
        if key in entry and entry[key] is not None:
            try:
                val = float(entry[key])
                if val <= 1.0:
                    val *= 100.0
                return max(0, min(100, int(round(100.0 - val))))
            except (TypeError, ValueError):
                pass

    for key in ("used_pct", "usedPct", "usedPercent", "used_percent"):
        if key in entry and entry[key] is not None:
            try:
                val = float(str(entry[key]).strip().rstrip("%"))
                return max(0, min(100, int(round(100.0 - val))))
            except (TypeError, ValueError):
                pass

    return None


def format_reset_in(iso_ts: Any) -> str:
    if not iso_ts or not isinstance(iso_ts, str):
        return ""
    raw = iso_ts.strip()
    if not raw:
        return ""
    try:
        normalized = raw[:-1] + "+00:00" if raw.endswith("Z") else raw
        dt = datetime.datetime.fromisoformat(normalized)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=datetime.timezone.utc)
        now = datetime.datetime.now(datetime.timezone.utc)
        delta_sec = int((dt - now).total_seconds())
        if delta_sec <= 0:
            return "Soon"
        days = delta_sec // 86400
        hours = (delta_sec % 86400) // 3600
        minutes = (delta_sec % 3600) // 60
        if days > 0:
            return f"{days}d {hours}h" if hours > 0 else f"{days}d"
        if hours > 0:
            return f"{hours}h {minutes}m" if minutes > 0 else f"{hours}h"
        return f"{max(1, minutes)}m"
    except ValueError:
        return ""


def parse_reset_from_description(desc: str) -> str:
    if not desc:
        return ""
    days = 0
    hours = 0
    minutes = 0
    m_d = re.search(r"(\d+)\s*day", desc, flags=re.IGNORECASE)
    m_h = re.search(r"(\d+)\s*hour", desc, flags=re.IGNORECASE)
    m_m = re.search(r"(\d+)\s*min", desc, flags=re.IGNORECASE)
    if m_d:
        days = int(m_d.group(1))
    if m_h:
        hours = int(m_h.group(1))
    if m_m:
        minutes = int(m_m.group(1))
    if days > 0:
        return f"{days}d {hours}h" if hours > 0 else f"{days}d"
    if hours > 0:
        return f"{hours}h {minutes}m" if minutes > 0 else f"{hours}h"
    if minutes > 0:
        return f"{minutes}m"
    return ""


def extract_quotas(payload: Any) -> List[Dict[str, Any]]:
    quotas: List[Dict[str, Any]] = []
    if not payload:
        return quotas

    # 1. Native `agy usage --json` / `agy -p /usage --output-format json` schema
    groups = None
    if isinstance(payload, dict):
        cmd = payload.get("command")
        if isinstance(cmd, dict) and isinstance(cmd.get("data"), dict):
            groups = cmd["data"].get("groups")
        if groups is None and isinstance(payload.get("data"), dict):
            groups = payload["data"].get("groups")
        if groups is None and isinstance(payload.get("groups"), list):
            groups = payload.get("groups")

    if isinstance(groups, list) and groups:
        for g_idx, group in enumerate(groups):
            if not isinstance(group, dict):
                continue
            full_group = str(group.get("name") or f"Group {g_idx + 1}").strip()
            short_group = shorten_group_name(full_group)
            buckets = group.get("buckets")
            if not isinstance(buckets, list):
                continue

            group_items: List[Tuple[int, Dict[str, Any]]] = []
            for b_idx, bucket in enumerate(buckets):
                if not isinstance(bucket, dict):
                    continue
                pct = parse_remaining_pct(bucket)
                if pct is None:
                    continue
                win_key, win_short, rank = normalize_window(
                    str(bucket.get("window") or ""),
                    str(bucket.get("name") or ""),
                )
                reset_iso = str(
                    bucket.get("reset_time")
                    or bucket.get("resetTime")
                    or bucket.get("reset_at")
                    or bucket.get("resets_at")
                    or ""
                ).strip()
                reset_in = format_reset_in(reset_iso)
                if not reset_in:
                    reset_in = parse_reset_from_description(str(bucket.get("description") or ""))

                item = {
                    "id": str(bucket.get("id") or f"{short_group.lower()}-{win_key}-{b_idx}"),
                    "label": f"{short_group} · {win_short}",
                    "modelGroup": short_group,
                    "fullGroupName": full_group,
                    "window": win_key,
                    "windowLabel": win_short,
                    "remainingPct": pct,
                    "resetIn": reset_in,
                    "resetTimeIso": reset_iso,
                }
                group_items.append((rank, item))

            group_items.sort(key=lambda pair: pair[0])
            quotas.extend(item for _, item in group_items)

        if quotas:
            return quotas

    # 2. Fallback: TSV `response` string emitted by `agy usage --json`
    if isinstance(payload, dict) and isinstance(payload.get("response"), str):
        parsed_rows: List[Tuple[str, int, Dict[str, Any]]] = []
        for idx, line in enumerate(payload["response"].splitlines()):
            parts = [p.strip() for p in line.split("\t")]
            if len(parts) < 3:
                continue
            full_group, bucket_name, pct_raw = parts[0], parts[1], parts[2]
            reset_iso = parts[3] if len(parts) >= 4 else ""
            pct = parse_remaining_pct({"percentage": pct_raw})
            if pct is None:
                continue
            short_group = shorten_group_name(full_group)
            win_key, win_short, rank = normalize_window("", bucket_name)
            parsed_rows.append(
                (
                    short_group,
                    rank,
                    {
                        "id": f"tsv-{idx}-{win_key}",
                        "label": f"{short_group} · {win_short}",
                        "modelGroup": short_group,
                        "fullGroupName": full_group,
                        "window": win_key,
                        "windowLabel": win_short,
                        "remainingPct": pct,
                        "resetIn": format_reset_in(reset_iso),
                        "resetTimeIso": reset_iso,
                    },
                )
            )
        if parsed_rows:
            # Preserve group order while sorting 5h before weekly within each group
            group_order: List[str] = []
            for grp, _, _ in parsed_rows:
                if grp not in group_order:
                    group_order.append(grp)
            for grp in group_order:
                subset = [pair for pair in parsed_rows if pair[0] == grp]
                subset.sort(key=lambda pair: pair[1])
                quotas.extend(item for _, _, item in subset)
            return quotas

    # 3. Generic external CLI schemas (list of buckets / quotas / models / limits)
    raw_list: Optional[List[Any]] = None
    if isinstance(payload, list):
        raw_list = payload
    elif isinstance(payload, dict):
        for key in ("quotas", "buckets", "limits", "models", "items", "windows"):
            if isinstance(payload.get(key), list):
                raw_list = payload[key]
                break

    if isinstance(raw_list, list):
        for idx, entry in enumerate(raw_list):
            if not isinstance(entry, dict):
                continue
            pct = parse_remaining_pct(entry)
            if pct is None:
                continue
            full_group = str(
                entry.get("modelGroup")
                or entry.get("model_group")
                or entry.get("group")
                or entry.get("model")
                or entry.get("name")
                or "Antigravity"
            ).strip()
            short_group = shorten_group_name(full_group)
            win_key, win_short, _ = normalize_window(
                str(entry.get("window") or entry.get("period") or ""),
                str(entry.get("label") or entry.get("name") or ""),
            )
            reset_iso = str(
                entry.get("resetTimeIso")
                or entry.get("reset_time")
                or entry.get("resetTime")
                or entry.get("reset_at")
                or entry.get("resets_at")
                or ""
            ).strip()
            reset_in = str(entry.get("resetIn") or entry.get("reset_in") or "").strip()
            if not reset_in:
                reset_in = format_reset_in(reset_iso)
            label = str(entry.get("label") or f"{short_group} · {win_short}").strip()
            quotas.append(
                {
                    "id": str(entry.get("id") or f"ext-{idx}-{win_key}"),
                    "label": label,
                    "modelGroup": short_group,
                    "fullGroupName": full_group,
                    "window": win_key,
                    "windowLabel": win_short,
                    "remainingPct": pct,
                    "resetIn": reset_in,
                    "resetTimeIso": reset_iso,
                }
            )

    return quotas


def probe_command(args: List[str], source: str) -> Tuple[str, List[Dict[str, Any]]]:
    """Run one non-billable probe command. Returns (status, quotas)."""
    rc, stdout, stderr = run_cmd(args)
    combined = f"{stdout}\n{stderr}"

    payload = extract_json_payload(stdout)
    if payload is not None:
        quotas = extract_quotas(payload)
        if quotas:
            return "ok", quotas
        if isinstance(payload, dict):
            err_blob = json.dumps(payload)
            if is_unauthenticated_text(err_blob) or str(payload.get("status", "")).upper() in (
                "UNAUTHENTICATED",
                "AUTH_REQUIRED",
            ):
                return "unauthenticated", []

    if is_unauthenticated_text(combined):
        return "unauthenticated", []

    return "unavailable", []


def main() -> int:
    ts = now_ms()
    saw_unauthenticated = False
    unauth_source = "agy"

    agy_bin = find_binary("agy")
    if agy_bin:
        # Priority 1: Native non-billable `agy usage --json`
        status, quotas = probe_command([agy_bin, "usage", "--json"], "agy")
        if status == "ok":
            print(
                json.dumps(
                    {
                        "status": "ok",
                        "source": "agy",
                        "updatedAtMs": ts,
                        "quotas": quotas,
                    }
                )
            )
            return 0
        if status == "unauthenticated":
            saw_unauthenticated = True
            unauth_source = "agy"
        else:
            # Priority 2: ONLY if `agy --version` >= 1.1.11, run `agy -p /usage --output-format json`
            v_rc, v_out, v_err = run_cmd([agy_bin, "--version"])
            ver = parse_semver(f"{v_out} {v_err}") if v_rc == 0 else None
            if ver is not None and ver >= MIN_SLASH_USAGE_VERSION:
                status2, quotas2 = probe_command(
                    [agy_bin, "-p", "/usage", "--output-format", "json"], "agy"
                )
                if status2 == "ok":
                    print(
                        json.dumps(
                            {
                                "status": "ok",
                                "source": "agy",
                                "updatedAtMs": ts,
                                "quotas": quotas2,
                            }
                        )
                    )
                    return 0
                if status2 == "unauthenticated":
                    saw_unauthenticated = True
                    unauth_source = "agy"

    # Priority 3: Optional community CLI utilities if installed on PATH
    if not saw_unauthenticated:
        for alt_name in ("antigravity-usage", "agy-cli-usage"):
            alt_bin = find_binary(alt_name)
            if not alt_bin:
                continue
            alt_status, alt_quotas = probe_command([alt_bin, "--json"], alt_name)
            if alt_status == "ok":
                print(
                    json.dumps(
                        {
                            "status": "ok",
                            "source": alt_name,
                            "updatedAtMs": ts,
                            "quotas": alt_quotas,
                        }
                    )
                )
                return 0
            if alt_status == "unauthenticated":
                saw_unauthenticated = True
                unauth_source = alt_name
                break

    print(
        json.dumps(
            {
                "status": "unauthenticated" if saw_unauthenticated else "unavailable",
                "source": unauth_source if (saw_unauthenticated or agy_bin) else "none",
                "updatedAtMs": ts,
                "quotas": [],
            }
        )
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        print(
            json.dumps(
                {
                    "status": "unavailable",
                    "source": "error",
                    "updatedAtMs": now_ms(),
                    "quotas": [],
                }
            )
        )
        sys.exit(0)
