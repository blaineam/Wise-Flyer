"""Maps. Each has a still sky, three scrolling layers that repeat without a seam, a floor and its own pipes.
Coordinates are art pixels with y down; the scene is 850 tall and the ground line sits near y 742."""
import math, sys
import skia
from common import *

SW, W, H = 1040, 880, 850
R = random.Random


def wrap(c, w, fn):
    for dx in (-w, 0, w):
        c.save(); c.translate(dx, 0); fn(c); c.restore()


def ridge(w, base, amp, seed, octs=(1, 2, 3, 5, 8)):
    r = R(seed); ph = [(k, r.uniform(0, 6.28), r.uniform(.6, 1.2) / (i + 1)) for i, k in enumerate(octs)]
    return lambda x: base - amp * sum(a * math.sin(2 * math.pi * k * x / w + p) for k, p, a in ph)


def fill_ridge(c, w, f, p, step=3, bottom=H + 5):
    pts = [(-step, bottom)] + [(x, f(x)) for x in range(-step, w + step * 2, step)] + [(w + step * 2, bottom)]
    c.drawPath(poly(pts), p)


def edge_ridge(c, w, f, p, step=3):
    c.drawPath(poly([(x, f(x)) for x in range(-step, w + step * 2, step)], False), p)


def stars(c, seed, n, w=SW, h=560, col='#ffffff', big=.12):
    r = R(seed)
    for _ in range(n):
        x, y = r.uniform(0, w), r.uniform(0, 1) ** 1.35 * h; a = r.uniform(.35, 1)
        if r.random() < big:
            s = r.uniform(1.2, 2.2); c.drawCircle(x, y, s * 1.8, paint(col, .18 * a, blur=1.5))
            c.drawLine(x - s, y, x + s, y, paint(col, a, stroke=.7)); c.drawLine(x, y - s, x, y + s, paint(col, a, stroke=.7))
        else: c.drawCircle(x, y, r.uniform(.35, .85), paint(col, a))


def puff(c, x, y, s, col, shade, r, n=9, flat=True):
    """A cloud: overlapping lobes with a lit top."""
    blobs = [(x + (i / (n - 1) - .5) * s * 2.1, y - math.sin(math.pi * i / (n - 1)) * s * .42 * r.uniform(.7, 1.3), s * (.26 + .3 * math.sin(math.pi * i / (n - 1))) * r.uniform(.85, 1.15)) for i in range(n)]
    c.save()
    if flat: c.clipRect(skia.Rect.MakeLTRB(x - s * 2, y - s * 3, x + s * 2, y + s * .18), doAntiAlias=True)
    for bx, by, br in blobs: c.drawCircle(bx, by + br * .12, br * 1.02, paint(shade))
    for bx, by, br in blobs: c.drawCircle(bx - br * .06, by - br * .1, br * .9, paint(mix(shade, col, .6)))
    for bx, by, br in blobs: c.drawCircle(bx - br * .12, by - br * .24, br * .68, paint(col))
    c.restore()


def pine(c, x, y, h, dark, lit, snow=None, tiers=5):
    c.drawRect(skia.Rect.MakeXYWH(x - h * .025, y - h * .14, h * .05, h * .16), paint(mix(dark, '#1a0f38', .4)))
    for i in range(tiers):
        t = i / tiers; ty = y - h * .1 - h * .9 * t; hw = h * .24 * (1 - t * .82); th = h * .34 * (1 - t * .35)
        c.drawPath(poly([(x - hw, ty), (x - hw * .4, ty - th * .28), (x, ty - th), (x + hw * .4, ty - th * .28), (x + hw, ty), (x, ty + th * .1)]), paint(dark))
        c.drawPath(poly([(x - hw, ty), (x - hw * .4, ty - th * .28), (x, ty - th), (x + hw * .02, ty - th * .3), (x - hw * .2, ty)]), paint(lit))
        if snow: c.drawPath(poly([(x - hw * .55, ty - th * .3), (x, ty - th), (x + hw * .3, ty - th * .5), (x + hw * .08, ty - th * .5), (x - hw * .12, ty - th * .36), (x - hw * .3, ty - th * .44)]), paint(snow))


# ------------------------------------------------------------------ aurora peaks

def aurora_sky(c):
    c.drawPaint(linear(0, 0, 0, 760, [(0, '#080a34'), (.35, '#14226c'), (.68, '#2f5cb0'), (.88, '#7cc3e6'), (1, '#c9ecf6')]))
    stars(c, 1, 260)
    for seed, y0, amp, cols, L, al in ((3, 330, 46, ('#38f5c4', '#2bb8ff'), 210, .30), (8, 255, 60, ('#b06bff', '#ff74d8'), 190, .26), (5, 400, 34, ('#5dffd2', '#46c8ff'), 150, .24)):
        f = ridge(SW, y0, amp, seed, (1, 2, 3)); g = ridge(SW, 1, .45, seed + 50, (3, 7, 13, 21))
        for x in range(0, SW, 2):
            y = f(x); l = L * max(.35, g(x)); a = al * max(.3, min(1.25, g(x + 90)))
            c.drawRect(skia.Rect.MakeXYWH(x, y - l, 2.4, l + 22), linear(0, y - l, 0, y + 22, [(0, (cols[1], 0)), (.45, (cols[1], a * .55)), (.86, (cols[0], a)), (1, (cols[0], 0))], mode=skia.BlendMode.kScreen))
    c.drawCircle(640, 190, 60, radial(640, 190, 60, [(0, ('#dff4ff', .5)), (1, ('#dff4ff', 0))])); c.drawCircle(640, 190, 22, paint('#f3fbff')); c.drawCircle(632, 185, 19, paint('#dcebff', .5)); c.drawCircle(646, 196, 4, paint('#c4d6f5')); c.drawCircle(636, 202, 2.6, paint('#c4d6f5'))


def mountain(c, x, y, w, h, light, dark, snow, sdark, r):
    pk = (x + r.uniform(-.06, .06) * w, y - h); L, Rr = (x - w / 2, y), (x + w / 2, y)
    rough = lambda a, b, n, j: [(a[0] + (b[0] - a[0]) * i / n + (0 if i in (0, n) else r.uniform(-j, j)), a[1] + (b[1] - a[1]) * i / n + (0 if i in (0, n) else r.uniform(-j, j))) for i in range(n + 1)]
    left = rough(L, pk, 9, w * .018); right = rough(pk, Rr, 9, w * .018); spine = rough(pk, (x + w * .06, y), 9, w * .035)
    c.drawPath(poly(left + right[1:]), paint(dark)); c.drawPath(poly(left + spine[1:]), paint(light))
    def snowcap(edge, inner, col, k):
        a = edge[:k]; b = inner[:k]; zig = []
        for i in range(7): t = i / 6; zig.append((a[-1][0] + (b[-1][0] - a[-1][0]) * t, a[-1][1] + (b[-1][1] - a[-1][1]) * t + (h * .055 if i % 2 else -h * .03)))
        c.drawPath(poly(a + zig + b[::-1]), paint(col))
    snowcap(left[::-1], spine, snow, 5); snowcap(right, spine, sdark, 5)
    for i in range(3): t = r.uniform(.5, .85); px = pk[0] + (L[0] - pk[0]) * t * r.uniform(.3, .8); py = pk[1] + h * t; c.drawPath(poly([(px, py), (px + w * .03, py - h * .09), (px + w * .05, py)]), paint(snow, .55))


