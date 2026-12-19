# Швидкий попередній перегляд зони (без Godot): земля + спрайти, відсортовані за Y.
# Використовує ту саму логіку вибору спрайтів, що й scripts/world2d/world2d.gd (sprite_for).
import json, os, sys
from PIL import Image
HERE = os.path.dirname(__file__)
ROOT = os.path.join(HERE, "..", "..")
M = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
MANI = json.load(open(os.path.join(ROOT, "assets", "art2d", "sprites.json")))
SP = os.path.join(ROOT, "assets", "art2d", "sprites")

def sprite_for(o, season, i):
    k = o["kind"]
    if k == "house":
        return "house_%s_%d_%s" % (o["variant"], o["w"], season)
    if k == "tree":
        v = o["variant"]
        if v.startswith("oak_"):
            return "tree_oak%d_%s" % ("abc".index(v[-1]), season)
        n = 2 if v == "apple" else 3
        return "tree_%s%d_%s" % (v, (o["x"] * 7 + o["y"] * 3) % n, season)
    if k == "bush":
        return "bush%d_%s" % ((o["x"] + o["y"]) % 3, season)
    if k == "rock":
        return "rock2_0_%s" % season if o.get("size", 1) == 2 else "rock1_%d_%s" % ((o["x"] + o["y"]) % 3, season)
    if k == "crop_bed":
        return "crop_%s_%s" % (o["item"], season)
    if k == "flowerbush":
        return "flowerbush%d_%s" % ((o["x"] // 7) % 2, season)
    if k == "leafpile":
        return None if season != "autumn" else "leafpile%d" % ((o["x"] + o["y"]) % 3)
    if k == "pumpkin":
        return None if season != "autumn" else "pumpkin%d" % ((o["x"] + o["y"]) % 3)
    if k in ("lamp", "barrel", "crate", "sack", "tomato", "scarecrow", "well", "stall", "herb", "boat", "sign_bread"):
        return "%s_%s" % (k, season)
    return None

def fences(o, season):
    out = []
    g = o.get("gate")
    for x in range(o["x0"], o["x1"], 30):
        for side, y in (("top", o["y0"]), ("bottom", o["y1"])):
            if g and g[0] == side and g[1] <= x + 15 <= g[2]:
                continue
            out.append(("fence_h_" + season, x, y))
    for y in range(o["y0"] + 14, o["y1"], 14):
        out.append(("fence_v_" + season, o["x0"], y))
        out.append(("fence_v_" + season, o["x1"], y))
    return out

def compose(season, crop=None):
    g = Image.open(os.path.join(ROOT, "assets", "art2d", "ground_%s.png" % season)).convert("RGBA")
    items = []
    for i, o in enumerate(M["objects"]):
        if o["kind"] == "fence_rect":
            for n, x, y in fences(o, season):
                items.append((y, n, x, y))
            continue
        n = sprite_for(o, season, i)
        if n and n in MANI:
            items.append((o["y"], n, o["x"], o["y"]))
    if season == "winter":
        items.append((1010, "snowman", 1420, 1010))
    for a, b in M["rivers"]:
        items.append((M["waterfall_y"] - 30, "ledge_" + season, (a + b) // 2, M["waterfall_y"]))
    items.sort()
    cache = {}
    for _, n, x, y in items:
        if n not in cache:
            cache[n] = Image.open(os.path.join(SP, n + ".png"))
        im = cache[n]
        ax, ay = MANI[n]["anchor"]
        g.alpha_composite(im, (int(x - ax), int(y - ay)))
    if crop:
        g = g.crop(crop)
    return g

if __name__ == "__main__":
    s = sys.argv[1] if len(sys.argv) > 1 else "autumn"
    out = sys.argv[2] if len(sys.argv) > 2 else "/tmp/preview.png"
    compose(s, (640, 420, 1920, 1140)).convert("RGB").save(out)
