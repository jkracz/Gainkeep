"""Step 4: hair, sculpted to fit one figure.  usage: hair.py FIGURE STYLE [STYLE ...]"""

from body import *
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree
from skimage.measure import marching_cubes

who, styles = sys.argv[1], sys.argv[2:]
z = np.load(f"{CACHE}/{who}.npz")
V, q, can, arm = z["V"], z["q"], z["canon"] * 100, z["arm"]
HEAD = next(np.array(b["head"]) for b in json.load(open(f"{MODELS}/{who}.json"))["bones"] if b["name"] == "head")


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tri(q):
    return np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])


def vnorm(V, T):
    n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
    o = np.zeros_like(V)
    [np.add.at(o, T[:, k], n) for k in range(3)]
    return o / np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-12)


def save(name, V, N, T, A):
    json.dump(
        dict(
            p=np.round(V, 5).ravel().tolist(),
            n=np.round(N, 3).ravel().tolist(),
            i=T.ravel().tolist(),
            a=np.round(A, 3).ravel().tolist(),
        ),
        open(f"{MODELS}/{who}-hair-{name}.json", "w"),
    )
    print(who, name, len(V), flush=True)


N = vnorm(V, tri(q))
HC = np.array([0, 0, 5.7])


def hairline(ph):
    return np.interp(
        ph,
        [0, 22, 36, 45, 52, 60, 69, 75, 82, 88, 95, 112, 124, 145, 180],
        [88.2, 88.5, 88.1, 86.9, 85.6, 84.8, 83.9, 81.4, 81.2, 82.6, 83.6, 82.6, 80.0, 77.0, 76.2],
    )


hd = (can[:, 1] > 70) & (arm < 0.05) & (np.abs(V[:, 0]) < 0.12)
hv = V[hd] * 100
hn = N[hd]
hc = can[hd]
ph = np.degrees(np.arctan2(np.abs(hc[:, 0]), hc[:, 2] - HC[2]))
dl = hc[:, 1] - hairline(ph)
ear = (np.abs(hc[:, 0]) > 7.35) & (hc[:, 1] < 82.8) & (hc[:, 2] > 3.2) & (hc[:, 2] < 6.6)
dl = np.where(ear, -3, dl)
top = hv[:, 1].max()
cen = np.array([0, top - 9, hv[:, 2].mean()])
back = hv[:, 2].min()
front = hv[:, 2].max() - 2
KH = cKDTree(hv)


def grid(balls, thick, extra, h=0.17):
    """surface of (head skin + thickness) joined with balls (centre, radius)"""
    lo = np.array([-9.5, top - 17, back - 3])
    hi = np.array([9.5, top + 4.5, front + 3])
    if len(balls):
        lo = np.minimum(lo, (balls[:, :3] - balls[:, 3:4] - 1).min(0))
        hi = np.maximum(hi, (balls[:, :3] + balls[:, 3:4] + 1).max(0))
    n = np.ceil((hi - lo) / h).astype(int)
    G = np.stack(np.meshgrid(*[lo[k] + h * np.arange(n[k]) for k in range(3)], indexing="ij"), -1).reshape(-1, 3)
    f = np.full(len(G), 9.0)
    d, i = KH.query(G, k=8, distance_upper_bound=6, workers=6)
    ok = np.isfinite(d).all(1)
    i = i[ok]
    w = 1 / (d[ok] + 0.05) ** 2
    w /= w.sum(1, keepdims=True)
    g = G[ok]
    nn = (hn[i] * w[..., None]).sum(1)
    nn /= np.linalg.norm(nn, axis=1, keepdims=True)
    c = (hv[i] * w[..., None]).sum(1)
    sd = ((g - c) * nn).sum(1)
    far = np.linalg.norm(g - c, axis=1)
    sd = np.where(sd > 0, np.maximum(sd, far * 0.9), sd)
    th = (thick[i] * w).sum(1)
    s_ = sd - th
    if extra is not None:
        s_ = s_ - extra(g) * sm(-0.1, 0.5, th)
    f[ok] = np.where(sd < -1.0, 5.0, s_)
    if len(balls):
        KB = cKDTree(balls[:, :3])
        d, i = KB.query(G, k=list(range(1, min(6, len(balls)) + 1)), workers=6)
        e = d - balls[i, 3]
        k = 0.18
        m = -k * np.log(np.exp(-np.clip(e, -5, 8) / k).sum(1) + 1e-30)
        f = -k * np.log(np.exp(-np.clip(f, -5, 8) / k) + np.exp(-np.clip(m, -5, 8) / k))
    P, F, _, _ = marching_cubes(f.reshape(n), 0, spacing=(h,) * 3)
    P += lo
    return P, F[:, ::-1]


