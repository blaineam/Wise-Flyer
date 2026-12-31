"""Writes every look into WiseFlyer/src/Shop/Looks.xcassets.   python3 build.py [preview folder]
Adding a pack: draw it in birds.py, maps.py or pipes.py, list it there, run this, then add it to LookCatalog.swift."""
import math, os, shutil, sys
import skia
import birds, maps, pipes
HERE = __import__('os').path.dirname(__import__('os').path.abspath(__file__))
from common import *

ANGLE = lambda k: math.radians(k)


def shape(kind, s=14):
    """Particle textures, white so the game can tint them."""
    m = s / 2
    def d(c):
        w = paint('#ffffff')
        if kind == 'dot': c.drawCircle(m, m, m * .8, w)
        elif kind == 'glow': c.drawCircle(m, m, m, radial(m, m, m, [(0, '#ffffff'), (.35, ('#ffffff', .85)), (1, ('#ffffff', 0))]))
        elif kind == 'star': c.drawPath(poly([(m + math.cos(ANGLE(a * 36 - 90)) * m * (.95 if a % 2 == 0 else .42), m + math.sin(ANGLE(a * 36 - 90)) * m * (.95 if a % 2 == 0 else .42)) for a in range(10)]), w)
        elif kind == 'spark': p = skia.Path(); p.moveTo(m, 0); [p.quadTo(m, m, *q) for q in ((s, m), (m, s), (0, m), (m, 0))]; c.drawPath(p, w)
        elif kind == 'heart': p = skia.Path(); p.moveTo(m, s * .92); p.cubicTo(-s * .18, s * .5, s * .1, -s * .06, m, s * .3); p.cubicTo(s * .9, -s * .06, s * 1.18, s * .5, m, s * .92); c.drawPath(p, w)
        elif kind == 'petal': p = skia.Path(); p.moveTo(m, s * .05); p.cubicTo(s * 1.0, s * .3, s * .85, s * .8, m, s * .95); p.cubicTo(s * .15, s * .8, 0, s * .3, m, s * .05); c.drawPath(p, w)
        elif kind == 'ring': c.drawCircle(m, m, m * .74, paint('#ffffff', stroke=s * .12)); c.drawCircle(m * .72, m * .7, m * .16, w)
        elif kind == 'flake':
            for a in range(6):
                x, y = math.cos(ANGLE(a * 60)), math.sin(ANGLE(a * 60)); c.drawLine(m, m, m + x * m * .92, m + y * m * .92, paint('#ffffff', stroke=1.3))
                for t in (-40, 40): bx, by = m + x * m * .55, m + y * m * .55; c.drawLine(bx, by, bx + math.cos(ANGLE(a * 60 + t)) * m * .34, by + math.sin(ANGLE(a * 60 + t)) * m * .34, paint('#ffffff', stroke=1.1))
        elif kind == 'feather':
            p = skia.Path(); p.moveTo(s * .08, s * .92); p.cubicTo(s * .02, s * .45, s * .4, s * .05, s * .95, s * .05); p.cubicTo(s * .98, s * .5, s * .6, s * .88, s * .08, s * .92); c.drawPath(p, w)
            c.drawLine(s * .02, s * .98, s * .8, s * .2, paint('#000000', stroke=s * .07, mode=skia.BlendMode.kDstOut)); c.drawLine(s * .02, s * .98, s * .3, s * .7, paint('#ffffff', stroke=s * .06))
            for t in (.35, .55): c.drawLine(s * t, s * (1 - t) - s * .02, s * t + s * .02, s * (1 - t) - s * .3, paint('#000000', stroke=s * .035, mode=skia.BlendMode.kDstOut))
        elif kind == 'confetti': c.drawRoundRect(skia.Rect.MakeXYWH(s * .3, s * .05, s * .4, s * .9), 1, 1, w)
    return render(s, s, d, 10)


SHAPES = ('dot', 'glow', 'star', 'spark', 'heart', 'petal', 'ring', 'flake', 'confetti', 'feather')


def put(cv, im, x, y, scale=1, rot=0):
    j = im.resize((round(im.width * scale), round(im.height * scale)), 0)
    if rot: j = j.rotate(rot, Image.Resampling.BICUBIC, expand=True)
    cv.alpha_composite(j, (max(0, int(x - j.width / 2)), max(0, int(y - j.height / 2)))) if x - j.width / 2 >= 0 and y - j.height / 2 >= 0 else cv.paste(j, (int(x - j.width / 2), int(y - j.height / 2)), j)


