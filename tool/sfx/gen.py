#!/usr/bin/env python3
"""Synthesizes the UI sound set in assets/sfx.

Pure-Python additive synthesis, no third-party samples: mallet, glass and plucked
tones built from inharmonic partials, filtered-noise transients, a short Schroeder
reverb. ffmpeg is only used to encode the long cues to AAC.

    python3 tool/sfx/gen.py            # every sound
    python3 tool/sfx/gen.py correct go # only these
"""
from __future__ import annotations

import math
import random
import struct
import subprocess
import sys
import wave
from pathlib import Path

SR = 44100
TWO_PI = 2 * math.pi
OUT = Path(__file__).resolve().parents[2] / "assets" / "sfx"

_SEMI = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(name: str) -> float:
    """'G#5' -> Hz, A4 = 440."""
    semi, rest = _SEMI[name[0]], name[1:]
    if rest[0] in "#b":
        semi += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return 440.0 * 2 ** ((12 * (int(rest) + 1) + semi - 69) / 12)


# --- buffers -------------------------------------------------------------------


def silence(dur: float) -> list[float]:
    return [0.0] * int(dur * SR)


def add(dst: list[float], src: list[float], at: float = 0.0, gain: float = 1.0) -> None:
    start = int(at * SR)
    need = start + len(src) - len(dst)
    if need > 0:
        dst.extend([0.0] * need)
    for i, v in enumerate(src):
        dst[start + i] += v * gain


def scale(x: list[float], g: float) -> list[float]:
    return [v * g for v in x]


def noise(dur: float, seed: int) -> list[float]:
    r = random.Random(seed)
    return [r.uniform(-1.0, 1.0) for _ in range(int(dur * SR))]


def ramp_out(x: list[float], sec: float = 0.02) -> list[float]:
    """Linear fade over the last `sec`, so a truncated decay never clicks."""
    n = len(x)
    k = min(n, int(sec * SR))
    for i in range(n - k, n):
        x[i] *= (n - i) / k
    return x


# --- synthesis -----------------------------------------------------------------


def tone(
    freq: float,
    dur: float,
    partials,
    *,
    decay: float = 0.3,
    attack: float = 0.002,
    hold: float | None = None,
    release: float = 0.1,
    glide_to: float | None = None,
    glide_time: float = 0.0,
    vib_rate: float = 0.0,
    vib_depth: float = 0.0,
    vib_delay: float = 0.1,
) -> list[float]:
    """Additive tone. partials = [(ratio, amp, decay_scale), ...].

    Without `hold` every partial decays exponentially (decay * decay_scale), which
    gives struck/plucked timbres. With `hold` the tone sustains until `hold` and
    then releases, for blown/sustained timbres.
    """
    n = int(dur * SR)
    out = [0.0] * n
    phases = [0.0] * len(partials)
    for i in range(n):
        t = i / SR
        f = freq
        if glide_to is not None and glide_time > 0:
            f = freq * (glide_to / freq) ** min(1.0, t / glide_time)
        if vib_rate:
            depth = vib_depth * (min(1.0, t / vib_delay) if vib_delay else 1.0)
            f *= 1 + depth * math.sin(TWO_PI * vib_rate * t)
        a = 1 - math.exp(-t / attack) if attack > 0 else 1.0
        s = 0.0
        if hold is None:
            for k, (ratio, amp, dscale) in enumerate(partials):
                phases[k] += TWO_PI * f * ratio / SR
                s += amp * math.exp(-t / (decay * dscale)) * math.sin(phases[k])
        else:
            env = 1.0 if t <= hold else math.exp(-(t - hold) / release)
            for k, (ratio, amp, _) in enumerate(partials):
                phases[k] += TWO_PI * f * ratio / SR
                s += amp * math.sin(phases[k])
            s *= env
        out[i] = a * s
    return ramp_out(out)


def _coeffs(kind: str, f0: float, q: float):
    f0 = min(f0, SR * 0.45)
    w0 = TWO_PI * f0 / SR
    cw, sw = math.cos(w0), math.sin(w0)
    alpha = sw / (2 * q)
    if kind == "lp":
        b0, b1, b2 = (1 - cw) / 2, 1 - cw, (1 - cw) / 2
    elif kind == "hp":
        b0, b1, b2 = (1 + cw) / 2, -(1 + cw), (1 + cw) / 2
    elif kind == "bp":
        b0, b1, b2 = alpha, 0.0, -alpha
    else:
        raise ValueError(kind)
    a0, a1, a2 = 1 + alpha, -2 * cw, 1 - alpha
    return b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0


