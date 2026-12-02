import os, struct, tempfile
import adsk.core, adsk.fusion
RAW = os.path.join(tempfile.gettempdir(), 'rawbase17')     # same folder as 涂色/export_base.py
X_END = 9.0


def run(_context: str):
    d = adsk.fusion.Design.cast(adsk.core.Application.get().activeProduct)
    print('tag', d.attributes.itemByName('claude', 'base').value)
    enc = [o.component for o in d.rootComponent.occurrences if o.component.name == 'Base enclosure v17'][0]
    tbm = adsk.fusion.TemporaryBRepManager.get()
    t = tbm.copy(enc.bRepBodies.itemByName('Cover'))
    tbm.booleanOperation(t, tbm.copy(enc.bRepBodies.itemByName('Cover inlay')), adsk.fusion.BooleanTypes.UnionBooleanType)
    c = adsk.core.Point3D.create((X_END - 50) / 10, -3.0, 1.0)
    bx = tbm.createBox(adsk.core.OrientedBoundingBox3D.create(c, adsk.core.Vector3D.create(1, 0, 0), adsk.core.Vector3D.create(0, 1, 0), 10, 10, 10))
    tbm.booleanOperation(t, bx, adsk.fusion.BooleanTypes.IntersectionBooleanType)
    a, b = t.boundingBox.minPoint, t.boundingBox.maxPoint
    print('strip', [round(v * 10, 2) for v in (a.x, b.x, a.y, b.y, a.z, b.z)], 'lumps', t.lumps.count, 'vol cm3', round(t.volume, 3))
    k = t.meshManager.createMeshCalculator()
    k.surfaceTolerance = 0.001
    m = k.calculate()
    p = m.nodeCoordinatesAsDouble
    i = m.nodeIndices
    n = len(i) // 3
    with open(os.path.join(RAW, 'teststrip.stl'), 'wb') as f:
        f.write(b'\0' * 80 + struct.pack('<I', n))
        for q in range(n):
            f.write(struct.pack('<3f', 0, 0, 0))
            for v in i[3 * q:3 * q + 3]:
                f.write(struct.pack('<3f', *(p[3 * v + s] * 10 for s in range(3))))
            f.write(b'\0\0')
    print('triangles', n)
