#!/usr/bin/env python3
"""Takes the worn cog's timed squeak out of recorded scene sound.

    python3 tools/unsqueak.py video/final            every SCENE.world.wav in the folder
    python3 tools/unsqueak.py video/final --all      also the squeaks that answer something done by hand
    python3 tools/unsqueak.py video/final --list     only say what is there

Until the Designer's worn cog is repaired the game plays a squeak (audio.gd, _squeak: a third of a second, rising
from 1650 to 2150 Hz) every five and a half seconds. In the game it is the reminder of a job to be done; in a video it
is a beep every five seconds for four and a half minutes. Scenes are now recorded without it (game.gd,
_squeak_timer), so this is only for scene sound recorded before that.

It can be taken out exactly, because it is the same samples every time, only louder or quieter: the squeaks are found
by their shape, the middle value of all of them (sample by sample) gives the shape free of whatever else was
sounding, and that shape, at each one's own loudness, is subtracted. What is left of a squeak is 35 to 40 dB below it.
The same sound is also played when something is done by hand (a strap pulled through its buckle, the strap that
tears, the brass wheel pushed): those are not on the timer, and are kept unless --all is given.

The first time, the sound as it was recorded is kept beside the file as SCENE.world.orig.wav; later runs start from
that copy, so running this twice changes nothing. Afterwards: tools/make_video.sh join, then tools/mix_video.sh.
"""
import glob, math, os, shutil, sys, wave
import numpy as np

SR = 48000
RATE = 22050                    # the game's own sounds are made at this rate
PERIOD = 166 * 1600             # the timer: 5.5 s is 166 frames of a 30 fps recording, 1600 samples each
BLOCK = 512                     # a sound starts on the mixer's next block
PRE, POST = 64, 256             # kept before and after the squeak's own length


def read(path):
    with wave.open(path, "rb") as w:
        assert w.getframerate() == SR and w.getsampwidth() == 2 and w.getnchannels() == 2, path
        a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    return a.reshape(-1, 2)

def write(path, a):
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(np.round(np.clip(a, -1.0, 1.0) * 32767.0).astype("<i2").tobytes())

def highpass(x, f0=900.0, f1=1100.0):
    """nothing of the squeak lies below 1 kHz; most of everything else does"""
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1.0 / SR)
    X *= 0.5 - 0.5 * np.cos(np.pi * np.clip((fr - f0) / (f1 - f0), 0.0, 1.0))
    return np.fft.irfft(X, len(x))

def xcorr(x, t):
    n = len(x); F = 1 << int(math.ceil(math.log2(n + len(t))))
    return np.fft.irfft(np.fft.rfft(x, F) * np.conj(np.fft.rfft(t, F)), F)[:n]

def squeak():
    """the game's squeak, as audio.gd makes it, at the recording's rate (near enough to find the real ones by)"""
    n = int(RATE * 0.3); d = np.zeros(n)
    ph = 0.0; b1 = 0.0; b2 = 0.0
    f = 2.0 * math.sin(math.pi * 1900.0 / RATE)
    for i in range(n):
        t = i / RATE
        ph += (1650.0 + 500.0 * min(t / 0.22, 1.0)) / RATE
        sq = 1.0 if math.fmod(ph, 1.0) < 0.5 else -1.0
        hp = sq - b2 - 0.25 * b1
        b1 += f * hp; b2 += f * b1
        d[i] = b1 * min(t / 0.04, 1.0) * max(0.0, 1.0 - max(0.0, t - 0.04) / 0.22) * 0.35
    m = int(round(n * SR / RATE))
    out = np.interp(np.arange(m) * RATE / SR, np.arange(n), d)
    return np.concatenate([np.zeros(PRE), out, np.zeros(POST)])

def find(xh, T, least):
    """where this shape begins in the sound: [(sample, how well it matches 0..1, loudness against the shape)]"""
    n = len(xh); TT = float(np.dot(T, T))
    cc = xcorr(xh, T)
    run = np.concatenate([[0.0], np.cumsum(xh ** 2), np.zeros(len(T))]); run[n + 1:] = run[n]
    en = run[len(T):len(T) + n] - run[:n]                  # the sound's own energy under the shape, at every start
    nc = cc / np.sqrt(np.maximum(en, 1e-12) * TT)
    out = []
    last = -10 ** 9
    for i in np.nonzero((nc[:n - len(T)] > least) & (cc[:n - len(T)] > 0))[0]:
        if i - last < 3000: continue
        if cc[i] == cc[max(0, i - 3000):i + 3000].max():
            out.append((int(i), float(nc[i]), float(cc[i] / TT))); last = i
    return out

