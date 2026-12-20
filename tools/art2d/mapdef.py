# Опис тестової зони «Околиці Кавасато» для 2D (вид згори 3/4).
# Єдине джерело правди: і художник (ground.py, sprites2d.py), і Godot (world2d.gd) читають
# data/world2d/kavasato.json. Координати — пікселі арту (1 арт-піксель = 1 екранний при 1280×720).
# Композиція центральної частини відтворює референс автора (масштаб ×0.76 від 1679×937).
import json, os, random
R = random.Random(1218)
W, H = 2560, 1680
CX, CY = 1280, 840          # перехрестя
ROAD_NS = (1240, 1320)
ROAD_EW = (800, 880)
RIVERS = [(880, 980), (1630, 1730)]
WATERFALL_Y = 470           # поріг водоспаду на східній річці

objs = []

# --- перевірка місця для рослин: лише трава (не вода, дорога, стежка, грядка, будинок)
_HERE = os.path.dirname(os.path.abspath(__file__))
_A = os.path.join(_HERE, "..", "..", "assets", "art2d")
try:
    import numpy as _np
    from PIL import Image as _Image
    _g = _np.asarray(_Image.open(os.path.join(_A, "ground_summer.png")).convert("RGB")).astype(int)
    _m = _np.asarray(_Image.open(os.path.join(_A, "water_mask.png")))
    _m = (_m[..., 0] if _m.ndim == 3 else _m) > 127
    _grass = (_g[..., 1] > _g[..., 0] + 4) & (_g[..., 1] > _g[..., 2] + 4) & ~_m
except Exception as _e:          # перший запуск без картинок
    _grass = None
VEG = {"tree": 16, "bush": 9, "flowerbush": 8, "leafpile": 7, "grass": 5, "herb": 5}
SPACING = {"tree": 34, "bush": 18, "flowerbush": 14, "grass": 12}
_skipped = []

