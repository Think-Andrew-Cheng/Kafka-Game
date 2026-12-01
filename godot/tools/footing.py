#!/usr/bin/env python3
"""Does everyone stand on what is seen under him?

    TRACE_ARGS=--tracefooting OUT=video/trace_foot tools/trace_scenes.sh [scene ...]
    python3 tools/footing.py video/trace_foot [scene ...]

The game asks Terrain.ground_at for the height of the ground. That is where it BELIEVES the ground to be; a floor that
is drawn somewhere else (the pier's boards once lay 25 to 52 cm lower, with gaps of 45 cm between its sections) makes
people stand in the air without any of the game's own checks noticing. scripts/motion_trace.gd, with --tracefooting,
writes down five times a second how high the highest DRAWN surface is under each character and under each of his
ankles (G lines), and under the camera (E lines). This reads them and says:

  root        where he stands is more than 6 cm over or under what is drawn there, for 0.4 s or more
  no floor    nothing is drawn under him within 1.5 m (he stands over a hole, or over water)
  foot        a foot that is down (its ankle within 15 cm of his standing height) has nothing drawn under it within
              15 cm: a foot set on a gap
  sunk        the lower ankle is under 5 cm over what is drawn (a sole 4 cm or more inside it), for 0.4 s or more
  eye         the camera's height over what is drawn under it, by the values it takes (standing is about 1.66 m,
              the cane chair and the boat lower): anything else is listed

Lying and sitting people are left out of the first four (they are not on their feet); so is anyone while the picture
is faded out or white.
"""
import sys, os, glob, collections

d = sys.argv[1] if len(sys.argv) > 1 else "video/trace_foot"
pick = sys.argv[2:]
ORDER = ["open", "tour", "prep", "straps", "battery", "gears", "steer", "verdict", "town", "boat"]
files = sorted(glob.glob(os.path.join(d, "*.trace")), key=lambda p: ORDER.index(os.path.basename(p)[:-6]) if os.path.basename(p)[:-6] in ORDER else 99)
total = collections.Counter()


def runs(samples, gap=0.45):
    """[(t, text)] -> [(t0, t1, n, first text)] of samples no more than `gap` seconds apart"""
    out = []
    for t, text in samples:
        if out and t - out[-1][1] <= gap:
            out[-1][1] = t; out[-1][2] += 1
        else:
            out.append([t, t, 1, text])
    return out


for path in files:
    scene = os.path.basename(path)[:-6]
    if pick and scene not in pick:
        continue
    t = 0.0; black = 0.0
    flags = collections.defaultdict(list)       # (kind, who) -> [(t, text)]
    eyes = []
    stand = collections.defaultdict(list)       # who -> lower ankle over the seen surface, while standing
    seen_who = set()
    for line in open(path, errors="replace"):
        if line.startswith("F "):
            p = line.split(); t = float(p[2]); black = float(p[3]); continue
        if black > 0.5:
            continue
        if line.startswith("E "):
            x, y, z, s = map(float, line.split()[1:5])
            eyes.append((t, x, y, z, s)); continue
        if not line.startswith("G "):
            continue
        p = line.split()
        who, clip, lying = p[1], p[2], p[3] == "1"
        x, y, z, s0 = map(float, p[4:8])
        seen_who.add(who)
        if lying or "sit" in clip or "lie" in clip:
            continue
        at = "(%.2f, %.2f, %.2f) %s" % (x, y, z, clip)
        if s0 < y - 1.5:
            flags[("no floor", who)].append((t, at + ": nothing drawn under him" + ("" if s0 < -900 else " down to %.2f" % s0)))
        elif abs(y - s0) > 0.06:
            flags[("root", who)].append((t, at + ": stands %+.0f cm from what is drawn (%.3f)" % ((y - s0) * 100, s0)))
        if len(p) >= 16:
            feet = [tuple(map(float, p[8:12])), tuple(map(float, p[12:16]))]
            low = None
            for side, (fx, fy, fz, fs) in zip("LR", feet):
                over = fy - fs
                if fy - y < 0.15 and fs < y - 0.15:
                    flags[("foot", who)].append((t, at + ": %s foot down at (%.2f, %.2f) with nothing under it down to %.2f" % (side, fx, fz, fs)))
                if fs > y - 0.15:
                    low = over if low is None else min(low, over)
            if low is not None:
                stand[who].append(low)
                if low < 0.05:
                    flags[("sunk", who)].append((t, at + ": lower ankle %.0f cm over what is drawn" % (low * 100)))
    print("== %s  (%.0f s; on their feet at some time: %s)" % (scene, t, ", ".join(sorted(k for k in stand if stand[k])) or "nobody"))
    for who in sorted(stand):
        v = sorted(stand[who])
        if len(v) >= 5:
            print("   %-10s lower ankle over what is drawn: median %.1f cm, lowest %.1f, 95%% under %.1f  (%d samples)" % (who, v[len(v) // 2] * 100, v[0] * 100, v[int(len(v) * 0.95)] * 100, len(v)))
    for (kind, who) in sorted(flags):
        need = 1 if kind in ("foot", "no floor") else 2
        rr = [r for r in runs(flags[(kind, who)]) if r[2] >= need]
        if not rr:
            continue
        total[kind] += len(rr)
        print("   %-8s %-10s %d time(s)" % (kind, who, len(rr)))
        for t0, t1, n, text in rr[:8]:
            print("        %6.1f-%6.1f s  %s" % (t0, t1, text))
        if len(rr) > 8:
            print("        ... and %d more" % (len(rr) - 8))
    # the camera
    if eyes:
        hist = collections.Counter()
        for (tt, x, y, z, s) in eyes:
            hist[round((y - s) * 10) / 10 if s > -900 else None] += 1
        common = ", ".join("%s m: %.0f s" % ("nothing under it" if k is None else "%.1f" % k, n * 0.2) for k, n in sorted(hist.items(), key=lambda kv: -kv[1])[:7])
        print("   eye over what is drawn under it: " + common)
        odd = [(tt, "(%.2f, %.2f, %.2f) eye %.2f m over %.2f" % (x, y, z, y - s, s)) for (tt, x, y, z, s) in eyes if s > -900 and (y - s > 1.85 or y - s < 0.7)]
        rr = [r for r in runs(odd) if r[2] >= 3]
        if rr:
            total["eye"] += len(rr)
            for t0, t1, n, text in rr[:6]:
                print("   eye      %6.1f-%6.1f s  %s" % (t0, t1, text))
print()
print("in all: " + (", ".join("%s %d" % kv for kv in sorted(total.items())) or "nothing to report"))
