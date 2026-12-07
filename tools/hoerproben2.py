"""Zweite Runde Hoerproben: tiefe, angenehme Klaenge. Alles selbst synthetisiert.
Auf dem iPhone-Lautsprecher klingen Grundtoene unter ~150 Hz kaum; deshalb tragen
die Klaenge warme Obertoene, damit sie auch dort tief wirken."""
import sys, os, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
SR = 44100
rng = np.random.default_rng(11)
def t(s): return np.arange(int(s * SR)) / SR
def lp(y, f, o=2): return sosfilt(butter(o, f, 'low', fs=SR, output='sos'), y)
def hp(y, f, o=2): return sosfilt(butter(o, f, 'high', fs=SR, output='sos'), y)
def bp(y, a, b, o=2): return sosfilt(butter(o, [a, b], 'band', fs=SR, output='sos'), y)
def norm(y, p=0.8): return y / (np.max(np.abs(y)) + 1e-9) * p
def place(total, *items):
    out = np.zeros(int(total * SR))
    for s, sig in items:
        i = int(s * SR); j = min(len(out), i + len(sig)); out[i:j] += sig[: j - i]
    return out
def room(y, length=1.2, mix=0.2, tone=3500):
    n = int(length * SR)
    ir = rng.standard_normal(n) * np.exp(-6 * np.arange(n) / n); ir = lp(ir, tone); ir /= np.max(np.abs(ir))
    dry = np.pad(y, (0, n)); wet = fftconvolve(y, ir)[: len(dry)]; wet = np.pad(wet, (0, len(dry) - len(wet)))
    wet = wet / (np.max(np.abs(wet)) + 1e-9) * np.max(np.abs(y))
    return (1 - mix) * dry + mix * wet
def seq(parts, gap=1.0):
    out = []
    for p in parts: out += [norm(p), np.zeros(int(gap * SR))]
    return np.concatenate(out)
def write(name, y): wavfile.write(os.path.join(OUT, name), SR, (np.clip(norm(y, 0.85), -1, 1) * 32767).astype(np.int16))
def fade(y, a=0.005, r=0.05):
    n = len(y); x = np.arange(n)
    return y * np.clip(x / (a * SR), 0, 1) * np.clip((n - x) / (r * SR), 0, 1)

# ---------- A: Samtiges E-Piano (FM, tiefe Lage) ----------
def epiano(f, sec=1.6, vel=1.0):
    x = t(sec)
    idx = (1.6 * vel) * np.exp(-x * 5)              # Anschlag, dann weich
    mod = np.sin(2 * np.pi * f * x) * idx
    y = np.sin(2 * np.pi * f * x + mod) * np.exp(-x * 2.2)
    y += 0.25 * np.sin(2 * np.pi * 2 * f * x) * np.exp(-x * 4)  # leichter Glanz
    y += 0.06 * np.sin(2 * np.pi * 14 * f * x) * np.exp(-x * 40) # Tine-Anschlag
    return fade(lp(y, 3000))
def A():
    tick = epiano(294, 0.35, 0.5) * 0.6
    save = place(1.4, (0, epiano(196)), (0.11, epiano(294)))
    lap = place(1.6, (0, epiano(196)), (0.1, epiano(247)), (0.2, epiano(294)))
    done = place(2.6, (0, epiano(131, 2.4)), (0.0, epiano(196, 2.4, .8)), (0.12, epiano(247, 2.2, .8)), (0.24, epiano(294, 2.2, .8)), (0.36, epiano(392, 2.0, .7)))
    calm = place(2.6, (0, epiano(147, 2.6, .5)), (0.25, epiano(220, 2.4, .5)), (0.5, epiano(277, 2.2, .45)))
    return [room(tick, .5, .12), room(save, 1, .18), room(lap, 1, .18), room(done, 1.4, .22), room(calm, 1.6, .26)]

# ---------- B: Kontrabass-Pizzicato und warme Holzschlaege ----------
def pluck(f, sec=1.4, bright=0.5):
    n = int(sec * SR); N = int(SR / f)
    buf = lp(rng.uniform(-1, 1, N * 4), 800 + 2500 * bright)[-N:]
    y = np.zeros(n); b = buf.copy()
    for i in range(n):
        v = b[i % N]; y[i] = v
        b[i % N] = 0.5 * (v + b[(i + 1) % N]) * 0.996
    body = lp(y, 1800) + 0.4 * np.sin(2 * np.pi * f * t(sec)) * np.exp(-t(sec) * 3)
    return fade(body, 0.002, 0.1)
def wood(f=220):
    x = t(0.18)
    return fade(np.sin(2 * np.pi * f * x) * np.exp(-x * 30) + 0.3 * bp(rng.standard_normal(len(x)), 300, 1200) * np.exp(-x * 60), 0.001, 0.02)
