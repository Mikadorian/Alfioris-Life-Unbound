# Допоміжне: полотно з суперсемплінгом (малюємо у 2×, зменшуємо з LANCZOS, твердий альфа-край)
import numpy as np
from PIL import Image, ImageDraw

S = 2

class Canvas:
    def __init__(self, w, h, ax, ay):
        self.w, self.h, self.ax, self.ay = w, h, ax, ay   # ax, ay — якір (точка на землі) у пікселях результату
        self.im = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    # координати відносно якоря, у пікселях результату
    def P(self, x, y):
        return ((self.ax + x) * S, (self.ay + y) * S)

    def poly(self, pts, fill, outline=None, width=1):
        self.d.polygon([self.P(*p) for p in pts], fill=fill, outline=outline)
        if outline and width > 1:
            self.d.line([self.P(*p) for p in pts + [pts[0]]], fill=outline, width=width * S)

    def rect(self, x0, y0, x1, y1, fill, outline=None, width=1):
        a, b = self.P(x0, y0); c, d = self.P(x1, y1)
        self.d.rectangle((min(a, c), min(b, d), max(a, c) - 1, max(b, d) - 1), fill=fill,
                         outline=outline, width=width * S if outline else 0)

    def ell(self, x0, y0, x1, y1, fill, outline=None, width=1):
        a, b = self.P(x0, y0); c, d = self.P(x1, y1)
        self.d.ellipse((min(a, c), min(b, d), max(a, c), max(b, d)), fill=fill, outline=outline,
                       width=width * S if outline else 0)

    def line(self, pts, fill, width=1):
        self.d.line([self.P(*p) for p in pts], fill=fill, width=max(1, int(width * S)))

    def result(self, hard=True):
        im = self.im.resize((self.w, self.h), Image.LANCZOS)
        if hard:
            a = np.array(im)
            al = a[..., 3]
            a[..., 3] = np.where(al > 110, 255, 0).astype(np.uint8)
            im = Image.fromarray(a)
        return im

def shade(c, k, add=0):
    return tuple(int(max(0, min(255, v * k + add))) for v in c[:3]) + ((c[3],) if len(c) > 3 else ())

def mix(a, b, t):
    return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
