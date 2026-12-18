# HD-текстури Alfioris (256×256, безшовні, гладкі — під лінійну фільтрацію й мипмапи).
# Запуск: python3 tools/textures_hd.py  → assets/textures/*.png
import numpy as np, cv2, os, math
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
S = 256
R = np.random.default_rng(20261218)

def pn(freq, seed, res=S):
    """Безшовний шум: випадкова сітка freq×freq, тайлінг 3×3, кубічне масштабування, центр."""
    r = np.random.default_rng(seed).random((freq, freq)).astype(np.float32)
    big = np.tile(r, (3, 3))
    up = cv2.resize(big, (res * 3, res * 3), interpolation=cv2.INTER_CUBIC)
    return up[res:2 * res, res:2 * res]

def fbm(seed, freqs=(4, 8, 16, 32), weights=(0.45, 0.28, 0.17, 0.1)):
    t = sum(pn(f, seed + i) * w for i, (f, w) in enumerate(zip(freqs, weights)))
    t -= t.min(); t /= max(t.max(), 1e-6)
    return t

def lerp_col(t, c0, c1):
    c0 = np.array(c0, np.float32); c1 = np.array(c1, np.float32)
    return c0 + (c1 - c0) * t[..., None]

def save(img, name):
    img = np.clip(img, 0, 255).astype(np.uint8)
    if img.ndim == 3 and img.shape[2] == 4:
        cv2.imwrite(f"{OUT}/{name}.png", cv2.cvtColor(img, cv2.COLOR_RGBA2BGRA))
    else:
        cv2.imwrite(f"{OUT}/{name}.png", cv2.cvtColor(img, cv2.COLOR_RGB2BGR))

def wrap_draw(canvas, fn):
    """Малює з усіма 9 зсувами, щоб елементи на краях були безшовними."""
    for dx in (-S, 0, S):
        for dy in (-S, 0, S):
            fn(canvas, dx, dy)

def voronoi(n, seed, jitter=1.0):
    rng = np.random.default_rng(seed)
    pts = rng.random((n, 2)) * S
    allp = np.concatenate([pts + np.array([dx, dy]) for dx in (-S, 0, S) for dy in (-S, 0, S)])
    ids = np.tile(np.arange(n), 9)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    d1 = np.full((S, S), 1e9, np.float32); d2 = np.full((S, S), 1e9, np.float32); idx = np.zeros((S, S), np.int32)
    for p, i in zip(allp, ids):
        d = np.hypot(xx - p[0], yy - p[1])
        m = d < d1
        d2 = np.where(m, d1, np.minimum(d2, d))
        idx = np.where(m, i, idx)
        d1 = np.where(m, d, d1)
    return d1, d2, idx

def shade_light(height, strength=1.0):
    """Псевдо-освітлення зліва-згори з карти висот."""
    gx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3)
    return np.clip(1.0 + (-gx - gy) * strength, 0.55, 1.45)

# ---------------- трава (нейтральна, тонується сезоном у рушії)
t = fbm(1, (2, 4, 8, 32), (0.4, 0.3, 0.2, 0.1))
g = lerp_col(t, (105, 105, 105), (205, 205, 205))
can = g.copy()
for _ in range(2600):
    x, y = R.random(2) * S
    ln = R.uniform(4, 11); ang = R.uniform(-1.9, -1.2)
    b = R.uniform(70, 255)
    def blade(c, dx, dy, x=x, y=y, ln=ln, ang=ang, b=b):
        p0 = (int(x + dx), int(y + dy)); p1 = (int(x + dx + math.cos(ang) * ln), int(y + dy + math.sin(ang) * ln))
        cv2.line(c, p0, p1, (b, b, b), 1, cv2.LINE_AA)
    wrap_draw(can, blade)
save(can * 0.98, "grass")

