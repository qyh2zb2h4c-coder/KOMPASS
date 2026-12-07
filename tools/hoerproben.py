"""Hoerproben fuer neue KOMPASS-Klaenge (Vorschau, noch nicht in der App).
Alles selbst synthetisiert. Aufruf: python3 tools/hoerproben.py <zielordner>"""
import sys, os, numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt
# Nur die Bausteine aus klaenge.py holen (ohne dessen Dateien neu zu schreiben).
_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "klaenge.py"), encoding="utf-8").read()
exec(_src[: _src.index("def save(")])

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(3)

def bp(y, lo, hi, order=2): return sosfilt(butter(order, [lo, hi], 'band', fs=SR, output='sos'), y)
def lp(y, f, order=2): return sosfilt(butter(order, f, 'low', fs=SR, output='sos'), y)
def hp(y, f, order=2): return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), y)
def norm(y, peak=0.8): return y / (np.max(np.abs(y)) + 1e-9) * peak
def noise(sec): return rng.standard_normal(int(sec * SR))
def seq(parts, gap=1.1):
    out = []
    for p in parts: out += [norm(p), np.zeros(int(gap * SR))]
    return np.concatenate(out)
def write(name, y): wavfile.write(os.path.join(OUT, name), SR, (np.clip(y, -1, 1) * 32767 * 0.85).astype(np.int16))

def saw(freq_curve):
    ph = 2 * np.pi * np.cumsum(freq_curve) / SR
    return sum(np.sin(k * ph) / k for k in range(1, 18))

# ---------- Motorsport ----------
def ms_tick():   # Schaltwippe
    n = noise(0.05) * env(int(0.05 * SR), 0.0005, 0.012, 5)
    return hp(n, 1800) + 0.5 * np.sin(2 * np.pi * 2300 * t(0.05)) * env(int(0.05 * SR), 0.0005, 0.01, 5)
def radio_beep(f, sec):
    y = np.sign(np.sin(2 * np.pi * f * t(sec))) * 0.5 + np.sin(2 * np.pi * f * t(sec))
    y *= np.clip(t(sec) / 0.004, 0, 1) * np.clip((sec - t(sec)) / 0.01, 0, 1)
    return bp(y, 350, 3200)
def ms_save():   # Boxenfunk: Klick, zwei Piepser
    sq = hp(noise(0.06), 2500) * env(int(0.06 * SR), 0.001, 0.03, 4) * 0.4
    return place(0.5, (0, sq), (0.06, radio_beep(1180, 0.07)), (0.17, radio_beep(1480, 0.09)))
def rev(f0, f1, sec, drop=False):
    x = t(sec)
    curve = f0 + (f1 - f0) * (x / sec) ** 0.7
    if drop: curve = np.where(x > sec * 0.75, f1 * 0.72, curve)
    y = saw(curve) + 0.3 * noise(sec)
    y = lp(y, 2600) * np.clip(x / 0.03, 0, 1) * np.clip((sec - x) / 0.08, 0, 1)
    return y
def ms_lap():    # kurzer Gasstoss
    return rev(95, 230, 0.45)
def ms_done():   # Hochschalten durch zwei Gaenge, dann Vorbeifahrt
    a = rev(90, 260, 0.55); b = rev(170, 290, 0.5); c = rev(190, 320, 0.6)
    y = np.concatenate([a, b, c])
    return reverb(y, 0.8, 0.15, 3000)
def ms_calm():   # ruhiger Funk-Doppelton, tief
    return place(0.6, (0, lp(radio_beep(660, 0.1), 1500)), (0.16, lp(radio_beep(495, 0.16), 1500)))

# ---------- Warm und weich ----------
def w_tick(): return place(0.15, (0, hp(noise(0.03), 900) * env(int(0.03 * SR), 0.0005, 0.008, 5) * 0.5), (0, marimba(1318, 0.12) * 0.3))
def w_save(): return reverb(place(0.9, (0, marimba(587)), (0.09, marimba(880))), 0.9, 0.18)
def w_lap(): return reverb(place(1.0, (0, marimba(523)), (0.08, marimba(659)), (0.16, marimba(784))), 0.9, 0.18)
def w_done(): return reverb(place(1.8, (0, marimba(523)), (0.09, marimba(659)), (0.18, marimba(784)), (0.27, marimba(1046)), (0.27, pad([261.6, 329.6, 392], 1.4) * 0.5)), 1.2, 0.22)
def w_calm(): return reverb(pad([196, 293.7, 392], 1.6) * 0.8, 1.3, 0.25)

