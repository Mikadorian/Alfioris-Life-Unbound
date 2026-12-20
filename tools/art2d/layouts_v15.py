"""Інтер'єри v1.3: логічна розстановка меблів.
python3 tools/art2d/layouts_v15.py && python3 tools/art2d/interiors_v8.py
Правила (побажання автора):
- біля задньої стіни — рівні (передні) меблі *_f; не перед дверима, каміном, сходами; під вікнами лише низькі;
- біля лівої скошеної стіни — косі меблі лицем управо (старий аркуш, віддзеркалений), біля правої — лицем уліво;
- посередині — столи зі стільцями, повернутими до столу;
- декор на задній стіні — лише у вільних місцях між дверима/вікнами/каміном.
Скрипт перевіряє: предмет у межах дозволених ділянок, предмети не налізають один на одного й на стовпи.
Координати — у кадрі 1288×724 (як shells.json)."""
import json, os, sys
from shapely.geometry import Polygon, box as sbox
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FU = json.load(open(os.path.join(ROOT, "data", "world2d", "furniture.json")))
OLD = json.load(open(os.path.join(ROOT, "data", "world2d", "house_layouts.json")))
K = 0.86

# Розмітка оболонок: лінія задньої стіни, заборонені ділянки (двері, камін, сходи), вікна (лише низьке),
# стовпи галереї (x0, x1, y), скошені стіни ((x,y) біля задньої стіни, (x,y) спереду).
VIS = {k: v.get("wall_vis", {}) for k, v in json.load(open(os.path.join(ROOT, "data", "world2d", "shells.json"))).items() if not k.startswith("_")}
_SH = json.load(open(os.path.join(ROOT, "data", "world2d", "shells.json")))
GAL = {k: {"y": v["walk1"][0][1], "x": (v["walk1"][0][0], v["walk1"][1][0]), "no": v.get("gallery_no", [])} for k, v in _SH.items() if not k.startswith("_")}
SHELL = {
    "a": {"back": 470, "x": (330, 1000), "no": [(395, 530), (735, 815)], "win": [], "posts": [(324, 346, 536), (632, 656, 536), (884, 909, 536)],
          "R": ((1000, 470), (1165, 640)), "L": None},
    "b": {"back": 465, "x": (250, 1040), "no": [(355, 455), (563, 727), (826, 950)], "win": [], "posts": [(511, 534, 502), (751, 774, 502), (218, 246, 607), (1043, 1071, 607)],
          "R": ((1040, 465), (1200, 645)), "L": ((250, 465), (95, 645))},
    "c": {"back": 465, "x": (215, 935), "no": [(346, 510), (715, 805)], "win": [(595, 645), (890, 920)], "posts": [(519, 543, 527), (867, 891, 527), (288, 313, 614)],
          "R": None, "L": ((215, 465), (160, 640))},
    "d": {"back": 476, "x": (340, 1040), "no": [(520, 610), (840, 975)], "win": [(375, 435), (660, 720)], "posts": [(452, 481, 538), (809, 835, 538)],
          "R": ((1040, 476), (1195, 650)), "L": None},
    "e": {"back": 468, "x": (300, 1010), "no": [(350, 455), (600, 670), (800, 855), (880, 985)], "win": [], "posts": [(513, 537, 499), (750, 774, 499), (1008, 1034, 582)],
          "R": ((1010, 468), (1175, 630)), "L": None},
}
LOW = 42      # найвища дозволена висота (у пікселях гри) під вікном


def fw(name):
    return FU["f_" + name]["w"] / K


def fh(name):
    return FU["f_" + name]["h"] / K


