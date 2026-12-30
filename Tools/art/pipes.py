"""Pipe styles. Every pipe fills 52 x 568 art pixels exactly, because that rectangle is what the bird can hit.
draw(c, hang): the open end is at y = 0 and the pipe runs down; `hang` is true for the pipe from the ceiling,
which is flipped afterwards, so anything that obeys gravity (snow, drips) checks it."""
import sys
import skia
from common import *

PW, PH, CAP = 52, 568, 26


def cyl(x0, x1, lit, mid, dark, edge=.12):
    return linear(x0, 0, x1, 0, [(0, mix(mid, dark, .35)), (edge, mid), (.3, lit), (.55, mid), (1, dark)])


def box(c, x0, y0, x1, y1, p, r=0): c.drawRoundRect(skia.Rect.MakeLTRB(x0, y0, x1, y1), r, r, p)


def outline(c, x0, y0, x1, y1, col, r=0, w=1.4, a=.9): c.drawRoundRect(skia.Rect.MakeLTRB(x0 + w / 2, y0 + w / 2, x1 - w / 2, y1 - w / 2), r, r, paint(col, a, stroke=w))


def ice(c, hang):
    box(c, 3, 10, 49, PH, cyl(3, 49, '#e9fbff', '#8fd6f8', '#3f82cf')); r = random.Random(3)
    for i in range(22):
        y = 34 + i * 25; x = r.uniform(6, 30); s = r.uniform(9, 20); c.drawPath(poly([(x, y), (x + s, y - s * .8), (x + s * 1.25, y + s * .5), (x + s * .4, y + s)]), paint('#ffffff', r.uniform(.12, .4))); c.drawLine(x + s, y - s * .8, x + s * .4, y + s, paint('#2f6fc0', .25, stroke=.8))
    outline(c, 3, 10, 49, PH + 4, '#2a5fae'); box(c, 0, 0, 52, CAP, cyl(0, 52, '#f6feff', '#a9e2fb', '#4f94dc'), 4); outline(c, 0, 0, 52, CAP, '#2a5fae', 4)
    if hang:
        c.drawRect(skia.Rect.MakeLTRB(-1, -1, 53, 13), paint('#000000', mode=skia.BlendMode.kClear))
        for i, (x, l) in enumerate(((4.5, 9), (12, 13), (19.5, 8), (27, 13), (34, 10), (41, 13), (48, 8))): c.drawPath(poly([(x - 4.6, 14), (x + 4.6, 14), (x, 13 - l)]), linear(x - 4, 0, x + 4, 0, [(0, '#ffffff'), (1, '#7fc4f0')]))
        box(c, 0, 12, 52, 17, paint('#e4f8ff'), 2)
    else:
        c.drawPath(smooth([(0, 9), (0, 1), (10, -3), (26, 0), (42, -3), (52, 1), (52, 10), (45, 13), (38, 9), (30, 15), (21, 9), (12, 14), (5, 9)], True), paint('#c7e2fa')); c.drawPath(smooth([(0, 7), (0, 0), (10, -4), (26, -2), (42, -4), (52, 0), (52, 8), (45, 10), (38, 7), (30, 12), (21, 7), (12, 11), (5, 7)], True), paint('#ffffff'))


def reef(c, hang):
    box(c, 3, 10, 49, PH, cyl(3, 49, '#8fe9e2', '#33b3bf', '#176a94')); r = random.Random(8)
    for x in (11, 19, 27, 35, 43): c.drawLine(x, 26, x, PH, paint('#176a94', .55, stroke=1.5)); c.drawLine(x + 1.4, 26, x + 1.4, PH, paint('#c5fbf2', .5, stroke=1))
    outline(c, 3, 10, 49, PH + 4, '#0f4a78')
    for i in range(9):  # coral vine
        y0 = 40 + i * 62
        if i == 0:
            vine = smooth([(26 + 21 * math.sin(k * .52), 34 + k * 10) for k in range(56)]); c.drawPath(vine, paint('#c22f68', stroke=5)); c.save(); c.translate(-.8, -.8); c.drawPath(vine, paint('#ff7ea2', stroke=2.6)); c.restore()
        for j in range(4): x, y = r.uniform(8, 44), y0 + r.uniform(4, 56); c.drawCircle(x, y, 3.2, paint('#ff9d7a')); c.drawCircle(x, y, 1.3, paint('#a8335a'))
    box(c, 0, 0, 52, CAP, cyl(0, 52, '#c9fbf1', '#4fcbd0', '#1f7da3'), 3); box(c, 0, 8, 52, 11, paint('#176a94', .5)); outline(c, 0, 0, 52, CAP, '#0f4a78', 3)
    for x, s, col in ((6, 5, '#ff6f91'), (14, 3.6, '#ffc1a0'), (40, 4.4, '#b98cff'), (47, 5.4, '#ff6f91')): c.drawCircle(x, 19, s, paint(col)); c.drawCircle(x - s * .25, 18, s * .45, paint('#ffffff', .6))