def aurora_far(c):
    r = R(12)
    for x, w, h, k in ((90, 420, 250, 0), (520, 480, 300, 0), (800, 380, 215, 0), (300, 330, 180, 1), (680, 320, 165, 1), (0, 300, 150, 1)):
        a = ('#7f9fe0', '#5a78c6', '#eaf6ff', '#a9c5ee') if k == 0 else ('#6a8ad4', '#4664b4', '#dff0ff', '#93b2e4')
        st = r.getstate()
        def one(c): r.setstate(st); mountain(c, x, 700, w, h, *a, r)
        wrap(c, W, one)
    c.drawRect(skia.Rect.MakeLTRB(0, 560, W, 700), linear(0, 560, 0, 700, [(0, ('#a9dcf2', 0)), (1, ('#a9dcf2', .75))])); c.drawRect(skia.Rect.MakeLTRB(0, 699, W, H), paint('#86b4e0'))


def aurora_mid(c):
    f = ridge(W, 662, 13, 21); fill_ridge(c, W, f, linear(0, 640, 0, 780, [(0, '#5f86cf'), (1, '#3b5cab')])); r = R(7)
    ts = sorted([(r.uniform(0, W), r.uniform(38, 74)) for _ in range(62)], key=lambda t: t[1])
    wrap(c, W, lambda c: [pine(c, x, f(x % W) + 7, h, '#2c4a92', '#3f63b0', '#cfe6ff') for x, h in ts])


def aurora_near(c):
    f = ridge(W, 716, 11, 33); fill_ridge(c, W, f, linear(0, 700, 0, 790, [(0, '#f3fbff'), (.3, '#c3dcf7'), (1, '#7fa3dc')])); r = R(9)
    def objs(c):
        rr = R(9)
        for x in (60, 96, 250, 288, 330, 520, 560, 760, 800): pine(c, x + rr.uniform(-9, 9), f(x) + 6, rr.uniform(88, 132), '#17306f', '#28499a', '#eef8ff', 6)
        x, y = 660, f(660) + 8  # cabin
        c.drawRect(skia.Rect.MakeXYWH(x - 24, y - 26, 48, 28), paint('#5b2f55')); [c.drawLine(x - 24, y - 26 + i * 6, x + 24, y - 26 + i * 6, paint('#46213f', stroke=1)) for i in range(5)]
        c.drawPath(poly([(x - 31, y - 24), (x, y - 50), (x + 31, y - 24)]), paint('#eef8ff')); c.drawPath(poly([(x, y - 50), (x + 31, y - 24), (x + 21, y - 24), (x, y - 42)]), paint('#b9d3f3'))
        c.drawRect(skia.Rect.MakeXYWH(x + 12, y - 54, 7, 16), paint('#46213f'))
        c.drawCircle(x - 9, y - 13, 16, paint('#ffb26b', .35, blur=6)); c.drawRect(skia.Rect.MakeXYWH(x - 15, y - 19, 12, 11), paint('#ffd9a0')); c.drawRect(skia.Rect.MakeXYWH(x + 6, y - 20, 9, 22), paint('#321531'))
    wrap(c, W, objs); g = ridge(W, 736, 7, 61); fill_ridge(c, W, g, linear(0, 728, 0, 800, [(0, '#ffffff'), (.35, '#d7e9fc'), (1, '#94b5e6')]))


def floor_strip(c, w, h, top, stripe_a, stripe_b, base, base2, slant=9, pitch=22, line=None):
    c.drawRect(skia.Rect.MakeWH(w, h), linear(0, 14, 0, h, [(0, base), (1, base2)]))
    for x in range(-pitch, w + pitch, pitch):
        c.drawPath(poly([(x, 16), (x + slant, 5), (x + slant + pitch / 2, 5), (x + pitch / 2, 16)]), paint(stripe_a))
    c.drawRect(skia.Rect.MakeXYWH(0, 0, w, 5), paint(top)); c.drawRect(skia.Rect.MakeXYWH(0, 16, w, 2.5), paint(line or stripe_b))


FW = 616


def aurora_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), linear(0, 0, 0, 108, [(0, '#8fd2f7'), (.4, '#4f8fdb'), (1, '#28469c')])); r = R(4)
    def ice(c):
        rr = R(4)
        for i in range(28):
            x, y, s = i * 22 + rr.uniform(-4, 4), rr.uniform(26, 96), rr.uniform(8, 20)
            c.drawPath(poly([(x, y), (x + s, y - s * .5), (x + s * 1.5, y + s * .2), (x + s * .6, y + s * .7)]), paint('#d9f4ff', rr.uniform(.08, .26)))
    wrap(c, FW, ice)
    f = lambda x: 13 + 3.2 * math.sin(2 * math.pi * x * 28 / FW) + 1.6 * math.sin(2 * math.pi * x * 9 / FW)
    c.drawPath(poly([(0, -2)] + [(x, f(x) + 2.4) for x in range(0, FW + 2, 2)] + [(FW, -2)]), paint('#a9c9ef')); c.drawPath(poly([(0, -2)] + [(x, f(x)) for x in range(0, FW + 2, 2)] + [(FW, -2)]), paint('#ffffff'))


# ------------------------------------------------------------------ coral kingdom

def coral_sky(c):
    c.drawPaint(linear(0, 0, 0, 780, [(0, '#7ff0f5'), (.16, '#33c0ee'), (.48, '#1777cf'), (.8, '#14439f'), (1, '#142c7c')])); r = R(2)
    for i in range(11):
        x = -80 + i * 110 + r.uniform(-30, 30); w = r.uniform(16, 60); a = r.uniform(.08, .2); L = r.uniform(420, 720)
        c.drawPath(poly([(x, -5), (x + w, -5), (x + w * 1.9 + 150, L), (x + 110, L)]), linear(0, 0, 0, L, [(0, ('#ffffff', a)), (1, ('#ffffff', 0))]))
    for i in range(80):
        x, y = r.uniform(0, SW), r.uniform(0, 26) ** 1.0; c.drawOval(skia.Rect.MakeXYWH(x, y, r.uniform(14, 40), 2.2), paint('#ffffff', r.uniform(.1, .4)))


def fish(c, x, y, s, col, fin):
    c.drawPath(poly([(x - s * .8, y), (x - s * 1.5, y - s * .55), (x - s * 1.35, y), (x - s * 1.5, y + s * .55)]), paint(fin)); c.drawOval(skia.Rect.MakeXYWH(x - s, y - s * .5, s * 2, s), paint(col)); c.drawCircle(x + s * .6, y - s * .1, max(.6, s * .1), paint('#10163f'))


def kelp(c, x, y, h, col, lit, r):
    ph = r.uniform(0, 6); pts = [(x + math.sin(ph + i * .8) * h * .05 * (i / 8 + .3), y - h * i / 9) for i in range(10)]; c.drawPath(smooth(pts), paint(col, stroke=max(1.6, h * .016)))
    for i, (px, py) in enumerate(pts[1:]):
        for sd in (-1, 1): c.save(); c.translate(px, py); c.rotate(sd * (38 + 10 * math.sin(i))); c.drawOval(skia.Rect.MakeXYWH(-h * .012 if sd < 0 else -h * .012, -h * .11, h * .034, h * .12), paint(lit if sd > 0 else col)); c.restore()


