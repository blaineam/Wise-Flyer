"""Birds. Each has three wing poses, played in the owl's own order: down, mid, up."""
import math, sys
import skia
from common import *

W, H = 49, 48
POSES = ('down', 'mid', 'up')
BODY_Y = {'down': 20.5, 'mid': 24.0, 'up': 31.0}
# wing geometry per pose, relative to the shoulder: wrist, then feather tips from outermost to innermost
WING = {
    'up':   dict(wrist=(-5.5, -15), tips=[(-6.5, -27), (-11.5, -25.5), (-16, -21.5), (-18.5, -16), (-18, -10), (-14, -4.5)]),
    'mid':  dict(wrist=(-6.5, 5), tips=[(-13, 15.5), (-10, 17), (-6.5, 16.5), (-3.5, 14.5), (-1.5, 11.5), (0.5, 8.5)]),
    'down': dict(wrist=(-5.5, 12.5), tips=[(-8, 25.5), (-13, 24.2), (-17, 20.5), (-18.5, 15), (-17, 9.5), (-12.5, 4.5)]),
}


def feather(c, bx, by, tx, ty, w, col, tip=None, line=None):
    dx, dy = tx - bx, ty - by; L = math.hypot(dx, dy) or 1; nx, ny = -dy / L, dx / L
    p = skia.Path(); p.moveTo(bx + nx * w * .35, by + ny * w * .35)
    p.cubicTo(bx + dx * .35 + nx * w, by + dy * .35 + ny * w, bx + dx * .85 + nx * w * .95, by + dy * .85 + ny * w * .95, tx, ty)
    p.cubicTo(bx + dx * .85 - nx * w * .8, by + dy * .85 - ny * w * .8, bx + dx * .35 - nx * w * .8, by + dy * .35 - ny * w * .8, bx - nx * w * .35, by - ny * w * .35)
    p.close()
    c.drawPath(p, linear(bx, by, tx, ty, [(0, col), (.62, col), (.86, tip or col), (1, tip or col)]))
    if line: c.drawLine(bx + dx * .25, by + dy * .25, bx + dx * .95, by + dy * .95, paint(line, .55, stroke=.45))


def wing(c, sx, sy, pose, cols, scale=1.0, lean=0.0, far=False):
    """cols: covert, mid, primary, tip, line"""
    g = WING[pose]; r = math.radians(lean); s = scale
    def m(p):
        x, y = p[0] * s, p[1] * s
        return sx + x * math.cos(r) - y * math.sin(r), sy + x * math.sin(r) + y * math.cos(r)
    covert, midc, prim, tip, line = cols
    wx, wy = m(g['wrist']); n = len(g['tips'])
    # primaries, inner first so the outer ones lie on top
    for i in reversed(range(n)):
        t = i / (n - 1); tx, ty = m(g['tips'][i])
        bx, by = wx + (sx - wx) * t * .9, wy + (sy - wy) * t * .9
        feather(c, bx, by, tx, ty, 2.9 * s, prim if i < 4 else mix(prim, midc, .6), tip, line)
    # second row
    for i in reversed(range(n)):
        t = i / (n - 1); tx, ty = m(g['tips'][i])
        bx, by = wx + (sx - wx) * t, wy + (sy - wy) * t
        feather(c, bx, by, bx + (tx - bx) * .62, by + (ty - by) * .62, 2.7 * s, midc, None, line)
    # coverts along the arm
    for i in reversed(range(n)):
        t = i / (n - 1); tx, ty = m(g['tips'][i])
        bx, by = wx + (sx - wx) * t, wy + (sy - wy) * t
        feather(c, bx, by, bx + (tx - bx) * .34, by + (ty - by) * .34, 2.5 * s, covert)
    lead = skia.Path(); lead.moveTo(sx, sy); ox, oy = m(g['tips'][0])
    lead.quadTo(wx + (wx - ox) * .12, wy + (wy - oy) * .12, wx + (ox - wx) * .45, wy + (oy - wy) * .45)
    c.drawPath(lead, paint(mix(covert, '#ffffff', .18), stroke=1.5 * s))
    if far:
        pass