def neon(c, hang):
    box(c, 3, 8, 49, PH, linear(3, 0, 49, 0, [(0, '#241052'), (.5, '#3b1d7a'), (1, '#170736')]))
    for i in range(18):
        y = 40 + i * 32; box(c, 8, y, 44, y + 4, paint('#ff4fc0', .35)); box(c, 10, y + 1, 42, y + 3, paint('#ff9be0'))
        c.drawPath(poly([(20, y + 20), (26, y + 13), (32, y + 20)], False), paint('#49e6ff', .9, stroke=2))
    for x in (5, 47): c.drawLine(x, 24, x, PH, paint('#49e6ff', .5, stroke=5, blur=2)); c.drawLine(x, 24, x, PH, paint('#c5f8ff', stroke=1.7))
    box(c, 0, 0, 52, CAP, linear(0, 0, 0, CAP, [(0, '#4a2596'), (1, '#1d0b46')]), 5); p = skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(2.4, 2.4, 49.6, CAP - 2.4), 4, 4)
    c.drawRRect(p, paint('#ff4fc0', .55, stroke=5, blur=2)); c.drawRRect(p, paint('#ffb3ea', stroke=1.8)); [c.drawCircle(x, CAP / 2, 2.4, paint('#49e6ff')) for x in (16, 26, 36)]


def totem(c, hang):
    y, i = 10, 0; cols = ['#ff8a74', '#ec5f6c', '#d44a6e', '#f27570', '#bb3f70']; r = random.Random(1)
    while y < PH:
        h = (30, 22, 38, 26, 18)[i % 5]; x0, x1 = (3, 49) if i % 2 else (4.5, 47.5); col = cols[i % 5]; box(c, x0, y, x1, y + h + 2, cyl(x0, x1, mix(col, '#ffffff', .22), col, mix(col, '#4a1660', .55)), 3)
        c.drawLine(x0 + 1, y + h, x1 - 1, y + h, paint('#5a1f6a', .6, stroke=1.6))
        if i % 5 == 2: [c.drawPath(poly([(x, y + 25), (x + 5, y + 13), (x + 10, y + 25)], False), paint('#ffd3c2', .9, stroke=2)) for x in (10, 21, 32)]
        if i % 5 == 0: [c.drawCircle(x, y + 15, 3, paint('#ffd3c2', .85, stroke=1.8)) for x in (14, 26, 38)]
        y += h; i += 1
    box(c, 0, 0, 52, CAP, cyl(0, 52, '#ffc9b4', '#ff8a74', '#a8366e'), 4); c.drawPath(poly([(3 + j * 5.75, 17 if j % 2 else 9) for j in range(9)], False), paint('#8f2f6a', .85, stroke=2.2)); outline(c, 0, 0, 52, CAP, '#6b2168', 4)


def marble(c, hang):
    box(c, 4, 10, 48, PH, cyl(4, 48, '#ffffff', '#ece6ff', '#a698dc'))
    for x in (10, 17, 24, 31, 38, 44): c.drawLine(x, 26, x, PH, paint('#a698dc', .6, stroke=1.6)); c.drawLine(x + 1.5, 26, x + 1.5, PH, paint('#ffffff', .8, stroke=1))
    outline(c, 4, 10, 48, PH + 4, '#7d6cc4'); r = random.Random(5)
    for i in range(6):
        y0 = 36 + i * 94; pts = [(5, y0), (26, y0 + 22), (47, y0 + 44), (26, y0 + 68), (5, y0 + 94)]; c.drawPath(smooth(pts), paint('#2fae92', stroke=2.4))
        for a, b in pts[:4]:
            for dx, dy in ((-5, 4), (5, 6)): c.drawOval(skia.Rect.MakeXYWH(a + dx - 3, b + dy - 2, 6, 4), paint('#5fd9b0'))
            c.drawCircle(a, b, 5, paint('#ff7fae')); c.drawCircle(a - .8, b - .8, 3, paint('#ffc0d8')); c.drawCircle(a, b, 1.2, paint('#d9478a'))
    box(c, 0, 0, 52, 13, cyl(0, 52, '#ffffff', '#f2ecff', '#b3a5e4'), 2); outline(c, 0, 0, 52, 13, '#7d6cc4', 2); box(c, 2, 13, 50, CAP, cyl(2, 50, '#ffffff', '#ddd4fa', '#9585d2'), 5); outline(c, 2, 12, 50, CAP, '#7d6cc4', 5); [c.drawCircle(x, 19.5, 3.2, paint('#8fb4ff')) for x in (11, 26, 41)]


