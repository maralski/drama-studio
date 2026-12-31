# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess
from studio import APP, HOME, api

WORDS = "The lighthouse keeper climbed the stairs every evening to light the lamp, and then he waited for the boats."
subprocess.run(["say", "-v", "Daniel", "-o", "clip.wav", "--data-format=LEI16@44100", WORDS], check=True)
api("POST", "/v1/voices", {"name": "Daniel", "transcript": WORDS, "audio_path": str(APP / "clip.wav")}).saved("added.json")
first = api("POST", "/v1/audio/speech", {"input": "Nobody expected the train to leave this early.", "voice": "Daniel", "model": "drama3", "seed": 5}).saved("first.wav")
api("POST", "/v1/audio/speech", {"note": "furious, shouting", "previous_takes": [{"take_id": first.headers["x-drama-take-id"]}], "seed": 5}).saved("retake.wav")
api("POST", "/v1/audio/speech", {"input": "The next one is due at noon.", "voice": "Daniel", "model": "ming", "seed": 5}).saved("ming.wav")
api("POST", "/v1/audio/speech", {"input": "The last one never came at all.", "voice": "Daniel", "model": "drama3", "seed": 5}).saved("back.wav")

[file] = (HOME / "Voices").glob("*.json")
voice, recording = json.loads(file.read_text()), file.with_suffix(".wav")
del voice["clipSampleCount"], voice["encodings"]["ming"]
file.write_text(json.dumps(voice)); recording.unlink()
api("POST", "/v1/audio/speech", {"input": "The harbor was quiet again by noon.", "voice": "Daniel", "model": "ming", "seed": 5}).saved("old-voice.wav")
(APP / "recreated.wav").write_bytes(recording.read_bytes())