def batwing(c, sx, sy, pose, bone, skin, skin2, scale=1.0, lean=0.0):
    g = WING[pose]; r = math.radians(lean); s = scale
    m = lambda p: (sx + (p[0] * math.cos(r) - p[1] * math.sin(r)) * s, sy + (p[0] * math.sin(r) + p[1] * math.cos(r)) * s)
    w = m(g['wrist']); t = [m(g['tips'][i]) for i in (0, 2, 4)] + [m((-7, 2 if pose != 'up' else 1))]
    p = skia.Path(); p.moveTo(sx, sy); p.quadTo(*[(a + b) / 2 + d for a, b, d in zip((sx, sy), w, (1.5, 0))], *w); p.lineTo(*t[0])
    for a, b in zip(t, t[1:]):
        q = ((a[0] + b[0]) / 2 * .72 + w[0] * .28, (a[1] + b[1]) / 2 * .72 + w[1] * .28); p.quadTo(*q, *b)
    p.close()
    c.drawPath(p, linear(*w, *t[1], [(0, skin), (1, skin2)]))
    for q in t[:3]: c.drawLine(*w, *q, paint(bone, stroke=1.0 * s))
    c.drawLine(sx, sy, *w, paint(bone, stroke=2.0 * s))
    c.drawCircle(*w, 1.1 * s, paint(mix(bone, '#ffffff', .3)))


def eye(c, x, y, r=1.7, iris='#1b1830', ring=None):
    if ring: c.drawCircle(x, y, r + 1.0, paint(ring))
    c.drawCircle(x, y, r, paint(iris)); c.drawCircle(x + .55, y - .6, r * .42, paint('#ffffff'))


def body(c, y, top, belly, tail, spec):
    """Tail, body and head outline with soft shading. Returns the head centre."""
    k = spec
    hx, hy, hr = k.get('head', (37, -3.5, 6.2)); hy += y
    tl = k.get('tail_len', 1.0); tw = k.get('tail_w', 1.0)
    # tail feathers
    for i, (dy, w) in enumerate(((3.4, 2.0), (-1.2, 2.0), (1.2, 2.2))):
        cc = tail[i % len(tail)]
        feather(c, 15, y + .8, 15 - 13.5 * tl, y + dy * tw + k.get('tail_drop', 1.0), w * tw, cc, k.get('tail_tip'), None)
    p = skia.Path(); p.moveTo(11, y + .8)
    p.cubicTo(16, y - 5.5, 25, y - 7.2, 31, y - 6.6)
    p.cubicTo(35, y - 8, hx, hy - hr, hx, hy - hr)
    p.cubicTo(hx + hr * 1.35, hy - hr, hx + hr * 1.35, hy + hr, hx, hy + hr)
    p.cubicTo(37, y + 6.5, 30, y + 8.2, 25, y + 7.4)
    p.cubicTo(19, y + 6.6, 15, y + 3.6, 11, y + .8); p.close()
    c.save(); c.clipPath(p, doAntiAlias=True)
    c.drawPaint(linear(0, y - 8, 0, y + 8, [(0, mix(top, '#ffffff', .14)), (.45, top), (1, mix(top, '#000000', .16))]))
    b = skia.Path(); b.moveTo(12, y + 4); b.cubicTo(20, y + 1.5, 30, y + 2.5, hx + 1, hy + hr * .35); b.lineTo(48, y + 12); b.lineTo(12, y + 12); b.close()
    c.drawPath(b, linear(0, y, 0, y + 8, [(0, belly), (1, mix(belly, '#241c40', .22))]))
    c.restore()
    return hx, hy, hr, p


def beak_short(c, hx, hy, hr, col, L=4.2, drop=2.0, h=2.3):
    x = hx + hr * .82
    p = skia.Path(); p.moveTo(x, hy - h * .55); p.quadTo(x + L * .8, hy - h * .5, x + L, hy + drop); p.quadTo(x + L * .5, hy + h * .8, x - .4, hy + h * .75); p.close()
    c.drawPath(p, linear(0, hy - h, 0, hy + h, [(0, mix(col, '#ffffff', .25)), (1, mix(col, '#000000', .2))]))


def feet(c, y, col):
    for x in (19, 21.5): c.drawLine(x + 2, y + 6, x - 3, y + 8.8, paint(col, stroke=1.0))


