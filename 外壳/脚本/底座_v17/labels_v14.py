# Builds the v14 label polygons (2026-11-03; v11 with the top legend at 6 mm) and writes them as data for make_v14.py -> labels_v14.txt.
#   wall labels: Bahnschrift 600 / width 87, cap 3.2 mm, 0.6 mm ink gap between letters, M N W stretched 1.3 x in X.
#     Slicing showed a gap under one 0.42 mm line fills in, so the row must not rely on gaps that narrow.
#   top legend (optional, TOP below): Segoe Print Bold.
#   status icons: same shapes as front_icons.py with 0.55 mm strokes and 0.6 mm gaps.
# Local coordinates: s = to the viewer's right, t = up (mm), each item centred on its bounding box.
import math
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import front_icons as fi

sys.setrecursionlimit(100000)
PPM = 100           # same grid as front_icons (0.01 mm)
assert abs(fi.H - 1 / PPM) < 1e-9
BAHN = r'C:\Windows\Fonts\bahnschrift.ttf'
PRINT = r'C:\Windows\Fonts\segoeprb.ttf'
CAP, INK_GAP, STRETCH = 3.2, 0.6, 1.3
TOP = []            # optional top label(s): (text, cap height mm), e.g. [('Hello', 6.0)]; base_v17.py TOP_LABEL picks one


def font(path, cap, axes=None):
    f = ImageFont.truetype(path, 1000)
    if axes:
        f.set_variation_by_axes(axes)
    l, t, r, b = f.getbbox('H')
    f = ImageFont.truetype(path, int(round(1000 * cap * PPM / (b - t))))
    if axes:
        f.set_variation_by_axes(axes)
    return f


def wall_word(f, txt):
    pad = 30
    asc = f.getbbox('H')
    hh = asc[3] - asc[1]
    ps = []
    for ch in txt:
        l, t, r, b = f.getbbox(ch)
        im = Image.new('L', (r - l + 2 * pad, hh + 2 * pad), 0)
        ImageDraw.Draw(im).text((pad - l, pad - asc[1]), ch, fill=255, font=f)
        xs = np.where((np.array(im) > 127).any(0))[0]
        im = im.crop((xs[0], 0, xs[-1] + 1, im.height))
        if ch in 'MNW':
            im = im.resize((int(im.width * STRETCH), im.height), Image.BICUBIC)
        ps.append(np.array(im, dtype=float) / 255)
    gp = int(round(INK_GAP * PPM))
    out = np.zeros((ps[0].shape[0], sum(p.shape[1] for p in ps) + gp * (len(ps) - 1) + 2 * pad))
    x = pad
    for p in ps:
        out[:, x:x + p.shape[1]] = p
        x += p.shape[1] + gp
    return out


def line(f, txt):
    pad = 30
    l, t, r, b = f.getbbox(txt)
    im = Image.new('L', (r - l + 2 * pad, b - t + 2 * pad), 0)
    ImageDraw.Draw(im).text((pad - l, pad - t), txt, fill=255, font=f)
    return np.array(im, dtype=float) / 255


def loops_of(gray, name):
    """trace a coverage image: returns width, height, [(loop, is_hole)] centred on the bounding box"""
    f_ = 0.5 - gray[::-1]           # row 0 = lowest t, inside < 0
    f_[0, :] = f_[-1, :] = f_[:, 0] = f_[:, -1] = 0.5
    loops = [fi.dp_closed(l, fi.TOL) for l in fi.trace(f_, 0.0, 0.0)]
    loops = [l for l in loops if abs(fi.area(l)) > 0.01]
    pts = [p for l in loops for p in l]
    sx = (min(p[0] for p in pts) + max(p[0] for p in pts)) / 2
    sy = (min(p[1] for p in pts) + max(p[1] for p in pts)) / 2
    out = []
    for a in loops:
        depth = sum(1 for b in loops if b is not a and fi.inside(a[0], b))
        assert depth < 2, name + ': island inside a counter'
        out.append(([(round(x - sx, 3), round(y - sy, 3)) for x, y in a], depth == 1))
    w = max(p[0] for l, _ in out for p in l) * 2
    h = max(p[1] for l, _ in out for p in l) * 2
    print('%-18s %d loops (%d counters), %d points, %.2f x %.2f mm' % (name, len(out), sum(h_ for _, h_ in out), sum(len(l) for l, _ in out), w, h))
    return w, h, out