class Room:
    def __init__(self, role, shell):
        self.role, self.s, self.k = role, SHELL[shell], shell
        self.rows, self.boxes, self.err, self.grows = [], [], [], []
        for x0, x1, y in self.s["posts"]:
            self.boxes.append(("post", sbox(x0, y - 10, x1, y + 2)))

    def _place(self, name, x, y, opts=(), floor=True, depth=None):
        if "f_" + name not in FU:
            self.err.append("no sprite " + name); return
        w = fw(name)
        if floor:
            fm = FU["f_" + name]
            if fm.get("foot"):
                sg = -1 if "flip" in opts else 1
                geo = Polygon([(x + sg * q[0] / K, y + q[1] / K) for q in fm["foot"]])
            else:
                d = depth if depth is not None else min(18, fh(name) * 0.35)
                geo = sbox(x - w * 0.45, y - d, x + w * 0.45, y + 1)
            for b in self.boxes:
                if geo.intersection(b[1]).area > 1.0:
                    self.err.append("%s overlaps %s" % (name, b[0]))
            self.boxes.append((name, geo))
        self.rows.append([name, int(round(x)), int(round(y))] + list(opts))

    def back(self, name, x, opts=()):
        """Рівний предмет під задньою стіною (центр x)."""
        w = fw(name); h = fh(name)
        x0, x1 = x - w / 2, x + w / 2
        if x0 < self.s["x"][0] - 2 or x1 > self.s["x"][1] + 2:
            self.err.append("%s outside back wall" % name)
        for a, b in self.s["no"]:
            if x0 < b and x1 > a:
                self.err.append("%s blocks door/hearth at %d-%d" % (name, a, b))
        for a, b in self.s["win"]:
            if x0 < b and x1 > a and FU["f_" + name]["h"] > LOW:
                self.err.append("%s too tall under window %d-%d" % (name, a, b))
        for a, b, py in self.s["posts"]:
            if py < self.s["back"] + 90 and x0 < b and x1 > a:
                self.err.append("%s hidden behind post %d-%d" % (name, a, b))
        # низ предмета так, щоб задній край торкався лінії задньої стіни
        self._place(name, x, self.s["back"] + FU["f_" + name].get("dz", 8) / K, opts)

    def wall(self, name, x, y=438):
        """Декор на задній стіні."""
        w = fw(name)
        for a, b in self.s["no"] + self.s["win"]:
            if x - w / 2 < b and x + w / 2 > a:
                self.err.append("%s on wall over door/window/hearth %d-%d" % (name, a, b))
        for a, b, py in self.s["posts"]:
            if py < self.s["back"] + 90 and x - w / 2 < b and x + w / 2 > a:
                self.err.append("%s on wall behind post %d-%d" % (name, a, b))
        self._place(name, x, y, ("wall",), floor=False)

    def side(self, side, name, t, opts=()):
        if "f_%s_d45" % name in FU:
            name = name + "_d45"        # під скошеною стіною — меблі під 45°, як сама стіна
        return self._side(side, name, t, opts)

    def side_seq(self, side, names, start=26, gap=4, opts_first=()):
        """Кілька предметів під скошеною стіною один за одним, від заднього кута вперед."""
        seg = VIS[self.k].get(side) or self.s[side]
        cur = seg[0][1] + start
        for i, n in enumerate(names):
            if "f_%s_d45" % n in FU:
                n = n + "_d45"
            wf = -FU["f_" + n]["foot"][0][1] / K if FU["f_" + n].get("foot") else 20
            y = cur + wf
            (x0, y0), (x1, y1) = seg
            self._side(side, n, (y - 14 - y0) / float(y1 - y0), opts_first if i == 0 else ())
            cur = y + gap

    def _side(self, side, name, t, opts=()):
        """Косий предмет щільно під скошеною стіною: t — 0 біля задньої стіни, 1 спереду.
        Задній кут предмета (край спрайта, на dside вище за його низ) стає на лінію стіни по малюнку (wall_vis)."""
        seg = VIS[self.k].get(side) or self.s[side]
        if seg is None:
            self.err.append("no %s wall in shell %s" % (side, self.k)); return
        (x0, y0), (x1, y1) = seg
        y = y0 + (y1 - y0) * t + 14
        ds = FU["f_" + name].get("dside", 10) / K
        wx = x0 + (y - ds - y0) * (x1 - x0) / float(y1 - y0)
        w = fw(name)
        if side == "R":
            self._place(name, wx - w / 2, y, tuple(opts))           # старі косі спрайти дивляться вліво
        else:
            self._place(name, wx + w / 2, y, tuple(opts) + ("flip",))

    def side_wall(self, side, name, t, lift=70):
        """Декор на скошеній стіні (картина, бра)."""
        seg = self.s[side]
        (x0, y0), (x1, y1) = seg
        y = y0 + (y1 - y0) * t
        wx = x0 + (y - y0) * (x1 - x0) / float(y1 - y0)
        self._place(name, wx + (16 if side == "R" else -16), y - lift, ("wall",), floor=False)

    def gal(self, name, x, opts=()):
        """Предмет на галереї (другий поверх) під її задньою стіною."""
        g = GAL[self.k]
        w = fw(name)
        if x - w / 2 < g["x"][0] or x + w / 2 > g["x"][1]:
            self.err.append("%s outside gallery" % name)
        for a, b in g["no"]:
            if x - w / 2 < b and x + w / 2 > a and FU["f_" + name]["h"] > 52:
                self.err.append("%s covers a gallery window %d-%d" % (name, a, b))
        y = g["y"] + FU["f_" + name].get("dz", 6) / K
        if y - g["y"] > 14:
            self.err.append("%s too deep for the gallery" % name)
        self.grows.append([name, int(round(x)), int(round(y))] + list(opts))

    def galwall(self, name, x, y_up=44):
        g = GAL[self.k]
        w = fw(name)
        for a, b in g["no"]:
            if x - w / 2 < b and x + w / 2 > a:
                self.err.append("%s on gallery wall over window %d-%d" % (name, a, b))
        self.grows.append([name, int(round(x)), int(round(g["y"] - y_up)), "wall"])

    def mid(self, name, x, y, opts=()):
        self._place(name, x, y, opts)

    def rug(self, name, x, y):
        self._place(name, x, y, ("rug",), floor=False)

    def table_set(self, table, x, y, chairs=("l", "r", "up"), chair="chair"):
        """Стіл посередині й стільці навколо нього обличчям до столу."""
        w = fw(table)
        self.mid(table, x, y)
        if "l" in chairs:
            self.mid(chair + "_r", x - w / 2 - fw(chair + "_r") / 2 + 2, y + 2, ())      # ліворуч від столу, дивиться вправо
        if "r" in chairs:
            self.mid(chair + "_l", x + w / 2 + fw(chair + "_l") / 2 - 2, y + 2, ())
        if "up" in chairs:
            self.mid(chair + "_up", x, y + 26)
        if "down" in chairs:
            self.mid(chair + "_f", x, y - 18)


