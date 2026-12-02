"""Gaming mic base enclosure, v17 (2026-11-29), Fusion API script run through Fusion's MCP server.

The top is plain by default. To put your own words on it, trace them with labels_v14.py (TOP list), paste the
result into GLYPHS below and set TOP_LABEL to its key; it is cut as a second-colour inlay like the other labels.

v17 (user, v16 printed: only the resistors and the lower half of the LEDs show): the LED centres are at the upper edge
of the v16 window, Z 16.95 (that also puts the whole LED below the v15 window, which the user saw as too high), so
LED_DROP is 3.6. Only the cover changed.

v16 (user, from the real unit: the LED slots have to come down to where the coloured legend row is): LED windows,
diffuser recess and legend row move down together by LED_DROP, so the windows are centred on Z 15.0, the old legend
row. The real LED board sits that much lower than in the model (8.5 mm socket, KiCad angled header: drop 0), so the
real header differs; the reference LED board is drawn LED_DROP lower and its pins then run through the socket and the
main board. The LEDs are fully visible for a drop of LED_DROP +/- 1.15. Only the cover changed.

v15: the cover can be put on. The v14 front posts sat under the LED board and were clear of it only once closed:
coming down from above they hit the board. They now stand behind the LED board, tied to the side walls and the top.
Only X >= 2.5 is free there, too narrow for an M3 insert, so the two front screws are M2 x 8 self-tapping screws
whose axis is 0.5 mm behind the centre of the 3.2 mm board hole. The back posts keep M3 inserts. The front wall of
cover and tray is 1.5 mm further out (LED board solder tails); gooseneck and top label stay where they were.
New check: the cover is swept down over the boards and the tray.

v14: the top label is smaller, 6 mm cap height instead of 8, same centre.

v13: the v12 cardioid's straight slot no longer read as a heart. It is now drawn from tangent arcs: a round top, two
round lobes and a round tip, stretched 1.2 x in height, so the notch sides are the lobes' own curves.

v12: the cardioid icon printed like the omni circle: its cusp is too shallow and narrow for a 0.42 mm line, so
slicing filled it in. The cusp is now a slot NOTCH mm deep, wide enough for the main colour.

v11: labels redrawn for a 0.4 mm nozzle. Slicing v10 showed gaps narrower than one 0.42 mm line fill in, so letters
merged. Wall labels are now polygons from labels_v11.py (Bahnschrift, cap 3.2 mm, 0.6 mm between letters, M N W
wider), the status icons use 0.55 mm strokes and 0.6 mm gaps, and the top can carry a label in front of the
gooseneck (TOP_LABEL).

v10: the cover now closes. The ties from the front posts to the front wall ran through the rebate and into the
tray lip (10.6 mm3 of overlap); below the rebate top they now stop CLR short of the lip. The posts stop BOARD_CLR
above the split: the real board is 1.6 mm thick, not the 1.52 of its STEP body, so the walls close before the posts
land on it. Added a tray / cover overlap check.

v9: two-colour labels. Every label is cut 1.0 mm into the outer walls and the removed material is kept as
separate bodies, "Cover inlay" and "Tray inlay", that fill the recesses flush: load each shell together with its
inlay as one object of two parts in the slicer and give the inlay the second filament. Front: one legend row under
the LED windows - a long wedge under the level meter (a point under D1, the quietest, 3 mm tall under D12, the
loudest) and icons for the status lights D13 / D14 / D15: mic = capture, mic with a slash = mute, noisy zigzag
turning into a clean sine = denoise. Right side: tapered clockwise arrow over the knob (thin = quieter, thick =
louder) with GAIN under the knob; DENOISE and MUTE over the buttons; MODE over the switch and omni / cardioid /
supercardioid icons under it (front to back = pin-1 end, middle, pin-4 end of SW5). Back: POWER over the switch,
filled dot = ON (lever towards SW6 pin 1) and hollow ring = OFF under it. RV1 pin 1 is 3.3 V and pin 3 GND:
clockwise lowers the wiper voltage, so the firmware maps a lower reading to more gain.

v4: the boards are each merged into one body (main board with USB-C, pot and SW4; LED board). The weight is
8 M10 nuts (GB/T 6170, s = 16, m = 8.4, ~11 g each), two at each corner, in hex pockets in the tray floor that
open to the inside; cover them with polyimide (Kapton) tape. No nuts in the cover. Gooseneck hole and nut pocket
at the centre of the top; the reset pin hole is gone. Floor 10.3 mm thick, base 41.5 mm tall, screws M3 x 16.

v3: no steel plate; the weight is 17 M12 nuts (GB/T 6170, s = 18, m = 10.8, ~15.9 g each) sealed inside the
plastic: 10 in pockets in the tray floor under the board, 7 in a cassette under the cover's top. The pockets are
closed by a 1.2 mm skin printed over them after a pause (drop the nuts in at the pause height), so no metal can
reach the board. Floor 13.9 mm thick, base 45.1 mm tall, screws M3 x 20 (counterbore 5 mm).

v2: USB-C opening centred on the datasheet value (shell 0.70 mm above the PCB, 2.56 mm tall -> centre 1.98 mm
above the board, was 1.63); the three parts KiCad has no 3D model for are now in the assembly and the clash check:
vendor STEP models for J1 (HRO TYPE-C-31-M-12) and RV1 (RK09K1110-K25, 25 mm shaft; pins put on the pads, which puts
its shaft axis 6.5 mm above the board as in the datasheet), and a datasheet outline for SW4 (XKB TS-1187A).

Frame (mm): the KiCad STEP frame of the main board. X = along the board, 0 = front edge (LED board side),
84 = back edge (USB-C); Y = 0 at the board's upper edge (base left side) down to -60 (base right side, where the
knob and buttons are); Z = 0 at the underside of the board, board top at 1.52.

Two printed parts: TRAY (floor with nut pockets, standoffs, lower walls) and COVER (upper walls, top, gooseneck nut
pocket). Four M3 screws go up from the bottom through the tray standoffs and the board's mounting holes into
heat-set inserts in the cover posts, clamping the board. The split is at the board's top surface; every part
that sticks out through a wall sits in a notch of the cover that is closed underneath by a tab on the tray.
"""
import math
import os

import adsk.core
import adsk.fusion

REPO = os.path.expanduser(r'~\Desktop\游戏麦克风')   # where this repository is checked out: change it if yours is elsewhere
FOLDER = os.path.join(REPO, '外壳', '脚本', '参考模型')      # mainboard_full.step, ledboard_full.step
MODELS = os.path.join(REPO, '电路板', '厂家3D模型')          # vendor STEP models (USB-C socket, pot)
TOP_LABEL = None        # key in GLYPHS of an optional label on the top, e.g. a name; None = plain top
USB_STEP = os.path.join(MODELS, 'TYPE-C-31-M-12--3DModel-STEP-56544.STEP')
POT_STEP = os.path.join(MODELS, 'RK09K1110-K25-C1-B103.stp')

# ---------------- parameters (mm)
WALL = 2.4
GAP = 0.5                       # board edge -> wall, sides and back
FRONT_IN = -3.0                 # inner face of the front wall (LED tops at X = -0.87; J1's solder tails need the rest)
CAV_X = (FRONT_IN, 84.0 + GAP)
CAV_Y = (-60.0 - GAP, 0.0 + GAP)
R_OUT = 4.0                     # outer vertical corner radius
TOP_IN, TOP_T = 25.0, 2.6       # LED board top is at Z = 24.15
# weight: M10 nuts in hex pockets in the floor, open to the inside, two next to each corner post (found by a search
# that keeps 1.2 mm of plastic to the posts, the screw counterbores, the walls and each other). (x, y, hex rotation)
NUT_W_AF, NUT_W_H, NUT_W_HOLE, NUT_W_G = 16.0, 8.4, 10.0, 11.0
POCKET_CLR, POCKET_EXTRA_H = 0.4, 0.3
FLOOR_TOP = -3.6                # board underside 3.6 mm above the floor (lowest THT pins at -2.4)
FLOOR_BOTTOM_SKIN = 1.6
FLOOR_T = NUT_W_H + POCKET_EXTRA_H + FLOOR_BOTTOM_SKIN
FLOOR_NUTS = [(8.0, -16.5, 30), (25.5, -9.0, 0), (75.5, -16.5, 30), (58.0, -9.0, 0),
              (9.0, -43.0, 0), (24.5, -51.5, 0), (75.5, -43.0, 30), (58.5, -51.5, 0)]