def reactor(c, hang):
    box(c, 3, 10, 49, PH, cyl(3, 49, '#e8e9ff', '#9aa0e4', '#474a9e'))
    for i in range(8):
        y = 34 + i * 70; box(c, 3, y, 49, y + 24, paint('#23205e')); box(c, 7, y + 5, 45, y + 19, linear(0, y + 5, 0, y + 19, [(0, '#2aa9e8'), (.5, '#c9fbff'), (1, '#2aa9e8')]), 3); [c.drawLine(x, y + 5, x, y + 19, paint('#23205e', .5, stroke=1.4)) for x in (16, 26, 36)]
        box(c, 3, y + 34, 49, y + 37, paint('#474a9e', .7)); [c.drawCircle(x, y + 47, 1.7, paint('#474a9e')) for x in (10, 21, 31, 42)]; c.drawPath(poly([(10, y + 60), (15, y + 53), (21, y + 53), (16, y + 60)]), paint('#ff6fae')); c.drawPath(poly([(24, y + 60), (29, y + 53), (35, y + 53), (30, y + 60)]), paint('#ff6fae'))
    outline(c, 3, 10, 49, PH + 4, '#1f1a5c'); box(c, 0, 0, 52, CAP, cyl(0, 52, '#ffffff', '#b9bdf2', '#5558ae'), 4); box(c, 3, 9, 49, 17, paint('#23205e'), 3); [box(c, x, 11, x + 6, 15, paint('#ff7ab8' if k % 2 else '#7de3ff')) for k, x in enumerate((7, 17, 27, 38))]; outline(c, 0, 0, 52, CAP, '#1f1a5c', 4)


# ---- the Pipe Styles pack

def candy(c, hang):
    c.save(); c.clipRect(skia.Rect.MakeLTRB(3, 10, 49, PH)); c.drawPaint(paint('#ffffff'))
    for i in range(-2, 24): y = i * 26; c.drawPath(poly([(0, y + 26), (52, y), (52, y + 11), (0, y + 37)]), paint('#ff3f6e')); c.drawPath(poly([(0, y + 40), (52, y + 14), (52, y + 16.4), (0, y + 42.4)]), paint('#ff9bb8'))
    c.drawPaint(linear(3, 0, 49, 0, [(0, ('#8a1f5a', .3)), (.2, ('#ffffff', 0)), (.3, ('#ffffff', .55)), (.4, ('#ffffff', 0)), (1, ('#6a1550', .5))])); c.restore(); outline(c, 3, 10, 49, PH + 4, '#a11c50')
    box(c, 0, 0, 52, CAP, cyl(0, 52, '#ffd9e6', '#ff5f8a', '#b01f5a'), 9); outline(c, 0, 0, 52, CAP, '#8a1546', 9); c.drawPath(smooth([(8, 8), (16, 5.5), (26, 5.5)]), paint('#ffffff', .85, stroke=2.4))


def bamboo(c, hang):
    y = 8; i = 0
    while y < PH:
        for x0, x1, k in ((3, 19, 0), (18, 34, 1), (33, 49, 2)):
            yy = y + k * 19 % 44; box(c, x0, yy - 44, x1, yy, cyl(x0, x1, '#b6f5c0', '#4fcf8d', '#1b7f6e'), 3); box(c, x0 - .5, yy - 3, x1 + .5, yy + 1.4, paint('#d9ffe0')); c.drawLine(x0, yy + 1.8, x1, yy + 1.8, paint('#12635c', stroke=1.2))
        y += 44; i += 1
    outline(c, 3, 8, 49, PH + 4, '#12635c')
    for yy in (90, 250, 410): [c.drawPath(smooth([(a, yy + b), (a + d * 9, yy + b - 6), (a + d * 17, yy + b + 2), (a + d * 8, yy + b + 2)], True), paint('#8df0a8')) for a, b, d in ((6, 0, 1), (22, 12, 1), (46, 6, -1))]
    box(c, 0, 0, 52, CAP, cyl(0, 52, '#d3ffd8', '#6fdf9f', '#22907a'), 3)
    for yy in (7, 13, 19): c.drawLine(0, yy, 52, yy, paint('#ff7fa2' if yy == 13 else '#d94a7e', stroke=3.4))
    outline(c, 0, 0, 52, CAP, '#12635c', 3)


