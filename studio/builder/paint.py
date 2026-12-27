"""Turns the plotted shapes into ink, shading, relief, muscle id and 'worked' masks at any set of skin points (chart pose)."""

from charts import *
from muscles import MUSCLES, LINES, F, K, SD
from numba import njit, prange
import functools

CP = v
AW = b["w"][:, [i for i, x in enumerate(nm) if x.startswith(ARMB) and x.endswith(".L")]].sum(1)
LW = b["w"][:, [i for i, x in enumerate(nm) if x.startswith(LEGB) and x.endswith(".L")]].sum(1)


@functools.lru_cache(None)
def vmap(yaw):
    return view(b, CP, "all" if yaw in (0, 45, 90, 135, 180) else "all", yaw, -0.6, 0.6, -0.85, 0.95, 1000)


@functools.lru_cache(None)
def vmapT(yaw):  # torso only, so the arm never hides the ribs
    keep = AW < 0.30
    q = b["q"][keep[b["q"]].all(1)]
    C = camera(yaw)
    p = CP @ C.T
    P = np.stack([(p[:, 0] + 0.6) * 1000, (0.95 - p[:, 1]) * 1000, p[:, 2]], 1)
    return raster(P, tris(q), np.concatenate([N @ C.T, CP], 1), 1200, 1800)


@functools.lru_cache(None)
def fmap(w):
    return flat(w, 180, *((-4, 66) if w == "arm" else (18, -82)))


from scipy.ndimage import distance_transform_edt


@functools.lru_cache(None)
def near(k):
    Z = (fmap(k[1]) if k[0] == "f" else (vmapT(k[1]) if k[0] == "t" else vmap(k[1])))[0]
    return distance_transform_edt(Z < -1e8, return_distances=False, return_indices=True)


def lift(p):
    if p[0] in "wf":  # tendons on the back of the hand / top of the foot
        if p[0] == "w":
            a = J("wrist.L") + (J("finger3-1.L") - J("wrist.L")) * -0.05
            e = J(f"finger{p[1]}-1.L")
            a = a + (e - J("finger3-1.L")) * 0.30
            up = np.cross(J("finger3-1.L") - J("wrist.L"), J("finger2-1.L") - J("finger5-1.L"))
            up /= np.linalg.norm(up)
            up *= np.sign(up[0])
        else:
            a = J("foot.L") + np.array([(3 - p[1]) * -0.004, -0.01, 0.035])
            e = J(f"toe{p[1]}-1.L")
            up = np.array([0, 0.9, 0.45])
        q = a + (e - a) * p[2]
        c = CP - q
        up = up / np.linalg.norm(up)
        h = c @ up
        r = np.linalg.norm(c - h[:, None] * up, axis=1)
        ok = (r < 0.006) & (abs(h) < 0.05) & (N @ up > 0.2)
        return CP[np.nonzero(ok)[0][np.argmax(h[ok])]] if ok.any() else q
    if p[0] == "x":
        return CP[np.argmin(((CP * 100 - np.array(p[1:])) ** 2).sum(1))]
    if p[0] == "v":
        t = "t" if (p[1] in (45, 90, 135)) else "v"
        Z, O, I = (vmapT if t == "t" else vmap)(p[1])
        j, i = int((0.95 - p[3] / 100) * 1000), int((p[2] / 100 + 0.6) * 1000)
        idx = near((t, p[1]))
    else:
        w = "arm" if p[0] == "a" else "leg"
        Z, O, I = fmap(w)
        H, W = Z.shape
        t0, t1 = (-4, 66) if w == "arm" else (18, -82)
        i = int(((p[1] - 180) % 360) / 360 * W)
        j = int((p[2] - t0) / (t1 - t0) * H)
        idx = near(("f", w))
    j = np.clip(j, 0, Z.shape[0] - 1)
    i = np.clip(i, 0, Z.shape[1] - 1)
    jj, ii = idx[:, j, i]
    return O[jj, ii, 3:6]


