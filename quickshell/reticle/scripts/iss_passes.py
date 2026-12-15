#!/usr/bin/env python3
"""
Reticle Shell — Zero-Dependency ISS Flyover Pass Predictor
Propagates ISS LEO GP/TLE elements with Keplerian + J2 nodal/apsidal precession
using Python 3 stdlib only (accurate to ~1 minute over 48 hours).

Usage:
    python3 iss_passes.py <lat_deg> <lon_deg> <tle_cache_path>
"""

import datetime
import json
import math
import os
import sys
import time
import urllib.error
import urllib.request

# WGS-84 & Earth gravity constants (km, s)
MU_EARTH = 398600.4418
R_EARTH = 6378.137
F_WGS84 = 1.0 / 298.257223563
E2_WGS84 = F_WGS84 * (2.0 - F_WGS84)
J2 = 1.08262668e-3
TWO_PI = 2.0 * math.pi

CELESTRAK_URL = "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=json"
WHERETHEISS_URL = "https://api.wheretheiss.at/v1/satellites/25544/tles"
CACHE_TTL_SEC = 6 * 3600


def parse_iso_utc(epoch_str: str) -> float:
    s = str(epoch_str).strip()
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    dt = datetime.datetime.fromisoformat(s)
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=datetime.timezone.utc)
    return dt.timestamp()


def parse_tle_lines(line1: str, line2: str) -> dict:
    l1 = line1.strip()
    l2 = line2.strip()
    if len(l1) < 52 or len(l2) < 63:
        raise ValueError("Invalid TLE line lengths")

    yy = int(l1[18:20])
    year = 2000 + yy if yy < 57 else 1900 + yy
    day_of_year = float(l1[20:32])
    epoch_dt = datetime.datetime(year, 1, 1, tzinfo=datetime.timezone.utc) + datetime.timedelta(
        days=day_of_year - 1.0
    )

    ndot_str = l1[33:43].strip()
    mean_motion_dot = float(ndot_str) if ndot_str else 0.0

    inc_deg = float(l2[8:16].strip())
    raan_deg = float(l2[17:25].strip())
    ecc = float("0." + l2[26:33].strip())
    argp_deg = float(l2[34:42].strip())
    ma_deg = float(l2[43:51].strip())
    mean_motion = float(l2[52:63].strip())

    return {
        "epoch_ts": epoch_dt.timestamp(),
        "inc": math.radians(inc_deg),
        "raan": math.radians(raan_deg),
        "ecc": ecc,
        "argp": math.radians(argp_deg),
        "ma": math.radians(ma_deg),
        "mean_motion": mean_motion,
        "mean_motion_dot": mean_motion_dot,
    }


def parse_gp_dict(obj: dict) -> dict:
    if "line1" in obj and "line2" in obj:
        return parse_tle_lines(obj["line1"], obj["line2"])

    return {
        "epoch_ts": parse_iso_utc(obj["EPOCH"]),
        "inc": math.radians(float(obj["INCLINATION"])),
        "raan": math.radians(float(obj["RA_OF_ASC_NODE"])),
        "ecc": float(obj["ECCENTRICITY"]),
        "argp": math.radians(float(obj["ARG_OF_PERICENTER"])),
        "ma": math.radians(float(obj["MEAN_ANOMALY"])),
        "mean_motion": float(obj["MEAN_MOTION"]),
        "mean_motion_dot": float(obj.get("MEAN_MOTION_DOT", 0.0) or 0.0),
    }


def extract_elements(raw_text: str) -> dict:
    text = raw_text.strip()
    if not text:
        raise ValueError("Empty TLE/GP cache")

    try:
        parsed = json.loads(text)
    except json.JSONDecodeError:
        lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
        l1 = next((ln for ln in lines if ln.startswith("1 ")), None)
        l2 = next((ln for ln in lines if ln.startswith("2 ")), None)
        if l1 and l2:
            return parse_tle_lines(l1, l2)
        raise

    if isinstance(parsed, dict) and "data" in parsed:
        parsed = parsed["data"]

    if isinstance(parsed, list):
        if not parsed:
            raise ValueError("Empty GP array")
        return parse_gp_dict(parsed[0])

    if isinstance(parsed, dict):
        return parse_gp_dict(parsed)

    raise ValueError("Unsupported TLE/GP cache structure")


