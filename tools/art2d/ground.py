# Малює «землю» тестової зони для кожної пори року: трава, ґрунтові стежки, бруківка,
# річки з кам'яними берегами, мости з арками, грядки, квіти, опале листя/сніг, запечені тіні.
# Результат: assets/art2d/ground_<season>.png і water_mask.png (для шейдера течії).
import json, os, math, random
import numpy as np, cv2
from PIL import Image, ImageDraw

HERE = os.path.dirname(__file__)
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "assets", "art2d")
os.makedirs(OUT, exist_ok=True)
M = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
W, H = M["size"]
RNS, REW = M["road_ns"], M["road_ew"]
RIVERS = M["rivers"]

PAL = {
    "autumn": {"grass": [(92, 76, 32), (124, 100, 40), (156, 124, 48), (182, 144, 58)], "grass_dark": (66, 54, 26),
               "tuft": (170, 140, 64), "leaves": [(214, 112, 36), (232, 160, 52), (178, 64, 28), (240, 190, 80)],
               "stone": (150, 132, 108), "dirt": (120, 86, 52)},
    "summer": {"grass": [(52, 96, 40), (68, 120, 46), (86, 140, 52), (104, 156, 60)], "grass_dark": (36, 70, 30),
               "tuft": (120, 170, 70), "leaves": [], "stone": (146, 136, 120), "dirt": (124, 92, 58)},
    "spring": {"grass": [(70, 118, 48), (88, 140, 56), (108, 160, 64), (130, 178, 76)], "grass_dark": (48, 88, 36),
               "tuft": (150, 196, 90), "leaves": [], "stone": (148, 138, 122), "dirt": (128, 96, 62)},
    "winter": {"grass": [(170, 192, 226), (190, 210, 238), (208, 224, 246), (226, 236, 252)], "grass_dark": (128, 152, 196),
               "tuft": (240, 246, 255), "leaves": [], "stone": (118, 128, 150), "dirt": (150, 160, 182)},
}

