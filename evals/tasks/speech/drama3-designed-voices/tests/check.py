# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

def check(g):
    man, girl = (g.speech(f"{who}.wav", "I have never seen the sea this calm before.") for who in ("man", "girl"))
    if man and girl:
        g("the old man's voice is deep", 60 < man.pitch() < 140, f"{man.pitch():.0f} Hz")
        g("the girl's voice is high", girl.pitch() > 200, f"{girl.pitch():.0f} Hz")

grade(check)