R = {}

def home():
    r = Room("home", "d")
    r.back("candelabra_f", 500)
    r.wall("mirror_f", 636, 446)
    r.back("chest_iron_f", 690, ("main",))
    r.back("workbench_f", 758)
    r.wall("painting_f", 762, 405)
    r.mid("log_pile", 880, 566)
    r.side_seq("R", ["grandfather_clock", "bed_quilt"])
    r.side_wall("R", "sconce_wr", 0.52, 78)
    r.rug("rug_round", 640, 604)
    r.table_set("table_round_f", 640, 566)
    r.mid("desk_f", 400, 560)
    r.mid("chair_up", 400, 588)
    r.mid("bookshelf", 1000, 610, ("skip",))
    r.mid("armchair_cream_l", 960, 552)
    r.mid("plant", 362, 630)
    return r

def tailor():
    r = Room("tailor", "d")
    r.back("candelabra_f", 500)
    r.back("mirror_stand_f", 635)
    r.back("trunk_f", 690, ("main",))
    r.back("dresser_f", 760)
    r.wall("curtains_f", 762, 420)
    r.back("bookshelf_f", 1008)
    r.side_seq("R", ["wardrobe_white", "bed_red"], start=30)
    r.side_wall("R", "painting_wr", 0.45, 78)
    r.mid("spinning_wheel", 430, 560)
    r.mid("folding_screen_f", 380, 610)
    r.rug("rug_persian_f", 650, 600)
    r.table_set("table_long_f", 650, 566, ("l", "r"))
    r.mid("armchair_cream_l", 990, 560)
    r.mid("coat_rack", 520, 640)
    return r

def bakery():
    r = Room("bakery", "c")
    r.back("kitchen_counter_f", 280)
    r.wall("wall_lantern_f", 569, 425)
    r.back("flour_sacks_f", 620)
    r.back("hutch_f", 680)
    r.back("barrel_f", 836)
    r.side("L", "bed_simple", 0.30)
    r.side("L", "chest_strong", 0.80, ("main",))
    r.mid("stove_f", 440, 545)
    r.table_set("table_long_f", 640, 580, ("l", "r", "up"))
    r.mid("crates_f", 870, 585)
    r.mid("wine_barrel_f", 900, 620)
    return r

