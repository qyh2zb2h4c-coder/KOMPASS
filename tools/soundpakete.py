# Anchor 3.0: drei Soundpakete (Sinus tief, Filz-Klavier, Ruhiger Synth), komplett selbst erzeugt.
import numpy as np, subprocess, os, scipy.signal as ss
SR = 44100
OUT = "KOMPASS/Klaenge"
rng = np.random.default_rng(7)
def t_(d): return np.arange(int(SR*d))/SR
def env(d, a, tau, rel=0.05):
    t = t_(d); e = np.minimum(1, t/max(a,1e-4)) * np.exp(-np.maximum(0, t-a)/tau)
    n = int(rel*SR); e[-n:] *= np.linspace(1, 0, n); return e
def lp(x, fc, order=2): b, a = ss.butter(order, fc/(SR/2)); return ss.lfilter(b, a, x)
IR = None
def reverb(x, wet=0.18, length=1.4):
    global IR
    if IR is None:
        t = t_(length); IR = lp(rng.standard_normal(len(t)), 3500) * np.exp(-t/0.35); IR /= np.abs(IR).sum()**0.5 * 6
    y = np.convolve(x, IR)[:len(x)+int(length*SR)]
    xp = np.pad(x, (0, len(y)-len(x))); return xp*(1-wet) + y*wet*4
def place(events, total):
    out = np.zeros(int(SR*total))
    for at, sig in events:
        i = int(at*SR); n = min(len(sig), len(out)-i); out[i:i+n] += sig[:n]
    return out
# --- Stimmen ---
def sinus(f, d, a=0.008, tau=0.35):
    t = t_(d); s = np.sin(2*np.pi*f*t) + 0.14*np.sin(2*np.pi*2*f*t) + 0.25*np.sin(2*np.pi*f/2*t)
    return s*env(d, a, tau)
def klavier(f, d, a=0.006, tau=0.6):
    t = t_(d); s = np.zeros_like(t)
    for k in range(1, 9):
        fk = k*f*np.sqrt(1+0.0004*k*k)
        if fk > 6000: break
        s += np.sin(2*np.pi*fk*t + rng.random()) * (1/k**1.7) * np.exp(-t/(tau/(1+0.5*k)))
    s *= np.minimum(1, t/a)
    th = lp(rng.standard_normal(len(t)), 400) * np.exp(-t/0.012) * 0.6
    s = lp(s + th, 2600); n = int(0.05*SR); s[-n:] *= np.linspace(1, 0, n); return s
def synth(f, d, a=0.02, tau=0.45):
    t = t_(d); s = 0
    for c in (-7, 7): s = s + ss.sawtooth(2*np.pi*f*2**(c/1200)*t)
    s = lp(s*0.5, min(1400, f*4), 2) + 0.6*np.sin(2*np.pi*f*t)
    return s*env(d, a, tau)
VO = {"sinus": sinus, "klavier": klavier, "synth": synth}
N = {"D3":146.83,"A3":220.0,"C#4":277.18,"D4":293.66,"E4":329.63,"F#4":369.99,"A4":440.0,"D5":587.33}
def make(v):
    V = VO[v]; s = {}
    s["schritt"] = place([(0, V(N["A3"], 0.6, tau=0.18))], 0.7)
    s["gespeichert"] = place([(0, V(N["A3"], 0.7, tau=0.2)), (0.11, V(N["E4"], 0.8, tau=0.28))], 0.95)
    s["erledigt"] = place([(0, V(N["A3"], 1.4, tau=0.5)), (0.09, V(N["C#4"], 1.4, tau=0.5)), (0.18, V(N["E4"], 1.4, tau=0.55)), (0.30, 0.8*V(N["A4"], 1.6, tau=0.7))], 2.0)
    s["fokus-start"] = place([(0, V(N["D3"], 2.0, a=0.55, tau=0.9)), (0.05, 0.7*V(N["A3"], 2.0, a=0.6, tau=0.9))], 2.1)
    ev = [(i*0.13, 0.9*V(N[n], 3.4-i*0.13, tau=1.1)) for i, n in enumerate(["D3","A3","D4","F#4","A4"])]
    ev.append((0.75, 0.5*V(N["D5"], 2.6, a=0.3, tau=1.2)))
    s["fokus-geschafft"] = place(ev, 3.6)
    s["einwirkzeit"] = place([(0, V(N["E4"], 0.7, tau=0.3)), (0.22, V(N["A3"], 0.9, tau=0.35)), (0.9, V(N["E4"], 0.7, tau=0.3)), (1.12, V(N["A3"], 1.0, tau=0.4))], 2.2)
    return s
CUES = {"schritt": ["tick"], "gespeichert": ["save"], "erledigt": ["done"], "fokus-geschafft": ["lap"], "fokus-start": ["light", "go", "calm"], "einwirkzeit": ["wait"]}
for v in VO:
    for name, x in make(v).items():
        y = reverb(x, 0.16 if v != "synth" else 0.22)
        y = y / np.abs(y).max() * 0.7
        import wave
        for cue in CUES[name]:
            with wave.open(f"{OUT}/pack_{v}_{cue}.wav", "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y*32767).astype(np.int16).tobytes())
print(sorted(f for f in os.listdir(OUT) if f.startswith("pack_")))
