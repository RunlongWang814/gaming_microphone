import json, os, pickle, sys
import numpy as np
sys.argv = [sys.argv[0], sys.argv[1]]
src = open(os.path.join(os.path.dirname(__file__), 'stitch.py'), encoding='utf-8').read().split('res = {}')[0]
exec(src)
WELD = 1e-4


def weld2(t):
    k = np.round(t.reshape(-1, 3) / WELD).astype(np.int64)
    u, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
    return t.reshape(-1, 3)[first], inv.reshape(-1, 3)


def edge_tris(f):
    d = {}
    for ti, (a, b, c) in enumerate(f):
        for e in ((a, b), (b, c), (c, a)):
            d.setdefault((min(e), max(e)), []).append(ti)
    return d


out = {}
jobs = []
for shell, inlay in (('tray', 'tray_inlay'), ('cover', 'cover_inlay')):
    s, i = load(shell), load(inlay)
    sb0, sb1 = s.reshape(-1, 3).min(0), s.reshape(-1, 3).max(0)
    ni, ns = normals(i), normals(s)

    planes, outer = [], np.zeros(len(i), bool)
    for ax in (0, 1, 2):
        for val, sign in ((sb0[ax], -1), (sb1[ax], 1)):
            m = (np.abs(i[:, :, ax] - val).max(1) < TOL) & (ni[:, ax] * sign > 0.99)
            if m.any():
                planes.append((ax, val, sign, m))
            outer |= m
    rec = on_surface(s.mean(1), i[~outer])
    sv, sf = weld2(s)
    et = edge_tris(sf)
    # a recess is a connected patch once the outer wall planes are taken away; the strict test above misses some curved
    # recess walls (chords differ from the inlay's), so widen each hit to its whole patch
    wall = np.zeros(len(s), bool)
    for (ax, val, sign, m) in planes:
        wall |= (np.abs(s[:, :, ax] - val).max(1) < TOL) & (ns[:, ax] * sign > 0.99)
    comp = -np.ones(len(s), int)
    nc = 0
    adj_t = [[] for _ in range(len(s))]
    for e, ts_ in et.items():
        for a in ts_:
            for b in ts_:
                if a != b:
                    adj_t[a].append(b)
    for t0 in range(len(s)):
        if wall[t0] or comp[t0] >= 0:
            continue
        st = [t0]; comp[t0] = nc
        while st:
            t = st.pop()
            for b in adj_t[t]:
                if not wall[b] and comp[b] < 0:
                    comp[b] = nc
                    st.append(b)
        nc += 1
    sizes = np.bincount(comp[comp >= 0], minlength=nc)
    big = int(sizes.argmax())
    hits = np.unique(comp[rec & (comp >= 0)])
    print(shell, 'patches', nc, 'biggest', int(sizes[big]), 'patches with a strict hit', len(hits), 'biggest hit:', big in hits, 'strict', int(rec.sum()), end=' ')
    assert big not in hits
    rec = np.isin(comp, hits)
    print('-> recess tris', int(rec.sum()), 'other patches untouched', [int(sizes[k]) for k in range(nc) if k != big and k not in hits])
    drop_plane = np.zeros(len(s), bool)
    for (ax, val, sign, m) in planes:
        ts = (np.abs(s[:, :, ax] - val).max(1) < TOL) & (ns[:, ax] * sign > 0.99) & ~rec
        drop_plane |= ts
        oth = [a for a in range(3) if a != ax]
        pts3, idx, cons = [], {}, []

        def pid(p):
            key = tuple(np.round(p / WELD).astype(np.int64))
            if key not in idx:
                idx[key] = len(pts3)
                pts3.append(p)
            return idx[key]
        n_real = n_rim = 0
        for ti in np.nonzero(ts)[0]:
            a, b, c = sf[ti]
            for e in ((a, b), (b, c), (c, a)):
                adj = et[(min(e), max(e))]
                if sum(ts[t] for t in adj) != 1:
                    continue
                other = [t for t in adj if not ts[t]]
                if other and rec[other[0]]:
                    n_rim += 1
                    continue
                n_real += 1
                cons.append((pid(sv[e[0]]), pid(sv[e[1]])))
        iv, iff = weld2(i[m])
        eti = edge_tris(iff)
        n_lab = 0
        for e, adj in eti.items():
            if len(adj) == 1:
                n_lab += 1
                cons.append((pid(iv[e[0]]), pid(iv[e[1]])))
        p3 = np.array(pts3)
        print(shell, 'plane axis', ax, 'val', val, 'wall tris', int(ts.sum()), 'real edges', n_real, 'rim edges', n_rim, 'label edges', n_lab, 'points', len(p3))
        jobs.append({'id': len(jobs), 'shell': shell, 'ax': ax, 'val': float(val), 'sign': sign, 'p2': p3[:, oth].tolist(), 'c': (np.array(cons) + 1).tolist(), 'area': float(0.5 * np.linalg.norm(np.cross(s[ts][:, 1] - s[ts][:, 0], s[ts][:, 2] - s[ts][:, 0]), axis=1).sum())})
        out[len(jobs) - 1] = p3
    out[shell] = (s, i, rec, drop_plane, outer)
pickle.dump(out, open(os.path.join(RAW, 'stage1.pkl'), 'wb'))
json.dump(jobs, open(os.path.join(RAW, 'jobs.json'), 'w'))
