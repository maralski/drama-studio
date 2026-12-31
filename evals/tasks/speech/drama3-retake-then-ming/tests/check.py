# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import Heard, grade, reply

LINES = {"first.wav": ("drama3", "Nobody expected the train to leave this early."), "retake.wav": ("drama3", "Nobody expected the train to leave this early."),
         "ming.wav": ("ming", "The next one is due at noon."), "back.wav": ("drama3", "The last one never came at all."),
         "old-voice.wav": ("ming", "The harbor was quiet again by noon.")}

def check(g):
    clip = Heard("clip.wav").pitch()
    for name, (engine, text) in LINES.items():
        answer = reply(name)
        if not g(f"{name}: spoken on {engine}", answer.status == 200 and answer.headers.get("x-drama-engine") == engine, answer.headers.get("x-drama-engine") or answer.text[:200]): continue
        heard = g.speech(name, text)
        high = 2.2 if name == "retake.wav" else 1.35   # shouting raises a voice
        if heard: g(f"{name}: the voice is that of the recording", 0.75 < heard.pitch() / clip < high, f"{heard.pitch():.0f} Hz for a recording of {clip:.0f} Hz")
    g.speech("recreated.wav", "The lighthouse keeper climbed the stairs every evening to light the lamp, and then he waited for the boats.")
    g("the retake is a new take", reply("first.wav").body != reply("retake.wav").body and reply("first.wav").headers["x-drama-take-id"] != reply("retake.wav").headers["x-drama-take-id"])

grade(check)
