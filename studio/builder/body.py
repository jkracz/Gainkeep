"""Builds a body from MakeHuman's CC0 base mesh: shape, skeleton, weights, subdivision and pose."""

import json, os, sys, numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = HERE + "/cache"
MODELS = HERE + "/../models"
MH = os.environ.get("MAKEHUMAN", HERE + "/makehuman") + "/makehuman/data"
if not os.path.exists(MH):
    sys.exit("MakeHuman's files are missing. The studio README says how to get them.")
os.makedirs(CACHE, exist_ok=True)
os.makedirs(MODELS, exist_ok=True)


def both(d):
    """the same setting for the left and right side"""
    return {k.replace("*", s): v for k, v in d.items() for s in ("l", "r")}


# MakeHuman's sliders for the body the anatomy drawing is plotted on.
SHAPE = {
    "macrodetails/caucasian-male-young": 1,
    "macrodetails/universal-male-young-maxmuscle-averageweight": 0.80,
    "macrodetails/universal-male-young-maxmuscle-minweight": 0.20,
    "macrodetails/proportions/male-young-maxmuscle-averageweight-idealproportions": 0.85,
    "torso/torso-muscle-pectoral-incr": 0.30,
    "torso/torso-muscle-dorsi-incr": 0.45,
    "torso/torso-vshape-incr": 0.35,
    "stomach/stomach-tone-incr": 0.8,
    "neck/neck-scale-horiz-incr": 0.15,
    "chin/chin-width-incr": 0.25,
    "chin/chin-jaw-drop-incr": 0.10,
    "chin/chin-bones-incr": 0.35,
    "head/head-square": 0.25,
    "head/head-fat-decr": 0.35,
    "head/head-age-decr": 0.0,
    "nose/nose-scale-horiz-decr": 0.15,
    "mouth/mouth-scale-horiz-decr": 0.1,
    **both(
        {
            "armslegs/*-upperarm-shoulder-muscle-incr": 0.45,
            "armslegs/*-upperarm-muscle-incr": 0.25,
            "armslegs/*-lowerarm-muscle-incr": 0.35,
            "armslegs/*-upperleg-muscle-incr": 0.25,
            "armslegs/*-lowerleg-muscle-incr": 0.45,
            "cheek/*-cheek-volume-decr": 0.25,
            "cheek/*-cheek-bones-incr": 0.25,
        }
    ),
}


def load_obj():
    v = []
    vt = []
    groups = {}
    g = None
    for l in open(f"{MH}/3dobjs/base.obj"):
        p = l.split()
        if not p:
            continue
        if p[0] == "v":
            v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g":
            g = groups.setdefault(p[1], [])
        elif p[0] == "f":
            g.append([[int(x) for x in q.split("/")[:2]] for q in p[1:]])
    return np.array(v), np.array(vt), groups


def target(v, name, w):
    f = f"{MH}/targets/{name}.target"
    if w == 0:
        return
    d = np.array([[float(x) for x in l.split()] for l in open(f) if l.strip() and l[0] != "#"])
    if not len(d):  # some of MakeHuman's shapes change nothing
        return
    v[d[:, 0].astype(int)] += w * d[:, 1:]


def shaped(shape=SHAPE):
    v, vt, g = load_obj()
    for n, w in shape.items():
        target(v, n, w)
    return v, vt, g


def skeleton(v):
    d = json.load(open(f"{MH}/rigs/default.mhskel"))
    J = {k: v[i].mean(0) for k, i in d["joints"].items()}
    B = {n: dict(head=J[b["head"]], tail=J[b["tail"]], parent=b["parent"]) for n, b in d["bones"].items()}
    w = json.load(open(f"{MH}/rigs/default_weights.mhw"))["weights"]
    names = list(B)
    W = np.zeros((len(v), len(names)), np.float32)
    for n, l in w.items():
        for i, x in l:
            W[i, names.index(n)] = x
    s = W.sum(1, keepdims=True)
    W = np.where(s > 0, W / np.maximum(s, 1e-9), 0)
    W[s[:, 0] == 0, names.index("root")] = 1
    return B, names, W


