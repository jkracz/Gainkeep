"""Flat maps of the limbs. arm/leg point = (angle deg, along): angle 0 front, 90 outer side, 180 back, 270 inner side."""

from grid import *

b, v = chart()
B = b["B"]
M = pose_mats(B, b["names"], hang(B, 32, 3, 0.4))
nm = b["names"]
J = lambda n, e="head": (M[nm.index(n)] @ np.append(B[n][e], 1))[:3]
SH, EL, WR, HD = J("upperarm01.L"), J("lowerarm01.L"), J("wrist.L"), J("finger3-1.L")
AX = (WR - SH) / np.linalg.norm(WR - SH)
AF = np.array([0, 0, 1.0]) - AX[2] * AX
AF /= np.linalg.norm(AF)
AO = np.cross(AF, AX)
AO *= np.sign(AO[0])  # along, front, outward
AT = np.array([-0.08, 0, (EL - SH) @ AX, (WR - SH) @ AX, (HD - SH) @ AX])
AC = np.stack([SH - 0.08 * AX, SH, EL, WR, HD])
HP, KN, AN = J("upperleg01.L"), J("lowerleg01.L"), J("foot.L")
LY = np.array([-0.80, AN[1], KN[1], HP[1], 0.2])
LC = np.stack([AN, AN, KN, HP, HP])


def lerp(t, T, C):
    return np.stack([np.interp(t, T, C[:, k]) for k in range(3)], -1)


def arm(p):
    t = (p - SH) @ AX
    d = p - lerp(t, AT, AC)
    return np.degrees(np.arctan2(d @ AO, d @ AF)), t * 100, np.hypot(d @ AO, d @ AF)


def leg(p):
    y = p[..., 1]
    d = p - lerp(y, LY, LC)
    return np.degrees(np.arctan2(d[..., 0], d[..., 2])), y * 100, np.hypot(d[..., 0], d[..., 2])


PART = parts(b)
N = normals(v, b["q"])


def flat(which, a0, t0, t1, W=1440, ppc=16):
    f, m = (arm, PART["arm"]) if which == "arm" else (leg, PART["leg"])
    a, t, r = f(v)
    a = (a - a0) % 360
    q = b["q"][m[b["q"]].all(1)]
    T = tris(q)
    T = T[np.ptp(a[T], 1) < 180]
    H = int(abs(t1 - t0) * ppc)
    P = np.stack([a / 360 * W, (t - t0) / (t1 - t0) * H, r], 1)
    return raster(P, T, np.concatenate([N, v, r[:, None]], 1), W, H)
