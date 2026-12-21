"""Procedural sound effects for FORNALHA.

Every sound in the game is synthesized here (no third-party samples).
Run:  python3 tools/gen_sounds.py   (writes audio/*.wav)
"""
import os
import wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(7)


def t(d):
    return np.arange(int(SR * d)) / SR


def noise(d):
    return rng.uniform(-1, 1, int(SR * d))


def lowpass(x, cutoff):
    """One-pole low-pass, cutoff may be scalar or array."""
    cutoff = np.broadcast_to(np.asarray(cutoff, dtype=float), x.shape)
    a = 1.0 - np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a[i] * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def env(n, a=0.005, d=0.3, curve=4.0):
    tt = np.arange(n) / SR
    e = np.minimum(tt / max(a, 1e-4), 1.0) * np.exp(-np.maximum(tt - a, 0) * curve / max(d, 1e-4))
    return e


def metal(d, freqs, decay=3.0, amp=None):
    tt = t(d)
    out = np.zeros_like(tt)
    amp = amp or [1.0] * len(freqs)
    for f, a in zip(freqs, amp):
        out += a * np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * np.exp(-tt * decay * (1 + f / 2000))
    return out


def norm(x, peak=0.9):
    m = np.max(np.abs(x)) or 1.0
    return x / m * peak


def loopify(x, fade=0.15):
    """Crossfade the tail into the head so the clip loops seamlessly."""
    n = int(SR * fade)
    head = x[:n].copy()
    tail = x[-n:].copy()
    w = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * w + tail * (1 - w)
    return x


def save(name, x, peak=0.9):
    os.makedirs(OUT, exist_ok=True)
    x = norm(np.asarray(x, dtype=float), peak)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print("wrote", name, round(len(x) / SR, 2), "s")


# ---------------------------------------------------------------- loops
def engine_loop():
    d = 2.4
    tt = t(d + 0.15)
    # steam chuffs: 4 per second, each a burst of band-limited noise
    x = np.zeros_like(tt)
    rate = 1 / 0.3
    for k in range(int((d + 0.15) * rate) + 1):
        s = int(k / rate * SR)
        n = int(0.22 * SR)
        if s >= len(x):
            break
        burst = bandpass(noise(0.22), 150, 1400) * env(n, 0.01, 0.12, 5)
        burst *= 0.8 + 0.4 * rng.random()
        x[s:s + n] += burst[: len(x) - s]
    rumble = lowpass(noise(d + 0.15), 70) * 6
    hum = 0.35 * np.sin(2 * np.pi * 38 * tt) + 0.2 * np.sin(2 * np.pi * 57 * tt)
    hum *= 0.7 + 0.3 * np.sin(2 * np.pi * rate * tt)
    return loopify(x * 0.9 + rumble + hum)


def track_loop():
    d = 1.6
    tt = t(d + 0.15)
    x = np.zeros_like(tt)
    step = 0.2
    for k in range(int((d + 0.15) / step) + 1):
        s = int(k * step * SR + rng.integers(0, 300))
        if s >= len(x):
            break
        c = metal(0.18, [420, 910, 1530, 2300], 18) + bandpass(noise(0.18), 800, 4000) * env(int(0.18 * SR), 0.001, 0.03, 6)
        x[s:s + len(c)] += c[: len(x) - s] * (0.7 + 0.5 * rng.random())
    squeal = bandpass(noise(d + 0.15), 1800, 2600) * 0.15
    grind = lowpass(noise(d + 0.15), 200) * 1.5
    return loopify(x + squeal + grind)


def wind_loop():
    d = 6.0
    n = noise(d + 0.4)
    sweep = 300 + 250 * np.sin(2 * np.pi * 0.17 * t(d + 0.4)) + 120 * np.sin(2 * np.pi * 0.41 * t(d + 0.4))
    x = lowpass(highpass(n, 120), sweep)
    howl = bandpass(noise(d + 0.4), 500, 700) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.09 * t(d + 0.4))) * 0.6
    return loopify(x + howl, 0.4)