# ---------------------------------------------------------------- the flock

def standard(pose, *, top, belly, tail, wingc, farc=None, beak, head=None, spec=None, extra=None, feetc='#6b5a78', eyekw=None, wscale=1.0, under=None):
    spec = spec or {}
    def d(c):
        y = BODY_Y[pose]; sx, sy = 28.5, y - 2.5
        far = farc or tuple(mix(w, '#1a1440', .3) for w in wingc)
        wing(c, sx + 4.5, sy + .5, pose, far, wscale * .9, 24 if pose == 'up' else -20 if pose == 'down' else -12)
        if under: under(c, y)
        feet(c, y, feetc)
        hx, hy, hr, _ = body(c, y, top, belly, tail, spec)
        if head: head(c, hx, hy, hr, y)
        if isinstance(beak, str): beak_short(c, hx, hy, hr, beak)
        else: beak(c, hx, hy, hr)
        ek = dict(r=1.6); ek.update(eyekw or {}); eye(c, hx + 2.0, hy - 1.0, **ek)
        if extra: extra(c, hx, hy, hr, y)
        wing(c, sx, sy, pose, wingc, wscale)
    return d


def cap(c, hx, hy, hr, col, frac=.0):
    c.save(); p = skia.Path(); p.addCircle(hx, hy, hr); c.clipPath(p, doAntiAlias=True)
    c.drawRect(skia.Rect.MakeLTRB(hx - hr, hy - hr, hx + hr, hy + hr * frac), paint(col)); c.restore()


def crest(c, hx, hy, hr, cols, n=3, L=6.5, a0=205, da=16):
    for i in reversed(range(n)):
        a = math.radians(a0 + i * da); feather(c, hx - 1, hy - hr * .55, hx - 1 + math.cos(a) * (L - i * .7) , hy - hr * .55 + math.sin(a) * (L - i * .7), 1.3, cols[i % len(cols)])


def toucan(pose):
    def bk(c, hx, hy, hr):
        x = hx + hr * .55
        p = skia.Path(); p.moveTo(x, hy - 3.4); p.cubicTo(x + 4, hy - 5.2, x + 9, hy - 3.2, x + 9.2, hy + 3.2); p.cubicTo(x + 6, hy + 1.6, x + 3, hy + 2.6, x, hy + 2.6); p.close()
        c.drawPath(p, linear(x, 0, x + 9, 0, [(0, '#ff9f5a'), (.55, '#ff6b4a'), (.8, '#e23d6d'), (1, '#4b2a6b')]))
        c.drawLine(x + .5, hy + .2, x + 7.6, hy + .6, paint('#7a2547', .7, stroke=.5))
    def hd(c, hx, hy, hr, y):
        c.drawOval(skia.Rect.MakeXYWH(hx - 4.4, hy - 2.4, 8.6, 8.6), paint('#fdf4ee')); c.drawCircle(hx + 2, hy - 1, 2.9, paint('#53c7e8'))
    return standard(pose, top='#2a2547', belly='#2f2a52', tail=['#1f1b3a', '#2a2547', '#e2465f'], wingc=('#3c3568', '#2c2750', '#221d42', '#17132f', '#4d4582'),
                    beak=bk, head=hd, spec=dict(head=(34.5, -3.8, 6.0)), feetc='#53c7e8')


def cardinal(pose):
    def hd(c, hx, hy, hr, y):
        crest(c, hx, hy, hr, ['#ff5a5f', '#e63950', '#ff7a6e'], 3, 8.5, 212, 15)
        c.drawOval(skia.Rect.MakeXYWH(hx + 1.6, hy - 1.6, 6.4, 5.6), paint('#2c1430'))
    return standard(pose, top='#e63950', belly='#ff7466', tail=['#b32246', '#e63950', '#c92b4b'], wingc=('#f0495a', '#cf2f4c', '#a81f43', '#7d163b', '#ff8a84'),
                    beak='#ff9a4d', head=hd, eyekw=dict(iris='#120a1c'), feetc='#8a4a4a')