from scipy.spatial import cKDTree

KT = cKDTree(CP)


def snap(P):
    d, i = KT.query(P, k=6)
    w = 1 / (d + 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    c = (CP[i] * w[..., None]).sum(1)
    n = (N[i] * w[..., None]).sum(1)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    return P - ((P - c) * n).sum(1, keepdims=True) * n


def spline(P, closed=True, step=0.002):
    P = np.asarray(P)
    n = len(P)
    out = []
    for i in range(n if closed else n - 1):
        g = (lambda k: P[k % n]) if closed else (lambda k: P[min(max(k, 0), n - 1)])
        p0, p1, p2, p3 = g(i - 1), g(i), g(i + 1), g(i + 2)
        t0 = 0
        t1 = t0 + max(np.linalg.norm(p1 - p0), 1e-6) ** 0.5
        t2 = t1 + max(np.linalg.norm(p2 - p1), 1e-6) ** 0.5
        t3 = t2 + max(np.linalg.norm(p3 - p2), 1e-6) ** 0.5
        k = max(2, int(np.linalg.norm(p2 - p1) / step))
        t = np.linspace(t1, t2, k, endpoint=False)[:, None]
        if t1 - t0 < 1e-2:
            t0 = t1 - (t2 - t1)
        if t3 - t2 < 1e-2:
            t3 = t2 + (t2 - t1)
        a1 = (t1 - t) / (t1 - t0) * p0 + (t - t0) / (t1 - t0) * p1
        a2 = (t2 - t) / (t2 - t1) * p1 + (t - t1) / (t2 - t1) * p2
        a3 = (t3 - t) / (t3 - t2) * p2 + (t - t2) / (t3 - t2) * p3
        b1 = (t2 - t) / (t2 - t0) * a1 + (t - t0) / (t2 - t0) * a2
        b2 = (t3 - t) / (t3 - t1) * a2 + (t - t1) / (t3 - t1) * a3
        out.append((t2 - t) / (t2 - t1) * b1 + (t - t1) / (t2 - t1) * b2)
    if not closed:
        out.append(P[-1:])
    return snap(np.concatenate(out))


def tochart(c, p):
    """2D position (cm) of 3D points in a muscle's own chart"""
    if c[0] == "v":
        C = camera(c[1], c[2])
        q = p @ C.T * 100
        return q[..., 0], q[..., 1]
    a, t, r = (arm if c[0] == "a" else leg)(p)
    return ((a - c[1] + 180) % 360 - 180) * (0.0785 if c[0] == "a" else 0.13), t


@njit(parallel=True, cache=True)
def field(P, C, G, cum):
    """signed distance (cm) to a closed curve on the skin, sign from the curve's inward direction G at the nearest point; plus arc position"""
    n = len(P)
    m = len(C)
    sd = np.empty(n, np.float32)
    ar = np.empty(n, np.float32)
    for k in prange(n):
        best = 1e9
        bs = 0.0
        bg = 1.0
        for i in range(m):
            j = i + 1 if i + 1 < m else 0
            dx = C[j, 0] - C[i, 0]
            dy = C[j, 1] - C[i, 1]
            dz = C[j, 2] - C[i, 2]
            ax = P[k, 0] - C[i, 0]
            ay = P[k, 1] - C[i, 1]
            az = P[k, 2] - C[i, 2]
            L = dx * dx + dy * dy + dz * dz + 1e-14
            t = min(1.0, max(0.0, (ax * dx + ay * dy + az * dz) / L))
            ex = ax - t * dx
            ey = ay - t * dy
            ez = az - t * dz
            d = ex * ex + ey * ey + ez * ez
            if d < best:
                best = d
                bs = cum[i] + t * np.sqrt(L)
                bg = (
                    ex * ((1 - t) * G[i, 0] + t * G[j, 0])
                    + ey * ((1 - t) * G[i, 1] + t * G[j, 1])
                    + ez * ((1 - t) * G[i, 2] + t * G[j, 2])
                )
        sd[k] = np.sqrt(best) * 100 * (1 if bg >= 0 else -1)
        ar[k] = bs * 100
    return sd, ar


@njit(parallel=True, cache=True)
def seg(P, C, cum):
    n = len(P)
    o = np.empty(n, np.float32)
    ar = np.empty(n, np.float32)
    for k in prange(n):
        best = 1e9
        bs = 0.0
        for i in range(len(C) - 1):
            dx = C[i + 1, 0] - C[i, 0]
            dy = C[i + 1, 1] - C[i, 1]
            dz = C[i + 1, 2] - C[i, 2]
            ax = P[k, 0] - C[i, 0]
            ay = P[k, 1] - C[i, 1]
            az = P[k, 2] - C[i, 2]
            L = dx * dx + dy * dy + dz * dz + 1e-14
            t = min(1.0, max(0.0, (ax * dx + ay * dy + az * dz) / L))
            ex = ax - t * dx
            ey = ay - t * dy
            ez = az - t * dz
            d = ex * ex + ey * ey + ez * ez
            if d < best:
                best = d
                bs = (cum[i] + t * np.sqrt(L)) / cum[-1]
        o[k] = np.sqrt(best) * 100
        ar[k] = bs
    return o, ar


def h1(i, s=0):
    x = np.sin((i * 127.1 + s * 311.7)) * 43758.5453
    return x - np.floor(x)


def noise1(x, s=0):
    i = np.floor(x)
    f = x - i
    f = f * f * (3 - 2 * f)
    return h1(i, s) * (1 - f) + h1(i + 1, s) * f


def noise2(x, y, s=0):
    j = np.floor(y)
    g = y - j
    g = g * g * (3 - 2 * g)
    return noise1(x + h1(j, s + 7) * 50, s) * (1 - g) + noise1(x + h1(j + 1, s + 7) * 50, s) * g


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Shape:
    pass


from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

ED = np.concatenate([b["q"][:, [0, 1]], b["q"][:, [1, 2]], b["q"][:, [2, 3]], b["q"][:, [3, 0]]])


def region(s):
    """which skin vertices lie inside the outline: spread over the mesh, never across the curve"""
    tg = np.roll(s.C, -1, 0) - np.roll(s.C, 1, 0)
    tg /= np.linalg.norm(tg, axis=1, keepdims=True) + 1e-12
    n = N[KT.query(s.C)[1]]
    G = np.cross(n, tg)
    area = np.sum(s.x * np.roll(s.y, -1) - np.roll(s.x, -1) * s.y)
    s.G = G * np.sign(area) * (-1 if s.d["chart"][0] == "a" else 1)
    lo, hi = s.C.min(0) - 0.06, s.C.max(0) + 0.06
    box = ((CP >= lo) & (CP <= hi)).all(1)
    vi = np.nonzero(box)[0]
    sd, _ = field(CP[vi], s.C, s.G, s.cum)
    full = np.full(len(CP), -99.0, np.float32)
    full[vi] = sd
    e = ED[box[ED].all(1)]
    f = full[e]
    cut = (np.abs(f) < 0.9).all(1) & (f[:, 0] * f[:, 1] < 0)
    e = e[~cut]
    m = np.full(len(CP), -1)
    m[vi] = np.arange(len(vi))
    g = coo_matrix((np.ones(len(e)), (m[e[:, 0]], m[e[:, 1]])), (len(vi),) * 2)
    _, lab = connected_components(g, False)
    inn = (sd > 0.12) & (sd < 0.6)
    outn = (sd < -0.12) & (sd > -0.6)
    c = np.bincount(lab[inn], minlength=lab.max() + 1)
    best = c.argmax()
    reg = np.zeros(len(CP), bool)
    reg[vi[lab == best]] = True
    leak = (lab[outn] == best).mean() if outn.any() else 0
    cover = (lab[inn] == best).mean()
    s.reg = reg
    if leak > 0.02:  # outline crosses a fold: also hold the spread to the outline as drawn on the flat view
        from skimage.measure import points_in_poly

        x, y = tochart(s.d["chart"], CP[vi])
        pin = points_in_poly(np.stack([x, y], 1), np.stack([s.x, s.y], 1)[::3])
        keep = (np.abs(sd) < 0.5) & (sd > 0) | (np.abs(sd) >= 0.5) & pin
        e2 = e[keep[m[e]].all(1)]
        g = coo_matrix((np.ones(len(e2)), (m[e2[:, 0]], m[e2[:, 1]])), (len(vi),) * 2)
        _, lab = connected_components(g, False)
        best = np.bincount(lab[inn & keep]).argmax()
        s.reg = np.zeros(len(CP), bool)
        s.reg[vi[lab == best]] = True
        l0 = leak
        leak = (lab[outn] == best).mean()
        cover = (lab[inn] == best).mean()
        print("  held", s.d["name"], "%.2f" % l0)
    if leak > 0.02 or cover < 0.9:
        print("  check", s.d["name"], "leak %.2f cover %.2f" % (leak, cover))


def prep():
    out = []
    for d in MUSCLES:
        s = Shape()
        s.d = d
        s.C = spline([lift(p) for p in d["pts"]])
        s.x, s.y = tochart(d["chart"], s.C)
        e = np.linalg.norm(np.roll(s.C, -1, 0) - s.C, axis=1)
        s.cum = np.concatenate([[0], np.cumsum(e)[:-1]])
        s.len = e.sum() * 100
        f = d["fib"]
        s.f = [
            tuple(
                float(q[0])
                for q in tochart(d["chart"], (offp(p) if p[0] == "v" and abs(p[2]) > 21.5 else lift(p))[None])
            )
            for p in f[1:]
        ]
        region(s)
        out.append(s)
    return out


def offp(p):  # a fibre centre may float off the body
    C = camera(p[1])
    q = lift(p) @ C.T
    return np.array([p[2] / 100, p[3] / 100, q[2]]) @ C


def paint(P, Nn, aw, lw, shapes):
    """P points in chart pose (left side; mirror x beforehand), Nn normals, aw arm weight, lw leg weight"""
    nv = KT.query(P, workers=4)[1]
    n = len(P)
    ink = np.zeros(n, np.float32)
    tone = np.zeros(n, np.float32)
    H = np.zeros(n, np.float32)
    mid = np.full(n, -1, np.int16)
    belly = np.zeros(n, np.float32)
    fib = np.zeros(n, np.float32)
    streak = np.full(n, 0.5, np.float32)
    for k, s in enumerate(shapes):
        d = s.d
        c = d["chart"]
        lo, hi = s.C.min(0) - 0.05, s.C.max(0) + 0.05
        ok = ((P >= lo) & (P <= hi)).all(1)
        i = np.nonzero(ok)[0]
        if not len(i):
            continue
        sd, ar = field(P[i], s.C, s.G, s.cum)
        mem = s.reg[nv[i]]
        far = np.abs(sd) > 0.55
        sd = np.where(far, np.where(mem, np.abs(sd), -np.abs(sd)), sd)
        near_ = sd > -1.6
        i, sd, ar = i[near_], sd[near_], ar[near_]
        ins = sd > 0
        x, y = tochart(c, P[i])
        # fibres
        f = d["fib"]
        if f[0] == "arc":
            (ox, oy), (ix, iy) = s.f
            ax, ay = ox - x, oy - y
            bx, by = ix - x, iy - y
            ang = np.arctan2(ax * by - ay * bx, -(ax * bx + ay * by))
            Ld = np.hypot(ox - ix, oy - iy)
            across = ang * Ld * 0.30
            al = ((x - ox) * (ix - ox) + (y - oy) * (iy - oy)) / Ld**2
        else:
            cx, cy = s.f[0]
            r = np.hypot(x - cx, y - cy)
            a0 = np.arctan2(s.y.mean() - cy, s.x.mean() - cx)
            an = (np.arctan2(y - cy, x - cx) - a0 + np.pi) % (2 * np.pi) - np.pi
            rr = np.hypot(s.x - cx, s.y - cy)
            across = an * np.median(rr)
            al = (r - rr.min()) / np.ptp(rr)
        edge = np.clip(sd / d["w"], 0, 1)
        lng = al * max(4, s.len / 2.6)
        wv = across + 0.05 * np.sin(lng * 0.8 + k)
        dens = (
            sm(0.03, 0.15, np.minimum(np.hypot(ox - x, oy - y), np.hypot(ix - x, iy - y)) / Ld)
            if f[0] == "arc"
            else sm(0.06, 0.26, r / np.median(rr))
        )
        st = noise2(wv * 4.6, lng * 0.24, k) * 0.55 + noise2(wv * 8.2, lng * 0.34, k + 40) * 0.45
        raw = 0.5 + (st - 0.5) * dens
        st = sm(0.52, 0.80, st)
        big = sm(0.55, 0.80, noise2(wv * 2.4, lng * 0.20, k + 90))
        near_e = np.exp(-((sd / (0.62 * d["w"])) ** 2))
        ends = np.maximum(sm(0.30, 0.02, al), sm(0.70, 0.98, al))
        fibre = d["fibre"] * np.clip(
            st * (0.22 + 0.55 * near_e + 0.45 * ends) * dens + big * 0.35 * near_e * dens, 0, 1
        )
        tn = d["tone"] * (0.75 * np.exp(-np.maximum(sd, 0) / (0.30 * d["w"])) + 0.16 * (1 - edge))
        cov = sm(-0.035, 0.035, sd)
        endf = 1.0
        if c[0] == "a" and d["fade"][1] >= 0.25:
            endf = sm(55.2, 51, arm(P[i])[1])
        if c[0] == "l" and d["fade"][1] >= 0.2:
            endf = sm(-76, -69, P[i][:, 1] * 100)
        cov = cov * endf
        hgt = d["h"] * np.sqrt(np.clip(1 - (1 - edge) ** 2, 0, 1))
        out_ = sm(0, 0.9, -sd)
        ink[i] *= 1 - cov
        tone[i] = tone[i] * (1 - cov) + tn * cov
        tone[i] = np.maximum(tone[i], d["tone"] * 0.42 * np.exp(-np.maximum(-sd, 0) / 0.22) * (1 - cov))
        fib[i] = fib[i] * (1 - cov) + fibre * cov
        streak[i] = streak[i] * (1 - cov) + raw * cov
        H[i] = np.where(ins, hgt, H[i] * (0.25 + 0.75 * out_))
        wd = 0.055 + 0.075 * noise1(ar * 0.33, k) ** 1.5 + 0.02 * noise1(ar * 2.1, k + 3)
        ln = (
            sm(wd + 0.035, wd - 0.025, np.abs(sd + 0.01))
            * (0.55 + 0.45 * sm(0.15, 0.6, noise1(ar * 0.27 + 9, k)))
            * d["ink"]
            * endf
            * (1 - (0.8 * sm(0.84, 1.0, al) if d["fade"][1] > 0.18 else 0))
        )
        ink[i] = np.maximum(ink[i], ln)
        mid[i[ins]] = k
        fa, fb = d["fade"]
        bl = np.ones(len(i))
        bl = sm(-0.02, 0.12 + fa, al) * sm(1.02, 0.86 - fb, al) * sm(-0.02, 0.35, sd)
        belly[i] = belly[i] * (1 - cov) + bl * cov
    for L_, g in s_lines:
        o, ar = seg(P, L_[0], L_[1])
        w = 0.05 + 0.05 * np.sin(np.pi * ar)
        ink = np.maximum(ink, sm(w + 0.04, w - 0.02, o) * g * sm(0, 0.12, ar) * sm(1, 0.88, ar))
        tone = np.maximum(tone, 0.3 * g * np.exp(-((o / 0.45) ** 2)))
    return dict(ink=ink, tone=tone, H=H, mid=mid, belly=belly, fib=fib, streak=streak)


def mkline(p):
    C = spline([lift(q) for q in p], False)
    e = np.linalg.norm(np.diff(C, axis=0), axis=1)
    return C, np.concatenate([[0], np.cumsum(e)])


s_lines = [(mkline(p), g) for p, g in LINES]


# ---------------------------------------------------------------- head, shorts
HC = np.array([0, 0, 0.057])


def hairline(ph):
    return np.interp(
        ph,
        [0, 22, 36, 45, 52, 60, 69, 75, 82, 88, 95, 112, 124, 145, 180],
        [88.2, 88.5, 88.1, 86.9, 85.6, 84.8, 83.9, 81.4, 81.2, 82.6, 83.6, 82.6, 80.0, 77.0, 76.2],
    )


FACE = [
    (F((1.62, 81.8), (2.0, 82.02), (2.5, 82.27), (3.2, 82.38), (3.8, 82.28), (4.35, 81.98), (4.75, 81.7)), 0.075, 0.95),
    (F((2.0, 81.64), (2.6, 81.56), (3.3, 81.54), (4.3, 81.76)), 0.035, 0.40),
    (F((1.55, 82.2), (2.4, 82.66), (3.2, 82.8), (4.1, 82.56), (4.9, 82.0)), 0.04, 0.45),
    (F((0, 75.12), (1, 75.15), (1.9, 75.08), (2.3, 74.95)), 0.06, 0.75),
    (F((1.62, 78.5), (1.68, 78.0), (1.45, 77.62)), 0.04, 0.55),
    (F((1.95, 77.7), (2.4, 76.9), (2.75, 76.2)), 0.05, 0.02),
    (F((0, 73.75), (0.7, 73.8), (1.2, 73.95)), 0.09, 0.16),
]
BROW = F((1.15, 83.05), (2.2, 83.4), (3.4, 83.75), (4.5, 83.62), (5.5, 83.0))
SEAMS = [
    F((0, 16), (0.05, 10), (0, 4)),
    F((3.6, 14), (4.6, 10), (3.9, 6), (1.8, 3.2)),
    SD((1.5, 17), (1.2, 8), (1.5, 0), (2, -5)),
    K((0, 19), (-0.05, 12), (0, 5)),
    K((-1.2, 6.4), (-6, 5.4), (-11, 6.0), (-14.5, 7.8)),
]
_ln = {}


def line(k, p):
    if k not in _ln:
        _ln[k] = mkline(p)
    return _ln[k]


def shorts(P, aw):
    ph = np.arctan2(P[:, 0], P[:, 2] + 0.02)
    top = 16.2 + 3.0 * (0.5 - 0.5 * np.cos(ph))
    y = P[:, 1] * 100
    return np.where(aw < 0.35, np.minimum(top - y, y + 5.2), -9.0), top - y, y + 5.2


def dress(P, Nn, aw, r):
    """adds hair, brows, eyes, lips and shorts on top of the muscle drawing"""
    y = P[:, 1] * 100
    ink, tone, fib = r["ink"], r["tone"], r["fib"]
    head = (y > 70) & (aw < 0.05)
    i = np.nonzero(head)[0]
    p = P[i]
    hk = sm(-0.6, 0.6, y[i] - hairline(np.degrees(np.arctan2(p[:, 0], p[:, 2] - HC[2]))))
    ph = np.degrees(np.arctan2(p[:, 0], p[:, 2] - HC[2]))
    d = y[i] - hairline(ph) + 0.35 * (noise1(ph * 1.3, 5) - 0.5)
    ear = (p[:, 0] > 0.0735) & (y[i] < 82.8) & (y[i] > 77) & (p[:, 2] > 0.032) & (p[:, 2] < 0.064)
    fadew = np.interp(ph, [0, 40, 60, 75, 180], [0.7, 1.0, 2.2, 4.4, 5.2])
    den = np.clip(d / fadew, 0, 1) ** 0.75 * (d > 0)
    den[ear] = 0
    q = p - np.array([0, 0.862, 0.03])
    az = np.arctan2(q[:, 0], q[:, 2])
    el = np.arctan2(q[:, 1], np.hypot(q[:, 0], q[:, 2]))
    st = noise2(az * 95, el * 9, 61) * 0.55 + noise2(az * 190, el * 16, 62) * 0.45
    hair = den * (0.50 + 0.30 * sm(0.30, 0.75, st) + 0.20 * sm(83, 90, p[:, 1] * 100))
    hair = np.where(den > 0, hair, 0)
    nk = 1 - sm(75.2, 77.4, y[i]) * (p[:, 2] < 0.075)
    I = ink[i] * nk
    fib[i] *= nk
    tone[i] *= nk
    I = np.maximum(I * (1 - den), hair)
    T = tone[i] * (1 - den)
    f = p[:, 2] > 0.06
    for k, (pts, w, g) in enumerate(FACE):
        L_ = line(("f", k), pts)
        o, ar = seg(p, *L_)
        I = np.maximum(
            I,
            sm(w * 1.5 + 0.02, w * 0.45, o)
            * g
            * sm(0, 0.14, ar + (0.14 if pts[0][2] == 0 else 0))
            * sm(1.0, 0.86, ar)
            * f,
        )
        T = np.maximum(T, 0.55 * g * np.exp(-((o / 0.28) ** 2)) * f)
    o, ar = seg(p, *line("brow", BROW))
    w = np.interp(ar, [0, 0.12, 0.55, 1], [0.14, 0.30, 0.27, 0.05])
    sgn = np.sign(
        p[:, 1] * 100 - np.interp(p[:, 0] * 100, [1.1, 2.2, 3.4, 4.5, 5.5], [83.05, 83.4, 83.75, 83.62, 83.0])
    )
    bs = (
        noise2(ar * 34 - sgn * o * 7, sgn * o * 2.2 + 9, 71) * 0.6
        + noise2(ar * 75 - sgn * o * 12, sgn * o * 3 + 9, 72) * 0.4
    )
    I = np.maximum(I, sm(w + 0.10, w - 0.08, o) * (0.62 + 0.33 * sm(0.3, 0.7, bs)) * f)
    lip = (
        f
        * sm(75.95, 75.6, y[i] + 0.10 * np.abs(p[:, 0] * 100) ** 1.4)
        * sm(74.0, 74.35, y[i] - 0.10 * np.abs(p[:, 0] * 100) ** 1.5)
        * sm(2.5, 2.1, p[:, 0] * 100)
    )
    T = np.maximum(T, 0.34 * lip)
    ink[i] = I
    tone[i] = T
    fib[i] *= 1 - den
    s, a, c = shorts(P, aw)
    m = sm(-0.05, 0.05, s)
    r["shorts"] = m
    k = np.nonzero(s > -0.6)[0]
    ink[k] *= 1 - m[k]
    tone[k] *= 1 - m[k]
    fib[k] *= 1 - m[k]
    r["belly"][k] *= 1 - m[k]
    e = np.abs(s[k])
    I = ink[k]
    I = np.maximum(I, sm(0.11, 0.03, e) * 0.95)
    I = np.maximum(I, sm(0.06, 0.02, np.abs(a[k] - 2.3)) * 0.55 * (s[k] > 0))
    I = np.maximum(I, sm(0.05, 0.02, np.abs(c[k] - 1.5)) * 0.45 * (s[k] > 0))
    T = np.maximum(tone[k], 0.55 * np.exp(-np.maximum(-s[k], 0) / 0.35) * (s[k] < 0))
    for j, q in enumerate(SEAMS):
        o, ar = seg(P[k], *line(("s", j), q))
        I = np.maximum(I, sm(0.09, 0.03, o) * 0.6 * (s[k] > 0))
        T = np.maximum(T, 0.5 * np.exp(-((o / 0.8) ** 2)) * (s[k] > 0))
    ink[k] = I
    tone[k] = T
    return r


def mirror(P, Nn):
    p, n = P.copy(), Nn.copy()
    mi = p[:, 0] < 0
    p[mi, 0] *= -1
    n[mi, 0] *= -1
    return p, n


def full(P, Nn, aw, lw, shapes):
    p, n = mirror(P, Nn)
    return dress(p, n, aw, paint(p, n, aw, lw, shapes))


def heights(shapes):
    """raised muscles, cloth and hair thickness as an offset (cm) along the normal for every vertex"""
    p, n = mirror(CP, N)
    r = paint(p, n, AWB, LWB, shapes)
    s, _, _ = shorts(p, AWB)
    H = r["H"] * (1 - sm(-0.2, 0.4, s) * 0.55) + 0.34 * sm(-0.02, 0.45, s)
    y = p[:, 1] * 100
    ph = np.degrees(np.arctan2(p[:, 0], p[:, 2] - HC[2]))
    d = y - hairline(ph)
    ear = (p[:, 0] > 0.0735) & (y < 82.8)
    H += np.where((y > 70) & (AWB < 0.05) & ~ear, 0.22 * sm(0, 3.5, d), 0)
    return H, s, r


def smooth_shorts(V, s, it=24):
    p_ = CP * 100
    nip = np.sqrt((np.abs(p_[:, 0]) - 9.2) ** 2 + (p_[:, 1] - 46) ** 2)
    w = np.maximum(sm(0.2, 1.6, s), sm(2.4, 1.2, nip) * (p_[:, 2] > 4))[:, None]
    deg = np.bincount(ED.ravel(), minlength=len(V))[:, None]
    for _ in range(it):
        a = np.zeros_like(V)
        np.add.at(a, ED[:, 0], V[ED[:, 1]])
        np.add.at(a, ED[:, 1], V[ED[:, 0]])
        V = V + (a / deg - V) * w * 0.8
    return V


def ao(V, Nv, dirs=72, res=520):
    acc = np.zeros(len(V))
    tot = np.zeros(len(V))
    T = tris(b["q"])
    g = (1 + 5**0.5) / 2
    for k in range(dirs):
        z = 1 - 2 * (k + 0.5) / dirs
        a = 2 * np.pi * k / g
        f = np.array([np.cos(a) * np.sqrt(1 - z * z), z, np.sin(a) * np.sqrt(1 - z * z)])
        r_ = np.cross([0, 1, 0.001], f)
        r_ /= np.linalg.norm(r_)
        C = np.stack([r_, np.cross(f, r_), f])
        q = V @ C.T
        lo = q[:, :2].min(0) - 0.01
        sc = res / (np.ptp(q[:, :2], 0).max() + 0.02)
        X = (q[:, 0] - lo[0]) * sc
        Y = (q[:, 1] - lo[1]) * sc
        Z, _, _ = raster(np.stack([X, Y, q[:, 2]], 1), T, np.zeros((len(V), 1)), res, res)
        c = np.clip(Nv @ f, 0, 1)
        vis = Z[Y.astype(int).clip(0, res - 1), X.astype(int).clip(0, res - 1)] < q[:, 2] + 0.006
        acc += c * vis
        tot += c
    return acc / np.maximum(tot, 1e-6)


def side(k):
    return b["w"][:, [i for i, x in enumerate(nm) if x.startswith(k)]].sum(1)


AWB, LWB = side(ARMB), side(LEGB)