def furnace_loop():
    d = 3.0
    base = lowpass(noise(d + 0.2), 260) * 2
    x = base.copy()
    for _ in range(70):
        s = rng.integers(0, len(x) - 800)
        c = highpass(noise(0.03), 1500) * env(int(0.03 * SR), 0.0005, 0.01, 6)
        x[s:s + len(c)] += c * rng.uniform(0.2, 0.9)
    roar = bandpass(noise(d + 0.2), 60, 180) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.7 * t(d + 0.2))) * 2
    return loopify(x + roar)


def hiss_loop():
    d = 2.0
    x = bandpass(noise(d + 0.2), 2500, 9000)
    x *= 0.85 + 0.15 * np.sin(2 * np.pi * 5.3 * t(d + 0.2))
    return loopify(x)


def alarm_loop():
    d = 1.2
    tt = t(d)
    f = 520 + 140 * (np.sin(2 * np.pi * (1 / d) * tt) > 0)
    ph = np.cumsum(2 * np.pi * f / SR)
    x = np.sign(np.sin(ph)) * 0.5 + np.sin(ph * 2) * 0.3
    return lowpass(x, 2500)


def drone_loop():
    """Low ambient dread under everything."""
    d = 8.0
    tt = t(d)
    x = (np.sin(2 * np.pi * 55 * tt) * 0.4 + np.sin(2 * np.pi * 55.7 * tt) * 0.4 + np.sin(2 * np.pi * 82.4 * tt) * 0.15)
    x *= 0.6 + 0.4 * np.sin(2 * np.pi * 0.125 * tt)
    x += lowpass(noise(d), 90) * 2
    return x


# -------------------------------------------------------------- one-shots
def cannon():
    d = 2.2
    tt = t(d)
    crack = highpass(noise(d), 300) * env(len(tt), 0.0005, 0.06, 5)
    boom = lowpass(noise(d), 160) * env(len(tt), 0.002, 0.9, 3.2) * 9
    thump = np.sin(2 * np.pi * (48 + 60 * np.exp(-tt * 18)) * tt) * env(len(tt), 0.001, 0.5, 4) * 1.4
    ring = metal(d, [180, 337, 512, 790], 2.5) * 0.25
    return crack * 1.2 + boom + thump + ring


def explosion():
    d = 2.6
    tt = t(d)
    boom = lowpass(noise(d), 110 + 400 * np.exp(-tt * 6)) * env(len(tt), 0.004, 1.2, 2.6) * 10
    debris = np.zeros_like(tt)
    for _ in range(25):
        s = rng.integers(int(0.15 * SR), int(1.8 * SR))
        c = bandpass(noise(0.05), 600, 3000) * env(int(0.05 * SR), 0.001, 0.02, 6)
        debris[s:s + len(c)] += c * rng.uniform(0.05, 0.3)
    return boom + debris


def hull_hit():
    d = 2.0
    tt = t(d)
    bang = lowpass(noise(d), 900) * env(len(tt), 0.001, 0.15, 5) * 3
    ring = metal(d, [97, 231, 388, 611, 977, 1410], 1.6, [1, .8, .7, .5, .35, .2])
    thud = np.sin(2 * np.pi * 60 * tt) * env(len(tt), 0.001, 0.3, 5) * 1.5
    return bang + ring * 0.9 + thud


def creature_bang():
    d = 0.7
    tt = t(d)
    thud = lowpass(noise(d), 300) * env(len(tt), 0.001, 0.12, 5) * 4
    ring = metal(d, [140, 310, 520], 6) * 0.4
    flesh = bandpass(noise(d), 200, 900) * env(len(tt), 0.002, 0.08, 6)
    return thud + ring + flesh


