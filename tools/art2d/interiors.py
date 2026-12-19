"""Генератор інтер'єрів: випадкові кімнати з «набору» (шматки кімнати автора — стіни, підлога, меблі).

Запуск: python3 tools/art2d/interiors.py
Для кожного будинку з data/world2d/kavasato.json будується 1 або 2 поверхи (двоповерхові дизайни — 2),
зерно = номер будинку (кімнати стабільні між запусками й збереженнями).
Вихід: assets/art2d/sprites/interior_h<N>_f<F>.png (+ _lit), записи в sprites.json,
       data/world2d/interiors.json — розміри, двері, ліжко, вогнище, скриня, сходи, колізії, позиція у світі.
Коли автор дасть окремий аркуш меблів/плиток — замінити KIT нижче на вирізки з нього.
"""
import json, os, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(__file__))
import nbkey

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/nb_src"
S = 0.2257          # пікселі джерела (2304×1728) → пікселі гри (як у кімнаті 520×390)

# прямокутники у джерелі (x0, y0, x1, y1)
KIT = {
    "wall_shelf":  (110, 80, 810, 710),
    "wall_window": (810, 80, 1500, 710),
    "floor":       (1400, 1120, 2180, 1540),
    "side_l":      (56, 80, 124, 1664),
    "side_r":      (2180, 80, 2250, 1664),
    "front":       (200, 1540, 800, 1664),
    "door":        (920, 1540, 1390, 1728),
    "bed":         (116, 584, 480, 1132),
    "nightstand":  (488, 596, 636, 820),
    "table":       (790, 816, 1514, 1172),
    "hearth":      (1664, 0, 2200, 884),
    "woodpile":    (1496, 624, 1672, 800),
    "chest":       (1940, 800, 2184, 1040),
    "rug":         (900, 1216, 1392, 1496),
}
WALL_Y0 = 80          # верх стіни у джерелі
WALL_Y1 = 710         # лінія підлоги біля стіни


