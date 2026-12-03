#!/usr/bin/env python3
"""Liest die Selbstwert-Inhalte aus NSelbstwertInhalte.swift und schreibt sie fuer die
iPad-Tagebuchseite nach docs/tagebuch/inhalte.js. So zeigen App und Seite dasselbe."""
import json, re, sys, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
src = (root / "KOMPASS/Neu/NSelbstwertInhalte.swift").read_text(encoding="utf-8")

def block(start, end_marker="\n    ]"):
    i = src.index(start)
    j = src.index(end_marker, i)
    return src[i:j]

def strings(text):
    return re.findall(r'"((?:[^"\\]|\\.)*)"', text)

areas = [dict(id=a, name=n, line=l) for a, n, l in
         re.findall(r'NSWArea\(id: "(\w+)", name: "([^"]+)", symbol: "[^"]+", line: "([^"]+)"', block("static let areas")) ]

qb = block("static let questions")
questions = {}
for m in re.finditer(r'"(\w+)": \[(.*?)\n        \]', qb, re.S):
    questions[m.group(1)] = strings(m.group(2))

reminders = strings(block("static let reminders").split("=", 1)[1])
prompts = strings(block("static let diaryPrompts").split("=", 1)[1])

eb = block("static let exercises")
exercises = []
for m in re.finditer(r'NSWExercise\(id: "(\w+)", area: "(\w+)", title: "([^"]+)", minutes: (\d+),\s*intro: "((?:[^"\\]|\\.)*)",\s*steps: \[(.*?)\],\s*closing: "((?:[^"\\]|\\.)*)"\)', eb, re.S):
    exercises.append(dict(id=m.group(1), area=m.group(2), title=m.group(3), minutes=int(m.group(4)),
                          intro=m.group(5), steps=strings(m.group(6)), closing=m.group(7)))

assert len(areas) == 8, areas
assert all(a["id"] in questions for a in areas), questions.keys()
assert reminders and prompts and exercises
n_ex = src.count("NSWExercise(id:")
assert len(exercises) == n_ex, (len(exercises), n_ex)

data = dict(areas=areas, questions=questions, reminders=reminders, diaryPrompts=prompts, exercises=exercises)
out = root / "docs/tagebuch/inhalte.js"
out.write_text("// Automatisch erzeugt aus KOMPASS/Neu/NSelbstwertInhalte.swift (tools/tagebuch_inhalte.py). Nicht von Hand aendern.\n"
               "window.KOMPASS_INHALTE = " + json.dumps(data, ensure_ascii=False, indent=1) + ";\n", encoding="utf-8")
print(f"{len(areas)} Bereiche, {sum(len(v) for v in questions.values())} Fragen, {len(reminders)} Erinnerungen, "
      f"{len(prompts)} Impulse, {len(exercises)} Uebungen -> {out}")
