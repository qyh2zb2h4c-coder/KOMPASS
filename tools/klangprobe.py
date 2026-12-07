"""Klangprobe: je Klangrichtung ein Ton pro Situation in der App. Alles selbst synthetisiert.
Aufruf: python3 tools/klangprobe.py <zielordner>  -> <ziel>/<stil>-<situation>.wav"""
import sys, os, numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "hoerproben2.py"), encoding="utf-8").read()
exec(src[: src.index("os.makedirs(OUT")].replace("OUT = sys.argv[1] if len(sys.argv) > 1 else \".\"", ""))
OUT = sys.argv[1] if len(sys.argv) > 1 else "."

def whistle(sec=0.9):
    x = t(sec); f = 3050 + 120 * np.sin(2 * np.pi * 34 * x)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph) * (0.75 + 0.25 * np.sin(2 * np.pi * 34 * x)) + 0.12 * hp(rng.standard_normal(len(x)), 4000)
    return fade(y, 0.02, 0.08)
def pen_check():
    def scratch(sec, f0, f1):
        x = t(sec); n = rng.standard_normal(len(x))
        y = bp(n, 1800, 6500) * (0.6 + 0.4 * np.sin(2 * np.pi * np.linspace(f0, f1, len(x)) * x) ** 2)
        return fade(y * np.sin(np.pi * x / sec), 0.002, 0.01)
    return place(0.4, (0, scratch(0.07, 40, 60) * 0.7), (0.08, scratch(0.16, 60, 30)))
def book_close():
    x = t(0.5)
    thud = lp(rng.standard_normal(len(x)), 220) * np.exp(-x * 25) * 2.5 + np.sin(2 * np.pi * 90 * x) * np.exp(-x * 22)
    flutter = bp(rng.standard_normal(len(x)), 1500, 5000) * np.exp(-((x - 0.03) / 0.03) ** 2) * 0.4
    return fade(place(0.5, (0, flutter), (0.04, thud)), 0.002, 0.1)
def page_turn():
    x = t(0.6); n = bp(rng.standard_normal(len(x)), 900, 6000)
    shape = np.sin(np.pi * np.clip(x / 0.45, 0, 1)) ** 1.5 * (1 + 0.5 * np.sin(2 * np.pi * 9 * x))
    return fade(n * shape * 0.6, 0.01, 0.1)
def goal_horn(sec=2.0):
    return place(sec + 0.3, (0, horn(110, sec) * 0.6), (0, horn(138.6, sec) * 0.45), (0, horn(165, sec) * 0.4), (0.15, crowd(sec + 0.2) * 0.4))

S = {
  "A": {  # Samtiges E-Piano
    "schritt": room(epiano(294, 0.5, 0.7), .5, .12),
    "gespeichert": room(place(1.4, (0, epiano(196)), (0.11, epiano(294))), 1, .18),
    "erledigt": room(place(2.6, (0, epiano(131, 2.4)), (0, epiano(196, 2.4, .8)), (0.12, epiano(247, 2.2, .8)), (0.24, epiano(294, 2.2, .8)), (0.36, epiano(392, 2.0, .7))), 1.4, .22),
    "aufstieg": room(place(2.4, *[(0.09 * i, epiano(f, 2.0, .8)) for i, f in enumerate([196, 247, 294, 392, 494])]), 1.4, .24),
    "fokus": room(place(1.6, (0, epiano(147, 1.4)), (0.18, epiano(220, 1.4)), (0.36, epiano(294, 1.4))), 1, .18),
    "tagebuch": room(place(2.6, (0, epiano(147, 2.6, .5)), (0.25, epiano(220, 2.4, .5)), (0.5, epiano(277, 2.2, .45))), 1.6, .26),
  },
  "B": {  # Kontrabass und Holz
    "schritt": room(wood(240) * 0.8, .4, .1),
    "gespeichert": room(place(1.3, (0, pluck(98)), (0.12, pluck(147))), .9, .16),
    "erledigt": room(place(2.4, (0, pluck(65.4, 2.2, .7)), (0.12, pluck(98, 2.0)), (0.24, pluck(131, 2.0)), (0.36, pluck(165, 1.8)), (0.48, pluck(196, 1.8))), 1.3, .2),
    "aufstieg": room(place(2.2, *[(0.1 * i, pluck(f, 1.6)) for i, f in enumerate([98, 123, 147, 196, 247])]), 1.2, .2),
    "fokus": room(place(1.2, (0, wood(200)), (0.2, wood(240)), (0.4, pluck(98, 0.8))), .8, .14),
    "tagebuch": room(place(2.2, (0, pluck(73.4, 2.2, .3)), (0.4, pluck(110, 1.8, .3))), 1.4, .24),
  },
  "C": {  # Stadion tief
    "schritt": room(thump(160, 80, 0.2) * 0.8, .5, .15, 2500),
    "gespeichert": room(place(1.2, (0, thump()), (0.14, thump(130, 55))), 1.2, .25, 2500),
    "erledigt": room(place(3.0, (0, thump(120, 40, .6)), (0.05, horn(110, 1.6) * .6), (0.05, horn(165, 1.6) * .45), (0.05, horn(220, 1.6) * .3), (0.2, crowd(2.6) * 0.35)), 1.6, .28, 2500),
    "aufstieg": room(goal_horn(), 1.6, .25, 2500),
    "fokus": room(place(1.6, (0, thump()), (0.35, thump()), (0.7, horn(147, 0.8) * 0.5)), 1.2, .25, 2500),
    "tagebuch": room(place(2.4, (0, horn(98, 2.2) * 0.5), (0.0, horn(147, 2.2) * 0.35)), 1.6, .3, 2500),
  },
  "D": {  # Tiefe Klangschale
    "schritt": bowl(330, 0.4, 0.4) * 0.6,
    "gespeichert": room(place(2.0, (0, bowl(196, 2.0)), (0.12, bowl(294, 1.8))), 1.2, .2),
    "erledigt": room(place(3.5, (0, bowl(131, 3.4)), (0.15, bowl(196, 3.2)), (0.3, bowl(262, 3.0))), 1.8, .25),
    "aufstieg": room(place(3.4, *[(0.14 * i, bowl(f, 2.8)) for i, f in enumerate([147, 196, 247, 294])]), 1.8, .25),
    "fokus": room(place(2.4, (0, bowl(165, 2.4, 1.2))), 1.4, .22),
    "tagebuch": room(place(3.5, (0, bowl(110, 3.5, 0.3))), 2.0, .3),
  },
  "E": {  # Realistisch: Alltag und Stadion
    "schritt": pen_check(),
    "gespeichert": room(book_close(), .5, .12, 3000),
    "erledigt": room(place(2.6, (0, thump(120, 45, .5) * 0.8), (0.05, crowd(2.4) * 0.8)), 1.4, .25, 2500),
    "aufstieg": room(goal_horn(2.2), 1.6, .25, 2500),
    "fokus": room(place(1.2, (0, whistle(0.9))), 1.0, .2, 5000),
    "tagebuch": room(page_turn(), .6, .15, 4000),
  },
}
os.makedirs(OUT, exist_ok=True)
for style, cues in S.items():
    for name, y in cues.items():
        y = norm(y, 0.85)
        wavfile.write(os.path.join(OUT, f"{style}-{name}.wav"), SR, (y * 32767).astype(np.int16))
print("ok", sum(len(c) for c in S.values()))
