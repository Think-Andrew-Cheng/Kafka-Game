#!/usr/bin/env python3
"""A string quintet for the explanation and the ritual, written here and played with real recorded string notes.

    python3 tools/strings.py video/penal_colony_showcase [out.wav]     the quintet alone, against that video's cues
    (tools/soundtrack.py calls build() for the mix)

The user asked for something analogous to the Prologue of Philip Glass's opera In the Penal Colony (two violins,
viola, cello, double bass), and described its course; none of its notes are here (the piece was never heard or read
by whoever wrote this), only that course, laid on the plot:

    low and mournful     the arrival: double bass and cello alone, a slow heavy phrase; the viola follows it. It comes
                         up out of nothing as you walk down into the valley and is fully there as you arrive
    a pulse begins       the tour, the sentence, the case: sparse low pulses, then a steady arpeggio; no violins yet.
                         While the drawings are out: ONE held chord, nothing struck, nothing changing
    the old days         for a moment it is warm (C major, where the game's own fanfare is), and the violins are heard
    the mechanism        the four jobs: the violins come in with fast, sharp, short strokes, leaned on in threes and
                         twos (3+3+2); it quickens steadily from job to job; it stops dead for the strap that tears
    the tightening       the Harrow settles: all five locked into figures that cross each other, minor against
                         diminished, round and round; it goes on, held down, under his plea
    the refusal          the instant the visitor's answer appears the strings are CUT OFF, mid-figure: silence (the
                         user: a "sharp cut to dead silence" matters all the more with a silent visitor; it says that
                         something final has happened). They do not come back. What follows is the piano's.

Three things the user asked of it after hearing the first draft:
    each repetition a very little more than the last, from about a minute in  ("grow": dB a bar, and brighter)
    the changes from one stretch to the next fluid       a part comes in through a bar and dies away through a bar,
                                                         a held note crosses every join, levels move over 1.6 s,
                                                         the tempo rises evenly instead of in steps
    not robotic, not electronic                          see below

How it is played. The first draft built every note from its harmonics, and it sounded like what it was: a
synthesizer. Now the notes are RECORDINGS of a real violin, viola, cello and double bass (the solo strings of the
SoundFont MuseScore_General.sf3, MIT licence, in soundfonts/; played by the TinySoundFont library: pip install
tinysoundfont. FluidSynth was asked for; Homebrew on this machine is too old to run, so it could not be installed.)
What is taken from the SoundFont is the tone of each held note; each stroke is cut from a different place in that
note and given its own beginning and end here (see Bank). The players are not a metronome: each drifts about the beat
and is pulled back, every note is a few milliseconds off and a little louder or softer, runs are leaned on unevenly.
With no SoundFont (or STRINGS=drawn) the old drawn notes are used. Nobody has listened to any of it here: its levels
and balance are set by measurement.
"""
import math, os, sys
import numpy as np

SR = 48000
TAU = 2.0 * math.pi

def lin(d): return 10.0 ** (d / 20.0)

# ------------------------------------------------------------------------------------------------ the instruments

INST = {  # where it sits, how high its tone reaches, its lowest body resonance and its main ones (Hz, Q, strength)
    "v1": dict(pan=-0.42, top=9000.0, lo=270.0, body=[(275, 12, 1.2), (460, 14, 1.0), (550, 14, 1.3), (1000, 6, 0.6), (2600, 3.0, 1.7), (3500, 5, 0.8)], seed=11),
    "v2": dict(pan=-0.16, top=8500.0, lo=270.0, body=[(282, 12, 1.2), (445, 14, 1.1), (570, 14, 1.2), (1080, 6, 0.6), (2450, 3.0, 1.6), (3300, 5, 0.8)], seed=12),
    "va": dict(pan=0.10, top=7000.0, lo=215.0, body=[(220, 11, 1.2), (370, 13, 1.0), (440, 13, 1.2), (800, 6, 0.7), (1900, 3.0, 1.5), (2700, 5, 0.7)], seed=13),
    "vc": dict(pan=0.24, top=5600.0, lo=92.0, body=[(95, 10, 1.0), (175, 12, 1.3), (215, 12, 1.0), (300, 8, 0.8), (480, 8, 0.9), (900, 4, 0.9), (1500, 3, 1.2), (2300, 4, 0.6)], seed=14),
    "db": dict(pan=0.06, top=3200.0, lo=58.0, body=[(62, 8, 1.2), (105, 10, 1.2), (150, 10, 0.9), (230, 6, 0.8), (420, 5, 0.7), (800, 3, 0.6)], seed=15),
}