def scream():
    d = 1.6
    tt = t(d)
    f0 = 380 + 260 * np.sin(2 * np.pi * 1.3 * tt) + 120 * rng.standard_normal(len(tt)).cumsum() / 400
    ph = np.cumsum(2 * np.pi * f0 / SR)
    voice = np.sin(ph) + 0.6 * np.sin(2.01 * ph) + 0.4 * np.sin(3.03 * ph) + 0.5 * np.sign(np.sin(ph * 0.5))
    grit = bandpass(noise(d), 1200, 5000) * 0.8
    x = (voice * 0.5 + grit) * env(len(tt), 0.08, 1.0, 2.2)
    x = np.tanh(x * 3)
    return bandpass(x, 200, 6000)


def growl():
    d = 1.3
    tt = t(d)
    am = 0.5 + 0.5 * np.sin(2 * np.pi * 23 * tt)
    x = lowpass(noise(d), 400) * am * 5 + np.sin(2 * np.pi * 70 * tt) * am
    return np.tanh(x * env(len(tt), 0.1, 0.9, 2.5) * 2)


def shell_load():
    d = 0.9
    a = metal(0.4, [600, 1250, 2100], 12) + bandpass(noise(0.4), 500, 3000) * env(int(0.4 * SR), 0.001, 0.05, 6)
    slide = bandpass(noise(0.35), 900, 2500) * np.linspace(0.2, 0.6, int(0.35 * SR))
    clunk = metal(0.4, [150, 380, 720], 9) * 1.5 + lowpass(noise(0.4), 400) * env(int(0.4 * SR), 0.001, 0.06, 5) * 3
    x = np.zeros(int(d * SR))
    x[: len(a)] += a * 0.7
    x[int(0.1 * SR): int(0.1 * SR) + len(slide)] += slide
    x[int(0.45 * SR): int(0.45 * SR) + len(clunk)] += clunk
    return x


def breech_close():
    d = 0.8
    tt = t(d)
    clack = metal(d, [210, 480, 890, 1600], 7) * 1.2 + lowpass(noise(d), 700) * env(len(tt), 0.001, 0.05, 5) * 4
    return clack


def lever():
    d = 0.35
    x = np.zeros(int(d * SR))
    for k in range(4):
        s = int(k * 0.06 * SR)
        c = metal(0.08, [1800, 3100], 40) + highpass(noise(0.08), 2000) * env(int(0.08 * SR), 0.0005, 0.01, 6)
        x[s:s + len(c)] += c * (1 - k * 0.15)
    return x


def tick():
    c = metal(0.09, [2200, 3700, 5100], 45) + highpass(noise(0.09), 2500) * env(int(0.09 * SR), 0.0003, 0.008, 6)
    return c


def shovel():
    d = 1.0
    scrape = bandpass(noise(0.45), 700, 3500) * np.sin(np.linspace(0, np.pi, int(0.45 * SR)))
    rattle = np.zeros(int(0.55 * SR))
    for _ in range(30):
        s = rng.integers(0, len(rattle) - 600)
        c = bandpass(noise(0.025), 1500, 5000) * env(int(0.025 * SR), 0.0005, 0.008, 6)
        rattle[s:s + len(c)] += c * rng.uniform(0.2, 1)
    return np.concatenate([scrape, rattle])


def furnace_door():
    d = 1.1
    tt = t(d)
    f = 300 + 500 * tt
    creak = np.tanh(np.sin(np.cumsum(2 * np.pi * f / SR)) * 3) * (0.5 + 0.5 * np.sin(2 * np.pi * 31 * tt)) * np.exp(-tt * 2) * 0.3
    clang = np.zeros_like(tt)
    c = metal(0.7, [170, 420, 760, 1320], 4) + lowpass(noise(0.7), 600) * env(int(0.7 * SR), 0.001, 0.05, 5) * 3
    clang[int(0.35 * SR): int(0.35 * SR) + len(c)] += c[: len(clang) - int(0.35 * SR)]
    return bandpass(creak, 150, 3000) + clang


def buzzer():
    d = 0.7
    tt = t(d)
    x = np.sign(np.sin(2 * np.pi * 180 * tt)) * 0.5 + np.sign(np.sin(2 * np.pi * 361 * tt)) * 0.3
    x *= np.minimum(1, tt * 200) * np.minimum(1, (d - tt) * 60)
    return lowpass(x, 3000)


