"""Інтер'єри з розрізів автора (варіант «а»: картинка як є).
python3 tools/art2d/interiors_art.py  → assets/art2d/sprites/int_<name>.png (+_lit), data/world2d/interiors.json
Розмітка підлоги/меблів — data/world2d/interiors_art.json."""
import json, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = "/home/claude/cutaways"
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
W, H = 1288, 724
# який розріз у якому будинку (індекс = порядок будинків на карті)
ASSIGN = {"home": "cottage", "bakery": "smithy", "livia": "herbal", "trader_home": "fisher", "smith": "smithy", "fisher": "fisher",
          "alchemist": "herbal", "tailor": "cottage", "hunter": "fisher", "miner": "smithy", "far": ["smithy", "fisher", "herbal"]}

def lit(img):
    a = np.asarray(img).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    m = (r > 215) & (g > 150) & (b < 140) & (r - b > 90)
    m = ndi.binary_opening(m)
    soft = ndi.gaussian_filter(m.astype(np.float32), 7)
    out = np.zeros((a.shape[0], a.shape[1], 4), np.float32)
    out[..., 0] = 255; out[..., 1] = 175; out[..., 2] = 85
    out[..., 3] = np.clip(soft * 260, 0, 120)
    out[m, :3] = a[m]; out[m, 3] = 170
    return Image.fromarray(out.astype(np.uint8), "RGBA")

def main():
    A = json.load(open(os.path.join(ROOT, "data", "world2d", "interiors_art.json")))
    mp = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
    man = json.load(open(MAN))
    for k, v in A.items():
        if k.startswith("_"):
            continue
        im = Image.open(os.path.join(SRC, v["src"] + ".jpg")).convert("RGB").resize((W, H), Image.LANCZOS)
        im.save(os.path.join(OUT, "int_%s.png" % k))
        lit(im).save(os.path.join(OUT, "int_%s_lit.png" % k))
        man["int_" + k] = {"size": [W, H], "anchor": [0, 0], "kind": "interior", "lit": True, "src": "nano_banana_cutaway"}
    origin = mp.get("interior_origin", [3200, 400])
    houses = [o for o in mp["objects"] if o["kind"] == "house"]
    out = []
    far_i = 0
    for hi, h in enumerate(houses):
        role = h.get("role", "far")
        a = ASSIGN.get(role, ASSIGN["far"])
        if isinstance(a, list):
            a = a[far_i % len(a)]; far_i += 1
        v = A[a]
        o = [origin[0] + hi * 1400, origin[1]]
        for f, fl in enumerate(v["floors"]):
            e = {"id": "int_" + a, "house": hi, "floor": f, "floors": len(v["floors"]), "role": role, "variant": h["variant"],
                 "origin": o, "size": [W, H], "draw": f == 0, "walk": fl["walk"], "colliders": [[b[0], b[1], b[2] - b[0], b[3] - b[1]] for b in fl["block"]]}
            for key in ("door", "spawn", "stairs", "arrive", "bed", "chest", "hearth"):
                if key in fl:
                    e[key] = fl[key]
            if "spawn" not in e:
                e["spawn"] = fl.get("arrive", fl["walk"][0])
            out.append(e)
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump({"interiors": out}, open(os.path.join(ROOT, "data", "world2d", "interiors.json"), "w"), ensure_ascii=False, indent=1)
    print("interiors", len(out))

if __name__ == "__main__":
    main()
