#!/usr/bin/env python3
"""The showcase video's score and sound mix, laid out against the plot.

    python3 tools/make_score.py video/penal_colony_showcase

reads   NAME_cues.txt                 when each moment of the story falls in the joined video (tools/make_video.sh join)
        NAME_voice.wav / _world.wav / _air.wav     the game's own sound in three parts, as long as the video
writes  NAME_score.wav                the music alone
        NAME_mix.wav                  voice + the game's sounds at levels that follow the story + the music, dipped
                                      under the voice

Nothing here is recorded music: every note is made below (a soft piano of decaying partials, sustained tones, a low
pulse, a room made of decaying noise), so the video carries no licence but its own. MUSIC=file.wav puts a recording
in the score's place instead (it still dips under the voice and falls silent where the story does).

What follows the plot, in one place (see score() and levels()):
  the theme        a slow piano melody in D minor: the arrival; alone after "You are free."; the walk away; the boat
  the ground       a low D and A under the valley scenes, darker (a semitone rubbing) once the sentence is read
  the old days     for the Officer's memory of the crowds the ground turns warm, D major, and cold again when it ends;
                   the same chord comes back, very faintly, over the old Commandant's stone
  the clock        a slow low pulse through the preparation, a little faster with each job done; it stops for the
                   strap that tears, and for good when the Harrow settles
  the glint        two high notes for each thing hidden in the game (J. K., the slip for K., the apple, Odradek, the
                   castle in the drawings)
  the machine      silence when he says the time has come; one thin high tone while it runs; a rumble and a racing
                   pulse while it comes apart; one blow, then nothing, for "The machine is still."
  the game's own sounds are kept low under all this, and brought up where they are the story: the chain, the Bed
  waking, the cogs turning, the machine falling apart, the sea at the pier.
"""
import math, os, subprocess, sys, wave
import numpy as np

SR = 48000
RNG = np.random.default_rng(1914)
TAU = 2.0 * math.pi
PIANO = 0.10            # the piano's level against the rest (a note of loudness 0.5 peaks near -26 dB)
TONE = 0.75             # and the sustained tones'


# ------------------------------------------------------------------------------------------------ cues

class Cues:
    def __init__(self, path):
        self.rows = []          # (seconds, scene, what)
        self.scenes = {}        # scene -> [start, end]
        self.order = []
        self.end = 0.0
        for line in open(path, encoding="utf-8"):
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 3: continue
            t = float(parts[0]); sc = parts[1]; what = parts[2]
            if what == "end": self.end = t; continue
            if what == "scene":
                if self.order: self.scenes[self.order[-1]][1] = t
                self.scenes[sc] = [t, t]; self.order.append(sc); continue
            self.rows.append((t, sc, what))
        if self.order: self.scenes[self.order[-1]][1] = self.end

    def has(self, scene): return scene in self.scenes
    def start(self, scene): return self.scenes[scene][0]
    def stop(self, scene): return self.scenes[scene][1]

    def line_end(self, scene, t):
        """when the line that began at t has been spoken: the next thing said (or the talk ending), less the short
        pause the film leaves after a line"""
        for tt, sc, what in self.rows:
            if sc == scene and tt > t + 0.3 and (what.startswith("say ") or what.startswith("tell ") or what == "talk false"):
                return tt - 0.45
        return t + 3.0

    def at(self, scene, prefix, nth=0, after=None):
        """when the nth cue of this scene that begins with these words falls (None if there is none)"""
        k = 0
        for t, sc, what in self.rows:
            if sc != scene or not what.startswith(prefix): continue
            if after is not None and t < after: continue
            if k == nth: return t
            k += 1
        return None


# ------------------------------------------------------------------------------------------------ files

def read_wav(path, n=None):
    with wave.open(path, "rb") as w:
        assert w.getframerate() == SR and w.getsampwidth() == 2, path
        ch = w.getnchannels()
        a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float32) / 32768.0
    a = a.reshape(-1, ch)
    if ch == 1: a = np.repeat(a, 2, axis=1)
    if n is not None:
        if len(a) < n: a = np.concatenate([a, np.zeros((n - len(a), 2), np.float32)])
        a = a[:n]
    return a

def write_wav(path, a):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(a, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())

def db(x): return 20.0 * math.log10(max(x, 1e-9))
def lin(d): return 10.0 ** (d / 20.0)


# ------------------------------------------------------------------------------------------------ sounds

def fade(n, n_in, n_out):
    e = np.ones(n, np.float32)
    a = min(n_in, n); b = min(n_out, n)
    if a > 0: e[:a] *= (0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, a))).astype(np.float32)
    if b > 0: e[n - b:] *= (0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, b))).astype(np.float32)
    return e

def hz(midi): return 440.0 * 2.0 ** ((midi - 69) / 12.0)