def ricochet():
    d = 0.9
    tt = t(d)
    f = 2600 * np.exp(-tt * 1.4) + 700
    x = np.sin(np.cumsum(2 * np.pi * f / SR)) * env(len(tt), 0.002, 0.6, 3)
    return x + highpass(noise(d), 2000) * env(len(tt), 0.0005, 0.03, 6)


def scrape():
    d = 0.9
    tt = t(d)
    x = bandpass(noise(d), 400, 2400) * (0.6 + 0.4 * np.sin(2 * np.pi * 17 * tt))
    x += metal(d, [530, 1170, 1890], 1.5) * 0.5
    return x * np.sin(np.linspace(0, np.pi, len(tt)))


def wrench():
    d = 0.5
    x = np.zeros(int(d * SR))
    for s in (0, int(0.17 * SR)):
        c = metal(0.3, [900, 1700, 2650], 14) + highpass(noise(0.3), 1200) * env(int(0.3 * SR), 0.0005, 0.02, 6)
        x[s:s + len(c)] += c[: len(x) - s]
    return x


def step():
    d = 0.25
    tt = t(d)
    return lowpass(noise(d), 500) * env(len(tt), 0.001, 0.05, 6) * 3 + metal(d, [260, 610], 25) * 0.3


def casing():
    d = 1.2
    x = np.zeros(int(d * SR))
    for k, s in enumerate([0, 0.28, 0.5, 0.66, 0.78, 0.86]):
        c = metal(0.3, [1320, 2750, 4100], 10)
        i = int(s * SR)
        x[i:i + len(c)] += c[: len(x) - i] * (0.9 ** (k * 2))
    return x


def click():
    return metal(0.06, [1500, 3200], 60) + highpass(noise(0.06), 3000) * env(int(0.06 * SR), 0.0003, 0.005, 6)


def sting_win():
    d = 3.5
    tt = t(d)
    x = np.zeros_like(tt)
    for i, f in enumerate([196, 247, 294, 392]):
        s = int(i * 0.35 * SR)
        n = len(tt) - s
        tone = (np.sin(2 * np.pi * f * tt[:n]) + 0.3 * np.sin(4 * np.pi * f * tt[:n])) * env(n, 0.02, 2.0, 1.5)
        x[s:] += tone
    return x


def sting_lose():
    d = 4.0
    tt = t(d)
    f = 110 * np.exp(-tt * 0.25)
    x = np.sin(np.cumsum(2 * np.pi * f / SR)) + 0.5 * np.sin(np.cumsum(2 * np.pi * f * 1.06 / SR))
    return np.tanh(x * 1.5) * env(len(tt), 0.05, 3.0, 1.2) + lowpass(noise(d), 100) * 3 * env(len(tt), 0.01, 2.5, 1.5)


def radio():
    d = 0.6
    tt = t(d)
    return bandpass(noise(d), 800, 3500) * (0.4 + 0.6 * (np.sin(2 * np.pi * 9 * tt) > 0)) * env(len(tt), 0.01, 0.5, 2)


SOUNDS = {
    "engine": engine_loop, "tracks": track_loop, "wind": wind_loop, "furnace": furnace_loop,
    "hiss": hiss_loop, "alarm": alarm_loop, "drone": drone_loop,
    "cannon": cannon, "explosion": explosion, "hull_hit": hull_hit, "bang": creature_bang,
    "scream": scream, "growl": growl, "shell_load": shell_load, "breech": breech_close,
    "lever": lever, "tick": tick, "shovel": shovel, "furnace_door": furnace_door, "buzzer": buzzer,
    "ricochet": ricochet, "scrape": scrape, "wrench": wrench, "step": step, "casing": casing,
    "click": click, "win": sting_win, "lose": sting_lose, "radio": radio,
}

if __name__ == "__main__":
    for name, fn in SOUNDS.items():
        save(name, fn())