def fetch_and_cache_tle(cache_path: str) -> str:
    headers = {"User-Agent": "ReticleShell-ISS/1.0"}
    last_err = None
    for url in (CELESTRAK_URL, WHERETHEISS_URL):
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=10) as resp:
                body = resp.read().decode("utf-8", errors="replace").strip()
                if not body:
                    continue
                # Validate before caching
                extract_elements(body)
                parent = os.path.dirname(os.path.abspath(cache_path))
                if parent:
                    os.makedirs(parent, exist_ok=True)
                wrapped = {
                    "fetchedAtMs": int(time.time() * 1000),
                    "data": json.loads(body),
                }
                tmp_path = cache_path + ".tmp"
                with open(tmp_path, "w", encoding="utf-8") as fh:
                    json.dump(wrapped, fh, indent=2)
                os.replace(tmp_path, cache_path)
                return json.dumps(wrapped)
        except Exception as exc:
            last_err = exc
    raise RuntimeError(f"Failed to fetch ISS orbital elements: {last_err}")


def load_elements(cache_path: str) -> dict:
    if os.path.isfile(cache_path):
        try:
            with open(cache_path, "r", encoding="utf-8") as fh:
                raw = fh.read()
            if raw.strip():
                return extract_elements(raw)
        except Exception:
            pass

    raw = fetch_and_cache_tle(cache_path)
    return extract_elements(raw)


