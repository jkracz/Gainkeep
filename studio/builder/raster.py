"""Tiny z-buffer renderer for quick looks."""

import numpy as np
from numba import njit


@njit(cache=True)
def raster(P, T, A, W, H):
    Z = np.full((H, W), -1e9)
    O = np.zeros((H, W, A.shape[1]))
    I = np.full((H, W), -1)
    for t in range(T.shape[0]):
        a, b, c = T[t]
        x0, y0, x1, y1, x2, y2 = P[a, 0], P[a, 1], P[b, 0], P[b, 1], P[c, 0], P[c, 1]
        d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(d) < 1e-12:
            continue
        for j in range(
            max(0, int(np.ceil(min(y0, y1, y2) - 0.5))), min(H - 1, int(np.floor(max(y0, y1, y2) - 0.5))) + 1
        ):
            for i in range(
                max(0, int(np.ceil(min(x0, x1, x2) - 0.5))), min(W - 1, int(np.floor(max(x0, x1, x2) - 0.5))) + 1
            ):
                x = i + 0.5
                y = j + 0.5
                w1 = ((x - x0) * (y2 - y0) - (x2 - x0) * (y - y0)) / d
                w2 = ((x1 - x0) * (y - y0) - (x - x0) * (y1 - y0)) / d
                w0 = 1 - w1 - w2
                if w0 < -1e-7 or w1 < -1e-7 or w2 < -1e-7:
                    continue
                z = w0 * P[a, 2] + w1 * P[b, 2] + w2 * P[c, 2]
                if z > Z[j, i]:
                    Z[j, i] = z
                    I[j, i] = t
                    for k in range(A.shape[1]):
                        O[j, i, k] = w0 * A[a, k] + w1 * A[b, k] + w2 * A[c, k]
    return Z, O, I


def tris(q):
    return np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]).astype(np.int64)


def normals(v, q):
    t = tris(q)
    n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    o = np.zeros_like(v)
    [np.add.at(o, t[:, k], n) for k in range(3)]
    return o / np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-12)


def camera(yaw, pitch=0):
    y, p = np.radians(yaw), np.radians(pitch)
    f = np.array([np.sin(y) * np.cos(p), np.sin(p), np.cos(y) * np.cos(p)])
    r = np.array([np.cos(y), 0, -np.sin(y)])
    return np.stack([r, np.cross(f, r), f])


def look(v, q, yaw, size=(600, 1100), center=(0, 0, 0), span=1.95, pitch=0, attr=None):
    C = camera(yaw, pitch)
    W, H = size
    p = (v - np.asarray(center)) @ C.T
    s = H / span
    P = np.stack([W / 2 + p[:, 0] * s, H / 2 - p[:, 1] * s, p[:, 2]], 1)
    n = normals(v, q) @ C.T
    A = n if attr is None else np.concatenate([n, attr], 1)
    return raster(P, tris(q), A, W, H)


def grey(Z, O):
    n = O[..., :3]
    n = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
    L = np.clip(0.25 + 0.62 * n[..., 2] + 0.22 * n[..., 1] - 0.14 * n[..., 0], 0, 1)
    im = np.where((Z > -1e8)[..., None], L[..., None] * np.array([245, 245, 247]), 255)
    return im.clip(0, 255).astype(np.uint8)
