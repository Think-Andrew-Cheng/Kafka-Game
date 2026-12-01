#!/usr/bin/env python3
"""The showcase video's music when it is not the built score: a string quintet, then Prokofiev's Seventh Sonata.

    tools/mix_video.sh                              uses this for a video with all ten scenes (RECORDED=0: the built score)
    python3 tools/soundtrack.py map                 what is found in each recording: its sections, loud and calm stretches
    python3 tools/soundtrack.py plan video/penal_colony_showcase       the cut list against that video's cues

The outline it follows (the user's):
    the explanation and the ritual   churning, hypnotic, methodical: the Officer's trance. The quintet of
                                     tools/strings.py, written and played there (in the manner the user described of
                                     the Prologue to Philip Glass's opera; none of that music is used)
    the breakdown and the execution  the moment the Officer lies down under the Harrow the strings are CUT OFF by the
                                     sonata's Precipitato: its last pages, laid so that its final blow falls on the
                                     instant the machine is dead
    afterwards                       the Andante caloroso's opening, far off, in the teahouse and over the stone; the
                                     first movement's close for the boat, laid so that the sonata's own last note
                                     ends the film

The sonata is a RECORDING and is not part of the project (see the README for where it came from and what may be done
with it). It is looked for in video/music/prokofiev (MUSIC_DIR=... elsewhere): one file a movement, names holding
"Allegro", "Andante", "Precipitato", or simply three files in order. While it is not there, the score that
make_score.py builds plays from the cut on. PHASE1=sonata puts the sonata's own quieter pages under the first part
too, instead of the quintet.

Nobody has listened to a cut made here before it is written: every place a passage is entered or left is chosen by
measuring the recording (where its sections lie, where a note is struck, where it rests). `map` and `plan` print what
was measured and what was decided, so that it can be checked against the score.
"""
import glob, math, os, subprocess, sys
import numpy as np

SR = 48000
HERE = os.path.dirname(os.path.abspath(__file__))
DIR = os.environ.get("MUSIC_DIR") or os.path.join(HERE, "..", "video", "music")
EXT = (".mp3", ".flac", ".wav", ".m4a", ".aac", ".ogg", ".opus", ".aiff", ".aif")
MOVEMENTS = (("allegro", ("allegro", "inquieto", "first movement")),
             ("andante", ("andante", "caloroso", "second movement")),
             ("precipitato", ("precipitato", "third movement")))