def smith():
    r = Room("smith", "c")
    r.back("workbench_f", 280)
    r.wall("wall_lantern_f", 569, 425)
    r.back("weapon_rack", 680)
    r.back("sword_rack_f", 836)
    r.side("L", "bed_simple", 0.30)
    r.side("L", "chest_strong", 0.80, ("main",))
    r.mid("anvil_stump_f", 640, 560)
    r.mid("stool_f", 690, 590)
    r.mid("log_pile", 440, 545)
    r.mid("brazier", 760, 560)
    r.mid("barrel_f", 918, 522)
    r.mid("crates_f", 860, 600)
    return r

def miner():
    r = Room("miner", "c")
    r.back("workbench_f", 280)
    r.wall("wall_lantern_f", 569, 425)
    r.back("crates_f", 680)
    r.back("barrel_f", 836)
    r.side("L", "bed_simple", 0.30)
    r.side("L", "chest_iron", 0.80, ("main",))
    r.mid("log_pile", 440, 545)
    r.table_set("table_round_f", 650, 580, ("l", "r"))
    r.mid("trunk_f", 860, 610)
    r.mid("oil_lamp_f", 760, 545)
    return r

def livia():
    r = Room("livia", "a")
    r.back("plant", 370)
    r.back("kitchen_counter_f", 575)
    r.back("hutch_f", 690)
    r.back("chest_iron_f", 850, ("main",))
    r.back("dresser_f", 950)
    r.wall("painting_f", 950, 412)
    r.side_seq("R", ["wardrobe", "bed_green"], start=28)
    r.side_wall("R", "sconce_wr", 0.45, 78)
    r.rug("rug_small", 520, 610)
    r.table_set("table_long_f", 700, 580, ("l", "r", "up"))
    r.mid("barrel_f", 360, 520)
    r.mid("fern", 560, 625)
    return r

def fisher():
    r = Room("fisher", "a")
    r.back("crates_f", 575)
    r.wall("wall_lantern_f", 575, 415)
    r.back("trunk_f", 690)
    r.back("chest_iron_f", 850, ("main",))
    r.back("barrel_f", 955)
    r.side_seq("R", ["bed_simple"], start=34)
    r.mid("hammock_f", 850, 610)
    r.table_set("table_round_f", 700, 575, ("l", "r"))
    r.mid("barrel_f", 360, 520)
    r.rug("rug_small", 520, 610)
    r.mid("laundry", 360, 615)
    return r

def trader():
    r = Room("trader_home", "b")
    r.back("display_case_f", 300)
    r.back("bookshelf_f", 483)
    r.back("china_cabinet_f", 995)
    r.side("L", "bed_red", 0.62)
    r.side("R", "chest_gold", 0.45, ("main",))
    r.side_wall("L", "banner_lion_wl", 0.30, 78)
    r.side_wall("R", "painting_wr", 0.20, 78)
    r.mid("wine_barrel_f", 330, 540)
    r.mid("kitchen_counter_f", 430, 600)
    r.rug("rug_persian_f", 880, 610)
    r.table_set("table_feast_f", 880, 575, ("l", "r", "up"), chair="chair")
    r.mid("candelabra_f", 1010, 612)
    return r

def alchemist():
    r = Room("alchemist", "e")
    r.back("bookshelf_f", 484)
    r.back("chest_iron_f", 568, ("main",))
    r.back("bookshelf_tall_f", 710)
    r.side("R", "bed_canopy", 0.55)
    r.side_wall("R", "sconce_wr", 0.25, 78)
    r.mid("desk_scroll_f", 600, 575)
    r.mid("chair_up", 600, 603)
    r.mid("secretary_f", 380, 560)
    r.mid("plant_stand", 900, 560)
    r.mid("fern", 330, 610)
    r.rug("rug_persian_f", 760, 610)
    r.mid("armchair_cream_l", 960, 600)
    r.mid("map_easel", 470, 610)
    return r