def scene(m, pr, bird, w, h, shift=140, gaps=((.62, .34),), bx=.3, by=None, floor=True, k=1.0):
    """A still of the game: map, one or more pipe pairs, a bird. Sizes in points at iPhone scale."""
    cv = maps.compose(m, w, h, shift)
    t, b = pr
    for fx, fy in gaps:
        x, g = int(w * fx), int((h - 108) * fy); cv.paste(t, (x, g - 81 - 568), t); lo = Image.new('RGBA', cv.size); lo.paste(b, (x, g + 81), b); lo.paste((0, 0, 0, 0), (0, h - 108, w, h)); cv.alpha_composite(lo)
    if bird: put(cv, bird, w * bx, (h - 108) * (by if by is not None else gaps[0][1]), k)
    return cv


def main(preview=None):
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
    open(os.path.join(OUT, 'Contents.json'), 'w').write('{\n  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n')
    B, P, M = {}, {}, {}
    for n, v in birds.OWLS.items(): B['owl_' + n] = [birds.recolor(o, *v) for o in birds.owl()]
    for d in (birds.FRIENDS, birds.MYTHIC):
        for n, f in d.items(): B[n] = birds.frames(f)
    for n, fs in B.items(): [save(f, 'bird_%s_%d' % (n, i + 1), 'Birds') for i, f in enumerate(fs)]
    for d in (pipes.MAP_PIPES, pipes.STYLE_PIPES):
        for n, f in d.items(): P[n] = pipes.pair(f); [save(im, 'pipe_%s_%s' % (n, s), 'Pipes') for s, im in zip(('top', 'bottom'), P[n])]
    for n in maps.MAPS: M[n] = maps.build(n); [save(im, 'map_%s_%s' % (n, k), 'Maps') for k, im in M[n].items()]
    for s in SHAPES: save(shape(s), 'fx_' + s, 'Effects')
    owl = birds.owl(); B['classic'] = owl
    # cards: one still per map
    cast = dict(aurora='snowy', coral='puffin', neon='robo', mesa='phoenix', cloud='crane', space='galaxy')
    for n in maps.MAPS:
        im = scene(M[n], P[n], B[cast[n]][2], 300, 560, 190, ((.60, .42),), .33); save(im.crop((0, 60, 300, 520)), 'card_%s' % n, 'Cards')
    save(hero(M, P, B), 'art_everything', 'Cards'); save(endless(M, P, B), 'art_endless', 'Cards'); save(hero(M, P, B, 800, 220, WIDE_FLOCK, dict(aurora=40, coral=150, neon=330, mesa=300, cloud=620, space=560), 380), 'art_everything_wide', 'Cards'); save(endless(M, P, B, 800, 176, 118, 32), 'art_endless_wide', 'Cards'); save(moonrise(), 'art_moonrise', 'Cards'); save(startrail(), 'art_startrail', 'Cards')
    icon = Image.open(os.path.join(REPO, 'WiseFlyer', 'wise-flyer.icon', 'Assets', 'icon.png')).convert('RGBA').resize((180, 180), Image.Resampling.LANCZOS); save(icon, 'suiteicon_com.cenode.TechyOwlFlyer', 'SuiteIcons', small=False)
    # The other apps a Player Won or Ultimate plan covers. One picture per bundle id, so an icon can't show twice.
    folder = os.path.join(HERE, 'suite-icons')
    for f in sorted(os.listdir(folder)): save(Image.open(os.path.join(folder, f)).convert('RGBA'), 'suiteicon_' + f[:-4], 'SuiteIcons')
    if preview: previews(preview, B, P, M)
    n = sum(len(f) for _, _, f in os.walk(OUT)); size = sum(os.path.getsize(os.path.join(a, x)) for a, _, f in os.walk(OUT) for x in f); print(n, 'files', round(size / 1e6, 2), 'MB')


FLOCK = [('classic', 2, 214, 150, 2.5), ('phoenix', 0, 344, 92, 1.7), ('robo', 2, 92, 88, 1.6), ('macaw', 2, 372, 206, 1.7), ('dragon', 2, 98, 226, 1.8), ('galaxy', 1, 262, 262, 1.5), ('toucan', 2, 176, 52, 1.3), ('crane', 2, 288, 40, 1.2), ('snowy', 2, 38, 160, 1.2), ('bluejay', 0, 180, 292, 1.2), ('owl_candy', 2, 396, 148, 1.15), ('cardinal', 1, 42, 290, 1.15), ('bat', 2, 352, 290, 1.2), ('puffin', 1, 402, 38, 1.1)]
WIDE_FLOCK = [('classic', 2, 220, 108, 2.1), ('phoenix', 0, 334, 62, 1.4), ('robo', 2, 104, 58, 1.35), ('macaw', 2, 352, 142, 1.4), ('dragon', 2, 98, 150, 1.5), ('galaxy', 1, 272, 178, 1.2), ('toucan', 2, 172, 34, 1.05), ('crane', 2, 268, 30, 1.0), ('snowy', 2, 32, 106, 1.05), ('bluejay', 0, 172, 190, 1.0), ('owl_candy', 2, 412, 102, 1.0), ('puffin', 1, 402, 36, .95), ('bat', 2, 398, 180, 1.0), ('cardinal', 1, 34, 180, .95)]


