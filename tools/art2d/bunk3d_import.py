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
K = 0.45                                 # пікселів гри на см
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
# --- злити з іншими меблями: перенести кольорову статистику (Lab) з готових спрайтів, темний контур, менше кольорів
import cv2
REF = ["f_bed_quilt_d45", "f_wardrobe_d45", "f_bookshelf_d45", "f_chest_iron_d45"]
def lab_stats(img):
    a = np.array(img.convert("RGBA")); m = a[..., 3] > 200
    lab = cv2.cvtColor(a[..., :3], cv2.COLOR_RGB2LAB).astype(np.float32)
    return lab[m].mean(0), lab[m].std(0)
refs = [lab_stats(Image.open(os.path.join(OUT, r + ".png"))) for r in REF]
rm = np.mean([r[0] for r in refs], 0); rs = np.mean([r[1] for r in refs], 0)
a = np.array(out.convert("RGBA")); m = a[..., 3] > 128
lab = cv2.cvtColor(a[..., :3], cv2.COLOR_RGB2LAB).astype(np.float32)
mu, sd = lab[m].mean(0), lab[m].std(0) + 1e-3
t = (lab - mu) / sd * rs + rm
lab = lab * 0.25 + t * 0.75
a[..., :3] = cv2.cvtColor(np.clip(lab, 0, 255).astype(np.uint8), cv2.COLOR_LAB2RGB)
# палітра: менше кольорів, без згладжування — як у намальованих спрайтах
rgb = Image.fromarray(a[..., :3]).quantize(colors=40, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")
a[..., :3] = np.array(rgb)
a[..., 3] = np.where(m, 255, 0)
# темний контур в 1 піксель
k = np.ones((3, 3), np.uint8)
ring = cv2.dilate(a[..., 3], k) > 0
ring &= ~m
a[ring] = (34, 22, 18, 255)
out = Image.fromarray(a)
bb2 = out.getbbox(); out = out.crop(bb2)
pc = [p * f - np.array([bb2[0], bb2[1]]) for p in pc]
w, h = out.size
ax, ay = w / 2.0, h - 1
fp = [[round(float(p[0] - ax), 1), round(float(p[1] - ay), 1)] for p in pc]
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
