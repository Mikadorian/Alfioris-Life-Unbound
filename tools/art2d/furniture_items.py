"""Меблі як предмети (v1.3): fn_<база> у data/game/items.json з усіма виглядами (рівний, косий уліво/вправо, збоку, ззаду),
іконки 64×64 з рівного вигляду, товар у Горана й кравчині, рецепти на верстаті.
python3 tools/art2d/furniture_items.py"""
import json, os
from PIL import Image
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FU = json.load(open(os.path.join(ROOT, "data", "world2d", "furniture.json")))
SP = os.path.join(ROOT, "assets", "art2d", "sprites")
IC = os.path.join(ROOT, "assets", "ui", "icons")
FAM = [("chair", "Стілець", "Chair", 20), ("stool", "Табурет", "Stool", 10), ("table_round", "Круглий стіл", "Round table", 35),
       ("table_long", "Довгий стіл", "Long table", 45), ("desk", "Письмовий стіл", "Desk", 50), ("bookshelf", "Книжкова полиця", "Bookshelf", 55),
       ("wardrobe", "Шафа", "Wardrobe", 70), ("dresser", "Комод", "Chest of drawers", 50), ("chest_iron", "Скриня", "Chest", 40),
       ("trunk", "Дорожня скриня", "Trunk", 30), ("bed_simple", "Просте ліжко", "Simple bed", 50), ("bed_quilt", "Ліжко з ковдрою", "Quilted bed", 70),
       ("bed_red", "Ліжко з червоною ковдрою", "Red bed", 75), ("armchair", "Крісло", "Armchair", 45), ("sofa", "Диван", "Sofa", 90),
       ("barrel", "Бочка", "Barrel", 15), ("crates", "Ящики", "Crates", 15), ("candelabra", "Канделябр", "Candelabra", 25),
       ("painting", "Картина", "Painting", 60), ("mirror", "Дзеркало", "Mirror", 40), ("mirror_stand", "Дзеркало на ніжці", "Standing mirror", 55),
       ("rug_round", "Круглий килим", "Round rug", 25), ("rug_persian", "Перський килим", "Persian rug", 60), ("bear_rug", "Ведмежа шкура", "Bear rug", 80),
       ("plant", "Вазон", "Potted plant", 12), ("fern", "Папороть", "Fern", 10), ("banner", "Гобелен", "Banner", 40), ("curtains", "Штори", "Curtains", 25),
       ("grandfather_clock", "Годинник", "Grandfather clock", 120), ("china_cabinet", "Буфет зі склом", "Glass cabinet", 90),
       ("hutch", "Буфет з посудом", "Dish cupboard", 70), ("workbench", "Верстак", "Workbench", 60), ("spinning_wheel", "Прядка", "Spinning wheel", 60),
       ("log_pile", "Дрова", "Log pile", 8), ("rocking_chair", "Крісло-гойдалка", "Rocking chair", 45), ("throne", "Різьблене крісло", "Carved armchair", 150),
       ("bed_canopy", "Ліжко з балдахіном", "Canopy bed", 160), ("wall_lantern", "Бра", "Wall lantern", 20)]
EXTRA = {"armchair": ["armchair_cream_l", "armchair_cream_r"], "barrel": ["wine_barrel_f", "keg", "keg_side", "barrel_lying"], "crates": ["crates_stack", "crates_sacks"],
         "chest_iron": ["chest_side"], "bookshelf": ["bookshelf_side"], "wardrobe": ["wardrobe_side"], "workbench": ["workbench_side"],
         "grandfather_clock": ["clock_side"], "china_cabinet": ["cabinet_side"], "hutch": ["dish_cupboard", "dish_cupboard_side"],
         "table_long": ["table_end"], "mirror_stand": ["mirror_stand_side"]}
WALL = {"painting", "mirror", "banner", "curtains", "wall_lantern"}