def filt(x: list[float], kind: str, f0: float, q: float = 0.7071, f1: float | None = None):
    """RBJ biquad. With `f1` the cutoff sweeps exponentially f0 -> f1 over the buffer."""
    n = len(x)
    out = [0.0] * n
    x1 = x2 = y1 = y2 = 0.0
    b0, b1, b2, a1, a2 = _coeffs(kind, f0, q)
    for i in range(n):
        if f1 is not None and i % 32 == 0:
            b0, b1, b2, a1, a2 = _coeffs(kind, f0 * (f1 / f0) ** (i / n), q)
        v = x[i]
        y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1 = x1, v
        y2, y1 = y1, y
        out[i] = y
    return out


def drive(x: list[float], amount: float) -> list[float]:
    k = math.tanh(amount)
    return [math.tanh(v * amount) / k for v in x]


def reverb(x: list[float], amount: float, tail: float = 0.3, damp: float = 0.35) -> list[float]:
    """Small-room Schroeder reverb (4 damped combs + 2 allpasses), mixed at `amount`."""
    n = len(x) + int(tail * SR)
    dry = x + [0.0] * (n - len(x))
    wet = [0.0] * n
    for ms, fb in ((29.7, 0.72), (37.1, 0.70), (41.1, 0.68), (43.7, 0.66)):
        d = int(ms * SR / 1000)
        buf = [0.0] * d
        lp = 0.0
        for i in range(n):
            j = i % d
            y = buf[j]
            lp += damp * (y - lp)
            buf[j] = dry[i] + lp * fb
            wet[i] += y
    for ms, g in ((5.0, 0.7), (1.7, 0.7)):
        d = int(ms * SR / 1000)
        buf = [0.0] * d
        for i in range(n):
            j = i % d
            delayed = buf[j]
            v = wet[i]
            buf[j] = v + delayed * g
            wet[i] = delayed - v
    return [dry[i] + amount * 0.25 * wet[i] for i in range(n)]


# --- instruments ---------------------------------------------------------------

MARIMBA = [(1.0, 1.0, 1.0), (3.98, 0.32, 0.3), (9.9, 0.08, 0.12)]
GLASS = [(1.0, 1.0, 1.0), (2.76, 0.42, 0.8), (5.40, 0.20, 0.5), (8.93, 0.07, 0.3)]
KALIMBA = [(1.0, 1.0, 1.0), (2.0, 0.45, 0.6), (3.0, 0.20, 0.4), (5.4, 0.08, 0.25)]
METAL = [(1.0, 1.0, 1.0), (2.0, 0.5, 0.7), (3.0, 0.3, 0.5), (4.2, 0.15, 0.4)]
SOFT = [(1.0, 1.0, 1.0), (2.0, 0.3, 0.8), (3.0, 0.1, 0.6)]
BRASS = [(k, 1 / k, 1.0) for k in range(1, 11)]
BUZZ = [(k, 1 / k, 1.0) for k in (1, 3, 5, 7, 9, 11)]


def marimba(note: str, dur: float = 0.5, decay: float = 0.28, vel: float = 1.0):
    x = tone(hz(note), dur, MARIMBA, decay=decay, attack=0.001)
    add(x, ramp_out(filt(noise(0.004, 3), "bp", 2800, 2.0), 0.0015), 0, 0.12)
    return scale(filt(x, "lp", 9000), vel)


def glass(note: str, dur: float = 1.0, decay: float = 0.7, vel: float = 1.0):
    f = hz(note)
    x = tone(f, dur, GLASS, decay=decay, attack=0.0015)
    add(x, tone(f * 1.004, dur, GLASS, decay=decay * 0.9, attack=0.0015), 0, 0.4)
    return scale(x, vel / 1.4)


def kalimba(note: str, dur: float = 0.5, decay: float = 0.35, vel: float = 1.0):
    x = tone(hz(note), dur, KALIMBA, decay=decay, attack=0.001)
    add(x, ramp_out(filt(noise(0.003, 4), "bp", 4000, 2.0), 0.0015), 0, 0.08)
    return scale(x, vel)