def piano(midi, dur=7.0, soft=1.0):
    """one note of a felted piano: partials a little sharp of the harmonics, the high ones weak and soon gone, two
    strings a hair apart. Peak 1.
    The note must start without a click: it rises over a hundredth of a second (three hundredths for the lowest
    notes), there is no noise at its start, and a low note has no partials above about 1.4 kHz. An earlier version
    added a breath of "hammer" noise; on the bass notes, whose own tone small speakers barely give, that noise was
    all that was heard: a click every bar. Giving the bass notes bright partials instead did the same (they die in
    a tenth of a second, so they too are only heard as a tick)."""
    f = hz(midi)
    n = int(dur * SR); t = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, np.float64)
    ring = 3.6 * (220.0 / f) ** 0.4                    # low notes ring longer
    top = 1400.0 + 3800.0 * min(1.0, max(0.0, (midi - 45) / 27.0))   # how high its partials go: dull below, clearer above
    for k in range(1, 40):
        fk = f * k * math.sqrt(1.0 + 0.00035 * k * k)
        if fk > top: break
        # (a low string sounds mostly in its overtones, a high one mostly in its fundamental: without this the bass
        # notes vanish on small speakers)
        a = 1.0 / k ** (1.0 + 0.9 * min(1.0, max(0.0, (midi - 36) / 36.0)) + 0.5 * soft)
        tau = ring / k ** 0.75
        env = 0.55 * np.exp(-t / (tau * 0.22)) + 0.45 * np.exp(-t / tau)
        p1 = RNG.uniform(0, TAU); p2 = RNG.uniform(0, TAU)
        out += a * env * (np.sin(TAU * fk * t + p1) + 0.3 * np.sin(TAU * fk * 1.0004 * t + p2))   # (the second string: a slow, slight beat)
    att = int((0.012 + 0.018 * min(1.0, max(0.0, (64 - midi) / 30.0))) * SR)   # 12 ms, up to 30 ms for the lowest notes
    out[:att] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, att))
    rel = int(0.5 * SR)
    out[n - rel:] *= np.linspace(1.0, 0.0, rel)
    return (out / np.max(np.abs(out))).astype(np.float32)

def thump():
    """the clock: a low, round beat (a D an octave above its thud, so that it is still there on small speakers).
    It is a beat, not a tick: it swells in over a hundredth of a second and has nothing sharp in it. Peak about 1."""
    n = int(0.7 * SR); t = np.arange(n, dtype=np.float64) / SR
    f = 44.0 + 34.0 * np.exp(-t / 0.035)
    low = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / 0.17)
    body = 0.28 * np.sin(TAU * 146.83 * t) * np.exp(-t / 0.10)
    out = low + body
    a = int(0.010 * SR)
    out[:a] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, a))
    return out.astype(np.float32)

def blow():
    """one heavy blow: for the hour that begins, and for the spike"""
    n = int(4.0 * SR); t = np.arange(n, dtype=np.float64) / SR
    f = 37.0 + 30.0 * np.exp(-t / 0.06)
    low = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / 0.9)
    body = 0.5 * np.sin(TAU * 73.4 * t) * np.exp(-t / 0.5) + 0.25 * np.sin(TAU * 146.8 * t + 1.0) * np.exp(-t / 0.3)
    thud = band_noise(n, 60.0, 500.0) * np.exp(-t / 0.12) * 0.8
    out = low + body + thud
    out[:48] *= np.linspace(0.0, 1.0, 48)
    return (out / np.max(np.abs(out))).astype(np.float32)

def band_noise(n, lo, hi, seed=None):
    """noise between two frequencies, with soft edges. RMS about 1."""
    r = np.random.default_rng(seed) if seed is not None else RNG
    spec = np.fft.rfft(r.standard_normal(n).astype(np.float32))
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    shape = 1.0 / (1.0 + (lo / np.maximum(fr, 1e-3)) ** 6) / (1.0 + (fr / hi) ** 6)
    out = np.fft.irfft(spec * shape, n)
    return (out / max(np.sqrt(np.mean(out ** 2)), 1e-9)).astype(np.float32)

def room(seconds=3.4):
    """a large bare room, as two channels of decaying noise: bright at first, dark in its tail"""
    n = int(seconds * 1.25 * SR); t = np.arange(n, dtype=np.float64) / SR
    ir = np.zeros((n, 2), np.float32)
    pre = int(0.022 * SR)
    for c in range(2):
        bright = band_noise(n, 300.0, 6000.0) * np.exp(-6.91 * t / (seconds * 0.4))
        dark = band_noise(n, 90.0, 1600.0) * np.exp(-6.91 * t / seconds)
        x = (0.6 * bright + 1.0 * dark)
        x[:pre] = 0.0
        x[pre:pre + 240] *= np.linspace(0.0, 1.0, 240)
        ir[:, c] = x
    # (unit energy would make the room as loud as the note for a held tone inside its band: half that)
    ir *= 0.5 / math.sqrt(float(np.sum(ir[:, 0] ** 2)))
    return ir

def convolve(x, ir):
    """x (mono) through ir (n, 2): overlap-add, a block at a time"""
    m = len(ir)
    size = 1 << int(math.ceil(math.log2(m * 2.5)))
    step = size - m + 1
    out = np.zeros((len(x) + m, 2), np.float32)
    H = [np.fft.rfft(ir[:, c], size) for c in range(2)]
    for i in range(0, len(x), step):
        blk = x[i:i + step]
        if not np.any(blk): continue
        X = np.fft.rfft(blk, size)
        for c in range(2):
            y = np.fft.irfft(X * H[c], size)[:len(blk) + m - 1]
            out[i:i + len(y), c] += y.astype(np.float32)
    return out[:len(x)]


