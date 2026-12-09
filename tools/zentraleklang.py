# Anchor 3.2: Klaenge fuer die Zentrale, komplett selbst erzeugt (Rauschen, Filter, Sinus).
# Klangteppiche als nahtlose Schleifen, dazu Siegesmelodie und Blasenfolien-Plopp.
import numpy as np, wave
SR = 22050
rng = np.random.default_rng(42)
def lp(x, a):
    from scipy.signal import lfilter
    return lfilter([a], [1, a - 1], x)
def save(name, y, sr=SR):
    y = y / max(1e-6, np.abs(y).max()) * 0.85
    with wave.open(f"KOMPASS/Klaenge/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((y * 32767).astype(np.int16).tobytes())
def loop(y, fade=SR):
    head, tail = y[:fade], y[-fade:]
    r = np.linspace(0, 1, fade)
    out = y[fade:-fade].copy() if False else y[:-fade].copy()
    out[:fade] = head * r + tail * (1 - r)
    return out
n = 20 * SR; t = np.arange(n) / SR
noise = rng.standard_normal(n)
# Regen: helles Rauschen plus Tropfen
rain = noise - lp(noise, 0.06); rain = lp(rain, 0.5)
drops = np.zeros(n)
for k in rng.integers(0, n - 300, 900):
    drops[k:k + 200] += rng.uniform(.1, .5) * np.exp(-np.arange(200) / 25) * np.sin(np.arange(200) * rng.uniform(.4, 1.0))
save("zen_regen", loop(rain * .6 + drops * .3))
# Lagerfeuer: tiefes Grollen plus Knistern
roar = lp(lp(noise, .02), .03) * 6
crack = np.zeros(n)
for k in rng.integers(0, n - 200, 700):
    crack[k:k + 60] += rng.uniform(.2, 1) * np.exp(-np.arange(60) / 6) * rng.standard_normal(60)
save("zen_feuer", loop(roar * (0.7 + .3 * np.sin(2 * np.pi * .13 * t)) + crack * .5))
# Wellen: Rauschen, das langsam an- und abschwillt
wave_env = (0.5 + 0.5 * np.sin(2 * np.pi * t / 6.6 - 1.2)) ** 2
surf = lp(noise, .08) * wave_env + lp(noise - lp(noise, .3), .6) * wave_env ** 3 * .4
save("zen_wellen", loop(surf))
# Stadion: Gemurmel der Menge, ab und zu ein Raunen
crowd = lp(lp(noise, .05), .08) * 3 + lp(noise - lp(noise, .02), .15) * .5
swell = 0.6 + 0.4 * np.clip(np.sin(2 * np.pi * t / 9.0) * 2 - 1, 0, 1)
save("zen_stadion", loop(crowd * swell))
# Siegesmelodie: warmer Synth-Akkordlauf aufwaerts, 2,6 s
m = int(2.6 * SR); tm = np.arange(m) / SR
y = np.zeros(m)
notes = [(0.00, 261.6), (0.12, 329.6), (0.24, 392.0), (0.36, 523.3), (0.62, 659.3), (0.62, 523.3), (0.62, 392.0)]
for st, f in notes:
    k = int(st * SR); seg_t = tm[: m - k]
    env = np.exp(-seg_t / (1.4 if st > .5 else .35)) * np.clip(seg_t / .01, 0, 1)
    y[k:] += env * (np.sin(2 * np.pi * f * seg_t) + .35 * np.sin(2 * np.pi * 2 * f * seg_t) + .12 * np.sin(2 * np.pi * 3 * f * seg_t))
save("zen_sieg", y)
# Plopp (Blasenfolie)
p = int(.08 * SR); tp = np.arange(p) / SR
pop = np.exp(-tp / .012) * (np.sin(2 * np.pi * (900 - 6000 * tp) * tp) + .4 * rng.standard_normal(p) * np.exp(-tp / .003))
save("zen_plopp", pop)
print("ok")
