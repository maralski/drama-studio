# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import APP, grade

def check(g):
    heard = g.speech("passage.wav", (APP / "passage.txt").read_text())
    if not heard: return
    third = heard.seconds / 3
    pitches = [heard.pitch(third * n, third * (n + 1)) for n in range(3)]
    g("it is one voice from start to end", max(pitches) < 1.25 * min(pitches), [round(p) for p in pitches])
    g("the voice is George's, a man's", 70 < heard.pitch() < 160, f"{heard.pitch():.0f} Hz")
    pauses = {end: heard.pause(end) for end in ("bought it", "turn again", "every step", "to hum", "the beam", "the sand", "harbor wall", "the water", "its horn")}
    g("there is a pause after every sentence", all(pauses.values()), pauses)

grade(check)