class Track:
    """the score as it is built: what is heard directly, and what is sent to the room"""
    def __init__(self, seconds):
        self.n = int(seconds * SR)
        self.dry = np.zeros((self.n, 2), np.float32)
        self.send = np.zeros(self.n, np.float32)

    def add(self, t, sig, gain=1.0, pan=0.0, wet=0.0):
        i = int(round(t * SR))
        if i < 0: sig = sig[-i:]; i = 0
        j = min(self.n, i + len(sig))
        if j <= i: return
        sig = sig[:j - i]
        self.dry[i:j, 0] += sig * (gain * math.cos((pan + 1.0) * math.pi / 4.0) * 1.414)
        self.dry[i:j, 1] += sig * (gain * math.sin((pan + 1.0) * math.pi / 4.0) * 1.414)
        if wet: self.send[i:j] += sig * (gain * wet)

    def note(self, t, midi, vel=0.5, dur=7.0, wet=0.55):
        pan = max(-0.3, min(0.3, (midi - 60) / 70.0))
        self.add(t, piano(midi, dur, soft=1.0 - 0.5 * vel), vel * PIANO, pan, wet)

    def tone(self, points, notes, wet=0.2, harm=((1, 1.0), (2, 0.5), (3, 0.24), (4, 0.11)), breath=0.32, glide=None):
        """sustained tones. points: [(seconds, level)], straight lines between them; notes: [(hz, amp)].
        Each has a partner a fraction of a hertz away (a slow beat), and a third voice that sits to one side.
        glide: (t0, t1, ratio) bends every pitch by that ratio between those times."""
        t0 = points[0][0]; t1 = points[-1][0]
        i0 = max(0, int(t0 * SR)); i1 = min(self.n, int(t1 * SR))
        px = np.array([p[0] for p in points]); py = np.array([p[1] for p in points])
        voices = []
        for f, a in notes:
            for h, ha in harm:
                if f * h > 5000.0: continue
                voices.append((f * h, a * ha, 0.09 + 0.07 * RNG.random(), 0.04 + 0.05 * RNG.random(),
                               RNG.uniform(0, TAU, 4)))
        CH = SR * 20
        phase_off = 0.0
        for c0 in range(i0, i1, CH):
            c1 = min(i1, c0 + CH)
            t = np.arange(c0, c1, dtype=np.float64) / SR
            env = np.interp(t, px, py)
            if glide:
                g0, g1, ratio = glide
                k = np.clip((t - g0) / max(g1 - g0, 1e-6), 0.0, 1.0)
                bend = ratio ** k
                # phase is the running sum of the bend, so the pitch moves without a jump
                ph = phase_off + np.cumsum(bend) / SR
                phase_off = ph[-1]
            else:
                ph = t
            mid = np.zeros(len(t)); side = np.zeros(len(t))
            for f, a, det, lf, p in voices:
                am = 1.0 + breath * np.sin(TAU * lf * t + p[3])
                mid += a * am * (np.sin(TAU * f * ph + p[0]) + 0.5 * np.sin(TAU * (f + det) * ph + p[1]))
                side += a * 0.3 * np.sin(TAU * (f - det) * ph + p[2])
            mid *= env * TONE; side *= env * TONE
            self.dry[c0:c1, 0] += (mid + side).astype(np.float32)
            self.dry[c0:c1, 1] += (mid - side).astype(np.float32)
            if wet: self.send[c0:c1] += (mid * wet).astype(np.float32)

    def render(self):
        wet = convolve(self.send, room())
        return self.dry + wet


# ------------------------------------------------------------------------------------------------ the theme
# (beat, note, loudness, beats it is held). D minor; the E flat of the seventh bar is the one strange step in it.
D1, D2, EB2, G2, A2, BB1, BB2 = 26, 38, 39, 43, 45, 34, 46
E3, F3, G3, A3, BB3 = 52, 53, 55, 57, 58
CS4, D4, EB4, E4, F4, G4, A4, BB4, C5, D5 = 61, 62, 63, 64, 65, 67, 69, 70, 72, 74
A5, D6, E6 = 81, 86, 88

BARS = [
    # the question
    [(0, D2, .50, 4), (1, A4, .52, 3), (2, F3, .22, 2), (2, A3, .22, 2)],
    [(0, D2, .45, 4), (0, BB4, .50, 1), (1, A4, .46, 1), (2, F4, .52, 2), (2, F3, .20, 2), (2, A3, .20, 2)],
    [(0, BB1, .48, 4), (0, D4, .50, 2), (2, E4, .44, 1), (3, F4, .48, 1), (2, F3, .20, 2), (2, BB3, .20, 2)],
    [(0, A2, .48, 4), (0, E4, .52, 4), (2, E3, .20, 2), (2, A3, .22, 2), (2, CS4, .22, 2)],
    # the answer
    [(0, D2, .50, 4), (1, A4, .50, 1), (2, D5, .56, 2), (2, F3, .20, 2), (2, A3, .20, 2)],
    [(0, G2, .46, 4), (0, C5, .50, 1), (1, BB4, .46, 1), (2, A4, .50, 2), (2, G3, .20, 2), (2, BB3, .20, 2)],
    [(0, EB2, .48, 4), (0, G4, .50, 2), (2, F4, .44, 1), (3, EB4, .46, 1), (2, G3, .20, 2), (2, BB3, .20, 2)],
    [(0, D2, .50, 4), (0, D4, .54, 4), (2, F3, .18, 2), (2, A3, .20, 2)],
]

def theme(tr, t0, bars, beat=1.25, loud=1.0, until=None, up=0, bass=True, wet=0.55):
    """plays these bars of the theme from t0; returns when it ends. Notes that would begin after `until` are left out."""
    t = t0
    for b in bars:
        for at, midi, vel, held in BARS[b]:
            if not bass and midi < 50: continue
            tt = t + at * beat
            if until is not None and tt > until: continue
            # a player's hand is not a clock: a few hundredths either way, and the melody a touch behind the bass
            tt += RNG.uniform(-0.012, 0.012) + (0.018 if midi >= 60 else 0.0)
            tr.note(tt, midi + (up if midi >= 50 else 0), vel * loud, dur=max(3.0, held * beat + 4.5), wet=wet)
        t += 4 * beat
    return t