def lin(d): return 10.0 ** (d / 20.0)
def mmss(t): return "%d:%04.1f" % (int(t // 60), t % 60)


# ------------------------------------------------------------------------------------------------ what is there

def found(d=None):
    """{'allegro': path, 'andante': path, 'precipitato': path} for what lies in the music folder"""
    d = d or DIR
    out = {}
    def files(sub):
        return sorted(p for p in glob.glob(os.path.join(d, sub, "*")) if p.lower().endswith(EXT))
    pk = files("prokofiev") or files("")
    for key, words in MOVEMENTS:
        for p in pk:
            if any(w in os.path.basename(p).lower() for w in words): out.setdefault(key, p)
    if len(out) < 3 and len(pk) == 3:
        out.update({key: p for (key, _), p in zip(MOVEMENTS, pk)})
    return out

def ready(d=None):
    f = found(d)
    return all(k in f for k, _ in MOVEMENTS)

def decode(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", path, "-f", "f32le", "-ar", str(SR), "-ac", "2", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(p.stdout, np.float32).reshape(-1, 2).copy()


# ------------------------------------------------------------------------------------------------ measuring a recording

class Rec:
    """one recording, and what can be measured in it"""
    def __init__(self, path, name=None):
        self.path = path; self.name = name or os.path.basename(path)
        self.a = decode(path); self.dur = len(self.a) / SR
        m = self.a.mean(axis=1)
        h = SR // 20; k = len(m) // h                                           # its level every 50 ms, in dB
        self.lv = 10.0 * np.log10(np.mean(m[:k * h].reshape(k, h).astype(np.float64) ** 2, axis=1) + 1e-12)
        self.top = float(np.percentile(self.lv, 99.0))
        self.flux = self._flux(m)                                               # every 10 ms: how much is newly sounding
        # Where the music itself begins and ends. A record runs in and out in rumble, thumps and crackle that are as
        # loud as a soft note, but they lie low (under 200 Hz) or are over in an instant: the music is where the level
        # between 200 Hz and 5 kHz stays up for half a second.
        b = np.convolve(self.band, np.ones(50) / 50.0, mode="same")
        on = np.where(b > float(np.percentile(b, 99.0)) * lin(-34.0) ** 2)[0]
        self.t_in = max(0.0, on[0] * 0.01 - 0.3); self.t_out = min(self.dur, on[-1] * 0.01 + 0.9)
        self.on_t, self.on_s = self._onsets()
        self.sec_lv, self.sec_rate = self._per_second()

    def _flux(self, m):
        N = 1024; hop = SR // 100
        k = max(1, (len(m) - N) // hop)
        win = np.hanning(N).astype(np.float32)
        out = np.zeros(k, np.float32); prev = None
        self.band = np.zeros(k, np.float64)                                     # the power between 200 Hz and 5 kHz
        lo = int(200.0 * N / SR); hi = int(5000.0 * N / SR)
        for i0 in range(0, k, 4096):
            idx = np.arange(i0, min(k, i0 + 4096))[:, None] * hop + np.arange(N)[None, :]
            A = np.abs(np.fft.rfft(m[idx] * win, axis=1))
            self.band[i0:i0 + len(A)] = np.sum(A[:, lo:hi].astype(np.float64) ** 2, axis=1)
            S = np.log1p(60.0 * A).astype(np.float32)
            d = np.diff(S, axis=0, prepend=(prev[None, :] if prev is not None else S[:1]))
            out[i0:i0 + len(S)] = np.maximum(d, 0.0).sum(axis=1)
            prev = S[-1]
        return out

    def _onsets(self):
        """when notes are struck (seconds) and how hard: peaks of the flux that stand clear of what surrounds them"""
        f = self.flux
        k = 50; pad = np.pad(f, k, mode="edge")
        c = np.cumsum(np.insert(pad, 0, 0.0)); mean = (c[2 * k + 1:] - c[:-2 * k - 1]) / (2 * k + 1)
        peak = (f[1:-1] > f[:-2]) & (f[1:-1] >= f[2:]) & (f[1:-1] > 1.5 * mean[1:-1] + 0.02 * float(np.percentile(f, 99)))
        i = np.where(peak)[0] + 1
        keep = []
        for j in i:                                                             # no two within 60 ms: the harder stays
            if keep and j - keep[-1] < 6:
                if f[j] > f[keep[-1]]: keep[-1] = j
            else: keep.append(j)
        keep = np.array(keep, int)
        return keep * 0.01 + 0.5 * 1024 / SR, f[keep] if len(keep) else np.zeros(0)

    def _per_second(self):
        n = int(self.dur)
        lv = np.array([10.0 * np.log10(np.mean(10.0 ** (self.lv[i * 20:(i + 1) * 20] / 10.0)) + 1e-12) for i in range(n)])
        rate = np.histogram(self.on_t, bins=np.arange(n + 1))[0].astype(float)
        return lv, rate

    def level(self, t0, t1):
        i0 = max(0, int(t0 * 20)); i1 = max(i0 + 1, int(t1 * 20))
        return float(10.0 * np.log10(np.mean(10.0 ** (self.lv[i0:i1] / 10.0)) + 1e-12))

    def struck(self, t, within=0.6, hard=False):
        """the note struck nearest to t (the hardest within reach, when asked): where a cut can come in on the beat"""
        i = np.where(np.abs(self.on_t - t) <= within)[0]
        if not len(i): return t
        j = i[np.argmax(self.on_s[i])] if hard else i[np.argmin(np.abs(self.on_t[i] - t))]
        return float(self.on_t[j])

    def rest(self, t, within=2.0):
        """the quietest fifth of a second near t: where a passage can be left or entered between phrases"""
        i0 = max(0, int((t - within) * 20)); i1 = min(len(self.lv) - 4, int((t + within) * 20))
        if i1 <= i0: return t
        run = np.array([self.lv[i:i + 4].mean() for i in range(i0, i1)])
        return (i0 + int(np.argmin(run))) * 0.05 + 0.1

    def last_blow(self):
        """the movement's last chord (the last hard-struck note that is also loud: a pop in the run-out groove is
        struck hard and is not), and when its sound is gone (21 dB down from it)"""
        hard = np.where((self.on_s >= np.percentile(self.on_s, 85.0)) & (self.on_t < self.t_out))[0]
        for j in hard[::-1]:
            t = float(self.on_t[j]); pk = max(self.level(t + d, t + d + 0.2) for d in (0.0, 0.1, 0.2))
            if pk >= self.top - 10.0:
                g = t + 0.2
                while g < min(self.dur - 0.2, t + 6.0) and self.level(g, g + 0.2) > pk - 21.0: g += 0.1
                return t, g + 0.2
        return self.t_out, self.t_out

    def calm(self, least=40.0):
        """[(t0, t1)]: the long stretches where it is quieter than the movement as a whole (in the Allegro inquieto
        these are the two Andantino sections)"""
        w = np.hanning(9); w /= w.sum()
        lv = np.convolve(np.pad(self.sec_lv, 4, mode="edge"), w, mode="valid")
        a = int(self.t_in); b = min(len(lv), int(self.t_out))
        low = lv < float(np.median(lv[a:b])) - 2.0
        runs = []; start = None
        for i in range(a, b + 1):
            c = i < b and bool(low[i])
            if c and start is None: start = i
            if not c and start is not None: runs.append([float(start), float(i)]); start = None
        merged = []
        for r in runs:                                                          # (a loud bar inside an Andantino does not end it)
            if merged and r[0] - merged[-1][1] < 14.0: merged[-1][1] = r[1]
            else: merged.append(r)
        return [(r0, r1) for r0, r1 in merged if r1 - r0 >= least]

    def loudest(self, length, t0=None, t1=None):
        """where the loudest stretch of this length begins"""
        t0 = self.t_in if t0 is None else t0; t1 = self.t_out if t1 is None else t1
        p = 10.0 ** (self.lv / 10.0); k = max(1, int(length * 20))
        c = np.cumsum(np.insert(p, 0, 0.0)); run = c[k:] - c[:-k]
        i0 = int(t0 * 20); i1 = max(i0 + 1, min(len(run), int(t1 * 20) - k))
        return (i0 + int(np.argmax(run[i0:i1]))) * 0.05

    def show(self):
        print("== %s  %s  (music from %s to %s; loudest %.1f dB)" % (self.name, mmss(self.dur), mmss(self.t_in), mmss(self.t_out), self.top))
        print("   every 10 s: level dB / notes struck a second")
        row = []
        for i in range(0, int(self.dur), 10):
            row.append("%s %5.1f /%4.1f" % (mmss(i), self.level(i, i + 10), float(np.mean(self.sec_rate[i:i + 10]))))
        for i in range(0, len(row), 4): print("   " + "   ".join(row[i:i + 4]))
        for c0, c1 in self.calm(): print("   calm  %s - %s  (%.0f s, %.1f dB)" % (mmss(c0), mmss(c1), c1 - c0, self.level(c0, c1)))
        b, e = self.last_blow(); print("   last blow at %s, gone by %s" % (mmss(b), mmss(e)))


# ------------------------------------------------------------------------------------------------ laying it down

class Cut:
    """the music as it is being laid against the video"""
    def __init__(self, n):
        self.n = n; self.out = np.zeros((n, 2), np.float32)
        self.log = []                 # (video seconds, text)
        self.env = []                 # rules for the level over the whole (see level())
        self.short = []

    def lay(self, rec, t0, t1, pos, level, fi=2.5, fo=2.5, ride=0.6, ref="median", what=""):
        """rec's music from `pos` laid from video time t0 to t1, faded in over fi seconds and out over fo.
        level: where its usual (median) short-term level is brought to, in dB, or, with ref="top", its loud pages.
        ride:  how far its own swells and lulls are evened out towards that (0 not at all; 1 wholly), within +6/-8 dB"""
        i0 = int(round(t0 * SR)); p0 = int(round(pos * SR)); m = int(round((t1 - t0) * SR))
        if i0 < 0: p0 -= i0; m += i0; i0 = 0
        m = min(m, self.n - i0)
        x = rec.a[max(0, p0):max(0, p0) + m]
        if len(x) < m - SR // 10:
            self.short.append("%s: %s runs out %.1f s early (asked %s + %.1f s of %s)" % (what, rec.name, (m - len(x)) / SR, mmss(pos), m / SR, mmss(rec.dur)))
        m = len(x)
        if m <= 0: return
        mono = x.mean(axis=1); h = SR // 10; k = max(1, m // h)
        p = np.mean(mono[:k * h].reshape(k, h).astype(np.float64) ** 2, axis=1) if m >= h else np.array([float(np.mean(mono ** 2))])
        w = min(30, len(p)); st = np.convolve(np.pad(p, (w // 2, w - 1 - w // 2), mode="edge"), np.ones(w) / w, mode="valid")
        st = 10.0 * np.log10(st + 1e-10)
        at = float(np.percentile(st, 95.0)) if ref == "top" else float(np.median(st))
        g = level - at + np.clip((at - st) * ride, -8.0, 6.0)
        if len(g) > 20:
            s = np.hanning(21); s /= s.sum(); g = np.convolve(np.pad(g, 10, mode="edge"), s, mode="valid")
        gain = lin(np.interp(np.arange(m) / h, np.arange(len(g)) + 0.5, g)).astype(np.float32)
        a = min(int(fi * SR), m); b = min(int(fo * SR), m)
        if a > 0: gain[:a] *= np.sin(np.linspace(0.0, math.pi / 2, a)).astype(np.float32)          # equal power: two
        if b > 0: gain[m - b:] *= np.cos(np.linspace(0.0, math.pi / 2, b)).astype(np.float32)      # crossing stay level
        self.out[i0:i0 + m] += x * gain[:, None]
        self.log.append((t0, "%-34s %-12s from %s for %5.1f s  at %5.1f dB%s  in %.2f s, out %.2f s" % (
            what, rec.name[:12], mmss(pos), m / SR, level, " (loud pages)" if ref == "top" else "", fi, fo)))

    def level(self, *points):
        """one rule for the level over the whole: (video seconds, dB) points, straight lines between them, nothing
        before the first or after the last. Rules add up."""
        self.env.append(sorted(points))

    def out_between(self, t0, t1, down=0.6, up=1.2):
        """silence from t0 to t1, whatever is laid there"""
        self.env.append([(t0 - down, 0.0), (t0, -90.0), (t1, -90.0), (t1 + up, 0.0)])

    def done(self):
        if self.env:
            t = np.arange(self.n // 480 + 2) * 0.01
            d = np.zeros(len(t))
            for pts in self.env:
                d += np.interp(t, [p[0] for p in pts], [p[1] for p in pts], left=0.0, right=0.0)
            g = np.interp(np.arange(self.n) / 480.0, np.arange(len(d)), lin(np.maximum(d, -120.0))).astype(np.float32)
            self.out *= g[:, None]
        return self.out


# ------------------------------------------------------------------------------------------------ the plan

def sections(A):
    """the first movement's five parts, from where it is calm: Allegro inquieto / Andantino / Allegro (the working out)
    / Andantino / Allegro (the close). Each is (from, to) in seconds."""
    calm = sorted(sorted(A.calm(), key=lambda c: c[0] - c[1])[:2])
    if len(calm) < 2:
        d = A.t_out - A.t_in                                # (not found: the usual proportions of the movement)
        calm = [(A.t_in + 0.21 * d, A.t_in + 0.46 * d), (A.t_in + 0.72 * d, A.t_in + 0.86 * d)]
    (a0, a1), (b0, b1) = calm
    return {"opening": (A.t_in, a0), "andantino": (a0, a1), "working": (a1, b0), "andantino2": (b0, b1), "close": (b1, A.t_out)}

def prokofiev(cu, n, R, phase1=True, t_ref=None, after=True):
    """the sonata against the cues. With phase1 False only the execution and what follows are laid (something else
    plays under the explanation and the ritual)."""
    # after False: only the execution is laid (the Precipitato from his lying down to the machine's death); the first
    # and second movements are then not needed and need not be in R
    A, B, C = R.get("allegro"), R.get("andante"), R["precipitato"]
    S = sections(A) if (phase1 and A is not None) else None
    cut = Cut(n)
    at = lambda sc, name, **kw: cu.at(sc, name, **kw)
    BED = -27.0                     # under a scene in which he speaks (the voice is near -19 dB; the dip under his
                                    # words, -9 dB more, is make_score's)
    t_lie = at("verdict", "tell He lies down on the Bed")
    t_dead = at("verdict", "machine dead")
    t_break = at("verdict", "machine breaking")
    X = 2.5                         # a crossing from one passage to the next

    if phase1:
        # the arrival: the sonata from its first note; up while the picture is alone, down for his welcome
        o = cu.start("open"); s0 = at("open", "say ") or o + 20.0; t_tour = cu.start("tour")
        cut.lay(A, o, t_tour + X / 2, A.t_in, BED, fi=0.02, fo=X, what="open: the Allegro inquieto's opening")
        cut.level((o, 6.0), (s0 - 2.5, 6.0), (s0 + 0.5, 0.0))
        # the tour and the case: the Andantino, from a rest at its head
        t_old = at("prep", "say You should have seen an execution") or cu.start("prep") + 44.0
        p = A.rest(S["andantino"][0] + 1.0, 2.0)
        need = (t_old - 1.0) - (t_tour - X / 2)
        have = S["andantino"][1] - p
        if have >= need - 4.0:
            cut.lay(A, t_tour - X / 2, t_old - 1.0 + X / 2, p, BED, fi=X, fo=X, what="tour, the case: the Andantino")
        else:                       # (too short for both scenes: the case is heard under the second Andantino)
            t_prep = cu.start("prep")
            cut.lay(A, t_tour - X / 2, t_prep + X / 2, p, BED, fi=X, fo=X, what="tour: the Andantino")
            p2 = A.rest(S["andantino2"][0] + 1.0, 2.0)
            cut.lay(A, t_prep - X / 2, t_old - 1.0 + X / 2, p2, BED, fi=X, fo=X, what="the case: the Andantino's return")
        # the old days: the Andante caloroso's warm opening, a little forward while the crowd stands on the slopes
        t_straps = cu.start("straps")
        v1 = at("prep", "vision false") or t_old + 10.0
        cut.lay(B, t_old - 1.0 - X / 2, t_straps + X / 2, B.t_in, BED + 2.0, fi=X, fo=X, what="the old days: the Andante caloroso")
        cut.level((t_old - 1.0, 0.0), (t_old + 1.0, 3.0), (v1, 3.0), (v1 + 2.0, 0.0))
        # the ritual: the working-out of the first movement, driving, under the three jobs; gone for the strap that tears
        t_gears = cu.start("gears"); t_steer = cu.start("steer")
        p = A.struck(S["working"][0] + 0.5, 1.5, hard=True) - 0.03
        cut.lay(A, t_straps - X / 2, t_gears + X / 2, p, BED - 1.0, fi=X, fo=X, what="straps, battery: the working-out")
        t_tear = at("straps", "tear")
        if t_tear is not None: cut.out_between(t_tear - 1.3, t_tear + 1.5, 0.5, 1.0)
        t_awake = at("battery", "awake")
        if t_awake is not None: cut.level((t_awake - 1.0, 0.0), (t_awake + 0.5, 2.0), (t_gears - 1.0, 2.0), (t_gears + 1.0, 0.0))
        # the cogs: on into the working-out's later pages (a jump ahead in the same music)
        used = (t_gears + X / 2) - (t_straps - X / 2)
        p = A.struck(min(p + used + 8.0, S["working"][1] - (t_steer - t_gears) - X), 1.0, hard=True) - 0.03
        cut.lay(A, t_gears - X / 2, t_steer + X / 2, p, BED, fi=X, fo=X, what="gears: later in the working-out")
        t_turns = at("gears", "turns")
        if t_turns is not None: cut.level((t_turns - 0.5, 0.0), (t_turns + 0.5, 2.5), (t_steer - 1.0, 2.5), (t_steer + 1.0, 0.0))
        # the Harrow: the Andante's tolling, laid so that its loudest bar falls on "It begins now."; it goes on, dying
        # away, under his plea and his question, and is gone when he falls silent
        t_begin = at("steer", "say Twelve hours") or cu.stop("steer") - 9.0
        t_nothing = at("verdict", "tell For a while the Officer says nothing") or (t_lie - 42.0)
        peak = B.loudest(4.0) + 2.0
        p = peak - (t_begin + 1.0 - (t_steer - X / 2))
        cut.lay(B, t_steer - X / 2, t_nothing + 1.5, max(B.t_in, p), BED + 1.0, fi=X, fo=3.0, ride=0.75, what="steer, the plea: the Andante's bells")
        cut.level((t_begin - 1.5, 0.0), (t_begin + 0.5, 4.0), (t_begin + 6.0, 4.0), (t_begin + 10.0, 0.0))
        # silence for "Then the time has come."; the Andantino's return, alone and bare, while he frees the man
        t_goes = at("verdict", "tell He goes to the Bed") or (t_lie - 30.0)
        cut.out_between(t_nothing + 1.5, t_goes - 0.3, 0.1, 0.1)
        p = A.rest(S["andantino2"][0] + 1.0, 2.0)
        cut.lay(A, t_goes, t_lie, p, BED + 1.0, fi=3.0, fo=0.02, what="he frees the man: the Andantino's return")

    # After the refusal (the strings cut off, 2.8 s of nothing) the Precipitato is there, far off: its last pages,
    # laid so that its final blow falls on the machine's death, begun as early as the silence ends and held far down
    # while he says nothing and frees the man; when he lies down under the Harrow it is suddenly at full.
    blow, gone = C.last_blow()
    t_in = (t_ref + 2.8) if t_ref is not None else t_lie
    p = blow - (t_dead - t_in)
    q = C.struck(p, 0.5, hard=True)                 # come in on a struck note (it moves the entry by < 0.5 s)
    t_in += q - p; p = q - 0.02
    cut.lay(C, t_in, t_in + (gone - p), p, -15.0, fi=1.5 if t_ref is not None else 0.01, fo=0.3, ride=0.0, ref="top", what="the Precipitato's end, " + ("from the silence on" if t_ref is not None else "cut in as he lies down"))
    cut.t_cut = t_in
    if t_ref is not None:
        cut.level((t_in, -21.0), (t_lie - 12.0, -17.0), (t_lie - 0.15, -11.0), (t_lie, -3.0), ((t_break or t_lie + 15.0) - 1.0, -3.0), ((t_break or t_lie + 15.0) + 0.5, 0.0))
    elif t_break is not None: cut.level((t_in, -3.0), (t_break - 1.0, -3.0), (t_break + 0.5, 0.0))
    # nothing for "The machine is still." and his face
    if not after: return cut

    # the teahouse and the stone: the warmth of the old days again, far off; nearer for the inscription
    t_tea = at("town", "stage teahouse") or cu.start("town") + 13.0
    t_boat = cu.start("boat")
    t_stone = at("town", "tell Underneath") or t_tea + 16.0
    # (the Andante caloroso's warm opening was here; the user found the teahouse's music lively and asked for gloom.
    # The movement's own close is that: single notes tolling, far down, over nearly two minutes)
    calm = B.calm(40.0); dusk = (calm[-1][0] + 6.0) if calm else B.t_in
    cut.lay(B, t_tea, t_boat + X / 2, B.rest(dusk, 1.5), BED - 4.0, fi=4.0, fo=X, what="teahouse, stone: the Andante's tolling close")
    cut.level((t_stone - 1.0, 0.0), (t_stone + 2.0, 4.0), (t_boat - 2.0, 4.0), (t_boat, 0.0))
    # the boat: the first movement's close, laid so that the sonata's own last note ends the film
    end = cu.end - 2.5
    p = A.t_out - (end - (t_boat - X / 2))
    p2 = A.rest(p, 1.0); shift = p2 - p
    tail = max(0.0, min(1.0, A.dur - A.t_out) - 0.02)
    cut.lay(A, t_boat - X / 2 + shift, end + tail, p2, BED + 3.0, fi=X, fo=min(0.5, tail + 0.1), ride=0.4, what="the boat: the Allegro inquieto's close")
    return cut

def build(cu, n, built=None, voice_end=None):
    """the music for a video with all ten scenes, (n, 2), the story's silences in it.
    Under the explanation and the ritual: the quintet of tools/strings.py, cut off at the visitor's refusal.
    From there, by PHASE2:
      mixed   (the default; the user: "use just the prokofiev part in the piano version for just the officer getting
              in machine scene") the piano piece of tools/piano.py, except from the moment the Officer lies down under
              the Harrow to the machine's death: there, the last pages of Prokofiev's Precipitato, cut in hard, its
              final chord on the death
      piano   the piano piece throughout (nothing in the video under anyone else's rights)
      sonata  Prokofiev's sonata throughout (it enters after the silence, far down, and is at full as he lies down)
    Without the recording in the music folder, mixed and sonata fall back to piano."""
    import strings, piano
    need = ("open", "tour", "prep", "straps", "battery", "gears", "steer", "verdict", "town", "boat")
    miss = [s for s in need if not cu.has(s)]
    if miss: raise SystemExit("this music wants all ten scenes; missing: " + " ".join(miss))
    f = found(); mode = os.environ.get("PHASE2", "mixed")
    if mode in ("mixed", "sonata") and not ("precipitato" in f if mode == "mixed" else ready()):
        print("  (PHASE2=%s, but no recording of the sonata in %s: the piano piece plays throughout)" % (mode, os.path.normpath(DIR)))
        mode = "piano"
    own = os.environ.get("PHASE1", "strings") == "sonata" and mode == "sonata"
    music = np.zeros((n, 2), np.float32)
    t_cut = strings.refusal(cu, voice_end)          # the strings stop dead as the visitor's answer appears
    if mode == "sonata":
        R = {k: Rec(f[k], k) for k, _ in MOVEMENTS}
        cut = prokofiev(cu, n, R, phase1=own, t_ref=t_cut)
    elif mode == "mixed":
        music += piano.build(cu, n, t_cut, execution=False)
        cut = prokofiev(cu, n, {"precipitato": Rec(f["precipitato"], "precipitato")}, phase1=False, t_ref=None, after=False)
    else:
        music += piano.build(cu, n, t_cut); cut = None
    if cut is not None:
        music += cut.done()
        print("  the sonata, cut to the plot:")
        for t, text in sorted(cut.log): print("   %s  %s" % (mmss(t), text))
        for x in cut.short: print("   !! " + x)
    if not own:
        music += strings.build(cu, n, t_cut)
    hot = float(np.max(np.abs(music)))
    if hot > 0.9:                                   # (only its highest peaks are rounded; under 0.7 nothing is touched)
        m = np.abs(music); over = m > 0.7
        music[over] = (np.sign(music[over]) * (0.7 + 0.25 * np.tanh((m[over] - 0.7) / 0.25))).astype(np.float32)
    return music, True


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "map"
    f = found()
    if not ready():
        sys.exit("no recordings in %s (found: %s)" % (os.path.normpath(DIR), ", ".join(sorted(f)) or "nothing"))
    if cmd == "map":
        for k, _ in MOVEMENTS:
            r = Rec(f[k], k); r.show()
            if k == "allegro":
                for name, (a, b) in sections(r).items(): print("   %-11s %s - %s  (%.0f s, %.1f dB)" % (name, mmss(a), mmss(b), b - a, r.level(a, b)))
            if k == "andante": print("   loudest 4 s from %s" % mmss(r.loudest(4.0)))
    elif cmd == "plan":
        sys.path.insert(0, HERE)
        import make_score
        cu = make_score.Cues(sys.argv[2] + "_cues.txt")
        build(cu, int(cu.end * SR))