def branch(c, x, y, L, a, w, col, lit, r, d=0):
    x2, y2 = x + math.cos(a) * L, y + math.sin(a) * L; c.drawLine(x, y, x2, y2, paint(col, stroke=w)); c.drawLine(x - w * .18, y, x2 - w * .18, y2, paint(lit, stroke=w * .4))
    if d < 4:
        for s in (-1, 1): branch(c, x2, y2, L * r.uniform(.62, .84), a + s * r.uniform(.25, .55), w * .74, col, lit, r, d + 1)
    else: c.drawCircle(x2, y2, w * .8, paint(mix(lit, '#ffffff', .35)))


def fan(c, x, y, s, col, lit):
    for i in range(15):
        a = math.radians(200 + i * 10); c.drawLine(x, y, x + math.cos(a) * s, y + math.sin(a) * s, paint(col, stroke=1.6))
    for k in (.45, .65, .85, 1): c.drawArc(skia.Rect.MakeXYWH(x - s * k, y - s * k, 2 * s * k, 2 * s * k), 200, 140, False, paint(lit, stroke=1.3))


def tubes(c, x, y, s, col, lit, r):
    for i in range(6):
        dx = (i - 2.5) * s * .2; h = s * r.uniform(.55, 1.1); w = s * .2
        c.drawPath(skia.Path().addRoundRect(skia.Rect.MakeXYWH(x + dx - w / 2, y - h, w, h + 4), w / 2, w / 2), linear(x + dx - w / 2, 0, x + dx + w / 2, 0, [(0, lit), (1, col)])); c.drawOval(skia.Rect.MakeXYWH(x + dx - w * .36, y - h + w * .1, w * .72, w * .42), paint(mix(col, '#1a0f48', .6)))


def coral_far(c):
    f = ridge(W, 640, 26, 14); r = R(5)
    def temple(c):
        x0, y0, col, lit = 470, 652, '#2a72c4', '#4a97dd'
        c.drawRect(skia.Rect.MakeXYWH(x0 - 92, y0 - 8, 200, 50), paint(col))
        for i in range(6):
            x = x0 - 82 + i * 34; h = (112, 112, 112, 74, 112, 50)[i]; c.drawRect(skia.Rect.MakeXYWH(x, y0 - h, 15, h), linear(x, 0, x + 15, 0, [(0, lit), (1, col)])); [c.drawLine(x + 4 + j * 4, y0 - h, x + 4 + j * 4, y0, paint(col, .7, stroke=1)) for j in range(3)]
            if h > 100: c.drawRect(skia.Rect.MakeXYWH(x - 4, y0 - h - 6, 23, 7), paint(lit))
        c.drawPath(poly([(x0 - 94, y0 - 118), (x0 + 24, y0 - 118), (x0 - 34, y0 - 150)]), paint(col)); c.drawPath(poly([(x0 - 84, y0 - 120), (x0 - 34, y0 - 146), (x0 - 34, y0 - 141), (x0 - 72, y0 - 120)]), paint(lit))
    wrap(c, W, temple); fill_ridge(c, W, f, linear(0, 610, 0, 780, [(0, '#2467bd'), (1, '#163f97')]))
    def school(c):
        rr = R(6)
        for cx, cy, n, s in ((160, 330, 15, 5), (640, 250, 12, 4.2), (780, 470, 10, 6)): [fish(c, cx + rr.uniform(-52, 52), cy + rr.uniform(-20, 20), s * rr.uniform(.8, 1.2), '#4fb4ee', '#3a95dc') for _ in range(n)]
        for x in range(20, W, 47): kelp(c, x, f(x) + 8, rr.uniform(60, 130), '#1f62b6', '#2a74c8', rr)
    wrap(c, W, school)


def coral_mid(c):
    f = ridge(W, 682, 15, 31); r = R(8)
    def objs(c):
        rr = R(8)
        for i, x in enumerate(range(24, W, 58)):
            y = f(x) + 8; k = i % 4
            if k == 0: kelp(c, x, y, rr.uniform(130, 240), '#1b6f9e', '#2a93b4', rr)
            elif k == 1: fan(c, x, y, rr.uniform(34, 52), '#7a3fc0', '#a368e6')
            elif k == 2: branch(c, x, y, rr.uniform(17, 24), -math.pi / 2, 6, '#8a35a8', '#c062d8', rr)
            else: tubes(c, x, y, rr.uniform(44, 62), '#3a4fc0', '#7d8cf0', rr)
        for x, y, s, a, b in ((210, 420, 13, '#ff8fb0', '#ff5f92'), (250, 446, 10, '#ff8fb0', '#ff5f92'), (600, 350, 12, '#8ff0e4', '#3cc9c0'), (700, 540, 11, '#ffc1a0', '#ff8a70')):
            fish(c, x, y, s, a, b); c.drawArc(skia.Rect.MakeXYWH(x - s * .35, y - s * .5, s * .5, s), -90, 180, False, paint('#ffffff', .8, stroke=1.4))
    wrap(c, W, objs); fill_ridge(c, W, f, linear(0, 668, 0, 780, [(0, '#274fb4'), (1, '#1a2f86')]))


def coral_near(c):
    f = ridge(W, 722, 9, 44)
    def objs(c):
        rr = R(15)
        kinds = [('b', 40, '#e8386f', '#ff83a5', 27), ('t', 112, '#d6622f', '#ffab7a', 58), ('f', 176, '#ff5f8a', '#ffb0c6', 46), ('k', 236, '#0f8a86', '#24b8a4', 170), ('b', 318, '#ff7a55', '#ffc0a0', 23), ('t', 392, '#a83cc8', '#e79cff', 52),
                 ('k', 452, '#0f8a86', '#24b8a4', 210), ('b', 530, '#c935a0', '#ff8ade', 26), ('f', 600, '#8a4dff', '#c7a4ff', 50), ('t', 668, '#1fa7b8', '#8ff2ec', 46), ('b', 748, '#e8386f', '#ff83a5', 24), ('k', 812, '#0f8a86', '#24b8a4', 150)]
        for k, x, a, b, s in kinds:
            y = f(x) + 6
            if k == 'b': branch(c, x, y, s, -math.pi / 2, 7.5, a, b, rr)
            elif k == 't': tubes(c, x, y, s, a, b, rr)
            elif k == 'f': fan(c, x, y, s, a, b)
            else: kelp(c, x, y, s, a, b, rr)
        for x in range(20, W, 63): c.drawOval(skia.Rect.MakeXYWH(x, f(x) - 4, rr.uniform(16, 34), 16), paint(rr.choice(['#5a6fd8', '#7c5fd0', '#4a86d8'])))
    wrap(c, W, objs); fill_ridge(c, W, f, linear(0, 712, 0, 790, [(0, '#ffe3dc'), (.25, '#f2b9c6'), (1, '#a870b8')])); edge_ridge(c, W, f, paint('#fff6f0', stroke=2))


def coral_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), linear(0, 0, 0, 108, [(0, '#ffdcd6'), (.3, '#ecaec4'), (1, '#8f5cb0')]))
    def b(c):
        rr = R(3)
        for i in range(9): c.drawPath(smooth([(x, 14 + i * 9 + 2.4 * math.sin(x * 2 * math.pi * 11 / FW + i)) for x in range(0, FW + 8, 8)]), paint('#ffffff', .22 if i < 5 else .1, stroke=1.6))
        for i in range(22):
            x, y = i * 28 + rr.uniform(0, 14), rr.uniform(10, 30); col = rr.choice(['#ff6f91', '#7ce0e8', '#ffffff', '#b98cff'])
            if i % 3 == 0:
                p = [(x + math.cos(math.radians(a * 36 - 90)) * (6 if a % 2 == 0 else 2.6), y + math.sin(math.radians(a * 36 - 90)) * (6 if a % 2 == 0 else 2.6)) for a in range(10)]; c.drawPath(poly(p), paint(col))
            else: c.drawArc(skia.Rect.MakeXYWH(x - 5, y - 4, 10, 9), 180, 180, True, paint(col)); [c.drawLine(x, y + .4, x + dx, y - 3.4, paint('#8f5cb0', .5, stroke=.7)) for dx in (-3, 0, 3)]
    b(c); c.drawRect(skia.Rect.MakeWH(FW, 2.5), paint('#fff8f4'))