# ---- status icons
W, GAP = 0.55, 0.6


def mic(X, Y):
    cap_r, cap_top = 0.55, 4.0
    rc = cap_r + GAP + W / 2                    # holder centre-line radius
    tc = 0.4 + 0.55 + W / 2 + rc                # base 0.4, stem 0.55 visible
    cap = fi.seg(X, Y, (0, tc), (0, cap_top - cap_r)) - cap_r
    arc = [(rc * math.cos(math.radians(a)), tc + rc * math.sin(math.radians(a))) for a in range(180, 361, 6)]
    holder = fi.stroke(X, Y, [(-rc, cap_top - cap_r)] + arc + [(rc, cap_top - cap_r)], W)
    stem = fi.seg(X, Y, (0, tc - rc), (0, 0.3)) - W / 2
    base = fi.seg(X, Y, (-0.85, 0.2), (0.85, 0.2)) - 0.2
    return np.minimum(np.minimum(cap, holder), np.minimum(stem, base))


def mute(X, Y):
    a, b = (-1.55, 3.72), (1.55, 0.28)
    n = math.hypot(b[0] - a[0], b[1] - a[1])
    u = ((b[0] - a[0]) / n, (b[1] - a[1]) / n)
    slash = fi.seg(X, Y, a, b) - W / 2
    band = fi.seg(X, Y, (a[0] - 2 * u[0], a[1] - 2 * u[1]), (b[0] + 2 * u[0], b[1] + 2 * u[1])) - (W / 2 + GAP)
    return np.minimum(np.maximum(mic(X, Y), -band), slash)


def denoise(X, Y):
    # noisy zigzag turning into a clean sine: every period wide enough to keep GAP between neighbouring strokes
    A = 1.0
    zig = [(-2.45, 0.0), (-2.05, A), (-1.05, -A), (-0.45, A * 0.7)]
    s0 = -0.45 + A * 0.7 / 3.0
    sine = [(s0 + 2.6 * k / 40, -A * math.sin(2 * math.pi * k / 40)) for k in range(41)]
    return fi.stroke(X, Y, zig + [(s0, 0.0)] + sine[1:], W)


if __name__ == '__main__':
    fw = font(BAHN, CAP, [600, 87])
    items = {t: loops_of(wall_word(fw, t), t) for t in ('DENOISE', 'MUTE', 'MODE', 'GAIN', 'POWER')}
    for t, cap in TOP:
        items[t] = loops_of(line(font(PRINT, cap), t), t)
    icons = [fi.build(mic, 'capture'), fi.build(mute, 'mute'), fi.build(denoise, 'denoise')]
    with open('labels_v14.txt', 'w', encoding='utf-8', newline='\n') as fo:
        fo.write("    # generated by labels_v14.py: name -> (width, height, [(hole, loop)]), s to the viewer's right, t up, mm\n")
        fo.write('    GLYPHS = {\n')
        for name, (w, h, loops) in items.items():
            fo.write('        %r: (%.2f, %.2f, [\n' % (name, w, h))
            for l, hole in loops:
                fo.write('            (%r, [' % hole + ', '.join('(%g, %g)' % p for p in l) + ']),\n')
            fo.write('        ]),\n')
        fo.write('    }\n')
        fo.write('    STATUS_ICONS = [\n')
        for w, h, loops in icons:
            fo.write('        (%.2f, %.2f, [\n' % (w, h))
            for l in loops:
                fo.write('            [' + ', '.join('(%g, %g)' % p for p in l) + '],\n')
            fo.write('        ]),\n')
        fo.write('    ]\n')
    # quick look at the three icons and the top legend
    sc = 40
    im = Image.new('L', (int(16 * sc), int(5 * sc)), 40)
    d = ImageDraw.Draw(im)
    x = 0.5
    for w, h, loops in icons:
        for l in loops:
            d.polygon([((x + w / 2 + s) * sc, (2.5 - t) * sc) for s, t in l], fill=240)
        x += w + 0.8
    im.save(sys.argv[1] if len(sys.argv) > 1 else 'labels_v11_icons.png')
    print('icons row width %.2f' % (x - 0.8 - 0.5))
