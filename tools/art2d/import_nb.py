"""Імпорт спрайтів автора (Nano Banana, папка Drive «Іконки і спрайти/Всі спрайти») у гру.

Запуск: python3 tools/art2d/import_nb.py <папка з JPG>   (імена файлів = назви на Drive)
Перезаписує assets/art2d/sprites/*.png для об'єктів, що мають згенерований арт, і оновлює sprites.json.
Об'єкти без згенерованого арту лишаються процедурними (sprites2d.py).
Намальований дим/тіні/ореоли вирізаються — дим у грі робиться частинками (world2d.gd).
"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(__file__))
import nbkey

SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/nb_src"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
man = json.load(open(MAN))
SEASONS = ["autumn", "winter", "spring", "summer"]
report = []
_cache = {}


def load(t):
    return Image.open(os.path.join(SRC, t + ".jpg")).convert("RGB")


def keyed(t, split=False, crop=None, kinds=None):
    k = (t, split, crop)
    if k in _cache:
        return _cache[k]
    im = load(t)
    if crop:
        im = im.crop(crop)
    w = im.width
    if split:
        kinds = [(0, w // 2, "magenta"), (w // 2, w, "green")]
    r = nbkey.key(im, region_kind=kinds)
    _cache[k] = r
    return r


def objs(img, n=None, min_area=6000, merge=10):
    o = nbkey.objects(img, min_area=min_area, merge=merge)
    o = sorted(o, key=lambda b: (b[2] - b[0]) * (b[3] - b[1]), reverse=True)[: n or len(o)]
    return sorted(o, key=lambda b: (round(b[1] / 300), b[0]))


def base_x(img):
    """x центру основи (середнє непрозорих пікселів у нижніх 8% рядків)."""
    a = np.asarray(img)[..., 3] > 0
    ys = np.nonzero(a.any(1))[0]
    y0 = ys.max() - max(2, int((ys.max() - ys.min()) * 0.08))
    xs = np.nonzero(a[y0:].any(0))[0]
    return (xs.min() + xs.max()) / 2.0


def save(name, img, anchor, **extra):
    img.save(os.path.join(OUT, name + ".png"))
    e = dict(man.get(name, {}))
    e.update({"size": [img.width, img.height], "anchor": [int(round(anchor[0])), int(round(anchor[1]))]})
    e.update(extra)
    e["src"] = "nano_banana"
    man[name] = e
    report.append(name)


def place(crop_img, scale, ax_frac=None, pad=2):
    """Масштабує кроп; якір = (основа по x, низ)."""
    w = max(1, round(crop_img.width * scale))
    h = max(1, round(crop_img.height * scale))
    sm = nbkey.shrink(crop_img, (w, h))
    canvas = Image.new("RGBA", (w + pad * 2, h + pad), (0, 0, 0, 0))
    canvas.alpha_composite(sm, (pad, 0))
    ax = (ax_frac * w if ax_frac is not None else base_x(sm)) + pad
    return canvas, (ax, h - 1)


def prop(name, img, box, width=None, height=None, post=None, **extra):
    c = img.crop(box)
    c = c.crop(nbkey.bbox(c))
    s = (width / c.width) if width else (height / c.height)
    out, anc = place(c, s)
    if post:
        out = post(out)
    save(name, out, anc, **extra)
    return out


def strip(name, img, boxes, width, flip=False, post=None, scale_mul=1.0, **extra):
    """Кадри гойдання від вітру (аркуш автора: 4 кадри) → горизонтальна смуга з однаковим якорем."""
    crops = [img.crop(b) for b in boxes]
    crops = [c.crop(nbkey.bbox(c)) for c in crops]
    if flip:
        crops = [c.transpose(Image.FLIP_LEFT_RIGHT) for c in crops]
    sc = width * scale_mul / crops[0].width
    frames = []
    for c in crops:
        sm = nbkey.shrink(c, (max(1, round(c.width * sc)), max(1, round(c.height * sc))))
        if post:
            sm = post(sm)
        frames.append((sm, base_x(sm)))
    left = max(int(round(bx)) for _, bx in frames) + 2
    right = max(f.width - int(round(bx)) for f, bx in frames) + 2
    fh = max(f.height for f, _ in frames)
    fw = left + right
    out = Image.new("RGBA", (fw * len(frames), fh), (0, 0, 0, 0))
    for i, (f, bx) in enumerate(frames):
        out.alpha_composite(f, (i * fw + left - int(round(bx)), fh - f.height))
    out.save(os.path.join(OUT, name + ".png"))
    e = dict(man.get(name, {}))
    e.update({"size": [fw, fh], "anchor": [left, fh - 1], "hframes": len(frames), "src": "nano_banana", "sway": True})
    e.update(extra)
    man[name] = e
    report.append(name)
    return out, fw


def lit_mask(img):
    a = np.asarray(img).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    lum = (r * 3 + g * 6 + b) / 10
    m = (al > 0) & (r > 185) & (g > 130) & (b < 160) & (r - b > 70) & (lum > 140) & ((r - b) > r * 0.42)
    m = ndi.binary_opening(m, iterations=1) | (m & ndi.binary_dilation(ndi.binary_opening(m), iterations=1))
    lab, n = ndi.label(m)
    if n:
        sz = ndi.sum(m, lab, range(1, n + 1))
        ok = []
        for i, sl in enumerate(ndi.find_objects(lab)):
            hgt, wid = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
            if 6 <= sz[i] <= 70 and hgt <= 14 and wid <= 16:
                ok.append(i + 1)
        m &= np.isin(lab, ok)
    return m


def lit_mask_house(img):
    m = lit_mask(img)
    m[: int(m.shape[0] * 0.5)] = False     # дах: солома/листя не світяться
    return m


def make_lit(img, mask=None):
    m = lit_mask(img) if mask is None else mask
    a = np.asarray(img).astype(np.float32)
    out = np.zeros_like(a)
    warm = np.array([255, 196, 104], np.float32)
    out[..., :3] = np.maximum(a[..., :3] * 0.9, warm * 0.8)
    out[..., 3] = 0
    out[m, 3] = 230
    # м'яке сяйво навколо вікон
    soft = ndi.gaussian_filter(m.astype(np.float32), 2.2)
    glow = np.clip(soft * 1.4, 0, 1)
    halo = (~m) & (glow > 0.05)
    out[halo, 0] = 255
    out[halo, 1] = 190
    out[halo, 2] = 90
    out[halo, 3] = glow[halo] * 120
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def align(ref, img, r=8):
    """Зсув (dx,dy), що найкраще суміщає альфу img з ref (для перенесення маски вікон між сезонами)."""
    A = np.asarray(ref)[..., 3] > 0
    B = np.asarray(img)[..., 3] > 0
    H = max(A.shape[0], B.shape[0]) + 2 * r
    W = max(A.shape[1], B.shape[1]) + 2 * r
    best = (-1, 0, 0)
    pa = np.zeros((H, W), bool)
    pa[r:r + A.shape[0], r:r + A.shape[1]] = A
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            pb = np.zeros((H, W), bool)
            y0, x0 = r + dy, r + dx
            pb[y0:y0 + B.shape[0], x0:x0 + B.shape[1]] = B
            sc = (pa & pb).sum() - 0.5 * (pa ^ pb).sum()
            if sc > best[0]:
                best = (sc, dx, dy)
    return best[1], best[2]


def shift_mask(m, shape, dx, dy):
    out = np.zeros(shape, bool)
    h, w = m.shape
    for y in range(h):
        ty = y - dy
        if 0 <= ty < shape[0]:
            row = m[y]
            xs = np.nonzero(row)[0] - dx
            xs = xs[(xs >= 0) & (xs < shape[1])]
            out[ty, xs] = True
    return out


# ================================================================ БУДИНКИ
def wall_extent(c):
    a = np.asarray(c)[..., 3] > 0
    h = a.shape[0]
    row = a[int(h * 0.86)]
    xs = np.nonzero(row)[0]
    return xs.min(), xs.max()


def chimney_top(c):
    a = np.asarray(c)[..., 3] > 0
    h, w = a.shape
    best = None
    rng = list(range(int(w * 0.05), int(w * 0.40))) + list(range(int(w * 0.60), int(w * 0.95)))
    # димар = найвища точка, що виступає над схилом даху (схил монотонний від гребеня)
    tops = {x: (np.nonzero(a[:, x])[0][0] if a[:, x].any() else h) for x in range(w)}
    for x in rng:
        # висота схилу в цьому місці оцінюється по сусідах на ±8% ширини
        d = int(w * 0.07)
        l, r = tops.get(x - d, h), tops.get(x + d, h)
        if l >= h or r >= h:
            continue
        prom = (l + r) / 2.0 - tops[x]
        if prom > h * 0.04 and (best is None or prom > best[2]):
            best = (x, tops[x], prom)
    if best is None:
        return w * 0.75, h * 0.15
    x, y = best[0], best[1]
    xs = [xx for xx in rng if a[min(h - 1, y + 3), xx] and abs(xx - x) < w * 0.08]
    return (min(xs) + max(xs)) / 2.0 if xs else x, y


def house_set(name_pat, sets, wall_w, main_frac=None, flip=False, chim=(0.75, 0.13)):
    """sets: список (title, split, index, season) або готових кропів."""
    crops = {}
    for season, (t, split, idx) in sets.items():
        img = keyed(t, split)
        boxes = objs(img, 4 if split else 1, min_area=40000, merge=6)
        c = img.crop(boxes[idx if split else 0])
        if flip:
            c = c.transpose(Image.FLIP_LEFT_RIGHT)
        crops[season] = c
    ref = crops["autumn"]
    if main_frac:
        x0, x1 = main_frac[0] * ref.width, main_frac[1] * ref.width
    else:
        x0, x1 = wall_extent(ref)
    scale = wall_w / float(x1 - x0)
    axf = ((x0 + x1) / 2.0) / ref.width
    outs = {}
    for season, c in crops.items():
        if season == "autumn":
            out, anc = place(c, scale, ax_frac=axf)
        else:
            # якір сезонного варіанта: вирівнюємо по осінньому
            out, anc = place(c, scale, ax_frac=None)
        outs[season] = [out, anc]
    a_out, a_anc = outs["autumn"]
    bb = nbkey.bbox(a_out)
    fx = (1.0 - chim[0]) if flip else chim[0]
    cx = bb[0] + fx * (bb[2] - bb[0])
    cy = bb[1] + chim[1] * (bb[3] - bb[1])
    smoke = [[round(cx - a_anc[0], 1), round(cy - a_anc[1] - 2, 1)]]
    am = lit_mask_house(a_out)
    # ліхтар: компонент маски в нижній третині, найлівіший від центру
    lab, n = ndi.label(am)
    lamp = [-24, -23]
    best = None
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        if ys.mean() > a_out.height * 0.62 and len(ys) < 120:
            d = abs(xs.mean() - a_anc[0])
            if best is None or len(ys) < best[0]:
                best = (len(ys), xs.mean(), ys.mean())
    if best:
        lamp = [round(best[1] - a_anc[0], 1), round(best[2] - a_anc[1], 1)]
    for season, (out, anc) in outs.items():
        if season == "autumn":
            m = am
        else:
            dx, dy = align(a_out, out)
            m = shift_mask(am, (out.height, out.width), dx, dy) & (np.asarray(out)[..., 3] > 0)
            # якір = якір осіннього, зсунутий так само
            anc = (a_anc[0] + dx, a_anc[1] + dy)
            outs[season][1] = anc
        if season == "winter":
            m = m | lit_mask_house(out)
        n = name_pat.format(s=season)
        save(n, out, anc, kind="house", lit=True, smoke=smoke, lamp=lamp)
        make_lit(out, m).save(os.path.join(OUT, n + "_lit.png"))


# ================================================================ ЗБІРКА
def run():
    H = "1797686"
    # --- будинки (аркуші 4 сезони: осінь, зима | весна, літо)
    house_set("house_bakery_160_{s}", {"autumn": (H + "540864", True, 0), "winter": (H + "540864", True, 1),
                                        "spring": (H + "540864", True, 2), "summer": (H + "540864", True, 3)},
              142, main_frac=(0.049, 0.652), chim=(0.848, 0.483))
    hb = {"autumn": (H + "594637", True, 0), "winter": (H + "594637", True, 1),
          "spring": (H + "594637", True, 2), "summer": (H + "594637", True, 3)}
    ha = {"autumn": ("1797684270995", False, 0), "winter": (H + "469059", False, 0),
          "spring": (H + "478123", False, 0), "summer": (H + "435187", False, 0)}
    house_set("house_home_150_{s}", ha, 160, chim=(0.75, 0.157))
    house_set("house_plain_150_{s}", hb, 160, chim=(0.755, 0.12))
    house_set("house_plain2_150_{s}", {k: (H + "622153", True, i) for i, k in enumerate(SEASONS)}, 160, chim=(0.666, 0.113))
    house_set("house_far1_140_{s}", {k: (H + "606340", True, i) for i, k in enumerate(SEASONS)}, 150, chim=(0.684, 0.099))
    house_set("house_far2_140_{s}", hb, 150, flip=True, chim=(0.755, 0.12))
    house_set("house_far3_130_{s}", {k: (H + "622153", True, i) for i, k in enumerate(SEASONS)}, 140, flip=True, chim=(0.666, 0.113))

    # --- дерева
    def four(t, split=False):
        img = keyed(t, split)
        return img, objs(img, 4, min_area=30000, merge=6)
    oak = {"autumn": four("1797686419107"), "winter": four(H + "487535"),
           "spring": four(H + "507082"), "summer": four(H + "515739")}
    # дуби: 4 кадри гойдання; варіанти = той самий дуб, віддзеркалений / менший
    for s, (img, bx) in oak.items():
        for i in range(3):
            strip("tree_oak%d_%s" % (i, s), img, bx, 150, flip=(i == 1), scale_mul=(0.9 if i == 2 else 1.0),
                  post=fix_pink if s == "spring" else None, kind="tree", radius=12)
    pine_g = four(H + "523885")
    pine_w = four(H + "499029")
    for s in SEASONS:
        img, bx = pine_w if s == "winter" else pine_g
        for i in range(3):
            strip("tree_pine%d_%s" % (i, s), img, bx, 92, flip=(i == 1), scale_mul=(0.88 if i == 2 else 1.0),
                  kind="tree", radius=10)
    # яблуні: осінь — згенеровані яблуні; весна/літо/зима — дуби відповідного сезону (квітуча весна)
    apples = ["1797676819431", H + "135864"]
    for i, t in enumerate(apples):
        img = keyed(t)
        bx = objs(img, 1, min_area=30000, merge=14)[0]
        out = prop("tree_apple%d_autumn" % i, img, bx, width=122, kind="tree", radius=9)
        # «зібрана» версія: пікселі яблук замінюються найближчим листям (без чорних плям)
        a = np.asarray(out).astype(int)
        r, g, b = a[..., 0], a[..., 1], a[..., 2]
        op = a[..., 3] > 0
        red = op & (r > 120) & (r > g * 1.6) & (r > b * 1.6)
        red = ndi.binary_dilation(red, iterations=1) & op
        # блиски/обводка яблук (темно-червоні) теж
        dark_red = op & (r > g * 1.35) & (r > b * 1.35) & (r > 60)
        red |= ndi.binary_dilation(red, iterations=1) & dark_red
        src_ok = op & ~red
        _, (iy, ix) = ndi.distance_transform_edt(~src_ok, return_indices=True)
        a2 = a.copy()
        jit = np.random.RandomState(7).randint(-2, 3, size=(2,) + a.shape[:2])
        yy = np.clip(iy + jit[0], 0, a.shape[0] - 1)
        xx = np.clip(ix + jit[1], 0, a.shape[1] - 1)
        fill = a[yy, xx]
        ok = src_ok[yy, xx]
        fill = np.where(ok[..., None], fill, a[iy, ix])
        a2[red] = fill[red]
        a2[red, 3] = 255
        e = man["tree_apple%d_autumn" % i]
        save("tree_apple%d_autumn_picked" % i, Image.fromarray(a2.astype(np.uint8), "RGBA"), e["anchor"], kind="tree", radius=9)
        for s in ("winter", "spring", "summer"):
            img2, bx2 = oak[s]
            for nm in ("tree_apple%d_%s" % (i, s), "tree_apple%d_%s_picked" % (i, s)):
                strip(nm, img2, bx2, 122, flip=(i == 1), post=fix_pink if s == "spring" else None, kind="tree", radius=9)

    # --- кущі
    img = keyed("1797684247921")
    bx = objs(img, 3, min_area=20000)
    wimg, wbx = four(H + "531304")
    for i in range(3):
        o = prop("bush%d_autumn" % i, img, bx[i], width=50, kind="bush")
        strip("bush%d_winter" % i, wimg, wbx, 54, flip=(i == 1), scale_mul=(0.9 if i == 2 else 1.0), kind="bush")
        for s in ("spring", "summer"):
            save("bush%d_%s" % (i, s), recolor_green(o, 1.0 if s == "summer" else 1.12), man["bush%d_autumn" % i]["anchor"], kind="bush")
    fimg, fbx = four(H + "403130")
    for i in range(2):
        strip("flowerbush%d_autumn" % i, fimg, fbx, 54, flip=(i == 1), kind="bush")
        strip("flowerbush%d_winter" % i, wimg, wbx, 54, flip=(i == 0), kind="bush")
        for s in ("spring", "summer"):
            lt = 1.0 if s == "summer" else 1.12
            strip("flowerbush%d_%s" % (i, s), fimg, fbx, 54, flip=(i == 1), kind="bush",
                  post=lambda im, lt=lt: recolor_green(im, lt, keep_flowers=True))
    # трава (4 кадри гойдання): осінь — арт автора, весна/літо — перефарбована
    gimg = keyed(H + "395492")
    gbx = objs(gimg, 4, min_area=8000, merge=4)
    for s in ("autumn", "spring", "summer"):
        lt = {"autumn": None, "spring": 1.15, "summer": 1.0}[s]
        for i in range(2):
            strip("grass%d_%s" % (i, s), gimg, gbx, 34 if i == 0 else 28, flip=(i == 1), kind="grass",
                  post=(None if lt is None else (lambda im, lt=lt: recolor_green(im, lt, keep_flowers=True))))

    # --- реквізит з 4 сезонами
    def seasonal4(name, t, width, split=True, crop=None, **ex):
        img = keyed(t, split, crop)
        bx = objs(img, 4, min_area=8000, merge=8)
        for i, s in enumerate(SEASONS):
            prop("%s_%s" % (name, s), img, bx[i], width=width, **ex)
    seasonal4("well", H + "568741", 74, kind="prop")
    seasonal4("sign_bread", H + "553972", 54, kind="prop")
    # ятка: верхній ряд, без підписів
    st = load(H + "627289")
    stc = st.crop((0, 95, st.width, 372))
    simg = nbkey.key(stc, region_kind=[(0, stc.width // 2, "magenta"), (stc.width // 2, stc.width, "green")])
    sbx = objs(simg, 4, min_area=8000, merge=6)
    for i, s in enumerate(SEASONS):
        prop("stall_%s" % s, simg, sbx[i], width=124, kind="prop")
    # бочка+ящик і сніговик
    bc = load(H + "584955")
    left = nbkey.key(bc.crop((0, 0, bc.width // 2, bc.height)), "magenta")
    right = nbkey.key(bc.crop((bc.width // 2, 420, bc.width, bc.height)), "green")
    lb = objs(left, 2, min_area=8000)
    rb = objs(right, 2, min_area=8000)
    prop("barrel_autumn", left, lb[0], width=50, kind="prop")
    prop("snowman", left, lb[1], height=54, kind="prop")
    prop("barrel_spring", right, rb[0], width=50, kind="prop")
    prop("barrel_summer", right, rb[1], width=50, kind="prop")
    # зимова бочка: осіння без листя (листя прибрати важко) → лишаємо весняну з легким снігом
    o = Image.open(os.path.join(OUT, "barrel_spring.png"))
    save("barrel_winter", snowcap(o), man["barrel_spring"]["anchor"], kind="prop")

    # --- поодинокі (усі сезони однакові, зимою — сніжна шапка)
    singles = [
        ("fence_v", "1797676825517", dict(height=46)),
        ("sack", "1797676862844", dict(width=28)),
        ("scarecrow", "1797676860507", dict(height=68)),
        ("lamp", "1797676866847", dict(height=92)),
        ("tomato", "1797676855914", dict(height=40)),
        ("boat", "1797676858415", dict(width=62)),
        ("rock2_0", "1797676848583", dict(width=90)),
        ("ledge", "1797676873728", dict(width=176)),
    ]
    for name, t, kw in singles:
        img = keyed(t)
        bx = objs(img, 1, min_area=8000, merge=12)[0]
        ex = {"kind": man.get(name + "_autumn", {}).get("kind", "prop")}
        if name == "lamp":
            ex.update(light=[0, -75], lit=True)
        o = prop(name + "_autumn", img, bx, **kw, **ex)
        anc = man[name + "_autumn"]["anchor"]
        for s in ("spring", "summer"):
            save("%s_%s" % (name, s), o, anc, **ex)
        save(name + "_winter", snowcap(o), anc, **ex)
        if name == "lamp":
            for s in SEASONS:
                make_lit(Image.open(os.path.join(OUT, "lamp_%s.png" % s))).save(os.path.join(OUT, "lamp_%s_lit.png" % s))
    # дрібні камені = той самий камінь, менший і віддзеркалений
    rk = Image.open(os.path.join(OUT, "rock2_0_autumn.png"))
    rk = rk.crop(nbkey.bbox(rk))
    for i in range(3):
        c = rk if i != 1 else rk.transpose(Image.FLIP_LEFT_RIGHT)
        out, anc = place(c, (46 + i * 3) / c.width)
        for s in SEASONS:
            save("rock1_%d_%s" % (i, s), snowcap(out) if s == "winter" else out, anc, kind="prop")
    # паркан горизонтальний: плитка 30 px (повторюється)
    img = keyed("1797676850032")
    bx = objs(img, 1, min_area=8000)[0]
    c = img.crop(bx)
    out, anc = place(c, 46 / c.height)
    # вирізати центральний проліт шириною 30
    cx = out.width // 2
    tile = out.crop((cx - 15, 0, cx + 15, out.height))
    for s in SEASONS:
        save("fence_h_%s" % s, snowcap(tile) if s == "winter" else tile, (0, out.height - 4), kind="fence")
    for s in SEASONS:
        o = Image.open(os.path.join(OUT, "fence_v_%s.png" % s))
        man["fence_v_%s" % s]["kind"] = "fence"

    # --- город
    cimg = keyed(H + "337197")
    cbx = objs(cimg, 4, min_area=20000)
    names = ["cabbage", "carrot", "onion", "sprout"]
    snow = keyed("1797676850971")
    snb = objs(snow, 1, min_area=20000)[0]
    for i, nm in enumerate(names):
        o = prop("crop_%s_autumn" % nm, cimg, cbx[i], width=32, kind="crop")
        for s in ("spring", "summer"):
            save("crop_%s_%s" % (nm, s), o, man["crop_%s_autumn" % nm]["anchor"], kind="crop")
        prop("crop_%s_winter" % nm, snow, snb, width=32, kind="crop")

    # --- гарбузи, купи листя
    img = keyed("1797676824205")
    for i, b in enumerate(objs(img, 3, min_area=8000)):
        prop("pumpkin%d" % i, img, b, width=22 + i * 2, kind="prop")
    for i, t in enumerate(["1797676869072", H + "220843", H + "640181"]):
        img = keyed(t)
        prop("leafpile%d" % i, img, objs(img, 1, min_area=8000, merge=30)[0], width=42, kind="prop")

    # --- тварини
    img = keyed("1797676876882")
    prop("char_fox", img, objs(img, 1, min_area=8000)[0], width=36)
    img = keyed(H + "321877")
    prop("char_hare", img, objs(img, 1, min_area=8000)[0], height=24)

    # --- водоспад 4 кадри
    img = keyed(H + "411016")
    wbx = objs(img, 4, min_area=30000, merge=4)
    frames = []
    for b in wbx:
        c = img.crop(b)
        frames.append(nbkey.shrink(c, (124, round(c.height * 124 / c.width))))
    fh = max(f.height for f in frames)
    sheet = Image.new("RGBA", (124 * 4, fh), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.alpha_composite(f, (i * 124, fh - f.height))
    save("waterfall", sheet, (62, fh - 18), hframes=4, kind="fx")
    man["waterfall"]["size"] = [124, fh]

    # --- інтер'єр
    im = load("1797676879729")
    room = nbkey.shrink(im.convert("RGBA"), (520, 390))
    save("interior_home", room, (0, 0), kind="interior", lit=True,
         door=[258, 370], bed=[68, 194], hearth=[433, 206], spawn=[258, 334],
         colliders=[[0, 0, 520, 160], [0, 0, 27, 390], [497, 0, 23, 390],
                    [0, 352, 206, 38], [301, 352, 219, 38], [206, 386, 95, 20],
                    [27, 128, 82, 128], [112, 148, 32, 36], [196, 196, 128, 60],
                    [338, 140, 160, 62], [440, 180, 54, 56]])
    make_lit(room).save(os.path.join(OUT, "interior_home_lit.png"))

    # --- персонажі
    chars = [("human_m", H + "345072", 56), ("human_f", H + "096642", 54), ("npc_baker", H + "356869", 58),
             ("npc_farmer", H + "370656", 54), ("npc_trader", H + "387510", 56)]
    for nm, t, hgt in chars:
        char_sheet(nm, t, hgt)

    txt = json.dumps(man, ensure_ascii=False, indent=1, sort_keys=True, default=lambda o: o.item())
    open(MAN, "w").write(txt)
    print("replaced", len(report), "sprites")


def recolor_green(img, light=1.0, keep_flowers=False):
    """Осінній кущ → зелений (весна/літо): тони жовто-помаранчевого листя зсуваються в зелень."""
    import colorsys
    a = np.asarray(img).astype(np.float32) / 255.0
    out = a.copy()
    rgb = a[..., :3]
    mx = rgb.max(-1)
    mn = rgb.min(-1)
    hsv = np.zeros_like(rgb)
    flat = rgb.reshape(-1, 3)
    hs = np.array([colorsys.rgb_to_hsv(*p) for p in flat]).reshape(rgb.shape)
    h, s, v = hs[..., 0], hs[..., 1], hs[..., 2]
    h = np.where(h > 0.88, h - 1.0, h)
    leaf = (a[..., 3] > 0) & (h > -0.12) & (h < 0.2)
    if keep_flowers:
        leaf &= ~((s > 0.7) & (v > 0.75))       # яскраві квіти лишаються
    h2 = np.where(leaf, 0.25 + (h - 0.05) * 0.3, np.mod(h, 1.0))
    s2 = np.where(leaf, np.clip(s * 0.85, 0, 1), s)
    v2 = np.where(leaf, np.clip(v * 0.92 * light, 0, 1), v)
    flat2 = np.stack([h2, s2, v2], -1).reshape(-1, 3)
    rgb2 = np.array([colorsys.hsv_to_rgb(*p) for p in flat2]).reshape(rgb.shape)
    out[..., :3] = rgb2
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def fix_pink(img):
    """Рожевий відсвіт фону, «запечений» у стовбур/низ крони (весняні дуби): у бурий/зелений."""
    import colorsys
    a = np.asarray(img).astype(np.float32) / 255.0
    h0, w0 = a.shape[:2]
    out = a.copy()
    for y in range(h0):
        for x in range(w0):
            if a[y, x, 3] == 0:
                continue
            r, g, b = a[y, x, :3]
            hh, ss, vv = colorsys.rgb_to_hsv(r, g, b)
            if (hh > 0.78 or hh < 0.035) and ss > 0.18 and vv < 0.9 and not (ss < 0.3 and vv > 0.8):
                nh = 0.07 if y > h0 * 0.62 else 0.27
                ns = min(ss, 0.55) if nh < 0.1 else min(ss * 0.8, 0.5)
                out[y, x, :3] = colorsys.hsv_to_rgb(nh, ns, vv * (0.85 if nh < 0.1 else 0.8))
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def snowcap(img):
    """Сніг на верхніх краях об'єкта."""
    a = np.asarray(img).astype(np.float32)
    al = a[..., 3] > 0
    top = al & ~np.roll(al, 1, axis=0)
    top[0] = al[0]
    cap = top | np.roll(top, 1, axis=0) & al
    out = a.copy()
    out[cap, :3] = out[cap, :3] * 0.15 + np.array([236, 242, 250]) * 0.85
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def char_sheet(name, t, target_h, cols=5, rows=4, fw=40, fh=66, ay=63):
    im = load(t)
    k = nbkey.key(im)
    cw, ch = k.width / cols, k.height / rows
    cells = []
    for r in range(rows):
        for c in range(cols):
            cell = k.crop((round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch)))
            # головний компонент
            a = np.asarray(cell)[..., 3] > 0
            lab, n = ndi.label(ndi.binary_dilation(a, iterations=4))
            if n > 1:
                sizes = ndi.sum(a, lab, range(1, n + 1))
                keep = lab == (np.argmax(sizes) + 1)
                arr = np.asarray(cell).copy()
                arr[..., 3][~keep] = 0
                cell = Image.fromarray(arr, "RGBA")
            cells.append(cell)
    # масштаб за висотою фронтального idle
    bb = nbkey.bbox(cells[0])
    scale = target_h / float(bb[3] - bb[1])
    sheet = Image.new("RGBA", (fw * cols, fh * rows), (0, 0, 0, 0))
    for i, cell in enumerate(cells):
        bb = nbkey.bbox(cell)
        c = cell.crop(bb)
        w = max(1, round(c.width * scale))
        h = max(1, round(c.height * scale))
        sm = nbkey.shrink(c, (w, h))
        a = np.asarray(sm)[..., 3] > 0
        # центр голови (верхні 22%) — стабільна вісь під час ходи
        hy = max(2, int(h * 0.22))
        xs = np.nonzero(a[:hy].any(0))[0]
        hx = (xs.min() + xs.max()) / 2.0 if len(xs) else w / 2.0
        px = (i % cols) * fw + int(round(fw / 2.0 - hx))
        py = (i // cols) * fh + ay - h
        tmp = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
        tmp.paste(sm, (px, py))
        # не залазити в сусідні клітинки
        cx0 = (i % cols) * fw
        cy0 = (i // cols) * fh
        mask = Image.new("L", sheet.size, 0)
        mask.paste(255, (cx0, cy0, cx0 + fw, cy0 + fh))
        sheet.paste(tmp, (0, 0), Image.composite(tmp.getchannel("A"), Image.new("L", sheet.size, 0), mask))
    sheet.save(os.path.join(OUT, "char_%s.png" % name))
    js = os.path.join(OUT, "char_%s.json" % name)
    meta = json.load(open(js))
    meta["anchor"] = [fw // 2, ay]
    meta["_note"] = "Аркуш автора (Nano Banana), 5×4: idle + 4 кадри ходи; рядки down/left/right/up."
    json.dump(meta, open(js, "w"), ensure_ascii=False, indent=1)
    report.append("char_" + name)


def attack_sheet(name, t, target_h, fw=112, fh=86, ay=82, anim="attack", fps=13):
    """Аркуш атаки 4×4 (рядки down/left/right/up; кадри: замах, удар зі слідом, удар, повернення).
    Масштаб — за висотою стійки (кадр 3 рядка down), опора — центр ніг (найнижчі пікселі)."""
    im = load(t)
    k = nbkey.key(im)
    # фрагменти фігур: зливаємо палицю/слід з тілом, далі 16 найбільших, у рядки за y
    bx = nbkey.objects(k, min_area=20000, merge=22)
    bx = sorted(bx, key=lambda b: (b[2] - b[0]) * (b[3] - b[1]), reverse=True)[:16]
    bx = sorted(bx, key=lambda b: b[3])
    rows = [sorted(bx[i * 4:(i + 1) * 4], key=lambda b: b[0]) for i in range(4)]
    ref = k.crop(rows[0][3])
    rb = nbkey.bbox(ref)
    scale = target_h / float(rb[3] - rb[1])
    sheet = Image.new("RGBA", (fw * 4, fh * 4), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for c, b in enumerate(row):
            cell = k.crop(b)
            a = np.asarray(cell)[..., 3] > 0
            ys = np.nonzero(a.any(1))[0]
            bot = ys.max()
            band = a[max(0, bot - int((bot - ys.min()) * 0.06)):bot + 1]
            xs = np.nonzero(band.any(0))[0]
            fx = (xs.min() + xs.max()) / 2.0
            w = max(1, round(cell.width * scale))
            h = max(1, round(cell.height * scale))
            sm = nbkey.shrink(cell, (w, h))
            px = c * fw + int(round(fw / 2.0 - fx * scale))
            py = r * fh + ay - int(round(bot * scale))
            tmp = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
            tmp.paste(sm, (px, py))
            mask = Image.new("L", sheet.size, 0)
            mask.paste(255, (c * fw, r * fh, (c + 1) * fw, (r + 1) * fh))
            sheet.paste(tmp, (0, 0), Image.composite(tmp.getchannel("A"), Image.new("L", sheet.size, 0), mask))
    sheet.save(os.path.join(OUT, "char_%s_%s.png" % (name, anim)))
    js = os.path.join(OUT, "char_%s.json" % name)
    meta = json.load(open(js))
    meta.setdefault("sheets", {})[anim] = {"png": "char_%s_%s" % (name, anim), "hframes": 4, "vframes": 4,
                                           "anchor": [fw // 2, ay]}
    meta["animations"][anim] = {"sheet": anim, "start": 0, "frames": 4, "fps": fps, "loop": False, "hit_frame": 1 if anim == "attack" else 2}
    json.dump(meta, open(js, "w"), ensure_ascii=False, indent=1)
    report.append("char_%s_%s" % (name, anim))


def punch_sheet(name, fw_src=40, fh=66, fw=52):
    """Удар голіруч (3 кадри × 4 напрямки), домальований з кадру спокою аркуша ходи:
    замах (корпус назад, кулак біля грудей) → удар (рука витягнута, корпус вперед) → повернення."""
    src = Image.open(os.path.join(OUT, "char_%s.png" % name)).convert("RGBA")
    A = np.asarray(src).astype(int)
    meta = json.load(open(os.path.join(OUT, "char_%s.json" % name)))
    ay = meta["anchor"][1]
    out = Image.new("RGBA", (fw * 3, fh * 4), (0, 0, 0, 0))
    # кольори шкіри й рукава
    f0 = A[0:fh, 0:fw_src]
    op = f0[..., 3] > 0
    ys = np.nonzero(op.any(1))[0]
    top, bot = ys.min(), ys.max()
    hh = bot - top
    head = f0[top:top + int(hh * 0.25)]
    hm = (head[..., 3] > 0) & (head[..., 0] > 150) & (head[..., 0] > head[..., 1]) & (head[..., 1] > head[..., 2]) & (head[..., 0] - head[..., 2] > 40)
    skin = np.median(head[hm][:, :3], 0) if hm.sum() > 3 else np.array([225, 175, 140])
    # рукав: крайні (бічні) пікселі фронтального кадру на висоті плечей — це руки/рукави
    y0, y1 = top + int(hh * 0.30), top + int(hh * 0.40)
    samp = []
    for yy in range(y0, y1):
        xs_ = np.nonzero(op[yy])[0]
        if len(xs_):
            samp += [f0[yy, xs_.min() + 1, :3], f0[yy, xs_.max() - 1, :3]]
    sleeve = np.median(np.array(samp), 0) if samp else np.array([200, 190, 160])
    dark = lambda c: tuple(int(v * 0.42) for v in c) + (255,)
    col = lambda c: tuple(int(v) for v in c) + (255,)

    def frame_img(r):
        return Image.fromarray(A[r * fh:(r + 1) * fh, 0:fw_src].astype(np.uint8), "RGBA")

    def arm(img, pts_sleeve, pts_fist):
        a = np.asarray(img).copy()
        h, w = a.shape[:2]
        add = np.zeros((h, w), bool)
        ys_s = [p[1] for p in pts_sleeve] or [0]
        ys_f = [p[1] for p in pts_fist] or [0]
        def shade(c, y, ylist):
            lo, hi = min(ylist), max(ylist)
            k = 1.12 if y == lo else (0.78 if y == hi else 1.0)
            return tuple(int(min(255, v * k)) for v in c) + (255,)
        for (x, y) in pts_sleeve:
            if 0 <= x < w and 0 <= y < h:
                a[y, x] = shade(sleeve, y, ys_s); add[y, x] = True
        fx0, fx1 = min(p[0] for p in pts_fist), max(p[0] for p in pts_fist)
        fy0, fy1 = min(ys_f), max(ys_f)
        for (x, y) in pts_fist:
            if (x in (fx0, fx1)) and (y in (fy0, fy1)):
                continue        # закруглений кулак
            if 0 <= x < w and 0 <= y < h:
                a[y, x] = shade(skin, y, ys_f); add[y, x] = True
        ring = ndi.binary_dilation(add) & ~add & (a[..., 3] == 0)
        a[ring] = dark(sleeve)
        return Image.fromarray(a, "RGBA")

    dirs = meta.get("directions", ["down", "left", "right", "up"])
    for r, d in enumerate(dirs):
        base = frame_img(r)
        ba = np.asarray(base)[..., 3] > 0
        ys = np.nonzero(ba.any(1))[0]
        t, b = ys.min(), ys.max()
        h = b - t
        xs = np.nonzero(ba[t + int(h * 0.3):t + int(h * 0.5)].any(0))[0]
        cx = (xs.min() + xs.max()) / 2.0
        sy = t + int(h * 0.36)          # висота плеча
        sgn = {"left": -1, "right": 1}.get(d, 0)
        for c in range(3):
            fr = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
            shift = [-sgn, 2 * sgn, 0][c]
            dy = {"up": [1, -1, 0], "down": [-1, 1, 0]}.get(d, [0, 0, 0])[c]
            fr.alpha_composite(base, ((fw - fw_src) // 2 + shift, dy))
            ox = (fw - fw_src) // 2 + shift
            if c in (0, 1):
                if sgn != 0:
                    L = 4 if c == 0 else 11
                    x0 = int(cx) + ox + sgn * 3
                    sl = [(x0 + sgn * i, sy + dy + j) for i in range(L - 3) for j in range(3)]
                    fx = x0 + sgn * (L - 3)
                    fi = [(fx + sgn * i, sy + dy - 1 + j) for i in range(4) for j in range(4)]
                    fr = arm(fr, sl, fi)
                elif d == "down":
                    x0 = int(cx) + ox + 3
                    yy = sy + dy + (2 if c == 0 else 6)
                    sl = [(x0 + i, sy + dy + j) for i in range(3) for j in range(yy - sy - dy)]
                    sz = 4 if c == 0 else 5
                    fi = [(x0 - 1 + i, yy + j) for i in range(sz) for j in range(sz)]
                    fr = arm(fr, sl, fi)
                else:   # up — рука вгору-вперед, видно лише кулак над плечем
                    x0 = int(cx) + ox + 5
                    yy = sy + dy - (2 if c == 0 else 8)
                    sl = [(x0 + i, yy + 3 + j) for i in range(3) for j in range(sy + dy - yy - 2)]
                    fi = [(x0 - 1 + i, yy + j) for i in range(4) for j in range(4)]
                    fr = arm(fr, sl, fi)
            out.paste(fr, (c * fw, r * fh))
    out.save(os.path.join(OUT, "char_%s_punch.png" % name))
    meta.setdefault("sheets", {})["punch"] = {"png": "char_%s_punch" % name, "hframes": 3, "vframes": 4,
                                              "anchor": [fw // 2, ay]}
    meta["animations"]["punch"] = {"sheet": "punch", "start": 0, "frames": 3, "fps": 12, "loop": False, "hit_frame": 1}
    json.dump(meta, open(os.path.join(OUT, "char_%s.json" % name), "w"), ensure_ascii=False, indent=1)
    report.append("char_%s_punch" % name)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[2] == "attack":
        attack_sheet("human_f", "1797676773995", 53)
    elif len(sys.argv) > 2 and sys.argv[2] == "punch":
        attack_sheet("human_f", "1797718088536", 53, fw=80, anim="punch", fps=14)
        attack_sheet("human_m", "1797718153168", 55, fw=80, anim="punch", fps=14)
    else:
        run()
        attack_sheet("human_f", "1797676773995", 53)
        attack_sheet("human_f", "1797718088536", 53, fw=80, anim="punch", fps=14)
        attack_sheet("human_m", "1797718153168", 55, fw=80, anim="punch", fps=14)