# ------------------------------------------------------------------ neon city

def neon_sky(c):
    c.drawPaint(linear(0, 0, 0, 760, [(0, '#0d0730'), (.4, '#341063'), (.72, '#a3268c'), (.9, '#ff5f9e'), (1, '#ffa3b5')])); stars(c, 6, 170, h=380)
    x, y, r = 575, 470, 122
    c.drawCircle(x, y, r * 1.7, radial(x, y, r * 1.7, [(.4, ('#ff6fc0', .5)), (1, ('#ff6fc0', 0))]))
    p = skia.Path(); p.addCircle(x, y, r); c.save(); c.clipPath(p, doAntiAlias=True); c.drawPaint(linear(0, y - r, 0, y + r, [(0, '#ffe2f0'), (.4, '#ff9ac8'), (1, '#ff3f8e')]))
    for i in range(7): c.drawRect(skia.Rect.MakeXYWH(x - r, y + 8 + i * 17, r * 2, 2 + i * 1.5), paint('#7a1d7f', .85))
    c.restore()


def tower(c, x, w, h, y0, face, side, win, r, density=.5, top=0, rows=8.0, cols=7.0):
    c.drawRect(skia.Rect.MakeLTRB(x, y0 - h, x + w, y0), linear(0, y0 - h, 0, y0, [(0, face), (1, mix(face, side, .5))])); c.drawRect(skia.Rect.MakeLTRB(x + w * .78, y0 - h, x + w, y0), paint(side, .8))
    yy = y0 - h + 7
    while yy < y0 - 6:
        xx = x + 4
        while xx < x + w * .78 - 4:
            if r.random() < density: c.drawRect(skia.Rect.MakeXYWH(xx, yy, cols * .5, rows * .45), paint(r.choice(win), r.uniform(.55, 1)))
            xx += cols
        yy += rows
    if top == 1: c.drawLine(x + w * .4, y0 - h, x + w * .4, y0 - h - 34, paint(face, stroke=1.6)); c.drawCircle(x + w * .4, y0 - h - 34, 3, paint('#ff5f9e', .5, blur=2)); c.drawCircle(x + w * .4, y0 - h - 34, 1.4, paint('#ffd3e4'))
    if top == 2: c.drawPath(poly([(x, y0 - h), (x + w * .5, y0 - h - w * .7), (x + w, y0 - h)]), paint(face)); c.drawPath(poly([(x + w * .5, y0 - h - w * .7), (x + w, y0 - h), (x + w * .6, y0 - h)]), paint(side))
    if top == 3: c.drawRect(skia.Rect.MakeLTRB(x + w * .2, y0 - h - 12, x + w * .8, y0 - h), paint(side))


def neon(c, path, col, w=2.0):
    c.drawPath(path, paint(col, .55, stroke=w * 3.2, blur=3)); c.drawPath(path, paint(col, stroke=w)); c.drawPath(path, paint(mix(col, '#ffffff', .75), stroke=w * .4))


def neon_far(c):
    def b(c):
        r = R(3); x = 0
        while x < W - 20: w = min(r.uniform(26, 58), W - x); tower(c, x, w, r.uniform(120, 300) * (.75 + .35 * math.sin(x / W * 6.28)), 760, '#5a1f86', '#42156e', ['#ff9ad0', '#ffd0e8', '#8ad8ff'], r, .34, r.choice([0, 0, 1, 3]), 8, 6); x += w
    b(c); c.drawRect(skia.Rect.MakeLTRB(0, 480, W, 760), linear(0, 480, 0, 760, [(0, ('#ff6fae', 0)), (1, ('#ff6fae', .5))], mode=skia.BlendMode.kSrcATop)); c.drawRect(skia.Rect.MakeLTRB(0, 759, W, H), paint('#8a2a86'))


def neon_mid(c):
    def b(c):
        r = R(17); x = 6
        while x < W - 50:
            w = r.uniform(46, 88); h = r.uniform(110, 270); tower(c, x, w, h, 770, '#2c1160', '#1b0a45', ['#49e6ff', '#ff6fd0', '#ffe0f3', '#8f7bff'], r, .46, r.choice([1, 2, 3, 0]), 9, 8); q = r.random(); sx = x + w * .84
            if q < .34:
                p = skia.Path(); p.addRoundRect(skia.Rect.MakeXYWH(sx, 770 - h + 24, 15, 62), 4, 4); neon(c, p, '#49e6ff', 1.7)
                for i in range(4): g = skia.Path(); g.addCircle(sx + 7.5, 770 - h + 33 + i * 15, 3.4); neon(c, g, '#ff5fc4', 1.3)
            elif q < .62: p = smooth([(x + w * .15, 770 - h * .62), (x + w * .3, 770 - h * .62 - 14), (x + w * .5, 770 - h * .62 + 6), (x + w * .68, 770 - h * .62 - 10)]); neon(c, p, '#ff5fc4', 2)
            x += w + r.uniform(-4, 26)
    b(c); c.drawRect(skia.Rect.MakeLTRB(0, 769, W, H), paint('#1b0a45'))


def neon_near(c):
    def b(c):
        r = R(23)
        for x, w, h in ((0, 120, 62), (120, 90, 96), (250, 150, 54), (430, 100, 108), (560, 130, 70), (720, 110, 88), (830, 50, 50)):
            c.drawRect(skia.Rect.MakeLTRB(x, 770 - h, x + w, 860), paint('#120632')); c.drawRect(skia.Rect.MakeLTRB(x - 3, 770 - h, x + w + 3, 770 - h + 5), paint('#2a1158'))
            for i in range(int(w // 22)): c.drawRect(skia.Rect.MakeXYWH(x + 9 + i * 22, 770 - h + 15, 11, 14), paint(r.choice(['#ffb0dc', '#49e6ff', '#24104e', '#24104e', '#8f7bff']), .9))
        def tank(x, y): c.drawRect(skia.Rect.MakeXYWH(x - 12, y - 34, 24, 21), paint('#1f0c48')); c.drawPath(poly([(x - 14, y - 34), (x, y - 44), (x + 14, y - 34)]), paint('#2a1158')); [c.drawLine(x + d, y - 13, x + d * 1.15, y, paint('#1f0c48', stroke=2)) for d in (-9, 0, 9)]
        tank(165, 674); tank(790, 682)
        p = skia.Path(); p.addRoundRect(skia.Rect.MakeXYWH(272, 654, 104, 46), 6, 6); c.drawPath(p, paint('#1d0b46')); neon(c, p, '#ff5fc4', 2.2); [c.drawLine(x, 700, x, 718, paint('#1f0c48', stroke=3)) for x in (292, 356)]
        o = skia.Path(); o.addCircle(300, 677, 11); neon(c, o, '#49e6ff', 2); [neon(c, poly([(326 + k * 13, 667), (335 + k * 13, 677), (326 + k * 13, 687)], False), '#49e6ff', 2) for k in range(3)]
        a = skia.Path(); a.moveTo(452, 640); a.lineTo(480, 612); a.lineTo(508, 640); neon(c, a, '#8f7bff', 2.4); a = skia.Path(); a.moveTo(452, 652); a.lineTo(480, 624); a.lineTo(508, 652); neon(c, a, '#ff5fc4', 2.4)
    wrap(c, W, b); c.drawRect(skia.Rect.MakeLTRB(0, 752, W, H), paint('#120632'))


def neon_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), linear(0, 0, 0, 108, [(0, '#2a0f5c'), (1, '#0b0426')]))
    for y, a in ((22, .9), (34, .75), (50, .6), (72, .45), (100, .3)): c.drawLine(0, y, FW, y, paint('#ff4fc0', a * .5, stroke=4, blur=2)); c.drawLine(0, y, FW, y, paint('#ff7ad6', a, stroke=1.2))
    for i in range(29): x = i * FW / 28; c.drawLine(x, 18, x - 18, 108, paint('#8f5bff', .55, stroke=1.2))
    c.drawRect(skia.Rect.MakeWH(FW, 16), paint('#170837')); [c.drawRect(skia.Rect.MakeXYWH(i * 22 + 4, 6, 12, 4), paint('#49e6ff')) for i in range(28)]; c.drawRect(skia.Rect.MakeWH(FW, 2), paint('#ff7ad6')); c.drawRect(skia.Rect.MakeXYWH(0, 15, FW, 2), paint('#ff7ad6'))