def catmull(v, q, extra):
    """one Catmull-Clark step on quads q; extra: list of (values, quads) carried linearly"""

    def topo(q, n):
        e = np.sort(np.stack([q, np.roll(q, -1, 1)], -1).reshape(-1, 2), 1)
        key = e[:, 0].astype(np.int64) * n + e[:, 1]
        u, inv, c = np.unique(key, return_inverse=True, return_counts=True)
        return np.stack([u // n, u % n], 1), inv.reshape(-1, 4), c

    n = len(v)
    E, ei, c = topo(q, n)
    fp = v[q].mean(1)
    m = len(E)
    fs = np.zeros((m, 3))
    np.add.at(fs, ei.ravel(), np.repeat(fp, 4, 0))
    mid = v[E].mean(1)
    ep = np.where(c[:, None] == 2, (v[E].sum(1) + fs) / 4, mid)
    val = np.bincount(q.ravel(), minlength=n)
    F = np.zeros((n, 3))
    np.add.at(F, q.ravel(), np.repeat(fp, 4, 0))
    F /= np.maximum(val, 1)[:, None]
    ne = np.bincount(E.ravel(), minlength=n)
    R = np.zeros((n, 3))
    np.add.at(R, E.ravel(), np.repeat(mid, 2, 0))
    R /= np.maximum(ne, 1)[:, None]
    vp = (F + 2 * R + (ne[:, None] - 3) * v) / np.maximum(ne, 1)[:, None]
    be = E[c == 1]
    bn = np.zeros(n)
    bs = np.zeros((n, 3))
    np.add.at(bn, be.ravel(), 1)
    np.add.at(bs, be.ravel(), np.repeat(v[be].mean(1), 2, 0))
    b = bn > 0
    vp[b] = 0.5 * v[b] + 0.5 * bs[b] / bn[b][:, None]

    def quads(q, ei, n, m):
        f = n + m + np.arange(len(q))
        return np.concatenate([np.stack([q[:, k], n + ei[:, k], f, n + ei[:, k - 1]], 1) for k in range(4)])

    out = []
    for a, aq in extra:
        E2, e2, _ = topo(aq, len(a))
        out.append((np.concatenate([a, a[E2].mean(1), a[aq].mean(1)]).astype(a.dtype), quads(aq, e2, len(a), len(E2))))
    return np.concatenate([vp, ep, fp]), quads(q, ei, n, m), out


def rot(axis, deg):
    a = np.asarray(axis, float)
    a /= np.linalg.norm(a)
    t = np.radians(deg)
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K


def skin(v, W, M):
    out = np.zeros_like(v)
    for i in np.nonzero(W.max(0) > 1e-4)[0]:
        w = W[:, i : i + 1]
        s = w[:, 0] > 0
        out[s] += w[s] * (v[s] @ M[i, :3, :3].T + M[i, :3, 3])
    return out


def build(levels=2, shape=SHAPE):
    v, vt, g = shaped(shape)
    B, names, W = skeleton(v)
    f = np.array(g["body"])
    q, uq = f[..., 0] - 1, f[..., 1] - 1
    used = np.unique(q)
    m = np.full(len(v), -1)
    m[used] = np.arange(len(used))
    q = m[q]
    bv = v[used]
    bw = W[used]
    uv = vt
    for _ in range(levels):
        bv, q2, ex = catmull(bv, q, [(uv, uq), (bw, q)])
        (uv, uq), (bw, _) = ex
        q = q2
    eyes = []
    for e in ("helper-l-eye", "helper-r-eye"):
        fe = np.array(g[e])[..., 0] - 1
        u = np.unique(fe)
        k = np.full(len(v), -1)
        k[u] = np.arange(len(u))
        eyes.append((v[u], k[fe]))
    return dict(
        v=bv / 10,
        q=q,
        uv=uv,
        uq=uq,
        w=bw,
        names=names,
        B={k: dict(head=b["head"] / 10, tail=b["tail"] / 10, parent=b["parent"]) for k, b in B.items()},
        eyes=[(a / 10, b) for a, b in eyes],
    )


def aim(a, b):
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    c = np.cross(a, b)
    s = np.linalg.norm(c)
    return np.eye(3) if s < 1e-9 else rot(c, np.degrees(np.arctan2(s, a @ b)))


def hang(B, out=30, elbow=4, fingers=1.0, turn=0):
    """arms hanging: upper arm `out` degrees from vertical, elbow bent forward `elbow` degrees"""
    t = {}
    for s, k in (("L", 1), ("R", -1)):
        S, E, W = B["upperarm01." + s]["head"], B["lowerarm01." + s]["head"], B["wrist." + s]["head"]
        o = np.radians(out)
        u = np.array([k * np.sin(o), -np.cos(o), 0])
        R1 = aim(E - S, u)
        f = rot([1, 0, 0], -elbow) @ u
        R2 = aim(R1 @ (W - E), f)
        t["upperarm01." + s] = R1
        w = R2 @ R1 @ rot((W - E), k * turn) @ R1.T
        t["lowerarm01." + s] = w
        # bones inherit in world space here, so finger curls are given in the rest frame and carried along
        ax = np.cross(
            B[f"finger3-1.{s}"]["tail"] - B[f"finger3-1.{s}"]["head"],
            B[f"finger2-1.{s}"]["head"] - B[f"finger5-1.{s}"]["head"],
        )
        ax /= np.linalg.norm(ax)
        lat = B[f"finger2-1.{s}"]["head"] - B[f"finger5-1.{s}"]["head"]
        for i in range(2, 6):
            for j, a in ((1, 24), (2, 34), (3, 20)):
                t[f"finger{i}-{j}.{s}"] = ("local", lat, k * fingers * (a + 4 * (i - 2)))
    return t


def pose_mats(B, names, turns):
    """turns: bone -> a 3x3 world-space rotation, or ("local", axis, degrees) in the rest frame. Children follow."""
    M = {}

    def get(n):
        if n in M:
            return M[n]
        b = B[n]
        P = get(b["parent"]) if b["parent"] else np.eye(4)
        L = np.eye(4)
        if n in turns:
            R = turns[n]
            loc = isinstance(R, tuple)
            if loc:
                R = rot(R[1], R[2])
            else:
                R = P[:3, :3].T @ R @ P[:3, :3]
            L[:3, :3] = R
            L[:3, 3] = b["head"] - R @ b["head"]
        M[n] = P @ L
        return M[n]

    return np.stack([get(n) for n in names])


# The man himself is bulkier than SHAPE. It's the same mesh, so every point of the drawing carries over.
BULK = {
    **SHAPE,
    "torso/torso-muscle-pectoral-incr": 0.55,
    "torso/torso-muscle-dorsi-incr": 0.75,
    "torso/torso-vshape-incr": 0.45,
    "neck/neck-scale-horiz-incr": 0.55,
    "neck/neck-scale-depth-incr": 0.25,
    "torso/torso-scale-horiz-decr": 0.30,
    "head/head-square": 0.05,
    "measure/measure-waist-circ-decr": 0.10,
    "head/head-scale-vert-decr": 0.30,
    "eyes/l-eye-height2-decr": 0.15,
    "eyes/r-eye-height2-decr": 0.15,
    "eyes/l-eye-height1-decr": 0.1,
    "eyes/r-eye-height1-decr": 0.1,
    "eyes/l-eye-height3-decr": 0.1,
    "eyes/r-eye-height3-decr": 0.1,
    "forehead/forehead-scale-vert-decr": 0.35,
    "chin/chin-width-incr": 0.40,
    "eyebrows/eyebrows-trans-down": 0.35,
    **both(
        {
            "armslegs/*-upperarm-shoulder-muscle-incr": 0.85,
            "armslegs/*-upperarm-muscle-incr": 0.95,
            "armslegs/*-lowerarm-muscle-incr": 0.75,
            "armslegs/*-upperleg-muscle-incr": 0.65,
            "armslegs/*-lowerleg-muscle-incr": 0.75,
            "armslegs/*-hand-scale-incr": 0.10,
            "cheek/*-cheek-volume-decr": 0.35,
            "cheek/*-cheek-bones-incr": 0.35,
        }
    ),
}