def bluejay(pose):
    def hd(c, hx, hy, hr, y):
        crest(c, hx, hy, hr, ['#3f8cff', '#2f6fe0'], 3, 8, 208, 16)
        c.drawOval(skia.Rect.MakeXYWH(hx - 2.5, hy - 1.8, 9, 7), paint('#f4f8ff')); c.drawPath(smooth([(hx - 3.8, hy - 1), (hx - 3, hy + 4), (hx + 2, hy + 6.2)]), paint('#1c2a5a', stroke=1.3))
    def ex(c, hx, hy, hr, y): pass
    return standard(pose, top='#4c97ff', belly='#e9f1ff', tail=['#2b5fd0', '#5aa4ff', '#2f6fe0'], wingc=('#5ba6ff', '#3b82f0', '#2c62d6', '#f4f8ff', '#1c2f78'),
                    beak='#2a2f55', head=hd, spec=dict(tail_tip='#ffffff'), extra=ex, feetc='#3a3f66')


def macaw(pose):
    def bk(c, hx, hy, hr):
        x = hx + hr * .7; p = skia.Path(); p.moveTo(x - 1, hy - 3.2); p.cubicTo(x + 4.6, hy - 3.8, x + 5.6, hy + 1, x + 3.4, hy + 5); p.cubicTo(x + 2.6, hy + 2.2, x + 1, hy + 2.6, x - 1, hy + 3); p.close()
        c.drawPath(p, linear(0, hy - 3, 0, hy + 5, [(0, '#fff3ea'), (.6, '#d9cbd6'), (1, '#4a3f5f')]))
    def hd(c, hx, hy, hr, y): c.drawOval(skia.Rect.MakeXYWH(hx - .5, hy - 2.6, 6.6, 6.4), paint('#fff6f2')); [c.drawLine(hx + .8, hy + 1 + i * 1.1, hx + 4, hy + .8 + i * 1.1, paint('#ff5a5f', stroke=.4)) for i in range(2)]
    return standard(pose, top='#ff4d5a', belly='#ff6a5c', tail=['#2f6fe0', '#ff4d5a', '#22b8c9'], wingc=('#ff5f62', '#19c3b2', '#2f7bff', '#1f3fae', '#0f2b7a'),
                    beak=bk, head=hd, spec=dict(tail_len=1.12, tail_w=1.05, head=(35.5, -4.2, 6.0)), feetc='#5a5068')


def snowy(pose):
    def bk(c, hx, hy, hr): c.drawPath(poly([(hx + 5.0, hy + .2), (hx + 7.0, hy + 2.8), (hx + 4.4, hy + 2.4)]), paint('#3a3558'))
    def hd(c, hx, hy, hr, y):
        c.drawCircle(hx + 1.2, hy + .2, 5.2, paint('#ffffff'))
        for a in range(5): c.drawCircle(hx - 4 + a * 1.7, hy - 5.2 + abs(a - 2) * .5, .55, paint('#8b93b8'))
    def ex(c, hx, hy, hr, y):
        for i, (x, yy) in enumerate(((20, 3), (24, 5), (28, 4), (32, 5.4), (17, .4), (22, -.6))): c.drawArc(skia.Rect.MakeXYWH(x, y + yy, 2.6, 1.8), 10, 160, False, paint('#8b93b8', stroke=.7))
    return standard(pose, top='#eef2ff', belly='#ffffff', tail=['#cfd7f2', '#eef2ff', '#dfe5fa'], wingc=('#ffffff', '#e6ebfb', '#d3dbf4', '#8791bb', '#9aa3c8'),
                    beak=bk, head=hd, spec=dict(head=(36, -2.6, 6.8), tail_len=.85), extra=ex, eyekw=dict(iris='#201a3a', ring='#ffb45e', r=1.5), feetc='#c9d0ea')