# ------------------------------------------------------------------ sunset mesa

def mesa_sky(c):
    c.drawPaint(linear(0, 0, 0, 740, [(0, '#1f1660'), (.3, '#5f2796'), (.6, '#d9437f'), (.82, '#ff7d78'), (1, '#ffc4b0')])); stars(c, 9, 90, h=230)
    x, y = 585, 545; c.drawCircle(x, y, 210, radial(x, y, 210, [(.3, ('#ffd9cf', .65)), (1, ('#ffb3a7', 0))])); c.drawCircle(x, y, 66, linear(0, y - 66, 0, y + 66, [(0, '#fff2ea'), (1, '#ffb6a6')])); r = R(5)
    for i in range(24):
        cx, cy = r.uniform(-40, SW), r.uniform(230, 600); w = r.uniform(90, 260); t = (cy - 230) / 370
        for j in range(3): c.drawRoundRect(skia.Rect.MakeXYWH(cx + j * w * .16, cy + j * 4.4, w * (1 - j * .28), 4.2), 2.1, 2.1, paint(mix('#a83c96', '#ffd3c4', t), .55 - j * .1))


def mesa(c, x, y, w, h, top, cols, shade, r):
    n = len(cols); pts = lambda sd: [(x + sd * (w / 2 + (i * w * .035) + (0 if i % 2 else 3)), y - h + h * i / n) for i in range(n + 1)]
    L, Rr = pts(-1), pts(1)
    for i, col in enumerate(cols): c.drawPath(poly([L[i], Rr[i], Rr[i + 1], L[i + 1]]), paint(col)); c.drawPath(poly([(Rr[i][0] - w * .3, Rr[i][1]), Rr[i], Rr[i + 1], (Rr[i + 1][0] - w * .3, Rr[i + 1][1])]), paint(shade, .38))
    c.drawPath(poly([(x - w / 2 - 3, y - h), (x + w / 2 + 3, y - h), (x + w / 2 - 2, y - h - 4), (x - w / 2 + 3, y - h - 4)]), paint(top))
    for i in range(int(w / 14)): cx = x - w / 2 + 8 + i * 14 + r.uniform(-3, 3); c.drawLine(cx, y - h + r.uniform(4, h * .4), cx + r.uniform(-1, 1), y - h * r.uniform(.05, .5), paint(shade, .35, stroke=1.2))


def mesa_far(c):
    def b(c):
        r = R(2)
        for x, w, h in ((80, 130, 150), (230, 46, 190), (300, 60, 120), (470, 180, 128), (640, 40, 205), (690, 56, 160), (830, 110, 118)): mesa(c, x, 720, w, h, '#f58aa0', ['#d5588f', '#c24c8c', '#d5588f', '#b04488', '#a03e84'], '#6d2a80', r)
    wrap(c, W, b); c.drawRect(skia.Rect.MakeLTRB(0, 600, W, 720), linear(0, 600, 0, 720, [(0, ('#ff8f90', 0)), (1, ('#ff8f90', .55))], mode=skia.BlendMode.kSrcATop)); f = ridge(W, 700, 8, 3); fill_ridge(c, W, f, paint('#b5488a'))


def mesa_mid(c):
    def b(c):
        r = R(8)
        for x, w, h in ((150, 190, 120), (420, 70, 170), (520, 100, 92), (760, 150, 138)): mesa(c, x, 750, w, h, '#ffb09a', ['#f26a6e', '#dc4f6e', '#f0776f', '#c74270', '#dc4f6e', '#a8366e'], '#5a1f6a', r)
        x, y = 320, 750  # arch
        p = skia.Path(); p.moveTo(x - 52, y); p.cubicTo(x - 56, y - 90, x - 30, y - 118, x, y - 116); p.cubicTo(x + 34, y - 118, x + 54, y - 84, x + 50, y); p.lineTo(x + 28, y); p.cubicTo(x + 30, y - 60, x + 16, y - 84, x - 2, y - 84); p.cubicTo(x - 22, y - 84, x - 34, y - 56, x - 28, y); p.close(); c.save(); c.clipPath(p, doAntiAlias=True)
        c.drawPaint(paint('#dc4f6e')); [c.drawRect(skia.Rect.MakeXYWH(x - 70, y - 118 + i * 20, 140, 9), paint('#f26a6e')) for i in range(7)]; c.drawRect(skia.Rect.MakeXYWH(x + 34, y - 130, 40, 140), paint('#5a1f6a', .35)); c.restore()
    wrap(c, W, b); f = ridge(W, 722, 9, 13); fill_ridge(c, W, f, linear(0, 710, 0, 790, [(0, '#c93f6d'), (1, '#7a2868')]))


def cactus(c, x, y, h, col, lit, fl=None):
    w = h * .15
    def limb(pts, ww): c.drawPath(smooth(pts), paint(col, stroke=ww)); c.drawPath(smooth([(a - ww * .22, b) for a, b in pts]), paint(lit, stroke=ww * .28)); 
    limb([(x, y), (x, y - h)], w); limb([(x, y - h * .38), (x - h * .2, y - h * .42), (x - h * .23, y - h * .7)], w * .72); limb([(x, y - h * .5), (x + h * .18, y - h * .54), (x + h * .21, y - h * .84)], w * .72)
    if fl: [c.drawCircle(a, b, w * .3, paint(fl)) for a, b in ((x, y - h - w * .4), (x - h * .23, y - h * .7 - w * .3), (x + h * .21, y - h * .84 - w * .3))]


