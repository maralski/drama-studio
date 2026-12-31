# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, time, wave
from studio import APP, connect, token

SCRIPT = "The kettle whistled in the empty kitchen. Outside, fresh snow had covered the road. She put on her brother's coat and opened the door. Two sets of footprints led away from the house. Only one of them came back."
(APP / "script.txt").write_text(SCRIPT + "\n")
runs = []
for seed in (1, 2, 3):
    line = connect(); start = time.monotonic()
    line.request("POST", "/v1/audio/speech", json.dumps({"input": SCRIPT, "voice": "US_Emma", "stream": True, "response_format": "pcm", "seed": seed}), {"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    answer = line.getresponse(); sound, pieces = b"", []
    while piece := answer.read1(65536): sound += piece; pieces.append((time.monotonic() - start, len(sound) / 88200))
    runs.append({"first sound": pieces[0][0], "end": pieces[-1][0], "seconds of sound": len(sound) / 88200, "pieces": pieces})
with wave.open(str(APP / "stream.wav"), "wb") as f: f.setnchannels(1); f.setsampwidth(2); f.setframerate(44100); f.writeframes(sound)
(APP / "runs.json").write_text(json.dumps(runs))
