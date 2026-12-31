# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess
from studio import APP, api

LINES = json.loads((APP / "lines.json").read_text())
WORDS = "The lighthouse keeper climbed the stairs every evening to light the lamp."
subprocess.run(["say", "-v", "Daniel", "-o", "clip.wav", "--data-format=LEI16@44100", WORDS], check=True)
api("POST", "/v1/voices", {"name": "Daniel", "transcript": WORDS, "audio_path": str(APP / "clip.wav")})
VOICES = {"built-in": {"voice": "US_Emma"}, "cloned": {"voice": "Daniel"}, "designed": {"character": {"name": "Design", "description": "gravelly old male voice, weathered and slow"}}}
for voice, chosen in VOICES.items():
    for seed in (11, 22):
        for n, line in enumerate(LINES): api("POST", "/v1/audio/speech", {"input": line, "seed": seed} | chosen).saved(f"{voice}-{seed}-{n}.wav")
