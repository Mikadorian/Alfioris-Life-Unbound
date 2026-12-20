"""Пози атаки зброєю з аркушів автора (v0.8).
attack_<g>_dirs.jpg: 5 рядків (меч, лук, посох, палиця, спис) × 4 стовпці (вниз, вгору, ліворуч, праворуч) — одна поза удару.
attack_f_side6.jpg: 5 рядків × 6 кадрів збоку (праворуч) — повна анімація для жінки.
Вихід: char_human_<g>_w_<зброя>.png (рядки down/left/right/up × 6 кадрів), анімації atk_<зброя> у char_human_<g>.json.
python3 tools/art2d/weapon_sheets.py /home/claude/src08"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/src08"
WEAPONS = ["sword", "bow", "staff", "club", "spear"]
FW, FH, AX, AY = 150, 112, 75, 100
BODY_H = 60.0          # зріст фігури у грі (як у аркуші ходи)


def cells_grid(k, rows, cols_x):
    """Ділить аркуш на клітинки: рядки — рівні смуги, стовпці — межі між центрами cols_x."""
    W, H = k.size
    bounds = [0] + [int((cols_x[i] + cols_x[i + 1]) / 2) for i in range(len(cols_x) - 1)] + [W]
    out = []
    for r in range(rows):
        y0, y1 = int(H * r / rows), int(H * (r + 1) / rows)
        out.append([(bounds[c], y0, bounds[c + 1], y1) for c in range(len(cols_x))])
    return out


def figure(cell):
    a = np.asarray(cell)[..., 3] > 0
    lab, n = ndi.label(ndi.binary_dilation(a, iterations=3))
    if n == 0:
        return None
    sizes = ndi.sum(a, lab, range(1, n + 1))
    big = 1 + int(np.argmax(sizes))
    sl = ndi.find_objects(lab)
    by0, by1, bx0, bx1 = sl[big - 1][0].start, sl[big - 1][0].stop, sl[big - 1][1].start, sl[big - 1][1].stop
    near = []
    for i, s_ in enumerate(sl):
        if s_ is None or i + 1 == big or sizes[i] < sizes.max() * 0.02:
            continue
        y0, y1, x0, x1 = s_[0].start, s_[0].stop, s_[1].start, s_[1].stop
        if x0 < bx1 + 40 and x1 > bx0 - 40 and y0 < by1 + 20 and y1 > by0 - 20:
            near.append(i + 1)
    keep = (lab == big) | np.isin(lab, near)
    a2 = a & keep
    ys = np.nonzero(a2.any(1))[0]
    main = (lab == big) & a
    ys_m = np.nonzero(main.any(1))[0]
    bot = ys_m.max()
    top = ys_m.min()
    band = main[int(top + (bot - top) * 0.55):int(top + (bot - top) * 0.85)]
    xs = np.nonzero(band.any(0))[0]
    cx = float(np.median(xs)) if len(xs) else a.shape[1] / 2.0
    return a2, bot, cx


def place(dst, cell, mask, bot, cx, scale, col, row, flip=False):
    c = np.asarray(cell).copy()
    c[..., 3] = np.where(mask, c[..., 3], 0)
    img = Image.fromarray(c, "RGBA")
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
        cx = img.width - 1 - cx
    w, h = max(1, round(img.width * scale)), max(1, round(img.height * scale))
    sm = nbkey.shrink(img, (w, h))
    px = col * FW + int(round(AX - cx * scale))
    py = row * FH + int(round(AY - bot * scale))
    tmp = Image.new("RGBA", dst.size, (0, 0, 0, 0))
    tmp.paste(sm, (px, py))
    m = Image.new("L", dst.size, 0)
    m.paste(255, (col * FW, row * FH, (col + 1) * FW, (row + 1) * FH))
    dst.paste(tmp, (0, 0), Image.composite(tmp.getchannel("A"), Image.new("L", dst.size, 0), m))


def build(g):
    k = nbkey.key(Image.open(os.path.join(SRC, "attack_%s_dirs.jpg" % g)).convert("RGB"))
    grid = cells_grid(k, 5, [620, 1080, 1480, 1960])
    side6 = None
    if g == "f":
        ks = nbkey.key(Image.open(os.path.join(SRC, "attack_f_side6.jpg")).convert("RGB"))
        side6 = cells_grid(ks, 5, [360, 720, 1100, 1460, 1830, 2210])
    # масштаб: стійка «вгору» з луком (рядок 1, стовпець 1) — фігура без зброї над головою
    cell = k.crop(grid[1][1])
    a, bot, cx = figure(cell)
    ys = np.nonzero(a.any(1))[0]
    scale = BODY_H / float(bot - ys.min())
    meta_p = os.path.join(OUT, "char_human_%s.json" % g)
    meta = json.load(open(meta_p))
    ss = None
    if side6:
        c6 = ks.crop(side6[2][5])
        a6, b6, _ = figure(c6)
        y6 = np.nonzero(a6.any(1))[0]
        # останній кадр посоха: посох вище голови — беремо зріст за ногами/головою основної фігури
        ss = scale * 0.88
    for wi, wname in enumerate(WEAPONS):
        sheet = Image.new("RGBA", (FW * 6, FH * 4), (0, 0, 0, 0))
        # рядки гри: down, left, right, up; у джерелі: down=0, up=1, left=2, right=3
        src_col = {"down": 0, "left": 2, "right": 3, "up": 1}
        for gr, d in enumerate(["down", "left", "right", "up"]):
            if side6 and d in ("left", "right"):
                for f in range(6):
                    c = ks.crop(side6[wi][f])
                    fg = figure(c)
                    if fg is None:
                        continue
                    place(sheet, c, fg[0], fg[1], fg[2], ss, f, gr, flip=(d == "left"))
                continue
            c = k.crop(grid[wi][src_col[d]])
            fg = figure(c)
            if fg is None:
                continue
            for f in range(1, 5):
                place(sheet, c, fg[0], fg[1], fg[2], scale, f, gr)
        # кадри 0 і 5 у рядках без повної анімації — поза спокою з аркуша ходи
        walk = Image.open(os.path.join(OUT, "char_human_%s.png" % g)).convert("RGBA")
        wfw = walk.width // meta["hframes"]; wfh = walk.height // meta["vframes"]
        for gr, d in enumerate(["down", "left", "right", "up"]):
            if side6 and d in ("left", "right"):
                continue
            idle = walk.crop((0, gr * wfh, wfw, (gr + 1) * wfh))
            for f in (0, 5):
                sheet.paste(idle, (f * FW + AX - meta["anchor"][0], gr * FH + AY - meta["anchor"][1]), idle)
        name = "char_human_%s_w_%s" % (g, wname)
        sheet.save(os.path.join(OUT, name + ".png"))
        meta.setdefault("sheets", {})["w_" + wname] = {"png": name, "hframes": 6, "vframes": 4, "anchor": [AX, AY]}
        meta["animations"]["atk_" + wname] = {"sheet": "w_" + wname, "start": 0, "frames": 6, "fps": 14, "loop": False, "hit_frame": 3}
    json.dump(meta, open(meta_p, "w"), ensure_ascii=False, indent=1)
    print(g, "scale", round(scale, 3))


if __name__ == "__main__":
    for g in ("f", "m"):
        build(g)
