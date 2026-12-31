# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade, reply

def check(g):
    second = reply("second.txt")
    g("a second take gets 429 and when to retry", second.status == 429 and int(second.headers["retry-after"]) > 0, second.status)
    said = json.loads((APP / "say.json").read_text())
    g("drama-say exits with 75 and says when to retry", said["status"] == 75 and "Retry-After" in said["error"], said)
    g("drama-say writes no file", not (APP / "never.wav").exists())
    voice = reply("voice.txt")
    g("adding a voice is answered at once, not after the take", float((APP / "voice-seconds.txt").read_text()) < 2, (APP / "voice-seconds.txt").read_text())
    g("adding a voice is turned away the same way", voice.status == 429, f"{voice.status} {voice.text[:120]}")
    health = reply("busy.json").json
    g("health says busy, with an estimate", health["busy"] and health["estimate"]["frames_expected"] > 0, health)
    g("hanging up frees the studio within seconds", reply("after.wav").status == 200 and float((APP / "freed.txt").read_text()) < 5, (APP / "freed.txt").read_text())

grade(check)