def views(base):
    out = []
    if "f_%s_f" % base in FU:
        out.append(["f_%s_f" % base, False])
    for k, v in FU.items():
        if isinstance(v, dict) and v.get("base") == base and not k.endswith("_f") and not k.endswith("_wl") and not k.endswith("_wr"):
            out.append([k, False])
    for n in EXTRA.get(base, []):
        if "f_" + n in FU and ["f_" + n, False] not in out:
            out.append(["f_" + n, False])
    if "f_" + base in FU:
        out.append(["f_" + base, False])
        if base not in WALL and not base.startswith("rug") and base not in ("plant", "fern", "candelabra", "log_pile"):
            out.append(["f_" + base, True])
    return out


def main():
    items = json.load(open(os.path.join(ROOT, "data", "game", "items.json")))
    for base, uk, en, price in FAM:
        iid = "fn_" + base
        vs = views(base)
        items[iid] = {"icon": iid, "rarity": "uncommon" if price >= 60 else "common", "price": price, "weight": 0.5,
                      "furniture": vs, "uk": uk, "en": en}
        if base in WALL:
            items[iid]["wall"] = True
        if base.startswith("rug") or base == "bear_rug":
            items[iid]["rug"] = True
        im = Image.open(os.path.join(SP, vs[0][0] + ".png")).convert("RGBA")
        s = 56.0 / max(im.size)
        im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.NEAREST if s >= 1 else Image.BOX)
        a = im.split()[3].point(lambda v: 255 if v > 110 else 0)
        im.putalpha(a)
        I = Image.new("RGBA", (64, 64))
        I.alpha_composite(im, ((64 - im.width) // 2, (64 - im.height) // 2))
        I.save(os.path.join(IC, iid + ".png"))
    json.dump(items, open(os.path.join(ROOT, "data", "game", "items.json"), "w"), ensure_ascii=False, indent=1)
    npcs = json.load(open(os.path.join(ROOT, "data", "game", "npcs.json")))
    shop = {"trader_goran": ["fn_chair", "fn_table_round", "fn_bookshelf", "fn_wardrobe", "fn_dresser", "fn_chest_iron", "fn_bed_quilt", "fn_armchair",
                             "fn_sofa", "fn_painting", "fn_mirror", "fn_candelabra", "fn_grandfather_clock", "fn_china_cabinet", "fn_plant", "fn_throne", "fn_bed_canopy"],
            "tailor_adelin": ["fn_rug_round", "fn_rug_persian", "fn_curtains", "fn_banner", "fn_mirror_stand", "fn_spinning_wheel"],
            "hunter_orvelin": ["fn_bear_rug"], "farmer_livia": ["fn_fern"], "smith_ormond": ["fn_wall_lantern"]}
    for n, lst in shop.items():
        for x in lst:
            if x not in npcs[n]["shop"]:
                npcs[n]["shop"].append(x)
    json.dump(npcs, open(os.path.join(ROOT, "data", "game", "npcs.json"), "w"), ensure_ascii=False, indent=1)
    cr = json.load(open(os.path.join(ROOT, "data", "game", "crafting.json")))
    rec = [("fn_stool", {"wood": 1}, 0), ("fn_chair", {"wood": 2, "nails": 1}, 2), ("fn_crates", {"wood": 2}, 0), ("fn_barrel", {"wood": 3, "nails": 1}, 3),
           ("fn_table_round", {"wood": 3, "nails": 2}, 4), ("fn_chest_iron", {"wood": 3, "ingot_iron": 1}, 5), ("fn_bookshelf", {"wood": 4, "nails": 2}, 6),
           ("fn_bed_simple", {"wood": 4, "cloth": 2}, 6), ("fn_table_long", {"wood": 5, "nails": 2}, 8), ("fn_wardrobe", {"wood": 6, "nails": 3}, 10),
           ("fn_log_pile", {"wood": 4}, 0)]
    have = {r["id"] for r in cr["recipes"]}
    for rid, ings, lvl in rec:
        if rid not in have:
            r = {"id": rid, "station": "workbench", "ings": ings}
            if lvl:
                r["lvl"] = lvl
            cr["recipes"].append(r)
    json.dump(cr, open(os.path.join(ROOT, "data", "game", "crafting.json"), "w"), ensure_ascii=False, indent=1)
    print("furniture items", len(FAM))


if __name__ == "__main__":
    main()
