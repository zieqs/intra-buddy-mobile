#!/usr/bin/env python3
"""Synthesize the 28 s, 120 BPM promo track with numpy + stdlib wave only.

Structure (2 s bars, 14 bars):
  bars 1-2  (0-4 s)    soft pad + muted pluck pulse + sparse hat, riser into 4 s
  bars 3-4  (4-8 s)    impact at 4.0 s, full pad, light kick, lift
  bars 5-6  (8-12 s)   groove enters: 4-on-floor kick, clap 2/4, 8th hats, bass, arp
  bars 7-9  (12-18 s)  full groove, celebratory sparkle/impact at 14.0 s
  bars 10-12 (18-24 s) full energy, busier 16th hats for the montage
  bars 13-14 (24-28 s) resolve, final hit at 24.0 s, fade out 27.1-28.0 s

No third-party samples. Deterministic (fixed RNG seed).
"""
import pathlib
import wave

import numpy as np

SR = 44100
BPM = 120
BEAT = 60.0 / BPM          # 0.5 s
BAR = 4.0 * BEAT           # 2.0 s
DURATION = 28.0
N = int(round(SR * DURATION))
OUT = pathlib.Path(__file__).resolve().parent.parent / "src" / "audio" / "promo-beat.wav"

rng = np.random.default_rng(20261228)
mix = np.zeros((N, 2), dtype=np.float64)


def midi_hz(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def t_axis(seconds):
    return np.arange(int(round(seconds * SR)), dtype=np.float64) / SR


def add(sig, start, gain=1.0, pan=0.0):
    """Mix a mono (panned -1..1) or stereo (N,2) signal at start seconds."""
    if sig.ndim == 1:
        l = np.cos((pan + 1.0) * np.pi / 4.0)
        r = np.sin((pan + 1.0) * np.pi / 4.0)
        stereo = np.stack([sig * l, sig * r], axis=1)
    else:
        stereo = sig
    i0 = int(round(start * SR))
    i1 = min(N, i0 + len(stereo))
    if i1 <= i0:
        return
    mix[i0:i1] += stereo[: i1 - i0] * gain


def saw_note(freq, seconds, harmonics=10, detune_cents=0.0, phase=0.0):
    t = t_axis(seconds)
    f = freq * 2.0 ** (detune_cents / 1200.0)
    out = np.zeros_like(t)
    max_k = max(1, min(harmonics, int((SR * 0.45) / f)))
    for k in range(1, max_k + 1):
        out += np.sin(2.0 * np.pi * k * f * t + phase * k) / k
    return out * (2.0 / np.pi)


def sine_note(freq, seconds, phase=0.0):
    t = t_axis(seconds)
    return np.sin(2.0 * np.pi * freq * t + phase)


def exp_env(seconds, decay, attack=0.003):
    t = t_axis(seconds)
    e = np.exp(-t / decay)
    if attack > 0:
        e *= np.minimum(1.0, t / attack)
    return e


def pad_env(seconds, attack=0.1, release=0.25):
    t = t_axis(seconds)
    e = np.ones_like(t)
    e *= np.clip(t / attack, 0.0, 1.0)
    tail = np.clip((seconds - t) / release, 0.0, 1.0)
    return e * tail


def fade_edges(sig, fade_in=0.005, fade_out=0.02):
    n = len(sig)
    ni = min(n, int(fade_in * SR))
    no = min(n, int(fade_out * SR))
    if ni > 0:
        sig[:ni] *= np.linspace(0.0, 1.0, ni)
    if no > 0:
        sig[-no:] *= np.linspace(1.0, 0.0, no)
    return sig


# ---------------------------------------------------------------------------
# Instruments
# ---------------------------------------------------------------------------

def kick(gain=1.0, sweep=150.0, base=44.0, decay=0.16):
    t = t_axis(0.34)
    freq = base + sweep * np.exp(-t / 0.035)
    phase = 2.0 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t / decay)
    click = rng.standard_normal(len(t)) * np.exp(-t / 0.004) * 0.12
    out = (body + click) * np.minimum(1.0, t / 0.0015)
    return fade_edges(out, 0.0, 0.03) * gain


