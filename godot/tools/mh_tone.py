"""Match a MetaHuman face's skin tone to its Rocketbox body (its hands come from the Rocketbox texture, whose
head texture shows the same skin).
Writes Head_Basecolor_tuned.png next to Head_Basecolor.png. Usage: python3 mh_tone.py KEY [KEY...]"""
import sys, glob, os
import numpy as np
from PIL import Image

G = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

def skin_median(a):
    a = a.reshape(-1, 3).astype(float) / 255.0
    lum = a @ np.array([0.299, 0.587, 0.114])
    r, g, b = a[:, 0], a[:, 1], a[:, 2]
    m = (lum > 0.22) & (lum < 0.85) & (r > g) & (g > b) & ((r - b) > 0.08) & ((r - b) < 0.45)
    return np.median(a[m], axis=0), m.mean()

for key in sys.argv[1:]:
    rb = np.asarray(Image.open(os.path.join(G, "assets/chars/%s_head.jpg" % key)).convert("RGB"))
    target, frac_t = skin_median(rb)
    src = glob.glob(os.path.join(G, "assets/metahuman/%s/dcc/*/Maps/Head_Basecolor.png" % key))[0]
    im = Image.open(src).convert("RGB")
    a = np.asarray(im)
    cur, frac_c = skin_median(a)
    # brightness fully, hue halfway: the MetaHuman keeps some of its own complexion
    lt, lc = target.mean(), cur.mean()
    ratio = (lt / lc) * ((target / lt) / (cur / lc)) ** 0.5
    ratio = np.clip(ratio, 0.7, 1.6)
    # only half way: a full match pushed the faces orange and flat; the MetaHuman's own complexion should lead
    ratio = 1.0 + (ratio - 1.0) * 0.25
    out = np.clip(a.astype(float) * ratio, 0, 255).astype(np.uint8)
    Image.fromarray(out).save(src.replace("Head_Basecolor.png", "Head_Basecolor_tuned.png"))
    print(key, "rocketbox skin", np.round(target, 3), "(%.0f%% px)" % (frac_t * 100), "metahuman", np.round(cur, 3), "ratio", np.round(ratio, 3))
