"""Інтер'єри v1.2: доповнює house_layouts.json новими меблями з видами збоку/ззаду.
Предмети біля бічних стін ставляться по скошеній лінії підлоги оболонки (shells.json walk0).
python3 tools/art2d/layouts_v12.py && python3 tools/art2d/interiors_v8.py"""
import json, os, copy
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SH = json.load(open(os.path.join(ROOT, "data", "world2d", "shells.json")))
FU = json.load(open(os.path.join(ROOT, "data", "world2d", "furniture.json")))
BASE = json.load(open("/home/claude/furnwork/house_layouts_backup.json"))
# скошені бічні стіни кожної оболонки: (x0,y0)->(x1,y1) уздовж підлоги
DIAG = {"a": {"R": ((1000, 470), (1165, 640))},
        "b": {"L": ((250, 465), (95, 645)), "R": ((1040, 465), (1200, 645))},
        "c": {"L": ((215, 465), (160, 640))},
        "d": {"R": ((1040, 476), (1195, 650))},
        "e": {"R": ((1010, 468), (1175, 630))}}

def wall_x(shell, side, y):
    (x0, y0), (x1, y1) = DIAG[shell][side]
    return x0 + (y - y0) * (x1 - x0) / float(y1 - y0)

def at_wall(shell, side, y, sprite, pad=6, opts=()):
    """Предмет на підлозі впритул до бічної стіни."""
    w = FU["f_" + sprite]["w"] / 0.86
    x = wall_x(shell, side, y)
    x = x - w / 2 - pad if side == "R" else x + w / 2 + pad
    return [sprite, int(x), int(y)] + list(opts)

def on_wall(shell, side, y, sprite, lift=60):
    """Декор на бічній стіні: низ предмета на висоті lift над підлогою біля стіни."""
    x = wall_x(shell, side, y)
    x = x + 14 if side == "R" else x - 14
    return [sprite, int(x), int(y - lift), "wall"]

def swap(rows, old, new):
    out = []
    for r in rows:
        if r[:len(old)] == old:
            out.append(new)
        else:
            out.append(r)
    return out

L = copy.deepcopy(BASE)
s = L["shell_for_role"]
# ---- дім героя (d): стільці обличчям до столу, бічна стіна, декор
h = L["home"]
h = swap(h, ["chair", 598, 570], ["chair_r", 598, 570])
h = swap(h, ["chair", 682, 570, "flip"], ["chair_l", 682, 570])
h = swap(h, ["workbench", 900, 640], ["workbench", 860, 628])
h += [["chair_up", 640, 600], on_wall("d", "R", 520, "painting_wr", 70), on_wall("d", "R", 600, "sconce_wr", 80),
      ["dish_cupboard", 470, 480], ["barrel_lying", 1000, 470, "skip"]]
L["home"] = h
# ---- кравчиня (d)
t = L["tailor"]
t += [at_wall("d", "R", 520, "wardrobe_side"), on_wall("d", "R", 600, "curtains_wr", 70), ["screen_side", 360, 540, "skip"],
      ["mirror_stand_side", 340, 560, "skip"]]
L["tailor"] = t
# ---- пекарня (c): ліва скошена стіна
b = L["bakery"]
b += [at_wall("c", "L", 520, "dish_cupboard_side"), ["prep_counter", 520, 490], ["keg", 1000, 560], ["crates_sacks", 860, 600],
      ["chair_up", 610, 620, "skip"]]
L["bakery"] = b
# ---- коваль (c)
m = L["smith"]
m += [at_wall("c", "L", 515, "weapon_rack_side"), ["weapon_rack", 540, 484], ["keg_side", 1040, 470, "skip"], ["chest_side", 1080, 600, "skip"]]
L["smith"] = m
# ---- рудокоп (c)
m = L["miner"]
m += [at_wall("c", "L", 520, "chest_side"), ["crates_stack", 880, 500], ["barrel_lying", 500, 600]]
L["miner"] = m
# ---- Лівія (a): права скошена стіна
v = L["livia"]
v += [at_wall("a", "R", 520, "dish_cupboard_side"), on_wall("a", "R", 600, "curtains_wr", 70), ["chair_up", 700, 616], ["crates_sacks", 470, 500]]
L["livia"] = v
# ---- рибалка (a)
f = L["fisher"]
f = swap(f, ["stool", 660, 576], ["chair_r", 655, 574])
f += [at_wall("a", "R", 520, "chest_side"), on_wall("a", "R", 590, "sconce_wr", 80), ["barrel_lying", 470, 600], ["chair_l", 745, 574]]
L["fisher"] = f
# ---- Горан (b): обидві скошені стіни
g = L["trader_home"]
g = swap(g, ["banner", 640, 420, "wall"], ["banner", 790, 420, "wall"])
g = swap(g, ["chair", 850, 566], ["chair_r", 845, 566])
g = swap(g, ["chair", 950, 566, "flip"], ["chair_l", 955, 566])
g += [at_wall("b", "R", 520, "cabinet_side"), at_wall("b", "L", 560, "bookshelf_side"), on_wall("b", "R", 600, "painting_wr", 70),
      on_wall("b", "L", 500, "banner_lion_wl", 80), ["throne_up", 900, 600], ["keg", 380, 470, "skip"]]
L["trader_home"] = g
# ---- алхімікиня (e)
a = L["alchemist"]
a += [at_wall("e", "R", 520, "bookshelf_side"), on_wall("e", "R", 560, "sconce_wr", 80), ["armchair_cream_l", 760, 600, "skip"],
      ["throne_l", 680, 560, "skip"]]
L["alchemist"] = a
# ---- мисливець (e)
u = L["hunter"]
u += [at_wall("e", "R", 520, "weapon_rack_side"), on_wall("e", "R", 590, "banner_wr", 80), ["chair_r", 590, 596], ["keg", 760, 476]]
L["hunter"] = u
# ---- дальні будинки
e = L["far_e"]
e = swap(e, ["chair", 600, 575], ["chair_r", 598, 575])
e = swap(e, ["chair", 680, 575, "flip"], ["chair_l", 682, 575])
e += [at_wall("e", "R", 520, "wardrobe_side"), on_wall("e", "R", 590, "painting_wr", 70), ["chair_up", 640, 606]]
L["far_e"] = e
fa = L["far_a"]
fa = swap(fa, ["chair", 660, 576], ["chair_r", 655, 576])
fa += [at_wall("a", "R", 520, "dish_cupboard_side"), on_wall("a", "R", 590, "curtains_wr", 70), ["chair_l", 745, 576]]
L["far_a"] = fa
fd = L["far_d"]
fd = swap(fd, ["chair", 598, 570], ["chair_r", 598, 570])
fd += [["chair_l", 682, 570], on_wall("d", "R", 520, "painting_wr", 70), ["chair_up", 640, 600], ["dish_cupboard", 560, 480]]
L["far_d"] = fd
L["_note"] = BASE["_note"] + " v1.2: f_*_side/_l/_r/_up — вигляди збоку/ззаду; *_wl/_wr — декор на лівій/правій бічній стіні (див. tools/art2d/layouts_v12.py)."
json.dump(L, open(os.path.join(ROOT, "data", "world2d", "house_layouts.json"), "w"), ensure_ascii=False, indent=1)
print("ok")
