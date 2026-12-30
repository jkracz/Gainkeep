"""Measured views for plotting muscle boundaries. Coordinates: u across (view right), y up, metres."""

from body import *
from raster import *

ARMB = ("upperarm", "lowerarm", "wrist", "finger", "metacarpal")
LEGB = ("upperleg", "lowerleg", "foot", "toe")


def parts(b):
    w = b["w"]
    n = b["names"]
    g = lambda k: w[:, [i for i, x in enumerate(n) if x.startswith(k) and x.endswith(".L")]].sum(1)
    return dict(all=np.ones(len(w), bool), arm=g(ARMB) > 0.35, leg=g(LEGB) > 0.30)


def chart():
    b = build(2)
    v = skin(b["v"], b["w"], pose_mats(b["B"], b["names"], hang(b["B"], 32, 3, 0.4)))
    return b, v


def view(b, v, part, yaw, u0, u1, y0, y1, ppm=1000, attr=None):
    keep = parts(b)[part]
    q = b["q"][keep[b["q"]].all(1)]
    C = camera(yaw)
    W, H = int((u1 - u0) * ppm), int((y1 - y0) * ppm)
    p = v @ C.T
    P = np.stack([(p[:, 0] - u0) * ppm, (y1 - p[:, 1]) * ppm, p[:, 2]], 1)
    A = np.concatenate([normals(v, b["q"]) @ C.T, v] + ([attr] if attr is not None else []), 1)
    return raster(P, tris(q), A, W, H)
