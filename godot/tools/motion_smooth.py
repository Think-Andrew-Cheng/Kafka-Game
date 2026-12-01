#!/usr/bin/env python3
"""Reads what scripts/motion_trace.gd wrote down (tools/trace_scenes.sh) and says what moves stiffly.

    python3 tools/motion_smooth.py video/trace [scene ...] [--all] [--min=N]

For everything that moved while the picture was up (the camera, each character and his bones, every other thing):
  snap        it is somewhere else from one frame to the next: much further than it moves in the frames around it
  dead stop   it was travelling steadily and is standing still a frame later (and dead start, the other way round)
  even speed  it travels at one unchanging speed for 0.4 s or more and begins or ends dead: a machine's motion
  turn        the same three for turning (the camera's direction, a thing's own rotation)
  face        a face's blend shape jumps by more than half its range in one frame (blinks are left out)
  clip        how far a character's bones jump on the frame his clip changes
Times are seconds into the scene as it is in the video, then the time in the whole video.
By default a thing is listed once with its worst moment and how often; --all lists every moment.
"""
import math, os, re, sys
from collections import defaultdict
import numpy as np

FPS = 30.0
ORDER = ["open", "tour", "prep", "straps", "battery", "gears", "steer", "verdict", "town", "boat"]
ARGS = [a for a in sys.argv[1:] if not a.startswith("--")]
EVERY = "--all" in sys.argv
D = ARGS[0]
PICK = ARGS[1:] or [s for s in ORDER if os.path.exists(os.path.join(D, s + ".trace"))]


def read(path):
    T = {"t": [], "black": [], "cam": {}, "root": defaultdict(dict), "bone": defaultdict(lambda: defaultdict(dict)),
         "node": defaultdict(dict), "vis": defaultdict(list), "face": defaultdict(lambda: defaultdict(list)), "name": {}}
    f = -1
    for ln in open(path, errors="replace"):
        p = ln.split()
        if not p: continue
        k = p[0]
        if k == "F":
            f += 1; T["t"].append(float(p[2])); T["black"].append(float(p[3]))
        elif k == "N": T["node"][int(p[1])][f] = [float(x) for x in p[2:9]]
        elif k == "B": T["bone"][p[1]][p[2]][f] = (float(p[3]), float(p[4]), float(p[5]))
        elif k == "H": T["root"][p[1]][f] = (float(p[2]), float(p[3]), float(p[4]), float(p[5]), p[6])
        elif k == "C": T["cam"][f] = [float(x) for x in p[1:7]]
        elif k == "V": T["vis"][int(p[1])].append((f, int(p[2])))
        elif k == "S": T["face"][int(p[1])][p[2]].append((f, float(p[3])))
        elif k == "#": T["name"][int(p[1])] = " ".join(p[2:])
        elif k == "@": T["name"][int(p[1])] = T["name"].get(int(p[1]), "") + "  [" + " ".join(p[2:]) + "]"
    T["n"] = f + 1
    return T


def dense(d, n, width):
    """{frame: values} -> array over every frame it existed in, holding its place between the frames it moved in"""
    a = np.full((n, width), np.nan)
    for f, v in d.items(): a[f, :] = v[:width]
    first = min(d); last_v = None
    for f in range(first, n):
        if np.isnan(a[f, 0]): a[f, :] = last_v
        else: last_v = a[f, :].copy()
    return a