def blip(note: str, dur: float = 0.25, decay: float = 0.1, vel: float = 1.0):
    return scale(filt(tone(hz(note), dur, SOFT, decay=decay, attack=0.008), "lp", 3000), vel)


def knock(f0: float = 170, f1: float = 95, dur: float = 0.14, vel: float = 1.0):
    x = tone(f0, dur, [(1.0, 1.0, 1.0)], decay=0.06, attack=0.001, glide_to=f1, glide_time=0.05)
    add(x, ramp_out(filt(noise(0.006, 5), "lp", 900), 0.0015), 0, 0.3)
    return scale(x, vel)


def thump(f0: float = 100, f1: float = 45, dur: float = 0.2, vel: float = 1.0):
    p = [(1.0, 1.0, 1.0), (2.0, 0.15, 0.5)]
    return scale(tone(f0, dur, p, decay=0.09, attack=0.001, glide_to=f1, glide_time=0.08), vel)


def whoosh(dur: float = 0.3, f0: float = 300, f1: float = 5000, vel: float = 1.0):
    x = filt(noise(dur, 7), "bp", f0, 1.0, f1)
    n, peak = len(x), 0.8
    for i in range(n):
        t = i / n
        x[i] *= (t / peak) ** 2 if t < peak else 1 - (t - peak) / (1 - peak)
    return scale(x, vel)


def brass(note: str, hold: float, release: float = 0.12, vel: float = 1.0, detune: float = 0.005):
    f = hz(note)
    x = silence(hold + release * 4)
    for d in (-detune, 0.0, detune):
        add(
            x,
            tone(
                f * (1 + d),
                hold + release * 4,
                BRASS,
                attack=0.025,
                hold=hold,
                release=release,
                vib_rate=5.5,
                vib_depth=0.004,
                vib_delay=0.15,
            ),
            0,
            1 / 3,
        )
    return scale(drive(filt(x, "lp", 2600), 1.6), vel)


def buzzer(f: float = 110, hold: float = 0.36, release: float = 0.06):
    x = tone(
        f,
        hold + release * 4,
        BUZZ,
        attack=0.008,
        hold=hold,
        release=release,
        vib_rate=27,
        vib_depth=0.012,
        vib_delay=0,
    )
    return drive(filt(x, "lp", 1500), 2.0)


def sparkle(notes, gap: float = 0.04, vel: float = 0.2, decay: float = 0.4, seed: int = 11):
    r = random.Random(seed)
    x = silence(0.05)
    for i, n in enumerate(notes):
        add(x, glass(n, decay * 1.5, decay=decay), i * gap, vel * r.uniform(0.7, 1.0))
    return x


# --- the set (E major pentatonic) -------------------------------------------------


def s_tap():
    x = tone(1400, 0.09, [(1.0, 1.0, 1.0), (2.3, 0.3, 0.5)], decay=0.018, attack=0.0005)
    add(x, ramp_out(filt(noise(0.005, 1), "bp", 3200, 1.5), 0.0015), 0, 0.5)
    add(x, tone(250, 0.06, [(1.0, 1.0, 1.0)], decay=0.02, attack=0.0005), 0, 0.5)
    return x, -7


def s_tick():
    x = ramp_out(filt(noise(0.004, 2), "bp", 2600, 1.5), 0.0015)
    add(x, tone(2000, 0.06, [(1.0, 1.0, 1.0)], decay=0.012, attack=0.0005), 0, 0.7)
    return x, -9


def s_correct_short():
    return glass("B5", 0.24, decay=0.11), -4


def slide_whistle(f0: float, f1: float, dur: float, vel: float = 1.0):
    """A cartoon slide whistle: a breathy sine that slides from f0 to f1, wobbling."""
    p = [(1.0, 1.0, 1.0), (2.0, 0.06, 1.0)]
    x = tone(
        f0,
        dur + 0.06,
        p,
        attack=0.01,
        hold=dur,
        release=0.02,
        glide_to=f1,
        glide_time=dur,
        vib_rate=9,
        vib_depth=0.012,
        vib_delay=0,
    )
    add(x, filt(noise(dur, 21), "bp", f0 * 2, 1.2, f1 * 2), 0, 0.05)
    return scale(x, vel)


