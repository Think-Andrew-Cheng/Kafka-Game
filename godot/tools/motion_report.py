#!/usr/bin/env python3
"""Reads what tools/motion_check.gd measured and rendered, and says what is wrong.

    python3 tools/motion_report.py DIR [--sheets]

Limbs (samples.csv, one row every thirtieth of a second of every clip and pose):
  bent backwards   an elbow or knee bent about the opposite axis to the one it bends about in everything else he does
  folded too far   an elbow or knee past 150 degrees
  wrist            past the 28 degrees the game allows (it should never be)
  arm in trunk     the middle of a forearm, a wrist or a knuckle inside the trunk (an oval column from hips to neck)
  hand in thigh    a wrist or knuckle less than 6 cm from the middle line of a thigh
  ankle            under 5 cm from the floor (sunk), where he is standing
  pop              a bone turning more than 25 degrees in a thirtieth of a second, or more than 12 where a loop comes round
Clothes (the fitted garments):
  stretch          more than 2% of the watched cloth half as long again as it was fitted, or under half its length
  inside showing   the inside of a surface seen from outside (magenta in the flat renders): a hole, or a gap between parts
  pricking         specks of one layer ringed by another (trousers through the coat, the body through the cloth)
  mottling         how much border there is between two layers, against the least he shows in any pose
  ragged           how much longer the figure's outline is than the same outline smoothed (a clean figure: under 0.25)

--sheets also writes DIR/worst_*.png: the flat renders of the worst moments, to look at.
"""
import csv, glob, math, os, sys
from collections import defaultdict
import numpy as np
from PIL import Image

D = sys.argv[1]
SHEETS = "--sheets" in sys.argv

def f(x, default=float("nan")):
    try: return float(x)
    except Exception: return default

rows = list(csv.DictReader(open(os.path.join(D, "samples.csv"))))
by = defaultdict(list)
for r in rows: by[(r["key"], r["state"])].append(r)

def worst(items, n=4):
    """[(value, row)] -> a short list of the worst, one per clip"""
    seen = {}; out = []
    for v, r in sorted(items, key=lambda x: -x[0]):
        if r["clip"] in seen: continue
        seen[r["clip"]] = 1; out.append("%s@%.1fs (%s)" % (r["clip"], f(r["t"]), ("%.2f" % v).rstrip("0").rstrip(".")))
        if len(out) >= n: break
    more = len({r["clip"] for _, r in items}) - len(out)
    return ", ".join(out) + (" and %d more clips" % more if more > 0 else "")

