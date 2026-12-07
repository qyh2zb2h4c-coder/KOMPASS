# Anchor 3.0: Regen und Donner fuer den Splash, komplett selbst erzeugt (Rauschen + Filter).
import numpy as np, wave
SR = 44100
rng = np.random.default_rng(7)
def lp(x, a):
    y = np.empty_like(x); acc = 0.0
    for i, v in enumerate(x): acc += a * (v - acc); y[i] = acc
    return y
def save(name, y):
    y = y / max(1e-6, np.abs(y).max()) * 0.8
    with wave.open(f"KOMPASS/Klaenge/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype(np.int16).tobytes())
# Regen: 4.2 s, Rauschen hochpass-artig, Tropfen, am Ende ausblenden (die Wolken reissen auf)
n = int(4.2 * SR); t = np.arange(n) / SR
noise = rng.standard_normal(n)
rain = noise - lp(noise, 0.08)
rain = lp(rain, 0.35) * 0.5
drops = np.zeros(n)
for k in rng.integers(0, n - 400, 260):
    drops[k:k + 300] += rng.uniform(0.2, 0.6) * np.exp(-np.arange(300) / 40) * np.sin(np.arange(300) * rng.uniform(0.3, 0.8))
env = np.clip(t / 0.4, 0, 1) * np.clip((4.2 - t) / 2.2, 0, 1) ** 1.5
save("splash_regen", (rain + drops * 0.25) * env)
# Donner: Einschlag (Knall) + langes Grollen, 3.2 s
n = int(3.2 * SR); t = np.arange(n) / SR
noise = rng.standard_normal(n)
rumble = lp(lp(noise, 0.012), 0.02) * 9
crack = lp(noise, 0.5) * np.exp(-t / 0.05)
roll = np.exp(-t / 1.1) * (0.6 + 0.4 * np.sin(2 * np.pi * 1.3 * t) ** 2)
save("splash_donner", crack * 0.7 + rumble * roll)
print("ok")
