import sys, numpy as np, cv2
from render import *
post, plank, mat, quilt, pil, lad = [load(n) for n in ("post", "plank", "mattress", "quilt", "pillow", "ladder")]
POST = rgba(crop(post, 262, 78, 385, 658)); CAP = solid((222, 160, 104))
PLANK = rgba(crop(plank, 52, 308, 592, 416)); PEND = solid((190, 120, 70))
MT0 = crop(mat, 1355, 255, 1865, 435); MT = cv2.resize(MT0, (510, 225), interpolation=cv2.INTER_LINEAR)
MS = crop(mat, 1350, 442, 1870, 495)
QT = crop(quilt, 128, 262, 515, 420); QS = crop(quilt, 120, 432, 520, 478)
PL = crop(pil, 100, 190, 545, 540)
LAD = keyed(crop(lad, 205, 66, 440, 668))
def bunk():
    s = Scene()
    L, W, H = 200, 90, 168
    for x in (0, L - 7):
        for y in (0, W - 7):
            s.box(x, y, 0, x + 7, y + 7, H, CAP, POST, POST)
    def level(z0, h, tz):
        for y in (0, W - 3):
            s.box(7, y, z0, L - 7, y + 3, z0 + h, PLANK, PLANK, PEND)
        for x in (7, L - 10):
            s.box(x, 7, z0, x + 3, W - 7, z0 + h, PEND, PEND, PLANK)
    level(14, 26, 0); level(98, 26, 0)
    # mattresses
    for z in (40, 124):
        s.box(9, 5, z, L - 9, W - 5, z + 14, MT, MS, MS)
    # quilts on both
    for z in (54, 138):
        s.box(9, 6, z, 130, W - 6, z + 3, QT, QS, QS)
    # pillows at head (far end, near the wall)
    for z in (54, 138):
        s.box(L - 52, 18, z, L - 12, W - 18, z + 8, PL, PL, PL)
    # guard rails upper bunk: back side long + both ends, front with gap
    s.box(7, W - 3, 138, L - 7, W, 164, PLANK, PLANK, PEND)
    s.box(62, 0, 138, L - 7, 3, 164, PLANK, PLANK, PEND)
    for x in (7, L - 10):
        s.box(x, 7, 138, x + 3, W - 7, 164, PEND, PEND, PLANK)
    # ladder at front, near +x end: plane tilted
    s.quad((14, -26, 0), (36, 0, 0), (0, 26, 142), LAD)
    return s
if __name__ == "__main__":
    yaw = float(sys.argv[1]); pitch = float(sys.argv[2]) if len(sys.argv) > 2 else 30
    out = bunk().render(yaw, pitch, scale=3)
    Image.fromarray(out).save(sys.argv[3] if len(sys.argv) > 3 else "/tmp/bunk_%d.png" % yaw)