def glint(tr, t, three=False, down=False):
    """two high notes (three for Odradek): something hidden has been found"""
    ns = [A5, D6, E6] if three else ([D6, A5] if down else [A5, D6])
    for i, m in enumerate(ns):
        tr.note(t + 0.26 * i, m, 0.26, dur=4.5, wet=0.9)


# ------------------------------------------------------------------------------------------------ the score

def score(cu, voice_end):
    tr = Track(cu.end)
    K = thump(); B = blow()
    quiet = []                      # [t0, t1]: stretches where the music is silent whatever else is written

    def cue(scene, prefix, fallback=None, **kw):
        t = cu.at(scene, prefix, **kw) if cu.has(scene) else None
        if t is None and fallback is not None and cu.has(scene):
            print("  (no cue '%s' in %s: placed by guess)" % (prefix, scene))
            t = cu.start(scene) + fallback * (cu.stop(scene) - cu.start(scene))
        return t

    D, A = 73.42, 110.0
    ground = [(D, 0.5), (A, 0.34), (D * 2, 0.26)]

    # ---- arrival: the theme over the title and the walk down, and on under the Officer's first words
    if cu.has("open"):
        o = cu.start("open")
        t = theme(tr, o + 1.2, [0, 1, 2, 3], loud=1.25)
        t = theme(tr, t, [4, 5, 6, 7], loud=0.9)
        # then only the left hand, until you are sitting
        while t < cu.stop("open") - 6.0:
            tr.note(t, D2, 0.34, wet=0.5); tr.note(t + 2.5, A2, 0.24, wet=0.5)
            t += 5.0

    # ---- the ground: from the first scene to "Then the time has come."
    first = cu.start(cu.order[0])
    t_sentence = cue("tour", "say The sentence, for this man", 0.35)
    t_draw = cue("tour", "drawings true", 0.8)
    t_vis0 = cue("prep", "vision true", 0.55)
    t_vis1 = cue("prep", "vision false", 0.75)
    t_guilt = cue("prep", "say Had I questioned him first", 0.3)
    t_time = cue("verdict", "say Then the time has come", 0.15)
    g_end = (t_time + 0.4) if t_time is not None else cu.end
    pts = [(first + 0.5, 0.0), (first + 6.0, 0.068)]
    if t_vis0 is not None and t_vis1 is not None:
        pts += [(t_vis0 - 0.5, 0.068), (t_vis0 + 2.5, 0.016), (t_vis1 - 0.5, 0.016), (t_vis1 + 3.0, 0.050)]
    if cu.has("straps"): pts += [(cu.start("straps"), 0.040)]
    if cu.has("steer"): pts += [(cu.stop("steer") - 2.0, 0.046)]
    if cu.has("verdict"): pts += [(cu.start("verdict") + 1.0, 0.040)]
    pts += [(g_end - 1.6, 0.034), (g_end, 0.0)]
    pts.sort()
    tr.tone(pts, ground, wet=0.25)

    # ---- the sentence is read: a semitone starts to rub against the ground, and stays until the old days
    if t_sentence is not None:
        e0 = t_sentence + 2.0
        e1 = (t_vis0 - 1.0) if t_vis0 is not None else cu.stop("tour")
        mid = [(e0, 0.0), (e0 + 6.0, 0.011)]
        if t_draw is not None: mid += [(t_draw, 0.011), (t_draw + 3.0, 0.004), (cu.stop("tour") + 2.0, 0.004), (cu.stop("tour") + 8.0, 0.010)]
        mid += [(e1 - 2.5, 0.010), (e1, 0.0)]
        tr.tone(sorted(mid), [(155.56, 1.0), (77.78, 0.5)], wet=0.3, harm=((1, 1.0), (2, 0.2)))
    # the castle in the drawings
    if t_draw is not None:
        tr.note(t_draw + 1.0, D5, 0.42, wet=0.8); tr.note(t_draw + 2.6, A4, 0.38, wet=0.8); tr.note(t_draw + 4.2, BB4, 0.42, wet=0.8)
        glint(tr, t_draw + 7.6)

    # ---- "Guilt is never to be doubted.": the floor drops an octave under the end of the line
    if t_guilt is not None:
        g = cu.line_end("prep", t_guilt) - 2.2
        tr.tone([(g, 0.0), (g + 2.5, 0.036), (g + 5.0, 0.022), (g + 9.0, 0.0)], [(36.71, 1.0), (D, 0.5)], wet=0.3, harm=((1, 1.0), (2, 0.4), (3, 0.2)))
        tr.note(g + 2.4, D1, 0.5, dur=8.0); tr.note(g + 2.4, D2, 0.4, dur=8.0)

    # ---- the old days: warm, D major, while the crowd stands on the slopes
    def warm(t0, t1, level):
        tr.tone([(t0, 0.0), (t0 + 2.6, level), (t1 - 0.4, level), (t1 + 3.2, 0.0)],
                [(146.83, 0.8), (185.0, 0.6), (220.0, 0.7), (293.66, 0.45), (440.0, 0.16)], wet=0.5, breath=0.12)
    if t_vis0 is not None and t_vis1 is not None:
        warm(t_vis0 + 0.2, t_vis1, 0.050)
        tr.note(t_vis0 + 2.8, 66, 0.30, wet=0.8); tr.note(t_vis0 + 4.3, A4, 0.30, wet=0.8); tr.note(t_vis0 + 5.8, D5, 0.34, wet=0.8)

    # ---- the clock: through the preparation, a little faster and nearer with each job; it stops for the strap
    t_tear = cue("straps", "tear", 0.45)
    t_torn_end = None
    if t_tear is not None:
        t_torn = cu.at("straps", "say Torn", after=t_tear)
        t_torn_end = cu.line_end("straps", t_torn) + 0.6 if t_torn is not None else t_tear + 6.0
        quiet.append([t_tear - 1.3, t_tear + 1.5])              # (the tearing lasts 1.35 s: creak, tear, crack, the end dropping)
    t_work0 = cue("prep", "say You see what I must work with", 0.85)
    t_settle = cue("steer", "tell The Harrow settles", 0.6)
    t_begins = cue("steer", "say Twelve hours", 0.7)
    if t_work0 is not None and t_settle is not None:
        t0 = cu.line_end("prep", t_work0) + 0.5; t1 = t_settle - 0.3
        t = t0
        while t < t1:
            k = (t - t0) / (t1 - t0)
            if not (t_tear is not None and t_tear - 1.4 < t < (t_torn_end or t_tear)):
                level = 0.045 + 0.05 * k
                tr.add(t, K, level, 0.0, 0.12)
                if k > 0.55: tr.add(t + (60.0 / (50.0 + 20.0 * k)) * 0.5, K, level * 0.35, 0.0, 0.12)   # (the off-beat joins late)
            t += 60.0 / (50.0 + 20.0 * k)                      # 50 beats a minute, rising to 70
    if t_tear is not None:
        tr.note(t_tear + 1.5, D2, 0.42, dur=8.0, wet=0.7)       # after the tear, one low note in the silence
    # things hidden in the game
    for sc, name, three in [("straps", "jk", False), ("battery", "slip", False), ("gears", "apple", False), ("gears", "odradek", True)]:
        t = cu.at(sc, name) if cu.has(sc) else None
        if t is not None: glint(tr, t + 0.9, three=three)
    # each job done: the ground gains a voice
    for sc, name, note in [("straps", "chained", 220.0), ("battery", "awake", 146.83), ("gears", "turns", 293.66)]:
        t = cu.at(sc, name) if cu.has(sc) else None
        if t is not None and t_settle is not None:
            tr.tone([(t, 0.0), (t + 3.0, 0.011), (t_settle - 1.0, 0.013), (t_settle + 0.6, 0.0)], [(note, 1.0)], wet=0.35)
            tr.note(t + 0.3, D2, 0.36, dur=7.0)
    # the Harrow settles: everything holds its breath; then the hour begins
    if t_settle is not None and t_begins is not None:
        tb = cu.line_end("steer", t_begins) + 0.2
        quiet.append([t_settle + 0.6, tb - 0.3])
        tr.add(tb, B, 0.30, 0.0, 0.5)
        tr.tone([(tb, 0.0), (tb + 0.3, 0.036), (tb + 6.0, 0.022)] + ([(cu.start("verdict") + 1.0, 0.0)] if cu.has("verdict") else [(tb + 9.0, 0.0)]),
                [(36.71, 1.0), (D, 0.6), (A, 0.3)], wet=0.3, harm=((1, 1.0), (2, 0.4), (3, 0.2)))

    # ---- the verdict
    if cu.has("verdict"):
        v0 = cu.start("verdict"); v1 = cu.stop("verdict")
        t_free = cue("verdict", "say You are free", 0.22)
        # (the machine is already running, on the condemned man, when the scene opens: the run that matters is the
        # one after he is freed)
        t_run = cue("verdict", "machine running", 0.55, after=t_free)
        t_break = cue("verdict", "machine breaking", 0.68)
        t_dead = cue("verdict", "machine dead", 0.82)
        t_face = cue("verdict", "tell The Officer", 0.9)
        # "Then the time has come.": nothing at all, until he has set the man free
        t_freed = min(voice_end(t_free + 0.3), cu.line_end("verdict", t_free)) if t_free is not None else None
        if t_time is not None and t_free is not None: quiet.append([t_time + 0.5, t_freed + 0.3])
        # the theme alone, slowly, while he takes off his jacket and lies down
        if t_free is not None and t_run is not None:
            theme(tr, t_freed + 0.9, [0, 1, 2, 3, 4, 5], beat=1.45, loud=1.3, until=t_run - 1.0, wet=0.7)
        # it runs in silence: one thin high tone, and nothing under it
        if t_run is not None and t_break is not None and t_dead is not None:
            tr.tone([(t_run + 0.5, 0.0), (t_run + 4.0, 0.013), (t_break, 0.016), (t_dead - 0.25, 0.030), (t_dead, 0.0)],
                    [(880.0, 1.0), (1318.5, 0.35)], wet=0.6, harm=((1, 1.0),), breath=0.1, glide=(t_break, t_dead, 0.944))
            # it comes apart: a rumble from below and the clock racing
            n = int((t_dead - t_break) * SR)
            if n > SR:
                x = np.linspace(0.0, 1.0, n)
                r = band_noise(n, 35.0, 190.0) * (x ** 1.6) * 0.06 + band_noise(n, 300.0, 900.0) * (x ** 2.2) * 0.009
                r[n - 480:] *= np.linspace(1.0, 0.0, 480)
                tr.add(t_break, r.astype(np.float32), 1.0, 0.0, 0.2)
                t = t_break + 0.4
                while t < t_dead - 0.15:
                    k = (t - t_break) / (t_dead - t_break)
                    tr.add(t, K, 0.05 + 0.08 * k, 0.0, 0.1)
                    t += 60.0 / (76.0 + 64.0 * k)
            tr.add(t_dead, B, 0.34, 0.0, 0.55)                  # the spike
            quiet.append([t_dead + 3.4, (t_face + 0.4) if t_face is not None else t_dead + 9.0])
        # his face: one low chord, left to die away
        if t_face is not None:
            tc = min(t_face + 1.4, v1 - 4.0)
            for m, v in [(D2, 0.44), (A2, 0.32), (F3, 0.28), (D4, 0.22)]: tr.note(tc + RNG.uniform(0, 0.03), m, v, dur=9.0, wet=0.7)

    # ---- leaving: the answer half of the theme, and a hollow fifth under the walk
    if cu.has("town"):
        w0 = cu.start("town"); w1 = cu.stop("town")
        t_tea = cue("town", "stage teahouse", 0.3)
        t_stone = cue("town", "stone true", 0.8)
        theme(tr, w0 + 1.0, [4, 5, 6, 7], beat=1.3, loud=1.0, until=(t_tea - 1.0) if t_tea is not None else w0 + 12.0)
        tr.tone([(w0 + 0.5, 0.0), (w0 + 4.0, 0.024), (w1 - 3.0, 0.020), (w1 + 1.5, 0.014)], [(D, 0.5), (A, 0.4), (164.81, 0.14)], wet=0.3)
        # the stone under the table: the old days' chord again, from very far off
        if t_stone is not None:
            glint(tr, t_stone + 0.8, down=True)
            warm(t_stone + 1.6, w1 - 2.2, 0.010)
            tr.note(t_stone + 3.2, D4, 0.24, wet=0.9); tr.note(t_stone + 5.0, 66, 0.22, wet=0.9)

    # ---- the boat
    if cu.has("boat"):
        b0 = cu.start("boat"); b1 = cu.stop("boat")
        t_steps = cue("boat", "tell Footsteps on the boards", 0.4)
        t_rope = cue("boat", "tell You lift it", 0.55)
        t_end = cue("boat", "ended true", 0.62)
        tr.tone([(b0 - 1.5, 0.014), (b0 + 3.0, 0.026), (b1 - 6.0, 0.026), (b1 - 0.4, 0.0)], ground, wet=0.3)
        theme(tr, b0 + 1.2, [0, 1], beat=1.25, loud=1.0, until=(t_steps - 0.5) if t_steps is not None else b0 + 11.0)   # down the pier
        # they come running down the pier: the clock again, quick; the rope stops it
        if t_steps is not None and t_rope is not None:
            t = t_steps + 1.0
            while t < t_rope + 0.6:
                tr.add(t, K, 0.08, 0.0, 0.12); t += 60.0 / 104.0
            tr.note(t_rope + 1.2, D2, 0.40, dur=8.0, wet=0.7); tr.note(t_rope + 1.2, EB2 + 12, 0.24, dur=8.0, wet=0.7)
        # rowed away: the close of the theme, paced so that its last D falls a few seconds before the end and rings
        # under the title
        if t_end is not None:
            beat = max(1.0, min(1.5, (b1 - t_end - 4.6) / 4.0))
            theme(tr, t_end + 0.6, [6, 7], beat=beat, loud=1.3)
            tl = t_end + 0.6 + 4 * beat
            for m, v in [(D1, 0.40), (A2, 0.22), (A3, 0.18)]: tr.note(tl + 0.02, m, v, dur=10.0, wet=0.8)

    out = tr.render()
    # the silences
    g = np.ones(tr.n, np.float32)
    for q0, q1 in quiet:
        i0 = max(0, int(q0 * SR)); i1 = min(tr.n, int(q1 * SR))
        if i1 <= i0: continue
        g[i0:i1] = 0.0
        a = int(0.5 * SR); b = int(0.25 * SR)
        j0 = max(0, i0 - a); g[j0:i0] = np.minimum(g[j0:i0], np.linspace(1.0, 0.0, i0 - j0))
        j1 = min(tr.n, i1 + b); g[i1:j1] = np.minimum(g[i1:j1], np.linspace(0.0, 1.0, j1 - i1))
    out *= g[:, None]
    # in and out with the video
    e = fade(tr.n, int(0.3 * SR), int(1.2 * SR))
    return out * e[:, None], quiet


