# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

# What each answer must be: its status, and words its message must hold.
WANT = {
    "not JSON": (400, ["not valid JSON"]), "no input": (400, ["input"]), "input is a number": (400, ["input", "wrong type"]),
    "seed is text": (400, ["seed"]), "seed is negative": (400, ["seed"]), "seed is too large": (400, ["seed"]),
    "unknown format": (400, ["response_format", "wav"]), "unknown voice": (400, ["Nobody"]), "unknown engine": (400, ["nope", "drama3", "ming"]),
    "not a language": (400, ["language"]), "voice and character": (400, ["can't be combined"]), "character without a description": (400, ["description"]),
    "Ming voice on Drama 3": (400, ["US_Emma", "Ming"]), "speaker numbers with a gap": (400, ["without gaps"]), "take that never was": (404, ["take"]),
    "clip that is not there": (400, ["references[0]", "/nowhere/clip.wav"]), "stream without input": (400, ["input"]),
    "scene without a character": (400, ["character"]), "wrong method": (405, []), "no such route": (404, []),
}

def check(g):
    answers = json.loads((APP / "answers.json").read_text())
    for name, (status, words) in WANT.items():
        a = answers[name]
        g(f"{name}: {status}, naming the mistake", a["status"] == status and all(w in a["text"] for w in words), f"{a['status']} {a['text'].strip()}")
        g(f"{name}: one line of plain text", len(a["text"].strip().splitlines()) == 1 and "text/plain" in a["headers"].get("content-type", ""), a["headers"].get("content-type"))
    g("a wrong method is told the right one", "POST" in answers["wrong method"]["headers"].get("allow", ""))

grade(check)