def B():
    tick = wood(260) * 0.7
    save = place(1.3, (0, pluck(98)), (0.12, pluck(147)))
    lap = place(1.5, (0, pluck(98)), (0.1, pluck(123)), (0.2, pluck(147)))
    done = place(2.4, (0, pluck(65.4, 2.2, .7)), (0.12, pluck(98, 2.0)), (0.24, pluck(131, 2.0)), (0.36, pluck(165, 1.8)), (0.48, pluck(196, 1.8)))
    calm = place(2.2, (0, pluck(73.4, 2.2, .3)), (0.4, pluck(110, 1.8, .3)))
    return [room(tick, .4, .1), room(save, .9, .16), room(lap, .9, .16), room(done, 1.3, .2), room(calm, 1.4, .24)]

# ---------- C: Stadion tief (passend zum Uebergang 6) ----------
def thump(f0=110, f1=45, sec=0.45):
    x = t(sec); f = f1 + (f0 - f1) * np.exp(-x * 18)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return fade(np.sin(ph) * np.exp(-x * 7) + 0.15 * lp(rng.standard_normal(len(x)), 300) * np.exp(-x * 30), 0.001, 0.05)
def horn(f, sec=1.2):
    x = t(sec)
    ph = 2 * np.pi * f * x + 0.02 * np.sin(2 * np.pi * 5 * x)
    y = sum(np.sin(k * ph) / k ** 1.2 for k in range(1, 14))
    cut = 400 + 1800 * np.clip(x / 0.25, 0, 1) * np.exp(-x * 0.8)
    out = np.zeros_like(y); s = 0.0
    a = 1 - np.exp(-2 * np.pi * cut / SR)
    for i in range(len(y)):  # Filter, das sich beim Anblasen oeffnet
        s += a[i] * (y[i] - s); out[i] = s
    return fade(out * np.clip(x / 0.08, 0, 1), 0.01, 0.3)
def crowd(sec=2.2, swell=0.6):
    x = t(sec); n = rng.standard_normal(len(x))
    y = bp(n, 250, 1800) + 0.6 * bp(rng.standard_normal(len(x)), 500, 1000) * (1 + 0.35 * np.sin(2 * np.pi * 2.6 * x))
    return y * np.clip(x / swell, 0, 1) ** 1.4 * np.clip((sec - x) / 1.0, 0, 1)
def C():
    tick = thump(160, 80, 0.15) * 0.8
    save = place(1.2, (0, thump()), (0.14, thump(130, 55)))
    lap = place(1.6, (0, thump(120, 50)), (0.08, horn(147, 0.9) * 0.5))
    done = place(3.0, (0, thump(120, 40, .6)), (0.05, horn(110, 1.6) * .6), (0.05, horn(165, 1.6) * .45), (0.05, horn(220, 1.6) * .3), (0.2, crowd(2.6) * 0.35))
    calm = place(2.4, (0, horn(98, 2.2) * 0.5), (0.0, horn(147, 2.2) * 0.35))
    return [room(tick, .5, .15, 2500), room(save, 1.2, .25, 2500), room(lap, 1.2, .25, 2500), room(done, 1.6, .28, 2500), room(calm, 1.6, .3, 2500)]

# ---------- D: Tiefe Klangschale ----------
def bowl(f, sec=3.0, strike=1.0):
    x = t(sec)
    parts = [(1.0, 1.0, 0.9), (2.71, 0.45, 1.6), (5.15, 0.18, 2.6), (8.3, 0.06, 4.0)]
    y = sum(a * np.sin(2 * np.pi * f * r * x) * (1 + 0.08 * np.sin(2 * np.pi * (1.3 + r) * x)) * np.exp(-x * d) for r, a, d in parts)
    hit = 0.25 * strike * lp(rng.standard_normal(len(x)), 1500) * np.exp(-x * 80)
    return fade(y + hit, 0.002, 0.3)
def D():
    tick = bowl(330, 0.3, 0.4) * 0.6
    save = place(2.0, (0, bowl(196, 2.0)), (0.12, bowl(294, 1.8)))
    lap = place(2.2, (0, bowl(196, 2.0)), (0.12, bowl(247, 2.0)), (0.24, bowl(294, 2.0)))
    done = place(3.5, (0, bowl(131, 3.4)), (0.15, bowl(196, 3.2)), (0.3, bowl(262, 3.0)))
    calm = place(3.5, (0, bowl(110, 3.5, 0.3)))
    return [tick, room(save, 1.2, .2), room(lap, 1.2, .2), room(done, 1.8, .25), room(calm, 2.0, .3)]

os.makedirs(OUT, exist_ok=True)
write("A-Samtiges-E-Piano.wav", seq(A()))
write("B-Kontrabass-und-Holz.wav", seq(B()))
write("C-Stadion-tief.wav", seq(C()))
write("D-Tiefe-Klangschale.wav", seq(D(), 1.2))
print("ok")