def mesa_near(c):
    f = ridge(W, 730, 7, 29)
    def b(c):
        for x, h in ((50, 92), (175, 58), (330, 112), (486, 66), (610, 96), (735, 54), (815, 78)): cactus(c, x, f(x) + 6, h, '#1f5f7a', '#3f9aa0', '#ff8fb8')
        r = R(6)
        for x in range(16, W, 74): s = r.uniform(9, 22); c.drawPath(poly([(x - s, f(x) + 6), (x - s * .6, f(x) - s * .6), (x + s * .1, f(x) - s * .9), (x + s * .8, f(x) - s * .3), (x + s, f(x) + 6)]), paint('#7a2868')); c.drawPath(poly([(x - s, f(x) + 6), (x - s * .6, f(x) - s * .6), (x + s * .1, f(x) - s * .9), (x - s * .1, f(x) + 6)]), paint('#a8386e'))
    wrap(c, W, b); fill_ridge(c, W, f, linear(0, 722, 0, 790, [(0, '#ff8a7c'), (.3, '#dc4f6e'), (1, '#7a2868')])); edge_ridge(c, W, f, paint('#ffc0a8', stroke=2))


def mesa_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), paint('#8f2f6a')); cols = ['#ff9a86', '#f26a6e', '#d94a6e', '#f0776f', '#bf3f70', '#a2356c', '#7f2a68', '#5e2062']; y = 0
    for i, col in enumerate(cols):
        hh = (12, 14, 11, 9, 16, 15, 16, 20)[i]; c.drawPath(poly([(x, y + (0 if i == 0 else 1.8 * math.sin(2 * math.pi * x * (7 + i) / FW + i))) for x in range(0, FW + 4, 4)] + [(FW, 110), (0, 110)]), paint(col)); y += hh
    def b(c):
        r = R(5)
        for i in range(28): x = i * 22; c.drawPath(poly([(x + 3, 12), (x + 8, 5), (x + 14, 4), (x + 18, 12)]), paint('#ffc7b2', .75)); c.drawCircle(x + r.uniform(0, 20), r.uniform(20, 100), r.uniform(.8, 2), paint('#ffc7b2', .35))
    b(c); c.drawRect(skia.Rect.MakeWH(FW, 2.4), paint('#ffd9c8'))


# ------------------------------------------------------------------ cloud castle

def cloud_sky(c):
    c.drawPaint(linear(0, 0, 0, 800, [(0, '#2a6fe8'), (.35, '#5aa9ff'), (.7, '#b4e0ff'), (.9, '#ffe4f2'), (1, '#fff4fa')])); x, y = 640, 175
    c.drawCircle(x, y, 190, radial(x, y, 190, [(0, ('#ffffff', .95)), (.2, ('#ffffff', .6)), (1, ('#ffffff', 0))])); c.drawCircle(x, y, 30, paint('#ffffff')); r = R(3)
    for i in range(16): puff(c, r.uniform(0, SW), r.uniform(120, 620), r.uniform(18, 46), '#ffffff', '#d8ecff', r, 7)
    for bx, by, k, ca, cb in ((330, 300, 1.0, '#ff7fae', '#ffffff'), (742, 372, .62, '#8f7bff', '#e6deff'), (150, 210, .5, '#5a8cff', '#dbe8ff')):  # balloons
        for j in range(5): c.drawOval(skia.Rect.MakeXYWH(bx - 34 * k * (1 - j * .22), by - 40 * k, 68 * k * (1 - j * .22), 80 * k), paint(ca if j % 2 == 0 else cb))
        c.drawPath(poly([(bx - 17 * k, by + 33 * k), (bx + 17 * k, by + 33 * k), (bx + 7 * k, by + 48 * k), (bx - 7 * k, by + 48 * k)]), paint(ca)); c.drawOval(skia.Rect.MakeXYWH(bx - 24 * k, by - 34 * k, 16 * k, 34 * k), paint('#ffffff', .35))
        for d in (-6, 6): c.drawLine(bx + d * k, by + 48 * k, bx + d * k, by + 60 * k, paint('#6a4fb8', stroke=1))
        c.drawRoundRect(skia.Rect.MakeXYWH(bx - 8 * k, by + 59 * k, 16 * k, 11 * k), 2, 2, paint('#6a4fb8'))


def island(c, x, y, w, r, castle=False, tree=True):
    c.drawPath(poly([(x - w / 2, y), (x - w * .36, y + w * .2), (x - w * .16, y + w * .3), (x - w * .04, y + w * .52), (x + w * .1, y + w * .32), (x + w * .3, y + w * .22), (x + w / 2, y)]), linear(0, y, 0, y + w * .5, [(0, '#b48ad8'), (1, '#6f58b8')]))
    c.drawPath(poly([(x + w * .06, y), (x - w * .04, y + w * .52), (x + w * .1, y + w * .32), (x + w * .3, y + w * .22), (x + w / 2, y)]), paint('#5a479e', .35))
    c.drawOval(skia.Rect.MakeXYWH(x - w / 2, y - w * .07, w, w * .15), paint('#3fbf9a')); c.drawOval(skia.Rect.MakeXYWH(x - w * .47, y - w * .08, w * .9, w * .1), paint('#7fe3b4'))
    if castle:
        s = w / 130
        def tw(tx, h, ww, roof='#ff7fae'):
            c.drawRect(skia.Rect.MakeXYWH(tx - ww / 2, y - h, ww, h), linear(tx - ww / 2, 0, tx + ww / 2, 0, [(0, '#ffffff'), (.55, '#f2ecff'), (1, '#c9bdf0')])); c.drawPath(poly([(tx - ww * .72, y - h), (tx, y - h - ww * 1.7), (tx + ww * .72, y - h)]), paint(roof)); c.drawPath(poly([(tx, y - h - ww * 1.7), (tx + ww * .72, y - h), (tx + ww * .1, y - h)]), paint(mix(roof, '#5a2a8a', .3)))
            c.drawLine(tx, y - h - ww * 1.7, tx, y - h - ww * 2.2, paint('#8f7bd0', stroke=1)); c.drawPath(poly([(tx, y - h - ww * 2.2), (tx + ww * .6, y - h - ww * 2.0), (tx, y - h - ww * 1.8)]), paint('#5a8cff')); c.drawRoundRect(skia.Rect.MakeXYWH(tx - 1.8 * s, y - h * .75, 3.6 * s, 7 * s), 1.8, 1.8, paint('#6a7fe0'))
        tw(x, 82 * s, 19 * s); tw(x - 27 * s, 52 * s, 15 * s, '#8f7bff'); tw(x + 27 * s, 60 * s, 15 * s, '#8f7bff'); c.drawRect(skia.Rect.MakeXYWH(x - 34 * s, y - 30 * s, 68 * s, 32 * s), linear(0, y - 30 * s, 0, y, [(0, '#ffffff'), (1, '#d9cff7')])); [c.drawRect(skia.Rect.MakeXYWH(x - 34 * s + i * 9.4 * s, y - 35 * s, 5 * s, 6 * s), paint('#ffffff')) for i in range(8)]; c.drawRoundRect(skia.Rect.MakeXYWH(x - 7 * s, y - 17 * s, 14 * s, 22 * s), 7 * s, 7 * s, paint('#6a4fb8'))
    elif tree:
        for k in (-.2, .1, .28): c.drawRect(skia.Rect.MakeXYWH(x + w * k - 1, y - w * .16, 2.4, w * .14), paint('#7a55a8')); c.drawCircle(x + w * k, y - w * .2, w * .1, paint('#ff9ec4')); c.drawCircle(x + w * k - w * .03, y - w * .22, w * .06, paint('#ffd0e4'))
    c.drawPath(poly([(x - w * .3, y + 2), (x - w * .24, y + 2), (x - w * .245, y + w * .34), (x - w * .275, y + w * .34)]), linear(0, y, 0, y + w * .34, [(0, ('#ffffff', .95)), (1, ('#ffffff', 0))]))


