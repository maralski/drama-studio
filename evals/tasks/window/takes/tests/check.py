# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import re
from studio import APP, Heard, grade, reply

def check(g):
    start, one, two, sure, deleted, stopped = ((APP / f"{name}.txt").read_text() for name in ("start", "one", "two", "sure", "deleted", "stopped"))
    g("the window opens on an empty script", "0 characters" in start and "Takes (" not in start)
    label = re.search(r"Take 1 · ([\d.]+) s, used for export", one)
    g("the first take is listed, and is the one to export", label, one[-1500:] if not label else label[0])
    g("what the engine can't perform is said in the window", "Engine notices" in one and "Ming can't perform <whisper>" in one)
    g("a retake is a second take with its note", re.search(r"Take 2 · [\d.]+ s · angry", two))
    g("the first take stays the one to export", "Exporting Take 1" in two and "Take 2" in two)
    g("deleting asks first, and says it can't be undone", "cannot be undone" in sure)
    g("only the second take is gone", "Take 1 ·" in deleted and "Take 2 ·" not in deleted)
    audio = Heard("take.wav", words=False)
    g("the take is saved as it is listed", label and abs(audio.seconds - float(label[1])) < 0.06, f"{audio.seconds} s")
    meanwhile = reply("meanwhile.txt")
    g("the API is told to wait while the window generates", meanwhile.status == 429 and "retry-after" in meanwhile.headers, f"{meanwhile.status} {meanwhile.text[:200]}")
    seconds = float((APP / "stop-seconds.txt").read_text())
    g("Stop Generating stops at once", seconds < 5, f"{seconds:.1f} s")
    g("the first take is still there after the stop", "Take 1 ·" in stopped, re.findall(r"Take \d · [^|]*", stopped))
    g("the studio is free again", reply("after.wav").status == 200, reply("after.wav").status)

grade(check)
