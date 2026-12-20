"""Поза «сидить» (обличчям до глядача і в інші боки) з кадру спокою аркуша ходи: тулуб опускається,
стегна стискаються в коліна, гомілки лишаються. python3 tools/art2d/sit_pose.py"""
import json, os
import numpy as np
from PIL import Image
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "art2d", "sprites")

def build(name):
    meta_p = os.path.join(OUT, "char_%s.json" % name)
    meta = json.load(open(meta_p))
    walk = Image.open(os.path.join(OUT, "char_%s.png" % name)).convert("RGBA")
    fw = walk.width // meta["hframes"]; fh = walk.height // meta["vframes"]
    out = Image.new("RGBA", (fw, fh * 4), (0, 0, 0, 0))
    for r in range(4):
        f = walk.crop((0, r * fh, fw, (r + 1) * fh))
        a = np.asarray(f)[..., 3] > 0
        ys = np.nonzero(a.any(1))[0]
        top, bot = ys.min(), ys.max()
        h = bot - top
        hip = top + int(h * 0.58)
        knee = top + int(h * 0.78)
        upper = f.crop((0, 0, fw, hip))
        thigh = f.crop((0, hip, fw, knee))
        shin = f.crop((0, knee, fw, bot + 1))
        drop = int(h * 0.14)
        th = max(2, thigh.height - drop)
        thigh = thigh.resize((fw, th), Image.NEAREST)
        y = bot + 1 - shin.height
        out.paste(shin, (0, r * fh + y), shin)
        out.paste(thigh, (0, r * fh + y - th), thigh)
        out.paste(upper, (0, r * fh + y - th - upper.height), upper)
    png = "char_%s_sit" % name
    out.save(os.path.join(OUT, png + ".png"))
    meta.setdefault("sheets", {})["sit"] = {"png": png, "hframes": 1, "vframes": 4, "anchor": meta["anchor"]}
    meta["animations"]["sit"] = {"sheet": "sit", "start": 0, "frames": 1, "fps": 1, "loop": True}
    json.dump(meta, open(meta_p, "w"), ensure_ascii=False, indent=1)

for n in ("human_f", "human_m"):
    build(n)
print("ok")