Z_BOT, Z_TOP = FLOOR_TOP - FLOOR_T, TOP_IN + TOP_T
SPLIT = 1.52                    # board top surface
LIP_W, LIP_H = 1.0, 1.5         # tray lip (inner part of the wall) / cover rebate gets +0.2
HOLES = [(4.0, -4.0), (80.0, -4.0), (4.0, -56.0), (80.0, -56.0)]
POST_R = 3.5
INSERT_D, INSERT_DEPTH = 4.0, 6.0      # M3 heat-set insert
SCREW_D, CBORE_D, CBORE_H = 3.4, 6.5, 5.0      # M3 x 16 from below
# front posts: behind the LED board (rear face X = 1.84..1.93, ends at Y = -2 / -58), J1 / J5 start at Y = -8.1 / -51.3
FPOST_X = (2.5, 7.5)
FPOST_Y = {-4.0: -7.0, -56.0: -53.0}           # board hole Y -> inner side of the post (the other side is the wall)
FSCREW_X = 4.5                  # M2 in the 3.2 mm board hole at X = 4: 0.5 mm back, 1.15 mm of plastic in front of it
FPILOT_D, FPILOT_TOP = 1.7, 12.0               # M2 self-tapping
# tray, for M2 x 8 pan head (head 4.0 +0/-0.3, PZ1): clearance, head bore, start of the 45 degree conical seat. The
# head rests in the cone at about Z = -1.8, the tip is at 6.2 = 4.5 mm in the post. Below FWIDE_Z the bore opens to
# FWIDE_D so that a PZ1 driver shaft (4.5..5 mm) reaches the screw
FSCREW_D, FCBORE_D, FSEAT_Z = 2.4, 4.4, -2.0
FWIDE_D, FWIDE_Z = 6.0, -5.5
FPOST_CHAMFER = (0.5, 1.5)      # lead-in on the post's lower front edge (X, Z)
NUT_AF, NUT_H = 16.4, 8.7       # gooseneck nut pocket: standard M10 hex nut (s 16, m 8.4) + 0.4 / 0.3 clearance
GOOSENECK_D = 10.5
PIN_D = 1.6                     # BOOT pin hole (back)
CLR = 0.2                       # tab-to-notch clearance per side
BOARD_CLR = 0.18                # cover posts -> split: 1.6 mm board + 0.1 mm play over the STEP body's 1.52

# parts that stick out through the walls (from the board STEP, measured in Fusion)
RIGHT_ROUND = [  # (name, X centre, Z centre, hole diameter)
    ('SW2 denoise', 36.83, 5.10, 4.0),
    ('SW1 mute', 51.35, 5.10, 4.0),
    ('RV1 gain', 17.72, SPLIT + 6.5, 7.0),        # RK09K1110A0J: shaft centre H = 6.5 mm above the PCB (datasheet)
]
RIGHT_RECT = [('SW5 mode', (64.2, 71.0), (2.8, 5.6))]          # lever travel 64.6..70.6, lever Z 3.2..5.2
BACK_RECT = [('SW6 power', (-45.8, -41.0), (2.8, 5.6))]        # lever travel Y -45.4..-41.4
USB = (-30.5, SPLIT + 0.70 + 2.56 / 2, 12.8, 7.2)   # Y centre, Z centre, width, height of the plug opening
BOOT = (-21.2, 2.2)
LED_WINDOWS = [(-18.0, -10.9), (-51.0, -21.1)]   # status lights / level meter, Y ranges
LED_DROP = 3.6                          # LED board sits this much lower than in the model (see above)
LED_Z = (18.6 - LED_DROP, 22.5 - LED_DROP)
DIFFUSER = 1.5                          # inner recess around the windows for a 1 mm diffuser strip

tbm = adsk.fusion.TemporaryBRepManager.get()


def P(x, y, z):
    return adsk.core.Point3D.create(x / 10, y / 10, z / 10)


