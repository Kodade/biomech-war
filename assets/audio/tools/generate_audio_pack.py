#!/usr/bin/env python3
"""BioMech War — studio audio pack generator (v0.4.0 Slice 4C).

Renders every sound effect and the four arena ambient beds with layered DSP
(numpy + scipy), then masters and encodes each one to 48 kHz Ogg Vorbis with
ffmpeg. The output lands in:

    assets/audio/sfx/<clip>_<NN>.ogg        (mono, several variants per clip)
    assets/audio/ambience/<map_id>.ogg      (stereo, seamless loops)

The clip names match AudioManager's internal names (scripts/audio_manager.gd),
which loads these files at startup and falls back to its procedural synth for
any clip that is missing. Everything is seeded, so a re-run gives the same pack.

Run from the repo root (needs ffmpeg on PATH; uv fetches numpy + scipy):

    uv run --no-project --with numpy --with scipy \
        python assets/audio/tools/generate_audio_pack.py

This folder has a .gdignore so Godot never tries to import the script.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 48000
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SFX_DIR = os.path.join(ROOT, "sfx")
AMB_DIR = os.path.join(ROOT, "ambience")

rng = np.random.default_rng(2029)


# ---------------------------------------------------------------------------
# DSP building blocks. Every layer returns a float64 array at SR.
# ---------------------------------------------------------------------------

def n_samples(sec: float) -> int:
    return max(1, int(round(sec * SR)))


def t_axis(sec: float) -> np.ndarray:
    return np.arange(n_samples(sec)) / SR


def env(sec: float, attack: float, decay: float, hold: float = 0.0) -> np.ndarray:
    """Linear attack, optional hold, exponential decay (decay = time to ~37 %)."""
    t = t_axis(sec)
    e = np.ones_like(t)
    if attack > 0:
        e = np.minimum(t / attack, 1.0)
    rel = np.maximum(t - attack - hold, 0.0)
    e = e * np.exp(-rel / max(decay, 1e-5))
    # 3 ms fade at the very end so no layer ever clicks off.
    fade = min(len(t), n_samples(0.003))
    e[-fade:] *= np.linspace(1.0, 0.0, fade)
    return e


def sos_filter(x: np.ndarray, kind: str, freq, order: int = 2) -> np.ndarray:
    nyq = SR / 2.0
    if kind == "band":
        lo, hi = freq
        sos = signal.butter(order, [max(lo, 10) / nyq, min(hi, nyq * 0.98) / nyq], btype="band", output="sos")
    else:
        sos = signal.butter(order, min(freq, nyq * 0.98) / nyq, btype=kind, output="sos")
    return signal.sosfilt(sos, x)


def noise(sec: float) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n_samples(sec))


def pink(sec: float) -> np.ndarray:
    """Pink-ish noise via FFT spectral shaping (1/sqrt(f))."""
    n = n_samples(sec)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = 1.0
    spec /= np.sqrt(f)
    out = np.fft.irfft(spec, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def colored(sec, lo=None, hi=None, order=2, src=None) -> np.ndarray:
    x = noise(sec) if src is None else src
    if lo:
        x = sos_filter(x, "high", lo, order)
    if hi:
        x = sos_filter(x, "low", hi, order)
    return x / (np.max(np.abs(x)) + 1e-9)


def sweep(sec: float, f0: float, f1: float, sweep_t: float, fm_hz=0.0, fm_depth=0.0) -> np.ndarray:
    """Sine whose pitch glides exponentially from f0 toward f1 (phase-accumulated)."""
    t = t_axis(sec)
    f = f1 + (f0 - f1) * np.exp(-t / max(sweep_t, 1e-5))
    if fm_depth:
        f = f * (1.0 + fm_depth * np.sin(2 * np.pi * fm_hz * t))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def modal(sec: float, base: float, ratios, levels, decay: float, jitter=0.01) -> np.ndarray:
    """Struck-metal resonator: inharmonic partials, higher ones dying faster."""
    t = t_axis(sec)
    out = np.zeros_like(t)
    for i, (r, lv) in enumerate(zip(ratios, levels)):
        f = base * r * (1 + rng.uniform(-jitter, jitter))
        if f > SR * 0.45:
            continue
        ph = rng.uniform(0, 2 * np.pi)
        out += lv * np.sin(2 * np.pi * f * t + ph) * np.exp(-t / (decay / (1 + i * 0.7)))
    return out


METAL_RATIOS = [1.0, 2.32, 2.76, 4.11, 5.40, 6.79, 8.93]
METAL_LEVELS = [1.0, 0.55, 0.7, 0.35, 0.4, 0.2, 0.18]


def click(sec: float = 0.004, bright: float = 9000.0) -> np.ndarray:
    """Very short broadband transient — the 'crack' that makes things feel crisp."""
    x = colored(sec, lo=bright * 0.25, hi=min(bright, 20000)) * env(sec, 0.0001, sec * 0.25)
    return x


def ir(sec: float, decay: float, lo=250.0, hi=6000.0, metallic=0.0, predelay=0.0, stereo=False):
    """Synthetic impulse response: decaying filtered noise with optional modal ring."""
    def one():
        t = t_axis(sec)
        x = colored(sec, lo=lo, hi=hi) * np.exp(-t / decay)
        if metallic > 0:
            ring = modal(sec, rng.uniform(380, 520), METAL_RATIOS, METAL_LEVELS, decay * 0.8, 0.03)
            ring = sos_filter(ring, "high", 300)
            x = x + metallic * ring * np.exp(-t / decay) / (np.max(np.abs(ring)) + 1e-9)
        # Smooth onset (early diffusion) so the tail never flams against the dry hit.
        x[: n_samples(0.004)] *= np.linspace(0, 1, n_samples(0.004))
        if predelay > 0:
            x = np.concatenate([np.zeros(n_samples(predelay)), x])
        return x / (np.sqrt(np.sum(x ** 2)) + 1e-9)
    if stereo:
        return one(), one()
    return one()


def place(dst: np.ndarray, src: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = n_samples(at) if at > 0 else 0
    if i >= len(dst):
        return
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i] * gain


def buf(sec: float) -> np.ndarray:
    return np.zeros(n_samples(sec))


def add_tail(x: np.ndarray, impulse: np.ndarray, wet: float) -> np.ndarray:
    tail = signal.fftconvolve(x, impulse)[: len(x)]
    return x + wet * tail / (np.max(np.abs(tail)) + 1e-9) * np.max(np.abs(x))


def saturate(x: np.ndarray, drive: float) -> np.ndarray:
    x = x / (np.max(np.abs(x)) + 1e-9)
    return np.tanh(x * drive) / np.tanh(drive)


def fade_out(x: np.ndarray, sec: float) -> np.ndarray:
    n = min(len(x), n_samples(sec))
    x[-n:] *= np.linspace(1.0, 0.0, n) ** 2
    return x


def v(lo: float, hi: float) -> float:
    return float(rng.uniform(lo, hi))


# ---------------------------------------------------------------------------
# Weapons
# ---------------------------------------------------------------------------

def gunshot(length, crack_hz, crack_amp, body_band, body_decay, sub_f0, sub_f1, sub_amp, sub_decay,
            tail_decay, tail_wet, drive, bolt_at=None, bolt_hz=2600.0, supersonic=False, metallic=0.25):
    b = buf(length)
    # 1) Transient crack (and an N-wave snap for supersonic rifle rounds).
    place(b, click(0.006, crack_hz), 0.0, crack_amp)
    place(b, colored(0.03, lo=crack_hz * 0.3, hi=16000) * env(0.03, 0.0002, 0.006), 0.0, crack_amp * 0.6)
    if supersonic:
        nw = np.linspace(1, -1, n_samples(0.0009))
        place(b, sos_filter(nw, "high", 1500), 0.0, crack_amp * 1.2)
    # 2) Muzzle-blast body: band-limited noise, slightly saturated.
    body = colored(length, lo=body_band[0], hi=body_band[1], order=2) * env(length, 0.0006, body_decay)
    place(b, body, 0.0, 0.9)
    # 3) Sub punch: fast pitch-dropping sine you feel in the chest.
    place(b, sweep(min(length, sub_decay * 6), sub_f0, sub_f1, sub_decay * 0.35) * env(min(length, sub_decay * 6), 0.0008, sub_decay), 0.0, sub_amp)
    # 4) Mechanical bolt / slide click.
    if bolt_at is not None:
        k = modal(0.07, bolt_hz * v(0.94, 1.06), METAL_RATIOS, METAL_LEVELS, 0.018) * env(0.07, 0.0002, 0.02)
        place(k, click(0.003, 12000), 0.0, 0.8)
        place(b, k, bolt_at * v(0.9, 1.1), 0.22)
    b = saturate(b, drive)
    # 5) Metallic ruin reverb tail (pre-delayed so the crack stays dry and crisp).
    b = add_tail(b, ir(length, tail_decay, lo=180, hi=5500, metallic=metallic, predelay=0.012), tail_wet)
    b = sos_filter(b, "high", 28, 2)
    return fade_out(b, min(0.12, length * 0.3))


def make_ar15():
    return gunshot(0.75, 11000, 1.0, (260, 4200), v(0.034, 0.042), 165, 52, 1.0, 0.07, 0.28, 0.32, 2.4,
                   bolt_at=0.055, bolt_hz=2900, supersonic=True)


def make_mp5():
    return gunshot(0.45, 7500, 0.7, (380, 3000), v(0.018, 0.024), 220, 85, 0.75, 0.04, 0.16, 0.24, 2.0,
                   bolt_at=0.03, bolt_hz=2400)


def make_1911():
    return gunshot(0.85, 7000, 0.75, (150, 2400), v(0.055, 0.07), 125, 42, 1.15, 0.11, 0.34, 0.36, 2.8,
                   bolt_at=0.07, bolt_hz=2100)


def make_shotgun():
    b = gunshot(1.1, 9500, 1.0, (90, 3200), v(0.07, 0.085), 112, 34, 1.35, 0.14, 0.42, 0.38, 3.0)
    # Pump-rack "chk-chk" after the blast clears.
    for at, hz, amp in ((0.40, 1650, 0.16), (0.55, 1320, 0.2)):
        k = modal(0.12, hz * v(0.95, 1.05), METAL_RATIOS, METAL_LEVELS, 0.025) * env(0.12, 0.0003, 0.03)
        place(k, colored(0.03, lo=1800, hi=7000) * env(0.03, 0.0002, 0.008), 0.0, 1.2)
        place(b, k, at * v(0.95, 1.05), amp)
    return b


def make_sniper():
    b = gunshot(1.5, 12500, 1.2, (180, 3800), v(0.05, 0.06), 140, 38, 1.25, 0.14, 0.75, 0.42, 2.8,
                supersonic=True, metallic=0.35)
    # Bolt cycle late in the tail.
    k = modal(0.1, 2100 * v(0.95, 1.05), METAL_RATIOS, METAL_LEVELS, 0.02) * env(0.1, 0.0002, 0.025)
    place(b, k, v(0.9, 1.0), 0.08)
    return b


def make_rpg():
    b = buf(1.7)
    place(b, sweep(0.6, 95, 32, 0.08) * env(0.6, 0.001, 0.16), 0.0, 1.1)        # launch thump
    place(b, colored(0.18, lo=200, hi=3200) * env(0.18, 0.0005, 0.03), 0.0, 0.9)  # ejection pop
    place(b, click(0.005, 9000), 0.0, 0.7)
    # Rocket motor whoosh: noise whose cutoff falls as the rocket flies away.
    m = noise(1.6)
    cut = np.linspace(5200, 600, len(m))
    out = np.zeros_like(m)
    zi = 0.0
    for i in range(0, len(m), 256):
        a = 1 - np.exp(-2 * np.pi * cut[i] / SR)
        seg = m[i:i + 256]
        y, zf = signal.lfilter([a], [1, a - 1], seg, zi=[zi])
        out[i:i + 256] = y
        zi = zf[0]
    out = sos_filter(out, "high", 250) * env(1.6, 0.05, 0.5)
    out *= 0.85 + 0.15 * np.sin(2 * np.pi * 23 * t_axis(1.6))
    place(b, out / (np.max(np.abs(out)) + 1e-9), 0.03, 0.75)
    place(b, colored(1.6, hi=320, lo=35) * env(1.6, 0.05, 0.45), 0.05, 0.3)
    b = saturate(b, 2.0)
    b = add_tail(b, ir(1.7, 0.5, lo=150, hi=4000, metallic=0.2, predelay=0.015), 0.3)
    return fade_out(b, 0.2)


def make_plasma():
    b = buf(0.6)
    place(b, sweep(0.4, 2400 * v(0.95, 1.05), 260, 0.05, fm_hz=55, fm_depth=0.04) * env(0.4, 0.001, 0.1), 0.0, 0.9)
    place(b, sweep(0.3, 4800, 540, 0.04) * env(0.3, 0.0006, 0.065), 0.0, 0.4)
    place(b, colored(0.12, lo=2400, hi=12000) * env(0.12, 0.0004, 0.022), 0.0, 0.7)
    place(b, sweep(0.35, 150, 44, 0.04) * env(0.35, 0.001, 0.09), 0.0, 1.0)
    b = saturate(b, 2.2)
    b = add_tail(b, ir(0.6, 0.18, lo=600, hi=7000, predelay=0.01), 0.25)
    return fade_out(b, 0.08)


def make_reload():
    b = buf(0.6)
    for at, hz, amp, dec in ((0.0, 1800, 0.55, 0.02), (0.3, 1200, 0.85, 0.035)):
        a = at + v(-0.01, 0.01) if at else 0.0
        place(b, click(0.004, 10000), a, amp)
        place(b, modal(0.2, hz * v(0.95, 1.05), METAL_RATIOS, METAL_LEVELS, dec) * env(0.2, 0.0003, dec * 1.4), a, amp * 0.6)
        place(b, colored(0.05, lo=400, hi=3000) * env(0.05, 0.0005, 0.01), a, amp * 0.5)
    place(b, sweep(0.08, 190, 120, 0.01) * env(0.08, 0.0005, 0.02), 0.3, 0.4)
    return fade_out(b, 0.05)


def make_empty_click():
    b = buf(0.1)
    place(b, click(0.003, 12000), 0.0, 1.0)
    place(b, modal(0.06, 3200 * v(0.95, 1.05), METAL_RATIOS[:4], METAL_LEVELS[:4], 0.008) * env(0.06, 0.0002, 0.01), 0.0, 0.4)
    return fade_out(b, 0.02)


# ---------------------------------------------------------------------------
# Feedback (dry & crisp) and pickups
# ---------------------------------------------------------------------------

def make_hit_body():
    b = buf(0.08)
    place(b, click(0.002, 14000), 0.0, 0.5)
    place(b, modal(0.07, 2600 * v(0.97, 1.03), [1, 2.76], [1, 0.4], 0.014) * env(0.07, 0.0002, 0.014), 0.0, 0.7)
    place(b, sweep(0.03, 300, 160, 0.006) * env(0.03, 0.0003, 0.008), 0.0, 0.35)
    return fade_out(b, 0.015)


def make_hit_head():
    b = buf(0.42)
    place(b, click(0.002, 15000), 0.0, 0.4)
    place(b, modal(0.4, 3400 * v(0.98, 1.02), [1, 2.76, 5.4], [1, 0.45, 0.2], 0.11) * env(0.4, 0.0002, 0.12), 0.0, 0.8)
    place(b, np.sin(2 * np.pi * 5100 * t_axis(0.3)) * env(0.3, 0.0005, 0.07), 0.0, 0.22)
    return fade_out(b, 0.05)


def make_kill_confirm():
    b = buf(0.4)
    place(b, sweep(0.14, 155, 68, 0.022) * env(0.14, 0.0008, 0.045), 0.0, 0.85)
    place(b, click(0.003, 12000), 0.0, 0.5)
    for at, f, amp, dec in ((0.0, 659.25, 0.55, 0.065), (0.055, 987.77, 0.72, 0.105), (0.055, 1975.5, 0.2, 0.055)):
        tt = t_axis(0.3)
        tone = np.sin(2 * np.pi * f * tt) + 0.15 * np.sin(2 * np.pi * f * 2.003 * tt)
        place(b, tone * env(0.3, 0.002, dec), at, amp)
    return fade_out(b, 0.04)


def make_chime(notes, gap, sub):
    length = 0.3 + gap * len(notes)
    b = buf(length)
    place(b, click(0.002, 12000), 0.0, 0.15)
    for i, f in enumerate(notes):
        tt = t_axis(0.3)
        tone = np.sin(2 * np.pi * f * tt) + 0.24 * np.sin(2 * np.pi * f * 2.003 * tt)
        place(b, tone * env(0.3, 0.003, 0.12), gap * i, 0.5)
    if sub:
        place(b, sweep(0.2, 140, 110, 0.05) * env(0.2, 0.002, 0.06), 0.0, 0.35)
    return fade_out(b, 0.04)


# ---------------------------------------------------------------------------
# Impacts, explosions & tactical
# ---------------------------------------------------------------------------

def make_impact_metal():
    b = buf(0.4)
    place(b, click(0.004, 12000), 0.0, 0.9)
    place(b, modal(0.35, v(1500, 2500), METAL_RATIOS, METAL_LEVELS, 0.06) * env(0.35, 0.0002, 0.07), 0.0, 0.7)
    place(b, sweep(0.16, v(3400, 4400), 1150, 0.045) * env(0.16, 0.001, 0.045), 0.008, 0.25)
    b = add_tail(b, ir(0.4, 0.12, lo=500, hi=7000, metallic=0.4), 0.2)
    return fade_out(b, 0.05)


def make_impact_concrete():
    b = buf(0.32)
    place(b, sweep(0.1, 165, 62, 0.015) * env(0.1, 0.0005, 0.028), 0.0, 0.85)
    place(b, colored(0.12, lo=350, hi=4200) * env(0.12, 0.0005, 0.026), 0.0, 0.95)
    place(b, click(0.004, 9000), 0.0, 0.7)
    for _ in range(9):
        place(b, colored(0.014, lo=1900, hi=8500) * env(0.014, 0.0002, 0.003), v(0.015, 0.2), v(0.08, 0.26))
    b = add_tail(b, ir(0.32, 0.08, lo=300, hi=4000), 0.15)
    return fade_out(b, 0.04)


def make_explosion():
    b = buf(3.2)
    place(b, click(0.008, 10000), 0.0, 1.0)
    place(b, colored(0.12, lo=500, hi=9000) * env(0.12, 0.0003, 0.022), 0.0, 1.0)
    place(b, sweep(1.8, v(70, 82), 24, 0.25) * env(1.8, 0.002, 0.5), 0.0, 1.5)              # deep sub boom
    place(b, colored(1.8, lo=30, hi=950) * env(1.8, 0.003, 0.36), 0.0, 1.0)                # blast body
    place(b, colored(3.2, lo=20, hi=190, order=3) * env(3.2, 0.05, 0.95), 0.0, 0.9)        # long rumble
    for _ in range(36):                                                                      # debris
        at = v(0.15, 1.9)
        place(b, colored(0.02, lo=1800, hi=7500) * env(0.02, 0.0002, 0.004), at, v(0.04, 0.2) * (1 - at / 2.4))
    for _ in range(4):                                                                       # metal shrapnel
        at = v(0.2, 1.2)
        place(b, modal(0.4, v(900, 2200), METAL_RATIOS, METAL_LEVELS, 0.08) * env(0.4, 0.0002, 0.08), at, 0.06)
    b = saturate(b, 2.6)
    b = add_tail(b, ir(3.2, 0.9, lo=60, hi=2500, metallic=0.15, predelay=0.02), 0.35)
    b = sos_filter(b, "high", 22, 2)
    return fade_out(b, 0.4)


def make_flash_crack():
    b = buf(0.7)
    place(b, click(0.006, 14000), 0.0, 1.0)
    place(b, colored(0.07, lo=1500, hi=12000) * env(0.07, 0.0002, 0.012), 0.0, 1.0)
    place(b, colored(0.35, lo=100, hi=2500) * env(0.35, 0.0005, 0.08), 0.0, 0.6)
    place(b, sweep(0.3, 210, 58, 0.03) * env(0.3, 0.0005, 0.07), 0.0, 0.8)
    b = saturate(b, 3.0)
    b = add_tail(b, ir(0.7, 0.22, lo=300, hi=6000, metallic=0.3, predelay=0.01), 0.3)
    return fade_out(b, 0.08)


def make_flash_ring():
    # A comfortable tinnitus: soft-attack beating pair near 3.2 kHz, no harsh 7.8 k overtone.
    sec = 3.6
    tt = t_axis(sec)
    tone = 0.6 * np.sin(2 * np.pi * 3200 * tt) + 0.35 * np.sin(2 * np.pi * 3237 * tt)
    tone += 0.05 * np.sin(2 * np.pi * 6400 * tt)
    e = np.minimum(tt / 0.12, 1.0) * np.exp(-tt / 1.15)
    hiss = colored(sec, lo=2500, hi=6000) * np.exp(-tt / 0.6) * 0.06
    return fade_out(tone * e + hiss, 0.3)


def make_smoke_pop():
    b = buf(0.3)
    place(b, sweep(0.14, 290, 85, 0.018) * env(0.14, 0.0005, 0.045), 0.0, 0.95)
    place(b, colored(0.09, lo=750, hi=6200) * env(0.09, 0.0005, 0.022), 0.0, 1.0)
    place(b, modal(0.18, v(1900, 2350), METAL_RATIOS, METAL_LEVELS, 0.032) * env(0.18, 0.0002, 0.035), 0.0, 0.42)
    return fade_out(b, 0.04)


def make_smoke_hiss():
    sec = 2.6
    b = buf(sec)
    place(b, colored(0.08, lo=600, hi=5200) * env(0.08, 0.001, 0.018), 0.0, 0.85)
    place(b, modal(0.1, 2200, METAL_RATIOS, METAL_LEVELS, 0.02) * env(0.1, 0.0002, 0.02), 0.0, 0.3)
    hiss = colored(sec, lo=1100, hi=6500) * env(sec, 0.08, 0.95)
    hiss *= 0.85 + 0.15 * colored(sec, hi=8)  # turbulent flutter
    place(b, hiss, 0.03, 0.9)
    place(b, colored(sec, lo=900, hi=3500) * env(sec, 0.12, 0.85), 0.05, 0.45)
    return fade_out(b, 0.3)


def make_armor_hit():
    b = buf(0.34)
    place(b, sweep(0.15, 145, 80, 0.02) * env(0.15, 0.0005, 0.05), 0.0, 1.0)
    place(b, colored(0.12, lo=100, hi=1600) * env(0.12, 0.0005, 0.03), 0.0, 0.7)
    place(b, modal(0.3, v(850, 1000), METAL_RATIOS, METAL_LEVELS, 0.06) * env(0.3, 0.0002, 0.06), 0.0, 0.35)
    place(b, click(0.003, 9000), 0.0, 0.5)
    return fade_out(b, 0.04)


def make_armor_break():
    b = buf(0.8)
    place(b, colored(0.4, lo=1200, hi=7500) * env(0.4, 0.0005, 0.08), 0.0, 0.8)
    for _ in range(6):
        place(b, modal(0.5, v(1500, 4500), METAL_RATIOS, METAL_LEVELS, v(0.05, 0.12)) * env(0.5, 0.0002, 0.1), v(0, 0.15), v(0.25, 0.5))
    for _ in range(18):
        place(b, colored(0.015, lo=2500, hi=9500) * env(0.015, 0.0002, 0.003), v(0.03, 0.5), v(0.08, 0.25))
    b = add_tail(b, ir(0.8, 0.2, lo=500, hi=7000, metallic=0.3), 0.2)
    return fade_out(b, 0.08)


# ---------------------------------------------------------------------------
# Footsteps (human surfaces) and Biomech tier stomps
# ---------------------------------------------------------------------------

def heel_toe(heel, toe_gain=0.45):
    """Heel strike then a lighter toe roll 35-70 ms later — what makes steps read as feet."""
    b = buf(0.32)
    place(b, heel(), 0.0, 1.0)
    place(b, heel() * 0.7, v(0.035, 0.07), toe_gain)
    return b


def make_footstep():  # gritty concrete
    def heel():
        x = buf(0.2)
        place(x, sweep(0.08, v(100, 125), 70, 0.015) * env(0.08, 0.001, 0.02), 0.0, 0.6)
        place(x, colored(0.12, lo=300, hi=3200) * env(0.12, 0.002, v(0.018, 0.028)), 0.0, 0.8)
        for _ in range(6):
            place(x, colored(0.01, lo=2500, hi=8500) * env(0.01, 0.0002, 0.0015), v(0.005, 0.08), v(0.08, 0.2))
        return x
    b = heel_toe(heel)
    b = add_tail(b, ir(0.32, 0.06, lo=300, hi=3500), 0.12)
    return fade_out(b, 0.05)


def make_footstep_metal():  # steel grating / catwalk
    def heel():
        x = buf(0.28)
        place(x, sweep(0.09, v(135, 165), 82, 0.015) * env(0.09, 0.001, 0.025), 0.0, 0.55)
        place(x, modal(0.26, v(620, 920), METAL_RATIOS, METAL_LEVELS, 0.07, 0.04) * env(0.26, 0.0003, 0.07), 0.0, 0.45)
        place(x, colored(0.07, lo=900, hi=5200) * env(0.07, 0.001, 0.015), 0.0, 0.5)
        # Grating rattle: a couple of loose-bar ticks.
        for _ in range(2):
            place(x, modal(0.05, v(1800, 3200), METAL_RATIOS[:3], METAL_LEVELS[:3], 0.01) * env(0.05, 0.0002, 0.01), v(0.02, 0.09), 0.15)
        return x
    b = heel_toe(heel, 0.35)
    b = add_tail(b, ir(0.32, 0.1, lo=400, hi=6000, metallic=0.4), 0.18)
    return fade_out(b, 0.05)


def make_footstep_rubble():  # loose rubble / gravel
    def heel():
        x = buf(0.24)
        place(x, sweep(0.07, v(85, 108), 58, 0.018) * env(0.07, 0.001, 0.02), 0.0, 0.45)
        place(x, colored(0.16, lo=650, hi=4200) * env(0.16, 0.004, 0.04), 0.0, 0.75)
        for _ in range(14):
            place(x, colored(0.012, lo=2200, hi=9000) * env(0.012, 0.0002, 0.0025), v(0.005, 0.15), v(0.1, 0.28))
        return x
    b = heel_toe(heel, 0.55)
    return fade_out(b, 0.05)


def make_bot_step_standard():
    b = buf(0.3)
    place(b, sweep(0.08, v(520, 620), 340, 0.025, fm_hz=90, fm_depth=0.02) * env(0.08, 0.004, 0.028), 0.0, 0.26)
    place(b, sweep(0.12, v(120, 145), 68, 0.018) * env(0.12, 0.001, 0.032), 0.018, 0.72)
    place(b, modal(0.2, v(980, 1180), METAL_RATIOS, METAL_LEVELS, 0.036) * env(0.2, 0.0002, 0.04), 0.018, 0.42)
    place(b, colored(0.08, lo=450, hi=3400) * env(0.08, 0.001, 0.02), 0.018, 0.55)
    b = saturate(b, 1.6)
    b = add_tail(b, ir(0.3, 0.08, lo=300, hi=5000, metallic=0.3), 0.12)
    return fade_out(b, 0.05)


def make_bot_step_enforcer():
    b = buf(0.45)
    place(b, sweep(0.12, v(340, 400), 210, 0.035, fm_hz=60, fm_depth=0.03) * env(0.12, 0.005, 0.04), 0.0, 0.32)
    place(b, colored(0.1, lo=1400, hi=4600) * env(0.1, 0.004, 0.03), 0.01, 0.3)               # pneumatic vent
    place(b, sweep(0.22, v(98, 115), 44, 0.028) * env(0.22, 0.001, 0.06), 0.022, 1.0)
    place(b, modal(0.3, v(580, 720), METAL_RATIOS, METAL_LEVELS, 0.06) * env(0.3, 0.0002, 0.06), 0.022, 0.5)
    place(b, colored(0.14, lo=180, hi=2200) * env(0.14, 0.001, 0.032), 0.022, 0.7)
    b = saturate(b, 2.0)
    b = add_tail(b, ir(0.45, 0.14, lo=200, hi=4500, metallic=0.35, predelay=0.008), 0.18)
    return fade_out(b, 0.06)


def make_bot_step_juggernaut():
    b = buf(0.8)
    place(b, sweep(0.14, 220, 110, 0.045) * env(0.14, 0.008, 0.05), 0.0, 0.35)
    hiss = colored(0.18, lo=900, hi=3800) * env(0.18, 0.01, 0.06)
    place(b, hiss, 0.005, 0.4)                                                                  # piston hiss
    place(b, sweep(0.6, v(70, 84), 24, 0.06) * env(0.6, 0.0015, 0.16), 0.035, 1.4)             # seismic stomp
    place(b, colored(0.35, lo=30, hi=950) * env(0.35, 0.002, 0.085), 0.035, 0.95)
    place(b, modal(0.5, v(300, 400), METAL_RATIOS, METAL_LEVELS, 0.11) * env(0.5, 0.0003, 0.1), 0.035, 0.6)
    for _ in range(12):
        place(b, colored(0.018, lo=1500, hi=6500) * env(0.018, 0.0002, 0.004), v(0.06, 0.38), v(0.08, 0.22))
    b = saturate(b, 2.6)
    b = add_tail(b, ir(0.8, 0.28, lo=80, hi=3000, metallic=0.3, predelay=0.012), 0.25)
    return fade_out(b, 0.1)


# ---------------------------------------------------------------------------
# 2029 ambient beds (stereo, seamless loops)
# ---------------------------------------------------------------------------

AMB_LEN = 32.0   # loop length in seconds
AMB_XF = 3.0     # crossfade folded from the tail into the head


def lfo(sec, cycles, phase=0.0):
    """Slow sine that completes an integer number of cycles over the loop (seamless)."""
    return np.sin(2 * np.pi * cycles * t_axis(sec) / AMB_LEN + phase)


def wind(sec, lo, hi, gust_cycles=(3, 5), depth=0.5):
    w = colored(sec, lo=lo, hi=hi, order=2, src=pink(sec))
    g = 1.0 - depth + depth * (0.5 + 0.25 * lfo(sec, gust_cycles[0], v(0, 6)) + 0.25 * lfo(sec, gust_cycles[1], v(0, 6)))
    return w * g


def hum(sec, base, harmonics, levels, drift=0.002):
    tt = t_axis(sec)
    out = np.zeros_like(tt)
    for h, lv in zip(harmonics, levels):
        f = base * h * (1 + drift * lfo(sec, 2, v(0, 6)))
        out += lv * np.sin(2 * np.pi * np.cumsum(f) / SR)
    return out


def scatter(dst_l, dst_r, make, count, gain, sec, spread=0.8):
    for _ in range(count):
        ev = make()
        at = v(0, sec - 0.5)
        pan = v(-spread, spread)
        gl, gr = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        g = gain * v(0.5, 1.0)
        place(dst_l, ev, at, g * gl)
        place(dst_r, ev, at, g * gr)


def distant_boom():
    sec = 2.5
    x = sweep(sec, v(55, 70), 24, 0.3) * env(sec, 0.01, 0.6)
    x += colored(sec, lo=25, hi=v(200, 400)) * env(sec, 0.02, 0.7) * 0.8
    return sos_filter(x, "low", 500)


def creak():
    sec = v(0.8, 1.6)
    x = sweep(sec, v(90, 160), v(70, 120), 0.4, fm_hz=v(9, 17), fm_depth=0.08)
    x += 0.4 * sweep(sec, v(300, 480), v(250, 400), 0.4, fm_hz=13, fm_depth=0.06)
    return sos_filter(x, "band", (60, 900)) * env(sec, sec * 0.3, sec * 0.5)


def crackle():
    sec = v(0.3, 0.9)
    x = buf(sec)
    for _ in range(int(sec * 40)):
        place(x, colored(0.004, lo=2000, hi=9000) * env(0.004, 0.0001, 0.001), v(0, sec), v(0.2, 1.0))
    return x


def far_clank():
    sec = 1.2
    x = modal(sec, v(180, 420), METAL_RATIOS, METAL_LEVELS, 0.25) * env(sec, 0.001, 0.25)
    place(x, colored(0.05, lo=300, hi=3000) * env(0.05, 0.0005, 0.01), 0.0, 0.4)
    return sos_filter(x, "low", 2500)


def steam_burst():
    sec = v(1.2, 2.4)
    return colored(sec, lo=1200, hi=7000) * env(sec, 0.08, sec * 0.4)


def data_chirp():
    sec = 0.25
    f = v(1800, 3400)
    x = np.sin(2 * np.pi * f * t_axis(sec)) * env(sec, 0.002, 0.03)
    place(x, np.sin(2 * np.pi * f * 1.5 * t_axis(0.12)) * env(0.12, 0.002, 0.025), 0.08, 0.7)
    return x


def finish_loop(l, r, wet_ir_decay, wet, lo=150, hi=4000, metallic=0.2):
    """Adds a wide stereo tail, then folds the extra crossfade tail into the head."""
    irl, irr = ir(AMB_LEN + AMB_XF, wet_ir_decay, lo=lo, hi=hi, metallic=metallic, stereo=True)
    irl, irr = irl[: n_samples(wet_ir_decay * 6)], irr[: n_samples(wet_ir_decay * 6)]
    tl = signal.fftconvolve(l, irl)[: len(l)]
    tr = signal.fftconvolve(r, irr)[: len(r)]
    l = l + wet * tl / (np.max(np.abs(tl)) + 1e-9) * np.max(np.abs(l))
    r = r + wet * tr / (np.max(np.abs(tr)) + 1e-9) * np.max(np.abs(r))
    n = n_samples(AMB_LEN)
    xf = n_samples(AMB_XF)
    fade = np.sin(np.linspace(0, np.pi / 2, xf)) ** 2  # equal-power-ish
    out = []
    for ch in (l, r):
        loop = ch[:n].copy()
        loop[:xf] = loop[:xf] * fade + ch[n:n + xf] * (1 - fade)
        out.append(loop)
    st = np.stack(out, axis=1)
    st = st - np.mean(st, axis=0)
    rms = np.sqrt(np.mean(st ** 2))
    st *= 0.12 / (rms + 1e-9)            # consistent bed loudness (~ -18 dBFS RMS)
    peak = np.max(np.abs(st))
    if peak > 0.89:                        # gentle safety: keep peaks under -1 dBFS
        st *= 0.89 / peak
    return st


def amb_sector7():
    sec = AMB_LEN + AMB_XF
    l = wind(sec, 60, 900, (3, 5), 0.6) * 0.5
    r = wind(sec, 60, 900, (4, 6), 0.6) * 0.5
    rumble = colored(sec, lo=20, hi=90, order=3) * (0.7 + 0.3 * lfo(sec, 2))
    l += rumble * 0.35
    r += rumble * 0.35
    whine = hum(sec, 118, [1, 2, 3.01], [0.5, 0.25, 0.1]) * (0.5 + 0.5 * lfo(sec, 1)) * 0.03  # searchlight servo
    l += whine
    r += whine * 0.7
    scatter(l, r, distant_boom, 5, 0.55, sec)
    scatter(l, r, crackle, 6, 0.07, sec)
    scatter(l, r, creak, 4, 0.08, sec)
    return finish_loop(l, r, 1.4, 0.25, lo=80, hi=2500)


def amb_bio_vault():
    sec = AMB_LEN + AMB_XF
    air = colored(sec, lo=120, hi=2200, src=pink(sec))
    l = air * 0.45 + colored(sec, lo=120, hi=2200, src=pink(sec)) * 0.1
    r = air * 0.4 + colored(sec, lo=120, hi=2200, src=pink(sec)) * 0.15
    mains = hum(sec, 60, [1, 2, 3, 5, 7], [0.5, 0.35, 0.25, 0.08, 0.05]) * 0.12
    drone = hum(sec, 41.2, [1, 1.5, 2], [0.6, 0.25, 0.2]) * (0.7 + 0.3 * lfo(sec, 2)) * 0.15
    l += mains + drone
    r += mains * 0.9 + drone
    scatter(l, r, data_chirp, 9, 0.025, sec)
    scatter(l, r, steam_burst, 3, 0.08, sec)  # cryo vents
    scatter(l, r, far_clank, 3, 0.05, sec)
    return finish_loop(l, r, 0.7, 0.3, lo=200, hi=5000, metallic=0.35)


def amb_deadlock_bridge():
    sec = AMB_LEN + AMB_XF
    l = wind(sec, 80, 1800, (2, 5), 0.75) * 0.65
    r = wind(sec, 80, 1800, (3, 4), 0.75) * 0.65
    whistle = sweep(sec, 640, 640, 1, fm_hz=0.4, fm_depth=0.04) * (0.5 + 0.5 * lfo(sec, 3)) ** 3 * 0.02
    l += whistle
    r += whistle
    low = colored(sec, lo=20, hi=120, order=3) * 0.25
    l += low
    r += low
    scatter(l, r, creak, 7, 0.14, sec)                  # cable / girder groans
    scatter(l, r, crackle, 8, 0.08, sec)                # burning convoy
    scatter(l, r, distant_boom, 3, 0.4, sec)
    return finish_loop(l, r, 2.0, 0.2, lo=80, hi=2500)


def amb_foundry_09():
    sec = AMB_LEN + AMB_XF
    drone = hum(sec, 45, [1, 2, 3, 4, 6], [0.6, 0.4, 0.25, 0.15, 0.08]) * 0.18
    room = colored(sec, lo=60, hi=1500, src=pink(sec)) * 0.35
    l = drone + room
    r = drone + colored(sec, lo=60, hi=1500, src=pink(sec)) * 0.35
    # Distant stamping press on a steady 1.6 s cycle (20 hits per 32 s loop = seamless).
    for k in range(int(AMB_LEN / 1.6) + 2):
        at = k * 1.6
        hit = modal(1.0, 210, METAL_RATIOS, METAL_LEVELS, 0.22, 0.005) * env(1.0, 0.001, 0.2)
        place(hit, sweep(0.4, 90, 40, 0.05) * env(0.4, 0.001, 0.08), 0.0, 1.5)
        hit = sos_filter(hit, "low", 1800)
        place(l, hit, at, 0.12)
        place(r, hit, at + 0.012, 0.09)
    rattle = colored(sec, lo=600, hi=3000) * (0.5 + 0.5 * np.sign(lfo(sec, 40))) * 0.03  # conveyor
    l += rattle
    r += rattle * 0.6
    scatter(l, r, steam_burst, 5, 0.12, sec)
    scatter(l, r, far_clank, 6, 0.1, sec)
    return finish_loop(l, r, 1.8, 0.35, lo=120, hi=3500, metallic=0.45)


# ---------------------------------------------------------------------------
# Catalog: clip name -> (builder, variant count, peak target, master profile)
# Peak targets mirror the procedural synth's levels so the existing mix holds.
# ---------------------------------------------------------------------------

SFX = {
    "gun_ar15": (make_ar15, 4, 0.95, "weapon"),
    "gun_mp5": (make_mp5, 4, 0.85, "weapon"),
    "gun_1911": (make_1911, 3, 0.95, "weapon"),
    "gun_rpg": (make_rpg, 2, 0.95, "weapon"),
    "gun_shotgun": (make_shotgun, 3, 0.98, "weapon"),
    "gun_sniper": (make_sniper, 3, 0.98, "weapon"),
    "gun_plasma": (make_plasma, 3, 0.94, "weapon"),
    "reload": (make_reload, 2, 0.8, "foley"),
    "empty_click": (make_empty_click, 2, 0.6, "foley"),
    "hit_body": (make_hit_body, 3, 0.55, "dry"),
    "hit_head": (make_hit_head, 2, 0.7, "dry"),
    "kill_confirm": (make_kill_confirm, 1, 0.82, "dry"),
    "pickup_ammo": (lambda: make_chime([880.0, 1318.5], 0.07, False), 1, 0.6, "dry"),
    "pickup_vest": (lambda: make_chime([659.3, 987.8, 1318.5], 0.06, False), 1, 0.6, "dry"),
    "pickup_rpg": (lambda: make_chime([523.3, 784.0], 0.09, True), 1, 0.6, "dry"),
    "impact_metal": (make_impact_metal, 4, 0.78, "impact"),
    "impact_concrete": (make_impact_concrete, 4, 0.75, "impact"),
    "explosion": (make_explosion, 3, 0.98, "boom"),
    "flash_crack": (make_flash_crack, 2, 0.95, "impact"),
    "flash_ring": (make_flash_ring, 1, 0.5, "dry"),
    "smoke_pop": (make_smoke_pop, 2, 0.9, "impact"),
    "smoke_hiss": (make_smoke_hiss, 2, 0.82, "foley"),
    "armor_hit": (make_armor_hit, 3, 0.85, "impact"),
    "armor_break": (make_armor_break, 2, 0.9, "impact"),
    "footstep": (make_footstep, 6, 0.7, "foley"),
    "footstep_metal": (make_footstep_metal, 6, 0.72, "foley"),
    "footstep_rubble": (make_footstep_rubble, 6, 0.72, "foley"),
    "bot_step_standard": (make_bot_step_standard, 4, 0.78, "foley"),
    "bot_step_enforcer": (make_bot_step_enforcer, 4, 0.88, "foley"),
    "bot_step_juggernaut": (make_bot_step_juggernaut, 3, 0.96, "boom"),
}

AMBIENCE = {
    "sector7_ruins": amb_sector7,
    "bio_vault": amb_bio_vault,
    "deadlock_bridge": amb_deadlock_bridge,
    "foundry_09": amb_foundry_09,
}

# ffmpeg mastering chains. Compressors glue the layers; the limiter catches peaks.
MASTER = {
    "weapon": "acompressor=threshold=0.25:ratio=3:attack=2:release=80:makeup=1.6,alimiter=limit=0.97:attack=1:release=40:level=false",
    "boom": "acompressor=threshold=0.3:ratio=2.5:attack=5:release=200:makeup=1.4,alimiter=limit=0.97:attack=2:release=80:level=false",
    "impact": "acompressor=threshold=0.3:ratio=2.5:attack=1:release=60:makeup=1.3,alimiter=limit=0.97:attack=1:release=30:level=false",
    "foley": "acompressor=threshold=0.35:ratio=2:attack=3:release=60:makeup=1.2,alimiter=limit=0.97:attack=1:release=30:level=false",
    "dry": "alimiter=limit=0.97:attack=1:release=20:level=false",
}


def write_wav(path: str, data: np.ndarray) -> None:
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1 if data.ndim == 1 else data.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def normalize(x: np.ndarray, peak: float) -> np.ndarray:
    x = x - np.mean(x)
    return x * (peak / (np.max(np.abs(x)) + 1e-9))


def encode(wav_path: str, ogg_path: str, chain: str | None, quality: float) -> None:
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav_path]
    if chain:
        cmd += ["-af", chain]
    cmd += ["-ar", str(SR), "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", ogg_path]
    subprocess.run(cmd, check=True)


def main() -> int:
    if shutil.which("ffmpeg") is None:
        print("ffmpeg not found on PATH", file=sys.stderr)
        return 1
    os.makedirs(SFX_DIR, exist_ok=True)
    os.makedirs(AMB_DIR, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name, (builder, count, peak, profile) in SFX.items():
            for i in range(1, count + 1):
                x = normalize(builder(), peak * 0.92)  # headroom for the master chain's makeup gain
                wav = os.path.join(tmp, f"{name}_{i:02d}.wav")
                write_wav(wav, x)
                # Re-normalize after mastering so peaks land on the target.
                mastered = os.path.join(tmp, f"{name}_{i:02d}_m.wav")
                subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", wav,
                                "-af", MASTER[profile], "-ar", str(SR), "-c:a", "pcm_f32le", mastered], check=True)
                _, m = wavfile.read(mastered)
                write_wav(wav, normalize(m.astype(np.float64), peak))
                encode(wav, os.path.join(SFX_DIR, f"{name}_{i:02d}.ogg"), None, 5)
            print(f"sfx  {name:22s} x{count}")
        for map_id, builder in AMBIENCE.items():
            st = builder()
            wav = os.path.join(tmp, f"{map_id}.wav")
            write_wav(wav, st)
            encode(wav, os.path.join(AMB_DIR, f"{map_id}.ogg"), None, 3)
            print(f"amb  {map_id}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
