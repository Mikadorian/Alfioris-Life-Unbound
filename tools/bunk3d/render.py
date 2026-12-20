import numpy as np, cv2, math
from PIL import Image
P = "/home/claude/parts/"
SC = 2688 / 2576.0
def load(n):
    im = np.array(Image.open(P + n + ".jpg").convert("RGB"))
    return im
def crop(im, x0, y0, x1, y1):
    x0, y0, x1, y1 = [int(round(v * SC)) for v in (x0, y0, x1, y1)]
    return im[y0:y1, x0:x1].copy()
def keyed(t):
    r, g, b = [t[..., i].astype(int) for i in range(3)]
    a = np.where((g > r + 50) & (g > b + 50), 0, 255).astype(np.uint8)
    t = t.copy(); m = (g > np.maximum(r, b) + 8) & (a > 0)
    t[..., 1] = np.where(m, np.maximum(r, b), t[..., 1])
    return np.dstack([t, a])
def rgba(t):
    return np.dstack([t, np.full(t.shape[:2], 255, np.uint8)]) if t.shape[2] == 3 else t
def solid(c, n=8): return np.dstack([np.full((n, n, 3), c, np.uint8), np.full((n, n), 255, np.uint8)])

class Scene:
    def __init__(s): s.faces = []
    def quad(s, o, u, v, tex, shade=1.0, cen=None):
        s.faces.append((np.array(o, float), np.array(u, float), np.array(v, float), tex, shade, None if cen is None else np.array(cen, float)))
    def box(s, x0, y0, z0, x1, y1, z1, top, sx, sy, shade=(1, 1, 1)):
        """sx: texture for faces ±y (along x), sy: for faces ±x (along y). u runs along the horizontal axis, v down the z axis."""
        dx, dy, dz = x1 - x0, y1 - y0, z1 - z0
        c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        s.quad((x0, y0, z1), (dx, 0, 0), (0, dy, 0), top, 1.0, c)
        s.quad((x0, y0, z1), (dx, 0, 0), (0, 0, -dz), sx, 1.0, c)
        s.quad((x0, y1, z1), (dx, 0, 0), (0, 0, -dz), sx, 1.0, c)
        s.quad((x0, y0, z1), (0, dy, 0), (0, 0, -dz), sy, 1.0, c)
        s.quad((x1, y0, z1), (0, dy, 0), (0, 0, -dz), sy, 1.0, c)
    def render(s, yaw, pitch=30, scale=3.0, pad=20, cen=None):
        th, p = math.radians(yaw), math.radians(pitch)
        c, sn = math.cos(th), math.sin(th)
        def proj(pt):
            x, y, z = pt; xr = x * c - y * sn; yr = x * sn + y * c
            return np.array([xr, z * math.cos(p) + yr * math.sin(p)]), yr * math.cos(p) - z * math.sin(p)
        def rot(v): x, y, z = v; return np.array([x * c - y * sn, x * sn + y * c, z])
        cam = np.array([0, -math.cos(p), math.sin(p)])
        items = []
        allpts = []
        # object centre for facing test
        for o, u, v, tex, sh, cn in s.faces:
            n = np.cross(u, v); n = n / (np.linalg.norm(n) + 1e-9)
            ctr = o + (u + v) / 2
            if cn is not None:
                if np.dot(n, ctr - cn) < 0: n = -n
                nr = rot(n)
                if np.dot(nr, cam) <= 0.02: continue
            else:
                nr = rot(n)
                if np.dot(nr, cam) < 0: nr = -nr
            P4 = [o, o + u, o + u + v, o + v]
            pr = [proj(q) for q in P4]
            d = sum(q[1] for q in pr) / 4
            items.append((d, pr, tex, nr, sh)); allpts += [q[0] for q in pr]
        allpts = np.array(allpts)
        mn, mx = allpts.min(0), allpts.max(0)
        W, H = int((mx[0] - mn[0]) * scale + 2 * pad), int((mx[1] - mn[1]) * scale + 2 * pad)
        out = np.zeros((H, W, 4), np.float32)
        def tos(q): return np.array([(q[0] - mn[0]) * scale + pad, (mx[1] - q[1]) * scale + pad], np.float32)
        s.last = (mn, mx, pad, scale, proj, tos)
        zb = np.full((H, W), 1e9, np.float32)
        gy, gx = np.mgrid[0:H, 0:W].astype(np.float32)
        for d, pr, tex, nr, sh in items:
            tex = rgba(tex); th_, tw_ = tex.shape[:2]
            src = np.float32([[0, 0], [tw_, 0], [tw_, th_]])
            sp = [tos(q[0]) for q in pr]
            dst = np.float32(sp[:3])
            M = cv2.getAffineTransform(src, dst)
            w = cv2.warpAffine(tex.astype(np.float32), M, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
            msk = np.zeros((H, W), np.float32); cv2.fillConvexPoly(msk, np.int32(np.round(sp)), 1.0)
            # depth plane d = a*x + b*y + c through three vertices
            A = np.array([[sp[k][0], sp[k][1], 1.0] for k in range(3)], np.float64)
            dv = np.array([pr[k][1] for k in range(3)], np.float64)
            try: a_, b_, c_ = np.linalg.solve(A, dv)
            except Exception: continue
            dep = (a_ * gx + b_ * gy + c_).astype(np.float32)
            L = np.array([-0.4, -0.5, 0.75]); L = L / np.linalg.norm(L)
            light = 0.62 + 0.38 * max(0.0, float(np.dot(nr, L)))
            w[..., :3] *= light * sh
            a = (w[..., 3:4] / 255.0)
            vis = (msk > 0) & (w[..., 3] > 128) & (dep < zb + 0.02)
            zb = np.where(vis, dep, zb)
            vv = vis[..., None]
            out[..., :3] = np.where(vv, w[..., :3], out[..., :3])
            out[..., 3:4] = np.where(vv, 255, out[..., 3:4])
        return np.clip(out, 0, 255).astype(np.uint8)