def clap(gain=1.0):
    t = t_axis(0.24)
    noise = rng.standard_normal(len(t))
    # crude band emphasis: mix of high-passed and raw noise
    hp = np.diff(noise, prepend=noise[0])
    body = (noise * 0.45 + hp * 0.55) * np.exp(-t / 0.055)
    # short multi-burst clap attack
    burst = np.ones_like(t)
    for off in (0.0, 0.012, 0.024):
        burst *= 1.0 - 0.35 * np.exp(-((t - off) ** 2) / (2 * 0.003 ** 2))
    out = body * burst * np.minimum(1.0, t / 0.002)
    return fade_edges(out, 0.0, 0.03) * gain


def hat(gain=1.0, open_=False, seed_shift=0):
    dur = 0.16 if open_ else 0.055
    t = t_axis(dur)
    noise = rng.standard_normal(len(t))
    hp = np.diff(noise, n=2, prepend=[noise[0], noise[0]])
    decay = 0.055 if open_ else 0.018
    out = hp * np.exp(-t / decay) * np.minimum(1.0, t / 0.001)
    return fade_edges(out, 0.0, 0.01) * gain


def snare_roll(gain=1.0, dur=0.5):
    t = t_axis(dur)
    noise = rng.standard_normal(len(t))
    hp = np.diff(noise, prepend=noise[0])
    trem = 0.55 + 0.45 * np.sin(2.0 * np.pi * 16.0 * t)
    out = hp * trem * (0.2 + 0.8 * (t / dur) ** 2) * np.exp(-t / 0.4)
    return fade_edges(out, 0.01, 0.02) * gain


def impact(gain=1.0, bright=1.0):
    t = t_axis(0.9)
    # low boom
    freq = 42.0 + 70.0 * np.exp(-t / 0.08)
    boom = np.sin(2.0 * np.pi * np.cumsum(freq) / SR) * np.exp(-t / 0.28)
    # noise crash
    noise = rng.standard_normal(len(t))
    hp = np.diff(noise, prepend=noise[0])
    crash = hp * np.exp(-t / 0.22) * 0.32 * bright
    out = (boom + crash) * np.minimum(1.0, t / 0.003)
    return fade_edges(out, 0.0, 0.1) * gain


def riser(gain=1.0, dur=1.0, base=180.0):
    t = t_axis(dur)
    prog = t / dur
    # rising filtered noise + rising tone
    noise = rng.standard_normal(len(t))
    # cheap moving high-pass: subtract a smoothed copy (cumulative boxcar)
    win = 48
    kernel = np.ones(win) / win
    smooth = np.convolve(noise, kernel, mode="same")
    hp = noise - smooth
    tone = np.sin(2.0 * np.pi * np.cumsum(base * (1.0 + 5.0 * prog ** 2)) / SR)
    out = (hp * 0.55 + tone * 0.18) * (prog ** 2.2)
    return fade_edges(out, 0.02, 0.02) * gain


def sparkle(gain=1.0, notes=(84, 88, 91, 96, 100), step=0.06, decay=0.09):
    dur = 0.22
    total = np.zeros(int(round((step * len(notes) + dur) * SR)) + 1)
    for i, midi in enumerate(notes):
        f = midi_hz(midi)
        note = saw_note(f, dur, harmonics=6, detune_cents=4.0) * exp_env(dur, decay, 0.002)
        i0 = int(round(i * step * SR))
        total[i0:i0 + len(note)] += note * (0.8 ** i)
    return total * gain


def pluck(freq, gain=1.0, decay=0.11, harmonics=8):
    dur = min(0.42, decay * 4.0)
    sig = (
        saw_note(freq, dur, harmonics=harmonics, detune_cents=-5.0)
        + saw_note(freq, dur, harmonics=harmonics, detune_cents=5.0, phase=0.7)
    ) * 0.5
    sig *= exp_env(dur, decay, 0.002)
    return sig * gain