print("=" * 100)
print("LIMBS")
for (key, state), rs in by.items():
    body = [r for r in rs if r["frame"] != "-1"]
    seams = [r for r in rs if r["frame"] == "-1"]
    notes = []
    for j, name in [("eL", "left elbow"), ("eR", "right elbow"), ("kL", "left knee"), ("kR", "right knee")]:
        ax = np.array([[f(r[j + "x"]), f(r[j + "y"]), f(r[j + "z"])] for r in body]); fl = np.array([f(r[j]) for r in body])
        ref = np.median(ax[fl > 30.0], axis=0) if np.sum(fl > 30.0) > 5 else np.median(ax, axis=0)
        back = [(fl[i], body[i]) for i in range(len(body)) if fl[i] > 8.0 and float(np.dot(ax[i], ref)) < 0.0]
        if back: notes.append("%s bent backwards: %s" % (name, worst(back)))
        far = [(fl[i], body[i]) for i in range(len(body)) if fl[i] > 150.0]
        if far: notes.append("%s folded too far: %s" % (name, worst(far)))
    for j, name in [("wL", "left wrist"), ("wR", "right wrist")]:
        w = [(f(r[j]), r) for r in body if f(r[j]) > 30.0]
        if w: notes.append("%s past its limit: %s" % (name, worst(w)))
    for j, name in [("inL", "left arm"), ("inR", "right arm")]:
        w = [(1.0 - f(r[j]), r) for r in body if f(r[j]) < 1.0]
        if w: notes.append("%s in the trunk (share of the way in), %d samples: %s" % (name, len(w), worst(w)))
    for j, name in [("thL", "left hand"), ("thR", "right hand")]:
        w = [(0.06 - f(r[j]), r) for r in body if f(r[j]) < 0.06]
        if w: notes.append("%s in a thigh (m inside), %d samples: %s" % (name, len(w), worst(w)))
    stand = [r for r in body if r["clip"] not in ("sit", "lying", "run")]
    w = [(0.05 - min(f(r["aL"]), f(r["aR"])), r) for r in stand if min(f(r["aL"]), f(r["aR"])) < 0.05]
    if w: notes.append("an ankle sunk (m), %d samples: %s" % (len(w), worst(w)))
    w = [(f(r["step"]), r) for r in body if f(r["step"], 0.0) > 25.0]
    if w: notes.append("pops (degrees in 1/30 s; %s): %s" % (", ".join(sorted({r["stepBone"] for _, r in w})), worst(w)))
    w = [(f(r["step"]), r) for r in seams if f(r["step"], 0.0) > 12.0]
    if w: notes.append("a jump where the loop comes round (degrees): " + ", ".join("%s %.0f (%s)" % (r["clip"], v, r["stepBone"]) for v, r in sorted(w, key=lambda x: -x[0])[:6]))
    steps = [f(r["step"], 0.0) for r in body]
    print("\n%s, %s: %d samples of %d clips and poses; fastest turn of any bone %.0f deg in 1/30 s" % (key, state, len(body), len({r["clip"] for r in body}), max(steps) if steps else 0))
    for n in notes: print("   ! " + n)
    if not notes: print("   nothing found")

print()
print("=" * 100)
print("CLOTHES: the cloth against its fitted shape")
for (key, state), rs in by.items():
    st = [r for r in rs if r["sHi"] != "" and r["frame"] != "-1"]
    if not st: continue
    hi = [(100 * f(r["sHi"]), r) for r in st]; lo = [(100 * f(r["sLo"]), r) for r in st]
    print("\n%s, %s: over half as long again: typically %.1f%% of the cloth, at worst %s" % (key, state, np.median([v for v, _ in hi]), worst(hi, 3)))
    print("   under half its length: typically %.1f%%, at worst %s;  longest edge x%.1f, shortest x%.2f" % (np.median([v for v, _ in lo]), worst(lo, 3), max(f(r["sMax"]) for r in st), min(f(r["sMin"]) for r in st)))

# ---------------------------------------------------------------------------------------- the flat renders

def classes(im):
    a = np.asarray(im, dtype=np.int16); r = a[..., 0] > 128; g = a[..., 1] > 128; b = a[..., 2] > 128
    return {"skin": r & ~g & ~b, "trousers": ~r & g & ~b, "coat": ~r & ~g & b, "head": r & g & ~b, "inside": r & ~g & b, "fig": r | g | b}

def near(mask, rad, dy, dx):
    """true where the mask is set within rad steps in this direction"""
    out = np.zeros_like(mask)
    for k in range(1, rad + 1):
        s = np.zeros_like(mask)
        if dy > 0: s[:-k, :] = mask[k:, :]
        elif dy < 0: s[k:, :] = mask[:-k, :]
        elif dx > 0: s[:, :-k] = mask[:, k:]
        else: s[:, k:] = mask[:, :-k]
        out |= s
    return out

def ringed(inner, outer, rad=5):
    return inner & near(outer, rad, 1, 0) & near(outer, rad, -1, 0) & near(outer, rad, 0, 1) & near(outer, rad, 0, -1)

def border(a, b):
    return int(np.sum(a[:, 1:] & b[:, :-1]) + np.sum(a[:, :-1] & b[:, 1:]) + np.sum(a[1:, :] & b[:-1, :]) + np.sum(a[:-1, :] & b[1:, :]))

def perimeter(m):
    return int(np.sum(m[:, 1:] != m[:, :-1]) + np.sum(m[1:, :] != m[:-1, :]))