def cloud_far(c):
    def b(c): r = R(4); island(c, 330, 520, 210, r, True); island(c, 640, 430, 92, r); island(c, 800, 585, 120, r); island(c, 100, 420, 74, r); [puff(c, x, y, s, '#ffffff', '#cfe4ff', r, 8) for x, y, s in ((322, 632, 62), (420, 606, 44), (250, 600, 40), (640, 500, 34), (100, 480, 30), (820, 670, 50))]
    wrap(c, W, b); c.drawRect(skia.Rect.MakeLTRB(0, 640, W, H), linear(0, 640, 0, 760, [(0, ('#ffffff', 0)), (1, ('#ffffff', .8))]))


def cloud_layer(c, y, s, seed, col, shade, fill):
    def b(c):
        r = R(seed); xs = [i * s * 1.05 + r.uniform(-8, 8) for i in range(int(W / (s * 1.05)))]; [puff(c, x, y + r.uniform(-12, 12), s * r.uniform(.8, 1.25), col, shade, r, 8, False) for x in xs]
    wrap(c, W, b); c.drawRect(skia.Rect.MakeLTRB(0, y + s * .2, W, H), paint(fill))


def cloud_mid(c): cloud_layer(c, 700, 52, 5, '#ffffff', '#c5dcfb', '#d6e7fd')
def cloud_near(c): cloud_layer(c, 742, 42, 11, '#ffffff', '#ffc9de', '#ffe0ec')


def cloud_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), linear(0, 0, 0, 108, [(0, '#fff5fa'), (.35, '#e4dbff'), (1, '#9d9df0')]))
    def b(c):
        for i in range(28): x = i * 22; c.drawRect(skia.Rect.MakeXYWH(x + .8, 4, 20.4, 12), linear(x, 0, x + 22, 0, [(0, '#ffffff'), (1, '#dcd0fa')])); c.drawPath(poly([(x + 7, 10), (x + 11, 6.4), (x + 15, 10), (x + 11, 13.6)]), paint('#ff9ec4' if i % 2 else '#8fb4ff'))
        r = R(7)
        for i in range(20): puff(c, i * 31, 44 + r.uniform(-6, 40), r.uniform(12, 22), '#ffffff', '#d3cbff', r, 6)
    b(c); c.drawRect(skia.Rect.MakeWH(FW, 3), paint('#ffffff')); c.drawRect(skia.Rect.MakeXYWH(0, 17, FW, 2), paint('#b8a8f0'))


# ------------------------------------------------------------------ star harbor

def space_sky(c):
    c.drawPaint(linear(0, 0, 0, 800, [(0, '#04021a'), (.45, '#140a45'), (.8, '#3a1878'), (1, '#7a2f9a')])); r = R(11)
    for x, y, s, col, a in ((300, 250, 210, '#ff4fb0', .34), (430, 330, 180, '#7a4dff', .4), (560, 200, 150, '#23c8ff', .26), (760, 420, 230, '#ff6f9a', .24), (650, 300, 160, '#4d6bff', .3), (180, 470, 170, '#23c8ff', .16)): c.drawCircle(x, y, s, radial(x, y, s, [(0, (col, a)), (.5, (col, a * .45)), (1, (col, 0))], mode=skia.BlendMode.kScreen))
    for i in range(520): t = r.uniform(0, 1); x = t * SW; y = 420 - t * 260 + r.gauss(0, 46); c.drawCircle(x, y, r.uniform(.25, .7), paint('#ffffff', r.uniform(.2, .8)))
    stars(c, 14, 240, h=700, big=.16); x, y, s = 600, 250, 66
    p = skia.Path(); p.addCircle(x, y, s)
    def ring(front):
        c.save(); c.translate(x, y); c.rotate(-20); c.clipRect(skia.Rect.MakeLTRB(-200, 0 if front else -60, 200, 60 if front else 0)); [c.drawOval(skia.Rect.MakeXYWH(-k, -k * .22, 2 * k, k * .44), paint(col, .9, stroke=w)) for k, col, w in ((96, '#ffc9ec', 6), (107, '#b78cff', 5), (117, '#7de3ff', 3))]; c.restore()
    ring(False); c.save(); c.clipPath(p, doAntiAlias=True); c.save(); c.translate(x, y); c.rotate(-20)
    for i, col in enumerate(('#ffb3d9', '#ff8fc0', '#f56fae', '#ff9ac8', '#d95aa8', '#b8489e', '#8f3a92')): c.drawRect(skia.Rect.MakeXYWH(-s, -s + i * s * 2 / 7, 2 * s, s * 2 / 7 + 1), paint(col))
    c.restore(); c.drawCircle(x, y, s, radial(x - 24, y - 26, s * 1.75, [(.35, ('#1a0840', 0)), (1, ('#1a0840', .85))])); c.restore(); ring(True)


def crater(c, x, y, w, rim, pit): c.drawOval(skia.Rect.MakeXYWH(x - w / 2, y - w * .16, w, w * .32), paint(rim)); c.drawOval(skia.Rect.MakeXYWH(x - w * .43, y - w * .1, w * .86, w * .25), paint(pit))


def space_far(c):
    f = ridge(W, 652, 30, 19, (1, 2, 4, 7, 12)); fill_ridge(c, W, f, linear(0, 610, 0, 780, [(0, '#8a62cf'), (1, '#4a2c93')])); edge_ridge(c, W, f, paint('#c5a5ff', stroke=1.8)); r = R(5); wrap(c, W, lambda c: [crater(c, x, f(x) + dy, w, '#a07de0', '#5a39a6') for x, dy, w in ((90, 40, 60), (260, 62, 90), (430, 34, 46), (600, 58, 80), (770, 42, 58))])
    def rocks(c): 
        rr = R(2)
        for x, y, s in ((120, 330, 13), (150, 352, 6), (560, 430, 16), (590, 412, 7), (800, 300, 10)): c.drawPath(smooth([(x + math.cos(a * .785) * s * rr.uniform(.75, 1.15), y + math.sin(a * .785) * s * rr.uniform(.7, 1)) for a in range(8)], True), linear(x - s, y - s, x + s, y + s, [(0, '#c7a9f5'), (1, '#4a2c93')])); c.drawCircle(x - s * .2, y, s * .25, paint('#5a39a6'))
    wrap(c, W, rocks)


