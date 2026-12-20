"""Двоярусні ліжка від автора (ізометрія), з листа 3869.png: вирізано в /home/claude/bunk/*_src.png.
Ставляться під бічну стіну як є (кут ≈30°, не 45°). python3 tools/art2d/bunk_import.py && python3 tools/art2d/layouts_v15.py"""
import json, os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
FURN = os.path.join(ROOT, "data", "world2d", "furniture.json")
SRC = "/home/claude/bunk/"
# кути підлоги у пікселях джерела: лівий, передній, правий (задній = л + п - пер)
ITEMS = {"f_bunk_bed_iso": (0.26, (20, 335), (275, 490), (415, 410)),
         "f_bunk_bed_iso2": (0.25, (20, 355), (300, 505), (440, 420))}
man = json.load(open(MAN)); furn = json.load(open(FURN))
for nm, (s, L, F, R) in ITEMS.items():
    im = Image.open(SRC + nm + "_src.png").convert("RGBA")
    out = nbkey.shrink(im, (round(im.width * s), round(im.height * s)))
    w, h = out.size
    ax, ay = w / 2.0, h - 1
    B = (L[0] + R[0] - F[0], L[1] + R[1] - F[1])
    pt = lambda p: [round(p[0] * s - ax, 1), round(p[1] * s - ay, 1)]
    out.save(os.path.join(OUT, nm + ".png"))
    man[nm] = {"size": [w, h], "anchor": [w // 2, h - 1], "kind": "furniture", "src": "author_bunk_iso"}
    # dside: на скільки правий кут стопи вище за низ спрайта
    furn[nm] = {"act": "bed", "w": w, "h": h, "base": "bunk_bed", "angled": True, "d45": True, "iso": True,
                "dside": round(ay - R[1] * s, 1), "dz": 4, "foot": [pt(L), pt(F), pt(R), pt(B)]}
    print(nm, w, h, furn[nm]["foot"], furn[nm]["dside"])
json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
json.dump(furn, open(FURN, "w"), ensure_ascii=False, indent=1)