def finish(name, P, F, A):
    n = vnorm(P, F)
    g = P - P.mean(0)
    if np.median((n * g).sum(1)) < 0:
        F = F[:, ::-1]
        n = -n
    d, i = KH.query(P)
    sd = ((P - hv[i]) * hn[i]).sum(1)
    low = hv[:, 1].min()
    nk = hv[hv[:, 1] < low + 1].mean(0)
    bad = (
        ((d < 0.75) & (dl[i] < -1.3))
        | (sd < -0.6)
        | ((P[:, 1] < low + 1.2) & (np.hypot(P[:, 0] - nk[0], P[:, 2] - nk[2]) < 6.6))
    )
    F = F[~bad[F].any(1)]
    u, inv = np.unique(F, return_inverse=True)
    F = inv.reshape(-1, 3)
    P, n, A = P[u], n[u], A[u]
    save(name, P / 100 - HEAD, n, F, A)  # drop the hidden part that hugs bare skin


def n1(x, s=0):
    h = lambda i: (lambda v: v - np.floor(v))(np.sin(i * 127.1 + s * 311.7) * 43758.5453)
    i = np.floor(x)
    f = x - i
    f = f * f * (3 - 2 * f)
    return h(i) * (1 - f) + h(i + 1) * f


def tie(P, T0):
    """strand coordinates for hair pulled back to a tie point: angle round the tie axis, and closeness to it"""
    ax = T0 - cen
    ax /= np.linalg.norm(ax)
    u = np.cross(ax, [1, 0, 0])
    u /= np.linalg.norm(u)
    r = np.cross(ax, u)
    g = P - cen
    return np.arctan2(g @ r, g @ u), np.arccos(np.clip(g @ ax / np.maximum(np.linalg.norm(g, axis=1), 1e-6), -1, 1))


def path(pts, r, n=60):
    t = np.linspace(0, 1, len(pts))
    s = np.linspace(0, 1, n)
    return CubicSpline(t, np.array(pts))(s), np.interp(s, np.linspace(0, 1, len(r)), r)


def short(style):
    """short sides, a slightly longer top combed over"""
    hi = sm(3.4, 10.2, hc[:, 1] - 80.6 + 3.2 * sm(75, 40, ph))
    fr = sm(-6, 8, hc[:, 2])
    t = np.where(dl > -0.2, hi**1.5 * (1.2 + 1.5 * fr), 0)
    t = np.where(hi * np.clip(dl + 0.4, 0, 1) > 0.02, (t + 0.06) * sm(-0.3, 3.4, dl), -0.45)
    t = np.where(t > 0, t * 0.52, t)

    def across(p):
        return p[:, 0] * 0.92 + (p[:, 2] - 5) * 0.38 + 0.9 * n1(p[:, 2] * 0.30, 3) + 0.5 * n1(p[:, 0] * 0.9, 8)

    def strands(p):
        a = across(p)
        w = np.abs((a % 1) - 0.5) * 2
        return 0.20 * ((1 - w**2.4) - 0.5) + 0.5 * (n1(np.floor(a) * 7.7, 5) - 0.5)

    P, F = grid(np.zeros((0, 4)), t, strands)
    finish(style, P, F, np.stack([across(P) * 2.2, P[:, 2] * 0.12], 1))


# where the tail goes from the tie, in cm
TAILS = {
    "ponytail": [[0, 0, 0], [0, 0.9, -3.4], [0.6, -3.2, -7.6], [1.2, -10, -9.2], [1.0, -17, -9.4], [1.8, -22.5, -10.8]],
    # the same ponytail, fallen off the end of a bench
    "ponytail-lying": [[0, 0, 0], [0, 2.6, -1.6], [0.5, 5.6, -4.6], [0.9, 6.8, -11], [0.7, 6.6, -18], [1.4, 6.0, -23]],
}


def ponytail(style):
    T0 = np.array([0, top - 3.4, back + 1.2])
    t = np.where(dl > -0.6, 0.62 * sm(-0.5, 1.1, dl), -0.45)

    def strands(p):
        a, _ = tie(p, T0)
        return 0.20 * ((1 - np.abs((a * 8.5 % 1) - 0.5) * 2) ** 0.7 - 0.5)

    X, r = path(T0 + np.array(TAILS[style]), [1.1, 2.1, 2.7, 2.6, 1.7, 0.3])
    P, F = grid(np.concatenate([X, r[:, None]], 1), t, strands)
    a, e = tie(P, T0)
    tail = ((P - T0) @ ((T0 - cen) / np.linalg.norm(T0 - cen)) > 0.9) | (KH.query(P)[0] > 2.2)
    j = cKDTree(X).query(P)[1]
    along = np.gradient(X, axis=0)[j]
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, [1, 0, 0])
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    g = P - X[j]
    round_tail = np.arctan2(g[:, 0], (g * side).sum(1)) * 4.2
    finish(style, P, F, np.stack([np.where(tail, round_tail, a * 17), np.where(tail, j * 0.05, e * 0.6)], 1))


for s in styles:
    (short if s == "short" else ponytail)(s)
