#!/usr/bin/env python3
"""A piano piece for the execution and what follows, written to the plot: in place of Prokofiev's Seventh Sonata.

    python3 tools/piano.py video/penal_colony_showcase [out.wav]      the piano alone, against that video's cues
    (tools/soundtrack.py calls build() for the mix; PHASE2=sonata puts the recording of the sonata there instead)

The user's outline has the strings cut off by Prokofiev's Precipitato when the Officer lies down under the Harrow.
A recording can be lined up with the story at one moment only (its last chord on the machine's death), and that
recording is not free to show. The user asked whether to make "something like Prokofiev but more attuned to the
plot", as a replacement. This is it: in that manner (a toccata: dry, hammered, uneven bars of seven, the hands a
semitone apart) and with none of his notes, laid on four moments of the scene instead of one:

    the visitor refuses         (the strings are cut off: tools/strings.py) 2.8 s of nothing; then single low notes
                                of the figure to come, far apart, drawing together as he turns back to the machine
    he lies down                one hammered low note, then the figure itself: quiet, dry, in the bass, seven quavers
                                to the bar, a single high note tapped now and then: clockwork
    the machine starts itself   the figure in octaves, and over it a repeated note in semiquavers that never rests
    the first cog works loose   everything loud: the bass climbs a semitone with every bar, clusters fall against the
                                beat, and with each cog a run drops from the top of the keyboard and rolls out low
    the machine is dead         one blow with everything, left to ring; then nothing
    the teahouse, the stone     a low octave tolling; the strings' first mournful phrase under it, alone and low; over
                                the stone three chords let fall from the top down, each darker; nothing rises
    the boat                    the machine's figure once more, at half speed and very soft, coming apart; one low
                                fifth and a high tap, and the film ends

It is played with the grand piano of soundfonts/MuseScore_General.sf3 (recordings of a real piano, MIT) through
TinySoundFont. That library gets this SoundFont's middle loudness layer wrong (a key struck at 90 comes out 10 dB
softer than at 60), so only the soft and the hard recordings of each key are used, each brought to one level, and the
loudness is set here. Nobody has listened to it here: levels are by measurement.
"""
import math, os, sys
import numpy as np

SR = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
SOUNDFONT = os.environ.get("SOUNDFONT") or os.path.join(HERE, "..", "soundfonts", "MuseScore_General.sf3")

KEY = 2

def lin(d): return 10.0 ** (d / 20.0)