def pn(freq, seed, h=H, w=W):
    r = np.random.default_rng(seed).random((max(2, h * freq // w + 2), freq + 2)).astype(np.float32)
    return cv2.resize(r, (w, h), interpolation=cv2.INTER_CUBIC)

def fbm(seed):
    t = pn(12, seed) * 0.5 + pn(40, seed + 1) * 0.3 + pn(160, seed + 2) * 0.2
    t -= t.min(); t /= t.max()
    return t

def masks():
    yy, xx = np.mgrid[0:H, 0:W]
    road = ((xx >= RNS[0]) & (xx < RNS[1])) | ((yy >= REW[0]) & (yy < REW[1]))
    water = np.zeros((H, W), bool)
    for a, b in RIVERS:
        water |= (xx >= a) & (xx < b)
    road &= ~water
    return road, water

def paint(season, seed=7):
    P = PAL[season]
    rng = random.Random(seed)
    nrng = np.random.default_rng(seed)
    road, water = masks()
    # ---------------- трава
    t = fbm(1) * 0.55 + pn(90, 11) * 0.3 + pn(400, 12) * 0.15
    t = (t - t.min()) / (t.max() - t.min())
    cols = np.array(P["grass"], np.float32)
    f = t * (len(cols) - 1)
    i0 = np.clip(np.floor(f).astype(int), 0, len(cols) - 2)
    fr = (f - i0)[..., None]
    img = cols[i0] * (1 - fr) + cols[i0 + 1] * fr
    fine = (nrng.random((H, W)) - 0.5)[..., None] * (18 if season != "winter" else 8)
    img = img + fine
    canvas = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(canvas)
    # пучки трави / снігові горбики
    gcols = [tuple(int(v) for v in c) for c in P["grass"]] + [P["tuft"], P["grass_dark"]]
    for _ in range(int(W * H / 22)):
        x, y = rng.randrange(W), rng.randrange(H)
        if season == "winter":
            if rng.random() < 0.08:
                d.point((x, y), fill=(250, 252, 255))
            elif rng.random() < 0.05:
                d.point((x, y), fill=(150, 176, 214))
            continue
        c = rng.choice(gcols)
        h = rng.choice((1, 2, 2, 3))
        d.line((x, y, x, y - h), fill=c)
    # ---------------- ґрунтові стежки (до дверей, колодязя, хвірток)
    dirt = Image.new("L", (W, H), 0)
    dd = ImageDraw.Draw(dirt)
    for o in M["objects"]:
        if o["kind"] == "house":
            x, y = o["x"], o["y"]
            if REW[0] - 40 <= y <= REW[0]:
                dd.rectangle((x - 14, y, x + 14, REW[0]), fill=255)
            else:
                dd.rectangle((x - 14, y, x + 14, y + 26), fill=255)
        if o["kind"] == "well":
            dd.ellipse((o["x"] - 40, o["y"] - 30, o["x"] + 40, o["y"] + 26), fill=255)
        if o["kind"] == "stall":
            dd.rectangle((o["x"] - 70, o["y"] - 40, o["x"] + 70, o["y"] + 30), fill=255)
        if o["kind"] == "fence_rect" and o.get("gate"):
            g = o["gate"]
            if g[0] == "bottom":
                dd.rectangle((g[1], o["y1"], g[2], REW[0]), fill=255)
            else:
                dd.rectangle((g[1], REW[1], g[2], o["y0"]), fill=255)
    # стежка до узлісся
    dd.rectangle((RNS[0] + 20, 380, RNS[1] - 20, 420), fill=0)
    dmask = cv2.GaussianBlur(np.array(dirt), (0, 0), 2.2).astype(np.float32) / 255
    dmask = np.clip((dmask - 0.25) * 2.2 + (nrng.random((H, W)) - 0.5) * 0.35, 0, 1)
    base = np.array(canvas).astype(np.float32)
    dirt_col = np.array(P["dirt"], np.float32) + (fbm(5)[..., None] - 0.5) * 40
    base = base * (1 - dmask[..., None]) + dirt_col * dmask[..., None]
    canvas = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(canvas)
    # камінчики на стежках
    ys, xs = np.where(dmask > 0.8)
    for i in nrng.choice(len(xs), size=min(len(xs), 2500), replace=False) if len(xs) else []:
        c = tuple(int(v) for v in np.array(P["dirt"]) * rng.uniform(0.7, 1.35))
        d.point((int(xs[i]), int(ys[i])), fill=c)
    # ---------------- городи: рілля
    for o in M["objects"]:
        if o["kind"] == "fence_rect":
            x0, y0, x1, y1 = o["x0"] + 8, o["y0"] + 10, o["x1"] - 8, o["y1"] - 8
            for y in range(y0, y1, 6):
                c1 = (72, 50, 32) if season != "winter" else (196, 210, 236)
                c2 = (98, 70, 44) if season != "winter" else (226, 236, 250)
                d.rectangle((x0, y, x1, y + 2), fill=c1)
                d.rectangle((x0, y + 3, x1, y + 5), fill=c2)
    # ---------------- бруківка
    paint_cobble(canvas, road, season, rng)
    # ---------------- річки
    paint_rivers(canvas, season, rng)
    # ---------------- мости
    for o in M["objects"]:
        if o["kind"] == "bridge":
            paint_bridge(canvas, o, season, rng)
    # ---------------- квіти біля будинків / замети
    d = ImageDraw.Draw(canvas)
    for o in M["objects"]:
        if o["kind"] == "house":
            for side in (-1, 1):
                fx = o["x"] + side * (o["w"] // 2 - 22)
                flower_bed(d, fx - 22, o["y"] + 2, 44, 12, season, rng)
    if season == "autumn":
        # опале листя всюди (більше під деревами і на дорогах)
        lv = P["leaves"]
        for _ in range(int(W * H / 160)):
            x, y = rng.randrange(W), rng.randrange(H)
            if water[y, x]:
                continue
            c = rng.choice(lv)
            d.point((x, y), fill=c)
            if rng.random() < 0.5:
                d.point((x + 1, y), fill=tuple(int(v * 0.8) for v in c))
        for o in M["objects"]:
            if o["kind"] == "tree":
                for _ in range(140):
                    a = rng.random() * math.tau; r = rng.random() ** 0.6 * 60
                    x, y = int(o["x"] + math.cos(a) * r * 1.3), int(o["y"] + math.sin(a) * r * 0.6)
                    if 0 <= x < W - 1 and 0 <= y < H and not water[y, x]:
                        c = rng.choice(lv)
                        d.rectangle((x, y, x + 1, y), fill=c)
    if season == "winter":
        # замети вздовж доріг
        for _ in range(900):
            x = rng.randrange(W)
            y = rng.choice([REW[0] + rng.randint(0, 8), REW[1] - rng.randint(0, 8)])
            if not water[y, x]:
                d.ellipse((x - rng.randint(4, 12), y - 3, x + rng.randint(4, 12), y + 3), fill=(232, 240, 252))
        for _ in range(900):
            y = rng.randrange(H)
            x = rng.choice([RNS[0] + rng.randint(0, 8), RNS[1] - rng.randint(0, 8)])
            if not water[y, x]:
                d.ellipse((x - 3, y - rng.randint(4, 12), x + 3, y + rng.randint(4, 12)), fill=(232, 240, 252))
    # ---------------- запечені тіні (сонце зліва-згори → тінь праворуч-вниз)
    sh = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(sh)
    for o in M["objects"]:
        k = o["kind"]; x, y = o["x"], o["y"]
        if k == "house":
            hw = o["w"] // 2
            ext = 70 if o.get("annex") else 0
            sd.polygon([(x + hw + ext, y), (x + hw + ext + 46, y + 4), (x + hw + ext + 46, y - 150), (x + hw + ext, y - 190)], fill=150)
            sd.rectangle((x - hw, y - 2, x + hw + ext + 30, y + 10), fill=120)
        elif k == "tree":
            r = 34 if o["variant"] != "pine" else 22
            sd.ellipse((x - r + 18, y - 10, x + r + 30, y + 16), fill=150)
        elif k in ("lamp",):
            sd.line((x, y, x + 26, y + 8), fill=120, width=3)
        elif k in ("barrel", "crate", "sack", "well", "stall", "scarecrow", "bush", "rock", "pumpkin", "sign_bread"):
            r = {"well": 26, "stall": 50, "bush": 16, "rock": 14, "pumpkin": 8}.get(k, 10)
            sd.ellipse((x - r + 6, y - r // 3, x + r + 10, y + r // 3 + 3), fill=120)
    sm = cv2.GaussianBlur(np.array(sh), (0, 0), 3.0).astype(np.float32) / 255
    base = np.array(canvas).astype(np.float32)
    shade_col = np.array((30, 34, 60) if season == "winter" else (28, 20, 30), np.float32)
    base = base * (1 - sm[..., None] * 0.55) + shade_col * sm[..., None] * 0.55 * 0.3
    return Image.fromarray(np.clip(base, 0, 255).astype(np.uint8))

def flower_bed(d, x, y, w, h, season, rng):
    if season == "winter":
        d.ellipse((x - 2, y - 2, x + w + 2, y + h), fill=(236, 242, 252))
        return
    pal = {"spring": [(232, 70, 80), (250, 210, 70), (246, 150, 190), (250, 250, 250)],
           "summer": [(230, 60, 50), (150, 110, 230), (250, 240, 220), (250, 190, 50)],
           "autumn": [(230, 130, 40), (200, 70, 40), (240, 190, 70), (170, 90, 150)]}[season]
    leaf = (60, 100, 40) if season != "autumn" else (90, 90, 40)
    for _ in range(int(w * h / 6)):
        px, py = x + rng.randrange(w), y + rng.randrange(h)
        d.point((px, py), fill=leaf)
    for _ in range(int(w * h / 14)):
        px, py = x + rng.randrange(w), y + rng.randrange(h)
        c = rng.choice(pal)
        d.rectangle((px, py, px + 1, py + 1), fill=c)

def paint_cobble(canvas, road, season, rng):
    d = ImageDraw.Draw(canvas)
    base = PAL[season]["stone"]
    gap = (58, 46, 36) if season != "winter" else (70, 78, 98)
    # підкладка (шви)
    arr = np.array(canvas)
    arr[road] = gap
    canvas.paste(Image.fromarray(arr))
    d = ImageDraw.Draw(canvas)
    layer = Image.new("RGB", (W, H), gap)
    d = ImageDraw.Draw(layer)
    def stones(x0, y0, x1, y1):
        # нерівні округлі камені у зміщених рядах (як на референсі)
        y = y0
        while y < y1:
            rh = rng.randint(9, 13)
            x = x0 - rng.randint(0, 12)
            while x < x1:
                sw = rng.randint(10, 19)
                tone = rng.uniform(0.72, 1.2)
                warm = rng.uniform(-6, 14)
                c = (int(max(0, min(255, base[0] * tone + warm))), int(max(0, min(255, base[1] * tone + warm * 0.55))), int(max(0, min(255, base[2] * tone))))
                jx, jy = rng.randint(-1, 1), rng.randint(-1, 1)
                a, b, cc, dd_ = x + 1 + jx, y + 1 + jy, x + sw - 1 + jx, y + rh - 1 + jy
                d.rounded_rectangle((a, b, cc, dd_), radius=rng.choice((2, 3, 3, 4)), fill=c)
                hi = tuple(min(255, int(v * 1.22 + 6)) for v in c)
                lo = tuple(int(v * 0.68) for v in c)
                # світла пляма зверху-зліва, тінь знизу-справа
                d.rounded_rectangle((a + 2, b + 1, a + max(3, (cc - a) // 2), b + max(2, (dd_ - b) // 3)), radius=1, fill=hi)
                d.line((a + 2, dd_, cc - 2, dd_), fill=lo)
                d.line((cc, b + 2, cc, dd_ - 2), fill=lo)
                if rng.random() < 0.06 and season != "winter":
                    d.point((a + rng.randint(1, max(1, cc - a - 1)), b + rng.randint(1, max(1, dd_ - b - 1))), fill=(84, 96, 48))
                if season == "winter" and rng.random() < 0.55:
                    d.rounded_rectangle((a + 1, b, cc - 1, b + rng.randint(2, 5)), radius=2, fill=(222, 232, 248))
                x += sw
            y += rh
    stones(RNS[0], 0, RNS[1], REW[0])
    stones(RNS[0], REW[1], RNS[1], H)
    stones(0, REW[0], W, REW[1])
    la = np.array(layer)
    # дрібний шум на камінні
    la = np.clip(la.astype(np.int16) + np.random.default_rng(3).integers(-9, 10, la.shape[:2])[..., None], 0, 255).astype(np.uint8)
    arr = np.array(canvas)
    arr[road] = la[road]
    canvas.paste(Image.fromarray(arr))
    arr = np.array(canvas)
    road_full = road.copy()
    keep = np.array(canvas)
    # відновити те, що не дорога (камені вилазять за краї рядів)
    orig = arr
    # бордюр
    d = ImageDraw.Draw(canvas)
    edge = tuple(int(v * 0.8) for v in base)
    for y in range(0, H, 14):
        for x in (RNS[0] - 3, RNS[1]):
            if not _in_water(x, y):
                d.rectangle((x, y + 1, x + 2, y + 12), fill=edge)
    for x in range(0, W, 14):
        for y in (REW[0] - 3, REW[1]):
            if not _in_water(x, y) and not (RNS[0] - 3 <= x <= RNS[1]):
                d.rectangle((x + 1, y, x + 12, y + 2), fill=edge)

def _in_water(x, y):
    for a, b in RIVERS:
        if a - 26 <= x <= b + 26:
            return True
    return False

def paint_rivers(canvas, season, rng):
    arr = np.array(canvas).astype(np.float32)
    yy, xx = np.mgrid[0:H, 0:W]
    for a, b in RIVERS:
        m = (xx >= a) & (xx < b)
        u = (xx - a) / float(b - a)
        depth = 1 - np.abs(u - 0.5) * 2
        if season == "winter":
            ice = np.stack([90 + 40 * (1 - depth), 150 + 30 * (1 - depth), 205 + 20 * (1 - depth)], -1)
            arr[m] = ice[m]
        else:
            wn = pn(30, 21) * 0.6 + pn(120, 22) * 0.4
            water = np.stack([14 + 16 * (1 - depth) + wn * 8, 26 + 22 * (1 - depth) + wn * 12, 34 + 26 * (1 - depth) + wn * 14], -1)
            arr[m] = water[m]
    canvas.paste(Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)))
    d = ImageDraw.Draw(canvas)
    for a, b in RIVERS:
        if season == "winter":
            for _ in range(260):
                x, y = rng.randint(a + 4, b - 4), rng.randrange(H)
                pts = [(x, y)]
                for k in range(4):
                    x += rng.randint(-6, 6); y += rng.randint(2, 9); pts.append((x, y))
                d.line(pts, fill=(200, 226, 248))
        else:
            for _ in range(1100):
                x, y = rng.randint(a + 5, b - 5), rng.randrange(H)
                l = rng.randint(2, 6)
                c = (46, 74, 92) if rng.random() < 0.75 else (110, 150, 170)
                d.line((x, y, x, y + l), fill=c)
            if season == "autumn":
                for _ in range(320):
                    x, y = rng.randint(a + 6, b - 6), rng.randrange(H)
                    c = rng.choice(PAL["autumn"]["leaves"])
                    d.rectangle((x, y, x + 2, y + 1), fill=c)
                    d.point((x + 3, y + 1), fill=tuple(int(v * 0.6) for v in c))
        # кам'яні береги з травою
        for side, x in ((0, a), (1, b)):
            for y in range(0, H, 10):
                bw = rng.randint(5, 8)
                x0 = x - bw if side == 0 else x
                tone = rng.uniform(0.75, 1.1)
                st = PAL[season]["stone"]
                c = tuple(int(v * tone) for v in st)
                d.rectangle((x0, y + 1, x0 + bw - 1, y + 9), fill=c)
                d.line((x0, y + 1, x0 + bw - 1, y + 1), fill=tuple(min(255, int(v * 1.2)) for v in c))
                d.line((x0, y + 9, x0 + bw - 1, y + 9), fill=tuple(int(v * 0.6) for v in c))
            # пучки трави над краєм / очерет
            for _ in range(H // 8):
                y = rng.randrange(H)
                gx = x - rng.randint(8, 14) if side == 0 else x + rng.randint(6, 12)
                if season == "winter":
                    d.ellipse((gx - 3, y - 2, gx + 3, y + 2), fill=(236, 242, 252))
                else:
                    c = PAL[season]["tuft"]
                    for k in range(3):
                        d.line((gx + k, y, gx + k + rng.choice((-1, 1)), y - rng.randint(3, 7)), fill=c)
            if season != "winter":
                for _ in range(H // 60):
                    y = rng.randrange(H)
                    rx = x + 2 if side == 0 else x - 4
                    for k in range(4):
                        d.line((rx + k, y, rx + k, y - rng.randint(8, 14)), fill=(96, 120, 50))
                    d.rectangle((rx + 1, y - 15, rx + 2, y - 12), fill=(110, 70, 40))

class _SafeDraw:
    """ImageDraw, що мовчки пропускає вироджені прямокутники."""
    def __init__(self, im):
        self.d = ImageDraw.Draw(im)
    def rectangle(self, b, **kw):
        if b[2] >= b[0] and b[3] >= b[1]:
            self.d.rectangle(b, **kw)
    def line(self, b, **kw):
        if b[2] >= b[0]:
            self.d.line(b, **kw)
    def __getattr__(self, n):
        return getattr(self.d, n)

def paint_bridge(canvas, o, season, rng):
    d = _SafeDraw(canvas)
    x0, x1 = o["x0"], o["x1"]
    y0, y1 = REW[0] - 8, REW[1] + 4
    st = PAL[season]["stone"]
    gap = (58, 46, 36) if season != "winter" else (80, 88, 110)
    # настил — великі плити
    d.rectangle((x0, y0, x1, y1), fill=gap)
    y = y0 + 10
    while y < y1 - 12:
        x = x0 + rng.randint(0, 6)
        rh = rng.randint(11, 14)
        while x < x1:
            sw = rng.randint(16, 24)
            tone = rng.uniform(0.8, 1.15)
            c = tuple(int(v * tone) for v in st)
            d.rectangle((x + 1, y + 1, min(x1 - 1, x + sw - 1), y + rh - 1), fill=c)
            d.line((x + 2, y + 1, min(x1 - 2, x + sw - 2), y + 1), fill=tuple(min(255, int(v * 1.18)) for v in c))
            if season == "winter" and rng.random() < 0.6:
                d.rectangle((x + 2, y + 1, min(x1 - 2, x + sw - 2), y + 4), fill=(226, 236, 250))
            x += sw
        y += rh
    # парапети (північ і південь): верх кладки
    for py in (y0, y1 - 10):
        bx = x0
        while bx < x1:
            bw = rng.randint(18, 26)
            c = tuple(int(v * rng.uniform(0.85, 1.12)) for v in st)
            d.rectangle((bx + 1, py, min(x1, bx + bw - 1), py + 9), fill=c)
            d.line((bx + 1, py, min(x1, bx + bw - 1), py), fill=tuple(min(255, int(v * 1.25)) for v in c))
            d.line((bx + 1, py + 9, min(x1, bx + bw - 1), py + 9), fill=tuple(int(v * 0.55) for v in c))
            if season == "winter":
                d.rectangle((bx + 1, py - 1, min(x1, bx + bw - 1), py + 2), fill=(236, 242, 252))
            bx += bw
    # стовпчики на кутах
    for cx in (x0, x1 - 14):
        for cy in (y0 - 6, y1 - 14):
            d.rectangle((cx, cy, cx + 14, cy + 16), fill=tuple(int(v * 0.95) for v in st))
            d.rectangle((cx, cy, cx + 14, cy + 3), fill=tuple(min(255, int(v * 1.25)) for v in st))
            d.rectangle((cx, cy + 15, cx + 14, cy + 16), fill=tuple(int(v * 0.5) for v in st))
    # південний фасад з аркою (видно над водою)
    fy0, fy1 = y1 + 1, y1 + 46
    d.rectangle((x0 + 6, fy0, x1 - 6, fy1), fill=tuple(int(v * 0.7) for v in st))
    for yy in range(fy0, fy1, 8):
        off = 0 if (yy // 8) % 2 == 0 else 9
        for xx in range(x0 + 6 - off, x1 - 6, 18):
            d.rectangle((max(x0 + 6, xx + 1), yy + 1, min(x1 - 6, xx + 17), yy + 7), fill=tuple(int(v * rng.uniform(0.62, 0.82)) for v in st))
    cx = (x0 + x1) // 2
    r = (x1 - x0) // 2 - 22
    d.pieslice((cx - r, fy0 + 10, cx + r, fy1 + r + 20), 180, 360, fill=(10, 18, 24) if season != "winter" else (70, 110, 160))
    d.arc((cx - r - 4, fy0 + 6, cx + r + 4, fy1 + r + 24), 180, 360, fill=tuple(int(v * 0.9) for v in st), width=5)
    if season == "winter":
        d.rectangle((x0 + 6, fy0, x1 - 6, fy0 + 3), fill=(236, 242, 252))

def water_mask():
    _, water = masks()
    m = (water * 255).astype(np.uint8)
    # під мостами вода не анімується
    for o in M["objects"]:
        if o["kind"] == "bridge":
            m[REW[0] - 8:REW[1] + 47, o["x0"]:o["x1"]] = 0
    return Image.fromarray(m)

if __name__ == "__main__":
    import sys
    seasons = sys.argv[1:] or ["autumn", "winter", "spring", "summer"]
    for s in seasons:
        im = paint(s)
        im.save(os.path.join(OUT, f"ground_{s}.png"))
        print("ground", s, im.size)
    water_mask().save(os.path.join(OUT, "water_mask.png"))
