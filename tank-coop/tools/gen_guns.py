"""Guns and blasts, cut and layered from real recordings (all CC0).

Sources, from opengameart.org:
  lib/    "The Free Firearm Sound Library" (Prepared SFX Library)
  bangs/  "25 CC0 bang / firework SFX" by rubberduck
  misc/   "Cannon fire", and "Black Powder" from "Gunshots" by kurt
Usage: python gen_guns.py <folder with lib/ bangs/ misc/>
"""
import os, sys, subprocess, wave
import numpy as np
from scipy.signal import butter, sosfilt, resample, fftconvolve
SR = 44100
SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
LIB = "lib/Prepared SFX Library/"
rng = np.random.default_rng(11)


def load(f):
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(SRC, f), "-ac", "2", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True)
    x = np.frombuffer(r.stdout, np.float32).reshape(-1, 2).astype(float)
    return filt(x, 38, "high", 4)  # wind and handling rumble


def filt(x, f, kind, o=2):
    return sosfilt(butter(o, f, kind, fs=SR, output="sos"), x, axis=0)


def shots(f, dur):
    """Every single report in a recording, each starting 2 ms before its crack."""
    x = load(f); h = 220
    m = np.abs(x).max(1); e = np.array([m[i:i + h].max() for i in range(0, len(m) - h, h)])
    out = []; last = -99999
    for i in np.where(e > .35 * e.max())[0]:
        if i - last > 200:  # a second apart
            a = max(i * h - h, 0); seg = m[a:a + 3 * h]
            a += int(np.argmax(seg > .15 * seg.max())) - 88
            y = x[max(a, 0):max(a, 0) + int(dur * SR)].copy()
            if len(y) > .5 * dur * SR:
                out.append(y / np.abs(y).max())
        last = i
    return out


def one(f, dur):
    x = load(f); m = np.abs(x).max(1); a = max(int(np.argmax(m > .12 * m.max())) - 60, 0)
    y = x[a:a + int(dur * SR)]
    return y / np.abs(y).max()


def slow(x, r):
    """Tape speed: lower than 1 is bigger and longer."""
    y = resample(x, int(len(x) / r), axis=0)
    return y / np.abs(y).max()


def mix(dur, *layers):
    out = np.zeros((int(dur * SR), 2))
    for x, g, at in layers:
        i = int(at * SR); n = min(len(x), len(out) - i); out[i:i + n] += x[:n] * g
    return out


def fade(x, hold, k=1.6):
    """Leave the crack alone, then bring the tail down smoothly to nothing."""
    n = len(x); h = int(hold * SR); e = np.ones(n); e[h:] = np.linspace(1, 0, n - h) ** k
    return x * e[:, None]


def room(d, decay, lo, hi):
    n = int(d * SR); ir = filt(rng.normal(size=(n, 2)) * np.exp(-np.arange(n) / SR * decay)[:, None], [lo, hi], "band")
    ir[:int(.012 * SR)] *= .3
    return ir / np.sqrt((ir ** 2).sum(0))


def wet(x, ir, g):
    y = np.stack([fftconvolve(x[:, c], ir[:, c])[:len(x)] for c in (0, 1)], 1)
    return x + y * g


def master(x, drive, peak=.97, snap=1.1):
    x = filt(x, 34, "high") + snap * filt(x, 1500, "high", 1)  # presence, for small speakers
    x = x / np.abs(x).max()
    x = np.tanh(x * drive); return x / np.abs(x).max() * peak


def save(name, x, mono=False):
    x = np.clip(x, -1, 1)
    x[-400:] *= np.linspace(1, 0, 400)[:, None]
    if mono: x = x.mean(1, keepdims=True); x = x / np.abs(x).max() * .97
    w = wave.open(os.path.join(OUT, name + ".wav"), "wb"); w.setnchannels(x.shape[1]); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((x * 32767).astype("<i2").tobytes()); w.close()
    print(name, round(len(x) / SR, 2), "s")


