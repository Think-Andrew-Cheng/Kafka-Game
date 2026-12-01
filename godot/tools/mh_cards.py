"""Turn exported MetaHuman hair-card atlases (<groom>_atlas.tga) into <groom>_cards.png for Godot.
Alpha is the strand coverage (red channel); grey is a root-to-tip shade (third channel). Usage: python3 mh_cards.py DIR"""
import sys, os, glob
import numpy as np
from PIL import Image

d = sys.argv[1]
for f in sorted(glob.glob(os.path.join(d, "*_atlas.tga"))):
    a = np.asarray(Image.open(f)).astype(np.uint8)
    shade = (150 + (a[..., 2].astype(int) - 128) * 0.6).clip(60, 255).astype(np.uint8)
    im = Image.fromarray(np.dstack([shade, shade, shade, a[..., 0]]), "RGBA")
    if im.size[0] > 2048: im = im.resize((2048, 2048), Image.LANCZOS)
    out = f[:-len("_atlas.tga")] + "_cards.png"
    im.save(out)
    os.remove(f)
    print(os.path.basename(out), im.size)
