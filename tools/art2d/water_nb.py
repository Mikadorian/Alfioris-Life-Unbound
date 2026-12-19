"""Вода з арту автора (Nano Banana, 4 кадри) → безшовні плитки для анімації річки.

Запуск: python3 tools/art2d/water_nb.py <папка з JPG>
Вихід:
  assets/art2d/water_tiles.png — атлас 4 кадрів (у ряд), кожен TILE×TILE, безшовний;
  assets/art2d/water_mask.png  — R: маска води, G: тінь/світло (мости, береги) з намальованої землі.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

sys.path.insert(0, os.path.dirname(__file__))
import nbkey

SRC = sys.argv[1] if len(sys.argv) > 1 else "/home/claude/nb_src"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
A = os.path.join(ROOT, "assets", "art2d")
TILE = 84          # ігрових пікселів на плитку (≈ 7 px джерела на 1 px гри — як у решти арту)
SRC_SQ = 560       # квадрат, що вирізається з кожного кадру


def seamless(t):
    """Класичний безшов: змішування плитки з її зсунутою на півперіоду копією біля країв."""
    n = t.shape[0]
    r = np.roll(np.roll(t, n // 2, 0), n // 2, 1)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    d = np.minimum(np.minimum(x, n - 1 - x), np.minimum(y, n - 1 - y))
    w = np.clip(d / (n * 0.22), 0, 1)[..., None]
    w = w * w * (3 - 2 * w)
    return t * w + r * (1 - w)


def main():
    im = Image.open(os.path.join(SRC, "1797686426563.jpg")).convert("RGB")
    k = nbkey.key(im, "magenta")
    boxes = sorted(nbkey.objects(k, min_area=50000, merge=2), key=lambda b: b[0])[:4]
    tiles = []
    for b in boxes:
        x0, y0, x1, y1 = b
        cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
        sq = np.asarray(im.crop((cx - SRC_SQ // 2, cy - SRC_SQ // 2, cx + SRC_SQ // 2, cy + SRC_SQ // 2))).astype(np.float32)
        s = seamless(sq)
        t = Image.fromarray(np.clip(s, 0, 255).astype(np.uint8), "RGB").resize((TILE, TILE), Image.BOX)
        tiles.append(t)
    atlas = Image.new("RGB", (TILE * 4, TILE))
    for i, t in enumerate(tiles):
        atlas.paste(t, (i * TILE, 0))
    atlas.save(os.path.join(A, "water_tiles.png"))
    mean = np.asarray(atlas).reshape(-1, 3).mean(0)
    # маска + тінь: яскравість намальованої води (літо, без листя) відносно медіани
    mpath = os.path.join(A, "water_mask.png")
    m = np.asarray(Image.open(mpath))
    if m.ndim == 3:
        m = m[..., 0]
    mm = m > 127
    g = np.asarray(Image.open(os.path.join(A, "ground_summer.png")).convert("RGB")).astype(np.float32).mean(-1)
    g = ndi.median_filter(g, size=9)
    med = np.median(g[mm])
    shade = np.clip(g / med, 0.3, 1.2)
    shade = ndi.gaussian_filter(shade, 1.5)
    G = np.where(mm, shade / 1.5 * 255, 255 / 1.5).astype(np.uint8)
    out = np.dstack([m.astype(np.uint8), G, np.zeros_like(G)])
    Image.fromarray(out, "RGB").save(mpath)
    print("tiles", atlas.size, "mean rgb", mean.round(1), "frames", len(tiles))


if __name__ == "__main__":
    main()
