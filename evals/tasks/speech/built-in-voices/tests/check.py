# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

def check(g):
    for voice, low, high in (("US_Emma", 160, 290), ("UK_George", 70, 155), ("UK_Charlotte", 160, 290)):
        heard = g.speech(f"{voice}.wav", "I left the letters on the table by the window.")
        if heard: g(f"{voice} has the pitch of {'a woman' if low > 150 else 'a man'}", low < heard.pitch() < high, f"{heard.pitch():.0f} Hz")

grade(check)
