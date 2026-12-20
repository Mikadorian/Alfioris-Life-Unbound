"""Інтер'єри, варіант «б»: кімнати в тому самому прямому виді, що й світ, зібрані з кімнати автора
(nb_src/1797676879729.jpg). Підлога, стіни, камін, сходи й килим — одна картинка-оболонка; меблі —
окремі спрайти, які сортуються за висотою з гравцем (гравець заходить ЗА стіл, а не стоїть поверх нього)
і мають колізії лише в нижній частині (ніжки/основа).

python3 tools/art2d/interiors_b.py → assets/art2d/sprites/interior_h<N>_f<F>.png (+_lit),
    furn_*.png (вирізані меблі), записи в sprites.json, data/world2d/interiors.json (props для меблів).
"""
import json, os, random, sys
import numpy as np
import cv2
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(__file__))
import interiors as base          # оболонка кімнати, підлога, сходи, lit

ROOT = base.ROOT
OUT = base.OUT
MAN = base.MAN
SRC_IMG = "/home/claude/nb_src/1797676879729.jpg"
S = base.S
PROP_K = 1.25                    # реквізит світу трохи більший у кімнаті (масштаб кімнати автора)

# меблі з кімнати автора: прямокутник у джерелі + спосіб вирізання
KIT_FURN = {
    "bed":        ((112, 584, 482, 1134), "rect"),
    "nightstand": ((488, 640, 636, 830), "gc"),
    "table":      ((930, 840, 1370, 1172), "gc"),
    "chest":      ((1940, 800, 2184, 1040), "gc"),
    "woodpile":   ((1500, 628, 1672, 796), "poly", [(1504, 740), (1580, 636), (1630, 640), (1670, 730), (1660, 790), (1520, 792)]),
}


def cut_kit(im_bgr):
    res = {}
    for n, spec in KIT_FURN.items():
        (x0, y0, x1, y1), how = spec[0], spec[1]
        pad = 14
        sub = im_bgr[y0 - pad:y1 + pad, x0 - pad:x1 + pad].copy()
        m = np.zeros(sub.shape[:2], np.uint8)
        if how == "rect":
            m[pad:-pad, pad:-pad] = 255
        elif how == "poly":
            pts = np.array([(x - x0 + pad, y - y0 + pad) for x, y in spec[2]], np.int32)
            cv2.fillPoly(m, [pts], 255)
        else:
            gm = np.zeros(sub.shape[:2], np.uint8)
            bg = np.zeros((1, 65)); fg = np.zeros((1, 65))
            cv2.grabCut(sub, gm, (pad - 4, pad - 4, x1 - x0 + 8, y1 - y0 + 8), bg, fg, 8, cv2.GC_INIT_WITH_RECT)
            m = np.where((gm == 1) | (gm == 3), 255, 0).astype(np.uint8)
            m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
            k_, lab, st, _ = cv2.connectedComponentsWithStats(m)
            if k_ > 1:
                big = 1 + int(np.argmax(st[1:, 4]))
                keep = [i for i in range(1, k_) if st[i, 4] > st[big, 4] * 0.05]
                m = np.where(np.isin(lab, keep), 255, 0).astype(np.uint8)
            m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
        rgba = cv2.cvtColor(sub, cv2.COLOR_BGR2RGBA)
        rgba[..., 3] = m
        img = Image.fromarray(rgba, "RGBA")
        bb = img.getbbox()
        img = img.crop(bb)
        img = img.resize((max(1, round(img.width * S)), max(1, round(img.height * S))), Image.LANCZOS)
        a = np.asarray(img).copy()
        a[..., 3] = np.where(a[..., 3] > 110, 255, 0)
        res[n] = Image.fromarray(a, "RGBA")
    return res


def scaled_prop(name):
    p = os.path.join(OUT, name + ".png")
    img = Image.open(p).convert("RGBA")
    img = img.resize((round(img.width * PROP_K), round(img.height * PROP_K)), Image.LANCZOS)
    a = np.asarray(img).copy()
    a[..., 3] = np.where(a[..., 3] > 110, 255, 0)
    return Image.fromarray(a, "RGBA")


