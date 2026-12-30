"""Step 1: bakes the anatomy drawing into three textures, and writes the mesh, skeleton and weights every figure shares."""

import re
from paint import *
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

size = 4096
shapes = prep()
H, s, rv = heights(shapes)
bb = build(2, BULK)
rest = bb["v"]
Nr = normals(rest, b["q"])
s_ = np.where(AWB < 0.35, s, -9)
V = smooth_shorts(rest + Nr * (H[:, None] * 0.01), s_)
Vc = skin(V, b["w"], pose_mats(bb["B"], nm, hang(bb["B"], 32, 3, 0.4)))
Nc = normals(Vc, b["q"])
occ = ao(Vc, Nc)
# ---- texels
uv, uq, q = b["uv"], b["uq"], b["q"]
T = tris(uq)
Tq = tris(q)
nT = len(T)
corner = np.arange(nT * 3).reshape(-1, 3)
Pu = np.concatenate([uv[T.ravel()] * [size, -size] + [0, size], np.zeros((nT * 3, 1))], 1)
at = np.concatenate([CP, N, AWB[:, None], LWB[:, None], occ[:, None]], 1)[Tq.ravel()]
Z, O, I = raster(Pu, corner, at, size, size)
k = Z > -1e8
O = O[k]
ch = np.array_split(np.arange(len(O)), max(1, len(O) // 900000))


def work(c):
    return full(
        O[c, :3],
        O[c, 3:6] / np.maximum(np.linalg.norm(O[c, 3:6], axis=1, keepdims=True), 1e-9),
        O[c, 6],
        O[c, 7],
        shapes,
    )


R = [work(c) for c in ch]
R = {n: np.concatenate([r[n] for r in R]) for n in R[0]}
groups = sorted({d["group"] for d in MUSCLES})
gid = np.array([groups.index(d["group"]) + 1 for d in MUSCLES] + [0])
ids = gid[R["mid"]]
idx = distance_transform_edt(~k, return_distances=False, return_indices=True)
loc = np.zeros((size, size), np.int64)
loc[k] = np.arange(len(O))
full_ = loc[idx[0], idx[1]]
far = distance_transform_edt(~k) > 14
u8 = lambda x: (np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)


def tex(chs, name):
    im = np.stack([c[full_] for c in chs], -1)
    im[far] = 0
    Image.fromarray(im).save(f"{MODELS}/{name}", compress_level=6)


belly = np.where(R["mid"] >= 0, R["belly"], 0)
jobs = [
    ([u8(R["ink"]), u8(R["tone"]), u8(R["fib"])], "ink.png"),
    ([(ids * 5).astype(np.uint8), u8(belly), u8(R["shorts"])], "mask.png"),
    ([u8(O[:, 8]), u8(R["streak"]), u8(R["ink"] * 0)], "shade.png"),
]
with ThreadPoolExecutor(3) as ex:
    list(ex.map(lambda j: tex(*j), jobs))
# ---- fold small bones (face, chest, toes, palm) into the bone that carries them, so few bones share any point
KEEP = re.compile(
    r"(root|spine0\d|pelvis\..|neck0\d|head|clavicle\..|shoulder01\..|upperarm0\d\..|lowerarm0\d\..|wrist\..|finger\d-\d\..|upperleg0\d\..|lowerleg0\d\..|foot\..)$"
)
B0 = bb["B"]


def host(n):
    while not KEEP.match(n):
        n = B0[n]["parent"]
    return n


kn = [n for n in nm if KEEP.match(n)]
Wk = np.zeros((len(rest), len(kn)), np.float32)
[np.add(Wk[:, kn.index(host(n))], b["w"][:, i], out=Wk[:, kn.index(host(n))]) for i, n in enumerate(nm)]
par = {n: (host(B0[n]["parent"]) if B0[n]["parent"] else None) for n in kn}
# ---- mesh split along texture seams, eight strongest bones per point
key = q.ravel().astype(np.int64) * len(uv) + uq.ravel()
u, inv = np.unique(key, return_inverse=True)
vi, ti = u // len(uv), u % len(uv)
Nn = normals(V, q)
w = Wk[vi]
o = np.argsort(-w, 1)[:, :8]
ww = np.take_along_axis(w, o, 1)
ww /= ww.sum(1, keepdims=True)
tri = tris(inv.reshape(-1, 4)).astype(np.uint32)
blob = []
off = 0
man = {}


def put(n, a):
    global off
    a = np.ascontiguousarray(a)
    r = a.tobytes()
    r += b"\0" * (-len(r) % 4)
    man[n] = dict(off=off, len=a.size, type=a.dtype.name)
    blob.append(r)
    off += len(r)


put("position", V[vi].astype(np.float32))
put("normal", Nn[vi].astype(np.float32))
put("uv", uv[ti].astype(np.float32))
put("index", tri)
[
    (
        put("joint" + str(j), o[:, 4 * j : 4 * j + 4].astype(np.uint8)),
        put("weight" + str(j), (ww[:, 4 * j : 4 * j + 4] * 65535 + 0.5).astype(np.uint16)),
    )
    for j in (0, 1)
]
Vh = bb["eyes"]
meta = dict(
    arrays=man,
    groups=[""] + groups,
    bones=[
        dict(
            name=n,
            parent=kn.index(par[n]) if par[n] else -1,
            head=[round(float(x), 5) for x in B0[n]["head"]],
            tail=[round(float(x), 5) for x in B0[n]["tail"]],
        )
        for n in kn
    ],
    eyes=[
        dict(center=[float(x) for x in (a.max(0) + a.min(0)) / 2], radius=float(np.ptp(a, 0).mean() / 2)) for a, _ in Vh
    ],
    count=len(vi),
)
open(f"{CACHE}/shared.bin", "wb").write(b"".join(blob))
json.dump(meta, open(f"{CACHE}/shared.json", "w"))
print("drawing baked,", len(vi), "points")
