import os, struct, sys, pickle
import numpy as np
RAW = sys.argv[1]
DT = np.dtype([('n', '<3f4'), ('v', '<9f4'), ('a', '<u2')])
TOL = 2e-3


def load(n):
    d = open(os.path.join(RAW, n + '.stl'), 'rb').read()
    c = struct.unpack('<I', d[80:84])[0]
    return np.frombuffer(d, dtype=DT, count=c, offset=84)['v'].reshape(-1, 3, 3).astype(np.float64)


def normals(t):
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def vol(t):
    return np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6


def on_surface(pts, tris):
    """for each point: does it lie on any of the triangles (within TOL)?"""
    hit = np.zeros(len(pts), bool)
    a = tris[:, 0]; e0 = tris[:, 1] - a; e1 = tris[:, 2] - a
    n = np.cross(e0, e1); nn = np.maximum(np.linalg.norm(n, axis=1), 1e-12); un = n / nn[:, None]
    d00 = (e0 * e0).sum(1); d01 = (e0 * e1).sum(1); d11 = (e1 * e1).sum(1); den = d00 * d11 - d01 * d01
    for i, p in enumerate(pts):
        v = p - a
        close = np.abs((v * un).sum(1)) < TOL
        if not close.any():
            continue
        vv = v[close]; d20 = (vv * e0[close]).sum(1); d21 = (vv * e1[close]).sum(1)
        de = np.where(np.abs(den[close]) < 1e-14, 1e-14, den[close])
        b = (d11[close] * d20 - d01[close] * d21) / de
        c = (d00[close] * d21 - d01[close] * d20) / de
        if ((b > -1e-3) & (c > -1e-3) & (b + c < 1 + 1e-3)).any():
            hit[i] = True
    return hit


def weld(t):
    k = np.round(t.reshape(-1, 3) / TOL).astype(np.int64)
    u, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
    return t.reshape(-1, 3)[first], inv.reshape(-1, 3)


def edges_bad(f):
    e = np.sort(np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), axis=1)
    u, c = np.unique(e, axis=0, return_counts=True)
    return u[c != 2], c[c != 2]


res = {}
for shell, inlay in (('tray', 'tray_inlay'), ('cover', 'cover_inlay')):
    s, i = load(shell), load(inlay)
    sb0, sb1 = s.reshape(-1, 3).min(0), s.reshape(-1, 3).max(0)
    ni = normals(i)
    # the flush (outer) inlay faces: axis aligned, lying on the shell's outer box
    outer = np.zeros(len(i), bool)
    for ax in (0, 1):
        for val, sign in ((sb0[ax], -1), (sb1[ax], 1)):
            outer |= (np.abs(i[:, :, ax] - val).max(1) < TOL) & (ni[:, ax] * sign > 0.99)
    inner = i[~outer]
    # shell triangles that are recess walls / floors coincide with the inlay's inner faces
    cen = s.mean(1)
    rec = on_surface(cen, inner)
    keep = s[~rec]
    painted = i[outer]
    all_t = np.vstack([keep, painted])
    flags = np.r_[np.zeros(len(keep), bool), np.ones(len(painted), bool)]
    v, f = weld(all_t)
    ok = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    f, flags = f[ok], flags[ok]
    bad, cnt = edges_bad(f)
    tv = v[f]
    print(shell, 'shell tris', len(s), 'inlay tris', len(i), 'inlay outer', int(outer.sum()), 'inner', int((~outer).sum()), 'recess removed', int(rec.sum()))
    print('  merged tris', len(f), 'painted', int(flags.sum()), 'bad edges', len(bad), 'vol shell %.2f + inlay %.2f = %.2f, merged %.2f' % (vol(s), vol(i), vol(s) + vol(i), vol(tv)))
    if len(bad):
        print('  bad sample', np.round(v[bad[:6]].reshape(-1, 6), 3).tolist(), cnt[:6].tolist())
    res[shell] = (v, f, flags)
pickle.dump(res, open(os.path.join(RAW, 'merged.pkl'), 'wb'))