# що ставити в кімнаті за роллю будинку (1-й поверх); нагорі — спальня
ROLE_PROPS = {
    "home":        ["table+stools", "chest", "woodpile", "bread_basket"],
    "bakery":      ["oven_brick", "dough_table", "bread_shelf", "flour_sacks", "shop_counter", "cake_display", "chest"],
    "smith":       ["forge", "anvil", "quench", "smith_bench", "ingot_shelf", "coal_crate", "chest"],
    "tailor":      ["cloth_rack", "shop_counter", "chairs_barrel", "table+stools", "chest"],
    "fisher":      ["fish_table", "net_rack", "rod_rack", "fish_crates", "chest"],
    "hunter":      ["weapon_rack", "carp_bench", "lumber_rack", "table+stools", "chest"],
    "alchemist":   ["jar_shelf", "spice_barrels", "dough_table", "table+stools", "chest"],
    "livia":       ["veg_crates", "flour_sacks", "table+stools", "chest", "woodpile"],
    "trader_home": ["shop_counter", "veg_crates", "spice_barrels", "jar_shelf", "chest"],
    "miner":       ["tool_cabinet", "ingot_shelf", "coal_crate", "lathe", "table+stools", "chest"],
    "far":         ["table+stools", "chest", "woodpile", "chairs_barrel"],
}
UP_PROPS = ["chest", "chairs_barrel", "jar_shelf", "tool_cabinet", "bread_basket"]
WALL_PROPS = {"bread_shelf", "jar_shelf", "ingot_shelf", "tool_cabinet", "weapon_rack", "net_rack", "rod_rack",
              "cloth_rack", "woodpile", "oven_brick", "forge", "lumber_rack", "spice_barrels", "flour_sacks", "fish_crates"}


