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
# рівні (передні) версії старих косих меблів: (аркуш, індекс, назва, база — старий предмет, з якого беруться висота й дія)
FRONTS = [("furn_c", 0, "bed_simple_f", "bed_simple"), ("furn_c", 1, "bed_quilt_f", "bed_quilt"), ("furn_c", 2, "bed_red_f", "bed_red"),
    ("furn_c", 5, "bed_canopy_f", "bed_canopy"), ("furn_b", 7, "bed_ornate_f", "bed_ornate"), ("furn_b", 8, "bed_canopy_red_f", "bed_canopy_red"),
    ("furn_b", 40, "bunk_bed_f", "bunk_bed"), ("furn_a", 0, "hammock_f", "hammock"), ("furn_a", 4, "crib_f", "cradle"),
    ("furn_c", 9, "wardrobe_f", "wardrobe"), ("furn_c", 10, "wardrobe_carved_f", "wardrobe_carved"), ("furn_b", 12, "dresser_f", "dresser"),
    ("furn_b", 16, "wardrobe_white_f", "wardrobe_white"), ("furn_c", 14, "china_cabinet_f", "china_cabinet"), ("furn_b", 17, "hutch_f", "hutch"),
    ("furn_c", 18, "table_long_f", "table_long"), ("furn_c", 19, "table_round_f", "table_round"), ("furn_c", 20, "table_feast_f", "table_feast"),
    ("furn_c", 23, "desk_f", "desk"), ("furn_c", 24, "desk_scroll_f", "desk_scroll"), ("furn_b", 27, "secretary_f", "secretary"),
    ("furn_c", 27, "chair_f", "chair"), ("furn_b", 31, "stool_f", "stool"), ("furn_c", 32, "throne_f", "throne"), ("furn_b", 45, "sofa_f", "sofa"),
    ("furn_c", 36, "chest_iron_f", "chest_iron"), ("furn_c", 37, "chest_gold_f", "chest_gold"), ("furn_c", 38, "trunk_f", "trunk"),
    ("furn_b", 52, "chest_strong_f", "chest_strong"), ("furn_c", 41, "barrel_f", "barrel"), ("furn_a", 15, "wine_barrel_f", "wine_barrel"),
    ("furn_a", 19, "crates_f", "crates"), ("furn_a", 21, "flour_sacks_f", "flour_sacks"),
    ("furn_c", 45, "bookshelf_f", "bookshelf"), ("furn_b", 55, "bookshelf_tall_f", "bookshelf_tall"), ("furn_b", 15, "display_case_f", "display_case"),
    ("furn_a", 59, "sword_rack_f", "sword_rack"), ("furn_a", 26, "stove_f", "stove"), ("furn_a", 30, "bread_oven_f", "bread_oven"),
    ("furn_a", 12, "kitchen_counter_f", "kitchen_counter"), ("furn_a", 37, "camp_pot_f", "camp_pot"), ("furn_a", 33, "grandfather_clock_f", "grandfather_clock"),
    ("furn_a", 41, "workbench_f", "workbench"), ("furn_a", 52, "anvil_stump_f", "anvil_stump"), ("furn_a", 48, "fountain_f", "fountain"),
    ("furn_a", 63, "folding_screen_f", "folding_screen"), ("furn_a", 44, "market_stall_f", "market_stall"), ("furn_a", 8, "stone_bench_f", "stone_bench"),
    ("furn_a", 55, "mirror_f", "mirror"), ("decor", 6, "mirror_stand_f", "mirror_stand"), ("decor", 0, "candelabra_f", "candelabra"),
    ("decor", 1, "chandelier_f", "chandelier"), ("decor", 2, "wall_lantern_f", "wall_lantern"), ("decor", 3, "oil_lamp_f", "oil_lamp"),
    ("decor", 4, "painting_f", "painting"), ("decor", 7, "rug_persian_f", "rug_persian"), ("decor", 8, "bear_rug_f", "bear_rug"),
    ("decor", 9, "banner_f", "banner"), ("decor", 10, "curtains_f", "curtains"), ("decor", 11, "hanging_plant_f", "hanging_plant")]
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
    for sheet, idx, name, base in FRONTS:
        if sheet not in keyed:
            keyed[sheet] = Image.fromarray(key(SRC + sheet + ".jpg"))
        b = furn["f_" + base]
        x, y, w, hh = BOX[sheet][idx]
        crop = keyed[sheet].crop((x, y, x + w, y + hh))
        crop = crop.crop(nbkey.bbox(crop))
        th = int(b["h"])
        out = nbkey.shrink(crop, (max(1, round(crop.width * th / float(crop.height))), th))
        nm = "f_" + name
        out.save(os.path.join(OUT, nm + ".png"))
        man[nm] = {"size": [out.width, out.height], "anchor": [out.width // 2, out.height - 1], "kind": "furniture", "src": "author_furniture_v12"}
        furn[nm] = {"act": b["act"], "w": out.width, "h": out.height, "base": base}
        made.append(name)
    # старі предмети з першого аркуша намальовані навскіс (лицем уліво-вниз): позначка для розстановки
    for k, v in furn.items():
        if isinstance(v, dict) and not v.get("base"):
            v["angled"] = True
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump(furn, open(FURN, "w"), ensure_ascii=False, indent=1)
    print("made", len(made), made)


if __name__ == "__main__":
    main()
