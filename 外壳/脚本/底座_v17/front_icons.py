# Builds the front-panel status icons for base v7 / v8 (2026-10-29) and writes them as polygon data for labels_v7.txt.
#   capture (mic), mute (mic with a slash, cleared around the slash), denoise (noisy zigzag turning into a clean sine)
# Shapes are signed-distance fields on a 0.01 mm grid (union = min, difference = max(a, -b)), traced with marching
# squares and simplified, so the sketch gets plain closed polygons with no holes and no overlaps.
# Local coordinates: s = to the viewer's right, t = up (mm), each icon centred on its bounding box.
import math
import sys

import numpy as np

H = 0.01            # grid step, mm
TOL = 0.008         # polygon simplification tolerance, mm


def seg(X, Y, a, b):
    (ax, ay), (bx, by) = a, b
    dx, dy = bx - ax, by - ay
    t = np.clip(((X - ax) * dx + (Y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(X - ax - t * dx, Y - ay - t * dy)


def stroke(X, Y, pts, w):
    d = seg(X, Y, pts[0], pts[1])
    for a, b in zip(pts[1:], pts[2:]):
        d = np.minimum(d, seg(X, Y, a, b))
    return d - w / 2


# ---- the icons (all in mm, total height 4.0)
MIC_W = 0.45         # stroke of holder / stem / slash (v8: slimmer mic, was 0.5)
GAP = 0.45           # clear band around the mute slash


def mic(X, Y):
    rc, cap_r, cap_top = 1.125, 0.5, 4.0        # holder centre-line radius, capsule radius, capsule top (0.4 clear
    tc = 0.4 + 0.65 + MIC_W / 2 + rc             # between capsule and holder); base 0.4, stem 0.65 visible
    cap = seg(X, Y, (0, tc), (0, cap_top - cap_r)) - cap_r
    arc = [(rc * math.cos(math.radians(a)), tc + rc * math.sin(math.radians(a))) for a in range(180, 361, 6)]
    holder = stroke(X, Y, [(-rc, cap_top - cap_r)] + arc + [(rc, cap_top - cap_r)], MIC_W)
    stem = seg(X, Y, (0, tc - rc), (0, 0.3)) - MIC_W / 2
    base = seg(X, Y, (-0.75, 0.2), (0.75, 0.2)) - 0.2
    return np.minimum(np.minimum(cap, holder), np.minimum(stem, base))


def mute(X, Y):
    a, b = (-1.3, 3.75), (1.3, 0.25)            # top-left to bottom-right, round ends inside the 4.0 height
    n = math.hypot(b[0] - a[0], b[1] - a[1])
    u = ((b[0] - a[0]) / n, (b[1] - a[1]) / n)
    slash = seg(X, Y, a, b) - MIC_W / 2
    band = seg(X, Y, (a[0] - 2 * u[0], a[1] - 2 * u[1]), (b[0] + 2 * u[0], b[1] + 2 * u[1])) - (MIC_W / 2 + GAP)
    return np.minimum(np.maximum(mic(X, Y), -band), slash)


def denoise(X, Y):
    A, w = 1.0, 0.5
    zig = [(-1.75, 0.0), (-1.4, A), (-0.85, -A), (-0.35, A * 0.75)]
    s0 = -0.35 + A * 0.75 / 3.0                  # zigzag comes down into the sine start with about the sine's slope
    sine = [(s0 + 1.8 * k / 40, -A * math.sin(2 * math.pi * k / 40)) for k in range(41)]
    return stroke(X, Y, zig + [(s0, 0.0)] + sine[1:], w)


# ---- marching squares
def trace(f, x0, y0):
    ny, nx = f.shape
    ins = f < 0
    case = (ins[:-1, :-1] * 1 + ins[:-1, 1:] * 2 + ins[1:, 1:] * 4 + ins[1:, :-1] * 8)
    js, is_ = np.nonzero((case != 0) & (case != 15))
    nb = {}

    def pt(key):
        kind, i, j = key
        fa = f[j, i]
        fb = f[j, i + 1] if kind == 'h' else f[j + 1, i]
        t = fa / (fa - fb)
        return (x0 + (i + (t if kind == 'h' else 0)) * H, y0 + (j + (t if kind == 'v' else 0)) * H)

    def link(a, b):
        nb.setdefault(a, []).append(b)
        nb.setdefault(b, []).append(a)
    for j, i in zip(js, is_):
        c = case[j, i]
        e = [('h', i, j), ('v', i + 1, j), ('h', i, j + 1), ('v', i, j)]
        cross = [k for k, (p, q) in enumerate(((0, 1), (1, 2), (2, 3), (3, 0)))
                 if bool(c >> p & 1) != bool(c >> q & 1)]
        if len(cross) == 2:
            link(e[cross[0]], e[cross[1]])
        else:                                        # saddle: decide by the centre value
            centre_in = (f[j, i] + f[j, i + 1] + f[j + 1, i + 1] + f[j + 1, i]) < 0
            if (c == 5) == centre_in:
                link(e[0], e[1]); link(e[2], e[3])
            else:
                link(e[3], e[0]); link(e[1], e[2])
    loops, seen = [], set()
    for start in nb:
        if start in seen:
            continue
        loop, prev, cur = [], None, start
        while True:
            seen.add(cur)
            loop.append(pt(cur))
            nxt = [k for k in nb[cur] if k != prev]
            if not nxt or nxt[0] == start or (len(loop) > 2 and nxt[0] in seen):
                break
            prev, cur = cur, nxt[0]
        loops.append(loop)
    return loops


def dp(pts, tol):
    if len(pts) < 3:
        return pts
    a, b = np.array(pts[0]), np.array(pts[-1])
    ab = b - a
    n = np.hypot(*ab)
    P = np.array(pts)
    if n < 1e-12:
        d = np.hypot(*(P - a).T)
    else:
        d = np.abs(ab[0] * (P[:, 1] - a[1]) - ab[1] * (P[:, 0] - a[0])) / n
    k = int(np.argmax(d))
    if d[k] <= tol:
        return [pts[0], pts[-1]]
    return dp(pts[:k + 1], tol)[:-1] + dp(pts[k:], tol)


def dp_closed(loop, tol):
    P = np.array(loop)
    k = int(np.argmax(np.hypot(*(P - P[0]).T)))
    return dp(loop[:k + 1], tol)[:-1] + dp(loop[k:] + [loop[0]], tol)[:-1]


def inside(p, poly):
    x, y = p
    c = False
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            c = not c
    return c


def area(poly):
    return 0.5 * sum(x1 * y2 - x2 * y1 for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]))


def build(fn, name):
    x0, y0 = -3.0, -2.0
    xs = x0 + H * np.arange(int(6.0 / H) + 1)
    ys = y0 + H * np.arange(int(8.0 / H) + 1)
    X, Y = np.meshgrid(xs, ys)
    f = fn(X, Y)
    f[0, :] = f[-1, :] = f[:, 0] = f[:, -1] = 1.0
    loops = [dp_closed(l, TOL) for l in trace(f, x0, y0)]
    loops = [l for l in loops if abs(area(l)) > 0.01]
    for a in loops:
        for b in loops:
            assert a is b or not inside(a[0], b), name + ': nested loop (hole) - the sketch would cut it'
    pts = [p for l in loops for p in l]
    sx = (min(p[0] for p in pts) + max(p[0] for p in pts)) / 2
    sy = (min(p[1] for p in pts) + max(p[1] for p in pts)) / 2
    loops = [[(round(x - sx, 3), round(y - sy, 3)) for x, y in l] for l in loops]
    w = max(p[0] for l in loops for p in l) * 2
    h = max(p[1] for l in loops for p in l) * 2
    print('%-8s %d loops, %d points, %.2f x %.2f mm, cut area %.2f mm2' % (
        name, len(loops), sum(len(l) for l in loops), w, h, sum(abs(area(l)) for l in loops)))
    return w, h, loops


if __name__ == '__main__':
    out_txt = sys.argv[1] if len(sys.argv) > 1 else 'front_icons.txt'
    icons = [build(mic, 'capture'), build(mute, 'mute'), build(denoise, 'denoise')]
    with open(out_txt, 'w', encoding='utf-8', newline='\n') as fo:
        fo.write('    # generated by front_icons.py: (width, height, loops) per icon, s to the viewer\'s right, t up, mm\n')
        fo.write('    STATUS_ICONS = [\n')
        for w, h, loops in icons:
            fo.write('        (%.2f, %.2f, [\n' % (w, h))
            for l in loops:
                fo.write('            [' + ', '.join('(%g, %g)' % p for p in l) + '],\n')
            fo.write('        ]),\n')
        fo.write('    ]\n')
    print('written', out_txt)