class RoomB(base.Room):
    def build_b(self, kit, props_img):
        r = self.r
        im = self.im
        mods = r.randint(3, 4) if self.floor == 0 else r.randint(2, 3)
        if self.role in ("bakery", "smith", "trader_home"):
            mods = 4
        pw = base.plain_wall(im)
        opts = [base.crop(im, "wall_shelf"), base.crop(im, "wall_window"), pw]
        walls = [opts[r.choice([0, 1, 1, 2]) if i else r.choice([0, 1])] for i in range(mods)]
        side_l = base.crop(im, "side_l"); side_r = base.crop(im, "side_r")
        sw = side_l.width
        W = sum(w.width for w in walls) + sw * 2
        wall_h = walls[0].height
        depth = r.randint(175, 215) if self.floor == 0 else r.randint(150, 185)
        front = base.crop(im, "front"); door = base.crop(im, "door")
        Ht = wall_h + depth + front.height
        H = Ht + (door.height - front.height if self.floor == 0 else 0)
        canvas = Image.new("RGBA", (W, H), (14, 12, 16, 255))
        ft = base.flat_floor(im)
        for y in range(wall_h - 6, Ht, ft.height):
            for x in range(sw, W - sw, ft.width):
                canvas.paste(ft, (x, y))
        x = sw
        for w in walls:
            canvas.paste(w, (x, 0)); x += w.width
        sh = Image.new("RGBA", (W, 18), (0, 0, 0, 0))
        dsh = ImageDraw.Draw(sh)
        for i in range(18):
            dsh.line((0, i, W, i), fill=(0, 0, 0, int(90 * (1 - i / 18.0))))
        canvas.alpha_composite(sh, (0, wall_h))
        wy = wall_h
        self.colliders += [[0, 0, W, wy - 4], [0, 0, sw + 2, H], [W - sw - 2, 0, sw + 2, H]]
        fy = Ht - front.height
        for xx in range(0, W, front.width):
            canvas.paste(front, (xx, fy))
        cx = W // 2
        if self.floor == 0:
            canvas.paste(door, (cx - door.width // 2, fy))
            gap = 50
            self.colliders += [[0, fy + 4, cx - gap // 2, front.height + 40], [cx + gap // 2, fy + 4, W - cx - gap // 2, front.height + 40],
                               [cx - gap // 2, H - 4, gap, 20]]
            self.data["door"] = [cx, H - 18]
            self.data["spawn"] = [cx, fy - 16]
        else:
            self.colliders.append([0, fy + 4, W, front.height + 40])
            self.data["spawn"] = [cx, fy - 20]
        canvas.paste(side_l, (0, 0)); canvas.paste(side_r, (W - sw, 0))
        self.rects.append((0, fy - 10, W, H))
        self.rects.append((cx - 34, fy - 70, cx + 34, H))           # прохід від дверей
        fb = (sw + 4, wy, W - sw - 4, fy - 6)                       # підлога
        props = []

        def free(box, pad=6):
            return not self.occupied(box, pad) and box[0] >= fb[0] and box[2] <= fb[2] and box[1] >= wy - 70 and box[3] <= fb[3]

        def add_prop(name, img, x, y, flip=False, col=None):
            """x,y — лівий верхній кут у кімнаті. Колізія — нижня смуга (основа) меблів."""
            box = (int(x), int(y), int(x) + img.width, int(y) + img.height)
            self.rects.append(box)
            ch = max(10, int(img.height * (col if col else 0.38)))
            self.colliders.append([box[0] + int(img.width * 0.08), box[3] - ch, int(img.width * 0.84), ch - 2])
            props.append({"sprite": name, "pos": [box[0] + img.width // 2, box[3]], "flip": flip})
            return box

        # камін у кутку (на 1-му поверсі; частина стіни — в оболонці)
        hearth_left = r.random() < 0.5
        if self.floor == 0 and self.role not in ("smith", "bakery"):
            hm = base.crop(im, "hearth", flip=hearth_left)
            hx = sw if hearth_left else W - sw - hm.width
            hy = wy + round((884 - base.WALL_Y1) * S) - hm.height
            canvas.alpha_composite(base.feather(base.match_floor(hm), 3), (hx, hy))
            self.rects.append((hx, hy, hx + hm.width, hy + hm.height))
            self.colliders.append([hx, wy - 10, hm.width, hy + hm.height - wy + 4])
            self.data["hearth"] = [hx + hm.width // 2 + (14 if hearth_left else -14), hy + hm.height + 18]
        # ліжко (вдома, у фермерки, у дальніх хатах — і на 1-му; нагорі — завжди)
        want_bed = self.floor == 1 or not self.multi
        if want_bed:
            nb = 1 if self.floor == 0 else r.randint(1, 2)
            side_left = not hearth_left
            bx = sw + 4 if side_left else W - sw - 4 - kit["bed"].width
            for i in range(nb):
                bimg = kit["bed"] if side_left else kit["bed"].transpose(Image.FLIP_LEFT_RIGHT)
                by = wy - 26
                b = add_prop("furn_bed", bimg, bx, by, flip=not side_left, col=0.72)
                if i == 0:
                    self.data["bed"] = [b[2] + 14 if side_left else b[0] - 14, b[1] + bimg.height // 2 + 6]
                ns = kit["nightstand"]
                nx = b[2] + 3 if side_left else b[0] - ns.width - 3
                if free((nx, wy - 20, nx + ns.width, wy - 20 + ns.height), 0):
                    add_prop("furn_nightstand", ns, nx, wy - 20 + (bimg.height // 3 - ns.height // 2 if False else 0), col=0.4)
                bx = (b[2] + ns.width + 10) if side_left else (b[0] - ns.width - 10 - bimg.width)
        # сходи (у тій же зоні, що й у v0.5)
        if self.multi:
            stw = 62
            for tries in range(80):
                sx = r.randint(fb[0] + 6, fb[2] - stw - 6)
                box = (sx, wy - 110, sx + stw, wy + 10) if self.floor == 0 else (sx, wy + 2, sx + stw, wy + 70)
                if not self.occupied(box, pad=10):
                    st = base.stairs(ft, up=self.floor == 0)
                    canvas.alpha_composite(st, (box[0], box[1] if self.floor == 0 else wy + 2))
                    self.rects.append((box[0] - 6, box[1], box[2] + 6, box[3] + 34))
                    if self.floor == 0:
                        self.colliders.append([box[0], wy - 20, stw, 22])
                        self.data["stairs"] = [sx + stw // 2, wy + 22]
                    else:
                        self.colliders.append([box[0], wy, stw, 38])
                        self.data["stairs"] = [sx + stw // 2, wy + 52]
                    break
        # меблі за роллю
        lst = list(ROLE_PROPS.get(self.role, ROLE_PROPS["far"])) if self.floor == 0 else r.sample(UP_PROPS, 3)
        if self.floor == 1 and "chest" not in lst:
            lst[0] = "chest"
        for name in lst:
            if name == "table+stools":
                tb = kit["table"]
                st_img = scaled_prop("stool")
                tw = tb.width + 2 * st_img.width + 8
                for tries in range(60):
                    tx = r.randint(fb[0] + 10, max(fb[0] + 10, fb[2] - tw - 10))
                    ty = r.randint(wy + 40, max(wy + 40, fb[3] - tb.height - 20))
                    if free((tx, ty, tx + tw, ty + tb.height), 10):
                        add_prop("furn_table", tb, tx + st_img.width + 4, ty, col=0.35)
                        add_prop("furn_stool", st_img, tx, ty + tb.height - st_img.height - 2, col=0.4)
                        add_prop("furn_stool", st_img, tx + tw - st_img.width, ty + tb.height - st_img.height - 2, col=0.4)
                        break
                continue
            if name == "chest":
                ch = kit["chest"]
                for tries in range(80):
                    cx_ = r.randint(fb[0], fb[2] - ch.width)
                    cy_ = wy - 10 + r.randint(0, 8) if tries < 40 else r.randint(wy, fb[3] - ch.height - 20)
                    if free((cx_, cy_, cx_ + ch.width, cy_ + ch.height), 6):
                        b = add_prop("furn_chest", ch, cx_, cy_, col=0.5)
                        self.data["chest"] = [b[0] + ch.width // 2, b[3] + 12]
                        break
                continue
            if name == "woodpile":
                img = kit["woodpile"]; spr = "furn_woodpile"
            else:
                img = scaled_prop(name); spr = "furn_" + name
                props_img[spr] = img
            on_wall = name in WALL_PROPS
            for tries in range(80):
                px = r.randint(fb[0], max(fb[0], fb[2] - img.width))
                py = (wy - img.height // 2 + r.randint(-2, 6)) if (on_wall and tries < 50) else r.randint(wy + 10, max(wy + 10, fb[3] - img.height))
                if free((px, py, px + img.width, py + img.height), 8):
                    add_prop(spr, img, px, py, col=0.45 if on_wall else 0.4)
                    break
        if self.floor == 0 and "chest" not in self.data:
            self.data["chest"] = [fb[0] + 40, wy + 30]
        # килим — запечений у підлогу там, де вільно
        rg = base.crop(im, "rug")
        for tries in range(30):
            rx = r.randint(fb[0], fb[2] - rg.width)
            ry = r.randint(wy + 30, max(wy + 30, fb[3] - rg.height))
            if not self.occupied((rx, ry, rx + rg.width, ry + rg.height), pad=0):
                canvas.alpha_composite(base.feather(base.match_floor(rg), 9).convert("RGBA"), (rx, ry))
                break
        self.data["size"] = [W, H]
        self.data["colliders"] = [[int(round(v)) for v in c] for c in self.colliders]
        self.data["props"] = props
        return canvas


def main():
    im = Image.open(SRC_IMG).convert("RGB")
    base.FLOOR_MEAN = np.asarray(base.flat_floor(im)).reshape(-1, 3).mean(0)
    kit = cut_kit(cv2.imread(SRC_IMG))
    mp = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
    man = json.load(open(MAN))
    origin = mp.get("interior_origin", [3200, 400])
    houses = [o for o in mp["objects"] if o["kind"] == "house"]
    out = []
    props_img = {"furn_stool": scaled_prop("stool")}
    for k, v in kit.items():
        props_img["furn_" + k] = v
    for hi, h in enumerate(houses):
        floors = 2 if h["variant"] in base.TWO_STORY else 1
        for f in range(floors):
            room = RoomB(im, 1000 + hi, floors, f, h.get("role", "far"))
            img = room.build_b(kit, props_img)
            name = "interior_h%d_f%d" % (hi, f)
            img.save(os.path.join(OUT, name + ".png"))
            base.make_lit(img).save(os.path.join(OUT, name + "_lit.png"))
            man[name] = {"size": list(img.size), "anchor": [0, 0], "kind": "interior", "lit": True, "src": "author_room_variant_b"}
            d = room.data
            d.update({"id": name, "house": hi, "floor": f, "floors": floors, "role": h.get("role", "far"),
                      "variant": h["variant"], "origin": [origin[0] + hi * 900, origin[1] + f * 700]})
            out.append(d)
    for n, img in props_img.items():
        img.save(os.path.join(OUT, n + ".png"))
        man[n] = {"size": list(img.size), "anchor": [img.width // 2, img.height - 1], "kind": "furniture", "src": "author_room_kit"}
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump({"interiors": out, "_variant": "b"}, open(os.path.join(ROOT, "data", "world2d", "interiors.json"), "w"),
              ensure_ascii=False, indent=1)
    print("interiors:", len(out), "props sprites:", len(props_img))


if __name__ == "__main__":
    main()