def bass_note(freq, seconds, decay=None, gain=1.0):
    if decay is None:
        dur = seconds
        sig = (sine_note(freq, dur) * 0.8 + saw_note(freq, dur, harmonics=4) * 0.22)
        sig *= pad_env(dur, 0.015, 0.12)
    else:
        dur = min(seconds, decay * 4.5)
        sig = (sine_note(freq, dur) * 0.85 + saw_note(freq, dur, harmonics=3) * 0.18)
        sig *= exp_env(dur, decay, 0.004)
    return sig * gain


# ---------------------------------------------------------------------------
# Arrangement
# ---------------------------------------------------------------------------

CHORDS = {
    "C": dict(bass=36, notes=[60, 64, 67, 72]),
    "G": dict(bass=43, notes=[59, 62, 67, 71]),
    "Am": dict(bass=45, notes=[57, 60, 64, 69]),
    "F": dict(bass=41, notes=[53, 57, 60, 65]),
}
PROGRESSION = ["C", "G", "Am", "F"] * 3 + ["F", "C"]
ARP_PATTERN = [0, 1, 2, 3, 2, 1, 2, 3]

for bar in range(14):
    chord = CHORDS[PROGRESSION[bar]]
    notes = chord["notes"]
    bass_f = midi_hz(chord["bass"])
    t0 = bar * BAR

    section = (
        "intro" if bar < 2 else
        "reveal" if bar < 4 else
        "groove" if bar < 6 else
        "logbook" if bar < 9 else
        "montage" if bar < 12 else
        "outro"
    )

    # --- Pad (all bars) -----------------------------------------------------
    pad_gain = {
        "intro": 0.105, "reveal": 0.15, "groove": 0.14,
        "logbook": 0.14, "montage": 0.145, "outro": 0.155,
    }[section]
    pad_dur = BAR + 0.28
    penv = pad_env(pad_dur, 0.12, 0.28)
    for midi in notes:
        f = midi_hz(midi)
        for cents, pan in ((-8.0, -0.35), (0.0, 0.0), (8.0, 0.35)):
            voice = saw_note(f, pad_dur, harmonics=9, detune_cents=cents, phase=0.13 * (midi % 5))
            add(voice * penv, t0, gain=pad_gain * 0.34, pan=pan)

    # --- Pluck arpeggio -----------------------------------------------------
    if section == "intro":
        step, ag, adecay = 0.5, 0.085, 0.12
    elif section == "reveal":
        step, ag, adecay = 0.25, 0.072, 0.11
    elif section in ("groove", "logbook"):
        step, ag, adecay = 0.25, 0.075, 0.095
    elif section == "montage":
        step, ag, adecay = 0.25, 0.082, 0.09
    else:
        step, ag, adecay = (0.25 if bar == 12 else 0.5), 0.065, 0.14

    n_steps = int(round(BAR / step))
    for i in range(n_steps):
        note_i = ARP_PATTERN[i % len(ARP_PATTERN)]
        midi = notes[note_i]
        if bar == 13 and i % 2 == 1:
            continue  # thin out the final bar
        g = ag * (1.0 if i % 4 else 1.18)
        add(pluck(midi_hz(midi), gain=g, decay=adecay), t0 + i * step, pan=0.16 if i % 2 else -0.16)

    # --- Bass ---------------------------------------------------------------
    if section == "intro":
        add(bass_note(bass_f, BAR - 0.05, gain=0.16), t0)
    elif section == "reveal":
        for b in range(4):
            add(bass_note(bass_f, BEAT * 0.9, decay=0.16, gain=0.24), t0 + b * BEAT)
    elif section in ("groove", "logbook", "montage"):
        for i in range(8):
            g = 0.30 if i % 2 == 0 else 0.24
            add(bass_note(bass_f, BEAT * 0.48, decay=0.10, gain=g), t0 + i * BEAT * 0.5)
    else:
        if bar == 12:
            for b in range(4):
                add(bass_note(bass_f, BEAT * 0.9, decay=0.15, gain=0.24), t0 + b * BEAT)
        else:
            add(bass_note(bass_f, BAR - 0.05, gain=0.22), t0)

    # --- Drums --------------------------------------------------------------
    if section == "reveal":
        for b in range(4):
            add(kick(0.55, sweep=120.0, base=46.0, decay=0.13), t0 + b * BEAT)
    elif section in ("groove", "logbook", "montage"):
        for b in range(4):
            add(kick(0.85 if b % 2 == 0 else 0.78), t0 + b * BEAT)
        # clap on beats 2 and 4
        for b in (1, 3):
            add(clap(0.34), t0 + b * BEAT)
        # hats
        if section == "montage":
            for s in range(16):
                g = 0.075 if s % 2 == 0 else 0.05
                add(hat(g), t0 + s * 0.125, pan=0.2 if s % 2 else -0.2)
        elif section == "logbook":
            for s in range(8):
                add(hat(0.085 if s % 2 else 0.055), t0 + s * 0.25, pan=0.18 if s % 2 else -0.18)
            if bar in (6, 7, 8):
                add(hat(0.09, open_=True), t0 + 3 * BEAT + 0.25, pan=0.25)
        else:
            for s in range(8):
                add(hat(0.075 if s % 2 else 0.05), t0 + s * 0.25, pan=0.15 if s % 2 else -0.15)
    elif section == "intro":
        for b in range(4):
            if b % 2 == 1:
                add(hat(0.04), t0 + b * BEAT, pan=0.15)
    elif section == "outro" and bar == 12:
        for b in range(4):
            if b % 2 == 0:
                add(kick(0.7, decay=0.15), t0 + b * BEAT)
        for s in range(4):
            add(hat(0.05), t0 + s * 0.5 + 0.25, pan=0.15)

    # --- Transition / accent events ----------------------------------------
    if bar == 1:
        add(snare_roll(0.16, 1.0), 3.0)
        add(riser(0.22, 1.0), 3.0)