def hunter():
    r = Room("hunter", "e")
    r.back("sword_rack_f", 484)
    r.back("weapon_rack", 568)
    r.back("chest_iron_f", 710, ("main",))
    r.side("R", "bed_simple", 0.55)
    r.side_wall("R", "banner_wr", 0.25, 78)
    r.rug("bear_rug_f", 640, 585)
    r.mid("armchair_cream_l", 720, 560)
    r.mid("log_pile", 900, 520)
    r.mid("crates_f", 350, 540)
    r.table_set("table_round_f", 470, 590, ("l", "r"))
    r.mid("keg", 860, 600)
    return r

def far_e():
    r = Room("far_e", "e")
    r.back("bookshelf_f", 484)
    r.back("chest_iron_f", 568, ("main",))
    r.back("wardrobe_f", 710)
    r.side("R", "bed_simple", 0.55)
    r.side_wall("R", "painting_wr", 0.25, 78)
    r.rug("rug_round", 640, 610)
    r.table_set("table_round_f", 640, 572)
    r.mid("barrel_f", 900, 540)
    return r

def far_a():
    r = Room("far_a", "a")
    r.back("wardrobe_f", 580)
    r.back("bookshelf_f", 850)
    r.back("chest_iron_f", 955, ("main",))
    r.side_seq("R", ["bed_simple"], start=34)
    r.rug("rug_small", 520, 610)
    r.table_set("table_round_f", 700, 575, ("l", "r"))
    r.mid("barrel_f", 360, 520)
    r.mid("candelabra_f", 460, 600)
    return r

def far_d():
    r = Room("far_d", "d")
    r.back("candelabra_f", 500)
    r.back("chest_iron_f", 690, ("main",))
    r.back("wardrobe_f", 760)
    r.side("R", "dresser", 0.2)
    r.side("R", "bed_quilt", 0.66)
    r.rug("rug_round", 640, 604)
    r.table_set("table_round_f", 640, 566)
    r.mid("plant", 362, 630)
    return r


# Галерея (другий поверх): уздовж її задньої стіни, між вікнами й комином, низькі й неглибокі меблі.
GALLERY = {
    "d": [("bookshelf_f", 470), ("chest_iron_f", 545), ("plant", 700), ("dresser_f", 765), ("barrel_f", 968), ("crates_f", 1022)],
    "home": [("bookshelf_f", 470), ("chest_iron_f", 545), ("plant", 700), ("wardrobe_f", 765), ("barrel_f", 968), ("crates_f", 1022)],
    "a": [("chest_iron_f", 540), ("bookshelf_f", 650), ("plant", 712), ("crates_f", 850), ("barrel_f", 985), ("dresser_f", 1040)],
    "e": [("plant", 465), ("chest_iron_f", 560), ("bookshelf_f", 705), ("crates_f", 775)],
    "c": [("barrel_f", 480), ("chest_iron_f", 535), ("plant", 672), ("crates_f", 840)],
    "b": [("bookshelf_f", 405), ("chest_gold_f", 555), ("plant", 730), ("crates_f", 880)],
}


def main():
    out = {"_note": "Меблі в будинках: [спрайт без f_, x, y(низ), опції]. Опції: flip, wall (на стіні), rug, main (головна скриня). "
                    "v1.3: розстановку генерує tools/art2d/layouts_v15.py — рівні меблі під задньою стіною, косі під скошеними, без дверей і вікон.",
           "shell_for_role": OLD["shell_for_role"]}
    errs = 0
    for fn in (home, tailor, bakery, smith, miner, livia, fisher, trader, alchemist, hunter, far_e, far_a, far_d):
        r = fn()
        for name, x in GALLERY.get(r.role, GALLERY[r.k]):
            r.gal(name, x)
        for e in r.err:
            print(r.role, e); errs += 1
        out[r.role] = r.rows
        if r.grows:
            out[r.role + "@1"] = r.grows
    json.dump(out, open(os.path.join(ROOT, "data", "world2d", "house_layouts.json"), "w"), ensure_ascii=False, indent=1)
    print("layouts ok" if errs == 0 else "errors: %d" % errs)
    return errs


if __name__ == "__main__":
    sys.exit(1 if main() else 0)
