"""Глибина меблів для пристиковки до стіни (v1.3).
dz    — на скільки (у px гри) низ рівного предмета нижче за лінію задньої стіни, щоб його задній край торкався стіни;
dside — на скільки задній кут косого предмета (правий край спрайта) вищий за низ спрайта.
python3 tools/art2d/furniture_depth.py"""
import json, os
import numpy as np
from PIL import Image
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FP = os.path.join(ROOT, "data", "world2d", "furniture.json")
SP = os.path.join(ROOT, "assets", "art2d", "sprites")
THIN = ("candelabra", "plant", "fern", "grandfather_clock", "clock", "mirror_stand", "oil_lamp", "coat_rack", "hat_stand", "sword_rack",
        "weapon_rack", "plant_stand", "map_easel", "spinning_wheel", "folding_screen", "screen", "log_pile", "brazier")
TALL = ("wardrobe", "bookshelf", "hutch", "china_cabinet", "display_case", "cabinet", "dish_cupboard", "secretary")
BED = ("bed", "bunk", "hammock", "crib", "cradle")


def main():
    F = json.load(open(FP))
    for k, v in F.items():
        if not isinstance(v, dict) or not k.startswith("f_"):
            continue
        name = k[2:]
        h = float(v["h"])
        if any(t in name for t in THIN):
            dz = 3
        elif any(t in name for t in TALL):
            dz = 5
        elif any(t in name for t in BED):
            dz = round(h * 0.32)
        else:
            dz = round(min(16, max(5, h * 0.22)))
        if v.get("d45"):
            continue
        v["dz"] = int(dz)
        a = np.array(Image.open(os.path.join(SP, k + ".png")).convert("RGBA"))[..., 3] > 100
        cols = np.nonzero(a.any(0))[0]
        if len(cols):
            right = a[:, cols[-1] - 2: cols[-1] + 1]
            rows = np.nonzero(right.any(1))[0]
            v["dside"] = int(a.shape[0] - 1 - rows[-1]) if len(rows) else 0
    json.dump(F, open(FP, "w"), ensure_ascii=False, indent=1)
    print("depths ok")


if __name__ == "__main__":
    main()