def pop(f0: float = 380, f1: float = 1500, vel: float = 1.0):
    """A cork pop: a sine that leaps up and dies at once, over a breath of noise."""
    x = tone(f0, 0.06, [(1.0, 1.0, 1.0)], decay=0.018, attack=0.0005, glide_to=f1, glide_time=0.02)
    add(x, ramp_out(filt(noise(0.01, 22), "bp", 2200, 1.0), 0.002), 0, 0.35)
    return scale(x, vel)


def s_correct():
    # Funny and bright: a slide whistle up, a pop, and a two-bell ding.
    x = slide_whistle(620, 1650, 0.17, vel=0.55)
    add(x, pop(), 0.17, 0.9)
    add(x, glass("B6", 0.45, decay=0.22), 0.2, 0.7)
    add(x, glass("E7", 0.5, decay=0.3), 0.27, 0.55)
    add(x, marimba("E6", 0.3, decay=0.15), 0.2, 0.45)
    return reverb(x, 0.12, tail=0.15), -1


# Blossom: the same cues as a music box, higher, lighter and rounder.


def s_tap_blossom():
    x = tone(1900, 0.08, [(1.0, 1.0, 1.0), (2.0, 0.2, 0.6)], decay=0.02, attack=0.002)
    add(x, tone(2850, 0.05, [(1.0, 1.0, 1.0)], decay=0.012, attack=0.002), 0.012, 0.35)
    return filt(x, "lp", 6000), -10


def s_correct_short_blossom():
    x = glass("E6", 0.22, decay=0.09, vel=0.8)
    add(x, glass("B6", 0.3, decay=0.12), 0.05)
    return reverb(x, 0.1, tail=0.12), -6


def boing(f0: float, f1: float, dur: float, *, rate: float = 16, depth: float = 0.08, vel=1.0):
    """A spring: a glide whose wobble starts wide and settles."""
    p = [(1.0, 1.0, 1.0), (2.0, 0.2, 0.7), (3.0, 0.06, 0.5)]
    x = tone(
        f0,
        dur,
        p,
        decay=dur * 0.45,
        attack=0.003,
        glide_to=f1,
        glide_time=dur * 0.6,
        vib_rate=rate,
        vib_depth=depth,
        vib_delay=0,
    )
    return scale(x, vel)


def s_correct_blossom():
    # A squeaky rubber toy springing up, then sparkles.
    x = boing(hz("E5"), hz("E6"), 0.32, rate=22, depth=0.05, vel=0.8)
    add(x, kalimba("B6", 0.45, decay=0.25), 0.2, 0.8)
    add(x, kalimba("E7", 0.5, decay=0.3), 0.26, 0.6)
    add(x, sparkle(["E7", "G#7", "B7"], gap=0.035, vel=0.18, decay=0.25), 0.3)
    return reverb(x, 0.16, tail=0.2), -3


def kazoo(f0: float, f1: float, hold: float, vel: float = 1.0):
    """A kazoo: a buzzy reed sliding from f0 to f1."""
    x = tone(
        f0,
        hold + 0.1,
        BUZZ,
        attack=0.02,
        hold=hold,
        release=0.04,
        glide_to=f1,
        glide_time=hold,
        vib_rate=7,
        vib_depth=0.02,
        vib_delay=hold * 0.3,
    )
    return scale(filt(filt(x, "bp", 1100, 0.9), "lp", 2600), vel)


def s_wrong_blossom():
    # A spring boinging down, then a kazoo that sighs «aww».
    x = boing(hz("B5"), hz("E4"), 0.3, rate=18, depth=0.07, vel=0.7)
    add(x, kazoo(hz("G4"), hz("D4"), 0.34), 0.24, 0.8)
    return reverb(x, 0.1, tail=0.15), -4


def trombone(f: float, hold: float, *, droop: float = 1.0, wobble: float = 0.0, vel: float = 1.0):
    """A muted trombone note: brass partials through a "wah" low-pass that opens and
    closes, sagging to f * droop, with a wobble that grows on a held note."""
    dur = hold + 0.12
    x = tone(
        f,
        dur,
        BRASS,
        attack=0.03,
        hold=hold,
        release=0.05,
        glide_to=f * droop if droop != 1.0 else None,
        glide_time=hold,
        vib_rate=6.5 if wobble else 0.0,
        vib_depth=wobble,
        vib_delay=hold * 0.4,
    )
    n = len(x)
    wah = filt(x, "lp", 500, 2.2, 1800)
    # The plunger opens fast and closes slowly: blend the swept and a closed copy.
    closed = filt(x, "lp", 650, 1.0)
    for i in range(n):
        t = i / n
        k = min(1.0, t / 0.25) * (1 - t) ** 0.5
        x[i] = wah[i] * k + closed[i] * (1 - k)
    return scale(drive(x, 1.4), vel)


