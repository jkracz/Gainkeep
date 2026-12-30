"""Step 3: the people. They all share one mesh, so the drawing, the skeleton's weights and the clothes carry over."""

from body import *
from raster import *
import paint
from paint import sm

WOMAN = {
    "macrodetails/universal-female-young-maxmuscle-averageweight": 0.55,
    "macrodetails/universal-female-young-averagemuscle-averageweight": 0.20,
    "macrodetails/universal-female-young-maxmuscle-minweight": 0.25,
    "macrodetails/proportions/female-young-maxmuscle-averageweight-idealproportions": 0.6,
    "breast/female-young-maxmuscle-averageweight-mincup-maxfirmness": 0.45,
    "stomach/stomach-tone-incr": 0.5,
    "torso/torso-vshape-incr": 0.12,
    "buttocks/buttocks-volume-incr": 0.2,
    **both(
        {
            "armslegs/*-upperarm-shoulder-muscle-incr": 0.35,
            "armslegs/*-upperarm-muscle-incr": 0.25,
            "armslegs/*-upperleg-muscle-incr": 0.3,
            "armslegs/*-lowerleg-muscle-incr": 0.2,
        }
    ),
    "macrodetails/caucasian-female-young": 0.5,
    "macrodetails/asian-female-young": 0.5,
}


# shape, and how strongly the drawn muscles are raised
FIGURES = dict(man=(BULK, 1.0), woman=(WOMAN, 0.5))


def relief():
    """raised muscles, without the shorts printed on the drawing"""
    H, _, _ = paint.heights(paint.prep())
    s, _, _ = paint.shorts(paint.mirror(paint.CP, paint.N)[0], paint.AWB)
    return dict(H=H - 0.34 * sm(-0.02, 0.45, s), s=s, canon=paint.CP, arm=paint.AWB)


def smooth(V, ed, deg, it, w=None):
    for _ in range(it):
        a = np.zeros_like(V)
        [np.add.at(a[:, k], ed[:, 0], V[ed[:, 1], k]) for k in range(3)]
        [np.add.at(a[:, k], ed[:, 1], V[ed[:, 0], k]) for k in range(3)]
        V = V + (a / deg - V) * (0.8 if w is None else 0.8 * w)
    return V


def round_off(V, c, arm):
    """gives the chest one smooth curve on each side (what a sports top does) by refitting it from its surroundings"""
    V = V.copy()
    for sgn in (1, -1):
        m = (c[:, 2] > 3) & (arm < 0.35)
        near = np.hypot(c[:, 0] - sgn * 9.2, c[:, 1] - 46)
        a = V[m][np.argmin(near[m])]
        r = np.hypot(V[:, 0] - a[0], V[:, 1] - a[1]) * 100
        ok = m & (np.sign(c[:, 0]) == sgn) & (r < 8.5)
        x, y = (V[ok, 0] - a[0]) * 20, (V[ok, 1] - a[1]) * 20
        A = np.stack([np.ones_like(x), x, y, x * x, x * y, y * y, x**3, y**3, x * x * y, x * y * y], 1)
        w = sm(2.2, 3.6, r[ok]) * sm(8.5, 7, r[ok]) + 1e-4
        k = np.linalg.lstsq(A * w[:, None], V[ok, 2] * w, rcond=None)[0]
        b = sm(6, 2.8, r[ok])
        V[ok, 2] = V[ok, 2] * (1 - b) + (A @ k) * b
    return V


def drape(V, N_, c, arm, sig=1.9):
    """cloth over the chest: its depth, averaged over a wide soft patch, so nothing small shows through"""
    from scipy.ndimage import gaussian_filter as gf, map_coordinates as mc

    ok = (c[:, 2] > 1) & (arm < 0.45) & (c[:, 1] > 28) & (c[:, 1] < 66) & (N_[:, 2] > 0.05)
    P = V[ok] * 100
    h = 0.3
    lo = P[:, :2].min(0) - 6
    n = ((P[:, :2].max(0) + 6 - lo) / h).astype(int) + 1
    ij = ((P[:, :2] - lo) / h).round().astype(int)
    Z = np.zeros(n)
    C = np.zeros(n)
    np.add.at(Z, (ij[:, 0], ij[:, 1]), P[:, 2])
    np.add.at(C, (ij[:, 0], ij[:, 1]), 1.0)
    has = C > 0
    Z = np.where(has, Z / np.maximum(C, 1), 0)
    C = has.astype(float)
    Zs = gf(Z, sig / h) / np.maximum(gf(C, sig / h), 1e-3)
    z = mc(Zs, ((P[:, :2] - lo) / h).T, order=1)
    q = c[ok]
    b = sm(33, 38, q[:, 1]) * sm(60, 55, q[:, 1]) * sm(17.5, 13.5, np.abs(q[:, 0])) * sm(0.1, 0.35, N_[ok, 2])
    out = V.copy()
    out[ok, 2] = V[ok, 2] * (1 - b) + b * (z * 0.01 + 0.002)
    return out


