# Малює всі 2D-спрайти тестової зони (будинки, дерева, реквізит) для кожної пори року.
# Вихід: assets/art2d/sprites/<name>.png (+ <name>_lit.png для вогнів) і assets/art2d/sprites.json
# з якорями (точка на землі) і позиціями димарів/вогнів.
import json, os, math, random, sys
import numpy as np
from PIL import Image, ImageFilter
from draw import Canvas, shade, mix

HERE = os.path.dirname(__file__)
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
os.makedirs(OUT, exist_ok=True)
SEASONS = ["spring", "summer", "autumn", "winter"]
MANI = {}

SNOW = (226, 236, 252)
SNOW_SH = (168, 190, 226)
WOOD = (92, 62, 38)
WOOD_D = (54, 36, 24)
GLASS = (44, 58, 70)
LIT = (255, 196, 104)

def save(name, cv, extra=None, lit=None):
    im = cv.result()
    # зернистість «мальованого» піксель-арту
    a = np.array(im).astype(np.int16)
    rng = np.random.default_rng(abs(hash(name)) % 2**31)
    n = rng.integers(-7, 8, a.shape[:2])
    a[..., :3] = np.clip(a[..., :3] + n[..., None], 0, 255)
    im = Image.fromarray(a.astype(np.uint8))
    im.save(os.path.join(OUT, name + ".png"))
    e = {"anchor": [cv.ax, cv.ay], "size": [cv.w, cv.h]}
    if extra:
        e.update(extra)
    if lit is not None:
        lim = lit.result(hard=False)
        # м'яке світіння навколо вікон
        glow = lim.filter(ImageFilter.GaussianBlur(4))
        out = Image.alpha_composite(glow, lim)
        out.save(os.path.join(OUT, name + "_lit.png"))
        e["lit"] = True
    MANI[name] = e

# ===================================================================== БУДИНКИ
ROOFS = {"home": (84, 60, 50), "bakery": (118, 66, 46), "livia": (74, 76, 84), "trader_home": (96, 70, 52),
         "far_a": (80, 58, 52), "far_b": (70, 72, 80), "far_c": (104, 64, 48)}

def window(cv, lit, x, y, w, h, season, shutters=True, box=True, rng=None):
    # рама, скло, перехрестя, віконниці, ящик з квітами
    cv.rect(x - w / 2 - 2, y - 2, x + w / 2 + 2, y + h + 2, WOOD_D)
    cv.rect(x - w / 2, y, x + w / 2, y + h, GLASS)
    cv.rect(x - w / 2 + 1, y + 1, x - 1, y + h / 2 - 1, (70, 92, 104))
    cv.line([(x, y), (x, y + h)], WOOD_D, 1.5)
    cv.line([(x - w / 2, y + h / 2), (x + w / 2, y + h / 2)], WOOD_D, 1.5)
    lit.rect(x - w / 2, y, x + w / 2, y + h, LIT + (255,))
    lit.line([(x, y), (x, y + h)], (150, 90, 40, 255), 1.5)
    lit.line([(x - w / 2, y + h / 2), (x + w / 2, y + h / 2)], (150, 90, 40, 255), 1.5)
    if shutters:
        for s in (-1, 1):
            sx = x + s * (w / 2 + 2)
            x0, x1 = (sx - 7, sx) if s < 0 else (sx, sx + 7)
            cv.rect(x0, y - 1, x1, y + h + 1, (70, 86, 60) if rng and rng.random() < 0.5 else (96, 66, 40))
            for k in range(3):
                cv.line([(x0 + 1, y + 2 + k * h / 3), (x1 - 1, y + 2 + k * h / 3)], WOOD_D, 1)
    if box:
        cv.rect(x - w / 2 - 3, y + h + 1, x + w / 2 + 3, y + h + 6, (104, 70, 42))
        if season == "winter":
            cv.rect(x - w / 2 - 3, y + h - 1, x + w / 2 + 3, y + h + 2, SNOW)
        else:
            pal = {"spring": [(236, 80, 96), (250, 214, 80), (250, 250, 250)], "summer": [(230, 60, 60), (160, 110, 236), (250, 200, 60)],
                   "autumn": [(236, 136, 44), (206, 70, 44), (246, 200, 80)]}[season]
            for k in range(int(w)):
                fx = x - w / 2 - 2 + k + 1
                cv.ell(fx - 1.5, y + h - 2, fx + 1.5, y + h + 2, (64, 100, 44))
            for k in range(int(w / 2.2)):
                fx = x - w / 2 + rng.random() * w
                cv.ell(fx - 1.4, y + h - 3 + rng.random() * 3, fx + 1.4, y + h - 0.2 + rng.random() * 3, rng.choice(pal))

def roof_plane(cv, ridge0, eave0, D, base, season, rng, lightk, chimney=None):
    # площина даху: паралелограм ridge0 → eave0, зсунутий угору на D; черепиця рядами вздовж краю фронтону
    (rx, ry), (ex, ey) = ridge0, eave0
    rows = int(D / 9)
    cols = max(4, int(abs(ex - rx) / 11))
    snow = season == "winter"
    for i in range(rows + 1):
        u0, u1 = i * D / (rows + 1), (i + 1) * D / (rows + 1)
        off = 0.5 if i % 2 else 0.0
        for j in range(-1, cols + 1):
            v0 = max(0.0, (j + off) / cols); v1 = min(1.0, (j + 1 + off) / cols)
            if v1 <= v0:
                continue
            def pt(v, u):
                return (rx + (ex - rx) * v, ry + (ey - ry) * v - u)
            q = [pt(v0, u1), pt(v1, u1), pt(v1, u0), pt(v0, u0)]
            # світліше біля гребеня, варіація
            k = lightk * (1.08 - 0.18 * (v0 + v1) / 2) * rng.uniform(0.86, 1.12)
            c = shade(SNOW if snow else base, k if not snow else min(1.0, 0.9 + (k - 0.9) * 0.4))
            cv.poly(q, c)
            # тінь нахлесту: нижній край ряду (бік u0)
            cv.line([pt(v0, u0 + 0.8), pt(v1, u0 + 0.8)], shade(c, 0.5), 1.8)
            cv.line([pt(v0, u0 + 2.4), pt(v1, u0 + 2.4)], shade(c, 0.8), 1.0)
            cv.line([pt(v0, u0), pt(v0, u1)], shade(c, 0.66), 1.0)
            cv.line([pt(v0 + 0.02, u1 - 1), pt(v1 - 0.02, u1 - 1)], shade(c, 1.16), 0.8)
    if snow:
        # блакитна тінь знизу площини (біля карниза)
        pass