def body_ir(P, n=4096):
    """what the instrument's box does to a string's tone, as a response that starts at once (minimum phase): its
    main resonances, three dozen lesser ones scattered above them, nothing below the lowest, a roll-off at the top"""
    N = 16384
    fr = np.fft.rfftfreq(N, 1.0 / SR)
    rng = np.random.default_rng(P["seed"])
    peaks = list(P["body"]) + [(f, rng.uniform(12.0, 34.0), rng.uniform(0.15, 0.65))
                               for f in np.exp(rng.uniform(math.log(P["lo"] * 1.6), math.log(P["top"]), 36))]
    mag = np.full(len(fr), 0.3)
    for f0, q, g in peaks: mag += g / (1.0 + ((fr - f0) / (f0 / (2.0 * q))) ** 2)
    mag *= 1.0 / (1.0 + (fr / P["top"]) ** 4)
    mag *= (fr / (fr + P["lo"] * 0.8)) ** 2
    band = (fr > P["lo"] * 2) & (fr < P["top"] * 0.6)
    mag /= math.sqrt(float(np.mean(mag[band] ** 2)))
    logm = np.log(np.maximum(mag, 1e-4))
    cep = np.fft.ifft(np.concatenate([logm, logm[-2:0:-1]])).real
    w = np.zeros(N); w[0] = 1.0; w[1:N // 2] = 2.0; w[N // 2] = 1.0
    h = np.fft.ifft(np.exp(np.fft.fft(cep * w))).real[:n]
    h[n - 512:] *= np.cos(np.linspace(0.0, math.pi / 2, 512)) ** 2
    return h.astype(np.float32)

def conv1(x, h):
    m = len(h); size = 1 << 17; step = size - m + 1
    out = np.zeros(len(x) + m, np.float32); H = np.fft.rfft(h, size)
    for i in range(0, len(x), step):
        blk = x[i:i + step]
        if not np.any(blk): continue
        y = np.fft.irfft(np.fft.rfft(blk, size) * H, size)[:len(blk) + m - 1]
        out[i:i + len(y)] += y.astype(np.float32)
    return out[:len(x)]

def chamber(rt=0.7):
    """a small dry room: a handful of early reflections and half a second of tail, two channels"""
    n = int(rt * 1.3 * SR); t = np.arange(n) / SR
    rng = np.random.default_rng(7)
    ir = np.zeros((n, 2), np.float32)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    shape = 1.0 / (1.0 + (250.0 / np.maximum(fr, 1e-3)) ** 4) / (1.0 + (fr / 4500.0) ** 4)
    for c in range(2):
        x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n) * np.exp(-6.91 * t / rt)
        x[:int(0.012 * SR)] = 0.0
        x /= math.sqrt(float(np.sum(x ** 2)))
        for d in (0.006, 0.0105, 0.016, 0.0225, 0.031):
            x[int((d + rng.uniform(0.0, 0.002)) * SR)] += rng.uniform(0.25, 0.5) * rng.choice([-1.0, 1.0])
        ir[:, c] = x
    return ir

def bowed(inst, midi, dur, vel, kind, rng):
    """one note. kind: "long" (a held note, come to softly, its vibrato arriving late), "still" (the same without
    vibrato: one steady sound), "pulse" (a separate stroke that fades through its length), "sharp" (thrown off the
    string: bright, short, with a bite at its start), "pizz" (plucked)"""
    P = INST[inst]
    f = 440.0 * 2.0 ** ((midi - 69) / 12.0) * 2.0 ** (rng.normal(0.0, 3.0) / 1200.0)       # (never quite in tune)
    if kind == "pizz":
        n = int(1.3 * SR); t = np.arange(n) / SR
        K = int(min(P["top"] / f, 30)); k = np.arange(1, K + 1)
        a = np.sin(k * math.pi * rng.uniform(0.18, 0.26)) / k ** 1.6
        x = (a[:, None] * np.exp(-np.outer(rng.uniform(1.9, 2.6) + 0.55 * k, t)) * np.sin(np.outer(k, TAU * f * t))).sum(axis=0)
        x *= np.clip(t / 0.003, 0.0, 1.0)
        x += rng.standard_normal(n) * 0.02 * np.exp(-t / 0.006)
        return (x * 1.0 * vel ** 1.3).astype(np.float32)
    rel = {"pulse": 0.06, "sharp": 0.04, "long": 0.4, "still": 0.5}[kind]
    if kind == "sharp": dur = min(dur, rng.uniform(0.095, 0.125))
    n = int((dur + rel) * SR); t = np.arange(n) / SR
    # The pitch. A bow catches the string a shade flat and settles; no hand holds it perfectly still (it wanders a
    # few cents, several times a second); on a held note the vibrato arrives late and is never quite regular.
    m = int(n / SR * 30) + 3; at = np.arange(n) * (30.0 / SR)
    dev = -rng.uniform(3.0, 12.0) * 0.000578 * np.exp(-t / 0.035)
    dev = dev + np.interp(at, np.arange(m), np.cumsum(rng.normal(0.0, 0.0006, m)) * 0.5 + rng.normal(0.0, 0.0011, m))
    depth = 0.0
    if kind == "long" and dur > 0.7:    depth = rng.uniform(0.0034, 0.0052) * np.clip((t - rng.uniform(0.25, 0.5)) / 0.7, 0.0, 1.0)
    elif kind == "pulse" and dur > 0.4: depth = 0.0016 * np.clip((t - 0.15) / 0.3, 0.0, 1.0)
    if np.ndim(depth):
        rate = rng.uniform(5.1, 5.9) * (1.0 + np.interp(at, np.arange(m), rng.normal(0.0, 0.04, m)))
        dev = dev + depth * np.sin(TAU * np.cumsum(rate) / SR + rng.uniform(0.0, TAU))
    ph = TAU * np.cumsum(f * (1.0 + dev)) / SR
    # The envelope, and with it the tone: brighter where the bow bites and where it presses, mellower as it lets go
    if kind == "pulse":   e = np.exp(-rng.uniform(0.6, 1.0) * t / max(dur, 0.05)); att = rng.uniform(0.014, 0.024)
    elif kind == "sharp": e = np.exp(-t / rng.uniform(0.045, 0.065)); att = rng.uniform(0.004, 0.007)
    elif kind == "still": e = np.ones(n); att = min(1.2, dur * 0.25)
    else:                 e = 1.0 + rng.uniform(0.08, 0.2) * np.sin(math.pi * np.clip(t / dur, 0.0, 1.0) ** rng.uniform(0.7, 1.3)); att = min(rng.uniform(0.2, 0.35), dur * 0.3)
    e = e * np.sin(0.5 * math.pi * np.clip(t / att, 0.0, 1.0)) ** 2
    if kind != "sharp": e = e * (1.0 + np.interp(at, np.arange(m), rng.normal(0.0, 0.05 if kind != "still" else 0.02, m)))
    r0 = min(n - 1, int(dur * SR)); e[r0:] *= np.cos(np.linspace(0.0, math.pi / 2, n - r0)) ** 2
    bright = np.clip((0.75 if kind == "sharp" else 0.5) * np.exp(-t / 0.09) + 0.5 * (e / max(float(e.max()), 1e-6)) ** 2 * vel, 0.0, 1.0)
    K = int(min(P["top"] / f, 56)); k = np.arange(1, K + 1)
    beta = rng.uniform(0.075, 0.095) if kind == "sharp" else rng.uniform(0.1, 0.125)        # (where the bow is on the string)
    base = np.sin(k * math.pi * beta) / k
    a_dark = base / np.sqrt(1.0 + (k * f / (1300.0 + 2200.0 * vel)) ** 2)
    a_bright = base / np.sqrt(1.0 + (k * f / (3400.0 + 6000.0 * vel)) ** 2)
    x = np.zeros(n)
    for i in range(0, n, 16384):
        S = np.sin(np.outer(k, ph[i:i + 16384])); b = bright[i:i + 16384]
        x[i:i + 16384] = (a_dark @ S) * (1.0 - b) + (a_bright @ S) * b
    noise = np.diff(rng.standard_normal(n + 1)) * (0.04 + (0.17 if kind == "sharp" else 0.08) * np.exp(-t / 0.02))
    return ((x + 0.5 * noise) * e * vel ** 1.3).astype(np.float32)