def puffin(pose):
    def bk(c, hx, hy, hr):
        x = hx + hr * .72; p = skia.Path(); p.moveTo(x - .6, hy - 3.6); p.cubicTo(x + 3.4, hy - 3.6, x + 5.6, hy - .4, x + 5.4, hy + 1.8); p.cubicTo(x + 3, hy + 3.4, x + 1, hy + 3.6, x - .6, hy + 3.4); p.close()
        c.save(); c.clipPath(p, doAntiAlias=True); c.drawPaint(paint('#ff7043')); c.drawRect(skia.Rect.MakeXYWH(x - 1, hy - 6, 2.1, 12), paint('#4a5a8a')); c.drawRect(skia.Rect.MakeXYWH(x + 1.1, hy - 6, .9, 12), paint('#ffe1d2')); c.restore()
    def hd(c, hx, hy, hr, y): c.drawOval(skia.Rect.MakeXYWH(hx - 3.4, hy - 3.4, 9.4, 8.4), paint('#ffffff')); c.drawPath(poly([(hx + 1, hy - 3), (hx + 4, hy - 1), (hx + 1, hy + .8)]), paint('#ff7043'))
    return standard(pose, top='#262a4a', belly='#ffffff', tail=['#1d2140', '#262a4a', '#1d2140'], wingc=('#3a4070', '#2c3158', '#222648', '#151936', '#50578c'),
                    beak=bk, head=hd, spec=dict(tail_len=.62, head=(35.5, -3.4, 6.4)), feetc='#ff7043', wscale=.9)


# mythic flock

def phoenix(pose):
    def un(c, y):
        for i, (dx, dy, col) in enumerate(((-15, 6, '#c2186a'), (-16, 1.5, '#ff4d6d'), (-14, -3, '#ff8a5c'), (-15.5, 3.6, '#ffb48a'))):
            p = skia.Path(); p.moveTo(16, y + 1); p.cubicTo(10, y + 1 - dy, 6, y + dy * 1.7, 16 + dx, y + dy); p.cubicTo(6, y + dy * 1.1 + 2.4, 12, y + 5, 17, y + 3.4); p.close(); c.drawPath(p, paint(col))
    def hd(c, hx, hy, hr, y): crest(c, hx, hy, hr, ['#ffd0b0', '#ff7a5c', '#ff3d77'], 4, 9.5, 200, 15); cap(c, hx, hy, hr, '#ff9472', -.35)
    return standard(pose, top='#ff5a63', belly='#ffc3a0', tail=['#ff3d77', '#ff8a5c', '#ffb48a'], wingc=('#ffb89a', '#ff7a5c', '#ff3f6e', '#a5127a', '#ffe0cc'),
                    beak='#5a1c5e', head=hd, under=un, spec=dict(tail_len=1.05), eyekw=dict(iris='#4a0f52'), feetc='#a5127a', wscale=1.04)


def dragon(pose):
    def d(c):
        y = BODY_Y[pose]; sx, sy = 27.5, y - 3
        batwing(c, sx + 5, sy, pose, '#1d6a78', '#5b3fa0', '#3d2a80', .9, 24 if pose == 'up' else -20 if pose == 'down' else -12)
        p = skia.Path(); p.moveTo(20, y + 1); p.cubicTo(11, y + 8, 7, y - 4, 2, y + 1.5); p.cubicTo(7, y + 1, 9, y + 11, 20, y + 6); p.close()
        c.drawPath(p, linear(0, 0, 20, 0, [(0, '#1aa39a'), (1, '#2fd0b4')])); c.drawPath(poly([(3.4, y + .6), (-.2, y - 3.2), (.4, y + 4.4)]), paint('#ff6f91'))
        for x in (22, 28): c.drawLine(x, y + 5, x - 2.5, y + 9, paint('#1c8f8c', stroke=2.2))
        hx, hy, hr, bp = body(c, y, '#2fd0b4', '#d6fff0', ['#2fd0b4'], dict(head=(36.5, -5, 5.6), tail_len=.1))
        for i in range(5): c.drawPath(poly([(14 + i * 4, y - 3.2 - i * .8), (16 + i * 4, y - 7.4 - i * .8), (18 + i * 4, y - 4.2 - i * .7)]), paint('#ff6f91'))
        c.drawPath(smooth([(hx + 1, hy - 1.5), (hx + 6, hy - .6), (hx + 9.6, hy + 1.4), (hx + 8.4, hy + 4.4), (hx + 2, hy + 5)], True), linear(0, hy - 2, 0, hy + 5, [(0, '#3fe0c2'), (.6, '#2fd0b4'), (1, '#c9fbe8')]))
        c.drawCircle(hx + 8.4, hy + 1.4, .55, paint('#0f5a5e')); c.drawPath(smooth([(hx + 9, hy + 3.2), (hx + 6, hy + 3.6), (hx + 3.6, hy + 2.8)]), paint('#0f5a5e', stroke=.6))
        for a in (0, 2.6): c.drawPath(smooth([(hx - 1 + a, hy - 4.2), (hx - 3.4 + a, hy - 8), (hx - 6.4 + a, hy - 9.6)]), paint('#ffe6f0', stroke=1.6))
        eye(c, hx + 2.4, hy - 1.4, 1.9, '#2a1050')
        batwing(c, sx, sy, pose, '#2bb5a6', '#a77bff', '#6d4be0', 1.04)
    return d


