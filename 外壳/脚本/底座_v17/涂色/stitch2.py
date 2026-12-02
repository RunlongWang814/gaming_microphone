import json, os, pickle, sys, zipfile
import numpy as np
RAW, OUT = sys.argv[1], sys.argv[2]
WELD = 1e-4
st = pickle.load(open(os.path.join(RAW, 'stage1.pkl'), 'rb'))
jobs = json.load(open(os.path.join(RAW, 'jobs.json')))
cdt = json.load(open(os.path.join(RAW, 'cdt.json')))
TOL = 2e-3


def vol(t):
    return np.einsum('ij,ij->i', t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6


def normals(t):
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


merged = {}
for shell in ('tray', 'cover'):
    s, i, rec, drop, outer = st[shell]
    wall = []
    for k, j in enumerate(jobs):
        if j['shell'] != shell:
            continue
        p3 = st[k]
        T = np.array(cdt[k], dtype=int).reshape(-1, 3)
        t = p3[T]
        n = normals(t)
        flip = n[:, j['ax']] * j['sign'] < 0
        t[flip] = t[flip][:, [0, 2, 1]]
        wall.append(t)
    wall = np.vstack(wall)
    # recompute the old wall plane mask against the final recess set
    keep = s[~rec & ~drop]
    paint = i[outer]
    allt = np.vstack([keep, wall, paint])
    flag = np.r_[np.zeros(len(keep) + len(wall), bool), np.ones(len(paint), bool)]
    k = np.round(allt.reshape(-1, 3) / WELD).astype(np.int64)
    _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
    v = allt.reshape(-1, 3)[first]
    f = inv.reshape(-1, 3)
    good = (f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])
    f, flag = f[good], flag[good]
    e = np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    es = np.sort(e, axis=1)
    u, c = np.unique(es, axis=0, return_counts=True)
    # every undirected edge used exactly twice, once in each direction = closed and consistently oriented
    ud, cd = np.unique(e, axis=0, return_counts=True)
    print(shell, 'tris', len(f), 'painted', int(flag.sum()), 'bad edges', int((c != 2).sum()), 'repeated directed edges', int((cd != 1).sum()),
          'vol %.2f (shell %.2f + inlay %.2f = %.2f)' % (vol(v[f]), vol(s), vol(i), vol(s) + vol(i)), 'degenerate dropped', int((~good).sum()))
    merged[shell] = (v, f, flag)

# print orientation: tray floor down; cover upside down (rotate 180 deg about X), top face on the bed
vt, ft, pt = merged['tray']
vt = vt - vt.min(0)
vc, fc, pc = merged['cover']
vc = vc * [1, -1, -1]
vc = vc - vc.min(0)
pickle.dump({'tray': (vt, ft, pt), 'cover': (vc, fc, pc)}, open(os.path.join(RAW, 'final.pkl'), 'wb'))


def mesh_xml(oid, name, v, f, p):
    vs = ''.join('<vertex x="%.5f" y="%.5f" z="%.5f"/>' % tuple(a) for a in v)
    ts = ''.join(('<triangle v1="%d" v2="%d" v3="%d" paint_color="8"/>' if q else '<triangle v1="%d" v2="%d" v3="%d"/>') % tuple(a) for a, q in zip(f, p))
    return '<object id="%d" name="%s" type="model"><mesh><vertices>%s</vertices><triangles>%s</triangles></mesh></object>' % (oid, name, vs, ts)


GAP = 6.0
hy = vt[:, 1].max()
x = 110 - vt[:, 0].max() / 2
y = 110 - (hy + GAP + vc[:, 1].max()) / 2
res = mesh_xml(1, '底座_下壳_v17', vt, ft, pt) + mesh_xml(2, '底座_上盖_v17', vc, fc, pc)
build = '<item objectid="1" transform="1 0 0 0 1 0 0 0 1 %.3f %.3f 0"/><item objectid="2" transform="1 0 0 0 1 0 0 0 1 %.3f %.3f 0"/>' % (x, y, x, y + hy + GAP)
model = ('<?xml version="1.0" encoding="UTF-8"?>\n<model unit="millimeter" xml:lang="zh-CN" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" '
         'xmlns:BambuStudio="http://schemas.bambulab.com/package/2021"><metadata name="Application">BambuStudio-02.07.01.62</metadata><metadata name="BambuStudio:3mfVersion">1</metadata><metadata name="Title">底座_v17_双色</metadata>'
         '<resources>%s</resources><build>%s</build></model>' % (res, build))
p3 = os.path.join(OUT, '底座_v17_双色.3mf')
with zipfile.ZipFile(p3, 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8"?>\n<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/></Types>')
    z.writestr('_rels/.rels', '<?xml version="1.0" encoding="UTF-8"?>\n<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Target="/3D/3dmodel.model" Id="rel0" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/></Relationships>')
    z.writestr('3D/3dmodel.model', model)
print('written', os.path.getsize(p3), 'bytes; painted triangles in file', model.count('paint_color="8"'))
