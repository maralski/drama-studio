# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import Heard, grade, reply

def check(g):
    for name in ("Daniel", "Samantha"):
        g(f"{name} was added", reply(f"added-{name}.json").status == 201, reply(f"added-{name}.json").status)
        heard = g.speech(f"{name}.wav", "Nobody expected the train to leave this early.")
        if not heard: continue
        clip = Heard(f"clip-{name}.wav").pitch()
        g(f"{name}'s clone has the pitch of the recording", 0.8 < heard.pitch() / clip < 1.25, f"{heard.pitch():.0f} Hz for a recording of {clip:.0f} Hz")

grade(check)