def house(name, w, variant, season, annex=False, seed=1):
    rng = random.Random(seed)
    base_roof = ROOFS.get(variant, ROOFS["home"])
    h1, h2 = 44, 40
    yt = -(h1 + h2)
    g = w * 0.44
    ya = yt - g
    D = 104
    E = w / 2 + 12
    ext = 74 if annex else 0
    W = int(w + 60 + ext)
    Hh = int(-ya + D + 30)
    cv = Canvas(W, Hh, int(w / 2 + 28), Hh - 10)
    lit = Canvas(W, Hh, cv.ax, cv.ay)
    snow = season == "winter"
    stone = (128, 116, 100)
    plaster = (204, 184, 148)
    beam = (70, 46, 30)
    # ---------- прибудова (за основним будинком, праворуч)
    if annex:
        ax0, ax1 = w / 2 - 4, w / 2 + ext
        ah = 46
        # дах прибудови (односхилий)
        cv.poly([(ax0, -ah - 70), (ax1 + 6, -ah - 56), (ax1 + 6, -ah + 4), (ax0, -ah + 4)], shade(base_roof, 0.8))
        roof_plane(cv, (ax0, -ah + 2), (ax1 + 6, -ah + 2), 64, base_roof, season, rng, 0.82)
        cv.line([(ax0, -ah + 4), (ax1 + 6, -ah + 4)], shade(beam, 0.9), 3)
        cv.rect(ax0, -ah + 4, ax1, 0, stone)
        for yy in range(-ah + 6, 0, 7):
            o = 0 if (yy // 7) % 2 else 6
            for xx in range(int(ax0) - o, int(ax1), 12):
                cv.rect(max(ax0, xx + 1), yy + 1, min(ax1, xx + 11), yy + 6, shade(stone, rng.uniform(0.82, 1.1)))
        # піч: арка з вогнем
        ox = (ax0 + ax1) / 2 + 6
        cv.ell(ox - 13, -34, ox + 13, -8, (60, 46, 40))
        cv.rect(ox - 13, -21, ox + 13, -2, (60, 46, 40))
        cv.ell(ox - 9, -30, ox + 9, -12, (36, 22, 16))
        cv.rect(ox - 9, -21, ox + 9, -4, (36, 22, 16))
        lit.ell(ox - 8, -28, ox + 8, -12, (255, 150, 60, 255))
        lit.rect(ox - 8, -20, ox + 8, -5, (255, 120, 40, 255))
        # димар печі
        cx, cy = ax1 - 16, -ah - 40
        cv.rect(cx - 7, cy - 22, cx + 7, cy + 14, (120, 104, 92))
        cv.rect(cx - 8, cy - 24, cx + 8, cy - 19, (96, 84, 76))
        if snow:
            cv.rect(cx - 8, cy - 27, cx + 8, cy - 23, SNOW)
        annex_smoke = [cx, cy - 26]
        # хліб на поличці
        for k in range(3):
            cv.ell(ax0 + 8 + k * 9, -14, ax0 + 16 + k * 9, -8, (196, 130, 60))
    # ---------- площини даху
    lp_r, lp_e = (0, ya - 6), (-E, yt + 8)
    rp_r, rp_e = (0, ya - 6), (E, yt + 8)
    # підкладка під черепицю
    cv.poly([lp_r, lp_e, (lp_e[0], lp_e[1] - D), (0, ya - 6 - D)], shade(base_roof, 0.5))
    cv.poly([rp_r, rp_e, (rp_e[0], rp_e[1] - D), (0, ya - 6 - D)], shade(base_roof, 0.4))
    roof_plane(cv, lp_r, lp_e, D, base_roof, season, rng, 1.08)
    roof_plane(cv, rp_r, rp_e, D, base_roof, season, rng, 0.78)
    # гребінь
    cv.line([(0, ya - 6), (0, ya - 6 - D)], shade(base_roof, 0.45) if not snow else SNOW_SH, 3)
    cv.line([(-1, ya - 6), (-1, ya - 6 - D)], shade(base_roof, 1.3) if not snow else (246, 250, 255), 1)
    # тінь на нижньому краю площин (від карниза) і заднє ребро
    cv.line([lp_e, (lp_e[0], lp_e[1] - D)], shade(base_roof, 0.4), 2)
    cv.line([rp_e, (rp_e[0], rp_e[1] - D)], shade(base_roof, 0.3), 2)
    # ---------- димар
    cx, cy = E * 0.52, (ya - 6 + (yt + 8 - ya + 6) * 0.5) - D * 0.55
    cv.rect(cx - 9, cy - 30, cx + 9, cy + 10, (122, 106, 94))
    cv.rect(cx + 2, cy - 30, cx + 9, cy + 10, (96, 84, 76))
    for yy in range(int(cy - 28), int(cy + 8), 6):
        cv.line([(cx - 9, yy), (cx + 9, yy)], (86, 74, 66), 1)
    cv.rect(cx - 11, cy - 34, cx + 11, cy - 28, (86, 76, 70))
    cv.rect(cx - 6, cy - 34, cx + 6, cy - 31, (30, 24, 22))
    if snow:
        cv.rect(cx - 11, cy - 37, cx + 11, cy - 32, SNOW)
    smoke = [cx, cy - 36]
    # ---------- фронтон (трикутник) — штукатурка з брусом
    gx = w / 2 + 2
    cv.poly([(-gx, yt), (0, ya), (gx, yt)], plaster)
    for s_ in (-1, 1):
        cv.line([(s_ * (gx - 2), yt + 2), (0, ya + 6)], shade(plaster, 0.72), 7)
    cv.line([(-gx * 0.55, yt), (0, ya + 6)], beam, 3)
    cv.line([(gx * 0.55, yt), (0, ya + 6)], beam, 3)
    cv.line([(0, ya + 4), (0, yt)], beam, 3)
    window(cv, lit, 0, ya + g * 0.42, 14, 14, season, shutters=False, box=False, rng=rng)
    # ---------- вітрові дошки (обрамлення фронтону)
    for s in (-1, 1):
        cv.line([(s * (E + 2), yt + 10), (0, ya - 8)], shade(beam, 0.8), 5)
        cv.line([(s * (E + 2), yt + 8), (0, ya - 10)], shade(beam, 1.5), 1.5)
        if snow:
            cv.line([(s * (E + 2), yt + 6), (0, ya - 12)], SNOW, 3)
    # ---------- верхній поверх: фахверк
    cv.rect(-w / 2, yt, w / 2, yt + h2, plaster)
    cv.rect(-w / 2, yt, w / 2, yt + 9, shade(plaster, 0.8))
    for yy in (yt, yt + h2 - 4):
        cv.rect(-w / 2 - 3, yy, w / 2 + 3, yy + 5, beam)
    cv.rect(-w / 2 - 3, yt + h2 - 4, w / 2 + 3, yt + h2, shade(beam, 0.7))
    posts = [-w / 2, -w / 6, w / 6, w / 2 - 5]
    for px in posts:
        cv.rect(px, yt, px + 5, yt + h2, beam)
    # укоси
    cv.line([(-w / 2 + 5, yt + h2 - 4), (-w / 6, yt + 5)], beam, 3)
    cv.line([(w / 2 - 5, yt + h2 - 4), (w / 6 + 5, yt + 5)], beam, 3)
    for wx in (-w / 3 + 2, w / 3 - 2):
        window(cv, lit, wx, yt + 9, 16, 16, season, rng=rng)
    # ---------- перший поверх: камінь
    cv.rect(-w / 2, -h1, w / 2, 0, stone)
    for yy in range(-h1 + 1, 0, 8):
        o = 0 if (yy // 8) % 2 else 7
        for xx in range(int(-w / 2) - o, int(w / 2), 14):
            c = shade(stone, rng.uniform(0.8, 1.12))
            cv.rect(max(-w / 2, xx + 1), yy + 1, min(w / 2, xx + 13), yy + 7, c)
            cv.line([(max(-w / 2, xx + 1), yy + 1), (min(w / 2, xx + 13), yy + 1)], shade(c, 1.18), 1)
    # кутові камені
    for s in (-1, 1):
        x0 = -w / 2 if s < 0 else w / 2 - 6
        cv.rect(x0, -h1, x0 + 6, 0, shade(stone, 0.88))
    # двері
    dw, dh = 24, 34
    cv.rect(-dw / 2 - 4, -dh - 4, dw / 2 + 4, 0, (100, 90, 80))
    cv.ell(-dw / 2, -dh - 6, dw / 2, -dh + 10, WOOD)
    cv.rect(-dw / 2, -dh + 2, dw / 2, 0, WOOD)
    for k in range(1, 4):
        cv.line([(-dw / 2 + k * dw / 4, -dh - 3), (-dw / 2 + k * dw / 4, 0)], WOOD_D, 1)
    cv.line([(-dw / 2, -dh * 0.7), (dw / 2, -dh * 0.7)], WOOD_D, 2)
    cv.line([(-dw / 2, -dh * 0.25), (dw / 2, -dh * 0.25)], WOOD_D, 2)
    cv.ell(dw / 2 - 6, -18, dw / 2 - 3, -15, (200, 170, 90))
    cv.rect(-dw / 2 - 6, -1, dw / 2 + 6, 3, (150, 140, 128))
    # вікна першого поверху
    for wx in (-w / 3 + 2, w / 3 - 2):
        window(cv, lit, wx, -h1 + 10, 16, 16, season, rng=rng)
    # ліхтар біля дверей
    lx = -dw / 2 - 12
    cv.rect(lx - 1, -30, lx + 6, -28, (40, 30, 24))
    cv.rect(lx - 3, -28, lx + 4, -18, (40, 30, 24))
    cv.rect(lx - 2, -27, lx + 3, -19, (230, 180, 90))
    lit.ell(lx - 8, -32, lx + 9, -14, (255, 200, 110, 180))
    lit.rect(lx - 2, -27, lx + 3, -19, (255, 236, 170, 255))
    # сніг на підвіконнях/карнизі
    if snow:
        cv.rect(-w / 2 - 3, yt + h2 - 6, w / 2 + 3, yt + h2 - 3, SNOW)
        cv.rect(-w / 2 - 3, yt - 3, w / 2 + 3, yt + 1, SNOW)
    extra = {"smoke": [smoke] + ([annex_smoke] if annex else []), "lamp": [lx, -23], "kind": "house"}
    save(name, cv, extra, lit)

# ===================================================================== ДЕРЕВА
TREE_PAL = {
    "summer": [(28, 62, 30), (48, 96, 40), (82, 134, 50), (138, 180, 74)],
    "spring": [(44, 88, 38), (72, 124, 48), (112, 162, 62), (170, 206, 96)],
    "autumn_a": [(110, 40, 18), (186, 82, 26), (230, 146, 44), (252, 204, 96)],
    "autumn_b": [(118, 64, 18), (196, 128, 34), (236, 184, 60), (252, 228, 132)],
    "autumn_c": [(96, 30, 22), (166, 52, 28), (214, 96, 36), (246, 156, 70)],
}

def blob_crown(cv, cx, cy, r, pal, rng, sq=0.82, n=26):
    # купчаста крона: темна основа → середні купи → світлі зверху-зліва → крапчасте листя
    pts = []
    for i in range(n):
        a = rng.random() * math.tau
        d = r * math.sqrt(rng.random()) * 0.72
        pts.append((cx + math.cos(a) * d, cy + math.sin(a) * d * sq, r * rng.uniform(0.32, 0.48)))
    for (x, y, rr) in pts:
        cv.ell(x - rr, y - rr * sq, x + rr, y + rr * sq, pal[0])
    for (x, y, rr) in pts:
        cv.ell(x - rr * 0.86 - 1, y - rr * sq * 0.9 - 2, x + rr * 0.8 - 1, y + rr * sq * 0.6 - 2, pal[1])
    for (x, y, rr) in pts:
        if (x - cx) + (y - cy) < r * 0.25:
            cv.ell(x - rr * 0.6 - 3, y - rr * sq * 0.75 - 4, x + rr * 0.4 - 3, y + rr * sq * 0.2 - 4, pal[2])
    for (x, y, rr) in pts:
        if (x - cx) + (y - cy) < -r * 0.25 and rng.random() < 0.7:
            cv.ell(x - rr * 0.35 - 4, y - rr * sq * 0.45 - 6, x + rr * 0.15 - 4, y - 6, pal[3])
    # крапки-листочки
    for _ in range(int(r * r * 0.35)):
        a = rng.random() * math.tau; d = r * math.sqrt(rng.random()) * 0.8
        x, y = cx + math.cos(a) * d, cy + math.sin(a) * d * sq
        lvl = 3 if (x - cx) + (y - cy) < -r * 0.2 else (0 if (x - cx) + (y - cy) > r * 0.4 else rng.choice((1, 2)))
        cv.rect(x, y, x + 1.5, y + 1.5, pal[lvl])

def trunk(cv, h, wbase, col=(92, 64, 42)):
    cv.poly([(-wbase, 0), (-wbase * 0.45, -h), (wbase * 0.45, -h), (wbase, 0)], col)
    cv.poly([(wbase * 0.1, 0), (wbase * 0.1, -h), (wbase * 0.45, -h), (wbase, 0)], shade(col, 0.7))
    cv.line([(-wbase * 0.3, -2), (-wbase * 0.2, -h * 0.7)], shade(col, 1.25), 1)
    # коріння
    cv.poly([(-wbase - 5, 1), (-wbase, -5), (-wbase + 3, 1)], shade(col, 0.85))
    cv.poly([(wbase + 5, 1), (wbase, -5), (wbase - 3, 1)], shade(col, 0.6))

def bare_branches(cv, x, y, ang, length, width, depth, rng, col, snow=True):
    if depth == 0 or length < 4:
        return
    x2, y2 = x + math.cos(ang) * length, y + math.sin(ang) * length * 0.85
    cv.line([(x, y), (x2, y2)], col, width)
    if snow and ang < -0.3 and ang > -2.8:
        cv.line([(x, y - width * 0.5), (x2, y2 - width * 0.5)], SNOW, max(1, width * 0.45))
    for k in range(2 if depth > 1 else 3):
        bare_branches(cv, x2, y2, ang + rng.uniform(-0.75, 0.75), length * rng.uniform(0.6, 0.78), max(1, width * 0.65), depth - 1, rng, col, snow)

def tree(name, variant, season, seed, fruit=True):
    rng = random.Random(seed)
    if variant == "pine":
        cv = Canvas(90, 150, 45, 140)
        trunk(cv, 22, 6, (84, 58, 40))
        dark, mid, lite = (22, 54, 40), (36, 82, 54), (66, 118, 70)
        if season == "autumn":
            dark, mid, lite = (30, 54, 34), (50, 82, 46), (90, 116, 60)
        for i in range(5):
            y = -18 - i * 22
            hw = 38 - i * 6.5
            cv.poly([(-hw, y), (0, y - 40), (hw, y)], dark)
            cv.poly([(-hw + 4, y - 3), (0, y - 38), (hw * 0.25, y - 3)], mid)
            cv.poly([(-hw + 8, y - 6), (-2, y - 34), (-hw * 0.2, y - 6)], lite)
            for k in range(int(hw)):
                px = -hw + rng.random() * hw * 2
                cv.rect(px, y - rng.random() * 4, px + 1.5, y + 1, dark if px > 0 else mid)
            if season == "winter":
                cv.poly([(-hw + 3, y - 4), (0, y - 38), (hw * 0.4, y - 10), (-hw * 0.3, y - 2)], SNOW)
                cv.poly([(-hw + 3, y - 2), (-hw * 0.3, y), (-hw * 0.3, y - 3)], SNOW_SH)
        save(name, cv, {"kind": "tree", "radius": 10})
        return
    big = variant != "apple"
    r = rng.uniform(56, 66) if big else 44
    th = 34 if big else 26
    cw = int(r * 2 + 30)
    ch = int(r * 2 * 0.82 + th + 24)
    cv = Canvas(cw, ch, cw // 2, ch - 8)
    trunk(cv, th + 8, 11 if big else 7)
    cy = -th - r * 0.72
    if season == "winter":
        col = (78, 62, 54)
        for k in range(5):
            bare_branches(cv, rng.uniform(-3, 3), -th, -math.pi / 2 + rng.uniform(-1.0, 1.0), r * 0.55, 4 if big else 3, 4, rng, col)
        # невеликі залишки снігу на кроні
        save(name, cv, {"kind": "tree", "radius": 12 if big else 9})
        return
    if season == "autumn":
        pal = TREE_PAL[rng.choice(["autumn_a", "autumn_a", "autumn_b", "autumn_c"])]
        if variant == "apple":
            pal = TREE_PAL["autumn_b"]
    else:
        pal = TREE_PAL[season]
    # гілки, що визирають з-під крони
    for s in (-1, 1):
        cv.line([(0, -th + 4), (s * r * 0.45, cy + r * 0.3)], (80, 56, 38), 3)
    blob_crown(cv, 0, cy, r, pal, rng, n=30 if big else 22)
    if variant == "apple" and fruit:
        if season in ("summer", "autumn"):
            for _ in range(16):
                a = rng.random() * math.tau; d = r * math.sqrt(rng.random()) * 0.8
                x, y = math.cos(a) * d, cy + math.sin(a) * d * 0.82
                cv.ell(x - 2.5, y - 2.5, x + 2.5, y + 2.5, (196, 34, 30))
                cv.rect(x - 1.5, y - 2, x - 0.5, y - 1, (250, 150, 140))
        if season == "spring":
            for _ in range(70):
                a = rng.random() * math.tau; d = r * math.sqrt(rng.random()) * 0.92
                x, y = math.cos(a) * d, cy + math.sin(a) * d * 0.82
                cv.rect(x, y, x + 2, y + 2, rng.choice([(252, 236, 240), (246, 186, 206), (252, 252, 252)]))
    save(name, cv, {"kind": "tree", "radius": 12 if big else 9})

def apple_tree_empty(season):
    # яблуня без яблук (після збору) — те саме, але без плодів: малюємо як summer-крону іншого сида
    pass

# ===================================================================== РЕКВІЗИТ
def bush(name, season, seed):
    rng = random.Random(seed)
    cv = Canvas(48, 40, 24, 34)
    if season == "winter":
        cv.ell(-18, -20, 18, 2, SNOW_SH)
        cv.ell(-17, -22, 15, -2, SNOW)
        for k in range(5):
            x = rng.uniform(-14, 14)
            cv.line([(x, -6), (x + rng.uniform(-4, 4), -20)], (80, 64, 56), 1.5)
        save(name, cv, {"kind": "bush"})
        return
    pal = TREE_PAL["autumn_c" if rng.random() < 0.5 else "autumn_a"] if season == "autumn" else TREE_PAL[season]
    blob_crown(cv, 0, -12, 17, pal, rng, sq=0.75, n=12)
    if season in ("spring", "summer") and rng.random() < 0.6:
        for _ in range(10):
            x, y = rng.uniform(-13, 13), rng.uniform(-22, -4)
            cv.rect(x, y, x + 2, y + 2, rng.choice([(240, 90, 110), (250, 230, 120), (250, 250, 250)]))
    save(name, cv, {"kind": "bush"})

def flowerbush(name, season, seed):
    rng = random.Random(seed)
    cv = Canvas(52, 50, 26, 44)
    if season == "winter":
        cv.ell(-20, -18, 20, 2, SNOW_SH); cv.ell(-19, -20, 17, -1, SNOW)
        for k in range(6):
            x = rng.uniform(-15, 15); cv.line([(x, -8), (x + rng.uniform(-3, 3), -24)], (80, 64, 56), 1.5)
        save(name, cv, {"kind": "bush"}); return
    leaf = TREE_PAL["summer"] if season != "autumn" else [(60, 70, 30), (96, 104, 40), (140, 136, 54), (180, 170, 80)]
    blob_crown(cv, 0, -16, 20, leaf, rng, sq=0.8, n=14)
    pal = {"spring": [(240, 96, 120), (252, 220, 90), (250, 250, 250), (200, 140, 230)],
           "summer": [(232, 60, 56), (252, 200, 50), (250, 246, 236), (170, 110, 236)],
           "autumn": [(246, 170, 40), (232, 110, 36), (250, 214, 90), (200, 60, 50)]}[season]
    for _ in range(26):
        x, y = rng.uniform(-16, 16), rng.uniform(-32, -4)
        c = rng.choice(pal)
        r = rng.choice((1.5, 2, 2.5))
        cv.ell(x - r, y - r, x + r, y + r, c)
        cv.rect(x - 0.5, y - 0.5, x + 0.5, y + 0.5, (90, 60, 20) if season == "autumn" else shade(c, 1.2))
    save(name, cv, {"kind": "bush"})

def leafpile(name, seed):
    rng = random.Random(seed)
    cv = Canvas(40, 20, 20, 16)
    for _ in range(70):
        x, y = rng.gauss(0, 7), rng.gauss(-4, 2.5)
        c = rng.choice([(214, 112, 36), (232, 160, 52), (178, 64, 28), (240, 190, 80), (150, 70, 30)])
        cv.ell(x - 2, y - 1.3, x + 2, y + 1.3, c)
    save(name, cv, {"kind": "prop"})

def lamp(name, season):
    cv = Canvas(30, 92, 15, 86)
    lit = Canvas(30, 92, 15, 86)
    cv.rect(-5, -4, 5, 0, (60, 54, 50))
    cv.rect(-2, -66, 2, -3, (44, 38, 36))
    cv.rect(-1, -66, 0, -3, (90, 80, 76))
    cv.rect(-8, -70, 8, -66, (44, 38, 36))
    cv.poly([(-7, -70), (0, -80), (7, -70)], (40, 34, 32))
    cv.rect(-6, -84, 6, -80, (40, 34, 32))
    cv.rect(-5, -79, 5, -70, (238, 196, 110))
    cv.line([(0, -79), (0, -70)], (60, 50, 40), 1)
    lit.rect(-5, -79, 5, -70, (255, 240, 180, 255))
    if season == "winter":
        cv.rect(-7, -87, 7, -83, SNOW)
    save(name, cv, {"kind": "lamp", "light": [0, -75]}, lit)

def barrel(name, season):
    cv = Canvas(30, 36, 15, 32)
    cv.rect(-11, -26, 11, 0, (120, 80, 46))
    cv.rect(2, -26, 11, 0, (90, 58, 34))
    cv.ell(-11, -32, 11, -22, (140, 96, 58))
    cv.ell(-8, -30, 8, -24, (92, 62, 38))
    for y in (-22, -6):
        cv.rect(-11, y, 11, y + 3, (60, 56, 56))
    for x in (-6, 0, 6):
        cv.line([(x, -24), (x, -1)], (86, 56, 32), 1)
    if season == "winter":
        cv.ell(-10, -33, 10, -25, SNOW)
    save(name, cv, {"kind": "prop"})

def crate(name, season):
    cv = Canvas(32, 34, 16, 30)
    cv.rect(-13, -18, 13, 0, (150, 108, 64))
    cv.poly([(-13, -18), (-9, -26), (15, -26), (13, -18)], (178, 132, 80))
    cv.poly([(13, -18), (15, -26), (15, -6), (13, 0)], (110, 78, 46))
    for y in (-14, -6):
        cv.line([(-13, y), (13, y)], (100, 70, 40), 1)
    cv.line([(-13, -18), (13, 0)], (110, 78, 46), 2)
    for k in range(4):
        cv.ell(-8 + k * 5, -27, -3 + k * 5, -22, (210, 120, 40) if k % 2 else (190, 40, 36))
    if season == "winter":
        cv.poly([(-13, -19), (-9, -28), (15, -28), (13, -19)], SNOW)
    save(name, cv, {"kind": "prop"})

def sack(name, season):
    cv = Canvas(26, 30, 13, 27)
    cv.ell(-10, -18, 10, 0, (190, 170, 126))
    cv.ell(-2, -18, 10, 0, (160, 140, 100))
    cv.poly([(-5, -18), (0, -26), (5, -18)], (180, 160, 118))
    cv.line([(-5, -19), (5, -19)], (110, 80, 50), 2)
    if season == "winter":
        cv.ell(-8, -22, 6, -16, SNOW)
    save(name, cv, {"kind": "prop"})

def pumpkin(name, seed):
    rng = random.Random(seed)
    cv = Canvas(22, 18, 11, 15)
    c = rng.choice([(226, 116, 30), (238, 140, 36), (210, 96, 28)])
    cv.ell(-9, -12, 9, 0, shade(c, 0.8))
    cv.ell(-6, -12, 6, 0, c)
    cv.ell(-3, -11, 3, -1, shade(c, 1.15))
    cv.rect(-1, -15, 1, -11, (70, 90, 40))
    cv.ell(1, -15, 6, -12, (80, 120, 46))
    save(name, cv, {"kind": "prop"})

def crop(name, item, season, ready=True):
    cv = Canvas(30, 24, 15, 20)
    cv.ell(-13, -7, 13, 3, (66, 44, 28))
    if season == "winter":
        cv.ell(-12, -8, 12, 2, SNOW)
        save(name, cv, {"kind": "crop"})
        return
    rng = random.Random(hash(name) & 0xffff)
    if not ready:
        for k in range(3):
            x = -8 + k * 8
            cv.line([(x, -2), (x - 1, -6)], (90, 150, 60), 1.5)
            cv.line([(x, -2), (x + 2, -5)], (90, 150, 60), 1.5)
        save(name, cv, {"kind": "crop"})
        return
    if item == "cabbage":
        for k in (-7, 6):
            cv.ell(k - 7, -14, k + 7, 0, (70, 120, 60))
            cv.ell(k - 5, -12, k + 5, -2, (126, 178, 96))
            cv.ell(k - 3, -10, k + 3, -4, (166, 206, 130))
    elif item == "carrot":
        for k in range(4):
            x = -9 + k * 6
            for a in (-0.5, 0, 0.5):
                cv.line([(x, -2), (x + math.sin(a) * 6, -2 - math.cos(a) * 9)], (80, 150, 60), 1.5)
            cv.rect(x - 1.5, -3, x + 1.5, 0, (236, 120, 36))
    else:  # onion
        for k in range(4):
            x = -9 + k * 6
            cv.ell(x - 3, -5, x + 3, 0, (220, 176, 110))
            cv.line([(x, -4), (x - 1, -14)], (100, 160, 70), 1.5)
            cv.line([(x, -4), (x + 2, -12)], (100, 160, 70), 1.5)
    save(name, cv, {"kind": "crop"})

def tomato(name, season):
    cv = Canvas(22, 40, 11, 36)
    cv.rect(-1, -34, 1, 0, (140, 110, 70))
    if season == "winter":
        cv.rect(-2, -37, 2, -34, SNOW)
        save(name, cv, {"kind": "prop"})
        return
    rng = random.Random(hash(name) & 0xffff)
    g = (70, 126, 52) if season != "autumn" else (110, 120, 50)
    for k in range(9):
        y = -6 - k * 3.2
        cv.ell(-8 + rng.uniform(-2, 2), y - 4, 8 + rng.uniform(-2, 2), y + 3, shade(g, rng.uniform(0.75, 1.15)))
    if season in ("summer", "autumn"):
        for k in range(6):
            x, y = rng.uniform(-6, 6), rng.uniform(-28, -6)
            cv.ell(x - 2.5, y - 2.5, x + 2.5, y + 2.5, (214, 44, 32))
            cv.rect(x - 1, y - 2, x, y - 1, (250, 160, 140))
    save(name, cv, {"kind": "prop"})

def scarecrow(name, season):
    cv = Canvas(44, 66, 22, 62)
    cv.rect(-1.5, -56, 1.5, 0, (110, 80, 50))
    cv.rect(-18, -42, 18, -39, (110, 80, 50))
    cv.poly([(-14, -44), (14, -44), (10, -20), (-10, -20)], (150, 70, 50))
    cv.poly([(-14, -44), (-20, -38), (-14, -36)], (220, 190, 100))
    cv.poly([(14, -44), (20, -38), (14, -36)], (220, 190, 100))
    cv.ell(-7, -58, 7, -44, (226, 200, 140))
    cv.rect(-3, -53, -1, -51, (40, 30, 30)); cv.rect(2, -53, 4, -51, (40, 30, 30))
    cv.poly([(-13, -56), (13, -56), (0, -66)], (120, 90, 50))
    cv.rect(-13, -57, 13, -55, (90, 64, 40))
    if season == "winter":
        cv.poly([(-12, -58), (12, -58), (0, -67)], SNOW)
        cv.rect(-18, -44, 18, -42, SNOW)
    save(name, cv, {"kind": "prop"})

def well(name, season):
    cv = Canvas(70, 80, 35, 70)
    st = (138, 128, 116)
    cv.ell(-26, -26, 26, 4, shade(st, 0.7))
    cv.rect(-26, -16, 26, -4, shade(st, 0.85))
    cv.ell(-26, -30, 26, -6, st)
    for k in range(12):
        a = k / 12 * math.tau
        x, y = math.cos(a) * 22, -18 + math.sin(a) * 9
        cv.ell(x - 6, y - 4, x + 6, y + 4, shade(st, 0.9 + 0.2 * math.sin(a * 3)))
    cv.ell(-17, -25, 17, -11, (20, 34, 44) if season != "winter" else (110, 160, 210))
    for s in (-1, 1):
        cv.rect(s * 22 - 2, -62, s * 22 + 2, -14, WOOD)
    cv.poly([(-30, -58), (0, -74), (30, -58), (0, -64)], (110, 60, 44))
    cv.poly([(0, -74), (30, -58), (0, -64)], (80, 46, 34))
    cv.rect(-20, -50, 20, -47, WOOD_D)
    cv.line([(4, -47), (4, -32)], (60, 50, 40), 1)
    cv.rect(0, -34, 8, -27, (120, 86, 50))
    if season == "winter":
        cv.poly([(-30, -60), (0, -76), (30, -60), (0, -66)], SNOW)
        cv.ell(-26, -31, 26, -24, SNOW)
    save(name, cv, {"kind": "prop"})

def stall(name, season):
    cv = Canvas(120, 90, 60, 80)
    cv.rect(-50, -30, 50, 0, (130, 92, 56))
    cv.rect(-50, -30, 50, -25, (160, 116, 70))
    for x in (-48, 44):
        cv.rect(x, -70, x + 4, 0, WOOD_D)
    # товар
    for k in range(7):
        x = -42 + k * 12
        c = [(214, 54, 40), (236, 150, 40), (126, 176, 80), (200, 150, 70)][k % 4]
        cv.ell(x, -36, x + 10, -27, shade(c, 0.85))
        cv.ell(x + 2, -36, x + 7, -31, c)
    # смугастий навіс
    for k in range(9):
        x0 = -56 + k * 12.5
        c = (190, 52, 44) if k % 2 == 0 else (236, 220, 186)
        cv.poly([(x0, -86), (x0 + 12.5, -86), (x0 + 13.5, -66), (x0 + 1, -66)], c)
        cv.ell(x0 + 1, -70, x0 + 13.5, -62, c)
    cv.line([(-56, -86), (56.5, -86)], shade((190, 52, 44), 0.6), 2)
    if season == "winter":
        cv.rect(-56, -90, 57, -84, SNOW)
    save(name, cv, {"kind": "prop"})

def rock(name, size, season, seed):
    rng = random.Random(seed)
    s = 1.0 if size == 1 else 1.8
    cv = Canvas(int(50 * s), int(36 * s), int(25 * s), int(30 * s))
    st = (128, 120, 112)
    cv.ell(-18 * s, -20 * s, 18 * s, 2 * s, shade(st, 0.6))
    cv.ell(-17 * s, -22 * s, 12 * s, -2 * s, st)
    cv.ell(-13 * s, -21 * s, 2 * s, -10 * s, shade(st, 1.2))
    cv.ell(-4 * s, -14 * s, 16 * s, 1 * s, shade(st, 0.78))
    for _ in range(int(20 * s)):
        x, y = rng.uniform(-14, 12) * s, rng.uniform(-18, -2) * s
        cv.rect(x, y, x + 1.5, y + 1.5, shade(st, rng.uniform(0.6, 1.3)))
    if season != "winter":
        cv.ell(-16 * s, -6 * s, -6 * s, 1 * s, (80, 110, 56))
    else:
        cv.ell(-16 * s, -24 * s, 8 * s, -14 * s, SNOW)
    save(name, cv, {"kind": "prop"})

def herb(name, season):
    cv = Canvas(24, 20, 12, 17)
    if season == "winter":
        cv.ell(-8, -6, 8, 1, SNOW)
        save(name, cv, {"kind": "prop"}); return
    for a in range(-3, 4):
        cv.line([(0, 0), (a * 2.5, -9 - abs(3 - abs(a)) * 1.5)], (70, 140, 70), 1.5)
    for a in (-6, 0, 6):
        cv.ell(a - 2, -14, a + 2, -10, (170, 120, 220))
    save(name, cv, {"kind": "prop"})

def boat(name, season):
    cv = Canvas(40, 80, 20, 70)
    hull = (110, 72, 42)
    cv.ell(-14, -66, 14, -2, shade(hull, 0.7))
    cv.ell(-12, -64, 12, -4, (80, 54, 34))
    for y in (-48, -24):
        cv.rect(-12, y, 12, y + 4, hull)
    cv.line([(8, -40), (26, -20)], WOOD, 2)
    if season == "winter":
        cv.ell(-10, -60, 10, -8, SNOW)
    save(name, cv, {"kind": "prop"})

def sign_bread(name, season):
    cv = Canvas(40, 70, 20, 64)
    cv.rect(-2, -62, 2, 0, WOOD_D)
    cv.rect(-2, -58, 16, -55, WOOD_D)
    cv.rect(-2, -52, 18, -34, (150, 110, 64))
    cv.rect(-2, -52, 18, -34, None, WOOD_D, 1)
    cv.ell(1, -48, 15, -38, (210, 150, 70))
    cv.line([(4, -45), (7, -41)], (150, 96, 40), 1); cv.line([(8, -46), (11, -42)], (150, 96, 40), 1)
    if season == "winter":
        cv.rect(-3, -55, 19, -52, SNOW)
    save(name, cv, {"kind": "prop"})

def fence(name, horizontal, season):
    if horizontal:
        cv = Canvas(30, 30, 0, 26)
        for x in (1, 15):
            cv.rect(x, -22, x + 4, 0, (120, 84, 50)); cv.rect(x + 3, -22, x + 4, 0, (84, 58, 36))
        for y in (-18, -9):
            cv.rect(0, y, 30, y + 3, (146, 104, 62))
            cv.line([(0, y + 3), (30, y + 3)], (90, 62, 38), 1)
        if season == "winter":
            for x in (0, 14):
                cv.rect(x, -25, x + 6, -22, SNOW)
            cv.rect(0, -20, 30, -18, SNOW)
    else:
        cv = Canvas(12, 46, 6, 40)
        cv.rect(-2, -22, 2, 0, (120, 84, 50))
        cv.rect(-1, -36, 1, -2, (146, 104, 62))
        cv.rect(-2, -36, 2, -32, (146, 104, 62))
        if season == "winter":
            cv.rect(-3, -25, 3, -22, SNOW)
    save(name, cv, {"kind": "fence"})

def snowman(name):
    cv = Canvas(36, 54, 18, 48)
    cv.ell(-14, -22, 14, 2, SNOW_SH); cv.ell(-13, -24, 12, -1, SNOW)
    cv.ell(-10, -38, 10, -18, SNOW_SH); cv.ell(-9, -39, 8, -19, SNOW)
    cv.ell(-7, -50, 7, -36, SNOW)
    cv.rect(-3, -45, -1, -43, (30, 30, 30)); cv.rect(2, -45, 4, -43, (30, 30, 30))
    cv.poly([(0, -42), (7, -41), (0, -40)], (236, 120, 40))
    cv.rect(-9, -36, 9, -33, (190, 50, 40))
    save(name, cv, {"kind": "prop"})

def waterfall_frames(width):
    # каскад: вода спадає з уступу (4 кадри), смуги рухаються вниз, піна внизу
    frames = []
    H_ = 70
    for f in range(4):
        rng = random.Random(100 + f)
        cv = Canvas(width + 20, H_ + 24, (width + 20) // 2, H_)
        cv.rect(-width / 2, -H_, width / 2, -6, (52, 96, 118, 255))
        for k in range(int(width / 2)):
            x = -width / 2 + k * 2
            ph = (k * 37) % 23
            for y0 in range(-H_ - 23 + ((f * 6 + ph) % 23), 0, 23):
                l = 8 + (k * 13) % 9
                c = (150, 198, 220) if (k * 7) % 5 else (226, 244, 252)
                cv.line([(x, max(-H_, y0)), (x, min(-6, y0 + l))], c, 1.6)
        cv.rect(-width / 2, -H_, width / 2, -H_ + 4, (200, 230, 244))
        for _ in range(70):
            x = rng.uniform(-width / 2 - 4, width / 2 + 4); y = rng.uniform(-10, 14)
            r = rng.uniform(2.5, 6)
            cv.ell(x - r, y - r * 0.6, x + r, y + r * 0.6, rng.choice([(236, 248, 252), (200, 228, 240)]))
        frames.append(cv.result())
    w0, h0 = frames[0].size
    sheet = Image.new("RGBA", (w0 * 4, h0))
    for i, im in enumerate(frames):
        sheet.paste(im, (i * w0, 0))
    sheet.save(os.path.join(OUT, "waterfall.png"))
    MANI["waterfall"] = {"anchor": [w0 // 2, H_], "size": [w0, h0], "hframes": 4, "kind": "fx"}

def ledge(name, width, season):
    cv = Canvas(width + 70, 70, (width + 70) // 2, 40)
    st = (110, 104, 98)
    rng = random.Random(5)
    for k in range(int((width + 60) / 14)):
        x = -(width + 60) / 2 + k * 14 + rng.uniform(-2, 2)
        r = rng.uniform(9, 14)
        cv.ell(x - r, -40 - r * 0.4, x + r, -40 + r * 0.9, shade(st, rng.uniform(0.75, 1.15)))
        cv.ell(x - r * 0.6, -40 - r * 0.4, x + r * 0.2, -40 + r * 0.1, shade(st, 1.3))
        if season == "winter":
            cv.ell(x - r, -44 - r * 0.4, x + r * 0.6, -40, SNOW)
    save(name, cv, {"kind": "prop"})

# ===================================================================== ІНТЕР'ЄР (дім Ейри)
def interior():
    W_, H_ = 520, 380
    cv = Canvas(W_, H_, 0, 0)
    lit = Canvas(W_, H_, 0, 0)
    rng = random.Random(3)
    # підлога — дошки
    for y in range(110, H_ - 20, 12):
        x = -rng.randint(0, 60)
        while x < W_:
            l = rng.randint(50, 110)
            c = shade((132, 92, 58), rng.uniform(0.82, 1.12))
            cv.rect(x, y, x + l - 1, y + 11, c)
            cv.line([(x, y + 11), (x + l, y + 11)], shade(c, 0.55), 1)
            cv.line([(x + l - 1, y), (x + l - 1, y + 11)], shade(c, 0.6), 1)
            x += l
    # задня стіна: камінь + брус
    cv.rect(0, 0, W_, 110, (150, 132, 110))
    for y in range(0, 108, 10):
        o = 0 if (y // 10) % 2 else 9
        for x in range(-o, W_, 18):
            cv.rect(x + 1, y + 1, x + 17, y + 9, shade((150, 132, 110), rng.uniform(0.8, 1.1)))
    cv.rect(0, 96, W_, 112, (74, 50, 32))
    cv.rect(0, 0, W_, 8, (74, 50, 32))
    for x in (0, 170, 340, W_ - 12):
        cv.rect(x, 0, x + 12, 110, (74, 50, 32))
    # бічні стіни
    cv.rect(0, 0, 16, H_, (96, 70, 46)); cv.rect(W_ - 16, 0, W_, H_, (96, 70, 46))
    cv.rect(0, H_ - 20, W_, H_, (96, 70, 46))
    # проріз дверей унизу
    cv.rect(W_ / 2 - 24, H_ - 22, W_ / 2 + 24, H_, (60, 40, 26))
    # вікно
    cv.rect(236, 22, 284, 70, WOOD_D); cv.rect(240, 26, 280, 66, (120, 160, 190))
    cv.line([(260, 26), (260, 66)], WOOD_D, 2); cv.line([(240, 46), (280, 46)], WOOD_D, 2)
    lit.rect(240, 26, 280, 66, (140, 190, 255, 120))
    # ліжко (ліворуч)
    cv.rect(30, 116, 130, 250, (100, 66, 40))
    cv.rect(36, 122, 124, 244, (220, 210, 190))
    cv.rect(36, 122, 124, 150, (240, 236, 226))
    cv.rect(36, 160, 124, 244, (150, 60, 50))
    for y in range(168, 240, 12):
        cv.line([(36, y), (124, y)], (120, 44, 40), 1)
    cv.rect(30, 108, 130, 122, (80, 52, 32))
    # вогнище/піч (праворуч)
    cv.rect(400, 20, 500, 140, (120, 110, 104))
    cv.rect(392, 96, 508, 108, (90, 80, 76))
    cv.ell(418, 64, 482, 140, (40, 30, 26)); cv.rect(418, 100, 482, 140, (40, 30, 26))
    cv.ell(426, 106, 474, 136, (230, 120, 40))
    lit.ell(412, 84, 488, 150, (255, 150, 60, 200))
    lit.ell(430, 108, 470, 134, (255, 230, 130, 255))
    cv.ell(440, 112, 470, 132, (60, 56, 56))  # казанок
    cv.rect(400, 140, 500, 150, (90, 80, 76))
    # стіл і стільці
    cv.rect(212, 190, 312, 250, (120, 82, 50)); cv.rect(212, 190, 312, 198, (150, 104, 64))
    for x in (218, 302):
        cv.rect(x, 248, x + 6, 262, (80, 54, 34))
    cv.ell(240, 204, 256, 214, (230, 230, 220)); cv.ell(266, 206, 290, 218, (200, 140, 70))
    for x in (190, 318):
        cv.rect(x, 206, x + 18, 236, (110, 76, 46))
    # килим
    cv.ell(170, 262, 350, 350, (150, 60, 46)); cv.ell(186, 270, 334, 342, (190, 140, 80))
    cv.ell(206, 280, 314, 332, (150, 60, 46))
    # полиці з посудом
    cv.rect(40, 30, 150, 36, (90, 60, 36)); cv.rect(40, 66, 150, 72, (90, 60, 36))
    for k in range(5):
        cv.ell(46 + k * 20, 16, 60 + k * 20, 30, [(170, 110, 70), (90, 120, 160), (200, 190, 160)][k % 3])
        cv.rect(46 + k * 20, 52, 58 + k * 20, 66, [(120, 160, 80), (190, 70, 50), (220, 190, 90)][k % 3])
    # скриня
    cv.rect(330, 120, 386, 150, (120, 80, 46)); cv.rect(330, 132, 386, 136, (70, 60, 50))
    save("interior_home", cv, {"kind": "interior", "door": [W_ / 2, H_ - 30], "bed": [80, 200], "hearth": [450, 165],
                               "spawn": [W_ / 2, H_ - 60]}, lit)

# ===================================================================== ПЕРСОНАЖІ (зменшення HD-аркушів до масштабу 2D)
def characters():
    src = os.path.join(ROOT, "assets", "sprites")
    for n in ["human_f", "human_m", "npc_baker", "npc_farmer", "npc_trader"]:
        im = Image.open(os.path.join(src, n + ".png")).convert("RGBA")
        meta = json.load(open(os.path.join(src, n + ".json")))
        hf, vf = meta["hframes"], meta["vframes"]
        fw, fh = im.width // hf, im.height // vf
        k = 62.0 / fh
        nw, nh = max(1, round(fw * k)), 62
        sheet = Image.new("RGBA", (nw * hf, nh * vf))
        for j in range(vf):
            for i in range(hf):
                fr = im.crop((i * fw, j * fh, (i + 1) * fw, (j + 1) * fh)).resize((nw, nh), Image.LANCZOS)
                a = np.array(fr)
                a[..., 3] = np.where(a[..., 3] > 100, 255, 0).astype(np.uint8)
                # легкий темний контур для читабельності на траві
                al = a[..., 3] > 0
                ol = np.zeros_like(al)
                ol[1:, :] |= al[:-1, :]; ol[:-1, :] |= al[1:, :]; ol[:, 1:] |= al[:, :-1]; ol[:, :-1] |= al[:, 1:]
                ol &= ~al
                a[ol] = (36, 26, 22, 255)
                sheet.paste(Image.fromarray(a), (i * nw, j * nh))
        sheet.save(os.path.join(OUT, "char_" + n + ".png"))
        m2 = dict(meta); m2["anchor"] = [nw // 2, nh - 2]
        json.dump(m2, open(os.path.join(OUT, "char_" + n + ".json"), "w"), ensure_ascii=False, indent=1)
    for n, h in (("fox", 24), ("hare", 22)):
        im = Image.open(os.path.join(src, n + ".png")).convert("RGBA")
        k = h / im.height
        fr = im.resize((max(1, round(im.width * k)), h), Image.LANCZOS)
        a = np.array(fr); a[..., 3] = np.where(a[..., 3] > 100, 255, 0).astype(np.uint8)
        Image.fromarray(a).save(os.path.join(OUT, "char_" + n + ".png"))

# ===================================================================== ЗБІРКА
def build():
    M = json.load(open(os.path.join(ROOT, "data", "world2d", "kavasato.json")))
    seen = set()
    for o in M["objects"]:
        if o["kind"] == "house":
            key = (o["variant"], o["w"], bool(o.get("annex")))
            if key in seen:
                continue
            seen.add(key)
            for s in SEASONS:
                house("house_%s_%d_%s" % (o["variant"], o["w"], s), o["w"], o["variant"], s, bool(o.get("annex")), seed=o["w"] + len(o["variant"]))
    for s in SEASONS:
        for v in ("oak", "apple", "pine"):
            for k in range(3 if v != "apple" else 2):
                tree("tree_%s%d_%s" % (v, k, s), v, s, seed=k * 31 + 7)
                if v == "apple":
                    tree("tree_%s%d_%s_picked" % (v, k, s), v, s, seed=k * 31 + 7, fruit=False)
        for k in range(3):
            bush("bush%d_%s" % (k, s), s, k + 3)
        for k in range(2):
            flowerbush("flowerbush%d_%s" % (k, s), s, 40 + k)
        lamp("lamp_" + s, s); barrel("barrel_" + s, s); crate("crate_" + s, s); sack("sack_" + s, s)
        tomato("tomato_" + s, s); scarecrow("scarecrow_" + s, s); well("well_" + s, s); stall("stall_" + s, s)
        herb("herb_" + s, s); boat("boat_" + s, s); sign_bread("sign_bread_" + s, s)
        fence("fence_h_" + s, True, s); fence("fence_v_" + s, False, s)
        for it in ("cabbage", "carrot", "onion"):
            crop("crop_%s_%s" % (it, s), it, s)
        crop("crop_sprout_" + s, "", s, ready=False)
        for k in range(3):
            rock("rock1_%d_%s" % (k, s), 1, s, k)
        rock("rock2_0_" + s, 2, s, 9)
        ledge("ledge_" + s, M["rivers"][0][1] - M["rivers"][0][0], s)
    for k in range(3):
        pumpkin("pumpkin%d" % k, k)
        leafpile("leafpile%d" % k, 60 + k)
    tree_empty = None
    snowman("snowman")
    interior()
    sh = Canvas(26, 12, 13, 6)
    sh.ell(-11, -4, 11, 4, (0, 0, 0, 150))
    im = sh.result(hard=False); im.save(os.path.join(OUT, "shadow_small.png"))
    MANI["shadow_small"] = {"anchor": [13, 6], "size": [26, 12]}
    glow = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    ga = np.zeros((128, 128, 4), np.uint8)
    yy, xx = np.mgrid[0:128, 0:128]
    r = np.sqrt((xx - 63.5) ** 2 + (yy - 63.5) ** 2) / 64.0
    al = np.clip(1 - r, 0, 1) ** 2
    ga[..., 0] = 255; ga[..., 1] = 190; ga[..., 2] = 110; ga[..., 3] = (al * 255).astype(np.uint8)
    Image.fromarray(ga).save(os.path.join(OUT, "glow.png"))
    MANI["glow"] = {"anchor": [64, 64], "size": [128, 128]}
    waterfall_frames(M["rivers"][0][1] - M["rivers"][0][0])
    characters()
    json.dump(MANI, open(os.path.join(ROOT, "assets", "art2d", "sprites.json"), "w"), indent=1)
    print("sprites:", len(MANI))

if __name__ == "__main__":
    build()
