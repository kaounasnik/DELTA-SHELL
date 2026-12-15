#!/usr/bin/env python3
"""Zero-dependency 8-bit arcade SFX synthesizer for Reticle Shell games.

Generates crisp 22050Hz 16-bit mono WAV clips into ~/.cache/reticle/sfx/
using strictly Python 3 stdlib (wave, struct, math, os, sys).
"""

import math
import os
import struct
import sys
import wave

SAMPLE_RATE = 22050
MAX_AMP = 24500  # Headroom below 32767 to prevent clipping


def cache_dir() -> str:
    return os.path.join(os.path.expanduser("~"), ".cache", "reticle", "sfx")


def write_wav(path: str, samples: list[float]) -> None:
    tmp_path = path + ".tmp"
    with wave.open(tmp_path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        buf = bytearray(len(samples) * 2)
        for i, s in enumerate(samples):
            clamped = max(-1.0, min(1.0, s))
            struct.pack_into("<h", buf, i * 2, int(clamped * MAX_AMP))
        wf.writeframes(bytes(buf))
    os.replace(tmp_path, path)


def square(phase: float, duty: float = 0.5) -> float:
    return 1.0 if (phase % 1.0) < duty else -1.0


def triangle(phase: float) -> float:
    p = phase % 1.0
    return 4.0 * p - 1.0 if p < 0.5 else 3.0 - 4.0 * p


def sine(phase: float) -> float:
    return math.sin(2.0 * math.pi * phase)


def env_ad(t: float, dur: float, attack: float = 0.004, release: float = 0.015) -> float:
    if t < attack and attack > 0:
        return t / attack
    rem = dur - t
    if rem < release and release > 0:
        return max(0.0, rem / release)
    return 1.0


def tone_sweep(
    f0: float,
    f1: float,
    dur: float,
    wave_fn=square,
    vol: float = 0.65,
    attack: float = 0.004,
    release: float = 0.012,
    exp_curve: bool = True,
) -> list[float]:
    n = max(1, int(SAMPLE_RATE * dur))
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        if exp_curve and f0 > 0 and f1 > 0:
            freq = f0 * ((f1 / f0) ** u)
        else:
            freq = f0 + (f1 - f0) * u
        phase += freq / SAMPLE_RATE
        out[i] = wave_fn(phase) * env_ad(t, dur, attack, release) * vol
    return out


def render_notes(
    notes: list[tuple[float, float]],
    wave_fn=square,
    vol: float = 0.62,
    staccato: float = 0.88,
) -> list[float]:
    out: list[float] = []
    for freq, dur in notes:
        n = max(1, int(SAMPLE_RATE * dur))
        if freq <= 0.0:
            out.extend([0.0] * n)
            continue
        active_dur = dur * staccato
        active_n = max(1, int(SAMPLE_RATE * active_dur))
        phase = 0.0
        for i in range(n):
            if i < active_n:
                t = i / SAMPLE_RATE
                phase += freq / SAMPLE_RATE
                env = env_ad(t, active_dur, 0.004, min(0.018, active_dur * 0.25))
                out.append(wave_fn(phase) * env * vol)
            else:
                out.append(0.0)
    return out


def mix_tracks(a: list[float], b: list[float]) -> list[float]:
    length = max(len(a), len(b))
    out = [0.0] * length
    for i in range(length):
        va = a[i] if i < len(a) else 0.0
        vb = b[i] if i < len(b) else 0.0
        out[i] = max(-1.0, min(1.0, va + vb))
    return out


def note_hz(name: str) -> float:
    if name == "-":
        return 0.0
    semis = {
        "C": -9, "C#": -8, "Db": -8,
        "D": -7, "D#": -6, "Eb": -6,
        "E": -5,
        "F": -4, "F#": -3, "Gb": -3,
        "G": -2, "G#": -1, "Ab": -1,
        "A": 0, "A#": 1, "Bb": 1,
        "B": 2,
    }
    if len(name) >= 3 and name[1] in ("#", "b"):
        pitch, octave = name[:2], int(name[2:])
    else:
        pitch, octave = name[0], int(name[1:])
    n = semis[pitch] + (octave - 4) * 12
    return 440.0 * (2.0 ** (n / 12.0))


# =============================================================================
# DINO SFX
# =============================================================================
def gen_dino_jump() -> list[float]:
    # Authentic crisp Chrome T-Rex rising square-wave jump blip
    return tone_sweep(
        260.0,
        640.0,
        0.092,
        wave_fn=lambda p: square(p, 0.42),
        vol=0.58,
        attack=0.003,
        release=0.018,
    )


def gen_dino_score() -> list[float]:
    # Authentic 2-note 100-point checkpoint chime (C6 -> E6)
    return render_notes(
        [
            (note_hz("C6"), 0.082),
            (note_hz("E6"), 0.210),
        ],
        wave_fn=lambda p: square(p, 0.5),
        vol=0.56,
        staccato=0.94,
    )


def gen_dino_hit() -> list[float]:
    # Low crunchy game-over buzz (square + deterministic LFSR crunch)
    dur = 0.23
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    lfsr = 0xACE1
    noise_val = 1.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        freq = 155.0 * ((68.0 / 155.0) ** u)
        phase += freq / SAMPLE_RATE
        if i % 14 == 0:
            bit = ((lfsr >> 0) ^ (lfsr >> 2) ^ (lfsr >> 3) ^ (lfsr >> 5)) & 1
            lfsr = (lfsr >> 1) | (bit << 15)
            noise_val = 1.0 if (lfsr & 1) else -1.0
        pulse = square(phase, 0.5)
        gate = 1.0 if (int(t * 42) % 2 == 0 or t < 0.08) else 0.45
        decay = max(0.0, 1.0 - (u ** 1.4))
        out[i] = (pulse * 0.65 + noise_val * 0.35) * decay * gate * 0.68
    return out


# =============================================================================
# PAC-MAN SFX
# =============================================================================
def gen_pac_start() -> list[float]:
    # Classic Namco Pac-Man opening riff (snappy ~2.75s)
    step = 0.086  # 16th-note grid (~174 BPM feel)
    lead_seq = [
        ("B4", 1), ("B5", 1), ("F#5", 1), ("D#5", 1),
        ("B5", 0.5), ("F#5", 1.5), ("D#5", 2),
        ("C5", 1), ("C6", 1), ("G5", 1), ("E5", 1),
        ("C6", 0.5), ("G5", 1.5), ("E5", 2),
        ("B4", 1), ("B5", 1), ("F#5", 1), ("D#5", 1),
        ("B5", 0.5), ("F#5", 1.5), ("D#5", 2),
        ("D#5", 0.5), ("E5", 0.5), ("F5", 1),
        ("F5", 0.5), ("F#5", 0.5), ("G5", 1),
        ("G5", 0.5), ("G#5", 0.5), ("A5", 1),
        ("B5", 2),
    ]
    bass_seq = [
        ("B2", 3), ("F#3", 1), ("B2", 3), ("F#3", 1),
        ("C3", 3), ("G3", 1), ("C3", 3), ("G3", 1),
        ("B2", 3), ("F#3", 1), ("B2", 3), ("F#3", 1),
        ("F#3", 2), ("G3", 2), ("A3", 2), ("B3", 2),
    ]
    lead = render_notes(
        [(note_hz(n), d * step) for n, d in lead_seq],
        wave_fn=lambda p: square(p, 0.38) * 0.72 + triangle(p) * 0.28,
        vol=0.52,
        staccato=0.84,
    )
    bass = render_notes(
        [(note_hz(n), d * step) for n, d in bass_seq],
        wave_fn=triangle,
        vol=0.38,
        staccato=0.90,
    )
    return mix_tracks(lead, bass)


def gen_pac_waka1() -> list[float]:
    # Rising chomp ("wa")
    return tone_sweep(
        215.0,
        495.0,
        0.074,
        wave_fn=lambda p: triangle(p) * 0.62 + square(p, 0.35) * 0.38,
        vol=0.55,
        attack=0.003,
        release=0.014,
    )


def gen_pac_waka2() -> list[float]:
    # Falling chomp ("ka")
    return tone_sweep(
        485.0,
        205.0,
        0.074,
        wave_fn=lambda p: triangle(p) * 0.62 + square(p, 0.35) * 0.38,
        vol=0.55,
        attack=0.003,
        release=0.014,
    )


def gen_pac_power() -> list[float]:
    # Frightened siren warble pulse
    dur = 0.28
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        lfo = 0.5 + 0.5 * math.sin(2.0 * math.pi * 11.0 * t)
        freq = 290.0 + 210.0 * lfo
        phase += freq / SAMPLE_RATE
        out[i] = (triangle(phase) * 0.6 + square(phase, 0.45) * 0.4) * env_ad(t, dur, 0.005, 0.025) * 0.54
    return out


def gen_pac_eat_ghost() -> list[float]:
    # Crisp rising arcade synth chirp
    dur = 0.32
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        base = 240.0 * ((1480.0 / 240.0) ** u)
        vib = 1.0 + 0.09 * math.sin(2.0 * math.pi * 34.0 * t)
        phase += (base * vib) / SAMPLE_RATE
        out[i] = (square(phase, 0.42) * 0.65 + sine(phase) * 0.35) * env_ad(t, dur, 0.004, 0.025) * 0.58
    return out


def gen_pac_fruit() -> list[float]:
    # Classic bonus fruit chime
    out: list[float] = []
    out.extend(tone_sweep(560.0, 1180.0, 0.075, wave_fn=triangle, vol=0.58, attack=0.003, release=0.008))
    out.extend(tone_sweep(1180.0, 680.0, 0.075, wave_fn=triangle, vol=0.58, attack=0.003, release=0.008))
    out.extend(tone_sweep(740.0, 1460.0, 0.115, wave_fn=lambda p: triangle(p) * 0.6 + square(p, 0.4) * 0.4, vol=0.58, attack=0.003, release=0.02))
    return out


def gen_pac_death() -> list[float]:
    # Iconic 6-step descending warble + classic double pop
    out: list[float] = []
    swoops = [
        (580.0, 440.0),
        (535.0, 385.0),
        (480.0, 330.0),
        (425.0, 275.0),
        (370.0, 220.0),
        (315.0, 165.0),
    ]
    for hi, lo in swoops:
        out.extend(tone_sweep(hi, lo, 0.088, wave_fn=lambda p: sine(p) * 0.65 + triangle(p) * 0.35, vol=0.60, attack=0.003, release=0.006))
        out.extend(tone_sweep(lo, hi * 0.88, 0.056, wave_fn=lambda p: sine(p) * 0.65 + triangle(p) * 0.35, vol=0.56, attack=0.003, release=0.006))
    # Brief pause then iconic two upward pops
    out.extend([0.0] * int(SAMPLE_RATE * 0.045))
    out.extend(tone_sweep(145.0, 520.0, 0.085, wave_fn=lambda p: square(p, 0.4) * 0.55 + triangle(p) * 0.45, vol=0.62, attack=0.002, release=0.012))
    out.extend([0.0] * int(SAMPLE_RATE * 0.032))
    out.extend(tone_sweep(165.0, 660.0, 0.105, wave_fn=lambda p: square(p, 0.4) * 0.55 + triangle(p) * 0.45, vol=0.64, attack=0.002, release=0.018))
    return out


def gen_pac_level() -> list[float]:
    # Stage-clear celebratory arcade arpeggio
    return render_notes(
        [
            (note_hz("C5"), 0.085),
            (note_hz("E5"), 0.085),
            (note_hz("G5"), 0.085),
            (note_hz("C6"), 0.140),
            (note_hz("G5"), 0.085),
            (note_hz("C6"), 0.280),
        ],
        wave_fn=lambda p: square(p, 0.42) * 0.7 + triangle(p) * 0.3,
        vol=0.56,
        staccato=0.88,
    )


# =============================================================================
# TETRIS SFX
# =============================================================================
def gen_tetris_move() -> list[float]:
    # Ultra-short subtle mechanical tactile tick (~22ms)
    dur = 0.022
    n = max(1, int(SAMPLE_RATE * dur))
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        freq = 760.0 * ((420.0 / 760.0) ** u)
        phase += freq / SAMPLE_RATE
        decay = (1.0 - u) ** 1.8
        env = env_ad(t, dur, 0.0015, 0.008) * decay
        out[i] = (triangle(phase) * 0.65 + square(phase, 0.25) * 0.35) * env * 0.42
    return out


def gen_tetris_rotate() -> list[float]:
    # Crisp clean rising pitch blip (~48ms)
    return tone_sweep(
        520.0,
        980.0,
        0.048,
        wave_fn=lambda p: square(p, 0.30) * 0.55 + triangle(p) * 0.45,
        vol=0.46,
        attack=0.002,
        release=0.014,
    )


def gen_tetris_lock() -> list[float]:
    # Warm tactile low thud (~72ms)
    dur = 0.072
    n = max(1, int(SAMPLE_RATE * dur))
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        freq = 185.0 * ((76.0 / 185.0) ** u)
        phase += freq / SAMPLE_RATE
        decay = (1.0 - u) ** 1.5
        out[i] = (sine(phase) * 0.68 + triangle(phase) * 0.32) * env_ad(t, dur, 0.002, 0.022) * decay * 0.66
    return out


def gen_tetris_harddrop() -> list[float]:
    # Punchy descending bass snap + crisp impact transient (~105ms)
    dur = 0.105
    n = max(1, int(SAMPLE_RATE * dur))
    out = [0.0] * n
    phase = 0.0
    sub_phase = 0.0
    lfsr = 0xBEEF
    noise_val = 1.0
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / max(1, n - 1)
        freq = 320.0 * ((58.0 / 320.0) ** (u ** 0.72))
        phase += freq / SAMPLE_RATE
        sub_phase += (freq * 0.5) / SAMPLE_RATE
        if i % 6 == 0:
            bit = ((lfsr >> 0) ^ (lfsr >> 2) ^ (lfsr >> 3) ^ (lfsr >> 5)) & 1
            lfsr = (lfsr >> 1) | (bit << 15)
            noise_val = 1.0 if (lfsr & 1) else -1.0
        snap = noise_val * max(0.0, 1.0 - t / 0.016) * 0.28
        body = (triangle(phase) * 0.55 + sine(sub_phase) * 0.45) * ((1.0 - u) ** 1.25)
        out[i] = (body + snap) * env_ad(t, dur, 0.0015, 0.024) * 0.72
    return out


def gen_tetris_hold() -> list[float]:
    # Clean two-tone swap chirp (G5 -> C6)
    return render_notes(
        [
            (note_hz("G5"), 0.044),
            (note_hz("C6"), 0.068),
        ],
        wave_fn=lambda p: triangle(p) * 0.60 + square(p, 0.35) * 0.40,
        vol=0.48,
        staccato=0.86,
    )


def gen_tetris_clear() -> list[float]:
    # Bright ascending major arpeggio for 1-3 line clears (C5 -> E5 -> G5 -> C6)
    return render_notes(
        [
            (note_hz("C5"), 0.058),
            (note_hz("E5"), 0.058),
            (note_hz("G5"), 0.058),
            (note_hz("C6"), 0.145),
        ],
        wave_fn=lambda p: square(p, 0.38) * 0.62 + triangle(p) * 0.38,
        vol=0.56,
        staccato=0.88,
    )


def gen_tetris_tetris() -> list[float]:
    # Heroic shimmering 4-note chord flourish for 4-line Tetris / T-Spin
    lead = render_notes(
        [
            (note_hz("C5"), 0.060),
            (note_hz("G5"), 0.060),
            (note_hz("C6"), 0.065),
            (note_hz("E6"), 0.070),
            (note_hz("G6"), 0.240),
        ],
        wave_fn=lambda p: square(p, 0.34) * 0.62 + sine(p) * 0.38,
        vol=0.50,
        staccato=0.92,
    )
    harmony = render_notes(
        [
            (note_hz("E4"), 0.060),
            (note_hz("C5"), 0.060),
            (note_hz("G5"), 0.065),
            (note_hz("C6"), 0.310),
        ],
        wave_fn=triangle,
        vol=0.38,
        staccato=0.95,
    )
    return mix_tracks(lead, harmony)


def gen_tetris_levelup() -> list[float]:
    # Classic rising fanfare chime (G5 -> B5 -> D6 -> G6)
    lead = render_notes(
        [
            (note_hz("G5"), 0.068),
            (note_hz("B5"), 0.068),
            (note_hz("D6"), 0.068),
            (note_hz("G6"), 0.220),
        ],
        wave_fn=lambda p: square(p, 0.40) * 0.58 + triangle(p) * 0.42,
        vol=0.52,
        staccato=0.88,
    )
    sub = render_notes(
        [
            (note_hz("G4"), 0.068),
            (note_hz("D5"), 0.068),
            (note_hz("G5"), 0.068),
            (note_hz("B5"), 0.220),
        ],
        wave_fn=triangle,
        vol=0.30,
        staccato=0.90,
    )
    return mix_tracks(lead, sub)


def gen_tetris_gameover() -> list[float]:
    # Descending retro power-down cadence
    lead = render_notes(
        [
            (note_hz("E5"), 0.105),
            (note_hz("D5"), 0.105),
            (note_hz("C5"), 0.105),
            (note_hz("B4"), 0.115),
        ],
        wave_fn=lambda p: square(p, 0.45) * 0.60 + triangle(p) * 0.40,
        vol=0.52,
        staccato=0.88,
    )
    tail = tone_sweep(
        note_hz("A4"),
        note_hz("A2"),
        0.34,
        wave_fn=lambda p: square(p, 0.45) * 0.50 + triangle(p) * 0.50,
        vol=0.52,
        attack=0.004,
        release=0.065,
    )
    return lead + tail


def gen_pomodoro_done() -> list[float]:
    # Warm, non-jarring harmonic bell/marimba completion chime (E5 -> A5 -> C#6)
    notes = [
        (note_hz("E5"), 0.00, 0.42, 0.46),
        (note_hz("A5"), 0.14, 0.48, 0.48),
        (note_hz("C#6"), 0.28, 0.62, 0.44),
    ]
    total_dur = 0.96
    n = int(SAMPLE_RATE * total_dur)
    out = [0.0] * n
    for freq, start_s, dur_s, amp in notes:
        start_i = int(SAMPLE_RATE * start_s)
        len_i = min(n - start_i, int(SAMPLE_RATE * dur_s))
        if len_i <= 0:
            continue
        p1 = 0.0
        p2 = 0.0
        p3 = 0.0
        for i in range(len_i):
            t = i / SAMPLE_RATE
            p1 += freq / SAMPLE_RATE
            p2 += (freq * 2.0) / SAMPLE_RATE
            p3 += (freq * 3.0) / SAMPLE_RATE
            attack = min(1.0, t / 0.012)
            decay = math.exp(-t * 5.2)
            overtone_decay = math.exp(-t * 11.5)
            sample = (
                sine(p1) * 0.78
                + sine(p2) * 0.17 * overtone_decay
                + sine(p3) * 0.05 * overtone_decay
            )
            out[start_i + i] += sample * attack * decay * amp
    # Gentle tail fade and peak clamp
    fade_n = int(SAMPLE_RATE * 0.04)
    for i in range(fade_n):
        idx = n - 1 - i
        if idx >= 0:
            out[idx] *= i / max(1, fade_n)
    return [max(-0.92, min(0.92, s)) for s in out]


CLIPS = {
    "dino_jump": gen_dino_jump,
    "dino_score": gen_dino_score,
    "dino_hit": gen_dino_hit,
    "pac_start": gen_pac_start,
    "pac_waka1": gen_pac_waka1,
    "pac_waka2": gen_pac_waka2,
    "pac_power": gen_pac_power,
    "pac_eat_ghost": gen_pac_eat_ghost,
    "pac_fruit": gen_pac_fruit,
    "pac_death": gen_pac_death,
    "pac_level": gen_pac_level,
    "tetris_move": gen_tetris_move,
    "tetris_rotate": gen_tetris_rotate,
    "tetris_lock": gen_tetris_lock,
    "tetris_harddrop": gen_tetris_harddrop,
    "tetris_hold": gen_tetris_hold,
    "tetris_clear": gen_tetris_clear,
    "tetris_tetris": gen_tetris_tetris,
    "tetris_levelup": gen_tetris_levelup,
    "tetris_gameover": gen_tetris_gameover,
    "pomodoro_done": gen_pomodoro_done,
}


def main() -> int:
    force = "--force" in sys.argv
    out_dir = cache_dir()
    os.makedirs(out_dir, exist_ok=True)
    generated = 0
    for name, fn in CLIPS.items():
        target = os.path.join(out_dir, f"{name}.wav")
        if force or not os.path.isfile(target) or os.path.getsize(target) < 44:
            write_wav(target, fn())
            generated += 1
    print(f"ok:{generated}:{len(CLIPS)}:{out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