def smooth(m, k=9):
    """the mask blurred over k pixels and cut at half"""
    x = np.pad(m.astype(np.float32), k // 2, mode="constant")
    c = np.cumsum(np.cumsum(x, axis=0), axis=1); c = np.pad(c, ((1, 0), (1, 0)))
    h, w = m.shape
    s = c[k:k + h, k:k + w] - c[:h, k:k + w] - c[k:k + h, :w] + c[:h, :w]
    return s > (k * k) / 2.0

shots = defaultdict(list)      # (key, state) -> [(file, metrics)]
for path in sorted(glob.glob(os.path.join(D, "*.png"))):
    name = os.path.basename(path)[:-4]
    if name.startswith("worst_"): continue
    key, state, clip, frame = name.split(".")
    im = Image.open(path).convert("RGB"); W = im.width // 4
    m = {"inside": 0, "fig": 0, "tr_in_coat": 0, "skin_in_cloth": 0, "b_tc": 0, "b_st": 0, "b_sc": 0, "rag": 0.0, "rag_cloth": 0.0}
    for v in range(4):
        c = classes(im.crop((v * W, 0, (v + 1) * W, im.height)))
        m["inside"] += int(np.sum(c["inside"])); m["fig"] += int(np.sum(c["fig"]))
        m["tr_in_coat"] += int(np.sum(ringed(c["trousers"], c["coat"])))
        m["skin_in_cloth"] += int(np.sum(ringed(c["skin"], c["coat"] | c["trousers"])))
        m["b_tc"] += border(c["trousers"], c["coat"]); m["b_st"] += border(c["skin"], c["trousers"]); m["b_sc"] += border(c["skin"], c["coat"])
        body = c["fig"] & ~c["head"]             # (hair is ragged by nature)
        m["rag"] += perimeter(body) / max(perimeter(smooth(body)), 1) - 1.0
    m["rag"] /= 4.0
    shots[(key, state)].append((name, clip, m))

print()
print("=" * 100)
print("CLOTHES: the flat renders (four sides; counts are pixels, a figure is about %d of them)" % (np.median([m["fig"] for v in shots.values() for _, _, m in v]) if shots else 0))
pick = []
for (key, state), v in shots.items():
    fig = np.median([m["fig"] for _, _, m in v])
    def top(k, n=3):
        s = sorted(v, key=lambda x: -x[2][k])[:n]
        return ", ".join("%s (%s)" % (nm.split(".", 2)[2], ("%.2f" % m[k]) if isinstance(m[k], float) else m[k]) for nm, _, m in s)
    med = lambda k: float(np.median([m[k] for _, _, m in v]))
    low = lambda k: min(m[k] for _, _, m in v)
    print("\n%s, %s (%d renders)" % (key, state, len(v)))
    print("   inside showing:  typically %d px (%.2f%% of him); most: %s" % (med("inside"), 100 * med("inside") / fig, top("inside")))
    if any(m["b_tc"] for _, _, m in v):
        print("   trousers pricking through the coat: typically %d px; most: %s" % (med("tr_in_coat"), top("tr_in_coat")))
        print("   coat/trousers border: least %d, typically %d; most: %s" % (low("b_tc"), med("b_tc"), top("b_tc")))
    if any(m["b_st"] for _, _, m in v):
        print("   body pricking through cloth: typically %d px; most: %s" % (med("skin_in_cloth"), top("skin_in_cloth")))
        print("   body/trousers border: least %d, typically %d; most: %s" % (low("b_st"), med("b_st"), top("b_st")))
    print("   ragged outline:  typically %.2f; most: %s" % (med("rag"), top("rag")))
    for k in ["inside", "tr_in_coat", "skin_in_cloth", "rag"]:
        s = sorted(v, key=lambda x: -x[2][k])[0]
        if s[2][k] > 0: pick.append((key, state, k, s[0]))

if SHEETS:
    for key, state, k, name in pick:
        Image.open(os.path.join(D, name + ".png")).save(os.path.join(D, "worst_%s_%s_%s.png" % (key, state, k)))
    print("\nworst moments written as %s/worst_*.png" % D)
