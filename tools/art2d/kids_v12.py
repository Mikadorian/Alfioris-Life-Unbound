"""Діти села (v1.2): аркуш автора з 6 дітьми (по 1 кадру на напрямок) і немовлям, що повзає.
python3 tools/art2d/kids_v12.py
На аркуші в кожної дитини лише кадр спокою, тож «хода» — це підстрибування на 1 px (кадри 2-5).
Вихід: assets/art2d/sprites/char_kid_<n>.png/.json (5×4, як у дорослих NPC), char_baby_crawl.png/.json."""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import nbkey
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")
MAN = os.path.join(ROOT, "assets", "art2d", "sprites.json")
SHEET = Image.open("/home/claude/furnwork/kids_keyed.png")
BOX = json.load(open("/home/claude/furnwork/kids_boxes.json"))
FW, FH, AX, AY = 40, 66, 20, 63
DIRS = ["down", "left", "right", "up"]
SRC_COL = {"down": 0, "up": 1, "left": 2, "right": 3}


def crop(i, k):
    x, y, w, h = BOX[i]
    c = SHEET.crop((x, y, x + w, y + h))
    c = c.crop(nbkey.bbox(c))
    return nbkey.shrink(c, (max(1, round(c.width * k)), max(1, round(c.height * k))))


def meta(note, walk_fps=8):
    return {"_note": note, "directions": DIRS, "hframes": 5, "vframes": 4,
            "animations": {"idle": {"block": 0, "start": 0, "frames": 1, "fps": 4, "loop": True},
                           "walk": {"block": 0, "start": 1, "frames": 4, "fps": walk_fps, "loop": True}},
            "anchor": [AX, AY]}


def main():
    man = json.load(open(MAN))
    k = 40.0 / 115.0
    for n in range(6):
        sheet = Image.new("RGBA", (FW * 5, FH * 4))
        for r, d in enumerate(DIRS):
            fr = crop(8 + n * 4 + SRC_COL[d], k)
            for c, (dx, dy) in enumerate([(0, 0), (0, -1), (0, 0), (0, -1), (0, 0)]):
                sheet.alpha_composite(fr, (c * FW + AX - fr.width // 2 + dx, r * FH + AY - fr.height + 1 + dy))
        nm = "char_kid_%d" % n
        sheet.save(os.path.join(OUT, nm + ".png"))
        json.dump(meta("Дитина з аркуша автора: 1 кадр на напрямок, хода = підстрибування."), open(os.path.join(OUT, nm + ".json"), "w"), ensure_ascii=False, indent=1)
        man[nm] = {"size": [FW * 5, FH * 4], "anchor": [AX, AY], "kind": "character", "src": "author_kids_sheet"}
    # немовля, що повзає: кадри 36-39 дивляться вправо; уліво — дзеркально; вгору/вниз — ті самі бокові
    kb = 24.0 / 100.0
    right = [crop(i, kb) for i in (36, 37, 38, 39)]
    sheet = Image.new("RGBA", (FW * 5, FH * 4))
    for r, d in enumerate(DIRS):
        frs = right if d in ("right", "down") else [f.transpose(Image.FLIP_LEFT_RIGHT) for f in right]
        for c in range(5):
            fr = frs[0] if c == 0 else frs[c - 1]
            sheet.alpha_composite(fr, (c * FW + AX - fr.width // 2, r * FH + AY - fr.height + 1))
    sheet.save(os.path.join(OUT, "char_baby_crawl.png"))
    json.dump(meta("Немовля, що повзає (аркуш автора).", 6), open(os.path.join(OUT, "char_baby_crawl.json"), "w"), ensure_ascii=False, indent=1)
    man["char_baby_crawl"] = {"size": [FW * 5, FH * 4], "anchor": [AX, AY], "kind": "character", "src": "author_kids_sheet"}
    json.dump(man, open(MAN, "w"), ensure_ascii=False, indent=1, sort_keys=True)
    print("kids ok")


if __name__ == "__main__":
    main()
