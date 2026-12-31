# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import grade, reply

def check(g):
    heard = g.speech("cues.wav", "You should have seen his face. Then it was over, and we went home. Get out of the road! They are right behind us.", least=0.95)
    if heard: g("no cue is read out", not {"laughs", "laugh", "sighs", "sigh", "shouting", "whisper"} & {w for w in heard.text.lower().replace(".", " ").replace(",", " ").split()}, heard.text)
    notices = json.loads(reply("cues.wav").headers.get("x-drama-notices", "[]"))
    g("what Ming can't perform has a notice each, and nothing else does", len(notices) == 2 and any("[shouting]" in n for n in notices) and any("<whisper>" in n for n in notices), notices)

grade(check)
