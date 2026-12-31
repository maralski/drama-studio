# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, re
from studio import APP, Heard, grade, reply

# What a listener may write down for a laugh or a sigh that was performed.
SOUNDS = re.compile(r"\b(?:a+h+|aw+|o+h+|u+h+|u+m+|h+m+|huh|(?:ha)+h?|phew)\b[,.!?]*", re.I)

def check(g):
    lines = json.loads((APP / "lines.json").read_text())
    names = [f"{voice}-{seed}-{n}.wav" for voice in ("built-in", "cloned", "designed") for seed in (11, 22) for n in range(len(lines))]
    refused = {name: reply(name).text[:200] for name in names if reply(name).status != 200}
    g("no line is refused", not refused, refused)
    wrong = {}
    for name in names:
        if name in refused: continue
        heard, line = Heard(name), lines[int(name[-5])]
        text = re.sub(r"\[\w+\]", "", line)
        if text != line: heard.text = SOUNDS.sub("", heard.text)
        if heard.match(text) < 0.95: wrong[name] = f"{heard.match(text):.2f}: {heard.text}"
    g("every line is heard right", not wrong, wrong)
    made = [reply(name).headers for name in names if name not in refused]
    seconds, wall, checking = (sum(float(h[key]) for h in made) for key in ("x-drama-seconds", "x-drama-generation-seconds", "x-drama-verification-seconds"))
    g.metric("speed", seconds / wall)
    g.metric("share_of_time_checking_words", checking / wall)

grade(check)