class IssPropagator:
    def __init__(self, elem: dict, lat_deg: float, lon_deg: float):
        self.epoch_ts = elem["epoch_ts"]
        self.inc = elem["inc"]
        self.cos_i = math.cos(self.inc)
        self.sin_i = math.sin(self.inc)
        self.raan0 = elem["raan"]
        self.ecc = elem["ecc"]
        self.argp0 = elem["argp"]
        self.ma0 = elem["ma"]

        mm = elem["mean_motion"]
        self.orbit_period_sec = 86400.0 / mm
        self.n = mm * TWO_PI / 86400.0
        self.ndot_half = elem["mean_motion_dot"] * TWO_PI / (86400.0 * 86400.0)

        self.a = (MU_EARTH / (self.n * self.n)) ** (1.0 / 3.0)
        p = self.a * (1.0 - self.ecc * self.ecc)
        j2_term = 1.5 * J2 * self.n * ((R_EARTH / p) ** 2)
        self.raan_dot = -j2_term * self.cos_i
        self.argp_dot = 0.5 * j2_term * (5.0 * self.cos_i * self.cos_i - 1.0)
        self.sqrt_1pe = math.sqrt(1.0 + self.ecc)
        self.sqrt_1me = math.sqrt(1.0 - self.ecc)

        # Precompute observer WGS-84 ECEF position & ENU basis
        lat = math.radians(lat_deg)
        lon = math.radians(lon_deg)
        self.sin_lat = math.sin(lat)
        self.cos_lat = math.cos(lat)
        self.sin_lon = math.sin(lon)
        self.cos_lon = math.cos(lon)

        n_geo = R_EARTH / math.sqrt(1.0 - E2_WGS84 * self.sin_lat * self.sin_lat)
        self.obs_x = n_geo * self.cos_lat * self.cos_lon
        self.obs_y = n_geo * self.cos_lat * self.sin_lon
        self.obs_z = n_geo * (1.0 - E2_WGS84) * self.sin_lat

    def elevation_deg(self, ts: float) -> float:
        dt = ts - self.epoch_ts

        # Mean anomaly with subtle atmospheric drag term
        ma = (self.ma0 + self.n * dt + self.ndot_half * dt * dt) % TWO_PI

        # Solve Kepler's equation E - e*sin(E) = M via Newton-Raphson
        ea = ma + self.ecc * math.sin(ma)
        for _ in range(5):
            f_val = ea - self.ecc * math.sin(ea) - ma
            f_der = 1.0 - self.ecc * math.cos(ea)
            step = f_val / f_der
            ea -= step
            if abs(step) < 1e-12:
                break

        half_ea = 0.5 * ea
        nu = 2.0 * math.atan2(
            self.sqrt_1pe * math.sin(half_ea),
            self.sqrt_1me * math.cos(half_ea),
        )
        r = self.a * (1.0 - self.ecc * math.cos(ea))

        u = self.argp0 + self.argp_dot * dt + nu
        raan = self.raan0 + self.raan_dot * dt

        cos_u = math.cos(u)
        sin_u = math.sin(u)
        cos_o = math.cos(raan)
        sin_o = math.sin(raan)

        x_eci = r * (cos_o * cos_u - sin_o * sin_u * self.cos_i)
        y_eci = r * (sin_o * cos_u + cos_o * sin_u * self.cos_i)
        z_eci = r * (sin_u * self.sin_i)

        # Greenwich Mean Sidereal Time (IAU 1982)
        jd = ts / 86400.0 + 2440587.5
        d_ut = jd - 2451545.0
        t_ut = d_ut / 36525.0
        gmst_deg = (
            280.46061837
            + 360.98564736629 * d_ut
            + 0.000387933 * t_ut * t_ut
            - (t_ut * t_ut * t_ut) / 38710000.0
        ) % 360.0
        gmst = math.radians(gmst_deg)
        cos_g = math.cos(gmst)
        sin_g = math.sin(gmst)

        # ECI -> ECEF
        x_ecef = x_eci * cos_g + y_eci * sin_g
        y_ecef = -x_eci * sin_g + y_eci * cos_g
        z_ecef = z_eci

        # Topocentric range vector
        rx = x_ecef - self.obs_x
        ry = y_ecef - self.obs_y
        rz = z_ecef - self.obs_z

        # ENU projection
        east = -self.sin_lon * rx + self.cos_lon * ry
        north = (
            -self.sin_lat * self.cos_lon * rx
            - self.sin_lat * self.sin_lon * ry
            + self.cos_lat * rz
        )
        up = (
            self.cos_lat * self.cos_lon * rx
            + self.cos_lat * self.sin_lon * ry
            + self.sin_lat * rz
        )

        horiz = math.hypot(east, north)
        return math.degrees(math.atan2(up, horiz))


def refine_crossing(prop: IssPropagator, t_lo: float, t_hi: float, rising: bool) -> float:
    lo = t_lo
    hi = t_hi
    for _ in range(22):
        mid = 0.5 * (lo + hi)
        el = prop.elevation_deg(mid)
        if rising:
            if el < 0.0:
                lo = mid
            else:
                hi = mid
        else:
            if el >= 0.0:
                lo = mid
            else:
                hi = mid
    return 0.5 * (lo + hi)


def refine_peak(prop: IssPropagator, t_start: float, t_end: float) -> tuple:
    inv_phi = (math.sqrt(5.0) - 1.0) / 2.0
    a = t_start
    b = t_end
    c = b - inv_phi * (b - a)
    d = a + inv_phi * (b - a)
    fc = prop.elevation_deg(c)
    fd = prop.elevation_deg(d)

    for _ in range(26):
        if fc < fd:
            a = c
            c = d
            fc = fd
            d = a + inv_phi * (b - a)
            fd = prop.elevation_deg(d)
        else:
            b = d
            d = c
            fd = fc
            c = b - inv_phi * (b - a)
            fc = prop.elevation_deg(c)

    t_peak = 0.5 * (a + b)
    return t_peak, prop.elevation_deg(t_peak)


