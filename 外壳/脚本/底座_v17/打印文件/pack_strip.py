# Test strip print file (single colour, 0.2 mm layers): the front slice of the cover written by teststrip.py.
#   python pack_strip.py <3MF with settings> <teststrip.stl> <output 3MF>
import json
import os
import struct
import sys
import zipfile
from collections import Counter

import numpy as np

settings, stl, out = sys.argv[1:4]
CFG = 'Metadata/project_settings.config'
name = os.path.basename(out).split('_打印')[0]
d = open(stl, 'rb').read()
n = struct.unpack('<I', d[80:84])[0]
t = np.frombuffer(d, dtype=[('n', '<3f4'), ('v', '<9f4'), ('a', '<u2')], count=n, offset=84)['v'].reshape(-1, 3, 3).astype(float)
t = np.round(t * [1, -1, -1], 5)                                    # top face on the bed, as the cover is printed
v, idx = np.unique(t.reshape(-1, 3), axis=0, return_inverse=True)
f = idx.reshape(-1, 3)
f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 2] != f[:, 0])]
e = Counter(map(tuple, np.vstack([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])))
bad = sum(1 for (a, b), k in e.items() if k != 1 or e.get((b, a), 0) != 1)
assert bad == 0, '%d bad edges' % bad
v = v - v.min(0)
mx, my = v.max(0)[:2]
m = ('<?xml version="1.0" encoding="UTF-8"?>\n<model unit="millimeter" xml:lang="zh-CN" '
     'xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02" xmlns:BambuStudio="http://schemas.bambulab.com/package/2021">'
     '<metadata name="Application">BambuStudio-02.07.01.62</metadata><metadata name="BambuStudio:3mfVersion">1</metadata>'
     '<metadata name="Title">%s</metadata><resources><object id="2" name="%s" type="model"><mesh><vertices>' % (name, name)
     + ''.join('<vertex x="%.5f" y="%.5f" z="%.5f"/>' % tuple(p) for p in v) + '</vertices><triangles>'
     + ''.join('<triangle v1="%d" v2="%d" v3="%d"/>' % tuple(p) for p in f) + '</triangles></mesh></object></resources>'
     '<build><item objectid="2" transform="1 0 0 0 1 0 0 0 1 %.3f %.3f 0" printable="1"/></build></model>' % (110 - mx / 2, 110 - my / 2))
with zipfile.ZipFile(settings) as a, zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as b:
    cfg = json.loads(a.read(CFG))
    cfg['layer_height'] = '0.2'
    b.writestr('[Content_Types].xml', a.read('[Content_Types].xml'))
    b.writestr('_rels/.rels', a.read('_rels/.rels'))
    b.writestr('3D/3dmodel.model', m)
    b.writestr(CFG, json.dumps(cfg, ensure_ascii=False))
print('strip', v.max(0), len(f), 'triangles ->', out)