def castle(c, hang):
    c.drawRect(skia.Rect.MakeLTRB(3, 12, 49, PH), paint('#6f78b8')); r = random.Random(4)
    for i in range(48):
        y = 26 + i * 12
        for j in range(-1, 4): x = 3 + j * 15.5 + (7.7 if i % 2 else 0); col = mix('#8f98d8', '#b9c0f2', r.random()); c.save(); c.clipRect(skia.Rect.MakeLTRB(3, 12, 49, PH)); box(c, x + .8, y + .8, x + 14.7, y + 11.2, paint(col), 2); box(c, x + 1.6, y + 1.2, x + 13.6, y + 3, paint('#ffffff', .3), 1); c.restore()
    c.drawRect(skia.Rect.MakeLTRB(3, 12, 49, PH), linear(3, 0, 49, 0, [(0, ('#2a2460', .3)), (.3, ('#ffffff', .12)), (1, ('#2a2460', .6))]))
    for y in (96, 260, 424): box(c, 20, y, 32, y + 24, paint('#2a2460'), 6); box(c, 22, y + 3, 30, y + 22, paint('#ff9ac0'), 4)
    outline(c, 3, 12, 49, PH + 4, '#2f2a6b'); box(c, 0, 9, 52, CAP, cyl(0, 52, '#d3d8ff', '#a2aae6', '#5a5fae')); [box(c, x, 0, x + 10, 12, cyl(x, x + 10, '#e2e6ff', '#a9b1ea', '#6a70bd')) or outline(c, x, 0, x + 10, 13, '#2f2a6b', 0, 1.2) for x in (0, 14, 28, 42)]; outline(c, 0, 9, 52, CAP, '#2f2a6b'); c.drawRect(skia.Rect.MakeLTRB(1.4, 8, 50.6, 11), paint('#a2aae6'))


def crystal(c, hang):
    pal = ['#ff9be6', '#c77bff', '#8f5cf5', '#7de3ff', '#e7b8ff']; r = random.Random(12); y = 12; c.save(); c.clipRect(skia.Rect.MakeLTRB(3, 10, 49, PH)); c.drawPaint(paint('#a86bff'))
    while y < PH + 40:
        m = r.uniform(18, 34); n = r.uniform(34, 52); mx = r.uniform(20, 32)
        for k, t in enumerate(([(3, y), (mx, y + m), (3, y + n)], [(3, y), (49, y - 8), (mx, y + m)], [(49, y - 8), (49, y + n - 8), (mx, y + m)], [(3, y + n), (mx, y + m), (49, y + n - 8)])): c.drawPath(poly(t), paint(pal[(k + int(y)) % 5])); c.drawPath(poly(t), paint('#ffffff', .55, stroke=1))
        y += n
    c.drawPaint(linear(3, 0, 49, 0, [(0, ('#ffffff', .25)), (.5, ('#ffffff', 0)), (1, ('#2a1070', .4))])); c.restore(); outline(c, 3, 10, 49, PH + 4, '#4a2399')
    c.drawPath(poly([(0, 7), (8, 0), (44, 0), (52, 7), (52, CAP), (0, CAP)]), linear(0, 0, 52, CAP, [(0, '#ffffff'), (.35, '#f3b8ff'), (.7, '#a77bff'), (1, '#5fc8ff')])); [c.drawPath(poly(t), paint('#ffffff', .4)) for t in ([(8, 0), (18, 0), (12, CAP), (4, CAP)], [(30, 0), (34, 0), (30, CAP), (26, CAP)])]; c.drawPath(poly([(.8, 7.4), (8.4, .8), (43.6, .8), (51.2, 7.4), (51.2, CAP - .8), (.8, CAP - .8)]), paint('#4a2399', stroke=1.6))


