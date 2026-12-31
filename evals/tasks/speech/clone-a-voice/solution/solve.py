# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import subprocess
from studio import APP, api

WORDS = "The lighthouse keeper climbed the stairs every evening to light the lamp, and then he waited for the boats."
for name in ("Daniel", "Samantha"):
    subprocess.run(["say", "-v", name, "-o", f"clip-{name}.wav", "--data-format=LEI16@44100", WORDS], check=True)
    api("POST", "/v1/voices", {"name": name, "transcript": WORDS, "audio_path": str(APP / f"clip-{name}.wav")}).saved(f"added-{name}.json")
    subprocess.run(["drama-say", "-v", name, "-o", f"{name}.wav", "Nobody expected the train to leave this early."], check=True)