def papercrane(pose):
    A, B, C, D = '#ffffff', '#dfe6ff', '#b9c5f5', '#8d9ce0'
    def d(c):
        y = BODY_Y[pose] + 1; g = WING[pose]; t = g['tips'][0]; w = g['tips'][2]
        sx, sy = 27, y
        P = lambda pts, col: (c.drawPath(poly(pts), paint(col)), c.drawPath(poly(pts), paint(col, stroke=.3)))
        P([(sx + 4, sy), (sx + 9 + t[0] * .2, sy + t[1] * .82), (sx + w[0] * .1 + 3, sy + w[1] * .3)], C)
        P([(16, y + 3), (1, y - 7), (20, y - 1)], C); P([(16, y + 3), (1, y - 7), (19, y + 5)], D)
        P([(29, y + 2), (39, y - 11), (34, y + 4)], B); P([(39, y - 11), (34, y + 4), (37.6, y - 5)], C)
        P([(39, y - 11), (47.5, y - 6.2), (38.2, y - 7.4)], A); P([(43, y - 8.7), (47.5, y - 6.2), (40.6, y - 7.1)], '#ff7f9c')
        P([(14, y), (36, y), (25, y + 9)], B); P([(14, y), (25, y - 2.5), (25, y + 9)], A)
        P([(sx + 5, sy + 1), (sx + t[0], sy + t[1]), (sx - 9, sy + 1)], A)
        P([(sx + 5, sy + 1), (sx + t[0], sy + t[1]), (sx - 1, sy + 1)], B)
        c.drawLine(sx + t[0], sy + t[1], sx - 1, sy + 1, paint(D, .8, stroke=.4))
        c.drawCircle(41, y - 8.2, .7, paint('#2a2550'))
    return d