# Impacts / hits
add(impact(0.62), 4.0)
add(impact(0.50, bright=0.9), 14.0)
add(sparkle(0.13, notes=(84, 88, 91, 96), step=0.055), 14.0)
add(riser(0.18, 0.8), 17.2)
add(impact(0.42, bright=0.8), 18.0)
# cut accents at 19.5, 21.0, 22.5 (quiet downbeat stabs)
for tm in (19.5, 21.0, 22.5):
    add(riser(0.10, 0.35, base=260.0), tm - 0.35)
    add(impact(0.24, bright=0.7), tm)
add(riser(0.22, 0.9), 23.1)
add(impact(0.66), 24.0)
add(sparkle(0.10, notes=(72, 76, 79, 84), step=0.07, decay=0.12), 24.0)

# ---------------------------------------------------------------------------
# Master: fades, normalize, write WAV
# ---------------------------------------------------------------------------
t_all = np.arange(N, dtype=np.float64) / SR
# fade in 0.05 s
mix *= np.clip(t_all / 0.05, 0.0, 1.0)[:, None]
# fade out 27.1 -> 28.0 s
fade = np.clip((DURATION - t_all) / (DURATION - 27.1), 0.0, 1.0)
mix *= fade[:, None]

peak = np.max(np.abs(mix))
target = 10.0 ** (-1.0 / 20.0)  # -1 dBFS
mix *= target / peak
mix = np.clip(mix, -1.0, 1.0)

pcm = (mix * 32767.0).round().astype("<i2")
OUT.parent.mkdir(parents=True, exist_ok=True)
with wave.open(str(OUT), "wb") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(SR)
    wf.writeframes(pcm.tobytes())

print(f"wrote {OUT} ({DURATION:.3f}s, {SR} Hz, stereo, peak {20 * np.log10(target):.2f} dBFS)")
