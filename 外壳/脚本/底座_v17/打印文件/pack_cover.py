# Cover-only print file: takes the cover out of the two-colour 3MF and adds slicer settings from a 3MF saved by Bambu Studio.
#   python pack_cover.py <3MF with settings> <two-colour 3MF> <output 3MF>
import json
import re
import sys
import zipfile

settings, src, out = sys.argv[1:4]
CFG = 'Metadata/project_settings.config'
cfg = json.loads(zipfile.ZipFile(settings).read(CFG))
cfg['wipe_tower_x'], cfg['wipe_tower_y'] = ['185'], ['90']          # clear of the cover in the middle of the bed
cfg['detect_thin_wall'] = '0'          # on, it leaves holes in the painted letters
with zipfile.ZipFile(src) as a:
    m = a.read('3D/3dmodel.model').decode()
    title = re.search(r'<metadata name="Title">([^<]*)<', m).group(1)
    m, n1 = re.subn(r'<object id="1" .*?</object>', '', m, count=1, flags=re.S)      # object 1 is the tray
    m, n2 = re.subn(r'<item objectid="1"[^>]*/>', '', m, count=1)
    vs = re.findall(r'<vertex x="([^"]+)" y="([^"]+)"', m)
    mx, my = max(float(v[0]) for v in vs), max(float(v[1]) for v in vs)
    m, n3 = re.subn(r'(<item objectid="2" transform="1 0 0 0 1 0 0 0 1 )[^"]*"',
                    lambda k: '%s%.3f %.3f 0"' % (k.group(1), 110 - mx / 2, 110 - my / 2), m)
    m = m.replace(title, title.replace('双色', '上盖'))
    assert (n1, n2, n3) == (1, 1, 1) and m.count('<object ') == 1, (n1, n2, n3)
    with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as b:
        for i in a.infolist():
            b.writestr(i, m if i.filename.endswith('3dmodel.model') else a.read(i.filename))
        b.writestr(CFG, json.dumps(cfg, ensure_ascii=False))
print('cover %.1f x %.1f mm, %d painted triangles -> %s' % (mx, my, m.count('paint_color'), out))