def space_mid(c):
    f = ridge(W, 700, 12, 27)
    def b(c):
        for x, s in ((170, 54), (250, 34), (640, 62), (725, 38)):
            y = f(x) + 6; c.drawRect(skia.Rect.MakeXYWH(x - s * 1.05, y - 8, s * 2.1, 14), paint('#35206f')); p = skia.Path(); p.addArc(skia.Rect.MakeXYWH(x - s, y - s - 6, 2 * s, 2 * s), 180, 180); p.close(); c.drawPath(p, linear(0, y - s, 0, y, [(0, ('#a8f3ff', .85)), (1, ('#3a7fe0', .7))])); [c.drawArc(skia.Rect.MakeXYWH(x - s * k, y - s - 6, 2 * s * k, 2 * s), 180, 180, False, paint('#e2fbff', .6, stroke=1.2)) for k in (1, .6, .2)]
            for k in (-.5, -.1, .3): c.drawCircle(x + s * k, y - s * .24, s * .12, paint('#39d6a8')); c.drawCircle(x + s * k, y - s * .36, s * .1, paint('#7df0cc'))
            c.drawPath(smooth([(x - s * .7, y - s * .5), (x - s * .4, y - s * .82)]), paint('#ffffff', .9, stroke=2.2))
        x, y = 440, f(440) + 4; c.drawLine(x + 34, y, x + 34, y - 124, paint('#5a3fa8', stroke=5)); [c.drawLine(x + 34, y - 20 - i * 24, x + 14, y - 32 - i * 24, paint('#5a3fa8', stroke=2.2)) for i in range(4)]
        p = skia.Path(); p.moveTo(x, y - 142); p.cubicTo(x + 21, y - 112, x + 20, y - 50, x + 13, y - 14); p.lineTo(x - 13, y - 14); p.cubicTo(x - 20, y - 50, x - 21, y - 112, x, y - 142); p.close(); c.drawPath(p, linear(x - 20, 0, x + 20, 0, [(0, '#ffffff'), (.5, '#e6e4ff'), (1, '#9d92dc')])); c.save(); c.clipPath(p, doAntiAlias=True); c.drawRect(skia.Rect.MakeXYWH(x - 30, y - 150, 60, 34), paint('#ff5f9a')); c.drawRect(skia.Rect.MakeXYWH(x - 30, y - 42, 60, 8), paint('#ff5f9a')); c.restore(); c.drawCircle(x, y - 88, 9, paint('#5a3fa8')); c.drawCircle(x, y - 88, 6.4, paint('#7de3ff')); [c.drawPath(poly([(x + s * 13, y - 46), (x + s * 30, y - 8), (x + s * 12, y - 16)]), paint('#ff5f9a')) for s in (-1, 1)]
    wrap(c, W, b); fill_ridge(c, W, f, linear(0, 688, 0, 790, [(0, '#5d3db0'), (1, '#2d1a68')])); edge_ridge(c, W, f, paint('#a07de0', stroke=1.8)); wrap(c, W, lambda c: [crater(c, x, f(x) + 24, w, '#7d5ccc', '#3a2280') for x, w in ((60, 50), (340, 66), (540, 44), (820, 54))])


def space_near(c):
    f = ridge(W, 732, 8, 39)
    def b(c):
        for x, h in ((90, 74), (520, 92)): y = f(x) + 4; c.drawLine(x, y, x, y - h, paint('#8f86d8', stroke=3)); c.save(); c.translate(x, y - h); c.rotate(-34); c.drawArc(skia.Rect.MakeXYWH(-24, -26, 48, 40), 0, 180, True, paint('#d9d4ff')); c.drawArc(skia.Rect.MakeXYWH(-24, -26, 48, 40), 60, 120, True, paint('#ffffff')); c.drawLine(0, -6, 0, -26, paint('#8f86d8', stroke=1.6)); c.drawCircle(0, -27, 2.8, paint('#ff5f9a')); c.restore()
        for x in (280, 700): y = f(x) + 4; c.drawLine(x, y, x, y - 44, paint('#e2deff', stroke=2)); c.drawPath(smooth([(x, y - 44), (x + 14, y - 41), (x + 27, y - 45), (x + 27, y - 29), (x + 14, y - 25), (x, y - 28)], True), paint('#ff5f9a')); c.drawCircle(x + 13, y - 35, 4, paint('#ffffff'))
        r = R(9); [c.drawPath(smooth([(x - s, f(x) + 6), (x - s * .7, f(x) - s * .5), (x, f(x) - s * .8), (x + s * .8, f(x) - s * .3), (x + s, f(x) + 6)]), paint('#3a2280')) for x, s in ((190, 18), (380, 26), (610, 16), (800, 24))]
    wrap(c, W, b); fill_ridge(c, W, f, linear(0, 722, 0, 790, [(0, '#7b57d0'), (1, '#2d1a68')])); edge_ridge(c, W, f, paint('#d5bcff', stroke=2)); wrap(c, W, lambda c: [crater(c, x, f(x) + 18, w, '#9676e0', '#45298f') for x, w in ((140, 46), (450, 58), (655, 38), (840, 44))])


def space_floor(c):
    c.drawRect(skia.Rect.MakeWH(FW, 108), linear(0, 0, 0, 108, [(0, '#7f8ad8'), (.4, '#4b4fa6'), (1, '#1f1a5c')]))
    for i in range(14): x = i * 44; c.drawRoundRect(skia.Rect.MakeXYWH(x + 2, 22, 40, 34), 3, 3, paint('#ffffff', .1)); c.drawRoundRect(skia.Rect.MakeXYWH(x + 2, 60, 40, 44), 3, 3, paint('#ffffff', .06)); [c.drawCircle(x + a, b, 1.2, paint('#c9ceff', .7)) for a in (6, 38) for b in (26, 52)]; c.drawRect(skia.Rect.MakeXYWH(x + 12, 37, 20, 3), paint('#7de3ff' if i % 2 else '#ff7ab8', .9))
    c.drawRect(skia.Rect.MakeWH(FW, 18), paint('#2a2470')); [c.drawPath(poly([(i * 22 + 2, 14), (i * 22 + 8, 5), (i * 22 + 17, 5), (i * 22 + 11, 14)]), paint('#ff7ab8' if i % 2 else '#d9d4ff')) for i in range(28)]; c.drawRect(skia.Rect.MakeWH(FW, 2.4), paint('#e2deff')); c.drawRect(skia.Rect.MakeXYWH(0, 16.5, FW, 2), paint('#8f86d8'))


MAPS = {
    'aurora': (aurora_sky, aurora_far, aurora_mid, aurora_near, aurora_floor),
    'coral': (coral_sky, coral_far, coral_mid, coral_near, coral_floor),
    'neon': (neon_sky, neon_far, neon_mid, neon_near, neon_floor),
    'mesa': (mesa_sky, mesa_far, mesa_mid, mesa_near, mesa_floor),
    'cloud': (cloud_sky, cloud_far, cloud_mid, cloud_near, cloud_floor),
    'space': (space_sky, space_far, space_mid, space_near, space_floor),
}


def build(name):
    sky, far, mid, near, floor = MAPS[name]
    out = {'sky': render(SW, H, sky, 3).convert('RGB').convert('RGBA')}
    for k, f in (('far', far), ('mid', mid), ('near', near)):
        im = crisp(render(W, H, f, 3), 60, 180); out[k] = im.crop((0, im.getbbox()[1], W, H))
    out['floor'] = render(FW, 108, floor, 4).convert('RGB').convert('RGBA')
    return out


def compose(m, w, h, shift=0, floor_scale=1):
    """The same placement as MapNode in the game."""
    s = (h + 100) / H; cv = Image.new('RGBA', (int(w), int(h)))
    sk = m['sky']; k = max(s, w / SW); j = sk.resize((int(SW * k), int(H * k)), 0); cv.paste(j, (int((w - j.width) / 2), int(h - j.height)), j)
    for n, sp in (('far', .08), ('mid', .2), ('near', .45)):
        im = m[n]; j = im.resize((int(im.width * s), int(im.height * s)), 0); x = -int(shift * sp) % j.width - j.width
        while x < w: cv.paste(j, (x, int(h - j.height)), j); x += j.width
    f = m['floor']; x = -int(shift) % f.width - f.width
    while x < w: cv.paste(f, (x, int(h - 108)), f); x += f.width
    return cv


if __name__ == '__main__':
    names = sys.argv[2:] or list(MAPS); ims = [compose(build(n), 430, 932, 120) for n in names]
    c = Image.new('RGBA', (len(ims) * 440, 932)); [c.paste(i, (k * 440, 0)) for k, i in enumerate(ims)]; c.save(sys.argv[1])
