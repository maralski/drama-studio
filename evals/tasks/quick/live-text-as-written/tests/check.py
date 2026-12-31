# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import APP, events, grade, reply

def check(g):
    spoken = {}
    for kind, count in (("", 12), ("-dialogue", 6)):
        found = events((APP / f"live{kind}.txt").read_bytes())
        live = spoken[kind] = [d["text"] for n, d in found if n == "sentence"]
        whole = [d["text"] for n, d in events(reply(f"whole{kind}.txt").body) if n == "sentence"]
        g(f"live{kind}: the script was spoken", len(whole) >= count, whole)
        g(f"live{kind}: line by line gives the same sentences", live == whole, f"live {live} whole {whole}")
        g(f"live{kind}: the session ends with done", found[-1][0] == "done", found[-1])
    for part in ("$3.50 per jar", "2.5 euros", "[heavy; deflated sadness] Nobody", "3.1 is out!", "0.75 at first and 1.25 later", "[laughs softly; then stops] That was close."):
        g(f"\"{part}\" stays in one piece", any(part in s for s in spoken[""]), spoken[""])
    g("each whispered sentence is whispered, and nothing after it", [s for s in spoken[""] if "whisper" in s] == [f"<whisper>{s}</whisper>" for s in ("Don't move.", "It can hear us!", "One more time.", "Please?")], spoken[""])
    g("the last words are spoken without a full stop", spoken[""][-1:] == ["Then it stopped"], spoken[""][-1:])
    g("a speaker keeps the turn until the next one", [s[:13] for s in spoken["-dialogue"]] == ["<|speaker:0|>"] * 2 + ["<|speaker:1|>"] * 3 + ["<|speaker:0|>"], spoken["-dialogue"])

grade(check)
