#!/usr/bin/env python3
"""Generate 6 curated 2560x1440 neo-futuristic tactical stock wallpapers.

Pure Python 3 stdlib only (zlib + struct + math + concurrent.futures).
Zero external dependencies. Writes lossless RGB PNGs into assets/wallpapers/.
"""

from __future__ import annotations

import concurrent.futures
import math
import os
import struct
import time
import zlib
from pathlib import Path

WIDTH = 2560
HEIGHT = 1440


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    body = chunk_type + data
    crc = zlib.crc32(body) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + body + struct.pack(">I", crc)


def write_png_rgb(path: Path, width: int, height: int, rows: list[bytes | bytearray]) -> None:
    """Write an 8-bit RGB lossless PNG from scanline byte buffers (no filter byte yet)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    raw = bytearray((width * 3 + 1) * height)
    stride = width * 3 + 1
    for y, row in enumerate(rows):
        off = y * stride
        raw[off] = 0  # Filter type 0 (None)
        raw[off + 1 : off + stride] = row

    compressed = zlib.compress(bytes(raw), level=6)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png_bytes = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", ihdr)
        + _png_chunk(b"IDAT", compressed)
        + _png_chunk(b"IEND", b"")
    )
    tmp = path.with_suffix(".png.tmp")
    tmp.write_bytes(png_bytes)
    os.replace(tmp, path)


def _clamp_u8(v: float) -> int:
    iv = int(v + 0.5)
    if iv < 0:
        return 0
    if iv > 255:
        return 255
    return iv


def _blend_pixel(row: bytearray, x: int, r: float, g: float, b: float, alpha: float) -> None:
    if x < 0 or x >= WIDTH or alpha <= 0.0:
        return
    if alpha > 1.0:
        alpha = 1.0
    i = x * 3
    inv = 1.0 - alpha
    row[i] = _clamp_u8(row[i] * inv + r * alpha)
    row[i + 1] = _clamp_u8(row[i + 1] * inv + g * alpha)
    row[i + 2] = _clamp_u8(row[i + 2] * inv + b * alpha)


def _add_pixel(row: bytearray, x: int, dr: float, dg: float, db: float) -> None:
    if x < 0 or x >= WIDTH:
        return
    i = x * 3
    nr = row[i] + int(dr + 0.5)
    ng = row[i + 1] + int(dg + 0.5)
    nb = row[i + 2] + int(db + 0.5)
    row[i] = 255 if nr > 255 else (0 if nr < 0 else nr)
    row[i + 1] = 255 if ng > 255 else (0 if ng < 0 else ng)
    row[i + 2] = 255 if nb > 255 else (0 if nb < 0 else nb)


def _draw_circle_aa(
    rows: list[bytearray],
    cx: float,
    cy: float,
    radius: float,
    thickness: float,
    color: tuple[float, float, float],
    alpha: float,
    dashed: bool = False,
    dash_count: int = 72,
) -> None:
    half_t = max(0.55, thickness * 0.5)
    outer = radius + half_t + 1.5
    inner = max(0.0, radius - half_t - 1.5)
    y0 = max(0, int(cy - outer))
    y1 = min(HEIGHT - 1, int(cy + outer))
    cr, cg, cb = color

    for y in range(y0, y1 + 1):
        dy = y - cy
        dy2 = dy * dy
        row = rows[y]
        outer_dx2 = outer * outer - dy2
        if outer_dx2 <= 0:
            continue
        max_dx = int(math.sqrt(outer_dx2)) + 1
        inner_dx2 = inner * inner - dy2
        min_dx = int(math.sqrt(inner_dx2)) - 1 if inner_dx2 > 0 else 0

        # Span left and right segments only (O(circumference), super fast)
        for sign in (-1, 1):
            start_dx = min_dx if sign == 1 else -max_dx
            end_dx = max_dx if sign == 1 else -min_dx
            x_start = max(0, int(cx) + start_dx)
            x_end = min(WIDTH - 1, int(cx) + end_dx)
            for x in range(x_start, x_end + 1):
                dx = x - cx
                dist = math.hypot(dx, dy)
                edge = abs(dist - radius)
                if edge <= half_t + 1.0:
                    cov = 1.0 if edge <= half_t else max(0.0, 1.0 - (edge - half_t))
                    if dashed:
                        ang = math.atan2(dy, dx) + math.pi
                        seg = (ang / (2.0 * math.pi)) * dash_count
                        if (seg - int(seg)) > 0.45:
                            continue
                    _blend_pixel(row, x, cr, cg, cb, alpha * cov)


def _draw_line_aa(
    rows: list[bytearray],
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    color: tuple[float, float, float],
    alpha: float,
    thickness: float = 1.0,
) -> None:
    dx = x1 - x0
    dy = y1 - y0
    steps = int(max(abs(dx), abs(dy))) + 1
    if steps <= 0:
        return
    cr, cg, cb = color
    half_t = thickness * 0.5
    rad = int(math.ceil(half_t))
    for s in range(steps + 1):
        t = s / steps
        px = x0 + dx * t
        py = y0 + dy * t
        ix = int(round(px))
        iy = int(round(py))
        if rad <= 1:
            if 0 <= iy < HEIGHT and 0 <= ix < WIDTH:
                _blend_pixel(rows[iy], ix, cr, cg, cb, alpha)
        else:
            for oy in range(-rad, rad + 1):
                yy = iy + oy
                if 0 <= yy < HEIGHT:
                    row = rows[yy]
                    for ox in range(-rad, rad + 1):
                        d = math.hypot(px - (ix + ox), py - yy)
                        if d <= half_t + 0.6:
                            cov = 1.0 if d <= half_t else max(0.0, 1.0 - (d - half_t) / 0.6)
                            _blend_pixel(row, ix + ox, cr, cg, cb, alpha * cov)


def _draw_dot(
    rows: list[bytearray],
    cx: float,
    cy: float,
    radius: float,
    color: tuple[float, float, float],
    alpha: float,
) -> None:
    cr, cg, cb = color
    ir = int(math.ceil(radius + 1.0))
    ix = int(round(cx))
    iy = int(round(cy))
    for oy in range(-ir, ir + 1):
        yy = iy + oy
        if 0 <= yy < HEIGHT:
            row = rows[yy]
            for ox in range(-ir, ir + 1):
                xx = ix + ox
                if 0 <= xx < WIDTH:
                    d = math.hypot(xx - cx, yy - cy)
                    if d <= radius + 0.8:
                        cov = 1.0 if d <= radius else max(0.0, 1.0 - (d - radius) / 0.8)
                        _blend_pixel(row, xx, cr, cg, cb, alpha * cov)


# ============================================================================
# 1. 01-obsidian-reticle.png
# Deep #07080B obsidian field with subtle concentric optical rangefinder rings
# and faint hairline crosshairs.
# ============================================================================
def generate_01_obsidian_reticle(out_path: Path) -> None:
    cx = WIDTH * 0.5
    cy = HEIGHT * 0.5
    max_r = math.hypot(cx, cy)

    # Precompute radial vignette + subtle optical steel-blue center sheen
    dx2_table = [((x - cx) / max_r) ** 2 for x in range(WIDTH)]
    rows: list[bytearray] = []
    for y in range(HEIGHT):
        dy_n2 = ((y - cy) / max_r) ** 2
        row = bytearray(WIDTH * 3)
        for x in range(WIDTH):
            r2 = dx2_table[x] + dy_n2
            glow = math.exp(-r2 * 4.2)
            outer_vig = max(0.0, 1.0 - r2 * 0.55)
            # Base #07080B (7, 8, 11) with whisper-soft cool optical steel bloom at center
            r = 5.5 + 2.5 * outer_vig + 13.0 * glow
            g = 6.5 + 3.0 * outer_vig + 20.0 * glow
            b = 9.0 + 4.5 * outer_vig + 34.0 * glow
            i = x * 3
            row[i] = int(r)
            row[i + 1] = int(g)
            row[i + 2] = int(b)
        rows.append(row)

    # Subtle micro-grid ticks across field
    grid_col = (95.0, 130.0, 175.0)
    for gx in range(160, WIDTH, 160):
        for gy in range(120, HEIGHT, 120):
            _draw_line_aa(rows, gx - 3, gy, gx + 3, gy, grid_col, 0.08, 1.0)
            _draw_line_aa(rows, gx, gy - 3, gx, gy + 3, grid_col, 0.08, 1.0)

    # Concentric optical rangefinder rings
    ring_specs = [
        (110.0, 1.2, (130.0, 178.0, 230.0), 0.22, False, 0),
        (230.0, 1.0, (110.0, 155.0, 210.0), 0.16, True, 96),
        (370.0, 1.4, (145.0, 192.0, 245.0), 0.24, False, 0),
        (520.0, 1.0, (98.0, 142.0, 196.0), 0.14, True, 144),
        (680.0, 1.1, (86.0, 128.0, 182.0), 0.12, False, 0),
        (880.0, 1.0, (70.0, 108.0, 158.0), 0.08, True, 180),
    ]
    for rad, thk, col, alp, dashed, dcnt in ring_specs:
        _draw_circle_aa(rows, cx, cy, rad, thk, col, alp, dashed=dashed, dash_count=dcnt)

    # Fine rangefinder degree ticks along main 370px ring
    for deg in range(0, 360, 5):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        major = (deg % 30 == 0)
        r_in = 370.0 - (14.0 if major else 6.0)
        r_out = 370.0 + (14.0 if major else 6.0)
        _draw_line_aa(
            rows,
            cx + ca * r_in,
            cy + sa * r_in,
            cx + ca * r_out,
            cy + sa * r_out,
            (155.0, 202.0, 255.0),
            0.30 if major else 0.12,
            1.2 if major else 1.0,
        )

    # Faint hairline crosshairs with clean optical center gap
    hair_col = (145.0, 188.0, 238.0)
    # Horizontal
    for x in range(0, WIDTH):
        dist = abs(x - cx)
        if dist < 24.0:
            continue
        fade = math.exp(-((dist / (WIDTH * 0.42)) ** 2)) * 0.22
        if fade > 0.005:
            _blend_pixel(rows[int(cy)], x, hair_col[0], hair_col[1], hair_col[2], fade)
    # Vertical
    for y in range(0, HEIGHT):
        dist = abs(y - cy)
        if dist < 24.0:
            continue
        fade = math.exp(-((dist / (HEIGHT * 0.46)) ** 2)) * 0.22
        if fade > 0.005:
            _blend_pixel(rows[y], int(cx), hair_col[0], hair_col[1], hair_col[2], fade)

    # Calibrated stadia hash marks along axes
    for d in range(60, 500, 40):
        tick = 8 if d % 120 == 0 else 4
        for s in (-1, 1):
            _draw_line_aa(rows, cx + s * d, cy - tick, cx + s * d, cy + tick, hair_col, 0.24, 1.0)
            _draw_line_aa(rows, cx - tick, cy + s * d, cx + tick, cy + s * d, hair_col, 0.24, 1.0)

    # Crisp center optical reticle pip
    _draw_dot(rows, cx, cy, 3.0, (185.0, 220.0, 255.0), 0.72)

    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


# ============================================================================
# 2. 02-topo-lattice.png
# Dark slate terrain elevation contour lines with muted cyan-steel micro-coordinates.
# ============================================================================
def generate_02_topo_lattice(out_path: Path) -> None:
    # Build smooth multi-harmonic terrain heightfield at 1/2 scale then evaluate cleanly per pixel
    # Using precomputed trigonometric basis along X and Y makes 2560x1440 blazing fast!
    xs = [x / WIDTH for x in range(WIDTH)]
    ys = [y / HEIGHT for y in range(HEIGHT)]

    sin_x1 = [math.sin(u * 6.28318 * 1.6 + 0.4) for u in xs]
    cos_x1 = [math.cos(u * 6.28318 * 1.6 + 0.4) for u in xs]
    sin_x2 = [math.sin(u * 6.28318 * 3.1 - 1.1) for u in xs]
    cos_x2 = [math.cos(u * 6.28318 * 3.1 - 1.1) for u in xs]
    sin_x3 = [math.sin(u * 6.28318 * 5.3 + 2.0) for u in xs]
    sin_x4 = [math.sin(u * 6.28318 * 2.2 - 0.5) for u in xs]

    rows: list[bytearray] = []
    levels = 18.0
    for y in range(HEIGHT):
        v = ys[y]
        sy1 = math.sin(v * 6.28318 * 1.4 - 0.3)
        cy1 = math.cos(v * 6.28318 * 1.4 - 0.3)
        sy2 = math.sin(v * 6.28318 * 2.7 + 0.9)
        cy2 = math.cos(v * 6.28318 * 2.7 + 0.9)
        sy3 = math.cos(v * 6.28318 * 4.4 - 1.5)
        cy4 = math.cos(v * 6.28318 * 1.9 + 1.2)

        row = bytearray(WIDTH * 3)
        # Base dark slate gradient
        base_r = 9.0 + 5.0 * (1.0 - v)
        base_g = 13.0 + 7.0 * (1.0 - v)
        base_b = 18.0 + 10.0 * (1.0 - v)

        for x in range(WIDTH):
            h = (
                0.38 * (sin_x1[x] * cy1 + cos_x1[x] * sy1)
                + 0.24 * (sin_x2[x] * sy2 - cos_x2[x] * cy2)
                + 0.16 * (sin_x3[x] * sy3)
                + 0.22 * (sin_x4[x] * cy4)
            )
            # Contour band distance
            scaled = (h + 1.2) * levels
            frac = scaled - math.floor(scaled)
            dist = min(frac, 1.0 - frac)

            # Major contour every 4th band
            band_idx = int(math.floor(scaled + 0.5))
            is_major = (band_idx % 4 == 0)

            r = base_r + max(0.0, h) * 7.0
            g = base_g + max(0.0, h) * 14.0
            b = base_b + max(0.0, h) * 20.0

            thresh = 0.055 if is_major else 0.036
            if dist < thresh:
                line_a = (1.0 - dist / thresh) * (0.42 if is_major else 0.19)
                r = r * (1.0 - line_a) + 92.0 * line_a
                g = g * (1.0 - line_a) + 196.0 * line_a
                b = b * (1.0 - line_a) + 224.0 * line_a

            i = x * 3
            row[i] = int(r)
            row[i + 1] = int(g)
            row[i + 2] = int(b)
        rows.append(row)

    # Muted cyan-steel lattice & micro-coordinate cross marks
    lat_col = (104.0, 206.0, 232.0)
    for gx in range(256, WIDTH, 256):
        for y in range(0, HEIGHT, 4):
            _blend_pixel(rows[y], gx, lat_col[0], lat_col[1], lat_col[2], 0.07)
    for gy in range(240, HEIGHT, 240):
        row = rows[gy]
        for x in range(0, WIDTH, 4):
            _blend_pixel(row, x, lat_col[0], lat_col[1], lat_col[2], 0.07)

    for gx in range(256, WIDTH, 256):
        for gy in range(240, HEIGHT, 240):
            _draw_line_aa(rows, gx - 7, gy, gx + 7, gy, lat_col, 0.34, 1.0)
            _draw_line_aa(rows, gx, gy - 7, gx, gy + 7, lat_col, 0.34, 1.0)
            _draw_dot(rows, gx, gy, 1.5, (148.0, 228.0, 248.0), 0.55)

    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


# ============================================================================
# 3. 03-monolith-slate.png
# Architectural dark titanium brushed gradient with razor-sharp diagonal light refraction.
# ============================================================================
def generate_03_monolith_slate(out_path: Path) -> None:
    # Subtle deterministic horizontal brushed titanium micro-grain per row
    grain = [((math.sin(y * 12.9898) * 43758.5453) % 1.0 - 0.5) * 3.2 for y in range(HEIGHT)]

    rows: list[bytearray] = []
    # Diagonal plane equation: d = (x / W) * 0.78 + (y / H) * 0.62
    x_term = [(x / WIDTH) * 0.78 for x in range(WIDTH)]
    x_norm = [x / WIDTH for x in range(WIDTH)]

    for y in range(HEIGHT):
        yn = y / HEIGHT
        y_term = yn * 0.62
        g_off = grain[y]
        row = bytearray(WIDTH * 3)

        for x in range(WIDTH):
            d = x_term[x] + y_term
            # Architectural stepped titanium monolith planes
            base = 11.0 + 18.0 * (1.0 - yn * 0.55) + 12.0 * (1.0 - x_norm[x] * 0.4)

            # Primary razor-sharp diagonal refraction edge at d = 0.68
            delta1 = d - 0.68
            if delta1 < 0.0:
                # Cool shadowed titanium slab
                slab_shift = -4.5
                spec1 = math.exp(-((delta1 / 0.006) ** 2)) * 42.0
            else:
                # Brighter refracted architectural bevel falling off cleanly
                slab_shift = 7.5 * math.exp(-delta1 * 3.2)
                spec1 = math.exp(-((delta1 / 0.018) ** 2)) * 68.0 + math.exp(-((delta1 / 0.14) ** 2)) * 22.0

            # Secondary hairline chamfer refraction at d = 0.76
            delta2 = abs(d - 0.765)
            spec2 = math.exp(-((delta2 / 0.0022) ** 2)) * 46.0

            # Subtle opposing reflection beam at d = 0.44
            delta3 = abs(d - 0.44)
            spec3 = math.exp(-((delta3 / 0.0035) ** 2)) * 18.0

            lum = base + slab_shift + g_off
            spec = spec1 + spec2 + spec3

            # Cool brushed titanium hue (slate blue-silver)
            r = lum * 0.90 + spec * 0.78
            g = lum * 0.98 + spec * 0.90
            b = lum * 1.14 + spec * 1.12

            i = x * 3
            row[i] = _clamp_u8(r)
            row[i + 1] = _clamp_u8(g)
            row[i + 2] = _clamp_u8(b)
        rows.append(row)

    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


# ============================================================================
# 4. 04-radar-sweep.png
# Midnight tactical azimuth grid with soft emerald-phosphor arc falloff.
# ============================================================================
def generate_04_radar_sweep(out_path: Path) -> None:
    cx = WIDTH * 0.56
    cy = HEIGHT * 0.52
    max_r = min(WIDTH, HEIGHT) * 0.62
    sweep_angle = -0.58  # ~ -33 deg (upper-right tactical vector)
    two_pi = 2.0 * math.pi

    rows: list[bytearray] = []
    for y in range(HEIGHT):
        dy = y - cy
        row = bytearray(WIDTH * 3)
        for x in range(WIDTH):
            dx = x - cx
            dist = math.hypot(dx, dy)
            rn = dist / max_r

            # Base midnight pine-obsidian
            vig = math.exp(-rn * rn * 0.95)
            r = 4.0 + 3.0 * vig
            g = 8.0 + 9.0 * vig
            b = 8.0 + 7.0 * vig

            if rn < 1.18:
                ang = math.atan2(dy, dx)
                # Trailing clockwise phosphor falloff behind sweep_angle
                diff = (sweep_angle - ang) % two_pi
                if diff < 1.55:
                    arc_falloff = math.exp(-diff * 3.1) * math.exp(-max(0.0, rn - 0.85) * 4.5)
                    # Bright leading sweep beam
                    beam = math.exp(-((diff / 0.012) ** 2)) * (1.0 - min(1.0, rn * 0.92))
                    glow = arc_falloff * 0.72 + beam * 1.35
                    r += glow * 20.0
                    g += glow * 136.0
                    b += glow * 88.0

            i = x * 3
            row[i] = _clamp_u8(r)
            row[i + 1] = _clamp_u8(g)
            row[i + 2] = _clamp_u8(b)
        rows.append(row)

    # Azimuth range circles
    ph_col = (52.0, 214.0, 146.0)
    for frac, alp, dashed in [
        (0.22, 0.24, False),
        (0.44, 0.18, True),
        (0.66, 0.26, False),
        (0.88, 0.16, True),
        (1.00, 0.22, False),
    ]:
        _draw_circle_aa(rows, cx, cy, max_r * frac, 1.2, ph_col, alp, dashed=dashed, dash_count=120)

    # Azimuth radial spokes every 30 degrees
    for deg in range(0, 360, 30):
        a = math.radians(deg)
        _draw_line_aa(
            rows,
            cx + math.cos(a) * 32.0,
            cy + math.sin(a) * 32.0,
            cx + math.cos(a) * max_r,
            cy + math.sin(a) * max_r,
            ph_col,
            0.14 if deg % 90 != 0 else 0.24,
            1.0,
        )

    # Crisp sweep vector ray
    _draw_line_aa(
        rows,
        cx,
        cy,
        cx + math.cos(sweep_angle) * max_r,
        cy + math.sin(sweep_angle) * max_r,
        (110.0, 248.0, 186.0),
        0.65,
        1.6,
    )

    # Subtle phosphor contact blips inside the active trail
    contacts = [
        (sweep_angle - 0.18, 0.52, 4.5, 0.80),
        (sweep_angle - 0.44, 0.73, 3.5, 0.55),
        (sweep_angle - 0.85, 0.36, 3.0, 0.36),
    ]
    for c_ang, c_rn, c_rad, c_alp in contacts:
        bx = cx + math.cos(c_ang) * (max_r * c_rn)
        by = cy + math.sin(c_ang) * (max_r * c_rn)
        _draw_dot(rows, bx, by, c_rad, (124.0, 255.0, 196.0), c_alp)
        _draw_circle_aa(rows, bx, by, c_rad + 7.0, 1.0, ph_col, c_alp * 0.45)

    _draw_dot(rows, cx, cy, 4.0, (140.0, 255.0, 204.0), 0.85)
    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


# ============================================================================
# 5. 05-ballistic-grid.png
# Cold gunmetal dot-matrix coordinate grid with subtle amber telemetry accents.
# ============================================================================
def generate_05_ballistic_grid(out_path: Path) -> None:
    cx = WIDTH * 0.5
    cy = HEIGHT * 0.54
    max_r = math.hypot(cx, cy)
    dx2_t = [((x - cx) / max_r) ** 2 for x in range(WIDTH)]

    rows: list[bytearray] = []
    for y in range(HEIGHT):
        dy2 = ((y - cy) / max_r) ** 2
        row = bytearray(WIDTH * 3)
        for x in range(WIDTH):
            r2 = dx2_t[x] + dy2
            field = math.exp(-r2 * 1.9)
            # Cold gunmetal base (#0D1014 -> #161A20)
            r = 10.0 + 13.0 * field
            g = 12.0 + 15.0 * field
            b = 15.0 + 19.0 * field
            i = x * 3
            row[i] = int(r)
            row[i + 1] = int(g)
            row[i + 2] = int(b)
        rows.append(row)

    # Subtle ballistic elevation parabola arc in muted amber
    amber = (242.0, 162.0, 48.0)
    amber_bright = (255.0, 188.0, 84.0)
    prev_px, prev_py = None, None
    for s in range(0, 640):
        t = s / 639.0
        px = WIDTH * (0.14 + 0.72 * t)
        # Smooth ballistic arc peaking gently right-of-center
        py = HEIGHT * (0.76 - 0.36 * math.sin(t * math.pi) ** 0.85)
        if prev_px is not None:
            fade = math.sin(t * math.pi)
            _draw_line_aa(rows, prev_px, prev_py, px, py, amber, 0.32 * fade + 0.08, 1.4)
        prev_px, prev_py = px, py

    # Crisp gunmetal dot-matrix coordinate lattice (40px pitch)
    dot_col = (128.0, 146.0, 168.0)
    step = 40
    for gy in range(step, HEIGHT, step):
        for gx in range(step, WIDTH, step):
            dist_n = math.hypot((gx - cx) / WIDTH, (gy - cy) / HEIGHT)
            is_major = (gx % 200 == 0 and gy % 200 == 0)
            alp = max(0.05, (0.34 if is_major else 0.15) * math.exp(-dist_n * 1.7))
            if is_major:
                _draw_dot(rows, gx, gy, 2.0, (170.0, 190.0, 212.0), alp)
            else:
                _draw_dot(rows, gx, gy, 1.1, dot_col, alp)

    # Telemetry amber key waypoints along the trajectory
    for t in (0.28, 0.50, 0.74):
        px = WIDTH * (0.14 + 0.72 * t)
        py = HEIGHT * (0.76 - 0.36 * math.sin(t * math.pi) ** 0.85)
        _draw_circle_aa(rows, px, py, 14.0, 1.2, amber, 0.45)
        _draw_dot(rows, px, py, 3.2, amber_bright, 0.88)
        # Vertical telemetry drop hairline to baseline
        for y in range(int(py) + 18, int(HEIGHT * 0.76), 6):
            _blend_pixel(rows[y], int(px), amber[0], amber[1], amber[2], 0.20)

    # Clean horizontal ballistic datum rail
    base_y = int(HEIGHT * 0.76)
    for x in range(int(WIDTH * 0.12), int(WIDTH * 0.88)):
        _blend_pixel(rows[base_y], x, amber[0], amber[1], amber[2], 0.16)

    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


# ============================================================================
# 6. 06-abyssal-horizon.png
# Ultra-clean OLED #050507 dark horizon with a faint cool-indigo atmospheric glow.
# ============================================================================
def generate_06_abyssal_horizon(out_path: Path) -> None:
    horizon_y = HEIGHT * 0.66
    cx = WIDTH * 0.5
    # Precompute horizontal Gaussian envelope for atmospheric horizon bloom
    x_env = [math.exp(-(((x - cx) / (WIDTH * 0.44)) ** 2)) for x in range(WIDTH)]
    x_wide = [math.exp(-(((x - cx) / (WIDTH * 0.72)) ** 2)) for x in range(WIDTH)]

    rows: list[bytearray] = []
    for y in range(HEIGHT):
        dy = (y - horizon_y) / HEIGHT
        if dy <= 0.0:
            # Upper atmosphere: smooth exponential indigo rise above horizon
            atmo_band = math.exp(dy * 9.5)
            deep_sky = math.exp(dy * 3.0)
            sharp_rim = math.exp(-((dy / 0.0055) ** 2))
        else:
            # Below horizon: crisp abyssal reflection falloff into pure OLED #050507
            atmo_band = math.exp(-dy * 18.0) * 0.48
            deep_sky = math.exp(-dy * 8.5) * 0.25
            sharp_rim = math.exp(-((dy / 0.0035) ** 2)) * 0.85

        row = bytearray(WIDTH * 3)
        for x in range(WIDTH):
            xe = x_env[x]
            xw = x_wide[x]

            # Pure OLED #050507 (5, 5, 7) base
            glow_main = atmo_band * (0.35 + 0.65 * xe)
            glow_wide = deep_sky * (0.25 + 0.75 * xw)
            rim = sharp_rim * (0.20 + 0.80 * xe)

            r = 5.0 + glow_wide * 12.0 + glow_main * 26.0 + rim * 64.0
            g = 5.0 + glow_wide * 16.0 + glow_main * 36.0 + rim * 88.0
            b = 7.0 + glow_wide * 38.0 + glow_main * 92.0 + rim * 168.0

            i = x * 3
            row[i] = _clamp_u8(r)
            row[i + 1] = _clamp_u8(g)
            row[i + 2] = _clamp_u8(b)
        rows.append(row)

    # Whisper-fine optical horizon calibration ticks on outer thirds
    hy = int(horizon_y)
    rim_col = (130.0, 152.0, 245.0)
    for frac in (0.20, 0.35, 0.50, 0.65, 0.80):
        tx = int(WIDTH * frac)
        _draw_line_aa(rows, tx, hy - 5, tx, hy + 5, rim_col, 0.22, 1.0)

    write_png_rgb(out_path, WIDTH, HEIGHT, rows)


def _run_job(spec: tuple[str, Path]) -> tuple[str, float, int]:
    name, path = spec
    t0 = time.perf_counter()
    generators = {
        "01-obsidian-reticle.png": generate_01_obsidian_reticle,
        "02-topo-lattice.png": generate_02_topo_lattice,
        "03-monolith-slate.png": generate_03_monolith_slate,
        "04-radar-sweep.png": generate_04_radar_sweep,
        "05-ballistic-grid.png": generate_05_ballistic_grid,
        "06-abyssal-horizon.png": generate_06_abyssal_horizon,
    }
    generators[name](path)
    dt = time.perf_counter() - t0
    return name, dt, path.stat().st_size


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    out_dir = repo_root / "assets" / "wallpapers"
    out_dir.mkdir(parents=True, exist_ok=True)

    jobs = [
        ("01-obsidian-reticle.png", out_dir / "01-obsidian-reticle.png"),
        ("02-topo-lattice.png", out_dir / "02-topo-lattice.png"),
        ("03-monolith-slate.png", out_dir / "03-monolith-slate.png"),
        ("04-radar-sweep.png", out_dir / "04-radar-sweep.png"),
        ("05-ballistic-grid.png", out_dir / "05-ballistic-grid.png"),
        ("06-abyssal-horizon.png", out_dir / "06-abyssal-horizon.png"),
    ]

    t_all = time.perf_counter()
    with concurrent.futures.ProcessPoolExecutor(max_workers=min(6, os.cpu_count() or 2)) as pool:
        for name, dt, size in pool.map(_run_job, jobs):
            print(f"[stock-wallpapers] {name:26s} {WIDTH}x{HEIGHT}  {size / 1024:7.1f} KiB  ({dt:.2f}s)")
    print(f"[stock-wallpapers] Generated 6 wallpapers in {time.perf_counter() - t_all:.2f}s -> {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
