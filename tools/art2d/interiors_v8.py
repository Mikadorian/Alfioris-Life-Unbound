"""Інтер'єри v0.8: нові оболонки будинків автора (фронтальний розріз із галереєю) + меблі з аркуша автора.
python3 tools/art2d/interiors_v8.py
Вхід: tools/art2d/shells_src/shell_<x>.jpg, data/world2d/shells.json (розмітка), data/world2d/house_layouts.json (меблі),
      data/world2d/furniture.json (тип взаємодії кожного предмета).
Вихід: assets/art2d/sprites/int8_<x>.png (+_lit), int8_<x>_p<N>/_r<N>.png (стовпи й поруччя, що закривають гравця),
       data/world2d/interiors.json."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from interiors_art import lit
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
SRC = os.path.join(os.path.dirname(__file__), "shells_src")
W0, H0 = 1288, 724          # розмітка в shells.json / house_layouts.json — у цьому кадрі
K = 0.86                    # кімната трохи менша за кадр, щоб гравець і меблі були в масштабі будинку
W, H = round(W0 * K), round(H0 * K)


def sc(v):
    if isinstance(v, list):
        return [sc(x) for x in v]
    return int(round(v * K))


def main():
    shells = json.load(open(os.path.join(ROOT, "data", "world2d", "shells.json")))
    lay = json.load(open(os.path.join(ROOT, "data", "world2d", "house_layouts.json")))
    furn = json.load(open(os.path.join(ROOT, "data", "world2d", "furniture.json")))
    mp = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
    man = json.load(open(MAN))
    # 1. оболонки й накладки
    for k, s in shells.items():
        if k.startswith("_"):
            continue
        for key in ("walk0", "walk1", "stairs0", "arrive0", "stairs1", "arrive1", "door", "spawn", "pillars", "rails", "fires", "blocks"):
            s[key] = sc(s[key])
        s["wall_vis"] = {sd: sc(v) for sd, v in s.get("wall_vis", {}).items()}
        s["stairs_poly"] = sc(s.get("stairs_poly", []))
        s["landing"] = sc(s.get("landing", []))
        s["banisters"] = [sc(b) for b in s.get("banisters", [])]
        s["occluders"] = [{"poly": sc(o["poly"]), "y": sc(o["y"])} for o in s.get("occluders", [])]
        s["gallery_no"] = [sc(r) for r in s.get("gallery_no", [])]
        if s.get("replace_blocks"):
            old, new = s["replace_blocks"]
            old = sc(old)
            s["blocks"] = [b for b in s["blocks"] if b != old] + [sc(b) for b in new]
        im = Image.open(os.path.join(SRC, s["src"] + ".jpg")).convert("RGB").resize((W, H), Image.LANCZOS)
        name = "int8_" + k
        im.save(os.path.join(OUT, name + ".png"))
        lit(im).save(os.path.join(OUT, name + "_lit.png"))
        man[name] = {"size": [W, H], "anchor": [0, 0], "kind": "interior", "lit": True, "src": "author_house_shell"}
        ov = []
        rgba = im.convert("RGBA")
        for i, (x0, x1, by) in enumerate(s["pillars"]):
            top = sc(150)
            c = rgba.crop((x0, top, x1, by + 2))
            n = "%s_p%d" % (name, i)
            c.save(os.path.join(OUT, n + ".png"))
            man[n] = {"size": list(c.size), "anchor": [0, by - top], "kind": "overlay"}
            ov.append({"sprite": n, "pos": [x0, by]})
        for i, (x0, y0, x1, y1) in enumerate(s["rails"]):
            c = rgba.crop((x0, y0, x1, y1))
            n = "%s_r%d" % (name, i)
            c.save(os.path.join(OUT, n + ".png"))
            man[n] = {"size": list(c.size), "anchor": [0, y1 - y0], "kind": "overlay"}
            ov.append({"sprite": n, "pos": [x0, y1]})
        # поруччя сходів і каміни/печі: вирізані з малюнка за контуром, сортуються за глибиною
        from PIL import ImageDraw
        def cut(poly, n, sort_y):
            xs = [q[0] for q in poly]; ys = [q[1] for q in poly]
            x0, y0, x1, y1 = int(min(xs)), int(min(ys)), int(max(xs)) + 1, int(max(ys)) + 1
            c = rgba.crop((x0, y0, x1, y1))
            m = Image.new("L", c.size, 0)
            ImageDraw.Draw(m).polygon([(q[0] - x0, q[1] - y0) for q in poly], fill=255)
            c.putalpha(m)
            c.save(os.path.join(OUT, n + ".png"))
            man[n] = {"size": list(c.size), "anchor": [0, sort_y - y0], "kind": "overlay"}
            return {"sprite": n, "pos": [x0, sort_y]}
        for i, b in enumerate(s["banisters"]):
            e = cut(b, "%s_b%d" % (name, i), int(max(q[1] for q in b)))
            e["banister"] = True
            ov.append(e)
        for i, o in enumerate(s["occluders"]):
            ov.append(cut(o["poly"], "%s_o%d" % (name, i), int(o["y"])))
        s["_ov"] = ov
    # 2. будинки
    origin = mp.get("interior_origin", [3200, 400])
    houses = [o for o in mp["objects"] if o["kind"] == "house"]
    out = []
    far_i = 0
    for hi, h in enumerate(houses):
        role = h.get("role", "far")
        sk = lay["shell_for_role"].get(role, lay["shell_for_role"]["far"])
        lk = role
        if isinstance(sk, list):
            sk = sk[far_i % len(sk)]; far_i += 1
            lk = "far_" + sk
        s = shells[sk]
        o = [origin[0] + hi * 1400, origin[1]]
        props = []
        cols = [list(b) for b in s["blocks"]]
        for x0, x1, by in s["pillars"]:
            cols.append([x0 + 2, by - 12, x1 - x0 - 4, 12])
        main_chest = None
        store_n = 0
        rows = [(r, 0) for r in lay[lk]] + [(r, 1) for r in lay.get(lk + "@1", [])]
        for row, flr in rows:
            sp, x, y = row[0], sc(row[1]), sc(row[2])
            opts = row[3:]
            if "skip" in opts:
                continue
            fn = "f_" + sp
            if fn not in furn:
                print("no sprite", fn); continue
            fm = furn[fn]
            p = {"sprite": fn, "pos": [x, y], "flip": "flip" in opts, "act": fm["act"]}
            if fm.get("base"):
                p["base"] = fm["base"]
            if fm.get("face"):
                f = fm["face"]
                if "flip" in opts and f in ("l", "r"):
                    f = "r" if f == "l" else "l"
                p["face"] = f
            if "wall" in opts or fm.get("wall"):
                p["layer"] = "wall"
            elif "rug" in opts or fm["act"] == "rug":
                p["layer"] = "rug"
            else:
                cw = int(fm["w"] * 0.8); ch = int(min(14, max(6, fm["h"] * 0.3)))
                if flr == 1:
                    ch = 4          # галерея вузька: предмет під стіною займає лише смужку біля неї
                if fm.get("foot"):
                    sg = -1 if "flip" in opts else 1
                    p["colpoly"] = [[round(x + sg * q[0], 1), round(y + q[1], 1)] for q in fm["foot"]]
                else:
                    p["col"] = [x - cw // 2, y - ch, cw, ch]      # окремо від стін: меблі в домі можна переставляти
            if fm["act"] == "store":
                if "main" in opts and main_chest is None:
                    p["id"] = "chest_h%d_f0" % hi
                    main_chest = p
                else:
                    p["id"] = "store_h%d_%d" % (hi, store_n); store_n += 1
            else:
                p["id"] = "%s_h%d_%d" % (fm["act"], hi, len(props))
            if flr == 1:
                p["floor"] = 1
            props.append(p)
        base = {"id": "int8_" + sk, "house": hi, "floors": 2, "role": role, "variant": h["variant"], "shell": sk,
                "origin": o, "size": [W, H]}
        # увесь будинок фізичний: підлога + сходи + майданчик + галерея — одна зона ходьби
        from shapely.geometry import Polygon
        from shapely.ops import unary_union
        parts = [Polygon(s["walk0"]), Polygon(s["walk1"])]
        if len(s["stairs_poly"]) >= 3:
            parts.append(Polygon(s["stairs_poly"]))
        if len(s["landing"]) >= 3:
            parts.append(Polygon(s["landing"]))
        u = unary_union([q.buffer(0.5, join_style=2) for q in parts])
        if u.geom_type != "Polygon":
            print("WARN walk union not connected", sk, u.geom_type)
            u = max(u.geoms, key=lambda g: g.area)
        walk = [[int(round(x)), int(round(y))] for x, y in list(u.exterior.coords)[:-1]]
        fire_sort = []
        for fp in s["fires"]:
            fy = 0
            for o in s["occluders"]:
                if Polygon(o["poly"]).buffer(4).contains(__import__("shapely.geometry", fromlist=["Point"]).Point(fp[0], fp[1])):
                    fy = int(o["y"]) + 1
            fire_sort.append(fy)
        e0 = dict(base, floor=0, draw=True, walk=walk, walk_ground=s["walk0"], gallery=s["walk1"], colliders=cols, door=s["door"],
                  spawn=s["spawn"], stairs_poly=s["stairs_poly"], props=props, overlays=s["_ov"], fires=s["fires"], fire_sort=fire_sort,
                  wall_vis=s["wall_vis"], back_y=s["walk0"][0][1], gallery_no=s["gallery_no"])
        if main_chest:
            e0["chest_main"] = main_chest["id"]
        out += [e0]
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump({"interiors": out, "_variant": "v8_shells"}, open(os.path.join(ROOT, "data", "world2d", "interiors.json"), "w"), ensure_ascii=False, indent=1)
    print("interiors", len(out))


if __name__ == "__main__":
    main()
