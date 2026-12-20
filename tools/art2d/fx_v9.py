"""Спис, стріли, сплеск води, тріски (аркуш автора fx.png, 1536×1024). python3 tools/art2d/fx_v9.py"""
import json, os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
ICONS = os.path.join(ROOT, "assets", "ui", "icons")
HELD = os.path.join(ROOT, "assets", "art2d", "held")
k = nbkey.key(Image.open("/home/claude/src09/fx.png").convert("RGB"), "magenta")
man = json.load(open(os.path.join(OUT, "..", "sprites.json")))

def obj(box):
    c = k.crop(box); b = c.getbbox(); return c.crop(b)

def strip(name, boxes, h):
    fr = [obj(b) for b in boxes]
    fr = [nbkey.shrink(f, (max(1, round(f.width * h / max(f.height, 1))), h)) for f in fr]
    w = max(f.width for f in fr)
    s = Image.new("RGBA", (w * len(fr), h), (0, 0, 0, 0))
    for i, f in enumerate(fr):
        s.alpha_composite(f, (i * w + (w - f.width) // 2, 0))
    s.save(os.path.join(OUT, name + ".png"))
    man[name] = {"size": [w, h], "anchor": [w // 2, h // 2], "kind": "fx", "hframes": len(fr), "src": "author_fx"}

def single(path, box, size):
    f = obj(box); s = max(f.width, f.height)
    sq = Image.new("RGBA", (s, s), (0, 0, 0, 0)); sq.alpha_composite(f, ((s - f.width) // 2, (s - f.height) // 2))
    nbkey.shrink(sq, (size, size)).save(path)

# стріли: вниз, вгору, ліворуч, праворуч — у грі як окремі спрайти (довжина 22 px)
for n, b in zip(["down", "up", "left", "right"], [(150, 290, 240, 500), (440, 290, 530, 500), (660, 360, 880, 440), (930, 360, 1180, 440)]):
    f = obj(b); L = 22
    sc = L / float(max(f.width, f.height))
    nbkey.shrink(f, (max(1, round(f.width * sc)), max(1, round(f.height * sc)))).save(os.path.join(OUT, "arrow_%s.png" % n))
    im = Image.open(os.path.join(OUT, "arrow_%s.png" % n))
    man["arrow_" + n] = {"size": list(im.size), "anchor": [im.width // 2, im.height // 2], "kind": "fx"}
# спис: іконка й предмет у руці
single(os.path.join(ICONS, "spear_iron.png"), (1250, 30, 1500, 260), 64)
single(os.path.join(HELD, "spear_iron.png"), (1250, 30, 1500, 260), 30)
strip("splash_anim", [(70, 520, 320, 720), (420, 520, 700, 720), (800, 520, 1090, 720), (1200, 580, 1460, 720)], 26)
strip("chips_wood", [(60, 750, 330, 990), (420, 750, 710, 990)], 30)
strip("chips_stone", [(810, 750, 1100, 1000), (1180, 750, 1490, 1000)], 30)
json.dump(man, open(os.path.join(OUT, "..", "sprites.json"), "w"), ensure_ascii=False, indent=1, sort_keys=True)
print("ok")
