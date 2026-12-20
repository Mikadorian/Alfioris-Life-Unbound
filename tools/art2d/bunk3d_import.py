"""Двоярусне ліжко, зібране в 3D з деталей автора (/home/claude/parts, /home/claude/bed3d).
Довга вісь під 45° на екрані (yaw 63.43°, нахил камери 30°) — як бічні стіни. Права стіна (лицем уліво); ліва — віддзеркалення в грі."""
import json, os, sys, math
import numpy as np
from PIL import Image
sys.path.insert(0, "/home/claude/bed3d"); sys.path.insert(0, os.path.dirname(__file__))
import bunk, nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
FURN = os.path.join(ROOT, "data", "world2d", "furniture.json")
YAW = math.degrees(math.atan(2.0))      # sin(30°)*tan(yaw)=1 → довга вісь 45° на екрані
K = 0.62                                 # пікселів гри на см
sc = bunk.bunk()
img = sc.render(YAW, 30, scale=3.0)
mn, mx, pad, scale, proj, tos = sc.last
im = Image.fromarray(img)
bb = im.getbbox(); im = im.crop(bb)
corners = [(0, 0, 0), (200, 0, 0), (200, 90, 0), (0, 90, 0)]
pc = [tos(proj(c)[0]) - np.array([bb[0], bb[1]]) for c in corners]
im = im.transpose(Image.FLIP_LEFT_RIGHT)
pc = [np.array([im.width - p[0], p[1]]) for p in pc]
f = K / 3.0
out = nbkey.shrink(im, (max(1, round(im.width * f)), max(1, round(im.height * f))))
w, h = out.size
ax, ay = w / 2.0, h - 1
fp = [[round(p[0] * f - ax, 1), round(p[1] * f - ay, 1)] for p in pc]
# права (найдальша) точка стопи на лінії стіни: край біля стіни — рядок з x найбільшим
R = max(fp, key=lambda p: p[0])
nm = "f_bunk_bed_d45"
out.save(os.path.join(OUT, nm + ".png"))
man = json.load(open(MAN)); furn = json.load(open(FURN))
man[nm] = {"size": [w, h], "anchor": [w // 2, h - 1], "kind": "furniture", "src": "author_parts_3d"}
furn[nm] = {"act": "bed", "w": w, "h": h, "base": "bunk_bed", "angled": True, "d45": True, "dside": round(-R[1], 1), "dz": 4, "foot": fp}
json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
json.dump(furn, open(FURN, "w"), ensure_ascii=False, indent=1)
print(nm, w, h, fp, furn[nm]["dside"])