SOUNDFONT = os.environ.get("SOUNDFONT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "soundfonts", "MuseScore_General.sf3")
PRESET = {"v1": (0, 40), "v2": (0, 40), "va": (0, 41), "vc": (0, 42), "db": (0, 43)}      # (bank, preset): the solo strings
PIZZ = {"v1": (20, 45), "v2": (25, 45), "va": (30, 45), "vc": (40, 45), "db": (50, 45)}
# Every note comes out of the Bank at one loudness, which makes the bass the loudest thing by far (its energy is
# where nothing else is): measured, the plucked bass was 8 dB over the violins' strokes. This sets them as a quintet
# sits: the upper strings forward, the bass under them.
TRIM = {"v1": lin(2.5), "v2": lin(1.5), "va": 1.0, "vc": lin(-1.5), "db": lin(-5.0)}

class Bank:
    """Real bowed notes, one at a time, out of a SoundFont (recordings of single notes of each instrument), played
    by the TinySoundFont library (pip install tinysoundfont). What is taken from it is the TONE of a held note; how
    a note is begun, shaped and ended is done here, because the SoundFont's solo violin and cello come to their
    full sound slowly (a tenth of a second and more), which makes mush of sixteen strokes to the bar."""
    def __init__(self):
        import tinysoundfont
        self.sy = tinysoundfont.Synth(samplerate=SR); self.sf = self.sy.sfload(SOUNDFONT); self.cache = {}

    def tone(self, bank, preset, key, hold, tail=0.6):
        """(the note held for `hold` seconds and let go, brought to one loudness; where its steady part begins)"""
        k = (bank, preset, key, int(math.ceil(hold * 2.0)), tail)
        if k not in self.cache:
            hold = k[3] / 2.0
            self.sy.program_select(0, self.sf, bank, preset)
            self.sy.noteon(0, key, 100)
            a = np.frombuffer(bytes(self.sy.generate(int(hold * SR))), np.float32).reshape(-1, 2).mean(axis=1)
            self.sy.noteoff(0, key)
            b = np.frombuffer(bytes(self.sy.generate(int(tail * SR))), np.float32).reshape(-1, 2).mean(axis=1)
            self.sy.sounds_off(0); self.sy.generate(256)
            w = np.concatenate([a, b]).astype(np.float32)
            e = np.sqrt(np.convolve(w.astype(np.float64) ** 2, np.ones(960) / 960.0, mode="same"))
            i = min(len(a) - 1, int(0.25 * SR)); j = max(i + 1, min(len(a), int(1.0 * SR)))
            ref = float(np.sqrt(np.mean(w[i:j].astype(np.float64) ** 2))) if preset != 45 else float(e.max()) * 0.5
            w *= 0.1 / max(ref, 1e-6)
            up = np.where(e[:len(a)] > 0.7 * float(e[:j].max()))[0]
            self.cache[k] = (w, int(up[0]) if len(up) else 0)
        return self.cache[k]

def sampled(bank, inst, midi, dur, vel, kind, rng):
    """one note of a real instrument (see Bank), in the same kinds as bowed()"""
    if kind == "pizz":
        w, _ = bank.tone(PIZZ[inst][0], PIZZ[inst][1], midi, 1.0, 0.5)
        return (w * TRIM[inst] * vel ** 1.3).astype(np.float32)
    b, p = PRESET[inst]
    if kind in ("long", "still"):
        w, _ = bank.tone(b, p, midi, dur, 0.6)
        n = min(len(w), int((dur + 0.6) * SR)); w = w[:n].copy(); t = np.arange(n) / SR
        att = min(1.2, dur * 0.25) if kind == "still" else min(rng.uniform(0.2, 0.35), dur * 0.3)
        e = np.sin(0.5 * math.pi * np.clip(t / att, 0.0, 1.0)) ** 2
        if kind == "long": e = e * (1.0 + rng.uniform(0.08, 0.2) * np.sin(math.pi * np.clip(t / dur, 0.0, 1.0) ** rng.uniform(0.7, 1.3)))
        r0 = min(n - 1, int(dur * SR)); e[r0:] *= np.cos(np.linspace(0.0, math.pi / 2, n - r0)) ** 2     # (on top of its own letting go)
        return (w * e * TRIM[inst] * vel ** 1.3).astype(np.float32)
    # a stroke: a piece of the held note, from somewhere in its steady part (so no two strokes are the same piece
    # of tape), given the stroke's own beginning and end, and the scratch of the bow at its start
    w, steady = bank.tone(b, p, midi, 1.5, 0.3)
    rel = 0.06 if kind == "pulse" else 0.04
    if kind == "sharp": dur = min(dur, rng.uniform(0.095, 0.125))
    n = int((dur + rel) * SR)
    lo = steady + int(0.02 * SR); hi = max(lo + 1, int(1.45 * SR) - n)
    i = int(rng.integers(lo, hi)) if hi > lo else lo
    x = w[i:i + n].astype(np.float64); n = len(x); t = np.arange(n) / SR
    if kind == "pulse": e = np.exp(-rng.uniform(0.6, 1.0) * t / max(dur, 0.05)); att = rng.uniform(0.014, 0.024)
    else:               e = np.exp(-t / rng.uniform(0.05, 0.07)); att = rng.uniform(0.004, 0.007)
    e = e * np.sin(0.5 * math.pi * np.clip(t / att, 0.0, 1.0)) ** 2
    r0 = min(n - 1, int(dur * SR)); e[r0:] *= np.cos(np.linspace(0.0, math.pi / 2, n - r0)) ** 2
    bite = np.diff(rng.standard_normal(n + 1)) * (0.012 if kind == "sharp" else 0.005) * np.exp(-t / 0.012)
    return ((x * (1.25 if kind == "sharp" else 1.0) + bite) * e * TRIM[inst] * vel ** 1.3).astype(np.float32)


class Quintet:
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.tr = {k: np.zeros(self.n + 3 * SR, np.float32) for k in INST}
        self.cache = {}; self.rng = np.random.default_rng(1914); self.count = 0
        self.late = {k: 0.0 for k in INST}                # how far each player is behind the beat just now (seconds)
        self.shape = {}                                   # inst -> (t0, t1, g0, g1): coming in, or dying away
        self.bank = None
        if os.environ.get("STRINGS", "real") != "drawn":
            try: self.bank = Bank()
            except Exception as e: print("  (no SoundFont strings: %s; the quintet is drawn from harmonics instead)" % e)

    def note(self, inst, t, dur, midi, vel, kind, gain=1.0):
        if midi is None or t < 0.0 or t >= self.n / SR: return
        if inst in self.shape:
            a, b, g0, g1 = self.shape[inst]; gain *= g0 + (g1 - g0) * min(1.0, max(0.0, (t - a) / max(b - a, 1e-6)))
            if gain < 0.02: return
        self.count += 1
        vel = max(0.05, min(1.0, vel))
        if self.bank is not None:
            w = sampled(self.bank, inst, midi, dur, vel, kind, self.rng)
        else:
            key = (inst, midi, int(round(dur * 50)), int(round(vel * 10)), kind, self.count % 6)
            w = self.cache.get(key)
            if w is None: w = self.cache[key] = bowed(inst, midi, dur, vel, kind, self.rng)
        # each player drifts a little about the beat and is pulled back to it; each note is a little off besides
        self.late[inst] = 0.9 * self.late[inst] + self.rng.normal(0.0, 0.0035)
        i = int((t + self.late[inst] + self.rng.normal(0.0, 0.005 if kind in ("sharp", "pulse", "pizz") else 0.02)) * SR); i = max(0, i)
        m = min(len(w), len(self.tr[inst]) - i)
        self.tr[inst][i:i + m] += w[:m] * (gain * self.rng.uniform(0.84, 1.1))

    def render(self):
        mix = np.zeros((self.n, 2), np.float32)
        for k, P in INST.items():
            x = self.tr[k][:self.n] if self.bank is not None else conv1(self.tr[k][:self.n], body_ir(P))    # (a real note has its body in it)
            th = (P["pan"] + 1.0) * math.pi / 4.0
            mix[:, 0] += x * math.cos(th); mix[:, 1] += x * math.sin(th)
        ir = chamber(); mono = mix.mean(axis=1)
        m = len(ir); size = 1 << 17; step = size - m + 1
        H = [np.fft.rfft(ir[:, c], size) for c in range(2)]
        wet = np.zeros((self.n + m, 2), np.float32)
        for i in range(0, self.n, step):
            blk = mono[i:i + step]
            if not np.any(blk): continue
            X = np.fft.rfft(blk, size)
            for c in range(2):
                y = np.fft.irfft(X * H[c], size)[:len(blk) + m - 1]
                wet[i:i + len(y), c] += y.astype(np.float32)
        return mix + 0.26 * wet[:self.n]


# ------------------------------------------------------------------------------------------------ the notes

# each harmony as the five play it: the cello's four notes (low, middle, high, middle), the viola's two, the second
# violin's two, the first violin's one, the bass's one (MIDI numbers; 43 is the G at the bottom of the bass clef)
CH = {
    "Gm":    dict(vc=[43, 50, 55, 50], va=[58, 62], v2=[62, 67], v1=74, db=31),
    "Gm/F#": dict(vc=[42, 50, 57, 50], va=[57, 62], v2=[62, 66], v1=74, db=30),
    "Gm/F":  dict(vc=[41, 50, 55, 50], va=[58, 62], v2=[62, 67], v1=74, db=29),
    "Em7b5": dict(vc=[40, 46, 55, 46], va=[58, 62], v2=[62, 67], v1=74, db=28),
    "Eb":    dict(vc=[39, 46, 51, 46], va=[58, 63], v2=[63, 67], v1=75, db=27),
    "Ebm":   dict(vc=[39, 46, 51, 46], va=[54, 58], v2=[63, 66], v1=75, db=27),
    "Cm":    dict(vc=[36, 43, 48, 43], va=[55, 60], v2=[63, 67], v1=75, db=36),
    "D":     dict(vc=[38, 45, 50, 45], va=[54, 57], v2=[62, 66], v1=74, db=26),
    "Dsus":  dict(vc=[38, 45, 50, 45], va=[55, 57], v2=[62, 67], v1=74, db=26),
    "Ab":    dict(vc=[44, 51, 56, 51], va=[60, 63], v2=[63, 68], v1=75, db=32),
    "Gm/D":  dict(vc=[38, 50, 55, 50], va=[58, 62], v2=[62, 67], v1=74, db=26),
    "Cm/D":  dict(vc=[38, 48, 55, 48], va=[55, 60], v2=[63, 67], v1=75, db=26),
    "F#dim": dict(vc=[42, 48, 57, 48], va=[57, 60], v2=[63, 66], v1=75, db=30),
    "C#dim": dict(vc=[37, 46, 55, 46], va=[55, 58], v2=[61, 64], v1=76, db=37),
    "C":     dict(vc=[36, 43, 48, 43], va=[55, 60], v2=[64, 67], v1=76, db=36),
    "F":     dict(vc=[41, 48, 53, 48], va=[57, 60], v2=[65, 69], v1=77, db=29),
}
# Everything is written in G minor and played a tone higher, in A minor: the apparatus hums on A and E (55, 82.5 and
# 110 Hz, measured in the game's sound), and G minor against that hum beat in the bass. The two chords of the old days
# are not moved: they are in C, where the game's own fanfare is (and C is A minor's own major).
KEY = 2
FIXED = ("C", "F")
def chord(name):
    c = CH[name]
    if name in FIXED: return c
    return {k: ([m + KEY for m in v] if isinstance(v, list) else v + KEY) for k, v in c.items()}

METHOD = ["Gm", "Gm/F", "Eb", "D"]                                  # a bass that walks down: inexorable
LAMENT = ["Gm", "Gm/F#", "Gm/F", "Em7b5", "Eb", "Cm", "D", "D"]     # the same, by half steps
NEAP = ["Gm", "Ab", "Gm", "Ab", "Cm", "D"]                          # a semitone's rub
TIGHT = ["Gm", "F#dim", "Gm", "Ab", "Gm", "C#dim", "Cm", "D"]       # minor against diminished, round and round
PEDAL = ["Gm/D", "D", "Cm/D", "D"]                                  # everything over one bass note: waiting

def tones(ch, lo, hi):
    pcs = {m % 12 for m in ch["vc"] + ch["va"] + ch["v2"]}
    return [m for m in range(lo, hi + 1) if m % 12 in pcs]

def _run(q, inst, t, L, notes, count, idx, vel, g, kind, accent=4):
    """`count` notes through a bar. accent: every how many notes one is leaned on; 332 leans on them as 3+3+2 (the
    uneven grouping that keeps a repeated figure from sounding like a machine counting in fours)"""
    step = L / count
    for i in range(count):
        if accent == 332: on = (i % 8) in (0, 3, 6)
        else: on = i % accent == 0
        lean = (1.0 if on else 0.74) * (1.06 if i == 0 else 1.0) * (0.94 + 0.1 * math.sin(math.pi * i / count))
        q.note(inst, t + i * step, step * 0.95, notes[idx[i % len(idx)] % len(notes)], vel * lean, kind, g)

def play_part(q, inst, pat, t, L, ch, vel, g, first, span):
    own = ch[inst] if isinstance(ch[inst], list) else [ch[inst]]
    if pat in ("long", "still"):
        if first: q.note(inst, t, span * 0.98, own[-1] if inst in ("v2",) else own[0], vel, pat, g)
    elif pat == "arp8":    _run(q, inst, t, L, own, 8, (0, 1, 2, 1), vel, g, "pulse")
    elif pat == "arp8s":   _run(q, inst, t, L, own, 8, (0, 1, 2, 1), vel, g, "sharp", 332)
    elif pat == "arp8d":   _run(q, inst, t, L, own, 8, (2, 1, 0, 1), vel, g, "sharp", 332)      # (downwards: against the violins)
    elif pat == "arp16s":
        up = tones(ch, 67, 86)[:4] if inst == "v1" else tones(ch, 60, 76)[:3] if inst == "v2" else own
        _run(q, inst, t, L, up, 16, (0, 1, 2, 3) if inst == "v1" else (0, 1, 2, 1), vel, g, "sharp", 332)
    elif pat == "osc4":    _run(q, inst, t, L, own, 4, (0, 1), vel, g, "pulse", 2)
    elif pat == "osc8":    _run(q, inst, t, L, own, 8, (0, 1), vel, g, "pulse", 2)
    elif pat == "osc16s":  _run(q, inst, t, L, own, 16, (0, 1), vel, g, "sharp", 332)
    elif pat == "trip":    _run(q, inst, t, L, own, 12, (0, 1), vel, g, "sharp", 3)             # (three against the others' four)
    elif pat == "tick8":   _run(q, inst, t, L, [86 + KEY if inst == "v1" else own[0]], 8, (0,), vel, g, "sharp", 2)
    elif pat == "tick16":  _run(q, inst, t, L, [86 + KEY if inst == "v1" else own[0]], 16, (0,), vel, g, "sharp")
    elif pat == "pulse4":  _run(q, inst, t, L, own, 4, (0,), vel, g, "pulse", 4)
    elif pat == "pulse2":  _run(q, inst, t, L, own, 2, (0,), vel, g, "pulse", 2)
    elif pat == "pizz2":
        for b in (0, 2): q.note(inst, t + b * L / 4, 1.0, own[0] + 12 if own[0] < 30 else own[0], vel, "pizz", g)
    elif pat == "pizz4":
        for b in range(4): q.note(inst, t + b * L / 4, 1.0, own[0] + 12 if own[0] < 30 else own[0], vel * (1.0 if b == 0 else 0.75), "pizz", g)

def bars(s):
    """when each bar of a stretch begins and how long it is. With bpm1 it quickens (or slows) evenly from bpm to
    bpm1, bar by bar, and still ends exactly where the stretch ends."""
    t0, t1 = s["t0"], s["t1"]; b0 = s["bpm"]; b1 = s.get("bpm1", b0)
    nb = max(1, int(round((t1 - t0) * 0.5 * (b0 + b1) / 240.0)))
    d = np.array([240.0 / (b0 + (b1 - b0) * (i / max(1, nb - 1))) for i in range(nb)])
    d *= (t1 - t0) / d.sum()
    return np.concatenate([[t0], t0 + np.cumsum(d)[:-1]]), d

def play(q, s, before=None, after=None):
    """before, after: the stretches that touch this one in time (None across a silence). A part that was not playing
    before comes in through this stretch's first bar; a part that will not go on plays one bar more, dying away, in
    the next stretch's harmony: nothing starts or stops on the bar line."""
    t0, t1 = s["t0"], s["t1"]
    if t1 - t0 < 0.5: return
    T, D = bars(s); nb = len(T); per = s.get("per", 1)
    r0, r1 = s.get("ramp", (0.0, 0.0)); grow = s.get("grow", 0.0)
    parts = s.get("parts", {})
    new = [k for k in parts if before is not None and k not in before.get("parts", {}) and k not in before.get("lines", {})]
    for b in range(nb):
        t = float(T[b]); L = float(D[b]); ch = chord(s["prog"][(b // per) % len(s["prog"])])
        # grow: every bar a very little louder and brighter than the one before (dB a bar, about the section's middle)
        g = lin(r0 + (r1 - r0) * b / max(1, nb - 1) + grow * (b - (nb - 1) / 2.0))
        more = 1.0 + 0.5 * grow * 0.115 * b
        q.shape = {k: (t, t + L, 0.2, 1.0) for k in new} if b == 0 else {}
        for inst, (pat, vel) in parts.items():
            play_part(q, inst, pat, t, L, ch, min(1.0, vel * more), g, b % per == 0, float(D[b:b + min(per, nb - b)].sum()))
    q.shape = {}
    if after is not None and parts:
        gone = [k for k in parts if k not in after.get("parts", {}) and k not in after.get("lines", {}) and parts[k][0] not in ("long", "still")]
        L = float(D[-1]); ch = chord(after["prog"][0]); g = lin(r1 + grow * (nb - 1) / 2.0)
        q.shape = {k: (t1, t1 + L, 0.8, 0.0) for k in gone}
        for inst in gone: play_part(q, inst, parts[inst][0], t1, L, ch, parts[inst][1], g, True, L)
        q.shape = {}
    for inst, (line, vel) in s.get("lines", {}).items():          # a written line: (note or None, beats), in bars of four
        t = t0; beat = float(D[0]) / 4.0
        for midi, beats in line:
            if t >= t1 - 0.05: break
            d = min(beats * beat, t1 - t)
            q.note(inst, t, d * 0.98, None if midi is None else midi + KEY, vel, "long", lin(r0 + (r1 - r0) * (t - t0) / (t1 - t0)))
            t += beats * beat

def bridge(q, a, b):
    """a note held across the join of two stretches (a note both harmonies have, in the viola or second violin):
    something is always sounding through a change"""
    if not a.get("parts") or not b.get("parts"): return
    ca = chord(a["prog"][(len(bars(a)[0]) - 1) // a.get("per", 1) % len(a["prog"])]); cb = chord(b["prog"][0])
    both = [m for m in tones(ca, 55, 69) if m in tones(cb, 55, 69)]
    if not both: return
    inst = "va" if both[0] < 62 else "v2"
    q.note(inst, a["t1"] - 1.6, 3.2, both[0], 0.3, "long", 0.55)


# ------------------------------------------------------------------------------------------------ against the plot

def sections(cu, t_cut):
    def c(scene, prefix, default):
        t = cu.at(scene, prefix) if cu.has(scene) else None
        return default if t is None else t
    o = cu.start("open"); t_tour = cu.start("tour"); t_prep = cu.start("prep"); t_straps = cu.start("straps")
    t_batt = cu.start("battery"); t_gears = cu.start("gears"); t_steer = cu.start("steer"); t_verdict = cu.start("verdict")
    t_desc = c("open", "stage descending", o + 16.0)
    t_three = c("open", "say The apparatus has three parts", t_tour - 15.0)
    t_sent = c("tour", "say The sentence", t_tour + 21.0)
    t_draw = c("tour", "drawings true", t_prep - 11.0)
    t_old = c("prep", "say You should have seen an execution", t_prep + 44.0)
    t_cold = c("prep", "stage prep", t_old + 12.0)
    t_tear = c("straps", "tear", t_straps + 17.0)
    t_torn = c("straps", "say Torn", t_tear + 1.7)
    t_chain = c("straps", "stage prepChain", t_torn + 7.7)
    t_awake = c("battery", "awake", t_gears - 4.4)
    t_turns = c("gears", "turns", t_steer - 5.0)
    t_settle = c("steer", "tell The Harrow settles", t_verdict - 11.7)
    t_plea = t_verdict
    t_q = c("verdict", "say So. You have seen", t_verdict + 23.7)
    t_nothing = c("verdict", "tell For a while the Officer says nothing", t_q + 11.0)
    t_time = c("verdict", "say Then the time has come", t_nothing + 6.9)
    t_goes = c("verdict", "tell He goes to the Bed", t_time + 5.7)
    R = None
    S = [
        # ---- low and mournful
        dict(name="arrival", t0=o + 0.6, t1=t_desc, bpm=60, prog=["Gm"], level=-24.0,
             lines={"db": ([(31, 16)], 0.55), "vc": ([(R, 4), (43, 4), (46, 2), (45, 2), (43, 4)], 0.6)}),
        dict(name="the Officer's welcome", t0=t_desc, t1=t_three, bpm=66, prog=["Gm"], level=-24.5,
             lines={"db": ([(31, 16), (27, 4), (26, 8), (31, 4)], 0.5),
                    "vc": ([(43, 4), (46, 2), (45, 2), (43, 3), (42, 1), (43, 4), (39, 4), (38, 2), (45, 2), (46, 3), (45, 1), (43, 4)], 0.6),
                    "va": ([(R, 8), (55, 4), (58, 2), (57, 2), (55, 3), (54, 1), (55, 4), (51, 4), (50, 4)], 0.5)}),
        dict(name="three parts", t0=t_three, t1=t_tour, bpm=66, prog=["Gm"], level=-27.0,
             lines={"db": ([(31, 8), (26, 4), (31, 4)], 0.5),
                    "vc": ([(46, 2), (45, 2), (43, 3), (42, 1), (38, 4), (43, 4)], 0.6),
                    "va": ([(62, 4), (62, 2), (60, 2), (57, 4), (58, 4)], 0.5)}),
        # ---- a pulse begins
        dict(name="the tour", grow=0.3, t0=t_tour, t1=t_sent, bpm=72, prog=METHOD, per=2, level=-27.0,
             parts={"db": ("long", 0.5), "vc": ("pulse4", 0.6), "va": ("osc4", 0.45)}),
        dict(name="the sentence", grow=0.25, t0=t_sent, t1=t_draw, bpm=76, prog=NEAP, level=-27.0,
             parts={"db": ("long", 0.5), "vc": ("pulse4", 0.6), "va": ("osc8", 0.45)}),
        # (the user: one steady sound while the drawing is out. One chord, held, nothing struck and nothing changing)
        dict(name="the drawings", t0=t_draw - 0.8, t1=t_prep + 0.4, bpm=60, prog=["Gm/D"], per=99, level=-29.0,
             parts={"db": ("still", 0.4), "vc": ("still", 0.42), "va": ("still", 0.4)}),
        dict(name="the case", grow=0.2, t0=t_prep, t1=(t_prep + t_old) / 2, bpm=84, prog=LAMENT, level=-27.0,
             parts={"db": ("pizz2", 0.6), "vc": ("arp8", 0.55), "va": ("osc8", 0.42)}),
        dict(name="the case (a violin joins)", grow=0.2, t0=(t_prep + t_old) / 2, t1=t_old, bpm=84, prog=LAMENT, level=-27.0,
             parts={"db": ("pizz2", 0.6), "vc": ("arp8", 0.55), "va": ("osc8", 0.42), "v2": ("long", 0.3)}),
        # ---- the old days: warm, and in the key of the game's own fanfare
        dict(name="the old days", t0=t_old, t1=t_cold, bpm=84, prog=["C", "C", "C", "F"], level=-25.5,
             parts={"db": ("long", 0.5), "vc": ("arp8", 0.5), "va": ("osc8", 0.42), "v2": ("long", 0.42), "v1": ("long", 0.4)}),
        dict(name="what he must work with", t0=t_cold, t1=t_straps, bpm=84, bpm1=104, prog=["Gm", "D"], per=2, level=-28.5,
             parts={"db": ("pizz2", 0.55), "vc": ("pulse4", 0.55)}),
        # ---- the mechanism: sharp fast strokes, a little faster with each job
        dict(name="straps", grow=0.35, t0=t_straps, t1=t_tear - 0.9, bpm=108, prog=METHOD, per=2, level=-24.0,
             parts={"db": ("pizz4", 0.65), "vc": ("arp8s", 0.65), "va": ("osc16s", 0.5), "v2": ("arp16s", 0.5)}),
        dict(name="torn", t0=t_torn, t1=t_chain, bpm=108, prog=["Gm", "D"], per=2, level=-28.0,
             parts={"db": ("pizz2", 0.6), "vc": ("arp8s", 0.55)}),
        dict(name="the chain", grow=0.35, t0=t_chain, t1=t_batt, bpm=108, prog=METHOD, per=2, level=-24.0,
             parts={"db": ("pizz4", 0.65), "vc": ("arp8s", 0.65), "va": ("osc16s", 0.5), "v2": ("arp16s", 0.5)}),
        dict(name="battery", grow=0.25, t0=t_batt, t1=t_awake, bpm=109, bpm1=116, prog=METHOD, per=2, level=-23.5,
             parts={"db": ("pizz4", 0.65), "vc": ("arp8s", 0.65), "va": ("osc16s", 0.52), "v2": ("arp16s", 0.52), "v1": ("tick8", 0.4)}),
        dict(name="the Bed is awake", t0=t_awake, t1=t_gears, bpm=116, prog=["Gm", "Eb"], per=1, level=-24.5,
             parts={"db": ("long", 0.7), "vc": ("arp8s", 0.6), "va": ("osc16s", 0.5), "v1": ("tick8", 0.4)}),
        dict(name="gears", grow=0.2, t0=t_gears, t1=t_turns, bpm=117, bpm1=124, prog=["Gm", "Eb", "Cm", "D"], per=2, level=-23.0,
             parts={"db": ("pizz4", 0.65), "vc": ("arp8s", 0.65), "va": ("trip", 0.5), "v2": ("osc16s", 0.52), "v1": ("arp16s", 0.5)}),
        dict(name="it turns", grow=0.3, t0=t_turns, t1=t_steer, bpm=124, prog=["Gm", "Eb"], per=1, level=-23.5,
             parts={"db": ("pizz4", 0.7), "vc": ("arp16s", 0.6), "va": ("trip", 0.5), "v2": ("osc16s", 0.52), "v1": ("arp16s", 0.5)}),
        dict(name="the Harrow is steered", t0=t_steer, t1=t_settle, bpm=125, bpm1=132, prog=NEAP, level=-22.5, ramp=(-2.5, 2.0),
             parts={"db": ("pizz4", 0.7), "vc": ("arp8d", 0.7), "va": ("trip", 0.55), "v2": ("osc16s", 0.55), "v1": ("arp16s", 0.55)}),
        # ---- the tightening
        dict(name="it begins", t0=t_settle, t1=t_verdict, bpm=132, prog=TIGHT, level=-21.5,
             parts={"db": ("long", 0.8), "vc": ("arp8d", 0.75), "va": ("trip", 0.6), "v2": ("osc16s", 0.6), "v1": ("arp16s", 0.6)}),
        dict(name="his plea", grow=0.12, t0=t_plea, t1=t_q, bpm=132, prog=TIGHT, level=-25.5,
             parts={"db": ("long", 0.6), "vc": ("arp8d", 0.6), "va": ("trip", 0.5), "v2": ("osc16s", 0.5), "v1": ("arp16s", 0.45)}),
        # He asks, and waits. The strings wind tighter until the visitor's answer appears, and there they are CUT OFF:
        # no last chord, no dying away (the user: "the instant the Explorer refuses ... hard-cut the music to zero").
        # What follows the silence is the piano's (tools/piano.py) or the sonata's (tools/soundtrack.py).
        dict(name="his question", grow=0.3, t0=t_q, t1=t_cut, bpm=132, prog=PEDAL, level=-25.5, ramp=(0.0, 2.5),
             parts={"db": ("long", 0.65), "vc": ("pulse4", 0.65), "va": ("trip", 0.5), "v2": ("osc16s", 0.5), "v1": ("tick8", 0.42)}),
    ]
    return S

def refusal(cu, voice_end=None):
    """when the visitor's answer appears in the film: as the Officer's question ("So. You have seen it working ...")
    stops being spoken (scripts/film.gd shows the answer then). voice_end(t): when the line begun at t ends, measured
    in the voice track; without it, the line's usual length."""
    t_q = cu.at("verdict", "say So. You have seen")
    if t_q is None: return cu.at("verdict", "tell For a while the Officer says nothing") or cu.end
    if voice_end is not None: return voice_end(t_q + 0.5) + 0.25
    return t_q + 7.6

def build(cu, n, t_cut, say=True):
    """the quintet from the first picture to t_cut (seconds: the visitor's refusal), where it is cut off: (n, 2)"""
    S = sections(cu, t_cut)
    q = Quintet(n / SR)
    touch = lambda a, b: a is not None and b is not None and abs(a["t1"] - b["t0"]) < 0.45
    for i, s in enumerate(S):
        a = S[i - 1] if i > 0 else None; b = S[i + 1] if i + 1 < len(S) else None
        play(q, s, a if touch(a, s) else None, b if touch(s, b) else None)
        if touch(s, b): bridge(q, s, b)
    mix = q.render()
    # each stretch brought to its own level (measured: how loud a texture comes out depends on how much is in it)
    t = np.arange(n // 480 + 2) * 0.01; d = np.zeros(len(t)); wgt = np.zeros(len(t)); told = []
    for s in S:
        i0 = int((s["t0"] + 0.2) * SR); i1 = min(n, int(s["t1"] * SR))
        if i1 - i0 < SR // 2: continue
        was = 10.0 * math.log10(float(np.mean(mix[i0:i1].astype(np.float64) ** 2)) + 1e-12)
        k = (t >= s["t0"]) & (t < s["t1"]); d[k] = s["level"] - was; wgt[k] = 1.0
        told.append("   %s  %-28s %5.1f s  %3.0f to the minute%s  at %5.1f dB  (%s)" % (
            "%d:%04.1f" % (int(s["t0"] // 60), s["t0"] % 60), s["name"], s["t1"] - s["t0"], s["bpm"],
            (" to %.0f" % s["bpm1"]) if "bpm1" in s else "", s["level"],
            " ".join(sorted(list(s.get("parts", {})) + list(s.get("lines", {}))))))
    last = 0.0
    for i in range(len(d)):                             # (between two stretches the level of the one before holds)
        if wgt[i] > 0: last = d[i]
        else: d[i] = last
    w = np.hanning(161); w /= w.sum(); d = np.convolve(np.pad(d, 80, mode="edge"), w, mode="valid")     # (over 1.6 s: no steps)
    # the walk into the valley (the user): it comes up out of nothing as you go down, and is fully there as you arrive
    s0 = cu.at("open", "say ") or 20.0
    d += np.interp(t, [0.0, s0 - 1.5, s0 + 1.0, s0 + 4.0], [-16.0, 2.5, 2.5, 0.0])
    mix *= np.interp(np.arange(n) / 480.0, np.arange(len(d)), lin(d)).astype(np.float32)[:, None]
    m = np.abs(mix); over = m > 0.45                    # (its sharpest strokes rounded a little: nothing under 0.45 is touched)
    mix[over] = (np.sign(mix[over]) * (0.45 + 0.4 * np.tanh((m[over] - 0.45) / 0.4))).astype(np.float32)
    ic = min(n, int(t_cut * SR)); k = min(ic, int(0.012 * SR))                       # CUT OFF
    mix[ic - k:ic] *= np.linspace(1.0, 0.0, k, dtype=np.float32)[:, None]; mix[ic:] = 0.0
    if say:
        print("  the quintet (%d notes), until it is cut off at %d:%04.1f:" % (q.count, int(t_cut // 60), t_cut % 60))
        for line in told: print(line)
    return mix


if __name__ == "__main__":
    import wave
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import make_score
    base = sys.argv[1] if len(sys.argv) > 1 else "video/penal_colony_showcase"
    cu = make_score.Cues(base + "_cues.txt")
    t_cut = refusal(cu)
    a = build(cu, int(cu.end * SR), t_cut)
    out = sys.argv[2] if len(sys.argv) > 2 else base + "_strings.wav"
    with wave.open(out, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(a, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())
    print("  -> %s  (peak %.1f dB)" % (out, 20.0 * math.log10(float(np.max(np.abs(a))) + 1e-9)))
