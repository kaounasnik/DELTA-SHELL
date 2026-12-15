#!/usr/bin/env python3
"""Zero-dependency 3-step parcel checkpoint scraper for Reticle Shell.

Usage:
    python3 package_tracker.py <tracking_number> [tracking_url]

Safely fetches public tracking HTML/JSON (8s timeout) and maps detected Greek
and English courier milestones into 3 checkpoints:
  Step 1: Left origin
  Step 2: In delivery country
  Step 3: Handed to courier / Delivered

If a courier page is Cloudflare/JS-gated or exposes no tracking milestones in
static HTML, returns `{ "ok": false, "reason": "cloudflare_or_js" }` cleanly so
the caller preserves the user's existing step.
"""

from __future__ import annotations

import html
import json
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from typing import Any, Dict, List, Optional, Tuple


FETCH_TIMEOUT_SEC = 8
MAX_READ_BYTES = 512 * 1024

BROWSER_HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept": "text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8",
    "Accept-Language": "el-GR,el;q=0.9,en-US;q=0.8,en;q=0.7",
    "Cache-Control": "no-cache",
}

CLOUDFLARE_OR_JS_MARKERS = (
    "cf-browser-verification",
    "cf-challenge",
    "challenge-platform",
    "__cf_chl",
    "just a moment...",
    "attention required! | cloudflare",
    "checking your browser before accessing",
    "verify you are human",
    "enable javascript and cookies to continue",
    "turnstile",
)

# Highest-priority milestones checked first (Step 3 -> Step 2 -> Step 1)
STEP3_KEYWORDS: List[Tuple[str, str]] = [
    ("delivered", "Delivered"),
    ("παραδοθηκε στον παραληπτη", "Delivered"),
    ("παραδοθηκε", "Delivered"),
    ("out for delivery", "Out for delivery"),
    ("handed to courier", "Handed to courier"),
    ("with courier", "With courier"),
    ("with delivery courier", "With courier"),
    ("in delivery", "Out for delivery"),
    ("final delivery", "Out for delivery"),
    ("ready for pickup", "Ready for pickup"),
    ("ready for collection", "Ready for pickup"),
    ("arrived at locker", "At parcel locker"),
    ("at locker", "At parcel locker"),
    ("προς παραδοση", "Out for delivery"),
    ("υπο παραδοση", "Out for delivery"),
    ("με διανομεα", "With courier"),
    ("διανομη", "Out for delivery"),
    ("ετοιμο προς παραλαβη", "Ready for pickup"),
    ("στη θυριδα", "At parcel locker"),
    ("εφτασε στη θυριδα", "At parcel locker"),
]

STEP2_KEYWORDS: List[Tuple[str, str]] = [
    ("arrived in destination country", "Arrived in delivery country"),
    ("destination country", "In delivery country"),
    ("customs cleared", "Customs cleared"),
    ("customs clearance", "In customs"),
    ("cleared customs", "Customs cleared"),
    ("sorting hub", "At sorting hub"),
    ("sorting center", "At sorting hub"),
    ("distribution center", "At distribution hub"),
    ("import scan", "Arrived in delivery country"),
    ("arrived at local", "At local facility"),
    ("arrived at hub", "At sorting hub"),
    ("κεντρο διαλογης", "At sorting hub"),
    ("εκτελωνισμ", "Customs clearance"),
    ("τελωνειο", "At customs"),
    ("εισοδος στη χωρα", "Arrived in delivery country"),
    ("τοπικο καταστημα", "At local hub"),
    ("καταστημα προορισμου", "At destination branch"),
    ("αφιξη", "Arrived in delivery country"),
    ("αφιχθη", "Arrived in delivery country"),
    ("ελλαδα", "Arrived in Greece"),
]

STEP1_KEYWORDS: List[Tuple[str, str]] = [
    ("departed origin", "Departed origin"),
    ("left origin", "Left origin"),
    ("dispatched", "Dispatched from origin"),
    ("shipped", "Shipped from origin"),
    ("parcel picked up", "Parcel picked up"),
    ("shipment picked up", "Parcel picked up"),
    ("picked up", "Parcel picked up"),
    ("in transit", "In transit"),
    ("origin facility", "At origin facility"),
    ("exported", "Exported from origin"),
    ("received by carrier", "Received by carrier"),
    ("αναχωρηση", "Departed origin"),
    ("παρεληφθη", "Parcel picked up"),
    ("παραλαβη", "Parcel picked up"),
    ("σε μεταφορα", "In transit"),
    ("διαμετακομιση", "In transit"),
    ("φορτωση", "Dispatched from origin"),
    ("αποστολη", "Dispatched from origin"),
]


