# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, os, subprocess, time
from studio import APP, api

WORDS = "The quick brown fox jumps over the lazy dog."
subprocess.run(["say", "-o", "clip.wav", "--data-format=LEI16@44100", WORDS], check=True)
for name in ("Ana", "Zoë 🎭", "渡辺 健", "👩🏽‍🚀 Ada of the Long Voyage"): api("POST", "/v1/voices", {"name": name, "transcript": WORDS, "audio_path": str(APP / "clip.wav")})
api("GET", "/v1/voices").saved("voices.json")
(APP / "script.txt").write_text("A line from a file.\n")

def run(*options, stdin="", **env):
    start = time.monotonic()
    done = subprocess.run(["drama-say", *options], input=stdin.encode(), capture_output=True, env=os.environ | env, timeout=200)
    return {"status": done.returncode, "out": done.stdout[:200000].decode(errors="replace") if "-" not in options else len(done.stdout), "error": done.stderr.decode(errors="replace"), "seconds": time.monotonic() - start}

results = {
    "list": run("--list-voices"), "stdin": run("-o", "stdin.wav", stdin="A line from standard input."), "file": run("-f", "script.txt", "-o", "file.m4a"),
    "stdout": run("-o", "-", "To standard output."), "named": run("-v", "Zoë 🎭", "-o", "named.wav", "--verbose", "In a voice."),
    "unknown option": run("--loud", "Hi."), "no value": run("-o"), "no text": run("-o", "x.wav", stdin="  \n"), "bad format": run("-o", "x.mp3", "Hi."),
    "two voices": run("-v", "Ana", "--character", "A: old", "-o", "x.wav", "Hi."), "bad seed": run("--seed", "-4", "-o", "x.wav", "Hi."),
    "no such voice": run("-v", "Nobody", "-o", "x.wav", "Hi."),
    "not an address": run("-o", "x.wav", "Hi.", DRAMA_API_URL="not an address"), "empty address": run("-o", "x.wav", "Hi.", DRAMA_API_URL=""),
    "nothing answers": run("-o", "x.wav", "Hi.", DRAMA_API_URL="http://127.0.0.1:9"),
}
(APP / "results.json").write_text(json.dumps(results, indent=1, ensure_ascii=False))