def robo(pose):
    M, L, K = '#8fa6d8', '#dfe9ff', '#3d4a80'
    def d(c):
        y = BODY_Y[pose]; sx, sy = 27, y - 2
        def blades(ox, oy, lean, dark):
            g = WING[pose]; r = math.radians(lean)
            m = lambda p: (ox + p[0] * math.cos(r) - p[1] * math.sin(r), oy + p[0] * math.sin(r) + p[1] * math.cos(r))
            wr = m(g['wrist'])
            for i in reversed(range(5)):
                tt = i / 4; tx, ty = m(g['tips'][i]); bx, by = wr[0] + (ox - wr[0]) * tt, wr[1] + (oy - wr[1]) * tt
                dx, dy = tx - bx, ty - by; q = math.hypot(dx, dy); nx, ny = -dy / q * 2.0, dx / q * 2.0
                pp = [(bx + nx, by + ny), (tx + nx * .8, ty + ny * .8), (tx - nx * .4, ty - ny * .4), (bx - nx, by - ny)]
                c.drawPath(poly(pp), linear(bx, by, tx, ty, [(0, mix(L, K, .55 if dark else 0)), (1, mix(M, K, .6 if dark else .1))])); c.drawPath(poly(pp), paint(K, .8, stroke=.4))
                c.drawLine(bx + dx * .72, by + dy * .72, tx, ty, paint('#43e8ff', .4 if dark else 1, stroke=.9))
            c.drawLine(ox, oy, *wr, paint(mix(K, '#000000', .1) if dark else M, stroke=2.4)); c.drawCircle(*wr, 1.6, paint(L if not dark else M))
        blades(sx + 5, sy, 24 if pose == 'up' else -20 if pose == 'down' else -12, True)
        for i, dy in enumerate((3.4, -1, 1.2)): c.drawPath(poly([(15, y - 1.4), (3, y + dy - .6), (3, y + dy + 1.8), (15, y + 2.8)]), paint(mix(M, K, .2 + i * .15)))
        c.drawCircle(3, y + 1.4, 1.3, paint('#ff7ad1'))
        hx, hy, hr, bp = body(c, y, M, L, [M], dict(head=(36, -2.8, 6.8), tail_len=.05))
        c.drawPath(bp, paint(K, .85, stroke=.6))
        for x in (17, 22, 32): c.drawCircle(x, y + 4.2, .6, paint(K))
        c.drawLine(31.6, y - 6, 30.4, y + 6.4, paint(K, .7, stroke=.6))
        c.drawCircle(hx + 1.6, hy, 4.6, paint(K)); c.drawCircle(hx + 1.6, hy, 3.4, radial(hx + 1.6, hy, 3.4, [(0, '#e9ffff'), (.45, '#43e8ff'), (1, '#1577c9')])); c.drawCircle(hx + 2.6, hy - 1.2, .8, paint('#ffffff'))
        c.drawPath(poly([(hx + 6.2, hy + .6), (hx + 9, hy + 3.2), (hx + 5, hy + 3.2)]), paint('#ff7ad1')); c.drawPath(poly([(hx - 2, hy - 6), (hx - 4, hy - 9.6), (hx + 1, hy - 6.8)]), paint(K))
        blades(sx, sy, 0, False); c.drawCircle(sx, sy, 2.3, paint(K)); c.drawCircle(sx, sy, 1.2, paint('#ff7ad1'))
    return d


def bat(pose):
    def d(c):
        y = BODY_Y[pose]; sx, sy = 27, y - 2.5
        batwing(c, sx + 5, sy, pose, '#2b1b52', '#4b2f86', '#2f1d5e', .92, 24 if pose == 'up' else -20 if pose == 'down' else -12)
        for x in (15, 17.5): c.drawLine(x, y + 2, x - 4, y + 5.4, paint('#2b1b52', stroke=1.2))
        hx, hy, hr, bp = body(c, y, '#5a3aa0', '#8b6bd6', ['#5a3aa0'], dict(head=(35.5, -2.6, 6.8), tail_len=.12))
        for ax, ay, bx in ((-3.4, -4.6, -5.6), (2.2, -5.4, 2.6)):
            p = [(hx + ax - 2, hy + ay + 1.4), (hx + bx, hy - 13), (hx + ax + 3.2, hy + ay)]; c.drawPath(poly(p), paint('#5a3aa0'))
            c.drawPath(poly([(p[0][0] + 1, p[0][1]), (p[1][0] + .3, p[1][1] + 2.6), (p[2][0] - 1, p[2][1])]), paint('#ff9ac2'))
        c.drawOval(skia.Rect.MakeXYWH(hx + 2.4, hy + .4, 5.6, 4.2), paint('#a88cf0')); c.drawOval(skia.Rect.MakeXYWH(hx + 6, hy + .2, 2, 1.5), paint('#2b1b52'))
        c.drawPath(poly([(hx + 4.4, hy + 3.6), (hx + 5, hy + 5.8), (hx + 5.8, hy + 3.7)]), paint('#ffffff'))
        eye(c, hx + 2.2, hy - 1.4, 2.0, '#1a0f38', '#ffffff')
        batwing(c, sx, sy, pose, '#3c2674', '#8f6bea', '#5a3cb4', 1.05)
    return d