# ---------------- ґрунтова дорога
t = fbm(11)
d = lerp_col(t, (112, 84, 58), (172, 136, 96))
for _ in range(220):
    x, y = R.random(2) * S; r = R.uniform(1.2, 3.2); c = R.uniform(90, 175)
    col = (c, c * 0.9, c * 0.8)
    wrap_draw(d, lambda cn, dx, dy, x=x, y=y, r=r, col=col: cv2.circle(cn, (int(x + dx), int(y + dy)), int(r), col, -1, cv2.LINE_AA))
save(cv2.GaussianBlur(d, (0, 0), 0.6), "dirt")

# ---------------- бруківка (вороний, опуклі камені)
d1, d2, idx = voronoi(34, 5)
edge = d2 - d1
rng = np.random.default_rng(6)
tone = rng.uniform(0.75, 1.15, 34)[idx]
hue = rng.uniform(-0.05, 0.05, 34)[idx]
height = np.clip(edge / 9.0, 0, 1) ** 0.6 + fbm(7) * 0.15
light = shade_light(height.astype(np.float32) * 6.0, 0.06)
base = np.stack([150 * (tone + hue), 140 * tone, 126 * (tone - hue)], -1) * (0.85 + 0.3 * fbm(8)[..., None])
c = base * light[..., None]
mortar = np.clip((3.2 - edge) / 2.2, 0, 1)[..., None]
c = c * (1 - mortar) + np.array([72, 64, 56]) * mortar
save(c, "cobble")

# ---------------- тиньк
t = fbm(21, (3, 6, 24, 64), (0.4, 0.3, 0.2, 0.1))
p = lerp_col(t, (206, 190, 160), (238, 226, 202))
for _ in range(6):
    x, y = R.random(2) * S; pts = [(x, y)]
    for k in range(6):
        x += R.uniform(-8, 8); y += R.uniform(4, 12); pts.append((x, y))
    arr = np.array(pts, np.int32)
    wrap_draw(p, lambda cn, dx, dy, arr=arr: cv2.polylines(cn, [arr + np.array([dx, dy], np.int32)], False, (180, 165, 140), 1, cv2.LINE_AA))
save(p, "plaster")

# ---------------- дерево (дошки) і балки
def wood(seed, base, dark, planks=4, seams=True):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    grain = pn(4, seed) * 0.5 + pn(8, seed + 1) * 0.3
    rings = 0.5 + 0.5 * np.sin((yy / S * planks * 6 + grain * 6) * math.pi * 2 / 1.0 + pn(2, seed + 3) * 8)
    fine = cv2.resize(np.random.default_rng(seed).random((S, 8)).astype(np.float32), (S, S), interpolation=cv2.INTER_CUBIC)
    t = np.clip(0.55 * rings + 0.25 * fine.T * 0 + 0.3 * pn(64, seed + 5), 0, 1)
    img = lerp_col(t, dark, base)
    if seams:
        ph = S // planks
        for i in range(planks):
            y0 = i * ph
            img[y0:y0 + 2] *= 0.45
            img[y0 + 2:y0 + 4] *= 1.08
            img[y0:y0 + ph] *= R.uniform(0.88, 1.08)
    return img
save(wood(31, (150, 106, 66), (96, 64, 38)), "planks")
save(wood(41, (92, 62, 40), (52, 34, 22), planks=2), "timber")

# ---------------- кам'яна кладка
st = np.zeros((S, S, 3), np.float32)
h = np.zeros((S, S), np.float32)
rows = 5; rh = S // rows
for r in range(rows):
    x = -int(R.uniform(0, 40)) if r % 2 else 0
    while x < S:
        w = int(R.uniform(40, 72)); tone = R.uniform(0.8, 1.15)
        for dx in (0, S):
            x0 = max(0, x + 3 - dx); x1 = min(S, x + w - 3 - dx)
            if x1 > x0:
                y0 = r * rh + 3; y1 = (r + 1) * rh - 3
                st[y0:y1, x0:x1] = np.array([150, 144, 134]) * tone
                hh = np.ones((y1 - y0, x1 - x0), np.float32)
                h[y0:y1, x0:x1] = cv2.GaussianBlur(np.pad(hh, 2), (0, 0), 2.0)[2:-2, 2:-2]
        x += w
