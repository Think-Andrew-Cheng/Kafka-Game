"""Prepares the downloaded recordings (assets_src/sound_dl) for the game (assets/sound/*.ogg).
Ambiences become seamless loops (the tail is crossfaded into the head), everything is levelled to a common loudness,
a gentle high-pass removes tape rumble, and the footsteps are trimmed to the step. Needs ffmpeg and numpy.
  python3 tools/sound_prep.py"""
import os, subprocess, sys
import numpy as np

G = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(G, "assets_src", "sound_dl")
OUT = os.path.join(G, "assets", "sound")
os.makedirs(OUT, exist_ok=True)
SR = 44100

def load(path, stereo=False):
    ch = 2 if stereo else 1
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", str(ch), "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, dtype=np.float32)
    return a.reshape(-1, ch) if stereo else a

def save(a, name, q=5):
    a = np.clip(a, -1.0, 1.0).astype(np.float32)
    ch = a.shape[1] if a.ndim == 2 else 1
    out = os.path.join(OUT, name)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ac", str(ch), "-ar", str(SR), "-i", "-", "-c:a", "libvorbis", "-q:a", str(q), out], input=a.tobytes(), check=True)
    print(name, "%.1fs" % (len(a) / SR), "%d KB" % (os.path.getsize(out) // 1024))

def highpass(a, hz=60.0):
    # subtract a moving average: a cheap high-pass, enough to take out tape rumble
    w = int(SR / hz)
    def ma_hp(x):
        c = np.cumsum(np.concatenate([[0.0], x]))
        m = (c[w:] - c[:-w]) / w
        m = np.concatenate([np.full(w // 2, m[0]), m, np.full(len(x) - len(m) - w // 2, m[-1])])
        return x - m
    if a.ndim == 2: return np.stack([ma_hp(a[:, c]) for c in range(a.shape[1])], axis=1)
    return ma_hp(a)

def level(a, rms_db):
    rms = np.sqrt(np.mean(np.square(a))) + 1e-9
    a = a * (10 ** (rms_db / 20) / rms)
    peak = np.max(np.abs(a))
    return a / peak * 0.95 if peak > 0.95 else a

def loop(a, secs=None, xfade=3.0):
    """trim to `secs` (+ the crossfade) and fold the tail into the head so the end runs on into the start"""
    n = len(a)
    xf = int(xfade * SR)
    body = n - xf if secs is None else min(n - xf, int(secs * SR))
    head = a[:xf]; tail = a[body:body + xf]
    t = np.linspace(0, 1, xf)
    if a.ndim == 2: t = t[:, None]
    # equal-power crossfade
    mixed = tail * np.cos(t * np.pi / 2) + head * np.sin(t * np.pi / 2)
    out = a[:body].copy()
    out[:xf] = mixed
    return out

def trim_hit(a, pre=0.01, post=0.35):
    """a footstep: from just before the onset to `post` seconds after, faded out"""
    env = np.abs(a)
    i = int(np.argmax(env > env.max() * 0.15))
    s = max(0, i - int(pre * SR)); e = min(len(a), i + int(post * SR))
    out = a[s:e].copy()
    f = int(0.06 * SR); out[-f:] *= np.linspace(1, 0, f)
    return out

p = lambda n: os.path.join(SRC, n)
# ambiences (loops)
save(loop(level(highpass(load(p("wind_prairie.wav"))), -24), 60), "wind.ogg")
save(level(highpass(load(p("wind_gusts.wav"))), -22), "wind_gust.ogg")
save(loop(level(highpass(load(p("cicadas.ogg")), 200), -26), 55), "cicadas.ogg")
save(loop(level(highpass(load(p("night_crickets.flac"), True), 150), -28), 80), "night.ogg")
save(loop(level(highpass(load(p("harbour_waves.wav"), True)), -24), 75), "harbour.ogg")
# the machine
save(loop(level(highpass(load(p("mech_tick.wav")), 120), -26), 25, 1.5), "machine_tick.ogg")
save(loop(level(highpass(load(p("elec_hum.wav")), 40), -28), 40), "machine_hum.ogg")
save(level(highpass(load(p("metal_crank.wav"))), -22), "crank.ogg")
# footsteps
fz = os.path.join(SRC, "fantozzi", "Fantozzi-footsteps", "flac")
for i, f in enumerate(sorted(x for x in os.listdir(fz) if x.startswith("Fantozzi-Sand"))):
    save(level(trim_hit(load(os.path.join(fz, f))), -20), "step_sand_%d.ogg" % i, 6)
kw = os.path.join(SRC, "kenney", "Audio")
for i, f in enumerate(sorted(x for x in os.listdir(kw) if x.startswith("footstep_wood"))):
    save(level(trim_hit(load(os.path.join(kw, f))), -20), "step_wood_%d.ogg" % i, 6)
