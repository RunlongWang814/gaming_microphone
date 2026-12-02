import os
import adsk.core
import adsk.fusion

REPO = os.path.expanduser(r'~\Desktop\游戏麦克风')   # where this repository is checked out: change it if yours is elsewhere
OUT = os.path.join(REPO, '外壳', '麦头_v5_导出')


def run(_context: str):
    app = adsk.core.Application.get()
    d = adsk.fusion.Design.cast(app.activeProduct)
    em = d.exportManager
    comp = None
    for i in range(d.rootComponent.occurrences.count):
        c = d.rootComponent.occurrences.item(i).component
        if c.name.startswith('Mic head'):
            comp = c
    names = {'Top half': '麦头_上半_v5', 'Bottom half': '麦头_下半_v5'}
    for j in range(comp.bRepBodies.count):
        b = comp.bRepBodies.item(j)
        b.isLightBulbOn = True
        if b.name in names:
            o = em.createSTLExportOptions(b, os.path.join(OUT, names[b.name] + '.stl'))
            o.meshRefinement = adsk.fusion.MeshRefinementSettings.MeshRefinementHigh
            print(b.name, 'stl', em.execute(o))
    o = em.createSTEPExportOptions(os.path.join(OUT, '麦头_v5_含电路板.step'), d.rootComponent)
    print('step', em.execute(o))