def compute_curve_progress(now_s: float, rise_s: float, set_s: float, period_s: float) -> float:
    if set_s > rise_s and rise_s <= now_s <= set_s:
        frac = (now_s - rise_s) / (set_s - rise_s)
        return round(0.33 + 0.34 * max(0.0, min(1.0, frac)), 4)

    if now_s < rise_s:
        remaining = rise_s - now_s
        approach_span = max(1800.0, period_s)
        if remaining >= approach_span:
            tail = max(0.0, 1.0 - (remaining - approach_span) / (6.0 * 3600.0))
            return round(0.08 + 0.08 * tail, 4)
        frac = 1.0 - (remaining / approach_span)
        return round(0.16 + 0.17 * max(0.0, min(1.0, frac)), 4)

    depart_frac = min(1.0, (now_s - set_s) / 600.0)
    return round(0.67 + 0.25 * depart_frac, 4)


def find_next_pass(prop: IssPropagator, now_s: float) -> dict:
    # Start 15 minutes before now so any currently active overhead pass is detected
    scan_start = now_s - 900.0
    scan_end = now_s + 48.0 * 3600.0
    step_s = 20.0

    passes = []
    in_pass = False
    rise_guess = scan_start
    prev_t = scan_start
    prev_el = prop.elevation_deg(prev_t)
    if prev_el >= 0.0:
        in_pass = True
        rise_guess = prev_t

    t = scan_start + step_s
    while t <= scan_end:
        el = prop.elevation_deg(t)
        if not in_pass and el >= 0.0:
            in_pass = True
            rise_t = refine_crossing(prop, prev_t, t, rising=True)
            rise_guess = rise_t
        elif in_pass and el < 0.0:
            set_t = refine_crossing(prop, prev_t, t, rising=False)
            in_pass = False
            if set_t > now_s:
                peak_t, max_el = refine_peak(prop, rise_guess, set_t)
                passes.append((rise_guess, peak_t, set_t, max_el))
                # Early exit as soon as we have a qualifying >= 10 deg pass
                if max_el >= 10.0:
                    break
        prev_t = t
        prev_el = el
        t += step_s

    chosen = None
    for p in passes:
        if p[3] >= 10.0:
            chosen = p
            break
    if chosen is None:
        for p in passes:
            if p[3] >= 5.0:
                chosen = p
                break
    if chosen is None and passes:
        chosen = max(passes, key=lambda x: x[3])

    if chosen is None:
        raise RuntimeError("No ISS pass found within next 48 hours")

    rise_s, peak_s, set_s, max_el = chosen
    duration_sec = max(1, int(round(set_s - rise_s)))
    period_sec = int(round(prop.orbit_period_sec))
    progress = compute_curve_progress(now_s, rise_s, set_s, prop.orbit_period_sec)

    return {
        "nextRiseMs": int(round(rise_s * 1000.0)),
        "nextPeakMs": int(round(peak_s * 1000.0)),
        "nextSetMs": int(round(set_s * 1000.0)),
        "maxElevationDeg": round(max_el, 1),
        "durationSec": duration_sec,
        "orbitPeriodSec": period_sec,
        "curveProgress": progress,
    }


def main() -> int:
    if len(sys.argv) < 4:
        sys.stderr.write("Usage: iss_passes.py <lat_deg> <lon_deg> <tle_cache_path>\n")
        return 2

    try:
        lat_deg = float(sys.argv[1])
        lon_deg = float(sys.argv[2])
        cache_path = sys.argv[3]
    except ValueError as exc:
        sys.stderr.write(f"Invalid arguments: {exc}\n")
        return 2

    try:
        elem = load_elements(cache_path)
        prop = IssPropagator(elem, lat_deg, lon_deg)
        result = find_next_pass(prop, time.time())
        sys.stdout.write(json.dumps(result) + "\n")
        return 0
    except Exception as exc:
        sys.stderr.write(f"Error: {exc}\n")
        return 1


if __name__ == "__main__":
    sys.exit(main())