def s_wrong():
    # Funny, never mean: a sad trombone «wah wah wahhh» that droops and wobbles out.
    x = silence(0.1)
    add(x, trombone(hz("D4"), 0.13), 0.0, 0.8)
    add(x, trombone(hz("C#4"), 0.13), 0.17, 0.8)
    add(x, trombone(hz("C4"), 0.38, droop=0.94, wobble=0.035), 0.34, 0.9)
    add(x, knock(120, 70, vel=0.35), 0.74)
    return x, -2


def s_streak():
    x = silence(0.1)
    for i, n in enumerate(("E5", "G#5", "B5")):
        add(x, kalimba(n, 0.5, decay=0.35), i * 0.08)
    add(x, sparkle(("E6", "G#6", "B6"), gap=0.035, vel=0.2, decay=0.3), 0.24)
    return reverb(x, 0.15, tail=0.2), -1


def s_timer_end():
    x = silence(0.1)
    for i, (n, d) in enumerate((("E5", 0.45), ("C#5", 0.5), ("A4", 0.7))):
        add(x, filt(glass(n, 0.9, decay=d), "lp", 3000), i * 0.22, 0.8)
    return reverb(x, 0.15, tail=0.25), -2


def s_countdown():
    return blip("E5", 0.26, decay=0.1), -3


def s_go():
    x = whoosh(0.28, 300, 5000, vel=0.5)
    stab = silence(0.5)
    for n, g in (("E4", 1.0), ("B4", 0.7), ("E5", 0.5)):
        add(stab, brass(n, hold=0.22, release=0.12, detune=0.006), 0, g)
    add(x, filt(stab, "lp", 6000, 0.8, 1200), 0.26, 0.8)
    add(x, thump(100, 45), 0.26, 0.9)
    return reverb(x, 0.1, tail=0.15), -1


def s_buzz():
    return buzzer(), -2


def s_reveal():
    x = silence(0.1)
    for i, n in enumerate(("E5", "G#5", "B5", "E6")):
        add(x, glass(n, 0.8, decay=0.55), i * 0.06, 0.7)
    add(x, sparkle(("G#6", "B6", "E7", "G#6", "B6"), gap=0.04, vel=0.18, decay=0.4), 0.3)
    return reverb(x, 0.22, tail=0.3), -1


def s_hint():
    x = glass("C#6", 0.5, decay=0.3)
    add(x, glass("E6", 0.4, decay=0.25), 0.07, 0.35)
    return reverb(x, 0.12, tail=0.12), -3


def s_coin():
    x = tone(hz("B5"), 0.3, METAL, decay=0.12, attack=0.0008)
    add(x, tone(hz("E6"), 0.4, METAL, decay=0.22, attack=0.0008), 0.07)
    return x, -2


def s_eliminated():
    p = [(1.0, 1.0, 1.0), (2.0, 0.3, 1.0)]
    x = tone(hz("E5"), 0.9, p, decay=0.45, attack=0.01, glide_to=hz("E4"), glide_time=0.5)
    x = scale(filt(x, "lp", 2500), 0.8)
    add(x, thump(110, 50, dur=0.25), 0.55, 0.9)
    add(x, ramp_out(filt(noise(0.008, 5), "lp", 600), 0.0015), 0.55, 0.3)
    return reverb(x, 0.1, tail=0.2), -2


def s_notify():
    x = glass("G#5", 0.6, decay=0.35)
    add(x, glass("C#6", 0.7, decay=0.45), 0.12)
    return reverb(x, 0.15, tail=0.2), -2


def s_call_join():
    # Someone came on the call: a friendly phone «ring-ring», two quick doubles.
    x = silence(0.1)
    for at in (0.0, 0.2):
        add(x, marimba("E6", 0.2, decay=0.09), at, 0.8)
        add(x, marimba("B5", 0.2, decay=0.09), at + 0.065, 0.8)
    add(x, glass("G#6", 0.6, decay=0.35), 0.33, 0.45)
    return reverb(x, 0.14, tail=0.2), -3


