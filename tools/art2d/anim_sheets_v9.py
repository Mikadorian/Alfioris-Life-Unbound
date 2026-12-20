"""v0.9: повні анімації з аркушів автора (webp, «Всі спрайти», 20.12):
- атака 5 видів зброї × 6 кадрів × 4 напрямки (окремий аркуш на кожен напрямок) — для обох статей;
- пози 6×4 (сидіти, лежати, замах сокирою, кайло, вудка, книга) × (вниз, вгору, ліворуч, праворуч);
- рубання сокирою 4 рядки (вниз, вгору, ліворуч, праворуч) × 6 кадрів.
python3 tools/art2d/anim_sheets_v9.py /home/claude/src09"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/src09"
FW, FH, AX, AY = 150, 112, 75, 100
GAME_DIRS = ["down", "left", "right", "up"]
WEAPONS = ["sword", "bow", "staff", "club", "spear"]


def load_key(name):
    im = Image.open(os.path.join(SRC, name)).convert("RGB")
    return nbkey.key(im, "magenta")


def bands(mask, axis, n):
    """n смуг уздовж осі за проміжками без пікселів (якщо проміжків менше — рівні частини)."""
    prof = mask.any(axis=1 - axis) if axis == 0 else mask.any(axis=0)
    idx = np.nonzero(prof)[0]
    runs = []
    start = idx[0]; prev = idx[0]
    for i in idx[1:]:
        if i - prev > 6:
            runs.append((start, prev)); start = i
        prev = i
    runs.append((start, prev))
    while len(runs) > n:   # зливаємо найближчі
        gaps = [runs[i + 1][0] - runs[i][1] for i in range(len(runs) - 1)]
        k = int(np.argmin(gaps))
        runs[k] = (runs[k][0], runs[k + 1][1]); del runs[k + 1]
    if len(runs) < n:      # рядки торкаються — ділимо рівно в межах вмісту
        a0, a1 = idx[0], idx[-1]
        step = (a1 - a0) / float(n)
        runs = [(int(a0 + i * step), int(a0 + (i + 1) * step) - 1) for i in range(n)]
    return runs


def cells(k, rows, cols, even=False):
    a = np.asarray(k)[..., 3] > 0
    out = []
    for (y0, y1) in bands(a, 0, rows):
        if even:
            w = a.shape[1] / float(cols)
            out.append([(int(j * w), y0 - 4, int((j + 1) * w), y1 + 5) for j in range(cols)])
            continue
        sub = a[y0:y1 + 1]
        # стовпці: k-середні центрів компонент цього рядка
        lab, n = ndi.label(ndi.binary_dilation(sub, iterations=2))
        cs = ndi.center_of_mass(sub, lab, range(1, n + 1))
        sz = ndi.sum(sub, lab, range(1, n + 1))
        pts = np.array([c[1] for c, s in zip(cs, sz) if s > 150])
        cen = np.linspace(pts.min(), pts.max(), cols)
        for _ in range(30):
            asg = np.argmin(np.abs(pts[:, None] - cen[None]), 1)
            cen = np.array([pts[asg == j].mean() if (asg == j).any() else cen[j] for j in range(cols)])
        cen = np.sort(cen)
        bnd = [0] + [int((cen[j] + cen[j + 1]) / 2) for j in range(cols - 1)] + [a.shape[1]]
        out.append([(bnd[j], y0 - 4, bnd[j + 1], y1 + 5) for j in range(cols)])
    return out


def figure(cell):
    a = np.asarray(cell)[..., 3] > 0
    lab, n = ndi.label(ndi.binary_dilation(a, iterations=2))
    if n == 0:
        return None
    sizes = ndi.sum(a, lab, range(1, n + 1))
    big = 1 + int(np.argmax(sizes))
    keep = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s > 40])
    m = a & keep
    main = a & (lab == big)
    ys = np.nonzero(main.any(1))[0]
    bot, top = ys.max(), ys.min()
    band = main[int(top + (bot - top) * 0.55):int(top + (bot - top) * 0.85)]
    xs = np.nonzero(band.any(0))[0]
    cx = float(np.median(xs)) if len(xs) else a.shape[1] / 2.0
    return m, bot, cx, bot - top


def place(dst, cell, fg, scale, col, row, flip=False, ax=AX, ay=AY, fw=FW, fh=FH, cx_override=None):
    m, bot, cx, _ = fg
    c = np.asarray(cell).copy()
    c[..., 3] = np.where(m, c[..., 3], 0)
    img = Image.fromarray(c, "RGBA")
    if cx_override is not None:
        cx = cx_override
    if flip:
        img = img.transpose(Image.FLIP_LEFT_RIGHT); cx = img.width - 1 - cx
    sm = nbkey.shrink(img, (max(1, round(img.width * scale)), max(1, round(img.height * scale))))
    px = col * fw + int(round(ax - cx * scale)); py = row * fh + int(round(ay - bot * scale))
    tmp = Image.new("RGBA", dst.size, (0, 0, 0, 0)); tmp.paste(sm, (px, py))
    mk = Image.new("L", dst.size, 0); mk.paste(255, (col * fw, row * fh, (col + 1) * fw, (row + 1) * fh))
    dst.paste(tmp, (0, 0), Image.composite(tmp.getchannel("A"), Image.new("L", dst.size, 0), mk))


def body_scale(figs, body_h):
    hs = sorted(f[3] for f in figs if f)
    return body_h / float(hs[len(hs) // 5])        # 20-й перцентиль: фігури без піднятої зброї


def build(g):
    meta_p = os.path.join(OUT, "char_human_%s.json" % g)
    meta = json.load(open(meta_p))
    walk = Image.open(os.path.join(OUT, "char_human_%s.png" % g)).convert("RGBA")
    wfh = walk.height // meta["vframes"]
    wa = np.asarray(walk.crop((0, 0, walk.width // meta["hframes"], wfh)))[..., 3] > 0
    ys = np.nonzero(wa.any(1))[0]
    body_h = float(ys.max() - ys.min())
    # --- атаки
    grids = {}
    figs = []
    for d in GAME_DIRS:
        k = load_key("atk_%s_%s.webp" % (g, d))
        cg = cells(k, 5, 6)
        rows = []
        for r in cg:
            rr = []
            for b in r:
                c = k.crop(b); f = figure(c); rr.append((c, f)); figs.append(f)
            rows.append(rr)
        grids[d] = rows
    sc = body_scale(figs, body_h)
    for wi, w in enumerate(WEAPONS):
        sheet = Image.new("RGBA", (FW * 6, FH * 4), (0, 0, 0, 0))
        for gr, d in enumerate(GAME_DIRS):
            for f, (c, fg) in enumerate(grids[d][wi]):
                if fg:
                    place(sheet, c, fg, sc, f, gr)
        name = "char_human_%s_w_%s" % (g, w)
        sheet.save(os.path.join(OUT, name + ".png"))
        meta.setdefault("sheets", {})["w_" + w] = {"png": name, "hframes": 6, "vframes": 4, "anchor": [AX, AY]}
        meta["animations"]["atk_" + w] = {"sheet": "w_" + w, "start": 0, "frames": 6, "fps": 14, "loop": False, "hit_frame": 3}
    # --- рубання: рядки джерела вниз, вгору, ліворуч, праворуч
    k = load_key("axe_%s.webp" % g)
    cg = cells(k, 4, 6)
    src_row = {"down": 0, "up": 1, "left": 2, "right": 3}
    allf = [[(k.crop(b), figure(k.crop(b))) for b in r] for r in cg]
    sca = body_scale([f for r in allf for _, f in r], body_h)
    sheet = Image.new("RGBA", (FW * 6, FH * 4), (0, 0, 0, 0))
    for gr, d in enumerate(GAME_DIRS):
        for f, (c, fg) in enumerate(allf[src_row[d]]):
            if fg:
                place(sheet, c, fg, sca, f, gr)
    name = "char_human_%s_w_axe" % g
    sheet.save(os.path.join(OUT, name + ".png"))
    meta["sheets"]["w_axe"] = {"png": name, "hframes": 6, "vframes": 4, "anchor": [AX, AY]}
    meta["animations"]["atk_axe"] = {"sheet": "w_axe", "start": 0, "frames": 6, "fps": 14, "loop": False, "hit_frame": 4}
    # --- пози: рядки sit, lie, chop, mine, fish, read; стовпці вниз, вгору, ліворуч, праворуч
    k = load_key("poses_%s.webp" % g)
    cg = cells(k, 6, 4, even=True)
    src_col = {"down": 0, "up": 1, "left": 2, "right": 3}
    allp = [[(k.crop(b), figure(k.crop(b))) for b in r] for r in cg]
    # масштаб за рядком «книга» (стоїть рівно)
    scp = body_h / float(np.median([f[3] for _, f in allp[5] if f]))
    for ri, pose in enumerate(["sit", "lie", "chop", "mine", "fish", "read"]):
        fw, fh, ax, ay = (110, 80, 55, 70) if pose == "lie" else (FW, FH, AX, AY)
        sheet = Image.new("RGBA", (fw, fh * 4), (0, 0, 0, 0))
        for gr, d in enumerate(GAME_DIRS):
            c, fg = allp[ri][src_col[d]]
            if fg:
                cxo = None
                if pose == "lie" and d in ("left", "right"):
                    m = fg[0]; xs = np.nonzero(m.any(0))[0]; cxo = (xs.min() + xs.max()) / 2.0
                place(sheet, c, fg, scp, 0, gr, ax=ax, ay=ay, fw=fw, fh=fh, cx_override=cxo)
        name = "char_human_%s_p_%s" % (g, pose)
        sheet.save(os.path.join(OUT, name + ".png"))
        meta["sheets"]["p_" + pose] = {"png": name, "hframes": 1, "vframes": 4, "anchor": [ax, ay]}
        meta["animations"]["pose_" + pose] = {"sheet": "p_" + pose, "start": 0, "frames": 1, "fps": 1, "loop": True}
    # стара домальована поза «сидить» більше не потрібна
    meta["sheets"].pop("sit", None); meta["animations"].pop("sit", None)
    json.dump(meta, open(meta_p, "w"), ensure_ascii=False, indent=1)
    print(g, "atk scale %.3f axe %.3f pose %.3f" % (sc, sca, scp))


if __name__ == "__main__":
    for g in ("f", "m"):
        build(g)