def flat_floor(im):
    """Плитка підлоги з рівним освітленням і без швів."""
    c = np.asarray(im.crop((1400, 1120, 2180, 1540)).convert("RGB")).astype(np.float32)
    lum = c.mean(-1, keepdims=True)
    low = ndi.gaussian_filter(lum, (40, 40, 0))
    c = c / np.maximum(low, 1) * lum.mean()
    # безшов по горизонталі/вертикалі (зсув на півперіоду + змішування біля країв)
    h, w, _ = c.shape
    r = np.roll(np.roll(c, h // 2, 0), w // 2, 1)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.minimum(np.minimum(xx, w - 1 - xx) / (w * 0.2), np.minimum(yy, h - 1 - yy) / (h * 0.2))
    m = np.clip(d, 0, 1)[..., None]
    c = c * m + r * (1 - m)
    t = Image.fromarray(np.clip(c, 0, 255).astype(np.uint8), "RGB")
    return t.resize((round(w * S), round(h * S)), Image.BOX)


FLOOR_MEAN = None


def match_floor(img):
    """Яскравість вирізки меблів підганяється під плитку підлоги (за кільцем по краю вирізки)."""
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    ring = np.concatenate([a[:3].reshape(-1, 3), a[-3:].reshape(-1, 3), a[:, :3].reshape(-1, 3), a[:, -3:].reshape(-1, 3)])
    k = FLOOR_MEAN / np.maximum(ring.mean(0), 1)
    k = np.clip(k, 0.6, 1.5)
    out = np.clip(a * k, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGB")


def crop(im, name, flip=False):
    c = im.crop(KIT[name])
    if flip:
        c = c.transpose(Image.FLIP_LEFT_RIGHT)
    w, h = c.size
    return c.resize((max(1, round(w * S)), max(1, round(h * S))), Image.BOX)


def feather(img, px=7):
    """М'які краї вирізки меблів (фон — така сама підлога, шов стає непомітним)."""
    a = Image.new("L", img.size, 255)
    d = ImageDraw.Draw(a)
    w, h = img.size
    for i in range(px):
        v = int(255 * (i + 1) / (px + 1))
        d.rectangle((i, i, w - 1 - i, h - 1 - i), outline=v)
    out = img.convert("RGBA")
    out.putalpha(a)
    return out


def plain_wall(im):
    """Модуль стіни без вікна: вікно закривається каменем із сусідньої ділянки."""
    c = im.crop(KIT["wall_window"]).copy()
    patch = im.crop((880, 200, 1000, 530))         # камінь ліворуч від вікна
    for x in range(1000 - 810, 1300 - 810, patch.width):
        c.paste(patch, (x, 200 - 80))
    return c.resize((round(c.width * S), round(c.height * S)), Image.BOX)


def stairs(floor_tile, up=True, w=62, h=120):
    """Дерев'яні сходи (домальовані: у наборі їх немає). up — сходи вгору вздовж стіни; інакше — отвір униз."""
    ft = np.asarray(floor_tile.convert("RGB")).astype(int)
    base = np.array(ft.reshape(-1, 3).mean(0))
    lite = lambda k: tuple(int(min(255, c * k)) for c in base) + (255,)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if up:
        steps = 8
        d.rectangle((6, 0, w - 7, 10), fill=(20, 15, 14, 255))          # отвір нагорі
        for i in range(steps):
            y0 = int(10 + i * (h - 10) / steps)
            y1 = int(10 + (i + 1) * (h - 10) / steps) - 1
            k = 0.78 + i * 0.06                                          # нижні сходинки світліші
            d.rectangle((6, y0, w - 7, y1), fill=lite(k))
            d.line((6, y0, w - 7, y0), fill=lite(k * 1.25))               # ребро сходинки
            d.line((6, y1, w - 7, y1), fill=lite(k * 0.5))                # тінь під ребром
        for x in (0, w - 6):                                             # тятиви
            d.rectangle((x, 0, x + 5, h - 1), fill=lite(0.55))
            d.line((x, 0, x, h - 1), fill=lite(0.35))
        d.rectangle((0, h - 4, w - 1, h - 1), fill=lite(0.45))
    else:
        hh = 64
        d.rectangle((0, 0, w - 1, hh), fill=(16, 12, 11, 255))
        for i in range(4):
            y = 8 + i * 13
            d.rectangle((8, y, w - 9, y + 9), fill=lite(0.62 - i * 0.1))
            d.line((8, y, w - 9, y), fill=lite(0.8 - i * 0.1))
        d.rectangle((0, hh - 5, w - 1, hh), fill=lite(0.8))               # поручень
        d.rectangle((0, 0, 4, hh), fill=lite(0.7))
        d.rectangle((w - 5, 0, w - 1, hh), fill=lite(0.7))
        img = img.crop((0, 0, w, hh + 1))
    return img


class Room:
    def __init__(self, im, seed, floors_total, floor, role):
        self.r = random.Random(seed * 31 + floor)
        self.im = im
        self.floor = floor
        self.role = role
        self.multi = floors_total > 1
        self.rects = []          # зайняте (x0,y0,x1,y1) у координатах кімнати
        self.colliders = []
        self.data = {}

    def occupied(self, box, pad=4):
        x0, y0, x1, y1 = box
        for a in self.rects:
            if x0 < a[2] + pad and x1 > a[0] - pad and y0 < a[3] + pad and y1 > a[1] - pad:
                return True
        return False

    def build(self):
        r = self.r
        im = self.im
        mods = r.randint(2, 4) if self.role != "far" else r.randint(2, 3)
        if self.floor == 1:
            mods = max(2, mods - 1 + r.randint(0, 1))
        walls = []
        pw = plain_wall(im)
        opts = [crop(im, "wall_shelf"), crop(im, "wall_window"), pw]
        for i in range(mods):
            walls.append(opts[r.choice([0, 1, 1, 2]) if i else r.choice([0, 1])])
        side_l = crop(im, "side_l")
        side_r = crop(im, "side_r")
        sw = side_l.width
        W = sum(w.width for w in walls) + sw * 2
        wall_h = walls[0].height
        depth = r.randint(150, 240) if self.floor == 0 else r.randint(140, 200)
        front = crop(im, "front")
        door = crop(im, "door")
        Ht = wall_h + depth + front.height
        H = Ht + (door.height - front.height if self.floor == 0 else 0)
        canvas = Image.new("RGBA", (W, H), (14, 12, 16, 255))
        # підлога
        ft = flat_floor(im)
        for y in range(wall_h - 6, Ht, ft.height):
            for x in range(sw, W - sw, ft.width):
                canvas.paste(ft, (x, y))
        # стіни
        x = sw
        for w in walls:
            canvas.paste(w, (x, 0))
            x += w.width
        # тінь стіни на підлозі
        sh = Image.new("RGBA", (W, 18), (0, 0, 0, 0))
        dsh = ImageDraw.Draw(sh)
        for i in range(18):
            dsh.line((0, i, W, i), fill=(0, 0, 0, int(90 * (1 - i / 18.0))))
        canvas.alpha_composite(sh, (0, wall_h))
        wy = wall_h            # лінія підлоги біля задньої стіни
        self.colliders.append([0, 0, W, wy - 4])
        self.colliders.append([0, 0, sw + 2, H])
        self.colliders.append([W - sw - 2, 0, sw + 2, H])
        # передня стіна з дверима (на 1-му поверсі) або суцільна
        fy = Ht - front.height
        for x in range(0, W, front.width):
            canvas.paste(front, (x, fy))
        cx = W // 2
        if self.floor == 0:
            canvas.paste(door, (cx - door.width // 2, fy))
            gap = 50
            self.colliders.append([0, fy + 4, cx - gap // 2, front.height + 40])
            self.colliders.append([cx + gap // 2, fy + 4, W - cx - gap // 2, front.height + 40])
            self.colliders.append([cx - gap // 2, H - 4, gap, 20])
            self.data["door"] = [cx, H - 18]
            self.data["spawn"] = [cx, fy - 16]
        else:
            self.colliders.append([0, fy + 4, W, front.height + 40])
            self.data["spawn"] = [cx, fy - 20]
        canvas.paste(side_l, (0, 0), None)
        canvas.paste(side_r, (W - sw, 0), None)
        self.rects.append((0, fy - 6, W, H))           # біля передньої стіни нічого не ставимо
        self.rects.append((cx - 40, fy - 40, cx + 40, H))  # прохід від дверей
        floor_box = (sw + 4, wy, W - sw - 4, fy - 4)

        def put(name, x, y, flip=False, collide=None, feath=True, layer=None):
            img = crop(im, name, flip)
            if feath:
                img = feather(match_floor(img))
            canvas.alpha_composite(img.convert("RGBA"), (int(x), int(y)))
            box = (int(x), int(y), int(x) + img.width, int(y) + img.height)
            self.rects.append(box)
            if collide:
                c0, c1, c2, c3 = collide       # частки від розміру: x0, y0, x1, y1
                self.colliders.append([box[0] + img.width * c0, box[1] + img.height * c1,
                                       img.width * (c2 - c0), img.height * (c3 - c1)])
            return box, img

        hearth_left = r.random() < 0.5
        has_hearth = self.floor == 0
        # камін у кутку (входить у стіну)
        if has_hearth:
            hm = crop(im, "hearth", flip=hearth_left)
            hx = sw if hearth_left else W - sw - hm.width
            hy = wy - round((WALL_Y1 - 0) * S) + round((884 - WALL_Y1) * S) - hm.height + round(WALL_Y1 * S) - round(WALL_Y1 * S)
            hy = wy + round((884 - WALL_Y1) * S) - hm.height
            canvas.alpha_composite(feather(match_floor(hm), 3), (hx, hy))
            self.rects.append((hx, hy, hx + hm.width, hy + hm.height))
            self.colliders.append([hx, wy - 10, hm.width, hy + hm.height - wy + 4])
            self.data["hearth"] = [hx + hm.width // 2 + (14 if hearth_left else -14), hy + hm.height + 18]
            wp = crop(im, "woodpile", flip=hearth_left)
            wx = hx + hm.width + 2 if hearth_left else hx - wp.width - 2
            put("woodpile", wx, wy - 10, flip=hearth_left, collide=(0.1, 0.4, 0.9, 1.0))
        # ліжко біля протилежної бічної стіни
        beds = 1 if self.floor == 0 else r.randint(1, 2)
        bed_left = not hearth_left if has_hearth else r.random() < 0.5
        bimg = crop(im, "bed", flip=not bed_left)
        bx = sw + 2 if bed_left else W - sw - 2 - bimg.width
        by = wy - round((WALL_Y1 - 584) * S)
        box, _ = put("bed", bx, by, flip=not bed_left, collide=(0.05, 0.25, 0.95, 0.98))
        self.data["bed"] = [box[2] + 14 if bed_left else box[0] - 14, box[1] + bimg.height // 2]
        ns = crop(im, "nightstand")
        nx = box[2] + 2 if bed_left else box[0] - ns.width - 2
        put("nightstand", nx, wy - round((WALL_Y1 - 596) * S), collide=(0.1, 0.5, 0.9, 1.0))
        if beds == 2:
            for tries in range(12):
                bx2 = bx + (bimg.width + ns.width + 8) * (1 if bed_left else -1)
                if sw < bx2 < W - sw - bimg.width and not self.occupied((bx2, by, bx2 + bimg.width, by + bimg.height)):
                    put("bed", bx2, by, flip=not bed_left, collide=(0.05, 0.25, 0.95, 0.98))
                    break
        # стіл (на 1-му поверсі завжди, нагорі — інколи)
        if self.floor == 0 or r.random() < 0.5:
            tb = crop(im, "table")
            for tries in range(40):
                tx = r.randint(floor_box[0], max(floor_box[0], floor_box[2] - tb.width))
                ty = r.randint(wy + 20, max(wy + 20, floor_box[3] - tb.height - 30))
                if not self.occupied((tx, ty, tx + tb.width, ty + tb.height)):
                    put("table", tx, ty, collide=(0.22, 0.25, 0.78, 0.92))
                    break
        # скриня
        ch = crop(im, "chest", flip=r.random() < 0.5)
        for tries in range(60):
            if tries < 30:      # спершу — під стіною
                cx_ = r.randint(floor_box[0], floor_box[2] - ch.width)
                cy_ = wy + r.randint(-4, 10)
            else:
                cx_ = r.randint(floor_box[0], floor_box[2] - ch.width)
                cy_ = r.randint(wy, floor_box[3] - ch.height - 20)
            if not self.occupied((cx_, cy_, cx_ + ch.width, cy_ + ch.height)):
                put("chest", cx_, cy_, collide=(0.08, 0.3, 0.92, 0.95))
                self.data["chest"] = [cx_ + ch.width // 2, cy_ + ch.height + 12]
                break
        # сходи
        if self.multi:
            stw = 62
            for tries in range(80):
                sx = r.randint(floor_box[0] + 6, floor_box[2] - stw - 6)
                if self.floor == 0:
                    box = (sx, wy - 120 + 10, sx + stw, wy + 10)
                else:
                    box = (sx, wy + 2, sx + stw, wy + 2 + 66)
                if not self.occupied(box, pad=8):
                    st = stairs(ft, up=self.floor == 0)
                    canvas.alpha_composite(st, (box[0], box[1] if self.floor == 0 else wy + 2))
                    self.rects.append(box)
                    if self.floor == 0:
                        self.colliders.append([box[0], wy - 20, stw, 22])
                        self.data["stairs"] = [sx + stw // 2, wy + 22]
                    else:
                        self.colliders.append([box[0], wy, stw, 38])
                        self.data["stairs"] = [sx + stw // 2, wy + 52]
                    break
        # килим (під ногами, без колізії) — малюється в кінці лише на вільній підлозі
        rg = crop(im, "rug")
        for tries in range(30):
            rx = r.randint(floor_box[0], floor_box[2] - rg.width)
            ry = r.randint(wy + 30, max(wy + 30, floor_box[3] - rg.height))
            if not self.occupied((rx, ry, rx + rg.width, ry + rg.height), pad=0):
                canvas.alpha_composite(feather(match_floor(rg), 9).convert("RGBA"), (rx, ry))
                break
        self.data["size"] = [W, H]
        self.data["colliders"] = [[int(round(v)) for v in c] for c in self.colliders]
        return canvas


def lit_mask(img):
    a = np.asarray(img).astype(int)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    m = (r > 200) & (g > 140) & (b < 150) & (r - b > 80)
    return ndi.binary_opening(m)


def make_lit(img):
    m = lit_mask(img)
    a = np.asarray(img).astype(np.float32)
    out = np.zeros_like(a)
    out[..., :3] = a[..., :3]
    out[..., 3] = np.where(m, 200, 0)
    soft = ndi.gaussian_filter(m.astype(np.float32), 6)
    halo = (~m) & (soft > 0.02)
    out[halo, 0] = 255; out[halo, 1] = 170; out[halo, 2] = 80
    out[halo, 3] = np.clip(soft[halo] * 220, 0, 90)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


TWO_STORY = {"home", "bakery", "plain"}        # дизайни з двома поверхами (видно по фасаду)


def main():
    global FLOOR_MEAN
    im = Image.open(os.path.join(SRC, "1797676879729.jpg")).convert("RGB")
    FLOOR_MEAN = np.asarray(flat_floor(im)).reshape(-1, 3).mean(0)
    mp = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
    man = json.load(open(MAN))
    origin = mp.get("interior_origin", [3200, 400])
    houses = [o for o in mp["objects"] if o["kind"] == "house"]
    out = []
    col = 0
    for hi, h in enumerate(houses):
        floors = 2 if h["variant"] in TWO_STORY else 1
        for f in range(floors):
            room = Room(im, 1000 + hi, floors, f, h.get("role", "far"))
            img = room.build()
            name = "interior_h%d_f%d" % (hi, f)
            img.save(os.path.join(OUT, name + ".png"))
            make_lit(img).save(os.path.join(OUT, name + "_lit.png"))
            man[name] = {"size": list(img.size), "anchor": [0, 0], "kind": "interior", "lit": True, "src": "generated_from_author_room"}
            d = room.data
            d.update({"id": name, "house": hi, "floor": f, "floors": floors, "role": h.get("role", "far"),
                      "variant": h["variant"], "origin": [origin[0] + col * 900, origin[1] + f * 700]})
            out.append(d)
        col += 1
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump({"interiors": out}, open(os.path.join(ROOT, "data", "world2d", "interiors.json"), "w"),
              ensure_ascii=False, indent=1)
    print("interiors:", len(out))


if __name__ == "__main__":
    main()