# ---------- Glaesern und luftig ----------
def g_tick(): return bell(2637, 0.15, 0.08, 0.3)
def g_save(): return reverb(place(1.0, (0, bell(1318, 0.8, 0.4)), (0.07, bell(1760, 0.8, 0.4))), 1.0, 0.25)
def g_lap(): return reverb(place(1.2, (0, bell(1046, 0.9, 0.4)), (0.07, bell(1318, 0.9, 0.4)), (0.14, bell(1568, 0.9, 0.5))), 1.1, 0.28)
def g_done(): return reverb(place(2.2, *[(0.06 * i, bell(f, 1.6, 0.8)) for i, f in enumerate([1046, 1318, 1568, 2093, 2637])], (0.1, pad([523, 784, 1046], 1.8) * 0.35)), 1.6, 0.32)
def g_calm(): return reverb(place(2.0, (0, pad([440, 659, 880], 2.0) * 0.7), (0, hp(noise(2.0), 3000) * 0.02 * np.sin(np.pi * t(2.0) / 2.0))), 1.5, 0.3)

# ---------- Startampel ----------
def light_beep(f, sec=0.16, square=0.35):
    x = t(sec)
    y = np.sin(2 * np.pi * f * x) + square * np.sign(np.sin(2 * np.pi * f * x)) * 0.5
    y *= np.clip(x / 0.004, 0, 1) * np.clip((sec - x) / 0.02, 0, 1)
    return lp(y, 4000)
def engines(sec=2.4):
    cars = []
    for k in range(6):  # mehrere Autos, leicht versetzt
        d = 0.05 * k; f0 = 85 + 9 * k
        x = t(sec - d)
        curve = np.where(x < 0.9, f0 + 210 * (x / 0.9) ** 0.6, (f0 + 120) + 150 * (np.maximum(x - 0.9, 0) / (sec - 0.9)) ** 0.7)
        y = saw(curve) + 0.4 * noise(sec - d)
        y = lp(y, 2200) * np.clip(x / 0.06, 0, 1) * np.clip((sec - d - x) / 0.5, 0, 1)
        cars.append((d, y * (1 - 0.1 * k)))
    return reverb(place(sec, *cars), 1.0, 0.2, 2500)
def ampel(f, per=1.0, hold=1.3):
    beeps = [(per * i, light_beep(f)) for i in range(5)]
    total = per * 4 + hold + 2.6
    return place(total, *beeps, (per * 4 + hold, engines()))
def whistle(sec=1.1):
    x = t(sec)
    f = 3050 + 120 * np.sin(2 * np.pi * 34 * x)   # Trillern der Kugel in der Pfeife
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) * (0.75 + 0.25 * np.sin(2 * np.pi * 34 * x)) + 0.15 * hp(noise(sec), 4000)
    return y * np.clip(x / 0.02, 0, 1) * np.clip((sec - x) / 0.08, 0, 1)
def crowd(sec=3.0):
    x = t(sec)
    y = bp(noise(sec), 250, 2200) + 0.5 * bp(noise(sec), 600, 1200) * (1 + 0.3 * np.sin(2 * np.pi * 3.2 * x))
    return y * np.clip(x / 0.5, 0, 1) ** 1.5 * np.clip((sec - x) / 1.2, 0, 1)
def flutlicht(per=0.85, hold=1.1):
    clunk = lambda: place(0.25, (0, lp(noise(0.25), 160) * env(int(0.25 * SR), 0.002, 0.12, 4) * 3), (0, light_beep(392, 0.18, 0.2) * 0.8))
    start = per * 4 + hold
    return place(start + 3.4, *[(per * i, clunk()) for i in range(5)],
                 (start, whistle() * 0.9), (start + 0.25, crowd() * 0.7), (start + 0.2, engines(2.6) * 0.6))

os.makedirs(OUT, exist_ok=True)
write("1-Motorsport.wav", seq([ms_tick(), ms_save(), ms_lap(), ms_done(), ms_calm()]))
write("2-Warm-und-weich.wav", seq([w_tick(), w_save(), w_lap(), w_done(), w_calm()]))
write("3-Glaesern-und-luftig.wav", seq([g_tick(), g_save(), g_lap(), g_done(), g_calm()]))
write("4-Startampel-F1-original-nah.wav", norm(ampel(1000)))
write("5-Startampel-F1-tiefer.wav", norm(ampel(587)))
write("6-Uebergang-Flutlicht-Anpfiff.wav", norm(flutlicht()))
print("ok")
