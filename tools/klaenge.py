"""KOMPASS-Klaenge (2.6). Alle Toene werden hier selbst synthetisiert, keine fremden Aufnahmen.
Aufruf: python3 tools/klaenge.py  -> schreibt KOMPASS/Klaenge/*.wav (44,1 kHz, 16 Bit, mono)."""
import numpy as np, os
from scipy.io import wavfile
from scipy.signal import fftconvolve, butter, sosfilt

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'KOMPASS', 'Klaenge')
rng = np.random.default_rng(7)

def t(sec): return np.arange(int(sec * SR)) / SR

def env(n, a=0.004, d=0.4, curve=4.0):
    x = np.arange(n) / SR
    att = np.clip(x / a, 0, 1)
    return att * np.exp(-curve * x / max(d, 1e-3))

def bell(f, sec, decay=0.9, bright=1.0):
    """Weiche Glocke/Chime: Sinus mit leicht unharmonischen Obertoenen."""
    x = t(sec); n = len(x)
    parts = [(1, 1.0, 1.0), (2.0, 0.35 * bright, 0.6), (3.01, 0.12 * bright, 0.4), (4.17, 0.06 * bright, 0.3)]
    y = sum(a * np.sin(2 * np.pi * f * r * x) * env(n, 0.003, decay * dd) for r, a, dd in parts)
    return y

def marimba(f, sec=0.9):
    x = t(sec); n = len(x)
    y = np.sin(2 * np.pi * f * x) * env(n, 0.002, 0.35, 4) + 0.25 * np.sin(2 * np.pi * f * 4 * x) * env(n, 0.001, 0.05, 4)
    return y

def pad(freqs, sec, a=0.25):
    x = t(sec); n = len(x)
    y = sum(np.sin(2 * np.pi * f * x + 0.3 * np.sin(2 * np.pi * 0.5 * x)) for f in freqs)
    attack = np.clip(x / a, 0, 1)
    rel = np.clip((sec - x) / (sec * 0.6), 0, 1)
    return y * attack * rel / len(freqs)

def reverb(y, length=1.1, mix=0.22, tone=5000):
    n = int(length * SR)
    ir = rng.standard_normal(n) * np.exp(-5.5 * np.arange(n) / n)
    ir = sosfilt(butter(2, tone, 'low', fs=SR, output='sos'), ir)
    ir /= np.max(np.abs(ir))
    dry = np.concatenate([y, np.zeros(n)])
    wet = fftconvolve(y, ir)[: len(dry)]
    wet = np.pad(wet, (0, len(dry) - len(wet)))
    wet = wet / (np.max(np.abs(wet)) + 1e-9) * np.max(np.abs(y))
    return (1 - mix) * dry + mix * wet

def place(total, *items):
    out = np.zeros(int(total * SR))
    for start, sig in items:
        i = int(start * SR); j = min(len(out), i + len(sig))
        out[i:j] += sig[: j - i]
    return out

def trim_fade(y, tail=0.03):
    k = int(tail * SR)
    y = y.copy(); y[-k:] *= np.linspace(1, 0, k)
    return y

def save(name, y, peak=0.7):
    y = trim_fade(y)
    y = y / (np.max(np.abs(y)) + 1e-9) * peak
    wavfile.write(os.path.join(OUT, name + '.wav'), SR, (y * 32767).astype(np.int16))

def note(n): return 440.0 * 2 ** ((n - 69) / 12)   # MIDI -> Hz

# Tippen: weicher Holz-Klick mit kleinem hellen Schimmer
tok = marimba(note(84), 0.18) * 0.8 + bell(note(96), 0.18, 0.12, 0.3) * 0.15
save('tick', reverb(tok, 0.4, 0.12), 0.45)

# Speichern: zwei sanfte Glockentoene nach oben
s = place(0.9, (0, bell(note(79), 0.8, 0.6)), (0.09, bell(note(86), 0.8, 0.7)))
save('save', reverb(s, 0.9, 0.2), 0.5)

# Erledigt: warmes Marimba-Arpeggio mit Glanz
d = place(1.3, (0, marimba(note(72))), (0.08, marimba(note(76))), (0.16, marimba(note(79))), (0.24, marimba(note(84), 1.0)),
          (0.24, bell(note(96), 0.9, 0.5, 0.5) * 0.25))
save('done', reverb(d, 1.2, 0.25), 0.6)

# Level geschafft: aufbluehender Akkord mit Schimmer
chord = pad([note(60), note(64), note(67), note(72)], 1.6, 0.05) * 0.8
spark = place(1.6, *[(0.05 + i * 0.07, bell(note(84 + k), 0.7, 0.4, 0.6) * 0.3) for i, k in enumerate([0, 4, 7, 12, 16])])
lap = place(1.8, (0, chord), (0, spark), (0, marimba(note(72), 0.9) * 0.6))
save('lap', reverb(lap, 1.4, 0.3), 0.6)

# Startampel: kurzer, klarer elektronischer Piepton (eigene Synthese, angelehnt an den bekannten TV-Piep)
x = t(0.16); n = len(x)
f = 988.0
beep = (np.sin(2 * np.pi * f * x) + 0.18 * np.sin(2 * np.pi * 2 * f * x) + 0.06 * np.sin(2 * np.pi * 3 * f * x))
gate = np.clip(x / 0.003, 0, 1) * np.clip((0.15 - x) / 0.01, 0, 1)
save('light', reverb(beep * gate, 0.25, 0.08), 0.36)

# Lichter aus: tiefes Anrollen mit Luftstoss (Motor-Andeutung + Rauschen)
x = t(1.1); n = len(x)
freq = 70 + 160 * (x / 1.1) ** 1.6
phase = 2 * np.pi * np.cumsum(freq) / SR
engine = np.sign(np.sin(phase)) * 0.25 + np.sin(phase * 2) * 0.35
engine = sosfilt(butter(3, 900, 'low', fs=SR, output='sos'), engine)
noise = sosfilt(butter(2, [800, 5000], 'band', fs=SR, output='sos'), rng.standard_normal(n)) * 0.5
shape = np.clip(x / 0.06, 0, 1) * np.exp(-2.2 * x)
go = (engine + noise * np.exp(-4 * x)) * shape
save('go', reverb(go, 0.6, 0.15), 0.6)

# Ruhig (Journal, Uebungen): eine einzelne weiche Klangschale
calm = bell(note(67), 2.2, 2.0, 0.5) + bell(note(67) * 1.003, 2.2, 1.8, 0.3) * 0.5
save('calm', reverb(calm, 1.6, 0.3), 0.45)
print('ok', sorted(os.listdir(OUT)))
