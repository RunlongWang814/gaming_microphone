"""Gaming mic head (mic holder), v5 (2026-10-29).

v5 (user: shell further back for the 31 mm foam): front face at x 29, just behind the last part (R1 ends x 28.59),
so every part is out in the foam and the shell sits flat on the board from the front face to the J1 cavity.

v4 (user: no gap between the shell and the board where the foam sits, to avoid resonance): the front face is in the
part-free band between C4 (ends x 23.2) and C1 (starts x 24.7) and its first 1 mm is a solid wall that sits on the
board, so nothing opens into the head; the cavity over the parts is a small closed pocket over C1, R1, R4, R5 only;
from there to J1 the top half presses the board flat.

v3 (user): screws go in from the component side, so the sound-hole side (the side facing the talker) is clean.

v2 (user): the gooseneck's mic end is M8 (pocket for an M8 nut s 13, Ø8.5 hole); board 1.0 mm thick; front face moved
back 5 mm to x 25; a Ø12 cavity round the J1 solder joints (from just behind the rear notches past the board end).

Layout from 设计参考 §9 and the thread advice: the pop filter foam (Ø25 x 31, Ø10 hole) slides straight onto the
front of the mic board; this holder clamps the board's tail and carries the gooseneck. It is split along the board
plane into two halves, each printed flat on its split face (no supports):
  TOP half    (component side): pocket for the board with tabs that drop into the board's two pairs of notches,
              flat on the board everywhere, four M2 screw counterbores.
  BOTTOM half (sound-hole side, flat face presses the board): pilot holes only, outside stays clean.
Behind the board: cavity for the solder joints and wires, hex pocket for the gooseneck nut, rear wall with a hole.
The gooseneck's male thread goes through the rear wall into the nut, the shoulder clamps the wall. Halves held by
4 M2 x 8 self-tapping screws from the top half.

Frame (mm) = the mic board's KiCad STEP exported with the origin at the board tip / centre line: X from the tip (0)
to the tail (50.0), Y across (board +-5, +Y = KiCad up), Z normal (board bottom 0, top 1.0, parts on +Z).
"""
import math
import os

import adsk.core
import adsk.fusion

FOLDER = os.path.join(os.path.expanduser(r'~\Desktop\游戏麦克风'), '外壳', '脚本', '麦头_v5')   # micboard_head.step; change if the repository is elsewhere
BOARD_STEP = 'micboard_head.step'

BOARD_L, BOARD_W, BOARD_T = 50.025, 10.0, 1.0
AXIS_Z = BOARD_T / 2            # the foam centres on the board (its section 10 x 1 sets the Ø10 hole)
R_OUT = 12.5                    # Ø25, flush with the foam
X_FRONT = 29.0                  # front face = foam's rear end, 0.4 mm behind R1 (the last part); 13.5 mm behind MK2's hole
CHAMFER = 1.0
POCKET_CLR = 0.1                # board pocket clearance per side (pocket depth = board thickness 1.0)
NOTCHES = (32.0, 46.7)          # board notch centres (both long edges), notch 1.6 wide, 0.8 deep
TAB_W, TAB_TIP = 1.2, 4.4       # tabs in the notches: width along X, inner face |Y| (0.6 into the notch)
CHAMBER_X0, CHAMBER_R = 47.6, 6.0   # Ø12 cavity for J1's solder joints (pads at x 48.9) and the wire bend, from just
X_NUT0 = 57.0                       # behind the rear notch tabs to the nut pocket (7 mm behind the board end)
NUT_AF, NUT_H = 13.4, 6.8       # hex pocket: M8 nut s 13, m 6.5 (+0.4 / +0.3, as the M10 pockets), flats parallel to the split
REAR_T, THREAD_D = 2.6, 8.5     # rear wall and its hole for the gooseneck's M8 thread
X_NUT1 = X_NUT0 + NUT_H
X_REAR = X_NUT1 + REAR_T
TAPER_X0, R_REAR = 55.0, 10.0   # taper from Ø25 to Ø20 at the rear
SCREWS = [(34.5, 8.3), (34.5, -8.3), (52.5, 9.0), (52.5, -9.0)]  # M2 x 8 self-tapping, from the top half
PILOT_D, PILOT_BOT = 1.7, -5.5  # pilot hole in the bottom half, down to Z -5.5 (screw tip at Z -4.5)
CLEAR_D, HEAD_D, HEAD_Z = 2.2, 4.2, 3.5    # clearance + counterbore in the top half, head seat at Z 3.5