def now_ms() -> int:
    return int(time.time() * 1000)


def strip_accents(text: str) -> str:
    decomposed = unicodedata.normalize("NFD", text or "")
    return "".join(ch for ch in decomposed if unicodedata.category(ch) != "Mn")


def normalize_text(text: str) -> str:
    return re.sub(r"\s+", " ", strip_accents(text).lower()).strip()


def html_to_visible_text(raw_html: str) -> str:
    # Remove script/style/noscript/svg blocks so boilerplate JS/CSS strings don't false-trigger
    cleaned = re.sub(
        r"<(script|style|noscript|svg|template)\b[^>]*>.*?</\1>",
        " ",
        raw_html,
        flags=re.IGNORECASE | re.DOTALL,
    )
    cleaned = re.sub(r"<!--.*?-->", " ", cleaned, flags=re.DOTALL)
    cleaned = re.sub(r"<[^>]+>", " ", cleaned)
    cleaned = html.unescape(cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def flatten_json_strings(obj: Any, out: List[str]) -> None:
    if isinstance(obj, str):
        s = obj.strip()
        if s:
            out.append(s)
    elif isinstance(obj, dict):
        for val in obj.values():
            flatten_json_strings(val, out)
    elif isinstance(obj, list):
        for item in obj:
            flatten_json_strings(item, out)


def build_candidate_urls(tracking_number: str, tracking_url: str) -> List[Tuple[str, Optional[bytes], Optional[str]]]:
    """Return list of (url, post_body_or_none, content_type_or_none) to attempt."""
    code = tracking_number.strip()
    raw_url = tracking_url.strip()
    candidates: List[Tuple[str, Optional[bytes], Optional[str]]] = []

    if not raw_url:
        return candidates

    if not re.match(r"^https?://", raw_url, flags=re.IGNORECASE):
        raw_url = "https://" + raw_url

    encoded_code = urllib.parse.quote(code, safe="")
    low_url = raw_url.lower()

    # Box Now public tracking JSON endpoint (if user supplied a boxnow.gr link)
    if "boxnow." in low_url and code:
        body = json.dumps({"parcelId": code}).encode("utf-8")
        candidates.append(
            (
                "https://api-production.boxnow.gr/api/v1/parcels:track",
                body,
                "application/json",
            )
        )

    # Substitute explicit {code} placeholder if provided
    if "{code}" in raw_url:
        candidates.append((raw_url.replace("{code}", encoded_code), None, None))
        return candidates

    # If tracking number already appears in URL, fetch directly
    if code and (code in raw_url or encoded_code in raw_url):
        candidates.append((raw_url, None, None))
        return candidates

    # Courier-specific query URL enrichment where helpful, followed by the raw URL
    if "elta-courier.gr" in low_url and code:
        sep = "&" if "?" in raw_url else "?"
        candidates.append((f"{raw_url}{sep}br={encoded_code}", None, None))
    elif "taxydromiki." in low_url and code:
        sep = "&" if "?" in raw_url else "?"
        candidates.append((f"{raw_url}{sep}track={encoded_code}", None, None))

    candidates.append((raw_url, None, None))
    return candidates


def fetch_url(
    url: str,
    post_body: Optional[bytes] = None,
    content_type: Optional[str] = None,
) -> Tuple[int, str, str]:
    """Return (http_status, content_type, body_text)."""
    headers = dict(BROWSER_HEADERS)
    if content_type:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=post_body, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=FETCH_TIMEOUT_SEC) as resp:
            status = getattr(resp, "status", 200)
            ctype = resp.headers.get("Content-Type", "")
            raw_bytes = resp.read(MAX_READ_BYTES)
            charset = resp.headers.get_content_charset() or "utf-8"
            try:
                text = raw_bytes.decode(charset, errors="replace")
            except LookupError:
                text = raw_bytes.decode("utf-8", errors="replace")
            return status, ctype, text
    except urllib.error.HTTPError as err:
        try:
            err_body = err.read(65536).decode("utf-8", errors="replace")
        except Exception:
            err_body = ""
        return err.code, err.headers.get("Content-Type", "") if err.headers else "", err_body
    except (urllib.error.URLError, TimeoutError, OSError, ValueError):
        return 0, "", ""


