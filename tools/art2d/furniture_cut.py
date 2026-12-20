"""Нарізка аркуша меблів автора (nb_src/furniture.jpg, сітка 10×10) → assets/art2d/sprites/f_<name>.png.
Висота кожного предмета в грі задана вручну (на аркуші предмети нормовані під клітинку, а в кімнаті — ні)."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
SRC = "/home/claude/nb_src/furniture.jpg"
# (назва, висота в грі, тип взаємодії)
GRID = [
 [("bed_simple",40,"bed"),("bed_quilt",44,"bed"),("bed_red",44,"bed"),("bed_canopy",62,"bed"),("bed_ornate",48,"bed"),("bed_canopy_red",64,"bed"),("bunk_bed",60,"bed"),("bed_green",44,"bed"),("hammock",34,"bed"),("cradle",30,"look")],
 [("wardrobe",72,"store"),("wardrobe_carved",74,"store"),("dresser",42,"store"),("wardrobe_white",72,"store"),("china_cabinet",72,"store"),("corner_cupboard",70,"store"),("hutch",66,"store"),("herb_dresser",46,"store"),("nightstand",28,"store"),("coat_rack",56,"look")],
 [("table_round",32,"table"),("table_small",32,"table"),("table_long",34,"table"),("desk",38,"read"),("desk_scroll",38,"read"),("secretary",54,"read"),("table_low",26,"table"),("table_stone",36,"table"),("table_feast",40,"eat"),("side_table",34,"lamp")],
 [("chair",40,"sit"),("chair_tall",46,"sit"),("stool",24,"sit"),("armchair",42,"sit"),("throne",52,"sit"),("bench",30,"sit"),("sofa",40,"sit"),("rocking_chair",42,"sit"),("bar_stool",32,"sit"),("stone_bench",28,"sit")],
 [("chest_iron",32,"store"),("chest_gold",34,"store"),("trunk",30,"store"),("crates",42,"store"),("barrel",36,"drink"),("wine_barrel",40,"drink"),("flour_sacks",34,"store"),("trunk_long",30,"store"),("laundry",30,"wash"),("chest_strong",32,"store")],
 [("bookshelf",52,"read"),("bookshelf_tall",74,"read"),("book_ledge",28,"read"),("map_easel",54,"map"),("sword_rack",44,"look"),("dish_rack",40,"look"),("hat_stand",54,"look"),("display_case",64,"store"),("plant_stand",46,"plant"),("pot_rack",40,"cook")],
 [("fireplace",56,"fire"),("stove",48,"cook"),("bread_oven",52,"cook"),("brazier",34,"fire"),("sink",44,"wash"),("kitchen_counter",40,"cook"),("bar_counter",44,"drink"),("camp_pot",48,"cook"),("corner_shelf",62,"store"),("fireplace_brick",58,"fire")],
 [("candelabra",48,"lamp"),("chandelier",40,"lamp"),("wall_lantern",30,"lamp"),("oil_lamp",26,"lamp"),("grandfather_clock",76,"clock"),("mantel_clock",30,"clock"),("painting",40,"look"),(None,0,None),("mirror",44,"mirror"),("mirror_stand",58,"mirror")],
 [("rug_small",22,"rug"),("rug_round",28,"rug"),("rug_persian",30,"rug"),("bear_rug",30,"rug"),("tapestry",54,"look"),("banner",56,"look"),("curtains",54,"look"),("hanging_sign",38,"look"),("table_runner",24,"rug"),("quilt_wall",44,"look")],
 [("fern",40,"plant"),("plant",46,"plant"),("hanging_plant",44,"plant"),("workbench",46,"craft"),("anvil_stump",38,"craft"),("spinning_wheel",48,"craft"),("fountain",54,"drink"),("folding_screen",56,"look"),("market_stall",62,"look"),("log_pile",32,"wood")],
]

def main():
    im = Image.open(SRC).convert("RGB")
    W, H = im.size
    rgba = nbkey.key(im)
    objs = nbkey.objects(rgba, min_area=300, merge=3)
    cw, ch = W / 10.0, H / 10.0
    cells = {}
    for b in objs:
        cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
        c, r = int(cx // cw), int(cy // ch)
        cells.setdefault((r, c), []).append(b)
    man = json.load(open(MAN))
    meta = {}
    missing = []
    for r in range(10):
        for c in range(10):
            name, hgt, act = GRID[r][c]
            if not name:
                continue
            bs = cells.get((r, c))
            if not bs:
                missing.append(name); continue
            x0 = min(b[0] for b in bs); y0 = min(b[1] for b in bs); x1 = max(b[2] for b in bs); y1 = max(b[3] for b in bs)
            crop = rgba.crop((x0, y0, x1, y1))
            hgt = int(round(hgt * {"bed": 1.75, "rug": 1.9, "table": 1.35, "eat": 1.35, "sit": 1.3}.get(act, 1.25)))   # меблі в кімнатах-оболонках v0.8
            w = max(1, round(crop.width * hgt / crop.height))
            out = nbkey.shrink(crop, (w, hgt))
            nm = "f_" + name
            out.save(os.path.join(OUT, nm + ".png"))
            man[nm] = {"size": [out.width, out.height], "anchor": [out.width // 2, out.height - 1], "kind": "furniture", "src": "author_furniture_sheet"}
            meta[nm] = {"act": act, "w": out.width, "h": out.height}
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump(meta, open(os.path.join(ROOT, "data", "world2d", "furniture.json"), "w"), ensure_ascii=False, indent=1)
    print("cut", len(meta), "missing", missing)

if __name__ == "__main__":
    main()