class Keys:
    """each key of a real piano, struck softly or hard, as long as it rings"""
    def __init__(self):
        import tinysoundfont
        self.sy = tinysoundfont.Synth(samplerate=SR); self.sf = self.sy.sfload(SOUNDFONT)
        self.sy.program_select(0, self.sf, 0, 0); self.cache = {}

    def tone(self, key, hard):
        k = (key, hard)
        if k not in self.cache:
            self.sy.noteon(0, key, 127 if hard else 60)
            a = np.frombuffer(bytes(self.sy.generate(int(6.0 * SR))), np.float32).reshape(-1, 2).copy()
            self.sy.noteoff(0, key); self.sy.sounds_off(0); self.sy.generate(2400)
            self.cache[k] = a / max(float(np.abs(a[:SR // 4]).max()), 1e-6)
        return self.cache[k]


class Piano:
    def __init__(self, seconds):
        self.n = int(seconds * SR); self.out = np.zeros((self.n + 8 * SR, 2), np.float32)
        self.keys = Keys(); self.rng = np.random.default_rng(1953); self.count = 0

    def note(self, t, dur, midi, vel, ring=0.0, fixed=False):
        """a key struck at t and held for dur; ring: how long the pedal lets it sound on after that.
        vel 0..1: under 0.55 it is the softly struck recording of the key, above it the hard one.
        Everything is written in G minor and sounds a tone higher, as the strings do (see strings.KEY: the apparatus
        hums on A); fixed: this note is not moved (the chord of the old days, which is in C)"""
        if not fixed: midi = midi + KEY
        if t < 0.0 or t >= self.n / SR or midi < 21 or midi > 108: return
        self.count += 1
        vel = max(0.03, min(1.0, vel * self.rng.uniform(0.9, 1.08)))
        w = self.keys.tone(int(midi), vel >= 0.55)
        hold = dur + ring
        m = min(len(w), int((hold + 0.35) * SR))
        x = w[:m].copy(); tt = np.arange(m) / SR
        r0 = min(m - 1, int(hold * SR)); x[r0:] *= np.exp(-(tt[r0:] - tt[r0]) / 0.055)[:, None]      # (the damper comes down)
        amp = (vel ** 2.0) * (1.25 if vel >= 0.55 else 1.0)
        i = max(0, int((t + self.rng.normal(0.0, 0.004)) * SR)); m = min(m, len(self.out) - i)
        self.out[i:i + m] += x[:m] * amp

    def chord(self, t, dur, notes, vel, ring=0.0, spread=0.006):
        """several keys together: never quite together"""
        for j, m in enumerate(sorted(notes)):
            self.note(t + j * self.rng.uniform(0.3, 1.0) * spread, dur, m, vel * (1.0 if j in (0, len(notes) - 1) else 0.86), ring)


# ------------------------------------------------------------------------------------------------ the piece

CELL = [43, 50, 43, 49, 44, 50, 46]            # G D G C# Ab D Bb: seven quavers, leaned on as 2 + 2 + 3
LEAN = (0, 2, 4)
TAPS = [74, 74, 75, 74, 74, 74, 77, 74, 74, 75, 74, 73, 74, 74]      # the repeated note, fourteen semiquavers
PHRASE = [(55, 2.0), (58, 1.0), (57, 1.0), (55, 1.5), (54, 0.5), (55, 2.0)]        # the strings' opening, in beats

def fit(t0, t1, about):
    """how many bars of about that length fit between two moments, and their exact length"""
    nb = max(1, int(round((t1 - t0) / about))); return nb, (t1 - t0) / nb

def gathering(p, t_ref, t_time, t_goes, t0):
    """From the refusal (t_ref) to his lying down (t0). Nothing at all for 2.8 seconds: the strings have just been
    cut off, and the valley's wind is all there is while he takes the answer in. Then the piano, a note at a time:
    the notes of the machine's figure, low and dry, far apart while he says nothing, a little nearer for "Then the
    time has come.", and nearer and nearer together as he frees the man and sets the machine for himself, so that
    by the time he lies down they have all but become the figure. (The user: hold silence two to three seconds,
    "before bringing in the tense, percussive cues as he turns back to the machine".)"""
    marks = []; k = 0
    t = t_ref + 2.8
    def strike(t, v, high=False):
        nonlocal k
        m = CELL[k % 7] - 12; k += 1
        p.note(t, 0.16, m, v)
        if high: p.note(t + 0.09, 0.08, 86, v * 0.7)
    a0 = t
    while t < t_time - 1.2:                                   # he says nothing: one note, and a long wait
        strike(t, 0.26); t += p.rng.uniform(2.7, 3.3)
    marks.append((a0, t_time, ("peak", -21.0), "he says nothing: single low notes, far apart"))
    t = t_time + 1.9                                          # (not on his words: "Then the time has come.")
    while t < t_goes - 0.5:
        strike(t, 0.32); t += p.rng.uniform(1.8, 2.2)
    marks.append((t_time, t_goes, ("peak", -19.0), "the time has come: nearer"))
    gap = 1.7; b0 = t = max(t, t_goes + 0.4); i = 0
    span = t0 - 0.35 - t
    n_hits = 0; g = gap; tt = 0.0
    while tt < span: tt += g; g = max(0.21, g * 0.93); n_hits += 1
    while t < t0 - 0.35:                                      # he frees the man, sets the machine, takes off his jacket
        x = (t - b0) / max(span, 1e-6)
        strike(t, 0.34 + 0.2 * x, high=(i % 5 == 4))
        t += gap * p.rng.uniform(0.92, 1.08); gap = max(0.21, gap * 0.93); i += 1
    marks.append((b0, t0 - 0.2, -31.0, "he frees the man: the notes drawing together"))
    return marks

def execute(p, t0, t1, t2, t3):
    """he lies down (t0), the machine starts itself (t1), the first cog works loose (t2), it is dead (t3)"""
    marks = []
    # THE CUT: where the strings' low G was held, the same G hammered
    p.chord(t0, 0.5, [31, 38, 43], 0.72, ring=0.5)
    # clockwork: the bass figure, dry and quiet, a high note tapped now and then
    nb, L = fit(t0 + 0.9, t1, 7 * 0.2); q = L / 7.0
    for b in range(nb):
        t = t0 + 0.9 + b * L; v = 0.34 + 0.03 * b
        for i, m in enumerate(CELL):
            p.note(t + i * q, q * 0.55, m, v * (1.15 if i in LEAN else 0.9))
        if b % 2 == 1: p.note(t + 3 * q, q * 0.4, 86, 0.4); p.note(t + 3 * q - 0.05, 0.04, 87, 0.25)
        if b % 3 == 2: p.note(t + 5 * q, q * 0.4, 86, 0.36)
    marks.append((t0 + 0.9, t1, -25.0, "he lies down: the figure in the bass"))
    marks.append((t0, t0 + 0.9, None, "THE CUT: one hammered low G"))             # (at the figure's gain: 16 dB over it)
    # the machine runs: the figure in octaves, the repeated note over it; it presses forward
    # (For a few hours on 2026-12-01 this passage, and then the next, was a rush of notes "more like rush E", at the
    # user's asking; then: "it feels too rushed", "i think best to revert, the machine byitself does not make much
    # noise". It is as it was before that.)
    nb, L = fit(t1, t2, 7 * 0.19); q = L / 7.0
    for b in range(nb):
        t = t1 + b * L; v = 0.5 + 0.06 * b
        for i, m in enumerate(CELL):
            p.chord(t + i * q, q * 0.55, [m, m + 12], v * (1.12 if i in LEAN else 0.88), spread=0.004)
        for i, m in enumerate(TAPS):
            p.note(t + i * q / 2.0, q * 0.28, m + (12 if b >= nb - 2 else 0), (0.42 + 0.05 * b) * (1.15 if i % 4 == 0 else 0.85))
    marks.append((t1, t2, -20.5, "the machine starts itself: octaves, the repeated note"))
    # it comes apart: the bass a semitone higher with every bar, clusters against the beat, a cog falling in each
    nb, L = fit(t2, t3, 7 * 0.185); q = L / 7.0
    for b in range(nb):
        t = t2 + b * L; up = b; v = min(1.0, 0.82 + 0.03 * b)
        last = b == nb - 1
        for i in range(7):
            low = CELL[i] - 12 + up
            if i in LEAN: p.chord(t + i * q, q * 0.6, [low, low + 12], v, spread=0.004)
            else:         p.note(t + i * q, q * 0.5, low + 12, v * 0.8)
        for i in ((1, 3, 5, 6) if b % 2 == 0 else (1, 2, 4, 6)):              # (the leaning shifts from bar to bar)
            c = 60 + up + (12 if b >= nb // 2 else 0)
            p.chord(t + i * q, q * 0.45, [c, c + 1, c + 6, c + 11], v * 0.92, spread=0.003)
        if not last and b % 2 == 0:
            # a cog: it lifts (a high note struck twice), falls (a run down three octaves), rolls (a low tremolo)
            top = 100 - up; tc = t + 4 * q
            p.note(tc, 0.05, top, 0.9); p.note(tc + 0.07, 0.05, top + 1, 0.8)
            run = [top - 2 - 3 * j - (j * j) // 3 for j in range(11)]
            for j, m in enumerate(run): p.note(tc + 0.16 + j * 0.036, 0.05, m, 0.85 - 0.02 * j)
            for j in range(6): p.note(tc + 0.6 + j * 0.055, 0.05, 33 + up + (j % 2), 0.6 - 0.05 * j)
        if last:                                                               # the hands alternating, faster and faster
            k = 0; tt = t + 4 * q; step = q * 0.5
            while tt < t3 - 0.16:
                c = 55 + up + (k % 2) * 6
                p.chord(tt, step * 0.6, [c - 24, c - 12] if k % 2 == 0 else [c, c + 1, c + 6, c + 12], 1.0, spread=0.002)
                tt += step; step = max(0.05, step * 0.93); k += 1
    marks.append((t2, t3 - 0.1, -17.0, "it comes apart: the bass climbing, clusters, the cogs"))
    # dead: one blow with everything, left to ring
    # (struck a little before the moment: a piano's low strings take a tenth of a second to come to their loudest)
    p.chord(t3 - 0.1, 0.4, [22, 26, 31, 34, 38, 43, 50, 55, 56, 58, 62, 67, 70, 74, 79], 1.0, ring=3.2, spread=0.004)
    marks.append((t3 - 0.1, t3 + 3.6, None, "dead: one blow"))
    return marks

def afterwards(p, t_tea, t_stone, t_boat, end):
    marks = []
    # The teahouse and the stone. (They had the opening phrase and then the chord of the old days climbing twice, in
    # C and F major; the user: "the teahouse music just seems lively", "a bit more gloomy". Nothing rises now and
    # nothing is major.) A low octave tolls, slowly, all through; over it the opening phrase, alone, low and slower;
    # and over the stone three chords let fall a note at a time from the top down, each lower and darker than the
    # last, coming to rest on a bare low note that does not resolve.
    toll = 3.9; t = t_tea + 0.8; k = 0
    while t < t_boat - 2.0:
        p.chord(t, 0.8, [31, 43], 0.3 if k % 2 == 0 else 0.25, ring=3.0, spread=0.03); t += toll; k += 1
    beat = min(2.2, (t_stone - t_tea - 2.0) / sum(b for _, b in PHRASE)); t = t_tea + 2.6
    for m, b in PHRASE:
        if t > t_stone - 0.4: break
        p.note(t, b * beat * 0.9, m - 12, 0.27, ring=1.6); t += b * beat
    marks.append((t_tea + 0.8, t_stone, -32.0, "the teahouse: a low tolling, the first phrase under it"))
    falls = [(67, 62, 58, 57, 50), (63, 58, 55, 50, 46), (60, 57, 51, 48, 43)]       # G minor with its ninth; E flat; C minor with a sixth
    span = (t_boat - 1.5 - (t_stone + 0.8)) / len(falls)
    for k, notes in enumerate(falls):
        t = t_stone + 0.8 + k * span
        for j, m in enumerate(notes):
            p.note(t + j * min(0.85, span / 6.0), 0.7, m - (12 if k == 2 else 0), 0.27 - 0.015 * j, ring=span - j * 0.6)
    p.chord(t_boat - 2.6, 1.0, [26, 38], 0.26, ring=3.0, spread=0.03)                # (the fifth of the key, left hanging)
    marks.append((t_stone, t_boat, -31.0, "the stone: three chords let fall, each darker"))
    # the boat: the machine's figure at half speed, very soft, coming apart; a low fifth and a high tap
    close = end - 2.5 - 4.5
    nb, L = fit(t_boat + 0.8, close, 7 * 0.4); q = L / 7.0
    keep = [range(7), range(7), range(7), (0, 1, 2, 4, 6), (0, 2, 4, 6), (0, 2, 4), (0, 4), (0,)]
    for b in range(nb):
        t = t_boat + 0.8 + b * L; left = nb - b
        which = keep[max(0, len(keep) - left)] if left <= len(keep) - 2 else range(7)
        for i in which:
            p.note(t + i * q, q * 0.5, CELL[i], (0.3 - 0.012 * b) * (1.12 if i in LEAN else 0.9), ring=0.12)
        if b % 2 == 0 and b < nb - 1:
            for j, (m, bb) in enumerate(PHRASE[:3]): p.note(t + (2 + 2 * j) * q, q * 1.6, m + 12, 0.2, ring=0.8)
    p.chord(close, 1.0, [31, 38], 0.34, ring=3.5, spread=0.02); p.note(close + 1.3, 0.3, 86, 0.2, ring=2.2)
    marks.append((t_boat + 0.8, end - 2.5, -26.0, "the boat: the figure at half speed, coming apart"))
    return marks

def build(cu, n, t_ref=None, say=True, execution=True):
    """the piano from the visitor's refusal (t_ref) to the end: (n, 2).
    execution False: nothing from the moment he lies down to the machine's death (the recording of Prokofiev's
    Precipitato plays there: tools/soundtrack.py, PHASE2=mixed); the single notes before it and the teahouse, the
    stone and the boat after it are played as always"""
    sys.path.insert(0, HERE)
    import strings
    at = lambda sc, name, d, **kw: (lambda t: d if t is None else t)(cu.at(sc, name, **kw))
    t0 = cu.at("verdict", "tell He lies down on the Bed")
    t1 = at("verdict", "machine running", t0 + 8.0, after=t0)
    t2 = at("verdict", "machine breaking", t1 + 7.6)
    t3 = at("verdict", "machine dead", t2 + 10.5)
    t_tea = at("town", "stage teahouse", cu.start("town") + 13.0); t_boat = cu.start("boat")
    t_stone = at("town", "tell Underneath", t_tea + 16.0)
    p = Piano(n / SR)
    if t_ref is None: t_ref = strings.refusal(cu)
    t_time = at("verdict", "say Then the time has come", t_ref + 14.0); t_goes = at("verdict", "tell He goes to the Bed", t_time + 5.5)
    marks = gathering(p, t_ref, t_time, t_goes, t0) + (execute(p, t0, t1, t2, t3) if execution else []) + afterwards(p, t_tea, t_stone, t_boat, cu.end)
    mix = p.out[:n]
    # a small room round it (the strings' own)
    ir = strings.chamber(0.8); mono = mix.mean(axis=1); m = len(ir); size = 1 << 17; step = size - m + 1
    H = [np.fft.rfft(ir[:, c], size) for c in range(2)]; wet = np.zeros((n + m, 2), np.float32)
    for i in range(0, n, step):
        blk = mono[i:i + step]
        if not np.any(blk): continue
        X = np.fft.rfft(blk, size)
        for c in range(2):
            y = np.fft.irfft(X * H[c], size)[:len(blk) + m - 1]; wet[i:i + len(y), c] += y.astype(np.float32)
    mix = mix + 0.22 * wet[:n]
    # each stretch brought to its level; the last blow follows the loudest stretch's
    t = np.arange(n // 480 + 2) * 0.01; d = np.zeros(len(t)); have = np.zeros(len(t)); told = []; last = 0.0
    for a, b, level, what in marks:
        i0 = int(a * SR); i1 = min(n, int(b * SR))
        if isinstance(level, tuple) and i1 - i0 > SR // 2:      # single notes: set by how loud a note is, not by the average
            last = level[1] - 20.0 * math.log10(float(np.max(np.abs(mix[i0:i1]))) + 1e-9); level = None
        elif level is not None and i1 - i0 > SR // 2:
            last = level - 10.0 * math.log10(float(np.mean(mix[i0:i1].astype(np.float64) ** 2)) + 1e-12)
        k = (t >= a) & (t < b); d[k] = last; have[k] = 1.0
        told.append("   %d:%04.1f  %-52s %5.1f s%s" % (int(a // 60), a % 60, what, b - a, ("  at %5.1f dB" % level) if level is not None else ""))
    hold = 0.0
    for i in range(len(d)):
        if have[i] > 0: hold = d[i]
        else: d[i] = hold
    w = np.hanning(41); w /= w.sum(); d = np.convolve(np.pad(d, 20, mode="edge"), w, mode="valid")
    mix = mix * np.interp(np.arange(n) / 480.0, np.arange(len(d)), lin(d)).astype(np.float32)[:, None]
    i0 = int(t_ref * SR); mix[:i0] = 0.0
    hot = np.abs(mix); over = hot > 0.8                    # (its highest peaks rounded; under 0.8 nothing is touched)
    mix[over] = (np.sign(mix[over]) * (0.8 + 0.17 * np.tanh((hot[over] - 0.8) / 0.17))).astype(np.float32)
    if say:
        print("  the piano (%d notes); the strings are cut off at %d:%04.1f, he lies down at %d:%04.1f:" % (p.count, int(t_ref // 60), t_ref % 60, int(t0 // 60), t0 % 60))
        for line in told: print(line)
    return mix.astype(np.float32)


if __name__ == "__main__":
    import wave
    sys.path.insert(0, HERE)
    import make_score
    base = sys.argv[1] if len(sys.argv) > 1 else "video/penal_colony_showcase"
    cu = make_score.Cues(base + "_cues.txt")
    a = build(cu, int(cu.end * SR))
    out = sys.argv[2] if len(sys.argv) > 2 else base + "_piano.wav"
    with wave.open(out, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(a, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())
    print("  -> %s  (peak %.1f dB)" % (out, 20.0 * math.log10(float(np.max(np.abs(a))) + 1e-9)))