def is_cloudflare_or_js_gate(status: int, raw_body: str) -> bool:
    low = (raw_body or "").lower()
    if status in (403, 429, 503):
        if any(m in low for m in CLOUDFLARE_OR_JS_MARKERS) or "cloudflare" in low:
            return True
    if any(m in low for m in CLOUDFLARE_OR_JS_MARKERS):
        return True
    return False


def detect_step(norm_text: str) -> Optional[Tuple[int, str, str]]:
    """Scan normalized text for highest milestone. Returns (step, detail, keyword) or None."""
    for kw, detail in STEP3_KEYWORDS:
        if kw in norm_text:
            return 3, detail, kw
    for kw, detail in STEP2_KEYWORDS:
        if kw in norm_text:
            return 2, detail, kw
    for kw, detail in STEP1_KEYWORDS:
        if kw in norm_text:
            return 1, detail, kw
    return None


def analyze_response(
    tracking_number: str,
    status: int,
    ctype: str,
    raw_body: str,
    is_direct_api: bool,
) -> Tuple[str, Optional[Dict[str, Any]]]:
    """Return ('ok', payload) | ('cloudflare_or_js', None) | ('network_error', None)."""
    if status == 0:
        return "network_error", None

    if is_cloudflare_or_js_gate(status, raw_body):
        return "cloudflare_or_js", None

    if status >= 400:
        return ("cloudflare_or_js" if status in (403, 429, 503) else "network_error"), None

    code_norm = normalize_text(tracking_number)
    looks_json = "json" in (ctype or "").lower() or raw_body.lstrip().startswith(("{", "["))

    if looks_json:
        try:
            parsed = json.loads(raw_body)
            strings: List[str] = []
            flatten_json_strings(parsed, strings)
            norm_blob = normalize_text(" ".join(strings))
            match = detect_step(norm_blob)
            if match:
                step, detail, kw = match
                return "ok", {
                    "ok": True,
                    "step": step,
                    "statusDetail": detail,
                    "matchedKeyword": kw,
                    "checkedAtMs": now_ms(),
                }
            return "cloudflare_or_js", None
        except json.JSONDecodeError:
            pass

    visible = html_to_visible_text(raw_body)
    norm_visible = normalize_text(visible)

    # Guard against generic static courier search pages (e.g. ACS search form)
    # where the HTML page contains words like "αποστολη" in navigation menus
    # without actually showing results for the user's tracking number.
    if not is_direct_api and code_norm and len(code_norm) >= 4:
        if code_norm not in norm_visible:
            return "cloudflare_or_js", None

    match = detect_step(norm_visible)
    if match:
        step, detail, kw = match
        return "ok", {
            "ok": True,
            "step": step,
            "statusDetail": detail,
            "matchedKeyword": kw,
            "checkedAtMs": now_ms(),
        }

    return "cloudflare_or_js", None


def main() -> int:
    tracking_number = sys.argv[1].strip() if len(sys.argv) >= 2 else ""
    tracking_url = sys.argv[2].strip() if len(sys.argv) >= 3 else ""

    if not tracking_number:
        print(
            json.dumps(
                {
                    "ok": False,
                    "reason": "missing_tracking_number",
                    "checkedAtMs": now_ms(),
                }
            )
        )
        return 0

    candidates = build_candidate_urls(tracking_number, tracking_url)
    if not candidates:
        print(
            json.dumps(
                {
                    "ok": False,
                    "reason": "missing_url",
                    "checkedAtMs": now_ms(),
                }
            )
        )
        return 0

    saw_gate = False
    for url, post_body, ctype in candidates:
        status, resp_ctype, body = fetch_url(url, post_body=post_body, content_type=ctype)
        outcome, payload = analyze_response(
            tracking_number=tracking_number,
            status=status,
            ctype=resp_ctype,
            raw_body=body,
            is_direct_api=post_body is not None,
        )
        if outcome == "ok" and payload is not None:
            print(json.dumps(payload))
            return 0
        if outcome == "cloudflare_or_js":
            saw_gate = True

    print(
        json.dumps(
            {
                "ok": False,
                "reason": "cloudflare_or_js" if saw_gate else "network_error",
                "checkedAtMs": now_ms(),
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
                    "ok": False,
                    "reason": "network_error",
                    "checkedAtMs": now_ms(),
                }
            )
        )
        sys.exit(0)