def timed(found):
    """which of them are the timer's: the largest set that lie whole periods apart (a block's rounding allowed)"""
    best = []
    for p0, _, _ in found:
        chain = [f for f in found if min((f[0] - p0) % PERIOD, PERIOD - (f[0] - p0) % PERIOD) <= BLOCK + 8]
        if len(chain) > len(best): best = chain
    return best if len(best) >= 2 else []


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    every = "--all" in sys.argv; only_list = "--list" in sys.argv
    folder = args[0]
    files = sorted(f for f in glob.glob(os.path.join(folder, "*.world.wav")) if not f.endswith(".orig.wav"))
    sounds = {}
    for f in files:
        orig = f[:-4] + ".orig.wav"
        a = read(orig if os.path.exists(orig) else f)
        sounds[f] = (a, highpass(a.mean(axis=1)))

    # 1. found roughly, by the squeak as the game makes it
    ref = highpass(np.concatenate([np.zeros(4096), squeak(), np.zeros(4096)]))[4096:-4096]
    rough = {f: find(xh, ref, 0.6) for f, (a, xh) in sounds.items()}
    # 2. its true shape in these recordings: the middle value of all the clear ones, each brought to the same loudness
    clear = [(f, p, g) for f in files for p, m, g in rough[f] if m > 0.9]
    if len(clear) < 5:
        print("too few squeaks (%d) to learn its shape from: nothing done" % len(clear)); return
    L = len(ref)
    T = np.median(np.stack([sounds[f][1][p:p + L] / g for f, p, g in clear]), axis=0)
    T[:PRE] *= np.linspace(0.0, 1.0, PRE); T[-POST:] *= np.linspace(1.0, 0.0, POST)
    TT = float(np.dot(T, T))
    print("the squeak's shape: from %d of them" % len(clear))

    total = 0
    for f in files:
        a, xh = sounds[f]
        found = find(np.concatenate([xh, np.zeros(L)]), T, 0.25)       # (padded: one may be cut off by the scene's end)
        on_timer = timed(found)
        take = found if every else on_timer
        name = os.path.basename(f)[:-len(".world.wav")]
        print("%-8s %2d squeaks: %d on the timer, %d by hand%s" % (name, len(found), len(on_timer), len(found) - len(on_timer),
              "" if every or len(found) == len(on_timer) else " (kept: " + ", ".join("%.1f s" % ((q[0] + PRE) / SR) for q in found if q not in on_timer) + ")"))
        if only_list or not take: continue
        out = a.copy()
        for p, m, g in take:
            n = min(L, len(a) - p)                                       # as much of it as the scene still holds
            for c in range(2):
                seg = highpass(np.concatenate([np.zeros(4096), a[p:p + n, c], np.zeros(4096)]))[4096:4096 + n]
                out[p:p + n, c] -= (float(np.dot(seg, T[:n])) / float(np.dot(T[:n], T[:n]))) * T[:n]
        # what is left of the loudest one
        left = find(np.concatenate([highpass(out.mean(axis=1)), np.zeros(L)]), T, 0.0)
        worst = 0.0
        for p, m, g in take:
            near = [gg for pp, mm, gg in left if abs(pp - p) < 8]
            if near: worst = max(worst, max(near) / g)
        print("         %d taken out; what is left of any of them: %s" % (len(take), "nothing found" if worst <= 0 else "%.0f dB below it" % (-20 * math.log10(worst))))
        orig = f[:-4] + ".orig.wav"
        if not os.path.exists(orig): shutil.copy2(f, orig)
        write(f, out)
        total += len(take)
    if not only_list: print("%d squeaks taken out. Now: tools/make_video.sh join, then tools/mix_video.sh" % total)

if __name__ == "__main__":
    main()