mask = (st.sum(-1) > 0)[..., None]
noise = (0.8 + 0.4 * fbm(55))[..., None]
light = shade_light(h * 4.0, 0.15)[..., None]
st = np.where(mask, st * noise * light, np.array([70, 64, 58], np.float32) * noise)
save(st, "stonewall")

# ---------------- дах: шифер
sl = np.zeros((S, S, 3), np.float32)
rows = 8; rh = S // rows
for r in range(rows):
    off = (rh // 2) * (r % 2)
    xx = 0
    while xx < S + 40:
        w = int(R.uniform(26, 38)); tone = R.uniform(0.8, 1.15)
        for y in range(r * rh, (r + 1) * rh):
            k = (y - r * rh) / rh
            col = np.array([72, 78, 92]) * tone * (1.2 - 0.45 * k)
            for xs in range(xx - off, xx - off + w - 2):
                sl[y, xs % S] = col
        xx += w
    sl[(r + 1) * rh - 3:(r + 1) * rh] *= 0.45
sl *= (0.85 + 0.3 * fbm(61))[..., None]
save(cv2.GaussianBlur(sl, (0, 0), 0.7), "roof_slate")

# ---------------- дах: черепиця
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
rows = 8; rh = S / rows
row = np.floor(yy / rh); k = (yy - row * rh) / rh
ph = ((xx + (row % 2) * 16) % 32) / 32
barrel = 0.72 + 0.4 * np.sin(ph * math.pi)
v = barrel * (1.15 - 0.4 * k)
rt = np.stack([180 * v, 88 * v, 56 * v], -1) * (0.85 + 0.3 * fbm(71))[..., None]
rt[(k > 0.9)] *= 0.55
save(cv2.GaussianBlur(rt, (0, 0), 0.6), "roof_tile")

# ---------------- солома
th = lerp_col(fbm(81), (150, 118, 62), (212, 176, 102))
for _ in range(2600):
    x, y = R.random(2) * S; ln = R.uniform(10, 26); ang = math.pi / 2 + R.uniform(-0.25, 0.25); b = R.uniform(0.75, 1.2)
    col = (190 * b, 152 * b, 84 * b)
    wrap_draw(th, lambda cn, dx, dy, x=x, y=y, ln=ln, ang=ang, col=col: cv2.line(cn, (int(x + dx), int(y + dy)), (int(x + dx + math.cos(ang) * ln), int(y + dy + math.sin(ang) * ln)), col, 1, cv2.LINE_AA))
for r in range(0, S, 32):
    th[r:r + 3] *= 0.75
save(th, "thatch")

# ---------------- вода
t = fbm(91, (3, 6, 12, 24))
wa = lerp_col(t, (40, 86, 116), (84, 146, 172))
for _ in range(90):
    x, y = R.random(2) * S; ln = R.uniform(6, 18)
    wrap_draw(wa, lambda cn, dx, dy, x=x, y=y, ln=ln: cv2.line(cn, (int(x + dx), int(y + dy)), (int(x + dx + ln), int(y + dy)), (165, 205, 220), 1, cv2.LINE_AA))
save(cv2.GaussianBlur(wa, (0, 0), 0.8), "water")

# ---------------- рілля
yy = np.mgrid[0:S, 0:S][0].astype(np.float32)
fur = 0.5 + 0.5 * np.cos(yy / S * math.pi * 2 * 8 + pn(4, 101) * 2)
so = lerp_col(np.clip(fur * 0.7 + fbm(102) * 0.3, 0, 1), (78, 54, 36), (132, 96, 64))
save(so, "soil")

# ---------------- листя крони (нейтральне, тонується)
fo = lerp_col(fbm(111) * 0.5, (120, 120, 120), (170, 170, 170))
for _ in range(900):
    x, y = R.random(2) * S; a = R.uniform(0, 180); b = R.uniform(150, 255); sz = R.uniform(3, 6)
    wrap_draw(fo, lambda cn, dx, dy, x=x, y=y, a=a, b=b, sz=sz: cv2.ellipse(cn, (int(x + dx), int(y + dy)), (int(sz), int(sz * 0.55)), a, 0, 360, (b, b, b), -1, cv2.LINE_AA))
save(fo, "foliage")

# ---------------- кора
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
stretch = cv2.resize(pn(16, 121, 64), (S, S), interpolation=cv2.INTER_CUBIC)
cr = pn(24, 122)
cr = cv2.resize(cr[:, :64], (S, S), interpolation=cv2.INTER_CUBIC)
t = np.clip(0.6 * cr + 0.4 * fbm(123), 0, 1)
bk = lerp_col(t, (58, 40, 28), (122, 90, 62))
save(np.ascontiguousarray(bk.transpose(1, 0, 2)), "bark")

# ---------------- сніг
sn = lerp_col(fbm(131, (3, 6, 12, 48)), (198, 212, 230), (248, 251, 255))
for _ in range(300):
    x, y = R.random(2) * S
    wrap_draw(sn, lambda cn, dx, dy, x=x, y=y: cv2.circle(cn, (int(x + dx), int(y + dy)), 1, (255, 255, 255), -1, cv2.LINE_AA))
save(sn, "snow")

# ---------------- опале листя (декаль з альфою)
lv = np.zeros((S, S, 4), np.float32)
cols = [(214, 120, 40), (190, 80, 30), (232, 172, 62), (160, 62, 30), (200, 140, 50)]
for _ in range(160):
    x, y = R.uniform(6, S - 6, 2); a = R.uniform(0, 180); c = cols[R.integers(0, 5)]; sz = R.uniform(3, 6)
    cv2.ellipse(lv, (int(x), int(y)), (int(sz), int(sz * 0.6)), a, 0, 360, (*c, 255), -1, cv2.LINE_AA)
    cv2.line(lv, (int(x - math.cos(math.radians(a)) * sz), int(y - math.sin(math.radians(a)) * sz)),
             (int(x + math.cos(math.radians(a)) * sz), int(y + math.sin(math.radians(a)) * sz)), (c[0] * 0.6, c[1] * 0.6, c[2] * 0.6, 255), 1, cv2.LINE_AA)
save(lv, "leaves_decal")

# ---------------- вікно (128) і двері (128)
W = 128
wi = np.zeros((W, W, 3), np.float32) + (54, 36, 24)
yy, xx = np.mgrid[0:W, 0:W].astype(np.float32)
glass = np.stack([255 - yy * 0.4, 200 - yy * 0.5, 120 - yy * 0.4], -1)
inner = (xx > 10) & (xx < W - 10) & (yy > 10) & (yy < W - 10)
wi[inner] = glass[inner]
wi[:, W // 2 - 4:W // 2 + 4] = (62, 42, 28)
wi[W // 2 - 4:W // 2 + 4, :] = (62, 42, 28)
cv2.imwrite(f"{OUT}/window.png", cv2.cvtColor(np.clip(wi, 0, 255).astype(np.uint8), cv2.COLOR_RGB2BGR))
dr = np.zeros((W, W, 3), np.float32)
wood_d = cv2.resize(wood(141, (130, 88, 52), (82, 54, 32), planks=1, seams=False), (W, W))
dr[:] = wood_d.transpose(1, 0, 2)
for x in range(0, W, 26):
    dr[:, x:x + 2] *= 0.5
for y in (22, 100):
    dr[y:y + 8, 6:W - 6] = (70, 70, 72)
cv2.circle(dr, (100, 64), 5, (200, 170, 90), -1, cv2.LINE_AA)
cv2.imwrite(f"{OUT}/door.png", cv2.cvtColor(np.clip(dr, 0, 255).astype(np.uint8), cv2.COLOR_RGB2BGR))
print("ok", sorted(f for f in os.listdir(OUT) if f.endswith(".png")))