def galaxy(pose):
    stars = random.Random(4); pts = [(stars.uniform(2, 47), stars.uniform(0, 47), stars.uniform(.25, .75)) for _ in range(150)]
    def bk(c, hx, hy, hr): c.drawPath(poly([(hx + 5.2, hy + .2), (hx + 7.4, hy + 3), (hx + 4.6, hy + 2.6)]), paint('#ffd7f4'))
    def hd(c, hx, hy, hr, y): c.drawCircle(hx + 1.4, hy + .2, 5.0, radial(hx + 1.4, hy, 5, [(0, '#ffffff'), (.7, '#d9ccff'), (1, '#9c86ff')]))
    base = standard(pose, top='#5b3df0', belly='#ff8ae2', tail=['#2b1a8a', '#7a5cff', '#3a24b0'], wingc=('#9b7bff', '#5b3df0', '#2f1fa6', '#16104f', '#c7b5ff'),
                    beak=bk, head=hd, spec=dict(head=(36, -2.6, 6.8), tail_len=.9), eyekw=dict(iris='#1a0f48', r=2.0), feetc='#ff8ae2')
    def d(c):
        c.saveLayer(); base(c)
        for x, y, r in pts: c.drawCircle(x, y, r, paint('#ffffff', .95, mode=skia.BlendMode.kSrcATop))
        c.restore()
    return d


FRIENDS = dict(toucan=toucan, cardinal=cardinal, bluejay=bluejay, macaw=macaw, snowy=snowy, puffin=puffin)
MYTHIC = dict(phoenix=phoenix, dragon=dragon, crane=papercrane, robo=robo, bat=bat, galaxy=galaxy)


RIM = dict(toucan=('#8d83d6', .5), puffin=('#8b97d8', .5), bat=('#a78bff', .4), galaxy=('#c7b5ff', .3))


def rim(im, col, amount):
    """A thin light edge, so dark birds stay readable on a night sky."""
    a = np.array(im).astype(np.float32); al = a[..., 3]; pad = np.pad(al, 1)
    inner = np.minimum.reduce([pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:]])
    e = ((al > 128) & (inner < 128))[..., None] * amount
    t = np.array([int(col[i:i + 2], 16) for i in (1, 3, 5)], np.float32)
    a[..., :3] = a[..., :3] * (1 - e) + t * e
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def frames(fn):
    ims = [crisp(render(W, H, fn(p), 8, .5), 70, 170) for p in POSES]
    k = RIM.get(fn.__name__)
    return [rim(i, *k) for i in ims] if k else ims


# ---------------------------------------------------------------- owl colors: the original owl, repainted

def owl():
    import cgbi
    d = os.path.join(REPO, 'Shared', 'Images.xcassets')
    return [cgbi.load(os.path.join(d, 'bird_%d.imageset' % i, 'bird_%d.png' % i)) for i in (1, 2, 3)]


def recolor(im, warm, light, shade, glow=0.0):
    """warm: the owl's tan feathers, light: its pale ones, shade: its darkest tone. The eye and face keep their contrast."""
    a = np.array(im).astype(np.float32) / 255; c, al = a[..., :3], a[..., 3:]
    lum = (c * [.3, .59, .11]).sum(-1, keepdims=True); sat = (c.max(-1, keepdims=True) - c.min(-1, keepdims=True))
    h = lambda s: np.array([int(s[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)
    w = np.clip((sat - .10) / .30, 0, 1)
    base = h(light) * (1 - w) + h(warm) * w
    t = np.clip(lum / np.where(w > .5, .62, .86), 0, 1.25)
    out = np.where(t < 1, h(shade) * (1 - t) + base * t, base + (1 - base) * (t - 1) * 1.6)
    return Image.fromarray((np.clip(np.dstack([out, al]), 0, 1) * 255).round().astype(np.uint8), 'RGBA')


OWLS = dict(  # warm, light, shade
    midnight=('#3b4fd8', '#a9c1ff', '#0c1038'), rose=('#ff5f93', '#ffe3ee', '#5a1040'), mint=('#17c3a2', '#ddfff4', '#064a55'),
    violet=('#8a5cff', '#e8dcff', '#25105e'), ember=('#ff5a3c', '#ffd2c2', '#4a0c2a'), ice=('#4fd0ff', '#f2fcff', '#123a7a'),
    shadow=('#4a4668', '#8f8bb0', '#0b0918'), candy=('#ff7ad1', '#9ff3ff', '#4a1a78'))


if __name__ == '__main__':
    ims = [recolor(o, *v) for v in OWLS.values() for o in owl()]
    for d in (FRIENDS, MYTHIC):
        for n, f in d.items(): ims += frames(f)
    sheet(ims, 12, 3, (34, 40, 92)).save(sys.argv[1])
