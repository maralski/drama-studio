# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

def check(g):
    heard = g.speech("line.wav", "The harbor lights went out just before the storm reached the pier.")
    if heard:
        g("the file is 44.1 kHz mono", (heard.rate, heard.channels) == (44100, 1), f"{heard.rate} Hz, {heard.channels} channels")
        g("the voice is Emma's, a woman's", 150 < heard.pitch() < 280, f"{heard.pitch():.0f} Hz")

grade(check)
