"""Хромакей і нарізка для спрайтів Nano Banana (JPG на маджента / зеленому фоні).

key(img)            -> RGBA з прозорим фоном (фон, рожеві/зелені ореоли й намальований дим видаляються
                       заливкою від країв; внутрішні кольорові деталі лишаються)
objects(rgba, ...)  -> список bbox окремих об'єктів
shrink(rgba, h|w)   -> зменшення піксель-арту з жорсткою альфою
"""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi


def _bg_kind(a):
    h, w, _ = a.shape
    pts = np.concatenate([a[:8, :8].reshape(-1, 3), a[:8, -8:].reshape(-1, 3),
                          a[-8:, :8].reshape(-1, 3), a[-8:, -8:].reshape(-1, 3)]).astype(int)
    r, g, b = pts.mean(0)
    return "green" if g > r and g > b else "magenta"


def _bgness(a, kind):
    a = a.astype(np.int16)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if kind == "magenta":
        p = np.minimum(r, b) - g
        hard = p > 120
        soft = p > 38              # ореол / рожевий дим / тінь з маджентою
    else:
        q = g - np.maximum(r, b)
        hard = q > 120
        soft = (q > 95) | ((q > 28) & (np.abs(r - b) < 26) & (g > 150))   # зелений дим/ореол
    return hard, soft


def key(img, kind=None, region_kind=None):
    """img: PIL RGB. region_kind: список (x0,x1,kind) для зображень з двома фонами."""
    a = np.asarray(img.convert("RGB"))
    h, w, _ = a.shape
    hard = np.zeros((h, w), bool)
    soft = np.zeros((h, w), bool)
    kinds = region_kind or [(0, w, kind or _bg_kind(a))]
    for x0, x1, k in kinds:
        hh, ss = _bgness(a[:, x0:x1], k)
        hard[:, x0:x1] = hh
        soft[:, x0:x1] = ss
    # фон = м'які пікселі, зв'язані з жорстким фоном (заливка), щоб не різати фіолетові квіти всередині
    lab, n = ndi.label(soft)
    seeds = np.unique(lab[hard])
    seeds = seeds[seeds > 0]
    bg = np.isin(lab, seeds) | hard
    alpha = (~bg).astype(np.uint8) * 255
    out = np.dstack([a, alpha]).copy()
    # деспіл на краях (3 px)
    edge = ndi.binary_dilation(bg, iterations=3) & ~bg
    near = ndi.binary_dilation(bg, iterations=40) & ~bg
    o = out[..., :3].astype(np.int16)
    for x0, x1, k in kinds:
        sl = np.s_[:, x0:x1]
        oo = o[sl]
        e = edge[sl]
        r, g, b = oo[..., 0], oo[..., 1], oo[..., 2]
        if k == "magenta":
            sp = np.clip(np.minimum(r, b) - g, 0, None)
            # рожевий відсвіт фону на стовбурах/краях (ширше, але лише явний відтінок)
            m = (e & (sp > 8)) | (near[sl] & (sp > 22) & (np.abs(r - b) < 45))
            oo[..., 0][m] -= (sp[m] * 0.9).astype(np.int16)
            oo[..., 2][m] -= (sp[m] * 0.9).astype(np.int16)
        else:
            sp = np.clip(g - np.maximum(r, b), 0, None)
            m = e & (sp > 55)
            oo[..., 1][m] -= ((sp[m] - 40) * 0.9).astype(np.int16)
        o[sl] = oo
    out[..., :3] = np.clip(o, 0, 255).astype(np.uint8)
    # прибрати дрібне сміття
    am = out[..., 3] > 0
    lab, n = ndi.label(am)
    if n:
        sizes = ndi.sum(am, lab, range(1, n + 1))
        small = np.isin(lab, np.where(sizes < 60)[0] + 1)
        out[..., 3][small] = 0
    return Image.fromarray(out, "RGBA")


def objects(rgba, min_area=4000, merge=12):
    al = np.asarray(rgba)[..., 3] > 0
    m = ndi.binary_dilation(al, iterations=merge)
    lab, n = ndi.label(m)
    res = []
    for i, sl in enumerate(ndi.find_objects(lab)):
        area = (lab[sl] == i + 1).sum()
        if area < min_area:
            continue
        ys, xs = sl
        sub = al[sl] & (lab[sl] == i + 1)
        yy, xx = np.nonzero(sub)
        res.append((xs.start + xx.min(), ys.start + yy.min(), xs.start + xx.max() + 1, ys.start + yy.max() + 1))
    return sorted(res, key=lambda b: (b[0]))


def bbox(rgba):
    return rgba.getchannel("A").getbbox()


def shrink(rgba, size):
    """Зменшення з premultiplied BOX + жорстка альфа."""
    a = np.asarray(rgba).astype(np.float32) / 255.0
    pm = a.copy()
    pm[..., :3] *= pm[..., 3:4]
    im = Image.fromarray((pm * 255).astype(np.uint8), "RGBA")
    sm = np.asarray(im.resize(size, Image.BOX)).astype(np.float32) / 255.0
    al = sm[..., 3]
    rgb = np.where(al[..., None] > 1e-3, sm[..., :3] / np.maximum(al[..., None], 1e-3), 0)
    hard = (al >= 0.5).astype(np.float32)
    out = np.dstack([np.clip(rgb, 0, 1), hard])
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def fit(rgba, w=None, h=None):
    bb = bbox(rgba)
    c = rgba.crop(bb)
    if w and not h:
        h = max(1, round(c.height * w / c.width))
    elif h and not w:
        w = max(1, round(c.width * h / c.height))
    return shrink(c, (int(w), int(h)))
