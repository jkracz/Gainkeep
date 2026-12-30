"""Step 2: adds a soft weight to every point for how much it moves when a muscle bulges."""

from body import *
from PIL import Image
from scipy.sparse import coo_matrix, diags

Image.MAX_IMAGE_PIXELS = None
G = ["biceps", "brachialis", "brachioradialis", "triceps", "pec", "quads", "delt", "gastroc"]
m = json.load(open(f"{CACHE}/shared.json"))
raw = open(f"{CACHE}/shared.bin", "rb").read()
if "swell0" in m["arrays"]:
    raw = raw[: m["arrays"]["swell0"]["off"]]
A = lambda n, t: np.frombuffer(raw, t, m["arrays"][n]["len"], m["arrays"][n]["off"])
P = A("position", "<f4").reshape(-1, 3)
U = A("uv", "<f4").reshape(-1, 2)
I = A("index", "<u4").reshape(-1, 3).astype(int)
k = np.asarray(Image.open(f"{MODELS}/mask.png").convert("RGB"))
h, w = k.shape[:2]
px = k[np.clip(((1 - U[:, 1]) * h).astype(int), 0, h - 1), np.clip((U[:, 0] * w).astype(int), 0, w - 1)]
_, weld = np.unique(np.round(P * 1e5).astype(int), axis=0, return_inverse=True)
weld = weld.ravel()
n = weld.max() + 1
W = weld[I]
e = np.vstack([W[:, [0, 1]], W[:, [1, 2]], W[:, [2, 0]]])
e = np.vstack([e, e[:, ::-1]])
M = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)).tocsr()
M.data[:] = 1
M = diags(1 / np.maximum(1, np.asarray(M.sum(1)).ravel())) @ M
cnt = np.bincount(weld, minlength=n)
out = []
for g in G:
    v = (np.round(px[:, 0] / 5).astype(int) == m["groups"].index(g)) * (px[:, 1] / 255.0)
    x = np.bincount(weld, v, n) / cnt
    for _ in range(45):
        x = 0.35 * x + 0.65 * (M @ x)
    x = np.clip((x - 0.12) / max(1e-6, x.max() - 0.12), 0, 1)
    x = x * x * (3 - 2 * x)
    for _ in range(12):
        x = 0.35 * x + 0.65 * (M @ x)
    out.append((np.clip(x, 0, 1)[weld] * 255).round().astype("u1"))
out = np.stack(out, 1)
raw += b"\0" * (-len(raw) % 16)
for i in (0, 1):
    b = out[:, i * 4 : i * 4 + 4].tobytes()
    m["arrays"][f"swell{i}"] = dict(off=len(raw), len=len(b), type="uint8")
    raw += b
m["swell"] = G
open(f"{CACHE}/shared.bin", "wb").write(raw)
json.dump(m, open(f"{CACHE}/shared.json", "w"))
