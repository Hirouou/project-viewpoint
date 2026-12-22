"""Procedural, tileable 256px surface textures for FORNALHA (no third-party art).

RGB = colour variation around mid grey (tinted by vertex colour in the shader)
A   = height, used by the shader for bump and wear.
Run: python3 tools/gen_textures.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 256
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex")
rng = np.random.default_rng(11)
yy, xx = np.mgrid[0:N, 0:N]


def fbm(beta=1.8, sx=1.0, sy=1.0, lo=1.0, hi=999):
    """Tileable spectral noise in 0..1. sx/sy > 1 stretch along that axis."""
    f = np.fft.fft2(rng.standard_normal((N, N)))
    fy = np.fft.fftfreq(N)[:, None] * N * sy
    fx = np.fft.fftfreq(N)[None, :] * N * sx
    r = np.sqrt(fx**2 + fy**2)
    a = np.where((r >= lo) & (r <= hi), 1 / np.maximum(r, 1) ** (beta / 1.0), 0)
    x = np.real(np.fft.ifft2(f * a))
    ranks = x.argsort(axis=None).argsort().reshape(N, N) / (N * N - 1.0)
    return ranks


def worley(n):
    p = rng.random((n, 2)) * N
    d = np.full((2, N, N), 1e9)
    for q in p:
        dx = np.abs(xx - q[0]); dx = np.minimum(dx, N - dx)
        dy = np.abs(yy - q[1]); dy = np.minimum(dy, N - dy)
        e = np.hypot(dx, dy)
        d[1] = np.where(e < d[0], d[0], np.minimum(d[1], e))
        d[0] = np.minimum(d[0], e)
    return d[0], d[1]


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lines(n, lmin, lmax, ang=None, spread=3.2, w=1, blur=0.0):
    im = Image.new("L", (N * 3, N * 3), 0)
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = rng.random(2) * N
        a = rng.random() * 6.28 if ang is None else ang + rng.normal() * spread
        l = rng.uniform(lmin, lmax)
        v = int(rng.uniform(70, 255))
        for ox in (0, N, 2 * N):
            for oy in (0, N, 2 * N):
                d.line([x + ox, y + oy, x + ox + np.cos(a) * l, y + oy + np.sin(a) * l], fill=v, width=w)
    if blur:
        im = im.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(im, float)[N:2 * N, N:2 * N] / 255


def mix(a, b, t):
    a = np.asarray(a, float); b = np.asarray(b, float)
    if a.ndim == 1: a = np.broadcast_to(a, (N, N, 3))
    if b.ndim == 1: b = np.broadcast_to(b, (N, N, 3))
    return a + (b - a) * np.asarray(t)[..., None]


def save(name, rgb, h, mean=0.5):
    rgb = np.clip(rgb, 0, 1.4)
    rgb = rgb / rgb.mean(axis=(0, 1)) .mean() * mean
    h = np.clip(h, 0, 1) * 0.8 + 0.2
    a = np.dstack([np.clip(rgb, 0, 1), h])
    Image.fromarray((a * 255).astype("uint8"), "RGBA").save(os.path.join(OUT, name + ".png"))


def streaks(p=0.5):
    s = fbm(1.5, sx=1.0, sy=9.0)
    return ss(p, 1.0, s)


def rust():
    n, m, f = fbm(1.6), fbm(1.2, lo=5), fbm(0.5, lo=30)
    c = mix([.30, .22, .18], [.72, .42, .24], ss(.35, .8, n))
    c = mix(c, [.95, .58, .30], ss(.78, .97, m) * .8)
    c = mix(c, [.10, .08, .07], ss(.70, .92, fbm(1.4, lo=3)) * .85)
    c *= (.72 + .56 * f)[..., None]
    sc = lines(50, 8, 50)
    c = mix(c, [.95, .80, .66], sc * .35)
    c *= (1 - .45 * streaks(.6))[..., None]
    save("00_rust", c, .5 * n + .3 * m + .3 * f - .3 * sc)


def paint():
    n, f = fbm(1.5, lo=2), fbm(.6, lo=25)
    chip = ss(.80, .83, n * .75 + .25 * f + .06 * fbm(1, lo=12))
    rim = np.clip(ss(.755, .80, n * .75 + .25 * f) - chip, 0, 1)
    c = mix([.62, .62, .60], [.50, .50, .47], fbm(1.8))
    c *= (.88 + .24 * f)[..., None]
    c = mix(c, [.30, .22, .16], streaks(.55) * .75)
    c = mix(c, [.85, .82, .75], rim * .5)
    c = mix(c, mix([.13, .10, .08], [.52, .27, .13], fbm(1.0, lo=6)), chip)
    c = mix(c, [.16, .13, .11], ss(.6, 1, fbm(1.6)) * .55)
    save("01_paint", c, .75 - .6 * chip + .1 * f)


def iron():
    n, f = fbm(1.5), fbm(.5, lo=30)
    c = mix([.30, .30, .31], [.52, .49, .46], n)
    c *= (.78 + .44 * f)[..., None]
    c = mix(c, [.55, .33, .20], ss(.72, .95, fbm(1.3, lo=3)) * .7)
    a, b = lines(150, 5, 45), lines(60, 30, 130, ang=.35, spread=.25)
    c = mix(c, [1.1, 1.05, .98], np.clip(a * .5 + b * .35, 0, 1))
    c = mix(c, [.08, .07, .06], ss(.66, .95, fbm(1.7, sy=2)) * .8)
    save("02_iron", c, .5 + .25 * f - .4 * a - .2 * b)


def brass():
    n = fbm(1.4)
    c = mix([.62, .52, .36], [.42, .30, .18], n)
    c = mix(c, [.16, .13, .09], ss(.6, .9, fbm(1.5, lo=2)) * .85)
    c = mix(c, [.28, .42, .34], ss(.88, .98, fbm(1.2, lo=5)) * .6)
    s = lines(130, 5, 40)
    c = mix(c, [1.25, 1.1, .78], s * .55)
    save("03_brass", c * (.85 + .3 * fbm(.5, lo=30))[..., None], .5 - .3 * s + .2 * n)


def concrete():
    n, f = fbm(1.7), fbm(.4, lo=30)
    c = mix([.44, .44, .44], [.62, .61, .58], n) * (.82 + .36 * f)[..., None]
    c = mix(c, [.18, .17, .16], streaks(.45) * .75)
    d1, d2 = worley(16)
    cr = (1 - ss(0, 1.6, d2 - d1)) * ss(.45, .6, fbm(1.6))
    c = mix(c, [.08, .08, .08], cr * .85)
    pit = ss(.93, .98, fbm(.8, lo=14))
    c = mix(c, [.2, .19, .18], pit * .7)
    save("04_concrete", c, .6 + .2 * f - .5 * cr - .3 * pit)


def snow():
    n = fbm(1.9)
    c = mix([.60, .62, .66], [.92, .94, .98], ss(.15, .75, n))
    c = mix(c, [.24, .20, .17], ss(.80, .97, fbm(1.3, lo=3)) * .75)
    c *= (.92 + .16 * fbm(.4, lo=30))[..., None]
    c = mix(c, [.15, .13, .11], ss(.985, .995, fbm(.4, lo=20)) * .8)
    save("05_snow", c, n * .8 + .2 * fbm(.8, lo=8), .62)


def wood():
    w = fbm(1.3, sx=8, sy=.6) if False else fbm(1.3, sx=8.0, sy=1.0).T
    g = .5 + .5 * np.sin((yy / N * 6.283 * 9) + 5 * fbm(1.8, sx=5))
    c = mix([.30, .22, .15], [.66, .50, .34], .6 * w + .4 * g)
    c = mix(c, [.08, .05, .04], ss(.8, .95, fbm(1.0, sx=9)) * .8)
    c = mix(c, [.12, .09, .07], ss(.6, .95, fbm(1.7)) * .6)
    save("06_wood", c, .3 + .6 * w)


def flesh():
    n = fbm(1.6)
    c = mix([.74, .60, .54], [.55, .34, .31], n)
    c = mix(c, [.42, .30, .38], ss(.65, .9, fbm(1.7)) * .7)
    d1, d2 = worley(26)
    v = (1 - ss(0, 3.2, d2 - d1)) * ss(.35, .7, fbm(1.5))
    c = mix(c, [.30, .08, .10], v * .75)
    c = mix(c, [.30, .02, .02], ss(.80, .93, fbm(1.5, lo=2)) * .9)
    c = mix(c, [.9, .8, .66], ss(.9, .98, fbm(.9, lo=9)) * .5)
    save("07_flesh", c * (.85 + .3 * fbm(.5, lo=25))[..., None], .5 + .4 * v + .2 * n)


def cloth():
    w = .5 + .25 * np.sin(xx * 6.283 / 4) + .25 * np.sin(yy * 6.283 / 4)
    n = fbm(1.8)
    c = mix([.42, .41, .39], [.64, .62, .58], n) * (.75 + .5 * w)[..., None]
    fold = ss(.55, .95, fbm(1.7, sx=3))
    c = mix(c, [.14, .12, .11], fold * .7)
    c = mix(c, [.18, .13, .09], ss(.75, .95, fbm(1.6)) * .7)
    save("08_cloth", c, .4 * w + .5 * (1 - fold))


def leather():
    d1, d2 = worley(150)
    cr = 1 - ss(0, 3, d2 - d1)
    n = fbm(1.6)
    c = mix([.32, .25, .20], [.62, .48, .38], n)
    c = mix(c, [.09, .07, .06], cr * .65)
    c = mix(c, [.95, .78, .60], ss(.82, .97, fbm(1.2, lo=5)) * .4)
    save("09_leather", c, .7 - .5 * cr)


def coal():
    d1, d2 = worley(70)
    n = fbm(.8, lo=8)
    c = mix([.18, .18, .20], [.75, .74, .78], ss(4, 16, d1) * n)
    c = mix(c, [.04, .04, .04], 1 - ss(0, 3, d2 - d1))
    save("10_coal", c, 1 - d1 / d1.max(), .4)


def brick():
    row = yy // 16
    x = (xx + (row % 2) * 16) % 32
    m = np.maximum(1 - ss(0, 2.2, np.minimum(x, 32 - x)), 1 - ss(0, 2.2, np.minimum(yy % 16, 16 - yy % 16)))
    idv = np.random.default_rng(3).random((17, 9))[row, ((xx + (row % 2) * 16) // 32) % 8]
    c = mix([.38, .22, .18], [.62, .38, .30], idv)
    pl = ss(.52, .56, fbm(1.6, lo=2))
    c = mix(c, [.28, .26, .25], m)
    c = mix(c, mix([.56, .55, .52], [.66, .63, .56], fbm(1.2)), pl)
    c = mix(c, [.16, .14, .13], streaks(.5) * .7)
    save("11_brick", c * (.8 + .4 * fbm(.5, lo=25))[..., None], .5 - .4 * m * (1 - pl) + .4 * pl)


def whitewash():
    n, f = fbm(1.4, lo=2), fbm(.6, lo=25)
    v = n * .7 + .2 * f + .15 * fbm(1.2, sy=5)
    chip = ss(.68, .72, v)
    c = mix([.80, .81, .82], [.62, .61, .59], fbm(1.6)) * (.9 + .2 * f)[..., None]
    c = mix(c, [.46, .27, .15], streaks(.62) * .95)
    under = mix([.12, .10, .09], [.42, .22, .12], fbm(1.0, lo=5))
    c = mix(c, [.5, .33, .2], np.clip(ss(.62, .70, v) - chip, 0, 1) * .8)
    c = mix(c, under, chip)
    c = mix(c, [.2, .17, .15], ss(.75, 1, fbm(1.6)) * .6)
    save("12_whitewash", c, .8 - .6 * chip)


def fur():
    a = lines(2600, 8, 20, ang=1.45, spread=.35)
    b = lines(1800, 6, 18, ang=1.6, spread=.5)
    c = mix([.14, .11, .09], [.80, .66, .50], np.clip(.65 * a + .35 * b * fbm(1.5), 0, 1))
    c *= (.65 + .7 * fbm(1.6, lo=2))[..., None]
    save("13_fur", c, a)


def skin():
    n = fbm(1.6)
    c = mix([.62, .48, .42], [.72, .57, .48], n)
    c = mix(c, [.66, .36, .30], ss(.65, .95, fbm(1.7)) * .5)
    c = mix(c, [.32, .24, .20], ss(.7, .97, fbm(1.4, lo=3)) * .45)
    c *= (.92 + .16 * fbm(.4, lo=35))[..., None]
    save("14_skin", c, .5 + .2 * fbm(.8, lo=12))


def road():
    n = fbm(1.5)
    c = mix([.20, .18, .17], [.42, .39, .37], n)
    c = mix(c, [.80, .82, .87], ss(.50, .72, fbm(1.6, lo=2)) * .85)
    c *= (.78 + .44 * fbm(.5, lo=25))[..., None]
    c = mix(c, [.07, .06, .06], ss(.8, .95, fbm(1.3, lo=4)) * .7)
    save("15_road", c, n)


def sprites():
    """Soft particles: smoke puff, spark, dust mote."""
    y, x = np.mgrid[0:64, 0:64] / 31.5 - 1
    r = np.hypot(x, y)
    n = fbm(1.7, lo=2)[:64, :64]
    puff = np.clip((1 - ss(.25, 1.0, r + (n - .5) * .7)), 0, 1)
    v = np.clip(.65 + .5 * (n - .5) - .25 * y, 0, 1)
    a = np.dstack([v, v, v, puff])
    Image.fromarray((a * 255).astype("uint8"), "RGBA").save(os.path.join(OUT, "puff.png"))
    g = np.clip(1 - r, 0, 1) ** 2.2
    a = np.dstack([np.ones_like(g)] * 3 + [g])
    Image.fromarray((a * 255).astype("uint8"), "RGBA").save(os.path.join(OUT, "halo.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for fn in (rust, paint, iron, brass, concrete, snow, wood, flesh, cloth, leather, coal, brick, whitewash, fur, skin, road, sprites):
        fn()
    names = sorted(f for f in os.listdir(OUT) if f[:2].isdigit() and f.endswith(".png"))
    print(len(names), "textures")