def hero(M, P, B, w=690, h=330, flock=FLOCK, shifts=dict(aurora=40, coral=150, neon=330, mesa=300, cloud=620, space=560), top=300):
    """Six maps in slanted slices with the whole flock crossing them. It is wider than any card, so a card only trims
    scenery at the sides: the birds stay inside the middle 440 points."""
    cv = Image.new('RGBA', (w, h)); n = 6; sl = 46; bw = (w + sl) / n
    for i, m in enumerate(('aurora', 'coral', 'mesa', 'cloud', 'neon', 'space')):
        s = maps.compose(M[m], 300, 640, shifts[m]).crop((60, top, 60 + int(bw + sl + 4), top + h)) if m not in ('space', 'aurora') else maps.compose(M[m], 430, 640, shifts[m]).crop((min(250, 430 - int(bw + sl + 4)), 40, min(250, 430 - int(bw + sl + 4)) + int(bw + sl + 4), 40 + h))
        x0 = i * bw - sl; mask = render(s.width, h, lambda c: c.drawPath(poly([(sl, 0), (sl + bw + 1, 0), (bw + 1, h), (0, h)]), paint('#ffffff')), 4).getchannel('A'); cv.paste(s, (int(x0), 0), mask)
        if i: ln = render(w, h, lambda c: c.drawLine(x0 + sl, -2, x0, h + 2, paint('#ffffff', .95, stroke=2.4)), 3); cv.alpha_composite(ln)
    for n, f, x, y, k in flock:
        im = B[n][f]; sh = Image.new('RGBA', im.size, (20, 10, 60, 0)); sh.putalpha(im.getchannel('A').point(lambda v: int(v * .35))); x += (w - 440) / 2; put(cv, sh, x + 3, y + 5, k); put(cv, im, x, y, k)
    return cv


def moonrise(w=460, h=560):
    """The plans screen's scene: a big moon over the town. The owl, its trail and the fireworks move on top of it."""
    def d(c):
        c.drawPaint(linear(0, 0, 0, h, [(0, '#060321'), (.4, '#1a1360'), (.72, '#43278f'), (1, '#6d35a4')])); maps.stars(c, 5, 170, w=w, h=430, big=.14)
        x, y, r = w * .5, 214, 122
        c.drawCircle(x, y, r * 1.9, radial(x, y, r * 1.9, [(.42, ('#b9c4ff', .5)), (1, ('#7f8cff', 0))])); c.drawCircle(x, y, r, radial(x - 34, y - 40, r * 1.7, [(0, '#ffffff'), (.5, '#e3e8ff'), (1, '#a9b4f2')]))
        for dx, dy, s, a in ((-52, -34, 21, .5), (28, -66, 13, .45), (58, 14, 26, .42), (-22, 44, 17, .42), (-78, 26, 10, .4), (16, 82, 12, .36), (4, -10, 8, .4)): c.drawCircle(x + dx, y + dy, s, paint('#9aa6ea', a)); c.drawCircle(x + dx + s * .14, y + dy + s * .14, s * .86, paint('#c4ccf8', a))
        r2 = random.Random(8)
        for lay, (col, base, lo, hi) in enumerate((('#33207a', 470, 40, 130), ('#1e1257', 520, 50, 150))):
            xx = -10
            while xx < w + 10:
                bw = r2.uniform(24, 52); bh = r2.uniform(lo, hi); c.drawRect(skia.Rect.MakeLTRB(xx, base + 60 - bh, xx + bw + .5, h + 5), paint(col))
                for wy in range(int(base + 68 - bh), h, 11):
                    for wx in range(int(xx + 5), int(xx + bw - 5), 9):
                        if r2.random() < (.22 if lay else .12): c.drawRect(skia.Rect.MakeXYWH(wx, wy, 3.6, 4.6), paint(r2.choice(['#ffb3d6', '#9fdcff', '#d9c8ff']), .85))
                xx += bw
    return render(w, h, d, 4)


