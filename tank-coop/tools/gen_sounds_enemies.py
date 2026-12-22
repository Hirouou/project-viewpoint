"""Extra synthesized sounds: machine gun, bell giant, creature calls."""
from gen_sounds import *


def mg():
    n = int(SR * 0.22)
    x = noise(0.22) * env(n, 0.001, 0.07, 5)
    return np.tanh(lowpass(x, 5200) * 3 + np.sin(2 * np.pi * 95 * t(0.22)) * env(n, 0.001, 0.09, 5) * 1.6)


def mg_belt():
    x = np.zeros(int(SR * 0.9))
    for at, f in [(0, 700), (0.16, 520), (0.27, 540), (0.38, 530), (0.62, 380)]:
        s = metal(0.2, [f, f * 2.3, f * 3.9], 22) + noise(0.2) * env(int(SR * 0.2), 0.001, 0.04) * 0.5
        i = int(at * SR)
        x[i:i + len(s)] += s
    return x


def toll():
    d = 5.0
    x = metal(d, [52, 104.5, 124, 156, 208, 262, 311, 419, 540], 0.75, [1.0, 0.9, 0.55, 0.45, 0.6, 0.3, 0.25, 0.16, 0.1])
    beat = 1 + 0.25 * np.sin(2 * np.pi * 3.1 * t(d))
    hit = lowpass(noise(d), 900) * env(len(x), 0.001, 0.12) * 5
    return np.tanh((x * beat + hit) * 0.7)


def beam():
    d = 1.7
    tt = t(d)
    x = sum(np.sign(np.sin(2 * np.pi * f * tt)) * 0.3 for f in (61, 91.7, 184.3))
    x = lowpass(x, 700 + 2200 * tt / d) + bandpass(noise(d), 900, 5000) * 0.8
    return np.tanh(x * 1.6) * np.minimum(tt / 0.04, 1) * np.minimum((d - tt) / 0.25, 1)


def stomp():
    d = 1.1
    n = int(SR * d)
    tt = t(d)
    return np.tanh(np.sin(2 * np.pi * (34 * tt + 4 * (1 - np.exp(-tt * 14)))) * env(n, 0.002, 0.5) * 2 + lowpass(noise(d), 420) * env(n, 0.002, 0.25) * 3 + metal(d, [87, 143, 231], 5) * 0.25)


def howl():
    d = 2.6
    tt = t(d)
    f = 210 + 190 * np.sin(np.pi * np.minimum(tt / d * 1.15, 1)) + 7 * np.sin(2 * np.pi * 6.3 * tt)
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) + 0.5 * np.sin(2.01 * ph) + 0.3 * np.sin(2.98 * ph) + bandpass(noise(d), 500, 2500) * 0.35
    return np.tanh(x * 1.3) * np.sin(np.pi * tt / d) ** 0.6


def chitter():
    x = np.zeros(int(SR * 0.7))
    for i in range(9):
        n = int(SR * 0.05)
        s = bandpass(noise(0.05), 800, 3400) * env(n, 0.002, 0.03) + np.sin(2 * np.pi * rng.uniform(300, 700) * t(0.05)) * env(n, 0.002, 0.03)
        p = int((i * 0.065 + rng.uniform(0, 0.02)) * SR)
        x[p:p + n] += s
    return x


if __name__ == "__main__":
    for f in (mg, mg_belt, toll, beam, stomp, howl, chitter):
        save(f.__name__, f())