tbm = adsk.fusion.TemporaryBRepManager.get()


def P(x, y, z):
    return adsk.core.Point3D.create(x / 10, y / 10, z / 10)


def V(x, y, z):
    return adsk.core.Vector3D.create(x, y, z)


def box(x0, x1, y0, y1, z0, z1):
    obb = adsk.core.OrientedBoundingBox3D.create(P((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), V(1, 0, 0), V(0, 1, 0),
                                                 abs(x1 - x0) / 10, abs(y1 - y0) / 10, abs(z1 - z0) / 10)
    return tbm.createBox(obb)


def xcyl(x0, x1, r0, r1=None, y=0.0, z=AXIS_Z):
    """cylinder or cone along X"""
    return tbm.createCylinderOrCone(P(x0, y, z), r0 / 10, P(x1, y, z), (r0 if r1 is None else r1) / 10)


def zcyl(x, y, z0, z1, r):
    return tbm.createCylinderOrCone(P(x, y, z0), r / 10, P(x, y, z1), r / 10)


def xhex(af, x0, x1, y=0.0, z=AXIS_Z, rot=0):
    """hex prism along X; rot 0 = flats facing +-Z"""
    h = None
    for k in range(3):
        a = math.radians(rot + 60 * k)
        obb = adsk.core.OrientedBoundingBox3D.create(P((x0 + x1) / 2, y, z), V(1, 0, 0), V(0, math.cos(a), math.sin(a)),
                                                     abs(x1 - x0) / 10, 6.0, af / 10)
        b = tbm.createBox(obb)
        h = b if h is None else inter(h, b)
    return h


def add(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.UnionBooleanType)
    return a


def sub(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.DifferenceBooleanType)
    return a


def inter(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.IntersectionBooleanType)
    return a


def build():
    # outer shape: Ø25 cylinder, taper to Ø22 at the rear, 1 mm chamfers on both outer edges
    body = add(xcyl(X_FRONT, TAPER_X0, R_OUT), xcyl(TAPER_X0, X_REAR, R_OUT, R_REAR))
    inter(body, xcyl(X_FRONT, X_FRONT + 200, R_OUT - CHAMFER, R_OUT - CHAMFER + 200))   # 45 deg cones that
    inter(body, xcyl(X_REAR, X_REAR - 200, R_REAR - CHAMFER, R_REAR - CHAMFER + 200))   # cover the whole body
    top = inter(tbm.copy(body), box(X_FRONT - 1, X_REAR + 1, -20, 20, 0, 20))
    bot = inter(body, box(X_FRONT - 1, X_REAR + 1, -20, 20, -20, 0))

    # top half: board pocket with the notch tabs (flat on the board), screw clearance and counterbores
    hw = BOARD_W / 2 + POCKET_CLR
    pocket = box(X_FRONT - 1, BOARD_L + 0.2, -hw, hw, -1, BOARD_T)
    for x in NOTCHES:
        for s in (1, -1):
            sub(pocket, box(x - TAB_W / 2, x + TAB_W / 2, s * TAB_TIP, s * (hw + 1), -2, BOARD_T + 1))
    sub(top, pocket)
    for (x, y) in SCREWS:
        sub(top, zcyl(x, y, -1, HEAD_Z, CLEAR_D / 2))
        sub(top, zcyl(x, y, HEAD_Z, 20, HEAD_D / 2))

    # bottom half: pilot holes only
    for (x, y) in SCREWS:
        sub(bot, zcyl(x, y, PILOT_BOT, 1, PILOT_D / 2))

    # both: solder-joint / wire cavity, nut pocket, rear hole
    for half in (top, bot):
        sub(half, xcyl(CHAMBER_X0, X_NUT0 + 0.5, CHAMBER_R))
        sub(half, xhex(NUT_AF, X_NUT0, X_NUT1))
        sub(half, xcyl(X_NUT1 - 0.5, X_REAR + 1, THREAD_D / 2))
    return top, bot


def refs():
    nut = sub(xhex(13.0, X_NUT0 + 0.15, X_NUT0 + 0.15 + 6.5), xcyl(X_NUT0, X_NUT1, 3.4))
    neck = add(xcyl(X_REAR - 8.0, X_REAR, 4.0), xcyl(X_REAR, X_REAR + 5.0, 5.5))     # M8 thread 8 long + shoulder
    add(neck, xcyl(X_REAR + 5.0, X_REAR + 40.0, 4.5))                               # first 35 mm of the gooseneck
    sub(neck, xcyl(X_REAR - 10, X_REAR + 41, 2.5))
    foam = sub(xcyl(X_FRONT - 31.0, X_FRONT, 12.5), xcyl(X_FRONT - 30.0, X_FRONT + 1, 5.0))   # Ø25 x 31, Ø10 hole
    return nut, neck, foam


def run(_context: str):
    app = adsk.core.Application.get()
    for i in reversed(range(app.documents.count)):
        doc = app.documents.item(i)
        d = adsk.fusion.Design.cast(doc.products.itemByProductType('DesignProductType'))
        if d is not None and not doc.isSaved and d.attributes.itemByName('claude', 'head') is not None:
            doc.close(False)
    app.documents.add(adsk.core.DocumentTypes.FusionDesignDocumentType)
    design = adsk.fusion.Design.cast(app.activeProduct)
    design.designType = adsk.fusion.DesignTypes.ParametricDesignType
    design.fusionUnitsManager.distanceDisplayUnits = adsk.fusion.DistanceUnits.MillimeterDistanceUnits
    design.attributes.add('claude', 'head', 'v5')
    root = design.rootComponent

    # mic board (KiCad STEP, already in this frame), merged into one body
    im = app.importManager
    bo = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
    im.importToTarget2(im.createSTEPImportOptions(os.path.join(FOLDER, BOARD_STEP)), bo.component)
    found = []

    def walk(o):
        for k in range(o.bRepBodies.count):
            found.append(o.bRepBodies.item(k))
        for j in range(o.childOccurrences.count):
            walk(o.childOccurrences.item(j))
    walk(bo)
    board = None
    for b in found:
        t = tbm.copy(b)
        board = t if board is None else add(board, t)
    bo.deleteMe()

    top, bot = build()
    nut, neck, foam = refs()
    occ = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
    comp = occ.component
    comp.name = 'Mic head v5'
    bf = comp.features.baseFeatures.add()
    bf.startEdit()
    for t in (top, bot, board, nut, neck, foam):
        comp.bRepBodies.add(t, bf)
    bf.finishEdit()
    bf.name = 'Mic head v5 (script)'
    names = ['Top half', 'Bottom half', 'Mic board (ref)', 'M8 nut (ref)', 'Gooseneck end (ref)', 'Foam (ref)']
    bodies = [bf.bodies.item(k) for k in range(bf.bodies.count)]
    for b, n in zip(bodies, names):
        b.name = n
    bt, bb, brd, bnut, bneck, bfoam = bodies
    try:
        bfoam.opacity = 0.25
    except Exception:
        pass

    bbx = brd.boundingBox
    print('board  x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f' % (bbx.minPoint.x * 10, bbx.maxPoint.x * 10, bbx.minPoint.y * 10,
                                                            bbx.maxPoint.y * 10, bbx.minPoint.z * 10, bbx.maxPoint.z * 10))
    print('holder x %.1f..%.1f (%.1f long), Ø%.0f; top half %.2f cm3, bottom half %.2f cm3' % (
        X_FRONT, X_REAR, X_REAR - X_FRONT, 2 * R_OUT, bt.volume, bb.volume))
    hits = 0
    for (na, a) in (('board', brd), ('nut', bnut), ('gooseneck', bneck), ('foam', bfoam)):
        for (nb, b) in (('top', bt), ('bottom', bb)):
            t = tbm.copy(a)
            tbm.booleanOperation(t, tbm.copy(b), adsk.fusion.BooleanTypes.IntersectionBooleanType)
            if t.volume > 1e-6:
                hits += 1
                q = t.boundingBox
                print('CLASH %s with %s half: %.4f cm3 at x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f' % (
                    na, nb, t.volume, q.minPoint.x * 10, q.maxPoint.x * 10, q.minPoint.y * 10, q.maxPoint.y * 10,
                    q.minPoint.z * 10, q.maxPoint.z * 10))
    t = tbm.copy(bt)
    tbm.booleanOperation(t, tbm.copy(bb), adsk.fusion.BooleanTypes.IntersectionBooleanType)
    print('halves overlap %.5f cm3; interference check: %d clashes' % (t.volume, hits))
    app.activeViewport.fit()