def box(x0, x1, y0, y1, z0, z1):
    c = P((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
    obb = adsk.core.OrientedBoundingBox3D.create(c, adsk.core.Vector3D.create(1, 0, 0), adsk.core.Vector3D.create(0, 1, 0),
                                                 abs(x1 - x0) / 10, abs(y1 - y0) / 10, abs(z1 - z0) / 10)
    return tbm.createBox(obb)


def cyl(p0, p1, r):
    return tbm.createCylinderOrCone(P(*p0), r / 10, P(*p1), r / 10)


def add(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.UnionBooleanType)
    return a


def sub(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.DifferenceBooleanType)
    return a


def inter(a, b):
    tbm.booleanOperation(a, b, adsk.fusion.BooleanTypes.IntersectionBooleanType)
    return a


def rbox(x0, x1, y0, y1, z0, z1, r):
    b = box(x0 + r, x1 - r, y0, y1, z0, z1)
    add(b, box(x0, x1, y0 + r, y1 - r, z0, z1))
    for x in (x0 + r, x1 - r):
        for y in (y0 + r, y1 - r):
            add(b, cyl((x, y, z0), (x, y, z1), r))
    return b


def hexprism(cx, cy, af, z0, z1, rot=0):
    h = None
    for k in range(3):
        a = math.radians(rot + 60 * k)
        c = P(cx, cy, (z0 + z1) / 2)
        obb = adsk.core.OrientedBoundingBox3D.create(c, adsk.core.Vector3D.create(math.cos(a), math.sin(a), 0),
                                                     adsk.core.Vector3D.create(-math.sin(a), math.cos(a), 0),
                                                     6.0, af / 10, (z1 - z0) / 10)
        b = tbm.createBox(obb)
        h = b if h is None else inter(h, b)
    return h


def cavity(grow, z0, z1):
    r_in = R_OUT - WALL
    return rbox(CAV_X[0] - grow, CAV_X[1] + grow, CAV_Y[0] - grow, CAV_Y[1] + grow, z0, z1, r_in + grow)


def run(_context: str):
    app = adsk.core.Application.get()
    app.documents.add(adsk.core.DocumentTypes.FusionDesignDocumentType)
    design = adsk.fusion.Design.cast(app.activeProduct)
    design.designType = adsk.fusion.DesignTypes.ParametricDesignType
    design.fusionUnitsManager.distanceDisplayUnits = adsk.fusion.DistanceUnits.MillimeterDistanceUnits
    root = design.rootComponent

    # ---- reference boards: main board as exported, LED board standing in J5 with the LEDs facing -X
    design.attributes.add('claude', 'base', 'v17')
    im = app.importManager
    mb = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
    mb.component.name = 'Main board (ref)'
    im.importToTarget2(im.createSTEPImportOptions(os.path.join(FOLDER, 'mainboard_full.step')), mb.component)
    m = adsk.core.Matrix3D.create()
    m.setWithCoordinateSystem(P(1.84, -2.0, 24.15 - LED_DROP), adsk.core.Vector3D.create(0, -1, 0),
                              adsk.core.Vector3D.create(0, 0, 1), adsk.core.Vector3D.create(-1, 0, 0))
    lb = root.occurrences.addNewComponent(m)          # placed by its creation transform, so it survives recompute
    lb.component.name = 'LED board (ref)'
    im.importToTarget2(im.createSTEPImportOptions(os.path.join(FOLDER, 'ledboard_full.step')), lb.component)

    # ---- shell
    x0o, x1o = CAV_X[0] - WALL, CAV_X[1] + WALL
    y0o, y1o = CAV_Y[0] - WALL, CAV_Y[1] + WALL
    shell = rbox(x0o, x1o, y0o, y1o, Z_BOT, Z_TOP, R_OUT)
    sub(shell, cavity(0, FLOOR_TOP, TOP_IN))
    tray = inter(tbm.copy(shell), box(x0o - 5, x1o + 5, y0o - 5, y1o + 5, Z_BOT - 5, SPLIT))
    cover = inter(shell, box(x0o - 5, x1o + 5, y0o - 5, y1o + 5, SPLIT, Z_TOP + 5))

    # ---- tray: lip, standoffs, screw holes
    lip = sub(cavity(LIP_W, SPLIT - 0.01, SPLIT + LIP_H), cavity(0, SPLIT - 1, SPLIT + LIP_H + 1))
    add(tray, lip)
    for (x, y) in HOLES:
        xs = x if x > 40 else FSCREW_X      # front standoffs are centred on the M2 screw
        add(tray, cyl((xs, y, FLOOR_TOP - 0.5), (xs, y, 0), POST_R))
    for (x, y) in HOLES:
        if x > 40:
            sub(tray, cyl((x, y, Z_BOT - 1), (x, y, 0.5), SCREW_D / 2))
            sub(tray, cyl((x, y, Z_BOT - 1), (x, y, Z_BOT + CBORE_H), CBORE_D / 2))
        else:
            sub(tray, cyl((FSCREW_X, y, Z_BOT - 1), (FSCREW_X, y, 0.5), FSCREW_D / 2))
            sub(tray, cyl((FSCREW_X, y, Z_BOT - 1), (FSCREW_X, y, FSEAT_Z), FCBORE_D / 2))
            # conical steps: they print without support (a flat roof in this narrow, deep bore gets support)
            dr = (FCBORE_D - FSCREW_D) / 2
            sub(tray, tbm.createCylinderOrCone(P(FSCREW_X, y, FSEAT_Z), FCBORE_D / 20, P(FSCREW_X, y, FSEAT_Z + dr), FSCREW_D / 20))
            dw = (FWIDE_D - FCBORE_D) / 2
            sub(tray, cyl((FSCREW_X, y, Z_BOT - 1), (FSCREW_X, y, FWIDE_Z - dw), FWIDE_D / 2))
            sub(tray, tbm.createCylinderOrCone(P(FSCREW_X, y, FWIDE_Z - dw), FWIDE_D / 20, P(FSCREW_X, y, FWIDE_Z), FCBORE_D / 20))

    # ---- cover: rebate for the lip, posts, nut boss at the centre of the top
    sub(cover, cavity(LIP_W + CLR, SPLIT - 1, SPLIT + LIP_H + 0.1))
    post_z0, rebate_top = SPLIT + BOARD_CLR, SPLIT + LIP_H + 0.1
    for (x, y) in HOLES:
        if x > 40:      # back posts run up to the top
            add(cover, cyl((x, y, post_z0), (x, y, TOP_IN + 0.5), POST_R))
        else:           # front posts: behind the LED board, from the top down, tied to the side wall
            yi = FPOST_Y[y]
            s = 1 if y > -30 else -1
            yw = CAV_Y[1] if s > 0 else CAV_Y[0]
            fp = box(FPOST_X[0], FPOST_X[1], min(yi, yw + 0.5 * s), max(yi, yw + 0.5 * s), rebate_top, TOP_IN + 0.5)
            # beside the tray lip it stays CLR inside the lip's inner face
            add(fp, box(FPOST_X[0], FPOST_X[1], min(yi, yw - CLR * s), max(yi, yw - CLR * s), post_z0, rebate_top + 0.01))
            cx, cz = FPOST_CHAMFER
            L = math.hypot(cx, cz)
            u = adsk.core.Vector3D.create(-cx / L, 0, cz / L)          # up the chamfer face
            w = adsk.core.Vector3D.create(-cz / L, 0, -cx / L)         # out of the post
            T = 2.0
            c = P(FPOST_X[0] + cx / 2 + w.x * T / 2, (yi + yw) / 2, post_z0 + cz / 2 + w.z * T / 2)
            sub(fp, tbm.createBox(adsk.core.OrientedBoundingBox3D.create(c, u, w, 1.0, T / 10, 2.0)))
            add(cover, fp)
            sub(cover, cyl((FSCREW_X, y, SPLIT - 1), (FSCREW_X, y, FPILOT_TOP), FPILOT_D / 2))
    for (x, y) in HOLES:
        if x > 40:
            sub(cover, cyl((x, y, SPLIT - 1), (x, y, SPLIT + INSERT_DEPTH), INSERT_D / 2))

    # ---- weight: M10 nut pockets in the floor, open to the inside (nut tops 0.3 mm under the floor, tape over them)
    pk_af, pk_h = NUT_W_AF + POCKET_CLR, NUT_W_H + POCKET_EXTRA_H
    for (x, y, rot) in FLOOR_NUTS:
        sub(tray, hexprism(x, y, pk_af, FLOOR_TOP - pk_h, FLOOR_TOP + 1, rot))
    nx, ny = 41.5, (y0o + y1o) / 2      # gooseneck: kept at the v4..v14 place (the top's centre before the front moved)
    add(cover, cyl((nx, ny, TOP_IN - NUT_H), (nx, ny, TOP_IN + 0.5), NUT_AF / math.sqrt(3) + 2.8))
    sub(cover, hexprism(nx, ny, NUT_AF, TOP_IN - NUT_H - 1, TOP_IN))
    sub(cover, cyl((nx, ny, TOP_IN - 1), (nx, ny, Z_TOP + 1), GOOSENECK_D / 2))

    # ---- front: LED windows with an inner recess for a diffuser strip
    for (ya, yb) in LED_WINDOWS:
        sub(cover, box(x0o - 1, FRONT_IN + 0.5, ya, yb, LED_Z[0], LED_Z[1]))
        sub(cover, box(FRONT_IN - 1.0, FRONT_IN + 0.5, ya - DIFFUSER, yb + DIFFUSER, LED_Z[0] - DIFFUSER, LED_Z[1] + DIFFUSER))

    # ---- right wall: notches in the cover, tabs on the tray that close them from below
    yw0, yw1 = y0o - 1, CAV_Y[0] + 0.7                 # through the right wall
    for (name, x, z, d) in RIGHT_ROUND:
        r = d / 2
        sub(cover, add(box(x - r, x + r, yw0, yw1, SPLIT - 1, z), cyl((x, yw0, z), (x, yw1, z), r)))
        tab = box(x - r + CLR, x + r - CLR, y0o, CAV_Y[0], SPLIT - 0.01, z)
        add(tray, sub(tab, cyl((x, yw0, z), (x, yw1, z), r)))
    for (name, (xa, xb), (za, zb)) in RIGHT_RECT:
        sub(cover, box(xa, xb, yw0, yw1, SPLIT - 1, zb))
        add(tray, box(xa + CLR, xb - CLR, y0o, CAV_Y[0], SPLIT - 0.01, za))
        pocket = box(xa - 3, xb + 3, y0o - 1, y0o + 1.4, SPLIT - 1, zb + 2)   # lever only reaches the wall face
        sub(cover, tbm.copy(pocket))
        sub(tray, pocket)

    # ---- back wall: SW6 lever notch + pocket, USB-C opening, BOOT pin hole
    xw0, xw1 = CAV_X[1] - 0.7, x1o + 1
    for (name, (ya, yb), (za, zb)) in BACK_RECT:
        sub(cover, box(xw0, xw1, ya, yb, SPLIT - 1, zb))
        add(tray, box(CAV_X[1], x1o, ya + CLR, yb - CLR, SPLIT - 0.01, za))
        pocket = box(x1o - 1.4, x1o + 1, ya - 3, yb + 3, SPLIT - 1, zb + 2)
        sub(cover, tbm.copy(pocket))
        sub(tray, pocket)
    uy, uz, uw, uh = USB
    usb = box(xw0, xw1, uy - uw / 2, uy + uw / 2, uz - uh / 2, uz + uh / 2)
    sub(cover, tbm.copy(usb))
    sub(tray, usb)
    by, bz = BOOT
    sub(cover, cyl((xw0, by, bz), (xw1, by, bz), PIN_D / 2))
    sub(tray, cyl((xw0, by, bz), (xw1, by, bz), PIN_D / 2))

    # ---- put the bodies into the design
    occ = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
    comp = occ.component
    comp.name = 'Base enclosure v17'
    bf = comp.features.baseFeatures.add()
    bf.startEdit()
    bt = comp.bRepBodies.add(tray, bf)
    bc = comp.bRepBodies.add(cover, bf)
    nuts = None
    for (x, y, rot) in FLOOR_NUTS:
        z0 = FLOOR_TOP - pk_h
        n = sub(hexprism(x, y, NUT_W_AF, z0, z0 + NUT_W_H, rot), cyl((x, y, z0 - 1), (x, y, z0 + NUT_W_H + 1), NUT_W_HOLE / 2))
        nuts = n if nuts is None else add(nuts, n)
    plate = comp.bRepBodies.add(nuts, bf)
    bf.finishEdit()
    bf.name = 'Base v17 (script)'
    bt, bc, plate = bf.bodies.item(0), bf.bodies.item(1), bf.bodies.item(2)
    bt.name, bc.name, plate.name = 'Tray', 'Cover', 'Weights 8x M10 nut (ref)'

    print('outer size  X %.1f  Y %.1f  Z %.1f mm' % (x1o - x0o, y1o - y0o, Z_TOP - Z_BOT))
    print('tray  volume %.1f cm3, cover volume %.1f cm3' % (bt.volume, bc.volume))
    # tray / cover fit: no overlap as modelled, and none with the cover pushed 0.15 mm sideways (lifted 0.01 off the seam)
    for (dx, dy, dz) in ((0, 0, 0), (0.15, 0, 0.01), (-0.15, 0, 0.01), (0, 0.15, 0.01), (0, -0.15, 0.01)):
        moved = tbm.copy(bc)
        mt = adsk.core.Matrix3D.create()
        mt.translation = adsk.core.Vector3D.create(dx / 10, dy / 10, dz / 10)
        tbm.transform(moved, mt)
        tbm.booleanOperation(moved, tbm.copy(bt), adsk.fusion.BooleanTypes.IntersectionBooleanType)
        print('tray / cover overlap, cover moved (%.2f, %.2f, %.2f): %.4f mm3' % (dx, dy, dz, moved.volume * 1000))
    print('nuts: %d x M10 x %.1f g = %.0f g; gooseneck hole at (%.1f, %.1f)' % (len(FLOOR_NUTS), NUT_W_G,
          len(FLOOR_NUTS) * NUT_W_G, nx, ny))

    # ---- labels and symbols, two-colour (v9): sketch + cut into the outer faces of cover and tray; the removed
    # material becomes the second-colour inlay bodies at the end of this block
    ENGRAVE = 1.0          # recess depth = inlay thickness: a 1 mm deep island per layer prints reliably
    pre = [(bc, tbm.copy(bc)), (bt, tbm.copy(bt))]      # shells before any label is cut
    VI = adsk.core.ValueInput.createByReal
    feats = comp.features

    def wall_sketch(base_plane, axis, value):
        pi = comp.constructionPlanes.createInput()
        pi.setByOffset(base_plane, VI(value / 10))
        pl = comp.constructionPlanes.add(pi)
        if abs(getattr(pl.geometry.origin, axis) * 10 - value) > 0.01:      # offset went the other way
            pl.deleteMe()
            pi = comp.constructionPlanes.createInput()
            pi.setByOffset(base_plane, VI(-value / 10))
            pl = comp.constructionPlanes.add(pi)
        pl.isLightBulbOn = False
        return comp.sketches.add(pl)

    def cut(objs):
        ei = feats.extrudeFeatures.createInput(objs, adsk.fusion.FeatureOperations.CutFeatureOperation)
        ei.setSymmetricExtent(VI(2 * ENGRAVE / 10), True)
        ei.participantBodies = [bc, bt]
        return feats.extrudeFeatures.add(ei)

    def polygon(sk, mpt, pts):
        lines = sk.sketchCurves.sketchLines
        sp = [sk.modelToSketchSpace(mpt(u, v)) for (u, v) in pts]
        first = prev = lines.addByTwoPoints(sp[0], sp[1])
        for q in sp[2:]:
            prev = lines.addByTwoPoints(prev.endSketchPoint, q)
        lines.addByTwoPoints(prev.endSketchPoint, first.startSketchPoint)

    def all_profiles(sk):
        c = adsk.core.ObjectCollection.create()
        for k in range(sk.profiles.count):
            c.add(sk.profiles.item(k))
        return c

    # generated by labels_v14.py: name -> (width, height, [(hole, loop)]), s to the viewer's right, t up, mm
    GLYPHS = {
        'DENOISE': (15.93, 3.26, [
            (False, [(0.85, -1.625), (0.73, -1.607), (0.59, -1.567), (0.48, -1.518), (0.37, -1.448), (0.207, -1.285), (0.137, -1.175), (0.087, -1.065), (0.047, -0.925), (0.025, -0.765), (0.027, 0.795), (0.067, 1.005), (0.136, 1.175), (0.238, 1.325), (0.37, 1.449), (0.52, 1.538), (0.69, 1.598), (0.88, 1.629), (1.11, 1.628), (1.25, 1.608), (1.39, 1.569), (1.6, 1.458), (1.7, 1.373), (1.784, 1.275), (1.852, 1.165), (1.903, 1.045), (1.944, 0.885), (1.963, 0.675), (1.954, -0.815), (1.913, -1.015), (1.84, -1.185), (1.744, -1.325), (1.6, -1.458), (1.44, -1.548), (1.25, -1.608), (1.08, -1.629)]),
            (False, [(4.5, -1.625), (4.33, -1.598), (4.2, -1.558), (4.07, -1.497), (3.965, -1.425), (3.85, -1.31), (3.777, -1.205), (3.708, -1.055), (3.677, -0.925), (4.14, -0.736), (4.207, -0.885), (4.268, -0.975), (4.33, -1.036), (4.41, -1.089), (4.51, -1.128), (4.62, -1.146), (4.72, -1.146), (4.85, -1.127), (5, -1.058), (5.064, -0.995), (5.104, -0.925), (5.13, -0.775), (5.129, -0.605), (5.114, -0.515), (5.055, -0.415), (4.93, -0.32), (4.74, -0.241), (4.22, -0.068), (4.06, 0.021), (3.94, 0.12), (3.846, 0.245), (3.776, 0.415), (3.747, 0.605), (3.749, 0.875), (3.777, 1.045), (3.837, 1.205), (3.93, 1.341), (4.07, 1.467), (4.22, 1.549), (4.42, 1.608), (4.59, 1.629), (4.83, 1.628), (5, 1.598), (5.12, 1.557), (5.23, 1.499), (5.338, 1.415), (5.413, 1.335), (5.483, 1.235), (5.544, 1.105), (5.589, 0.955), (5.14, 0.759), (5.032, 0.975), (4.969, 1.045), (4.9, 1.097), (4.83, 1.129), (4.73, 1.149), (4.62, 1.148), (4.5, 1.126), (4.41, 1.089), (4.35, 1.047), (4.296, 0.985), (4.267, 0.925), (4.247, 0.835), (4.246, 0.695), (4.267, 0.555), (4.333, 0.455), (4.46, 0.364), (5.17, 0.109), (5.3, 0.038), (5.431, -0.065), (5.543, -0.215), (5.604, -0.375), (5.631, -0.605), (5.624, -0.915), (5.584, -1.095), (5.514, -1.245), (5.41, -1.374), (5.28, -1.479), (5.12, -1.558), (4.94, -1.608), (4.76, -1.629)]),
            (False, [(-7.96, -1.6), (-7.965, 1.595), (-6.93, 1.598), (-6.73, 1.569), (-6.55, 1.51), (-6.37, 1.399), (-6.236, 1.255), (-6.137, 1.065), (-6.088, 0.855), (-6.077, 0.685), (-6.079, -0.735), (-6.106, -0.955), (-6.167, -1.135), (-6.268, -1.295), (-6.37, -1.397), (-6.51, -1.489), (-6.69, -1.558), (-6.96, -1.599)]),
            (False, [(-5.47, -1.6), (-5.475, 1.595), (-3.75, 1.6), (-3.75, 1.115), (-4.96, 1.115), (-4.974, 1.105), (-4.97, 0.238), (-3.92, 0.235), (-3.915, 0.225), (-3.92, -0.25), (-4.974, -0.255), (-4.974, -1.105), (-4.96, -1.115), (-3.75, -1.115), (-3.745, -1.595)]),
            (False, [(-3.14, -1.6), (-3.145, 1.595), (-2.521, 1.595), (-1.19, -0.635), (-1.189, 1.595), (-0.58, 1.6), (-0.575, -1.595), (-1.202, -1.595), (-2.52, 0.567), (-2.526, -1.595)]),
            (False, [(2.57, -1.595), (2.569, 1.595), (3.07, 1.6), (3.075, -1.595)]),
            (False, [(6.24, -1.6), (6.235, 1.595), (7.96, 1.6), (7.96, 1.115), (6.75, 1.115), (6.736, 1.105), (6.74, 0.238), (7.79, 0.235), (7.795, 0.225), (7.79, -0.25), (6.736, -0.255), (6.736, -1.105), (6.75, -1.115), (7.96, -1.115), (7.965, -1.595)]),
            (True, [(0.9, -1.126), (0.77, -1.086), (0.66, -1.006), (0.588, -0.905), (0.547, -0.785), (0.535, -0.655), (0.536, 0.705), (0.578, 0.885), (0.67, 1.018), (0.75, 1.078), (0.82, 1.109), (0.99, 1.135), (1.14, 1.117), (1.28, 1.047), (1.373, 0.945), (1.433, 0.805), (1.448, 0.655), (1.446, -0.705), (1.433, -0.805), (1.401, -0.895), (1.351, -0.975), (1.29, -1.037), (1.21, -1.088), (1.13, -1.116), (1.04, -1.13)]),
            (True, [(-7.46, -1.116), (-7.462, 1.115), (-7.04, 1.119), (-6.88, 1.099), (-6.78, 1.058), (-6.68, 0.972), (-6.627, 0.885), (-6.597, 0.775), (-6.592, -0.685), (-6.607, -0.825), (-6.647, -0.925), (-6.7, -0.994), (-6.78, -1.058), (-6.85, -1.089), (-7, -1.117)]),
        ]),
        'MUTE': (10.47, 3.23, [
            (False, [(-0.71, -1.61), (-0.87, -1.583), (-0.99, -1.543), (-1.11, -1.482), (-1.19, -1.424), (-1.304, -1.31), (-1.372, -1.21), (-1.433, -1.08), (-1.472, -0.95), (-1.504, -0.66), (-1.504, 1.61), (-0.999, 1.61), (-0.993, -0.76), (-0.943, -0.92), (-0.85, -1.032), (-0.79, -1.072), (-0.71, -1.103), (-0.57, -1.119), (-0.42, -1.103), (-0.34, -1.072), (-0.28, -1.033), (-0.186, -0.92), (-0.136, -0.77), (-0.127, -0.65), (-0.127, 1.61), (0.37, 1.615), (0.375, -0.7), (0.353, -0.91), (0.313, -1.06), (0.26, -1.18), (0.184, -1.3), (0.05, -1.434), (-0.07, -1.51), (-0.22, -1.571), (-0.36, -1.603), (-0.51, -1.615)]),
            (False, [(-5.23, -1.585), (-5.235, 1.61), (-4.549, 1.61), (-3.67, -0.375), (-2.782, 1.61), (-2.11, 1.615), (-2.105, -1.58), (-2.706, -1.58), (-2.71, 0.555), (-3.42, -1.048), (-3.444, -1.1), (-3.47, -1.109), (-3.88, -1.109), (-3.898, -1.1), (-4.62, 0.49), (-4.627, -1.58)]),
            (False, [(1.69, -1.582), (1.688, 1.12), (1.68, 1.134), (0.98, 1.135), (0.976, 1.61), (2.9, 1.615), (2.9, 1.135), (2.196, 1.13), (2.193, -1.58)]),
            (False, [(3.51, -1.585), (3.505, 1.61), (5.23, 1.615), (5.23, 1.13), (4.02, 1.13), (4.006, 1.12), (4.01, 0.253), (5.06, 0.25), (5.065, 0.24), (5.06, -0.235), (4.006, -0.24), (4.006, -1.09), (4.02, -1.1), (5.23, -1.1), (5.235, -1.58)]),
        ]),
        'MODE': (10.49, 3.26, [
            (False, [(-0.69, -1.625), (-0.81, -1.607), (-0.95, -1.567), (-1.06, -1.517), (-1.17, -1.448), (-1.333, -1.284), (-1.403, -1.174), (-1.453, -1.064), (-1.493, -0.924), (-1.515, -0.764), (-1.513, 0.796), (-1.473, 1.006), (-1.404, 1.176), (-1.302, 1.326), (-1.17, 1.449), (-1.02, 1.538), (-0.85, 1.598), (-0.66, 1.629), (-0.43, 1.629), (-0.29, 1.608), (-0.15, 1.569), (0.06, 1.459), (0.16, 1.373), (0.244, 1.276), (0.312, 1.166), (0.363, 1.046), (0.404, 0.886), (0.423, 0.676), (0.414, -0.814), (0.373, -1.014), (0.3, -1.184), (0.204, -1.324), (0.06, -1.457), (-0.1, -1.548), (-0.29, -1.607), (-0.46, -1.629)]),
            (False, [(-5.24, -1.599), (-5.245, 1.596), (-4.559, 1.596), (-3.68, -0.39), (-2.792, 1.596), (-2.12, 1.601), (-2.115, -1.594), (-2.716, -1.594), (-2.72, 0.541), (-3.43, -1.063), (-3.454, -1.114), (-3.48, -1.124), (-3.89, -1.124), (-3.908, -1.114), (-4.63, 0.475), (-4.637, -1.594)]),
            (False, [(1.03, -1.599), (1.025, 1.596), (2.06, 1.598), (2.26, 1.569), (2.44, 1.51), (2.62, 1.399), (2.754, 1.256), (2.853, 1.066), (2.902, 0.856), (2.913, 0.686), (2.911, -0.734), (2.884, -0.954), (2.823, -1.134), (2.722, -1.294), (2.62, -1.397), (2.48, -1.488), (2.3, -1.558), (2.03, -1.598)]),
            (False, [(3.52, -1.599), (3.515, 1.596), (5.24, 1.601), (5.24, 1.116), (4.03, 1.116), (4.016, 1.106), (4.02, 0.239), (5.07, 0.236), (5.075, 0.226), (5.07, -0.249), (4.016, -0.254), (4.016, -1.104), (4.03, -1.114), (5.24, -1.114), (5.245, -1.594)]),
            (True, [(-0.64, -1.125), (-0.77, -1.086), (-0.88, -1.006), (-0.952, -0.904), (-0.993, -0.784), (-1.005, -0.654), (-1.004, 0.706), (-0.962, 0.886), (-0.87, 1.018), (-0.79, 1.078), (-0.72, 1.11), (-0.55, 1.135), (-0.4, 1.117), (-0.26, 1.047), (-0.167, 0.946), (-0.107, 0.806), (-0.092, 0.656), (-0.094, -0.704), (-0.107, -0.804), (-0.139, -0.894), (-0.189, -0.974), (-0.25, -1.037), (-0.33, -1.087), (-0.41, -1.116), (-0.5, -1.13)]),
            (True, [(1.53, -1.116), (1.528, 1.116), (1.95, 1.119), (2.11, 1.099), (2.21, 1.059), (2.31, 0.973), (2.363, 0.886), (2.393, 0.776), (2.398, -0.684), (2.383, -0.824), (2.343, -0.924), (2.29, -0.994), (2.21, -1.057), (2.14, -1.089), (1.99, -1.116)]),
        ]),
        'GAIN': (9.12, 3.26, [
            (False, [(-3.735, -1.626), (-3.855, -1.608), (-3.995, -1.569), (-4.125, -1.509), (-4.235, -1.437), (-4.307, -1.375), (-4.406, -1.255), (-4.469, -1.145), (-4.517, -1.025), (-4.56, -0.785), (-4.558, 0.775), (-4.519, 0.985), (-4.448, 1.165), (-4.349, 1.315), (-4.225, 1.438), (-4.065, 1.538), (-3.895, 1.599), (-3.715, 1.629), (-3.495, 1.628), (-3.315, 1.599), (-3.175, 1.55), (-3.035, 1.469), (-2.903, 1.345), (-2.802, 1.195), (-2.742, 1.055), (-2.692, 0.865), (-2.669, 0.665), (-2.675, 0.657), (-3.195, 0.657), (-3.231, 0.835), (-3.291, 0.965), (-3.395, 1.069), (-3.515, 1.118), (-3.625, 1.128), (-3.755, 1.107), (-3.855, 1.059), (-3.929, 0.995), (-4.009, 0.865), (-4.049, 0.685), (-4.05, -0.695), (-4.038, -0.805), (-4.017, -0.875), (-3.958, -0.975), (-3.865, -1.058), (-3.755, -1.107), (-3.595, -1.128), (-3.455, -1.11), (-3.355, -1.068), (-3.241, -0.965), (-3.191, -0.875), (-3.152, -0.705), (-3.15, -0.345), (-3.587, -0.335), (-3.587, 0.135), (-3.575, 0.142), (-2.645, 0.141), (-2.643, -0.715), (-2.671, -0.925), (-2.733, -1.115), (-2.832, -1.285), (-2.955, -1.418), (-3.135, -1.537), (-3.305, -1.598), (-3.495, -1.629)]),
            (False, [(-2.035, -1.599), (-1.077, 1.585), (-1.065, 1.6), (-0.695, 1.6), (0.279, -1.595), (-0.251, -1.595), (-0.415, -1), (-1.345, -1), (-1.515, -1.6)]),
            (False, [(0.885, -1.595), (0.884, 1.595), (1.385, 1.6), (1.39, -1.595)]),
            (False, [(1.995, -1.6), (1.99, 1.595), (2.614, 1.595), (3.945, -0.636), (3.946, 1.595), (4.555, 1.6), (4.56, -1.595), (3.933, -1.595), (2.615, 0.567), (2.609, -1.595)]),
            (True, [(-1.215, -0.525), (-0.885, 0.734), (-0.873, 0.725), (-0.541, -0.515), (-0.545, -0.525)]),
        ]),
        'POWER': (14.00, 3.26, [
            (False, [(-3.685, -1.625), (-3.805, -1.607), (-3.945, -1.567), (-4.055, -1.517), (-4.165, -1.448), (-4.328, -1.284), (-4.398, -1.174), (-4.447, -1.064), (-4.488, -0.924), (-4.509, -0.764), (-4.508, 0.796), (-4.468, 1.006), (-4.398, 1.176), (-4.296, 1.326), (-4.165, 1.449), (-4.015, 1.538), (-3.845, 1.598), (-3.655, 1.629), (-3.425, 1.629), (-3.285, 1.608), (-3.145, 1.569), (-2.935, 1.459), (-2.835, 1.373), (-2.751, 1.276), (-2.683, 1.166), (-2.631, 1.046), (-2.59, 0.886), (-2.572, 0.676), (-2.581, -0.814), (-2.622, -1.014), (-2.695, -1.184), (-2.79, -1.324), (-2.935, -1.457), (-3.095, -1.548), (-3.285, -1.607), (-3.455, -1.629)]),
            (False, [(-6.995, -1.599), (-7, 1.596), (-5.895, 1.599), (-5.725, 1.577), (-5.545, 1.516), (-5.415, 1.439), (-5.303, 1.336), (-5.213, 1.206), (-5.142, 1.026), (-5.111, 0.826), (-5.11, 0.416), (-5.133, 0.246), (-5.191, 0.076), (-5.262, -0.044), (-5.375, -0.167), (-5.505, -0.256), (-5.625, -0.308), (-5.735, -0.338), (-5.895, -0.358), (-6.495, -0.36), (-6.499, -1.594)]),
            (False, [(-1.205, -1.599), (-1.227, -1.544), (-1.968, 1.566), (-1.965, 1.601), (-1.306, 1.596), (-0.855, -0.71), (-0.841, -0.694), (-0.205, 1.596), (0.29, 1.596), (0.935, -0.72), (1.388, 1.596), (2.058, 1.596), (1.297, -1.594), (0.643, -1.594), (0.069, 0.546), (0.055, 0.555), (-0.56, -1.594)]),
            (False, [(2.665, -1.599), (2.66, 1.596), (4.385, 1.601), (4.385, 1.116), (3.175, 1.116), (3.161, 1.106), (3.165, 0.239), (4.215, 0.236), (4.22, 0.226), (4.215, -0.249), (3.161, -0.254), (3.161, -1.104), (3.175, -1.114), (4.385, -1.114), (4.39, -1.594)]),
            (False, [(4.995, -1.599), (4.99, 1.596), (6.105, 1.599), (6.305, 1.569), (6.475, 1.507), (6.575, 1.449), (6.695, 1.341), (6.768, 1.246), (6.829, 1.126), (6.868, 0.996), (6.887, 0.856), (6.889, 0.516), (6.847, 0.276), (6.757, 0.086), (6.687, -0.004), (6.595, -0.088), (6.395, -0.204), (7, -1.594), (6.425, -1.596), (5.88, -0.264), (5.495, -0.259), (5.489, -1.594)]),
            (True, [(-3.635, -1.125), (-3.765, -1.086), (-3.875, -1.006), (-3.947, -0.904), (-3.988, -0.784), (-4, -0.654), (-3.999, 0.706), (-3.957, 0.886), (-3.865, 1.018), (-3.785, 1.078), (-3.715, 1.11), (-3.545, 1.135), (-3.395, 1.117), (-3.255, 1.047), (-3.161, 0.946), (-3.102, 0.806), (-3.086, 0.656), (-3.088, -0.704), (-3.102, -0.804), (-3.134, -0.894), (-3.184, -0.974), (-3.245, -1.037), (-3.325, -1.087), (-3.405, -1.116), (-3.495, -1.13)]),
            (True, [(-6.495, 0.124), (-6.496, 1.116), (-5.925, 1.117), (-5.835, 1.098), (-5.765, 1.06), (-5.68, 0.966), (-5.63, 0.816), (-5.631, 0.416), (-5.651, 0.336), (-5.692, 0.256), (-5.775, 0.174), (-5.875, 0.132), (-5.955, 0.122)]),
            (True, [(5.495, 0.221), (5.492, 1.116), (6.075, 1.117), (6.185, 1.09), (6.265, 1.037), (6.337, 0.936), (6.37, 0.786), (6.37, 0.536), (6.36, 0.466), (6.33, 0.386), (6.281, 0.316), (6.195, 0.252), (6.085, 0.222)]),
        ]),
    }
    STATUS_ICONS = [
        (3.40, 4.00, [
            [(-0.91, -1.99), (-1.002, -1.929), (-1.033, -1.879), (-1.049, -1.819), (-1.029, -1.709), (-0.955, -1.629), (-0.86, -1.6), (-0.28, -1.599), (-0.275, -1.029), (-0.52, -0.968), (-0.69, -0.903), (-0.85, -0.822), (-0.993, -0.729), (-1.14, -0.61), (-1.261, -0.489), (-1.375, -0.349), (-1.478, -0.189), (-1.554, -0.039), (-1.619, 0.131), (-1.664, 0.301), (-1.691, 0.471), (-1.7, 1.461), (-1.685, 1.541), (-1.65, 1.609), (-1.6, 1.663), (-1.54, 1.701), (-1.47, 1.722), (-1.4, 1.725), (-1.33, 1.709), (-1.26, 1.671), (-1.209, 1.621), (-1.173, 1.561), (-1.15, 1.461), (-1.143, 0.531), (-1.124, 0.411), (-1.053, 0.191), (-0.927, -0.029), (-0.85, -0.123), (-0.68, -0.276), (-0.47, -0.398), (-0.24, -0.474), (-0, -0.499), (0.24, -0.474), (0.36, -0.441), (0.57, -0.347), (0.77, -0.203), (0.93, -0.025), (1.053, 0.191), (1.124, 0.411), (1.143, 0.531), (1.15, 1.461), (1.169, 1.551), (1.236, 1.651), (1.34, 1.712), (1.46, 1.723), (1.58, 1.678), (1.662, 1.591), (1.698, 1.481), (1.7, 0.651), (1.69, 0.471), (1.663, 0.301), (1.615, 0.121), (1.549, -0.049), (1.466, -0.209), (1.375, -0.349), (1.278, -0.469), (1.14, -0.61), (1.006, -0.719), (0.85, -0.822), (0.69, -0.903), (0.52, -0.968), (0.275, -1.029), (0.28, -1.599), (0.86, -1.6), (0.93, -1.616), (1, -1.667), (1.041, -1.739), (1.048, -1.829), (1.017, -1.909), (0.95, -1.972), (0.86, -1.999), (-0.85, -1.999)],
            [(-0.1, 0.11), (-0.24, 0.156), (-0.36, 0.235), (-0.46, 0.349), (-0.523, 0.481), (-0.55, 0.641), (-0.549, 1.491), (-0.529, 1.601), (-0.49, 1.701), (-0.432, 1.791), (-0.36, 1.867), (-0.27, 1.93), (-0.17, 1.974), (-0.07, 1.996), (0.04, 1.999), (0.19, 1.967), (0.33, 1.891), (0.44, 1.781), (0.516, 1.641), (0.55, 1.471), (0.548, 0.611), (0.529, 0.501), (0.485, 0.391), (0.42, 0.296), (0.34, 0.218), (0.24, 0.156), (0.13, 0.116), (0.02, 0.101)],
        ]),
        (3.65, 4.00, [
            [(-0.91, -1.991), (-1.002, -1.93), (-1.033, -1.88), (-1.049, -1.82), (-1.029, -1.71), (-0.955, -1.63), (-0.86, -1.6), (-0.28, -1.6), (-0.275, -1.03), (-0.53, -0.965), (-0.69, -0.903), (-0.84, -0.828), (-1.01, -0.717), (-1.14, -0.611), (-1.261, -0.49), (-1.375, -0.35), (-1.466, -0.21), (-1.558, -0.03), (-1.618, 0.13), (-1.661, 0.29), (-1.69, 0.47), (-1.69, 0.568), (0.615, -1.99), (0.61, -2), (-0.85, -2)],
            [(1.5, -1.99), (1.42, -1.962), (1.35, -1.909), (-1.76, 1.543), (-1.81, 1.631), (-1.824, 1.74), (-1.797, 1.84), (-1.728, 1.93), (-1.64, 1.98), (-1.54, 1.995), (-1.44, 1.972), (-1.36, 1.919), (1.76, -1.542), (1.806, -1.62), (1.824, -1.7), (1.818, -1.78), (1.787, -1.86), (1.73, -1.928), (1.66, -1.972), (1.58, -1.993)],
            [(1.42, -0.269), (1.039, 0.16), (1.095, 0.3), (1.143, 0.53), (1.159, 1.52), (1.195, 1.6), (1.26, 1.67), (1.34, 1.712), (1.43, 1.725), (1.51, 1.712), (1.59, 1.67), (1.655, 1.6), (1.691, 1.52), (1.7, 1.45), (1.7, 0.65), (1.689, 0.46), (1.664, 0.3), (1.618, 0.13), (1.549, -0.05), (1.472, -0.2)],
            [(0.54, 0.708), (-0.426, 1.78), (-0.432, 1.79), (-0.407, 1.82), (-0.32, 1.897), (-0.22, 1.954), (-0.12, 1.987), (-0.02, 2), (0.09, 1.993), (0.19, 1.966), (0.29, 1.918), (0.377, 1.85), (0.447, 1.77), (0.516, 1.64), (0.548, 1.5), (0.55, 0.71)],
        ]),
        (5.38, 2.55, [
            [(-1.066, -1.27), (-1.176, -1.224), (-1.253, -1.14), (-1.986, 0.325), (-2.169, -0.12), (-2.209, -0.18), (-2.266, -0.23), (-2.376, -0.272), (-2.496, -0.263), (-2.596, -0.208), (-2.668, -0.11), (-2.691, -0.01), (-2.673, 0.1), (-2.268, 1.11), (-2.226, 1.178), (-2.167, 1.23), (-2.066, 1.27), (-1.966, 1.27), (-1.866, 1.23), (-1.793, 1.16), (-1.066, -0.285), (-1.056, -0.287), (-0.647, 0.85), (-0.567, 0.93), (-0.466, 0.97), (-0.356, 0.968), (-0.256, 0.924), (-0.2, 0.87), (-0.16, 0.8), (0.073, 0.1), (0.199, -0.2), (0.324, -0.466), (0.464, -0.69), (0.553, -0.57), (0.672, -0.34), (0.995, 0.42), (1.136, 0.72), (1.284, 0.97), (1.372, 1.08), (1.447, 1.15), (1.574, 1.231), (1.644, 1.256), (1.764, 1.275), (1.894, 1.256), (1.962, 1.23), (2.074, 1.162), (2.164, 1.078), (2.257, 0.96), (2.333, 0.84), (2.471, 0.57), (2.683, 0.07), (2.691, -0.02), (2.674, -0.099), (2.633, -0.17), (2.574, -0.226), (2.484, -0.267), (2.384, -0.273), (2.284, -0.241), (2.209, -0.18), (2.17, -0.12), (1.913, 0.46), (1.804, 0.648), (1.764, 0.69), (1.681, 0.57), (1.562, 0.34), (1.239, -0.42), (1.098, -0.72), (0.944, -0.978), (0.862, -1.08), (0.754, -1.177), (0.624, -1.247), (0.464, -1.275), (0.304, -1.245), (0.158, -1.16), (0.055, -1.06), (-0.096, -0.844), (-0.236, -0.572), (-0.416, -0.155), (-0.426, -0.155), (-0.78, -1.14), (-0.836, -1.208), (-0.906, -1.252), (-0.986, -1.273)],
        ]),
    ]

    def glyphs(sk, mpt, name, cu, cv, holes):
        # one label centred on (cu, cv); a counter's outline goes into holes so its profile is not cut
        sk.isComputeDeferred = True
        for hole, loop in GLYPHS[name][2]:
            polygon(sk, mpt, [(cu + s, cv + t) for s, t in loop])
            if hole:
                holes.append([sk.modelToSketchSpace(mpt(cu + s, cv + t)) for s, t in loop])
        sk.isComputeDeferred = False

    def solid_profiles(sk, holes):
        def inside(pt, poly):
            c = False
            for a_, b_ in zip(poly, poly[1:] + poly[:1]):
                if (a_.y > pt.y) != (b_.y > pt.y) and pt.x < a_.x + (pt.y - a_.y) * (b_.x - a_.x) / (b_.y - a_.y):
                    c = not c
            return c
        c = adsk.core.ObjectCollection.create()
        skipped = 0
        for k in range(sk.profiles.count):
            pr = sk.profiles.item(k)
            if pr.profileLoops.count == 1 and any(inside(pr.areaProperties().centroid, h) for h in holes):
                skipped += 1
                continue
            c.add(pr)
        assert skipped == len(holes), '%s counters skipped of %s' % (skipped, len(holes))
        return c

    # right wall (outer face y0o), seen from outside: reading along +X, up +Z
    rw = wall_sketch(comp.xZConstructionPlane, 'y', y0o)
    rmp = lambda u, v: P(u, y0o, v)
    ux = adsk.core.Vector3D.create(1, 0, 0)
    kx, kz = RIGHT_ROUND[2][1], RIGHT_ROUND[2][2]          # RV1 knob axis
    # tapered arrow over the top of the knob, clockwise as seen from outside (thin = quieter, thick = louder)
    rm, a0, a1, w0, w1, head = 7.6, 200.0, -12.0, 0.4, 2.4, 16.0
    n = 48
    outer, inner = [], []
    for i in range(n + 1):
        t = i / n
        a = math.radians(a0 + (a1 - a0) * t)
        w = w0 + (w1 - w0) * t
        outer.append((kx + (rm + w / 2) * math.cos(a), kz + (rm + w / 2) * math.sin(a)))
        inner.append((kx + (rm - w / 2) * math.cos(a), kz + (rm - w / 2) * math.sin(a)))
    ae, at = math.radians(a1), math.radians(a1 - head)
    hw = 2.3
    polygon(rw, rmp, outer + [(kx + (rm + hw) * math.cos(ae), kz + (rm + hw) * math.sin(ae)),
                              (kx + rm * math.cos(at), kz + rm * math.sin(at)),
                              (kx + (rm - hw) * math.cos(ae), kz + (rm - hw) * math.sin(ae))] + inner[::-1])

    # polar-pattern icons under SW5 (lobe pointing up): omni, cardioid, supercardioid; each scaled so its larger
    # dimension is ICON, centred on one line, equal spacing
    ICON, ICON_GAP, ICON_Z = 4.4, 2.4, -2.8
    omni = [[(math.cos(math.radians(k * 7.5)), math.sin(math.radians(k * 7.5))) for k in range(48)]]
    # cardioid from tangent arcs, mm at the final size: top radius ICON / 2, two lobes of radius LOBE tangent inside it,
    # a round tip joining their inner edges (0.6 mm wide, enough for a line of the main colour), all stretched in height
    LOBE, CARD_STRETCH = 0.95, 1.2

    def arc_pts(cx, r, a0, a1):
        n = max(int(abs(a1 - a0) / 8), 2)
        return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
                for i in range(n + 1)]
    lobe_x = ICON / 2 - LOBE
    card = (arc_pts(0, ICON / 2, 0, 180) + arc_pts(-lobe_x, LOBE, 180, 360)[1:] + arc_pts(0, lobe_x - LOBE, 180, 0)[1:]
            + arc_pts(lobe_x, LOBE, 180, 360)[1:-1])
    card = [(x_, z_ * CARD_STRETCH) for x_, z_ in card]
    a_, b_, gap_ = 0.3, 0.7, 0.13                  # rear lobe drawn a bit larger than 0.37/0.63 so it reads
    null = math.acos(-a_ / b_)
    front = []
    for i in range(60):
        ph = -null + 2 * null * i / 60
        r = a_ + b_ * math.cos(ph)
        front.append((r * math.sin(ph), r * math.cos(ph)))
    rear = [(0.0, -gap_)]
    for i in range(1, 60):
        ph = null + (2 * math.pi - 2 * null) * i / 60
        r = -(a_ + b_ * math.cos(ph))
        rear.append((r * math.sin(ph), -gap_ + r * math.cos(ph)))
    icons = [omni, [card], [front, rear]]
    placed = []
    look = [0.86, 1.0, 1.0]                    # the full circle looks bigger than the lobes at the same size
    drop = [0.0, 0.0, 0.6]                     # supercardioid: its main lobe sits 0.67 mm high in its box (the rear
                                               # lobe hangs below), so lower it to line up with the other two
    for polys, lk in zip(icons, look):
        xs = [x for poly in polys for x, _ in poly]
        zs = [z for poly in polys for _, z in poly]
        sc = lk * ICON / max(max(xs) - min(xs), max(zs) - min(zs))
        cxl, czl = (max(xs) + min(xs)) / 2, (max(zs) + min(zs)) / 2
        placed.append((sc * (max(xs) - min(xs)), [[((x - cxl) * sc, (z - czl) * sc) for x, z in poly] for poly in polys]))
    (sx0, sx1) = RIGHT_RECT[0][1]
    total = sum(w for w, _ in placed) + ICON_GAP * (len(placed) - 1)
    x = (sx0 + sx1) / 2 - total / 2
    for (w, polys), dz in zip(placed, drop):
        for poly in polys:
            polygon(rw, rmp, [(x + w / 2 + u, ICON_Z - dz + v) for u, v in poly])
        x += w + ICON_GAP
    holes = []
    glyphs(rw, rmp, 'GAIN', kx, -3.2, holes)                           # under the knob (on the tray)
    glyphs(rw, rmp, 'DENOISE', RIGHT_ROUND[0][1] - 0.3, 10.6, holes)
    glyphs(rw, rmp, 'MUTE', RIGHT_ROUND[1][1] + 0.3, 10.6, holes)
    glyphs(rw, rmp, 'MODE', (sx0 + sx1) / 2, 10.6, holes)
    cut(solid_profiles(rw, holes))

    # front wall (outer face x0o), seen from outside: reading along -Y (to the viewer's right), up +Z.
    # One legend row under the LED windows, centred on FRONT_ROW (3.6 under the windows' lower edge).
    fw = wall_sketch(comp.yZConstructionPlane, 'x', x0o)
    fmp = lambda u, v: P(x0o, u, v)
    FRONT_ROW, FRONT_GAP = 15.0 - LED_DROP, 0.8
    led_y = lambda k: -2.0 - (7.4 + 2.54 * (k - 1))          # LED board column k -> base Y
    # level meter: long wedge, flat bottom 1 mm above the icons' baseline (top 1.6 mm under the window), a point
    # under D1 (quietest, column 6) growing to 3 mm under D12 (loudest, column 17)
    base_z = FRONT_ROW - 1.0
    polygon(fw, fmp, [(led_y(6), base_z), (led_y(17), base_z), (led_y(17), base_z + 3.0)])
    # status lights D13 / D14 / D15 = capture / mute / denoise: mic, mic with a slash, noisy zigzag turning into a
    # clean sine. Same order as the lights, equal gaps, the row centred under the status window (the lights are only
    # 2.54 mm apart, so the row is wider than the window)
    ws = [w for w, _, _ in STATUS_ICONS]
    y = sum(LED_WINDOWS[0]) / 2 + (sum(ws) + FRONT_GAP * (len(ws) - 1)) / 2
    for w, _, loops in STATUS_ICONS:
        for loop in loops:
            polygon(fw, fmp, [(y - w / 2 - s, FRONT_ROW + t) for s, t in loop])
        y -= w + FRONT_GAP
    nf = fw.profiles.count
    cut(all_profiles(fw))

    # back wall (outer face x1o), seen from outside: reading along +Y, up +Z
    bw = wall_sketch(comp.yZConstructionPlane, 'x', x1o)
    bmp = lambda u, v: P(x1o, u, v)
    uy = adsk.core.Vector3D.create(0, 1, 0)
    pya, pyb = BACK_RECT[0][1]
    holes = []
    glyphs(bw, bmp, 'POWER', (pya + pyb) / 2, 10.6, holes)
    cut(solid_profiles(bw, holes))
    # ON / OFF under the power switch: filled dot = ON (lever towards SW6 pin 1, the -Y end; pin 3 is unused),
    # hollow ring = OFF
    pw = wall_sketch(comp.yZConstructionPlane, 'x', x1o)
    circ = pw.sketchCurves.sketchCircles
    on_y, off_y, dz = (pya + pyb) / 2 - 3.2, (pya + pyb) / 2 + 3.2, -2.2
    circ.addByCenterRadius(pw.modelToSketchSpace(bmp(on_y, dz)), 0.15)
    circ.addByCenterRadius(pw.modelToSketchSpace(bmp(off_y, dz)), 0.15)
    circ.addByCenterRadius(pw.modelToSketchSpace(bmp(off_y, dz)), 0.09)
    sel = adsk.core.ObjectCollection.create()
    for k in range(pw.profiles.count):
        pr = pw.profiles.item(k)
        if pr.profileLoops.count == 2 or pr.areaProperties().area > 0.05:   # the ring, and the solid ON dot
            sel.add(pr)
    cut(sel)
    # top (outer face Z_TOP), seen from above with the front panel towards the viewer: reading along -Y, up +X.
    # Centred on the gooseneck's Y, halfway between the front edge and the gooseneck hole
    if TOP_LABEL:
        tp = wall_sketch(comp.xYConstructionPlane, 'z', Z_TOP)
        tmp = lambda u, v: P(v, ny - u, Z_TOP)
        holes = []
        glyphs(tp, tmp, TOP_LABEL, 0.0, 16.2, holes)
        cut(solid_profiles(tp, holes))
    print('labels: right wall arrow + 3 icons + 4 texts, front meter wedge + 3 status icons (%d profiles), '
          'back POWER with ON dot / OFF ring (%d profiles)' % (nf, sel.count))

    # second colour: what the label cuts removed from each shell (shell before - shell after) becomes one inlay body
    # that fills that shell's recesses flush. Print the shell and its inlay as one object of two parts.
    ibf = comp.features.baseFeatures.add()
    ibf.startEdit()
    for body, before in pre:
        t = tbm.copy(before)
        tbm.booleanOperation(t, tbm.copy(body), adsk.fusion.BooleanTypes.DifferenceBooleanType)
        print('%s inlay: %.4f cm3 (the cuts removed %.4f cm3), %d pieces' % (
            body.name, t.volume, before.volume - body.volume, t.lumps.count))
        comp.bRepBodies.add(t, ibf)
    ibf.finishEdit()
    ibf.name = 'Label inlays (2nd colour)'
    for k, (body, _) in enumerate(pre):
        ibf.bodies.item(k).name = body.name + ' inlay'

    # preview colours only (dark shell, white inlays); the slicer decides the real filaments
    def tint(bodies, rgb, name):
        try:
            ap = design.appearances.itemByName(name)
            if ap is None:
                src = None
                for k in range(app.materialLibraries.count):
                    lib = app.materialLibraries.item(k)
                    if 'Appearance' not in lib.name:
                        continue
                    for j in range(lib.appearances.count):
                        if lib.appearances.item(j).name.startswith('Plastic - Matte'):
                            src = lib.appearances.item(j)
                            break
                    if src:
                        break
                ap = design.appearances.addByCopy(src, name)
                props = ap.appearanceProperties
                cols = [props.item(k) for k in range(props.count)
                        if props.item(k).objectType == adsk.core.ColorProperty.classType()]
                main = [p for p in cols if p.name in ('Color', 'Colour')] or cols[:1]
                for p in main:
                    p.value = adsk.core.Color.create(rgb[0], rgb[1], rgb[2], 255)
            for b in bodies:
                b.appearance = ap
        except Exception as e:                       # cosmetic, never stop the build for it
            print('tint %s skipped: %s' % (name, e))
    tint([bt, bc], (70, 70, 72), 'Base shell (preview)')
    tint([ibf.bodies.item(k) for k in range(ibf.bodies.count)], (240, 240, 235), 'Label inlay (preview)')

    # ---- the parts KiCad has no 3D model for: vendor STEP models placed on their footprints (pins checked against the
    # pads in Fusion), and a datasheet outline for SW4
    V = adsk.core.Vector3D.create
    mu = adsk.core.Matrix3D.create()   # USB-C model: x -> +Y, y (up, board at 0) -> +Z, z (opening at +2.60) -> +X
    mu.setWithCoordinateSystem(P(80.55, -30.5, SPLIT), V(0, 1, 0), V(0, 0, 1), V(1, 0, 0))
    uo = root.occurrences.addNewComponent(mu)
    uo.component.name = 'J1 TYPE-C-31-M-12 (model)'
    im.importToTarget2(im.createSTEPImportOptions(USB_STEP), uo.component)
    mp = adsk.core.Matrix3D.create()   # pot model: origin on the shaft axis, shaft along +y, board 6.5 below
    mp.setWithCoordinateSystem(P(17.72, -54.6, SPLIT + 6.5), V(-1, 0, 0), V(0, -1, 0), V(0, 0, 1))
    po = root.occurrences.addNewComponent(mp)
    po.component.name = 'RV1 RK09K1110-K25 (model)'
    im.importToTarget2(im.createSTEPImportOptions(POT_STEP), po.component)
    ref = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
    ref.component.name = 'SW4 TS-1187A (datasheet outline)'
    rbf = ref.component.features.baseFeatures.add()
    rbf.startEdit()
    ref.component.bRepBodies.add(box(30.2 - 2.55, 30.2 + 2.55, -44.7 - 2.55, -44.7 + 2.55, SPLIT, SPLIT + 1.5), rbf)
    rbf.finishEdit()
    rbf.bodies.item(0).name = 'SW4 TS-1187A 5.1x5.1x1.5'

    # ---- merge each board and its parts into one body
    def merged(occs, name):
        found = []

        def walk(o):
            for k in range(o.bRepBodies.count):
                found.append(o.bRepBodies.item(k))
            for j in range(o.childOccurrences.count):
                walk(o.childOccurrences.item(j))
        for o in occs:
            walk(o)
        whole, loose = None, []
        for b in found:
            t = tbm.copy(b)
            if whole is None:
                whole = t
            elif not tbm.booleanOperation(whole, t, adsk.fusion.BooleanTypes.UnionBooleanType):
                loose.append(t)
        mo = root.occurrences.addNewComponent(adsk.core.Matrix3D.create())
        mo.component.name = name
        mbf = mo.component.features.baseFeatures.add()
        mbf.startEdit()
        for t in [whole] + loose:
            mo.component.bRepBodies.add(t, mbf)
        mbf.finishEdit()
        mbf.name = name
        mbf.bodies.item(0).name = name
        print('%s: %d pieces merged into %d body(ies)' % (name, len(found), 1 + len(loose)))
        return mo
    mbm = merged((mb, uo, po, ref), 'Main board (merged)')
    lbm = merged((lb,), 'LED board (merged)')
    for o in (mb, uo, po, ref, lb):
        o.deleteMe()
    parts = [(o.component.name, o.bRepBodies.item(k)) for o in (mbm, lbm) for k in range(o.bRepBodies.count)]
    lbb = lbm.boundingBox
    print('LED board placed at x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f' % (lbb.minPoint.x * 10, lbb.maxPoint.x * 10,
          lbb.minPoint.y * 10, lbb.maxPoint.y * 10, lbb.minPoint.z * 10, lbb.maxPoint.z * 10))
    hits = 0
    for (label, b) in parts:
        for enc in (bt, bc, plate):
            t = tbm.copy(b)
            tbm.booleanOperation(t, tbm.copy(enc), adsk.fusion.BooleanTypes.IntersectionBooleanType)
            if t.volume > 1e-6:
                hits += 1
                bb = t.boundingBox
                print('CLASH %-55s with %-6s %.4f cm3 at x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f' % (
                    label, enc.name.split()[0], t.volume, bb.minPoint.x * 10, bb.maxPoint.x * 10, bb.minPoint.y * 10,
                    bb.maxPoint.y * 10, bb.minPoint.z * 10, bb.maxPoint.z * 10))
    print('interference check: %d clashes over %d part bodies' % (hits, len(parts)))
    # ---- assembly: the cover comes straight down over the boards and the tray. Also against the LED board's solder tails
    # (up to 2.9 mm in front of the board), the board at its real 1.6 mm, and everything 0.3 mm off in X and Y
    fixed = [('Tray', bt)] + [q for q in parts if not q[0].startswith('LED')]
    led = [q for q in parts if q[0].startswith('LED')]
    assert led
    for drop in (0.0, 1.2, 2.45, 3.6, 4.75, 5.55):
        mt = adsk.core.Matrix3D.create()
        mt.translation = adsk.core.Vector3D.create(0, 0, (LED_DROP - drop) / 10)
        for (label, b) in led:
            q = tbm.copy(b)
            tbm.transform(q, mt)
            fixed.append(('LED board, drop %.1f' % drop, q))
        fixed.append(('J1 solder tails (2.9 mm), drop %.1f' % drop, box(-2.6, 0.4, -50.9, -8.5, 13.4 - drop, 14.9 - drop)))
    worst = {}
    for (dx, dy) in ((0, 0), (0.3, 0), (-0.3, 0), (0, 0.3), (0, -0.3)):
        for dz in [0.01, 0.25, 0.5, 1, 1.5, 2, 2.5] + list(range(3, 42)):
            mt = adsk.core.Matrix3D.create()
            mt.translation = adsk.core.Vector3D.create(dx / 10, dy / 10, dz / 10)
            for (label, b) in fixed:
                if label == 'Tray' and (dx or dy):        # the lip centres the cover on the tray
                    continue
                if label.startswith('Main') and dz < 12 and dx:   # shafts and levers centre it in X by then
                    continue
                t = tbm.copy(bc)
                tbm.transform(t, mt)
                assert tbm.booleanOperation(t, tbm.copy(b), adsk.fusion.BooleanTypes.IntersectionBooleanType)
                if t.volume > 1e-6:
                    key = (label, dx, dy)
                    if t.volume * 1000 > worst.get(key, (0, 0))[0]:
                        bb = t.boundingBox
                        worst[key] = (t.volume * 1000, dz, bb.minPoint.x * 10, bb.maxPoint.x * 10, bb.minPoint.y * 10,
                                      bb.maxPoint.y * 10, bb.minPoint.z * 10, bb.maxPoint.z * 10)
    for k, v in worst.items():
        print('SWEEP HIT %s cover off (%.1f, %.1f): %.2f mm3 at lift %.2f, x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f' % (k + v))
    print('assembly sweep: %d hits' % len(worst))
    app.activeViewport.fit()
