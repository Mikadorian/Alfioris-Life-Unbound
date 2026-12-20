"""Нові жителі: перефарбовані аркуші персонажів автора (одяг/волосся — зсув відтінку, шкіра без змін).
python3 tools/art2d/npc_variants.py"""
import json, os, colorsys
import numpy as np
from PIL import Image
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
S = os.path.join(ROOT, "assets", "art2d", "sprites")
# ім'я: (база, зсув відтінку, множник насиченості, множник яскравості)
# (база, зсув відтінку одягу, насиченість одягу, яскравість одягу, яскравість коричневого/волосся)
VARIANTS = {
    "npc_smith":     ("human_m", 0.00, 0.30, 0.70, 0.55),
    "npc_tailor":    ("human_f", 0.30, 1.00, 1.00, 0.55),
    "npc_fisher":    ("human_m", 0.28, 0.90, 1.00, 1.25),
    "npc_hunter":    ("npc_trader", 0.30, 0.75, 0.80, 0.85),
    "npc_alchemist": ("npc_farmer", 0.50, 0.70, 0.95, 0.60),
    "npc_miner":     ("npc_trader", 0.08, 0.35, 0.65, 0.70),
}

def skin_mask(h, s, v):
    return (h > 0.01) & (h < 0.11) & (s > 0.18) & (s < 0.62) & (v > 0.62)

def recolor(img, dh, ks, kv, kb=1.0):
    a = np.asarray(img).astype(np.float32) / 255.0
    rgb = a[..., :3]
    import matplotlib.colors as mc
    hsv = mc.rgb_to_hsv(rgb)
    h, s, v = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    skin = skin_mask(h, s, v) | (a[..., 3] == 0)
    brown = (~skin) & (h >= 0.0) & (h <= 0.13) & (s > 0.15)
    cloth = (~skin) & (~brown) & (s > 0.12)
    nh = np.where(cloth, np.mod(h + dh, 1.0), h)
    ns = np.where(cloth, np.clip(s * ks, 0, 1), s)
    nv = np.where(cloth, np.clip(v * kv, 0, 1), np.where(brown, np.clip(v * kb, 0, 1), v))
    out = a.copy()
    out[..., :3] = mc.hsv_to_rgb(np.stack([nh, ns, nv], -1))
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")

for name, (base, dh, ks, kv, kb) in VARIANTS.items():
    im = Image.open(os.path.join(S, "char_%s.png" % base)).convert("RGBA")
    recolor(im, dh, ks, kv, kb).save(os.path.join(S, "char_%s.png" % name))
    meta = json.load(open(os.path.join(S, "char_%s.json" % base)))
    meta.pop("sheets", None)
    for k in list(meta.get("animations", {}).keys()):
        if k not in ("idle", "walk"):
            meta["animations"].pop(k)
    meta["_note"] = "Перефарбований аркуш автора (%s)" % base
    json.dump(meta, open(os.path.join(S, "char_%s.json" % name), "w"), ensure_ascii=False, indent=1)
print("ok", len(VARIANTS))
