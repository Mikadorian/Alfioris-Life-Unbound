"""Меблі під бічні стіни 45° (v1.3). Gemini малює «косі» меблі лише під ~15°, а бічні стіни будинків ідуть під 45°,
тож такі спрайти збираються з двох рівних виглядів автора:
  - сторона вздовж стіни (для шафи — передня, для ліжка — довгий бік) стискається по горизонталі (f) і скошується 1:1;
  - торець (ближчий до глядача) — рівний вигляд, без скосу;
  - кришка — паралелограм між ними, текстура з верхньої смуги предмета.
Результат f_<база>_d45 дивиться вліво (під праву стіну); під ліву — віддзеркалений (flip).
python3 tools/art2d/furniture_45.py  (після furniture_v12.py)"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
FURN = os.path.join(ROOT, "data", "world2d", "furniture.json")
W = "/home/claude/furnwork/"
BOX = json.load(open(W + "boxes.json"))
F_SHORT = 0.7          # скорочення вздовж стіни (як у настінного декору автора)
K = 0.86

# Кришка: з рівного (переднього) вигляду предмета. "cab" — верхня смуга (рядки r0..r1 частки висоти) розтягується на кришку;
# "bed" — постіль: рядки r0..r1 переднього вигляду йдуть уздовж стіни (подушка біля задньої стіни), колонки — упоперек.
LID = {"wardrobe": (("furn_c", 9), "cab", 0.0, 0.06), "wardrobe_white": (("furn_b", 16), "cab", 0.0, 0.06),
       "bookshelf": (("furn_c", 45), "cab", 0.0, 0.07), "china_cabinet": (("furn_c", 14), "cab", 0.0, 0.07),
       "hutch": (("furn_c", 50), "cab", 0.08, 0.14), "dresser": (("furn_b", 12), "cab", 0.0, 0.14),
       "chest_iron": (("furn_c", 36), "cab", 0.0, 0.3), "chest_gold": (("furn_c", 37), "cab", 0.0, 0.3), "chest_strong": (("furn_c", 38), "cab", 0.0, 0.3),
       "bed_quilt": (("furn_c", 1), "bed", 0.1, 0.78), "bed_red": (("furn_c", 2), "bed", 0.1, 0.78), "bed_simple": (("furn_c", 0), "bed", 0.1, 0.78),
       "bed_green": (("furn_c", 0), "bed", 0.1, 0.78), "bed_canopy": (("furn_c", 5), "cab", 0.0, 0.14),
       "table_long": (("furn_c", 18), "cab", 0.0, 0.32), "secretary": (("furn_b", 27), "cab", 0.0, 0.08),
       "grandfather_clock": (("furn_a", 33), "cab", 0.0, 0.05), "workbench": (("furn_a", 41), "cab", 0.48, 0.6)}
# база: (сторона вздовж стіни (аркуш, індекс), торець (аркуш, індекс), висота в грі, глибина торця відносно його ширини)
ITEMS = {
    "wardrobe": (("furn_c", 9), ("furn_c", 12), 90, 1.0),
    "wardrobe_white": (("furn_b", 16), ("furn_b", 13), 90, 1.0),
    "bookshelf": (("furn_c", 45), ("furn_c", 48), 65, 0.8),
    "china_cabinet": (("furn_c", 14), ("furn_c", 16), 90, 1.0),
    "hutch": (("furn_c", 50), ("furn_c", 52), 72, 1.0),
    "dresser": (("furn_b", 12), ("furn_b", 13), 52, 0.8),
    "chest_iron": (("furn_c", 36), ("furn_c", 39), 40, 1.0),
    "chest_gold": (("furn_c", 37), ("furn_c", 39), 42, 1.0),
    "chest_strong": (("furn_c", 38), ("furn_c", 40), 40, 1.0),
    "bed_quilt": (("furn_c", 3), ("furn_c", 1), 62, 1.0),
    "bed_red": (("furn_c", 4), ("furn_c", 2), 62, 1.0),
    "bed_simple": (("furn_c", 3), ("furn_c", 0), 58, 1.0),
    "bed_green": (("furn_b", 4), ("furn_b", 1), 62, 1.0),
    "bed_canopy": (("furn_c", 7), ("furn_c", 5), 100, 1.0),
    "table_long": (("furn_c", 18), ("furn_c", 21), 46, 1.0),
    "secretary": (("furn_b", 27), ("furn_c", 25), 68, 0.8),
    "grandfather_clock": (("furn_a", 33), ("furn_a", 35), 95, 1.0),
    "workbench": (("furn_a", 41), ("furn_a", 43), 58, 1.0),
}
SHEETS = {}


def crop(sheet, i):
    if sheet not in SHEETS:
        SHEETS[sheet] = Image.open(W + sheet + "_keyed.png").convert("RGBA")
    x, y, w, h = BOX[sheet][i]
    c = SHEETS[sheet].crop((x, y, x + w, y + h))
    return c.crop(nbkey.bbox(c))


def lid_tex(src: Image.Image, mode, r0, r1):
    a = np.array(src).astype(np.float32)
    op = a[..., 3] > 128
    rows = np.nonzero(op.any(1))[0]
    cols = np.nonzero(op.any(0))[0]
    a = a[rows[0]:rows[-1] + 1, cols[0]:cols[-1] + 1]
    h = a.shape[0]
    t = a[int(h * r0): max(int(h * r0) + 2, int(h * r1))]
    # прозорі дірки заповнити середнім кольором
    m = t[..., 3] > 128
    mean = t[m].mean(0) if m.any() else np.array([120, 80, 50, 255], np.float32)
    t = np.where(m[..., None], t, mean)
    t[..., 3] = 255
    return t, mode


def make45(along: Image.Image, end: Image.Image, end_scale=1.0, line=2, lid=None):
    A = np.array(along).astype(np.float32)
    H, Wd = A.shape[:2]
    e = end.resize((max(2, int(end.width * H / float(end.height) * end_scale)), H), Image.LANCZOS)
    E = np.array(e).astype(np.float32)
    D = E.shape[1]
    Wf = int(round(Wd * F_SHORT))
    As = cv2.resize(A, (Wf, H), interpolation=cv2.INTER_AREA)
    out = np.zeros((H + Wf + 2, Wf + D + 2, 4), np.float32)
    # кришка — паралелограм: u уздовж стіни (0 — біля задньої стіни), v углиб до стіни (0 — край до кімнати)
    tex, mode = lid
    th, tw = tex.shape[:2]
    lidl = np.zeros_like(out)
    for v in range(D):
        for u in range(Wf):
            if mode == "bed":
                sy = int(u / max(1, Wf - 1) * (th - 1))
                sx = int((1.0 - v / max(1, D - 1)) * (tw - 1))
            else:
                sx = int(u / max(1, Wf - 1) * (tw - 1))
                sy = int((1.0 - v / max(1, D - 1)) * (th - 1))
            c = tex[sy, sx].copy()
            c[:3] *= 1.05
            lidl[u, u + v] = c
    lid = lidl
    poly = np.array([[0, 0], [Wf, Wf], [Wf + D, Wf], [D, 0]], np.int32)
    cv2.polylines(lid, [poly], True, (42, 26, 18, 255), line)
    out = np.where(lid[..., 3:] > 0, lid, out)
    # сторона вздовж стіни: скіс 1:1 (кожна колонка нижче на 1 px)
    for c in range(Wf):
        col = As[:, c]
        a = col[:, 3:] / 255.0
        seg = out[c:c + H, c]
        out[c:c + H, c] = col * a + seg * (1 - a)
    # торець: рівний, трохи затінений
    Ed = E.copy()
    Ed[..., :3] *= 0.84
    seg = out[Wf:Wf + H, Wf:Wf + D]
    a = Ed[..., 3:] / 255.0
    out[Wf:Wf + H, Wf:Wf + D] = Ed * a + seg * (1 - a)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)), Wf, D


def main():
    man = json.load(open(MAN))
    furn = json.load(open(FURN))
    made = []
    for base, (al, en, gh, es) in ITEMS.items():
        a = crop(*al)
        e = crop(*en)
        k = gh / float(a.height)
        line = max(1, int(round(1.0 / k)))
        ls, lm, r0, r1 = LID[base]
        im, wf, dd = make45(a, e, es, line, lid_tex(crop(*ls), lm, r0, r1))
        im = im.crop(nbkey.bbox(im))
        out = nbkey.shrink(im, (max(1, round(im.width * k)), max(1, round(im.height * k))))
        # слід на підлозі (паралелограм) відносно низу-центру спрайта: край до кімнати й край біля стіни
        hw = out.width / 2.0
        wfg, dg = wf * out.width / float(im.width), dd * out.width / float(im.width)
        foot = [[round(hw - dg - wfg, 1), round(-wfg, 1)], [round(hw - wfg, 1), round(-wfg, 1)], [round(hw, 1), 0.0], [round(hw - dg, 1), 0.0]]
        nm = "f_%s_d45" % base
        out.save(os.path.join(OUT, nm + ".png"))
        man[nm] = {"size": [out.width, out.height], "anchor": [out.width // 2, out.height - 1], "kind": "furniture", "src": "author_furniture_45"}
        old = furn.get("f_" + base, furn.get("f_%s_f" % base, {}))
        furn[nm] = {"act": old.get("act", "store"), "w": out.width, "h": out.height, "base": base, "angled": True, "d45": True, "dside": 0,
                    "dz": 4, "foot": foot}
        made.append(base)
    # старі «косі» спрайти Gemini (~15°) більше не ставляться під стіни, якщо є версія 45°
    for base in ITEMS:
        if "f_" + base in furn:
            furn["f_" + base]["skew15"] = True
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    json.dump(furn, open(FURN, "w"), ensure_ascii=False, indent=1)
    print("45° made", len(made))


if __name__ == "__main__":
    main()