if __name__ == "__main__":
    r = relief()
    m0 = json.load(open(CACHE + "/shared.json"))
    raw = open(CACHE + "/shared.bin", "rb").read()
    for who, (shape, k) in FIGURES.items():
        b = build(2, shape)
        q, uq = b["q"], b["uq"]
        V = b["v"]
        foot = b["B"]["foot.L"]["head"][1]
        dy = -0.74577 - foot
        ed = np.concatenate([q[:, [0, 1]], q[:, [1, 2]], q[:, [2, 3]], q[:, [3, 0]]])
        deg = np.bincount(ed.ravel(), minlength=len(V))[:, None]
        N = normals(V, q)
        y = r["canon"][:, 1] * 100
        V = V + N * (r["H"] * np.where(y > 70, 1, k))[:, None] * 0.01
        under = sm(-1, 2, r["s"])[:, None]
        c = r["canon"] * 100
        nip = (
            sm(3.6, 1.6, np.sqrt((np.abs(c[:, 0]) - 9.2) ** 2 + (c[:, 1] - 46) ** 2))
            * (c[:, 2] > 4)
            * (r["arm"] < 0.35)
        )
        V = smooth(V, ed, deg, 24, np.maximum(under, nip[:, None]))
        if who == "woman":
            V = smooth(
                V,
                ed,
                deg,
                90,
                (
                    sm(36, 43, c[:, 1])
                    * sm(60, 53, c[:, 1])
                    * (r["arm"] < 0.4)
                    * (c[:, 2] > 0)
                    * sm(18, 14, np.abs(c[:, 0]))
                )[:, None],
            )  # no drawn chest under a top
        if who == "woman":
            V = round_off(V, c, r["arm"])
            V = smooth(
                V, ed, deg, 20, (sm(36, 40, c[:, 1]) * sm(58, 53, c[:, 1]) * (r["arm"] < 0.4) * (c[:, 2] > 0))[:, None]
            )
        S = smooth(V, ed, deg, 90)
        V[:, 1] += dy
        S[:, 1] += dy
        Nn, Ns = normals(V, q), normals(S, q)
        S = S + Ns * np.maximum(0, ((V - S) * Ns).sum(1))[:, None] * 0.75
        S = smooth(S, ed, deg, 10)
        ear = sm(6.2, 7.0, np.abs(c[:, 0])) * sm(73, 75, y) * sm(86, 84, y) * (r["arm"] < 0.1)
        bust = sm(34, 40, y) * sm(62, 54, y) * (r["arm"] < 0.4) * (c[:, 2] > 0) if who == "woman" else 0
        S = smooth(S, ed, deg, 220, np.maximum(ear, bust)[:, None])
        tops = sm(59, 64, y) * sm(74, 71, y) * 0.85
        S = S + (smooth(V, ed, deg, 12) - S) * tops[:, None]
        S = smooth(S, ed, deg, 6)
        S = drape(drape(S, normals(S, q), c, r["arm"]), normals(S, q), c, r["arm"])
        S = smooth(S, ed, deg, 4)
        V = drape(V, normals(V, q), c, r["arm"]) if who == "woman" else V
        Nn = normals(V, q)
        Ns = normals(S, q)
        key = q.ravel().astype(np.int64) * len(b["uv"]) + uq.ravel()
        u = np.unique(key)
        vi = u // len(b["uv"])
        A = {n: np.frombuffer(raw, a["type"], a["len"], a["off"]) for n, a in m0["arrays"].items()}
        A["position"] = V[vi].astype("f4")
        A["normal"] = Nn[vi].astype("f4")
        A["smooth"] = S[vi].astype("f4")
        A["smoothN"] = Ns[vi].astype("f4")
        A["canon"] = np.concatenate([r["canon"] * 100, r["arm"][:, None]], 1)[vi].astype("f4")
        assert len(vi) == m0["count"]
        off = 0
        blob = []
        man = {}
        for n, a in A.items():
            a = np.ascontiguousarray(a)
            t = a.tobytes()
            t += b"\0" * (-len(t) % 16)
            man[n] = dict(off=off, len=a.size, type=a.dtype.name)
            blob.append(t)
            off += len(t)
        up = lambda p: [float(p[0]), float(p[1] + dy), float(p[2])]
        bones = [
            dict(
                name=x["name"],
                parent=x["parent"],
                head=up(b["B"][x["name"]]["head"]),
                tail=up(b["B"][x["name"]]["tail"]),
            )
            for x in m0["bones"]
        ]
        eyes = [dict(center=up((a.max(0) + a.min(0)) / 2), radius=float(np.ptp(a, 0).mean() / 2)) for a, _ in b["eyes"]]
        json.dump(
            dict(arrays=man, groups=m0["groups"], swell=m0["swell"], bones=bones, eyes=eyes, count=len(vi)),
            open(f"{MODELS}/{who}.json", "w"),
        )
        open(f"{MODELS}/{who}.bin", "wb").write(b"".join(blob))
        np.savez(f"{CACHE}/{who}.npz", V=V, q=q, canon=r["canon"], arm=r["arm"])
        ims = []
        for P, Q in ((V, Nn), (S, Ns)):
            for yaw in (0, -40, 180):
                Z, O, _ = look(P, q, yaw, size=(420, 900), center=(0, 0.03, 0), span=1.85)
                ims.append(grey(Z, O))
        from PIL import Image

        Image.fromarray(np.concatenate(ims, 1)).save(f"{CACHE}/{who}-check.png")
        print(who, "is", round(float(np.ptp(V[:, 1])), 2), "m tall", flush=True)