def find(pos, ok, floor_snap, floor_speed, unit="m"):
    """pos: (n, k) with nan where it is not there; ok: frames that count. -> [(kind, frame, size, text)]"""
    n = len(pos); out = []
    step = np.linalg.norm(pos[1:] - pos[:-1], axis=1); step = np.concatenate([[np.nan], step])     # step[f]: f-1 -> f
    good = ok & np.roll(ok, 1) & ~np.isnan(step)
    sp = step * FPS
    for f in np.nonzero(good)[0]:
        lo, hi = max(1, f - 6), min(n, f + 7)
        around = [step[g] for g in range(lo, hi) if g != f and good[g]]
        if len(around) < 4: continue
        med = float(np.median(around))
        if step[f] > floor_snap and step[f] > 5.0 * max(med, floor_snap / 20.0):
            out.append(("snap", f, float(step[f]), "%.1f c%s in one frame (around it %.2f)" % (step[f] * 100, unit, med * 100)))
    # dead stops and starts: steady for four frames one side, still the other
    for f in range(5, n - 5):
        if not all(good[f - 4:f + 5]): continue
        before = sp[f - 4:f]; after = sp[f:f + 4]
        if before.min() > floor_speed and before.min() > 0.75 * before.max() and after.max() < 0.12 * before.mean():
            out.append(("dead stop", f, float(before.mean()), "from %.2f %s/s to rest in one frame" % (before.mean(), unit)))
        if after.min() > floor_speed and after.min() > 0.75 * after.max() and before.max() < 0.12 * after.mean():
            out.append(("dead start", f, float(after.mean()), "from rest to %.2f %s/s in one frame" % (after.mean(), unit)))
    # even speed: at least 12 frames within 2% of one speed
    f = 1
    while f < n - 12:
        if not good[f] or sp[f] < floor_speed: f += 1; continue
        g = f
        while g + 1 < n and good[g + 1] and abs(sp[g + 1] - sp[f]) < 0.02 * sp[f]: g += 1
        if g - f + 1 >= 12:
            dead_in = f >= 2 and good[f - 1] and sp[f - 1] < 0.3 * sp[f]
            dead_out = g + 1 < n and good[g + 1] and sp[g + 1] < 0.3 * sp[f]
            if dead_in or dead_out:
                out.append(("even speed", f, float(sp[f]) * (g - f + 1) / FPS, "%.2f %s/s for %.1f s, %s" % (sp[f], unit, (g - f + 1) / FPS,
                            "begins and ends dead" if dead_in and dead_out else ("begins dead" if dead_in else "ends dead"))))
        f = g + 1
    return out


def angles(q):
    """(n,4) quaternions -> (n,1) of turning accumulated, in degrees (so that find() can treat it as a place)"""
    n = len(q); acc = np.full((n, 1), np.nan); total = 0.0; last = None
    for f in range(n):
        if np.isnan(q[f, 0]): last = None; continue
        if last is not None:
            d = abs(float(np.dot(q[f], last))); total += math.degrees(2.0 * math.acos(min(1.0, d)))
        acc[f, 0] = total; last = q[f]
    return acc


