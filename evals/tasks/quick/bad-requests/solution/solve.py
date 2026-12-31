# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

def speech(**fields): return ("POST", "/v1/audio/speech", {"input": "Hi there."} | fields)
CASES = {
    "not JSON": ("POST", "/v1/audio/speech", "{input: hi}"),
    "no input": ("POST", "/v1/audio/speech", {}),
    "input is a number": speech(input=3),
    "seed is text": speech(seed="abc"),
    "seed is negative": speech(seed=-1),
    "seed is too large": ("POST", "/v1/audio/speech", '{"input": "Hi there.", "seed": 99999999999999999999999}'),
    "unknown format": speech(response_format="flac"),
    "unknown voice": speech(voice="Nobody"),
    "unknown engine": speech(model="nope"),
    "not a language": speech(language="english!"),
    "voice and character": speech(voice="US_Emma", character={"name": "A", "description": "old"}),
    "character without a description": speech(character={"name": "A"}),
    "Ming voice on Drama 3": speech(voice="US_Emma", model="drama3"),
    "speaker numbers with a gap": speech(speaker_voices={"0": "a", "2": "b"}),
    "take that never was": speech(previous_takes=[{"take_id": "00000000-0000-0000-0000-000000000000"}]),
    "clip that is not there": speech(references=[{"audio_path": "/nowhere/clip.wav", "text": "Hi."}]),
    "stream without input": ("GET", "/v1/audio/speech/stream", None),
    "scene without a character": ("GET", "/v1/audio/speech/stream?input=Hi&character_scene=a%20tavern", None),
    "wrong method": ("GET", "/v1/audio/speech", None),
    "no such route": ("GET", "/v1/nothing", None),
}
answers = {}
for name, (method, path, body) in CASES.items():
    r = api(method, path, body)
    answers[name] = {"status": r.status, "text": r.text[:400], "headers": r.headers}
(APP / "answers.json").write_text(json.dumps(answers, indent=1))