def s_badge():
    x = silence(0.1)
    for i, n in enumerate(("E5", "G#5", "B5", "E6")):
        add(x, marimba(n, 0.5, decay=0.3), i * 0.11, 0.9)
    for n, g in (("E6", 0.6), ("G#6", 0.4), ("B6", 0.3)):
        add(x, glass(n, 1.3, decay=0.9), 0.33, g)
    add(x, sparkle(("B6", "E7", "G#7", "E7", "B6", "G#7"), gap=0.045, vel=0.16, decay=0.5), 0.42)
    return reverb(x, 0.22, tail=0.4), -1


def s_promote():
    x = silence(0.1)
    notes = ("E4", "G#4", "B4", "E5", "G#5", "B5", "E6")
    for i, n in enumerate(notes):
        add(x, kalimba(n, 0.45, decay=0.3), i * 0.055, 0.85)
    t = len(notes) * 0.055
    for n, g in (("E6", 0.6), ("G#6", 0.45), ("B6", 0.35)):
        add(x, glass(n, 1.4, decay=1.0), t, g)
    add(x, sparkle(("B6", "E7", "G#7", "B7", "G#7", "E7"), gap=0.04, vel=0.15, decay=0.5), t + 0.07)
    add(x, thump(90, 45), t, 0.6)
    return reverb(x, 0.22, tail=0.4), -1


def s_bingo():
    x = silence(0.1)
    seq = (("E5", 0.25), ("G#5", 0.25), ("B5", 0.25), ("G#5", 0.25), ("E6", 0.6))
    for i, (n, d) in enumerate(seq):
        add(x, marimba(n, 0.3 + d, decay=d), i * 0.09)
    add(x, glass("E6", 1.1, decay=0.8), 0.36, 0.5)
    add(x, sparkle(("G#6", "B6", "E7"), gap=0.05, vel=0.18, decay=0.4), 0.45)
    return reverb(x, 0.2, tail=0.4), -1


def s_podium():
    x = silence(0.1)
    for at, hold in ((0.0, 0.14), (0.2, 0.1), (0.36, 0.1)):
        add(x, brass("B4", hold=hold, release=0.08), at, 0.9)
    for n, g in (("E5", 0.9), ("E4", 0.55), ("G#4", 0.45)):
        add(x, brass(n, hold=1.0, release=0.3), 0.52, g)
    add(x, thump(100, 45), 0.52, 0.8)
    notes = ("E6", "G#6", "B6", "E7", "G#7", "B7", "E7", "B6")
    add(x, sparkle(notes, gap=0.055, vel=0.18, decay=0.6), 0.6)
    for n, g in (("E6", 0.4), ("B6", 0.3)):
        add(x, glass(n, 1.4, decay=1.0), 1.2, g)
    return reverb(x, 0.25, tail=0.6), -1


# Thrown in a room: short, silly, and quieter than a right answer.


def s_splat():
    # A tomato lands: a wet slap, then the drip off it.
    x = silence(0.02)
    add(x, whoosh(0.12, 500, 2600, vel=0.35), 0)
    add(x, ramp_out(filt(noise(0.13, 31), "lp", 2600, 0.9, f1=300), 0.05), 0.12, 1.0)
    add(x, thump(190, 62, 0.14), 0.12, 0.9)
    add(x, pop(520, 240, 0.5), 0.24)
    add(x, pop(700, 330, 0.3), 0.33)
    return x, -4


def s_heart():
    # Two soft beats going up, as a heart does when it is given.
    x = kalimba("E5", 0.3, decay=0.14, vel=0.9)
    add(x, kalimba("B5", 0.4, decay=0.22), 0.12, 0.9)
    add(x, pop(500, 1300, 0.4), 0.1)
    return reverb(x, 0.14, tail=0.14), -5


def s_laugh():
    # Ha-ha-ha on a kazoo, each one a step lower.
    x = silence(0.02)
    for i, (f0, f1) in enumerate(((620, 500), (560, 450), (500, 400), (440, 330))):
        add(x, kazoo(f0, f1, 0.05 + 0.015 * i, vel=0.9), 0.11 * i, 1.0 - 0.12 * i)
    return x, -5