def report(scene, T, start, offset):
    n = T["n"]; black = np.array(T["black"])
    up = black < 0.85
    # the frames the film cut on: the camera is somewhere else altogether
    cam = dense(T["cam"], n, 6) if T["cam"] else np.full((n, 6), np.nan)
    cut = np.zeros(n, bool)
    for f in range(1, n):
        if np.isnan(cam[f, 0]) or np.isnan(cam[f - 1, 0]): continue
        turn = math.degrees(max(abs(math.remainder(cam[f, 3] - cam[f - 1, 3], math.tau)), abs(cam[f, 4] - cam[f - 1, 4])))
        if np.linalg.norm(cam[f, :3] - cam[f - 1, :3]) > 0.6 or turn > 25.0: cut[f] = True
    ok = up.copy()
    ok[:max(0, start)] = False                 # (before the scene proper begins: not in the video)
    for f in np.nonzero(cut)[0]: ok[max(0, f - 1):f + 2] = False
    finds = []          # (what, kind, frame, size, text)

    def add(what, res):
        for kind, f, size, text in res: finds.append((what, kind, f, size, text))

    # the camera
    add("camera, its place", find(cam[:, :3], ok, 0.04, 0.10))
    yaw = np.unwrap(np.nan_to_num(cam[:, 3]))
    aim = np.degrees(np.stack([yaw, cam[:, 4]], axis=1)); aim[np.isnan(cam[:, 0])] = np.nan
    add("camera, its direction", find(aim, ok, 1.5, 6.0, "deg"))
    add("camera, its lens", find(cam[:, 5:6], ok, 0.8, 3.0, "deg"))
    visible_cuts = [f for f in np.nonzero(cut)[0] if up[f] and up[f - 1]]
    # characters
    for key, rd in T["root"].items():
        root = np.full((n, 4), np.nan); clip = [""] * n
        for f, v in rd.items(): root[f, :] = v[:4]; clip[f] = v[4]
        there = ok & ~np.isnan(root[:, 0])
        add("%s, where he stands" % key, find(root[:, :3], there, 0.05, 0.15))
        fy = np.degrees(np.unwrap(np.nan_to_num(root[:, 3])))[:, None]; fy[np.isnan(root[:, 0])] = np.nan
        add("%s, the way he faces" % key, find(fy, there, 4.0, 25.0, "deg"))
        for bn, bd in T["bone"][key].items():
            b = np.full((n, 3), np.nan)
            for f, v in bd.items(): b[f, :] = v
            # (a bone's place was noted a frame late) in his own frame: against where he stood, turned back by how he faced
            b = np.roll(b, -1, axis=0); b[-1, :] = np.nan
            rel = b - root[:, :3]
            c = np.cos(-root[:, 3]); s = np.sin(-root[:, 3])
            loc = np.stack([rel[:, 0] * c + rel[:, 2] * s, rel[:, 1], -rel[:, 0] * s + rel[:, 2] * c], axis=1)
            name = bn.replace("Bip01_", "").replace("_", " ").replace("Bip01", "hips")
            res = find(loc, there & ~np.isnan(loc[:, 0]), 0.05, 0.30)
            # the frame a clip changes: how far this bone jumped
            for kind, f, size, text in res:
                changed = any(clip[g] != clip[g - 1] and clip[g] and clip[g - 1] for g in range(max(1, f - 2), min(n, f + 3)))
                finds.append(("%s, %s" % (key, name), kind, f, size, text + (" (as his clip changes: %s -> %s)" % (clip[max(0, f - 3)], clip[min(n - 1, f + 2)]) if changed else "")))
    # everything else
    for nid, nd in T["node"].items():
        if len(nd) < 3: continue
        a = dense(nd, n, 7)
        seen = np.ones(n, bool)
        events = sorted(T["vis"].get(nid, []))
        if events:
            state = not bool(events[0][1]) if events[0][0] > 0 else False
            e = 0; cur = False
            for f in range(n):
                while e < len(events) and events[e][0] <= f: cur = bool(events[e][1]); e += 1
                seen[f] = cur
        here = ok & seen & ~np.isnan(a[:, 0])
        what = "thing %d (%s) at (%.1f, %.1f, %.1f)" % (nid, T["name"].get(nid, "?").split("/")[-1][:60], *a[min(nd), :3])
        add(what + ", its place", find(a[:, :3], here, 0.03, 0.08))
        add(what + ", its turning", find(angles(a[:, 3:7]), here, 6.0, 25.0, "deg"))
    # faces
    for nid, shapes in T["face"].items():
        for nm, seq in shapes.items():
            if "blink" in nm.lower() or "eyelook" in nm.lower(): continue      # (a blink and a glance are that fast in life)
            last = None
            for f, v in seq:
                if last is not None and f - last[0] == 1 and abs(v - last[1]) > 0.5 and ok[f]:
                    finds.append(("face %d, %s" % (nid, nm), "face", f, abs(v - last[1]), "%.2f -> %.2f in one frame" % (last[1], v)))
                last = (f, v)

    def when(f):
        s = (f - start) / FPS
        return "%6.2f s  (%d:%04.1f)" % (s, int((offset + s) // 60), (offset + s) % 60)

    print("=" * 110)
    print("%s: %d frames, %.1f s; cuts with the picture up at %s" % (scene, n, n / FPS, ", ".join(when(f).strip() for f in visible_cuts) or "none"))
    if EVERY:
        for what, kind, f, size, text in sorted(finds, key=lambda x: x[2]): print("  %s  %-10s %s: %s" % (when(f), kind, what, text))
        return
    by = defaultdict(list)
    for what, kind, f, size, text in finds: by[(what, kind)].append((size, f, text))
    for kind in ["snap", "dead stop", "dead start", "even speed", "face"]:
        rows = [(max(v), len(v), what) for (what, k), v in by.items() if k == kind]
        if not rows: continue
        print("  -- %s" % kind)
        for (size, f, text), count, what in sorted(rows, key=lambda r: -r[0][0])[:40]:
            print("     %s  %s: %s%s" % (when(f), what, text, "  (%d times)" % count if count > 1 else ""))


starts = {}
for s in PICK:
    log = os.path.join(D, s + ".log"); st = 0
    if os.path.exists(log):
        m = re.search(r"\[film\] start frame (\d+)", open(log, errors="replace").read())
        if m: st = int(m.group(1))
    starts[s] = st
# when each scene begins in the whole video: from the scenes' own lengths, in order
offsets = {}; at = 0.0
for s in ORDER:
    offsets[s] = at
    log = os.path.join(D, s + ".log")
    if os.path.exists(log):
        txt = open(log, errors="replace").read()
        a = re.search(r"\[film\] start frame (\d+)", txt); b = re.search(r"\[film\] end frame (\d+)", txt)
        if a and b: at += (int(b.group(1)) + 4 - int(a.group(1))) / FPS
for s in PICK:
    report(s, read(os.path.join(D, s + ".trace")), starts[s], offsets.get(s, 0.0))