# ------------------------------------------------------------------------------------------------ the levels

HOP = 480   # 10 ms

def loudness_track(a):
    """the level of a sound every 10 ms (RMS of both channels together)"""
    n = len(a) // HOP
    x = a[:n * HOP].reshape(n, HOP, 2)
    return np.sqrt(np.mean(x.astype(np.float64) ** 2, axis=(1, 2)))

def curve(points, n, default):
    """(seconds, dB) points to a gain for every sample, straight lines in dB between them"""
    points = sorted(points)
    px = np.array([p[0] for p in points]); py = np.array([p[1] for p in points])
    t = np.arange(n // HOP + 2) * (HOP / SR)
    d = np.interp(t, px, py, left=default, right=default)
    return np.interp(np.arange(n) / HOP, np.arange(len(d)), 10.0 ** (d / 20.0)).astype(np.float32)

def levels(cu, n, sonata=False, t_ref=None):
    """how loud the game's own sounds are, moment by moment: (world points, air points), in dB.
    sonata: a piano plays while the machine comes apart, and the machine's own noise stays behind it
    t_ref: when the visitor refuses and the strings are cut off (None: the built score, which has no such cut)"""
    W = -7.5; A = -15.0
    world = []; air = []
    def up(pts, t0, t1, d, base, ramp=0.5):
        if t0 is None or t1 is None: return
        pts += [(t0 - ramp, base), (t0, d), (t1, d), (t1 + ramp * 2, base)]
    g = lambda sc, name, **kw: cu.at(sc, name, **kw) if cu.has(sc) else None
    # the valley itself is heard as you come down into it
    if cu.has("open"):
        o = cu.start("open"); s0 = g("open", "say ") or o + 20.0
        air += [(o, -3.0), (s0 - 3.0, -3.0), (s0 + 2.0, A)]
        world += [(o, -3.0), (s0 - 2.0, -3.0), (s0 + 1.0, W)]                 # (your own steps down the path)
    # the chain, the Bed waking, the cogs
    # (not the strap that tears: the game's sound for it is its squeak, a 2 kHz chirp, and a chirp brought up to full
    # is a beep. The game's timed squeak, every 5.5 s until the cog is mended, is not in the recording at all.)
    t = g("straps", "tear");      up(world, t - 0.3 if t else None, t + 1.5 if t else None, -2.0, W, 0.2)   # (the strap's own tearing sound now)
    t = g("straps", "chained");   up(world, t - 6.0 if t else None, t + 1.0 if t else None, -3.0, W)
    t = g("battery", "awake");    up(world, t - 1.0 if t else None, t + 5.0 if t else None, -1.0, W)
    t = g("gears", "turns");      up(world, t - 3.0 if t else None, t + 5.0 if t else None, -2.0, W)
    t = g("steer", "tell The Harrow settles"); up(world, t - 0.5 if t else None, t + 3.0 if t else None, -3.0, W)
    v0 = g("prep", "vision true"); v1 = g("prep", "vision false")
    up(world, v0, v1, -2.0, W)                                    # (the fanfare of the old days is the game's own)
    # the machine running in silence, then coming apart; then nothing
    if cu.has("verdict"):
        r = g("verdict", "machine running", after=g("verdict", "say You are free") or 0.0)
        b = g("verdict", "machine breaking"); d = g("verdict", "machine dead")
        if r is not None and b is not None: air += [(r - 1.0, A), (r + 2.0, -26.0), (b, -26.0)]
        if b is not None and d is not None:
            up_to = -3.0 if sonata else 2.0
            world += [(b - 1.0, W), (b + 0.5, up_to), (d + 2.5, up_to), (d + 5.0, W)]
            if t_ref is None: air += [(d + 6.0, -26.0), (cu.stop("verdict"), -20.0)]
            else:
                # Where the music is silent the valley is still there (the user: "there should be some minimal sound
                # in the valley"). Measured, the wind and insects lay at -46 dB in the silence after the refusal and
                # at -56 to -63 dB for the nine seconds after the machine's death: dead air. They are brought up to
                # about -40 dB there (faint: the voice is at -18; the walk up the path that follows is at -38), so that
                # silence is the valley's and not the film's.
                air += [(d + 1.0, -26.0), (d + 3.5, -4.0), (cu.stop("verdict"), -4.0)]
        if t_ref is not None and r is not None:
            goes = g("verdict", "tell He goes to the Bed") or (r - 30.0)
            air += [(t_ref - 0.3, A), (t_ref + 0.5, -7.5), (goes - 1.0, -7.5), (goes + 2.0, A)]
    # up the path the wind is company; in the teahouse the room; at the pier the sea
    if cu.has("town"):
        w = cu.start("town"); tea = g("town", "stage teahouse") or w + 12.0; st = g("town", "stone true")
        air += [(w, -11.0), (tea - 1.0, -11.0), (tea + 1.0, -14.0)]
        if st is not None: air += [(st, -14.0), (st + 2.0, -20.0)]
    if cu.has("boat"):
        b = cu.start("boat"); e = g("boat", "ended true")
        air += [(b, -7.0), ((e or cu.stop("boat") - 12.0), -7.0), ((e or cu.stop("boat") - 12.0) + 5.0, -12.0)]
        world += [(b, -4.0), (cu.stop("boat"), -4.0)]
    return curve(world, n, W), curve(air, n, A)

def lowpass(a, cutoff, width=800.0):
    """a (n, 2) with everything above the cutoff taken out (overlapping blocks, no shift in time)"""
    N = 65536; hop = N // 2
    win = np.sin(np.pi * (np.arange(N) + 0.5) / N).astype(np.float32)          # (its square, overlapped by half, sums to 1)
    fr = np.fft.rfftfreq(N, 1.0 / SR)
    shape = (0.5 + 0.5 * np.cos(np.pi * np.clip((fr - cutoff) / width, 0.0, 1.0))).astype(np.float32)
    out = np.zeros((len(a) + N + hop, 2), np.float32)
    src = np.concatenate([np.zeros((hop, 2), np.float32), a, np.zeros((N, 2), np.float32)])
    for i in range(0, len(a) + hop, hop):
        for c in range(2):
            out[i:i + N, c] += np.fft.irfft(np.fft.rfft(src[i:i + N, c] * win) * shape, N).astype(np.float32) * win
    return out[hop:hop + len(a)]

def dip(voice, n, depth=-9.0):
    """the music's gain under the voice: down within a fifth of a second of a word, back up over a second after"""
    lv = loudness_track(voice)
    talk = (lv > lin(-46.0)).astype(np.float64)
    k_hold = np.ones(70); talk = np.minimum(1.0, np.convolve(talk, k_hold, mode="same"))        # words run together
    lead = np.concatenate([talk[15:], np.zeros(15)])                                            # a little before each word
    talk = np.maximum(talk, lead)
    w = np.hanning(61); w /= w.sum()
    talk = np.convolve(talk, w, mode="same")
    g = 10.0 ** (depth * talk / 20.0)
    return np.interp(np.arange(n) / HOP, np.arange(len(g)), g).astype(np.float32), lv


def hum_in(world, cu):
    """The apparatus is heard coming nearer as you walk down into the valley (the user: "initially make the sound
    from the apparatus increase as the main character walks more into the valley"). The game already places its hum
    at the machine, but as recorded it rises only 5 dB over the whole walk (measured: -36 to -31 dB, almost all of
    it at 55, 82.5 and 110 Hz). Here everything under 350 Hz in the game's own sounds, which on the way down is that
    hum and nothing else, is taken from 16 dB down at the top of the path to 8 dB up at the machine, and let back to
    where it was as the Officer begins to speak; what lies above (your steps) is left alone. The hum is very low:
    it is felt on headphones or speakers with some bass, and hardly at all on a laptop's."""
    if not cu.has("open"): return
    o = cu.start("open"); s0 = cu.at("open", "say ") or o + 20.0
    i0 = int(o * SR); i1 = min(len(world), int((s0 + 5.0) * SR))
    low = lowpass(world[i0:i1], 350.0, 120.0)
    g = curve([(o, -16.0), (o + 3.0, -16.0), (s0 - 0.5, 8.0), (s0 + 1.0, 8.0), (s0 + 4.0, 0.0)], int((s0 + 5.0) * SR), 0.0)[i0:i1]
    world[i0:i1] += low * (g - 1.0)[:, None]
    print("  the apparatus's hum on the way down: every 2 s " + " ".join("%.0f" % (10.0 * math.log10(float(np.mean((low * g[:, None])[k:k + 2 * SR] ** 2)) + 1e-12)) for k in range(4 * SR, len(low) - 2 * SR, 2 * SR)))


# ------------------------------------------------------------------------------------------------ main

def main():
    base = sys.argv[1]
    cu = Cues(base + "_cues.txt")
    n = int(cu.end * SR)
    print("score: %.1f s, scenes %s" % (cu.end, " ".join(cu.order)))
    voice = read_wav(base + "_voice.wav", n)
    duck, lv = dip(voice, n)

    def voice_end(t):
        """when the line being spoken at t stops (the first third of a second of silence after it)"""
        i = int(t * SR / HOP)
        run = 0
        while i < len(lv):
            run = run + 1 if lv[i] < lin(-44.0) else 0
            if run >= 35: return (i - 35) * HOP / SR
            i += 1
        return t

    music_file = os.environ.get("MUSIC", "")
    sonata = False
    if music_file:
        tmp = base + "_music_tmp.wav"
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-stream_loop", "-1", "-i", music_file,
                        "-t", "%.3f" % cu.end, "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s16le", tmp], check=True)
        music = read_wav(tmp, n); os.remove(tmp)
        _, quiet = score(cu, voice_end)
        g = np.ones(n, np.float32)
        for q0, q1 in quiet:
            i0 = max(0, int((q0 - 0.6) * SR)); i1 = min(n, int((q1 + 0.6) * SR))
            g[i0:i1] = 0.0
        w = np.hanning(int(1.2 * SR)); w /= w.sum()
        g = np.convolve(g, w, mode="same").astype(np.float32)
        music *= g[:, None] * lin(float(os.environ.get("MUSIC_DB", "-12")))
    else:
        music, quiet = score(cu, voice_end)
        # Measured against the stems: the Officer's voice runs near -19 dB while he speaks. With this the theme, when
        # it plays alone, sits a few dB under that, and the ground about 18 dB under it while he is speaking.
        music *= lin(float(os.environ.get("SCORE_DB", "4")))
        # A video with all ten scenes has the string quintet of tools/strings.py under the explanation and the ritual
        # and, from the moment the Officer lies down under the Harrow, the piano piece of tools/piano.py (PHASE2=sonata:
        # the recording of Prokofiev's Seventh Sonata in video/music, cut by tools/soundtrack.py). RECORDED=0: the
        # built score throughout, as before.
        if os.environ.get("RECORDED", "1") != "0" and all(cu.has(x) for x in ("open", "tour", "prep", "straps", "battery", "gears", "steer", "verdict", "town", "boat")):
            import soundtrack
            music, sonata = soundtrack.build(cu, n, music, voice_end); quiet = []
    write_wav(base + "_score.wav", music)
    print("  music alone -> %s_score.wav  (peak %.1f dB, level %.1f dB)" % (base, db(float(np.max(np.abs(music)))), db(float(np.sqrt(np.mean(music ** 2))))))
    for q0, q1 in quiet: print("  silence %.1f - %.1f" % (q0, q1))

    t_ref = None
    if sonata:
        import strings
        t_ref = strings.refusal(cu, voice_end)
    gw, ga = levels(cu, n, sonata, t_ref)
    mix = voice
    mix = mix + music * duck[:, None]; del music
    x = read_wav(base + "_world.wav", n)
    hum_in(x, cu)
    mix += x * gw[:, None]; del x
    x = read_wav(base + "_air.wav", n)
    # INSECTS=0 takes the insects out. (Cicadas by day, crickets at dusk: they chirr several times a second, high up,
    # 4 to 8 kHz and above, while the wind and the sea lie almost wholly below 3 kHz; so the air is kept up to there.)
    if os.environ.get("INSECTS", "1") == "0": x = lowpass(x, 3000.0)
    mix += x * ga[:, None]; del x
    peak = float(np.max(np.abs(mix)))
    print("  mix peak %.1f dB" % db(peak))
    if peak > 0.97: mix *= 0.97 / peak
    write_wav(base + "_mix.wav", mix)
    print("  mix -> %s_mix.wav" % base)

if __name__ == "__main__":
    main()