if __name__ == "__main__":
    ak, mosin, spring, sks = (shots(LIB + f, 1.4) for f in ("AK-47/C_28P.wav", "Mosin Nagant/M_21P.wav", "1917/B_24P.wav", "SKS/U_14P.wav"))
    street = shots(LIB + "Mosin Nagant/M_26P.wav", 2.4)
    print(len(ak), len(mosin), len(spring), len(sks), len(street))
    steel = room(.35, 16, 180, 3500)   # armour box
    town = room(2.6, 2.3, 60, 2600)    # empty streets
    # heavy gun on the cannon: a full-power rifle for weight, an assault rifle for the snap
    for i in range(5):
        a, b, c = mosin[i % len(mosin)], ak[(i * 3 + 1) % len(ak)], spring[i % len(spring)]
        r = 1 + .012 * (i - 2)
        x = mix(.75, (slow(a, .84 * r), 1.0, 0), (b, .55, 0), (filt(slow(c, .5), 260, "low"), .9, .001))
        x = wet(fade(x, .05, 2.4), steel, .22)
        save("mg_%d" % (i + 1), master(x, 2.6))
    # bow gun: lighter, quicker, boxed in by the plate beside her
    for i in range(5):
        a, b = ak[i % len(ak)], sks[(i + 1) % len(sks)]
        r = 1 + .014 * (i - 2)
        x = mix(.55, (slow(a, .95 * r), 1.0, 0), (slow(b, .9), .5, 0))
        x = wet(fade(x, .04, 2.6), steel, .40)
        save("bow_%d" % (i + 1), master(x, 2.4))
    # captain's carbine in the open street
    for i in range(3):
        x = mix(1.5, (spring[i % len(spring)], 1.0, 0), (street[i % len(street)], .5, .004))
        save("carbine_%d" % (i + 1), master(wet(fade(x, .12, 2), town, .10), 2.0))
    # cannon: slowed rifles for the crack, black powder and a real cannon for the body
    can, bp = one("misc/cannon_fire.ogg", 3.5), one("misc/black_powder.wav", 3.5)
    c1, c4, b3 = one("bangs/cannon_01.ogg", 1.2), one("bangs/cannon_04.ogg", .9), one("bangs/bang_03.ogg", 1.0)
    for i in range(2):
        x = mix(4.2, (mosin[i], .55, 0), (slow(spring[i], .42), 1.0, 0), (slow(street[i], .5), .7, .006), (slow(bp, .55), .7, .004),
                (can, 1.1, 0), (slow(c1, .6), .55, .012), (slow(b3, .5), .6, .02))
        x = wet(fade(x, .35, 1.5), town, .55)
        save("cannon_%d" % (i + 1), master(x, 3.4))
    # shell bursts
    for i in range(3):
        k = ["bangs/cannon_02.ogg", "bangs/bang_06.ogg", "bangs/cannon_04.ogg"][i]
        x = mix(3.4, (slow(one(k, 1.6), .5), 1.0, 0), (slow(b3, .42), .9, .004), (can, .7, 0), (slow(bp, .45), .6, .01),
                (filt(one("bangs/fw_0%d.ogg" % (i + 3), 1.3), 900, "high"), .10, .25))
        x = wet(fade(x, .3, 1.5), town, .5)
        save("explosion_%d" % (i + 1), master(x, 3.2), True)
    # a shell on our own plate: blast, then the ring of the hull
    n = int(1.8 * SR); t = np.arange(n) / SR
    ring = sum(g * np.sin(2 * np.pi * f * t + f) * np.exp(-t * d) for f, g, d in ((97, 1, 3), (231, .7, 4), (388, .6, 5), (611, .4, 7), (977, .3, 9), (1410, .18, 12)))
    for i in range(2):
        x = mix(1.8, (slow(one("bangs/bang_0%d.ogg" % (i * 5 + 1), 1.0), .62), 1.0, 0), (slow(ak[i], .5), .7, 0), (np.stack([ring, ring], 1) / 2.4, .42, .003))
        save("hull_hit_%d" % (i + 1), master(wet(fade(x, .2, 1.6), steel, .5), 2.6))
