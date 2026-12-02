import os
import tempfile
import adsk.core
import adsk.fusion

REPO = os.path.expanduser(r'~\Desktop\游戏麦克风')   # where this repository is checked out: change it if yours is elsewhere
RAW = os.path.join(tempfile.gettempdir(), 'rawbase17')     # intermediate STL meshes
OUT = os.path.join(REPO, '外壳', '底座_v17_导出')


def run(_context: str):
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(RAW, exist_ok=True)
    app = adsk.core.Application.get()
    d = adsk.fusion.Design.cast(app.activeProduct)
    print('tag', d.attributes.itemByName('claude', 'base').value)
    em = d.exportManager
    root = d.rootComponent
    comps = {root.occurrences.item(i).component.name: root.occurrences.item(i).component for i in range(root.occurrences.count)}
    enc = comps['Base enclosure v17']
    mb = comps['Main board (merged)']
    lb = comps['LED board (merged)']
    want = [(enc, 'Tray', 'tray'), (enc, 'Cover', 'cover'), (enc, 'Tray inlay', 'tray_inlay'), (enc, 'Cover inlay', 'cover_inlay'),
            (mb, 'Main board (merged)', 'mainboard'), (lb, 'LED board (merged)', 'ledboard')]
    for c, n, f in want:
        o = em.createSTLExportOptions(c.bRepBodies.itemByName(n), os.path.join(RAW, f + '.stl'))
        o.meshRefinement = adsk.fusion.MeshRefinementSettings.MeshRefinementHigh
        print(n, em.execute(o))
    print('board step', em.execute(em.createSTEPExportOptions(os.path.join(OUT, '主板_含元件.step'), mb)))
    print('asm step', em.execute(em.createSTEPExportOptions(os.path.join(OUT, '底座_v17_装配_含主板灯板.step'), root)))