def s_zaghrouta():
    """The ululation: one high note broken by the tongue a dozen times a second, which
    climbs, holds, and is thrown up at the end."""
    dur = 1.15
    n = int(dur * SR)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        climb = min(1.0, t / 0.25)
        f = 980 + 260 * climb
        if t > 0.95:
            f *= 1 + 1.1 * (t - 0.95) / 0.2
        # The tongue: the pitch leaps between two notes and the sound closes between them.
        beat = math.sin(TWO_PI * 13.5 * t)
        f *= 1.0 + 0.13 * (1 if beat > 0 else 0)
        phase += TWO_PI * f / SR
        voice = math.sin(phase) + 0.45 * math.sin(2 * phase) + 0.22 * math.sin(3 * phase)
        gate = 0.35 + 0.65 * abs(beat) ** 0.5
        env = min(1.0, t / 0.03) * min(1.0, (dur - t) / 0.08)
        out[i] = voice * gate * env
    x = filt(out, "bp", 2100, 0.6)
    return reverb(x, 0.2, tail=0.25), -7


SOUNDS = {
    "tap": (s_tap, "wav"),
    "tick": (s_tick, "wav"),
    "correct_short": (s_correct_short, "wav"),
    "correct": (s_correct, "wav"),
    "tap_blossom": (s_tap_blossom, "wav"),
    "correct_short_blossom": (s_correct_short_blossom, "wav"),
    "correct_blossom": (s_correct_blossom, "wav"),
    "wrong": (s_wrong, "wav"),
    "wrong_blossom": (s_wrong_blossom, "wav"),
    "call_join": (s_call_join, "wav"),
    "streak": (s_streak, "wav"),
    "timer_end": (s_timer_end, "wav"),
    "countdown": (s_countdown, "wav"),
    "go": (s_go, "wav"),
    "buzz": (s_buzz, "wav"),
    "reveal": (s_reveal, "wav"),
    "hint": (s_hint, "wav"),
    "coin": (s_coin, "wav"),
    "eliminated": (s_eliminated, "wav"),
    "notify": (s_notify, "wav"),
    "splat": (s_splat, "wav"),
    "heart": (s_heart, "wav"),
    "laugh": (s_laugh, "wav"),
    "zaghrouta": (s_zaghrouta, "wav"),
    "badge": (s_badge, "m4a"),
    "promote": (s_promote, "m4a"),
    "bingo": (s_bingo, "m4a"),
    "podium": (s_podium, "m4a"),
}


# --- output --------------------------------------------------------------------

_AAC: list[str] | None = None


def _aac_args() -> list[str]:
    """Apple's encoder where present; ffmpeg's own overshoots the peaks below 192k."""
    global _AAC
    if _AAC is None:
        probe = ["ffmpeg", "-hide_banner", "-encoders"]
        encoders = subprocess.run(probe, capture_output=True, text=True).stdout
        if " aac_at " in encoders:
            _AAC = ["-c:a", "aac_at", "-b:a", "128k"]
        else:
            _AAC = ["-c:a", "aac", "-b:a", "192k"]
    return _AAC


def finish(name: str, x: list[float], peak_db: float, ext: str, fade_out: float = 0.012):
    if ext == "m4a":
        peak_db -= 1.5  # AAC overshoots the PCM peak on decode
    x = filt(x, "hp", 30)
    mx = max(abs(v) for v in x) or 1.0
    if mx > 1.0:
        x = drive(scale(x, 1 / mx), 1.2)
        mx = max(abs(v) for v in x)
    g = 10 ** (peak_db / 20) / mx
    n, fo = len(x), int(fade_out * SR)
    for i in range(n - fo, n):
        x[i] *= (n - i) / fo
    samples = [int(max(-1.0, min(1.0, v * g)) * 32767) for v in x]
    wav_path = OUT / f"{name}.wav"
    with wave.open(str(wav_path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(struct.pack(f"<{len(samples)}h", *samples))
    if ext == "m4a":
        out = OUT / f"{name}.m4a"
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_path), *_aac_args(), str(out)]
        subprocess.run(cmd, check=True)
        wav_path.unlink()
    print(f"{name:14s} {n / SR:5.2f}s  peak {peak_db:+.0f} dB  -> {ext}")


def main(argv: list[str]) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name in argv or list(SOUNDS):
        fn, ext = SOUNDS[name]
        x, peak = fn()
        finish(name, x, peak, ext)


if __name__ == "__main__":
    main(sys.argv[1:])
