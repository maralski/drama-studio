# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

LINES = [("Did you hear the bell this morning", "man"), ("I thought it was only the wind", "woman"), ("Somebody rang it seven times", "man"), ("Then we should lock the door tonight", "woman")]

def check(g):
    heard = g.speech("dialogue.wav", ". ".join(line for line, _ in LINES))
    if not heard: return
    for line, who in LINES:
        span = heard.span(line)
        pitch = heard.pitch(*span) if span else 0
        g(f"\"{line}\" is said by the {who}", 70 < pitch < 145 if who == "man" else 150 < pitch < 290, f"{pitch:.0f} Hz")

grade(check)