def startrail(w=120, h=64):
    """The stardust the big owl leaves behind."""
    def d(c):
        r = random.Random(6)
        for i in range(54):
            t = i / 53; x = w * (1 - t) - 4 * t + r.uniform(-3, 3); y = h * .5 + math.sin(t * 3.4) * 9 + r.gauss(0, 6 + 9 * t); s = (7.4 - 5.4 * t) * r.uniform(.6, 1.1); col = r.choice(['#ffffff', '#cfe0ff', '#9fb8ff', '#ffc9ec']); a0 = r.uniform(0, 72)
            c.drawPath(poly([(x + math.cos(ANGLE(a0 + a * 36)) * s * (1 if a % 2 == 0 else .44), y + math.sin(ANGLE(a0 + a * 36)) * s * (1 if a % 2 == 0 else .44)) for a in range(10)]), paint(col, 1 - .75 * t))
    return render(w, h, d, 6)


def endless(M, P, B, w=650, h=250, a=152, down=22):
    """The owl drawing an endless loop across the night. It is wider than any card, so a card only trims sky at the sides."""
    x0 = (1040 - w) // 2; cv = M['aurora']['sky'].crop((x0, 250, x0 + w, 250 + h)).copy()
    cx, cy = w / 2 - 6, h / 2 + down * .7
    pt = lambda t: (cx + a * math.cos(t) / (1 + math.sin(t) ** 2), cy + a * .82 * math.sin(t) * math.cos(t) / (1 + math.sin(t) ** 2) * 1.35)
    def d(c):
        cols = ('#4f7dff', '#8fc4ff', '#e6f4ff', '#8fc4ff', '#5b6cf0', '#4f7dff'); N = 300  # starlight
        for pas, wd, al in ((0, 30 * a / 152, .16), (1, 17 * a / 152, 1), (2, 6 * a / 152, .85)):
            for i in range(N):
                t0, t1 = 2 * math.pi * i / N, 2 * math.pi * (i + 1.4) / N; u = i / N * 5; col = mix(cols[int(u)], cols[int(u) + 1], u % 1); col = mix(col, '#ffffff', .65) if pas == 2 else col
                c.drawLine(*pt(t0), *pt(t1), paint(col, al, stroke=wd, blur=5 if pas == 0 else 0, cap=pas != 0))
        r = random.Random(3)
        for _ in range(70): x, y = pt(r.uniform(0, 6.28)); x += r.gauss(0, 13); y += r.gauss(0, 13); s = r.uniform(1, 3); c.drawLine(x - s, y, x + s, y, paint('#ffffff', .9, stroke=1)); c.drawLine(x, y - s, x, y + s, paint('#ffffff', .9, stroke=1))
    cv.alpha_composite(render(w, h, d, 4)); x, y = pt(-.62); k = a / 152; put(cv, B['classic'][2], x + 10 * k, y - 12 * k, 2.1 * k)
    return cv


def previews(d, B, P, M):
    os.makedirs(d, exist_ok=True); ims = []
    for n in B: ims += B[n]
    sheet(ims, 12, 4, (38, 46, 104), 10).convert('RGB').save(os.path.join(d, 'birds.png'))
    row = []
    for n in P: t, b = P[n]; im = Image.new('RGBA', (52, 380)); im.paste(t.crop((0, 438, 52, 568)), (0, 0)); im.paste(b.crop((0, 0, 52, 190)), (0, 190)); row.append(im)
    sheet(row, 12, 3, (64, 74, 140), 16).convert('RGB').save(os.path.join(d, 'pipes.png'))
    cast = dict(aurora=('snowy', 2), coral=('puffin', 0), neon=('robo', 2), mesa=('phoenix', 2), cloud=('crane', 2), space=('galaxy', 0)); c = Image.new('RGB', (3 * 450 - 20, 2 * 952 - 20), (24, 20, 50))
    for k, n in enumerate(M):
        im = scene(M[n], P[n], B[cast[n][0]][cast[n][1]], 430, 932, 150 + k * 60, ((.44, .36 + .05 * (k % 3)), (.86, .5 - .06 * (k % 2))), .23, .36 + .05 * (k % 3)); im.convert('RGB').save(os.path.join(d, 'map-%s.png' % n)); c.paste(im.convert('RGB'), ((k % 3) * 450, (k // 3) * 952))
    c.save(os.path.join(d, 'maps.png'))


if __name__ == '__main__': main(sys.argv[1] if len(sys.argv) > 1 else None)
