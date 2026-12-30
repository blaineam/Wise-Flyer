"""Drawing helpers for Wise Flyer's look packs. Everything is drawn as vectors, then
reduced to "art pixels" (1 art pixel = 1 point) so new art sits beside the original owl."""
import math, os, random
import numpy as np
import skia
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(REPO, 'WiseFlyer', 'src', 'Shop', 'Looks.xcassets')


def rgb(h, a=1.0):
    h = h.lstrip('#')
    return skia.Color4f(int(h[0:2], 16) / 255, int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, a)


def mix(a, b, t):
    a, b = a.lstrip('#'), b.lstrip('#')
    return '#' + ''.join('%02x' % round(int(a[i:i + 2], 16) * (1 - t) + int(b[i:i + 2], 16) * t) for i in (0, 2, 4))


def paint(c, a=1.0, stroke=None, blur=0, mode=None, cap=True):
    p = skia.Paint(AntiAlias=True)
    p.setColor4f(rgb(c, a) if isinstance(c, str) else c)
    if stroke:
        p.setStyle(skia.Paint.kStroke_Style); p.setStrokeWidth(stroke)
        p.setStrokeJoin(skia.Paint.kRound_Join)
        if cap: p.setStrokeCap(skia.Paint.kRound_Cap)
    if blur: p.setMaskFilter(skia.MaskFilter.MakeBlur(skia.kNormal_BlurStyle, blur))
    if mode: p.setBlendMode(mode)
    return p


def linear(x0, y0, x1, y1, stops, a=1.0, mode=None):
    """stops: [(position, '#hex' or ('#hex', alpha))]"""
    cols = [rgb(*(s[1] if isinstance(s[1], tuple) else (s[1], a))).toColor() for s in stops]
    p = skia.Paint(AntiAlias=True, Dither=True)
    p.setShader(skia.GradientShader.MakeLinear([(x0, y0), (x1, y1)], cols, [s[0] for s in stops]))
    if mode: p.setBlendMode(mode)
    return p


def radial(cx, cy, r, stops, mode=None):
    cols = [rgb(*(s[1] if isinstance(s[1], tuple) else (s[1], 1.0))).toColor() for s in stops]
    p = skia.Paint(AntiAlias=True, Dither=True)
    p.setShader(skia.GradientShader.MakeRadial((cx, cy), r, cols, [s[0] for s in stops]))
    if mode: p.setBlendMode(mode)
    return p


def poly(pts, close=True):
    p = skia.Path(); p.moveTo(*pts[0])
    for q in pts[1:]: p.lineTo(*q)
    if close: p.close()
    return p


def smooth(pts, close=False):
    """Catmull-Rom through the points."""
    p = skia.Path(); p.moveTo(*pts[0]); n = len(pts)
    rng = range(n) if close else range(n - 1)
    g = (lambda i: pts[i % n]) if close else (lambda i: pts[max(0, min(n - 1, i))])
    for i in rng:
        a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2)
        p.cubicTo(b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6,
                  c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, c[0], c[1])
    if close: p.close()
    return p


def render(w, h, draw, ss=6, sharpen=0.0):
    """Runs draw(canvas) in art-pixel units at ss times the size and reduces it."""
    s = skia.Surface(int(w * ss), int(h * ss)); c = s.getCanvas()
    c.clear(skia.ColorTRANSPARENT); c.scale(ss, ss); draw(c)
    a = s.toarray(colorType=skia.kRGBA_8888_ColorType, alphaType=skia.kPremul_AlphaType).astype(np.float32)
    a = a.reshape(h, ss, w, ss, 4).mean(axis=(1, 3))
    al = a[..., 3:4]
    col = np.where(al > 0, a[..., :3] * 255 / np.maximum(al, 1e-3), 0)
    if sharpen:
        im = np.dstack([a[..., :3], al])
        k = (np.roll(im, 1, 0) + np.roll(im, -1, 0) + np.roll(im, 1, 1) + np.roll(im, -1, 1)) / 4
        sh = im + sharpen * (im - k)
        al2 = np.clip(sh[..., 3:4], 0, 255)
        col = np.where(al2 > 0, np.clip(sh[..., :3], 0, None) * 255 / np.maximum(al2, 1e-3), 0); al = al2
    return Image.fromarray(np.clip(np.dstack([col, al]), 0, 255).round().astype(np.uint8), 'RGBA')


def crisp(im, lo=90, hi=165):
    """Tightens the soft edge a reduction leaves, for a cleaner pixel outline."""
    a = np.array(im).astype(np.float32); al = a[..., 3]
    a[..., 3] = np.clip((al - lo) / (hi - lo), 0, 1) * 255
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


def save(im, name, folder='', small=True):
    d = os.path.join(OUT, folder, name + '.imageset'); os.makedirs(d, exist_ok=True)
    f = os.path.join(d, name + '.png')
    if im.getchannel('A').getextrema()[0] == 255: im.convert('RGB').save(f, optimize=True)  # skies and cards keep every color
    elif small and im.mode == 'RGBA' and im.width * im.height > 20000:
        q = im.quantize(colors=256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
        q.save(f, optimize=True)
    else: im.save(f, optimize=True)
    open(os.path.join(d, 'Contents.json'), 'w').write(
        '{\n  "images" : [\n    {\n      "filename" : "%s.png",\n      "idiom" : "universal",\n      "scale" : "1x"\n    }\n  ],\n'
        '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n' % name)


def sheet(ims, cols, scale, bg=(40, 44, 80), pad=8):
    w = max(i.width for i in ims) * scale + pad; h = max(i.height for i in ims) * scale + pad
    rows = (len(ims) + cols - 1) // cols
    c = Image.new('RGBA', (cols * w + pad, rows * h + pad), bg + (255,))
    for k, i in enumerate(ims):
        j = i.resize((int(i.width * scale), int(i.height * scale)), 0)
        c.paste(j, (pad + (k % cols) * w, pad + (k // cols) * h), j)
    return c