def gift(c, hang):
    box(c, 3, 10, 49, PH, cyl(3, 49, '#7fb8ff', '#4a86f7', '#2a4bc0')); r = random.Random(3)
    for i in range(26):
        y = 34 + i * 21; [c.drawCircle(x + (7 if i % 2 else 0), y, 2.7, paint('#ffffff', .85)) for x in (8, 38)]
    box(c, 20, 10, 32, PH, cyl(20, 32, '#ffd9e8', '#ff6fa3', '#c23a7c')); outline(c, 3, 10, 49, PH + 4, '#23388f')
    for y in (150, 330, 510): box(c, 3, y, 49, y + 12, linear(0, y, 0, y + 12, [(0, '#ffa9c8'), (1, '#e24f8d')]))
    box(c, 0, 0, 52, CAP, cyl(0, 52, '#a9d0ff', '#5f98ff', '#3558cf'), 3); box(c, 20, 0, 32, CAP, cyl(20, 32, '#ffe3ee', '#ff7fae', '#cc4585')); outline(c, 0, 0, 52, CAP, '#23388f', 3)
    for s in (-1, 1): c.drawPath(smooth([(26, 13), (26 + s * 8, 4), (26 + s * 16, 6), (26 + s * 15, 17), (26 + s * 7, 18)], True), paint('#ff5f97')); c.drawPath(smooth([(26, 13), (26 + s * 8, 8), (26 + s * 12, 11), (26 + s * 7, 15)], True), paint('#c23a7c'))
    c.drawCircle(26, 13, 4.2, paint('#ffb3cf'))


def circuit(c, hang):
    box(c, 3, 10, 49, PH, linear(3, 0, 49, 0, [(0, '#0e4f5e'), (.3, '#17788a'), (1, '#0a3548')])); r = random.Random(21)
    for x0 in (10, 18, 26, 34, 42):
        y = 30; x = x0; p = skia.Path(); p.moveTo(x, y)
        while y < PH: y += r.uniform(14, 34); p.lineTo(x, y); nx = max(8, min(44, x + r.choice([-6, 0, 6]))); y += abs(nx - x); p.lineTo(nx, y); x = nx
        c.drawPath(p, paint('#5ff0d0', .85, stroke=1.6))
    for i in range(16): x, y = r.choice([10, 18, 26, 34, 42]), 40 + i * 34; c.drawCircle(x, y, 3.2, paint('#c9fff2')); c.drawCircle(x, y, 1.4, paint('#0a3548'))
    for y in (110, 290, 470): box(c, 13, y, 39, y + 30, paint('#101a3a'), 2); [c.drawLine(x, yy, x, yy + 4, paint('#e2e6ff', stroke=1.8)) for x in (17, 23, 29, 35) for yy in (y - 4, y + 30)]; c.drawCircle(18, y + 6, 1.6, paint('#ff7ab8')); box(c, 18, y + 14, 34, y + 17, paint('#5ff0d0', .7))
    outline(c, 3, 10, 49, PH + 4, '#062434'); box(c, 0, 0, 52, CAP, cyl(0, 52, '#8ff5e4', '#2aa9ac', '#0f5468'), 3); [box(c, x, 6, x + 4, 20, paint('#ffe3f1'), 1) for x in (6, 14, 22, 30, 38, 45)]; outline(c, 0, 0, 52, CAP, '#062434', 3)


MAP_PIPES = dict(aurora=ice, coral=reef, neon=neon, mesa=totem, cloud=marble, space=reactor)
STYLE_PIPES = dict(candy=candy, bamboo=bamboo, castle=castle, crystal=crystal, gift=gift, circuit=circuit)


def pair(fn):
    b = render(PW, PH, lambda c: fn(c, False), 8, .4)
    t = render(PW, PH, lambda c: fn(c, True), 8, .4).transpose(Image.Transpose.FLIP_TOP_BOTTOM)
    return t, b


if __name__ == '__main__':
    ims = []
    for fn in list(MAP_PIPES.values()) + list(STYLE_PIPES.values()):
        t, b = pair(fn); im = Image.new('RGBA', (52, 330)); im.paste(t.crop((0, 468, 52, 568)), (0, 0)); im.paste(b.crop((0, 0, 52, 190)), (0, 140)); ims.append(im)
    sheet(ims, 12, 3, (60, 70, 130), 14).save(sys.argv[1])
