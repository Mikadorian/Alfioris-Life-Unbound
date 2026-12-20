"""Меблі v1.2: нові аркуші автора (20.12.2026) з видами збоку, ззаду й на бокових стінах.
python3 tools/art2d/furniture_v12.py
Вхід: /home/claude/src10/{furn_a,furn_b,furn_c,decor}.jpg (пурпуровий фон) + /home/claude/furnwork/boxes.json
      (рамки предметів у порядку рядок -> колонка).
Вихід: assets/art2d/sprites/f_<назва>.png, доповнення data/world2d/furniture.json і sprites.json.
Масштаб: висоту «головного» вигляду групи задано вручну (як у furniture_cut.py), інші вигляди тієї ж групи
мають той самий коефіцієнт — тож бокова шафа такої ж висоти, як і передня.
face: куди дивиться предмет (l — уліво, r — управо, up — спиною до глядача) — для сидіння."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
sys.path.insert(0, "/home/claude")
from tools_cut import key

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
FURN = os.path.join(ROOT, "data", "world2d", "furniture.json")
SRC = "/home/claude/src10/"
BOX = json.load(open("/home/claude/furnwork/boxes.json"))
F = 1.25   # той самий загальний множник, що й у v0.8

# група: (аркуш, індекс «головного» вигляду, його висота в грі в пікселях (як у такого ж предмета v0.8), [(індекс, назва, дія, face, base)])
GROUPS = [
    ("furn_c", 9, 90, [(12, "wardrobe_side", "store", "", "wardrobe")]),
    ("furn_c", 14, 90, [(16, "cabinet_side", "store", "", "china_cabinet")]),
    ("furn_c", 18, 46, [(21, "table_end", "table", "", "table_long")]),
    ("furn_c", 23, 48, [(25, "secretary_side", "read", "l", "secretary"), (26, "secretary_side_r", "read", "r", "secretary")]),
    ("furn_c", 27, 52, [(29, "chair_up", "sit", "up", "chair"), (30, "chair_l", "sit", "l", "chair"), (31, "chair_r", "sit", "r", "chair")]),
    ("furn_c", 32, 68, [(33, "throne_up", "sit", "up", "throne"), (34, "throne_r", "sit", "r", "throne"), (35, "throne_l", "sit", "l", "throne")]),
    ("furn_c", 36, 40, [(39, "chest_side", "store", "", "chest_iron")]),
    ("furn_c", 41, 50, [(43, "barrel_lying", "drink", "", "wine_barrel")]),
    ("furn_c", 45, 65, [(48, "bookshelf_side", "read", "", "bookshelf")]),
    ("furn_c", 50, 72, [(50, "dish_cupboard", "store", "", "dish_cupboard"), (52, "dish_cupboard_side", "store", "", "dish_cupboard")]),
    ("furn_c", 1, 77, [(3, "bed_quilt_side", "bed", "", "bed_quilt"), (4, "bed_red_side", "bed", "", "bed_red")]),
    ("furn_c", 5, 108, [(7, "bed_canopy_side", "bed", "", "bed_canopy")]),
    ("furn_b", 45, 52, [(47, "sofa_up", "sit", "up", "sofa"), (48, "armchair_cream_r", "sit", "r", "armchair"), (49, "armchair_cream_l", "sit", "l", "armchair")]),
    ("furn_b", 40, 105, [(43, "bunk_bed_side", "bed", "", "bunk_bed")]),
    ("furn_a", 12, 50, [(12, "prep_counter", "cook", "", "kitchen_counter"), (14, "prep_counter_side", "cook", "", "kitchen_counter")]),
    ("furn_a", 15, 50, [(15, "keg", "drink", "", "barrel"), (17, "keg_side", "drink", "", "barrel")]),
    ("furn_a", 19, 52, [(20, "crates_stack", "store", "", "crates"), (21, "crates_sacks", "store", "", "flour_sacks")]),
    ("furn_a", 26, 60, [(28, "stove_side", "cook", "", "stove")]),
    ("furn_a", 33, 95, [(35, "clock_side", "clock", "", "grandfather_clock")]),
    ("furn_a", 41, 58, [(43, "workbench_side", "craft", "l", "workbench")]),
    ("furn_a", 55, 72, [(57, "mirror_stand_side", "mirror", "", "mirror_stand")]),
    ("furn_a", 59, 55, [(59, "weapon_rack", "look", "", "sword_rack"), (61, "weapon_rack_side", "look", "", "sword_rack")]),
    ("furn_a", 63, 70, [(65, "screen_side", "look", "", "folding_screen")]),
    ("furn_a", 6, 40, [(6, "cradle_rock", "look", "", "cradle")]),
    ("furn_a", 8, 36, [(9, "stone_bench_carved", "sit", "", "stone_bench")]),
    # декор: рядок 0 — спереду, 2 — на правій бічній стіні, 3 — на лівій (12 колонок у рядку)
    ("decor", 4, 50, [(28, "painting_wr", "look", "", "painting"), (40, "painting_wl", "look", "", "painting")]),
    ("decor", 9, 70, [(33, "banner_wr", "look", "", "banner"), (45, "banner_lion_wl", "look", "", "banner")]),
    ("decor", 10, 68, [(34, "curtains_wr", "look", "", "curtains"), (46, "curtains_wl", "look", "", "curtains")]),
    ("decor", 2, 38, [(26, "sconce_wr", "lamp", "", "wall_lantern"), (38, "sconce_wl", "lamp", "", "wall_lantern")]),
]
WALL = {"painting_wr", "painting_wl", "banner_wr", "banner_lion_wl", "curtains_wr", "curtains_wl", "sconce_wr", "sconce_wl"}


def main():
    man = json.load(open(MAN))
    furn = json.load(open(FURN))
    keyed = {}
    made = []
    for sheet, front, h, views in GROUPS:
        if sheet not in keyed:
            keyed[sheet] = Image.fromarray(key(SRC + sheet + ".jpg"))
        im = keyed[sheet]
        fx, fy, fw, fh = BOX[sheet][front]
        k = h / float(fh)
        for idx, name, act, face, base in views:
            x, y, w, hh = BOX[sheet][idx]
            crop = im.crop((x, y, x + w, y + hh))
            crop = crop.crop(nbkey.bbox(crop))
            size = (max(1, round(crop.width * k)), max(1, round(crop.height * k)))
            out = nbkey.shrink(crop, size)
            nm = "f_" + name
            out.save(os.path.join(OUT, nm + ".png"))
            man[nm] = {"size": [out.width, out.height], "anchor": [out.width // 2, out.height - 1], "kind": "furniture", "src": "author_furniture_v12"}
            e = {"act": act, "w": out.width, "h": out.height, "base": base}
            if face:
                e["face"] = face
            if name in WALL:
                e["wall"] = True
            furn[nm] = e
            made.append(name)
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump(furn, open(FURN, "w"), ensure_ascii=False, indent=1)
    print("made", len(made), made)


if __name__ == "__main__":
    main()
