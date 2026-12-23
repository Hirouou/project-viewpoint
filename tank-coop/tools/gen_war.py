"""Sounds of the wider war, from real recordings (all CC0, opengameart.org):
"War on Water: SNDFX" (planes, screams), "grunts of male death and pain",
"Muffled Distant Explosion", "Explosion somewhere far", "Chunky Explosion",
and the firearm library used by gen_guns.py.
Usage: python gen_war.py <folder with lib/ bangs/ misc/ war/>
"""
import sys
import gen_guns as G
import numpy as np
from gen_guns import SR, load, filt, shots, one, slow, mix, fade, room, wet, master, save, LIB, rng


def pieces(x, gap=.18, floor=.06, least=.3):
    """Cut a take into its separate cries."""
    m = np.abs(x).max(1); w = int(.02 * SR); e = np.array([m[i:i + w].max() for i in range(0, len(m) - w, w)]); on = e > floor * e.max()
    out = []; a = None; quiet = 0
    for i, o in enumerate(on):
        if o:
            if a is None: a = i
            quiet = 0
        elif a is not None:
            quiet += 1
            if quiet * .02 > gap:
                if (i - quiet - a) * .02 > least: out.append(x[max(a * w - 200, 0):(i - quiet + 3) * w])
                a = None
    return [y / np.abs(y).max() for y in out]


def seamless(x, over):
    n = int(over * SR); f = np.linspace(0, 1, n)[:, None]
    y = x[n:].copy(); y[-n:] = y[-n:] * np.sqrt(1 - f) + x[:n] * np.sqrt(f)
    return y


hill = room(3.2, 1.7, 50, 1100)
field = room(1.4, 4.0, 120, 2400)
# men hit in the open: shouted, not whispered; the loudest cries of the take
cries = sorted(pieces(load("war/death.wav")), key=lambda y: -np.sqrt((y ** 2).mean()) * min(len(y) / SR, 1.0))
print(len(cries), "cries", [round(len(c) / SR, 2) for c in cries[:10]])
for i in range(3): cries.insert(i * 2, load("war/z/Pirates/scream%d.ogg" % (i + 1)))
for i, c in enumerate(cries[:8]):
    c = c[:int(1.6 * SR)]; x = mix(len(c) / SR + .5, (c / np.abs(c).max(), 1, 0))
    save("man_%d" % (i + 1), master(wet(x, field, .22), 1.7), True)
# planes: overhead pass, and the same engine screaming down
p1, p2 = load("war/z/Airplanes/airplane1.ogg"), load("war/z/Airplanes/airplane3.ogg")
print("plane levels", [round(float(np.abs(p1[i * SR:(i + 1) * SR]).max()), 2) for i in range(13)])
for i, p in enumerate((p1, p2)):
    k = int(np.argmax(np.convolve((p ** 2).sum(1), np.ones(SR), "same"))); a = max(k - int(3.5 * SR), 0); y = p[a:a + 7 * SR]
    e = np.interp(np.arange(len(y)) / SR, [0, 2.5, len(y) / SR - 2, len(y) / SR], [0, 1, 1, 0])[:, None]
    save("plane_%d" % (i + 1), master(y * e, 1.8), True)
k = int(np.argmax(np.convolve((p2 ** 2).sum(1), np.ones(SR), "same"))); src = p2[max(k - 2 * SR, 0):k + 3 * SR]
src = np.concatenate([src, src[::-1]])
n = int(5.0 * SR); t = np.arange(n) / SR; rate = np.interp(t, [0, 3.8, 5.0], [1.0, 1.9, 2.15]); pos = np.cumsum(rate); pos = pos % (len(src) - 2)
dive = np.stack([np.interp(pos, np.arange(len(src)), src[:, c]) for c in (0, 1)], 1); dive /= np.abs(dive).max()
siren = np.sin(2 * np.pi * np.cumsum(np.interp(t, [0, 4, 5], [380, 760, 700])) / SR) * (.7 + .3 * np.sin(2 * np.pi * 37 * t))
x = dive * np.interp(t, [0, 1, 4.6, 5], [.4, .8, 1, .7])[:, None] + filt(np.stack([siren, siren], 1), 1800, "low") * np.interp(t, [0, 1.5, 4.5, 5], [0, .06, .22, .1])[:, None]
save("dive", master(wet(x, field, .2), 1.7), True)
# incoming shell: torn air, falling pitch
for i in range(3):
    n = int((1.15 + i * .1) * SR); t = np.arange(n) / n; w = rng.normal(size=n)
    f = np.interp(t, [0, 1], [2300 - i * 250, 750 - i * 60]); ph = 2 * np.pi * np.cumsum(f * (1 + .004 * filt(rng.normal(size=(n, 1)), 30, "low")[:, 0] * 20)) / SR
    y = (np.sin(ph) * .35 + filt(w[:, None], [500, 3200], "band")[:, 0] * .9) * (t ** 1.7)
    save("whistle_%d" % (i + 1), master(np.stack([y, y], 1), 1.5), True)
# blasts beyond the ridge
b1, b2, b3 = one("war/far1.wav", 4.5), one("war/far2.mp3", 2.9), one("war/chunky.mp3", 4.5)
for i, y in enumerate((b1, slow(b2, .8), slow(b3, .7))):
    y = filt(y, [900, 1100, 650][i], "low"); save("far_%d" % (i + 1), master(wet(fade(y, .5, 1.4), hill, .5), 1.8, snap=.35), True)
# the front, heard from here: twenty-four seconds of other people's battle
ak, mos, spr = (shots(LIB + f, 1.2) for f in ("AK-47/C_28P.wav", "Mosin Nagant/M_21P.wav", "1917/B_24P.wav"))
D = 27; bed = np.zeros((D * SR, 2))
def put(y, at, g, pan):
    i = int(at * SR); m = min(len(y), len(bed) - i)
    if m > 0: bed[i:i + m] += y[:m] * g * np.array([[1 - pan, pan]])
for b in range(26):
    at, g, pan, r = rng.uniform(0, D - 1.5), rng.uniform(.12, .5), rng.uniform(.15, .85), rng.uniform(7, 12); s = ak[rng.integers(len(ak))]
    for q in range(rng.integers(4, 14)): put(slow(s, rng.uniform(.93, .97)), at + q / r, g, pan)
for b in range(70): put((mos + spr)[rng.integers(len(mos) + len(spr))], rng.uniform(0, D - 1), rng.uniform(.1, .45), rng.uniform(.1, .9))
bed = filt(bed, 1500, "low")
for b in range(20): put(slow((b1, b2, b3)[b % 3], rng.uniform(.7, 1.1)), rng.uniform(0, D - 3), rng.uniform(.4, 1.3), rng.uniform(.2, .8))
bed = seamless(wet(bed, hill, .9), 3.0); bed = np.tanh(bed / np.abs(bed).max() * 2.2)
x = bed * .8; import wave, os
w = wave.open(os.path.join(G.OUT, "front.wav"), "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(22050)
from scipy.signal import resample_poly
w.writeframes((np.clip(resample_poly(x.mean(1), 1, 2), -1, 1) * 32767).astype("<i2").tobytes()); w.close(); print("front", len(x) / SR)