def place_ok(kind, x, y):
    if _grass is None or kind not in VEG:
        return True
    r = VEG[kind]
    x0, x1 = max(0, x - r), min(W, x + r)
    y0, y1 = max(0, y - r // 2 - 2), min(H, y + 3)
    win = _grass[y0:y1, x0:x1]
    if win.size == 0 or win.mean() < 0.9:
        return False
    # не впритул до будинків, огорож, інших дерев
    for o in objs:
        if o["kind"] == "house":
            c = o.get("collide", [-80, -100, 80, 0])
            if o["x"] + c[0] - 14 < x < o["x"] + c[2] + 14 and o["y"] + c[1] - 10 < y < o["y"] + 30:
                return False
        elif o["kind"] == "fence_rect":
            if o["x0"] - 10 < x < o["x1"] + 10 and o["y0"] - 10 < y < o["y1"] + 10:
                return False
        elif kind in SPACING and o["kind"] in SPACING:
            d = max(SPACING[kind], SPACING[o["kind"]])
            if (o["x"] - x) ** 2 + (o["y"] - y) ** 2 < d * d:
                return False
    return True

def add(kind, x, y, **kw):
    if not kw.pop("force", False) and not place_ok(kind, int(x), int(y)):
        _skipped.append((kind, int(x), int(y)))
        return None
    o = {"kind": kind, "x": int(x), "y": int(y)}
    o.update(kw)
    objs.append(o)
    return o

# ---------------- будинки (x,y — середина фасаду внизу)
add("house", 1135, 790, variant="home", w=150, collide=[-80, -105, 80, 0], door=[0, 6], role="home")
add("house", 1500, 790, variant="bakery", w=160, annex=True, collide=[-74, -100, 150, 0], door=[0, 6], role="bakery")
add("house", 1135, 1150, variant="plain", w=150, collide=[-80, -100, 80, 0], door=[0, 6], role="livia")
add("house", 1465, 1150, variant="plain2", w=150, collide=[-80, -100, 80, 0], door=[0, 6], role="trader_home")
add("house", 2190, 1230, variant="far1", w=140, collide=[-75, -95, 75, 0], door=[0, 6], role="far")
add("house", 400, 1250, variant="far2", w=140, collide=[-75, -95, 75, 0], door=[0, 6], role="far")
add("house", 2230, 560, variant="far3", w=130, collide=[-70, -95, 70, 0], door=[0, 6], role="far")
# ---------------- розширення села: нові жителі (ремесла з аркуша «Професії»)
add("house", 300, 700, variant="far2", w=140, collide=[-75, -95, 75, 0], door=[0, 6], role="smith", force=True)
add("house", 475, 700, variant="plain2", w=150, collide=[-80, -100, 80, 0], door=[0, 6], role="tailor", force=True)
add("house", 720, 1300, variant="far1", w=140, collide=[-75, -95, 75, 0], door=[0, 6], role="fisher", force=True)
add("house", 2365, 1080, variant="far3", w=130, collide=[-70, -95, 70, 0], door=[0, 6], role="hunter", force=True)
add("house", 2400, 760, variant="plain", w=150, collide=[-80, -100, 80, 0], door=[0, 6], role="alchemist", force=True)
add("house", 185, 1060, variant="far1", w=140, collide=[-75, -95, 75, 0], door=[0, 6], role="miner", force=True)
# двір коваля
add("forge", 215, 770, collide=[-28, -22, 28, 0], force=True)
add("anvil", 300, 775, force=True)
add("quench", 340, 772, force=True)
add("weapon_rack", 395, 760, collide=[-24, -10, 24, 0], force=True)
add("coal_crate", 175, 790, force=True)
# кравчиня
add("cloth_rack", 545, 765, collide=[-22, -10, 22, 0], force=True)
# рибалка
add("fish_dryer", 800, 1345, collide=[-24, -8, 24, 0], force=True)
add("rod_rack", 640, 1335, force=True)
add("fish_crates", 790, 1395, collide=[-24, -14, 24, 0], force=True)
add("fish_traps", 650, 1385, collide=[-22, -14, 22, 0], force=True)
# мисливець
add("sawhorse", 2290, 1110, collide=[-24, -10, 24, 0], force=True)
# алхімік
add("spice_barrels", 2475, 790, collide=[-22, -12, 22, 0], force=True)
# шахтар
add("lumber_rack", 260, 1080, collide=[-24, -12, 24, 0], force=True)

# ---------------- мости (малюються в землі; тут — колізія парапетів)
for (x0, x1) in RIVERS:
    add("bridge", (x0 + x1) // 2, ROAD_EW[1], x0=x0 - 22, x1=x1 + 22)

# ---------------- ліхтарі
for x in (RIVERS[0][0] - 30, RIVERS[0][1] + 30, RIVERS[1][0] - 30, RIVERS[1][1] + 30):
    add("lamp", x, ROAD_EW[0] - 6)
add("lamp", ROAD_NS[0] - 14, 640)
add("lamp", ROAD_NS[1] + 14, 1040)
add("lamp", ROAD_NS[1] + 14, 420)

# ---------------- вивіска пекарні, бочки, мішки
add("sign_bread", 1368, 760)
for dx, dy in ((-60, 26), (-36, 34), (-60, 52), (92, 22), (112, 40)):
    add("barrel", 1500 + dx, 790 + dy)
add("sack", 1612, 830)
add("crate", 1048, 822)
add("crate", 1050, 806)
add("barrel", 1222, 812)

# ---------------- колодязь
add("well", 1362, 958, collide=[-24, -20, 24, 4])

# ---------------- город (захід) і гарбузи
add("fence_rect", 0, 0, x0=596, y0=600, x1=856, y1=776, gate=["bottom", 700, 760])
for row in range(3):
    for col in range(4):
        crop = ["cabbage", "carrot", "onion"][(row + col) % 3]
        add("crop_bed", 630 + col * 60, 640 + row * 46, item=crop)
add("scarecrow", 820, 700)
add("fence_rect", 0, 0, x0=596, y0=930, x1=856, y1=1110, gate=["top", 700, 760])
for i in range(14):
    add("pumpkin", R.randint(620, 830), R.randint(960, 1095), season="autumn")
add("boat", 935, 770)

# ---------------- східний город і сад
add("fence_rect", 0, 0, x0=1776, y0=600, x1=2040, y1=780, gate=["bottom", 1880, 1940])
for row in range(3):
    for col in range(5):
        add("tomato", 1800 + col * 48, 640 + row * 46)
add("scarecrow", 2010, 690)
for i, (x, y) in enumerate([(1820, 980), (1900, 1000), (1980, 975), (2060, 1000), (1850, 1080), (1940, 1095), (2030, 1080)]):
    add("tree", x, y, variant="apple", resource=True)

# ---------------- торгова ятка (схід, за мостом)
add("stall", 1995, 850, collide=[-52, -30, 52, 4])

# ---------------- дерева в селі (як на референсі) і узлісся
village_trees = [(1200, 925, "oak_a"), (1345, 925, "oak_b"), (1360, 590, "oak_c"), (1020, 600, "oak_b"),
    (1600, 980, "oak_a"), (1050, 1010, "oak_c"), (850, 540, "oak_a"), (1790, 540, "oak_c"), (1560, 560, "oak_a"),
    (560, 860, "oak_b"), (2100, 760, "oak_a"), (760, 1180, "oak_c"), (1250, 1260, "oak_a"), (1700, 1250, "oak_b")]
for x, y, v in village_trees:
    add("tree", x, y, variant=v)
def free(x, y):
    if ROAD_NS[0] - 40 < x < ROAD_NS[1] + 40: return False
    if ROAD_EW[0] - 40 < y < ROAD_EW[1] + 30: return False
    for (a, b) in RIVERS:
        if a - 40 < x < b + 40: return False
    return True
for i in range(70):
    x, y = R.randint(30, W - 30), R.randint(60, 390)
    if free(x, y): add("tree", x, y, variant=R.choice(["oak_a", "oak_b", "oak_c", "pine", "pine"]))
for i in range(40):
    x, y = R.randint(30, W - 30), R.randint(1440, H - 20)
    if free(x, y): add("tree", x, y, variant=R.choice(["oak_a", "oak_b", "pine"]))
for i in range(26):
    x = R.choice([R.randint(30, 520), R.randint(2080, W - 30)]); y = R.randint(400, 1420)
    if free(x, y) and not (560 < x < 880 and 580 < y < 1130) and not (2100 < x < 2300 and 1100 < y < 1260) and not (300 < x < 500 and 1150 < y < 1270):
        add("tree", x, y, variant=R.choice(["oak_a", "oak_b", "oak_c", "pine"]))
# дерева над берегами річок (кроною нависають над водою, як на референсі)
for (a, b) in RIVERS:
    for y in range(440, 1440, 120):
        if ROAD_EW[0] - 90 < y < ROAD_EW[1] + 70:
            continue
        side = (y // 120) % 2
        x = a - 34 if side == 0 else b + 34
        if 560 < x < 880 and 580 < y < 1130:
            continue
        if 1760 < x < 2060 and 580 < y < 800:
            continue
        add("tree", x + R.randint(-6, 6), y + R.randint(-20, 20), variant=R.choice(["oak_a", "oak_b", "oak_c"]))
# квітучі кущі біля будинків
for o in list(objs):
    if o["kind"] == "house":
        for s_ in (-1, 1):
            if s_ == 1 and o.get("annex"):
                continue
            add("flowerbush", o["x"] + s_ * (o["w"] // 2 + 20), o["y"] + 4)
# купки листя (лише восени)
for i in range(26):
    x, y = R.randint(500, 2100), R.randint(480, 1400)
    if free(x, y): add("leafpile", x, y, season="autumn")
# кущі й каміння
for i in range(30):
    x, y = R.randint(40, W - 40), R.randint(420, 1420)
    if free(x, y): add("bush", x, y)
for (x, y) in ((1640, 480), (1720, 478), (1600, 490), (1752, 492)):
    add("rock", x, y, size=2)
for (x, y) in ((1150, 430), (1450, 400), (700, 420), (1900, 430)):
    add("rock", x, y, size=1, resource=True)
for (x, y) in ((1100, 450), (1480, 440), (760, 470), (1960, 470)):
    add("herb", x, y)
# кущики трави (гойдаються від вітру; взимку під снігом)
for i in range(260):
    add("grass", R.randint(40, W - 40), R.randint(420, H - 40))

print("пропущено рослин (не трава / тісно):", len(_skipped))
data = {"size": [W, H], "crossroad": [CX, CY], "road_ns": ROAD_NS, "road_ew": ROAD_EW,
        "rivers": RIVERS, "waterfall_y": WATERFALL_Y, "objects": objs,
        "spawn": [1135, 830], "interior_origin": [3200, 400],
        "spots": {
            "bakery_door": [1566, 812], "baker_home": [1500, 798], "livia_home": [1135, 1158],
            "garden": [760, 790], "well": [1366, 990], "market": [1995, 822], "square": [1360, 900],
            "trader_home": [1465, 1158], "forest_edge": [1280, 430],
            "smith_home": [300, 712], "smith_yard": [262, 790], "tailor_home": [475, 712], "tailor_shop": [520, 790],
            "fisher_home": [720, 1312], "fishing_spot": [862, 1345], "hunter_home": [2365, 1092], "hunt_spot": [2330, 450],
            "alchemist_home": [2400, 772], "herb_spot": [1110, 470], "miner_home": [185, 1072], "quarry": [1690, 515]},
        "meadow": [80, 1450, 2400, 200], "forest": [80, 120, 2400, 240]}
out = os.path.join(os.path.dirname(__file__), "..", "..", "data", "world2d", "kavasato.json")
json.dump(data, open(out, "w"), ensure_ascii=False, indent=1)
print(len(objs), "objects")
