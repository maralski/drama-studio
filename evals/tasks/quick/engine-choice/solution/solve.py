# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

def speak(**body):
    r = api("POST", "/v1/audio/speech", {"input": "A line to speak."} | body)
    return {"status": r.status, "engine": r.headers.get("x-drama-engine"), "take": r.headers.get("x-drama-take-id"), "notices": json.loads(r.headers.get("x-drama-notices", "[]")),
            "frames": r.headers.get("x-drama-frames"), "text": r.text[:300] if r.status != 200 else ""}
results = {"models": api("GET", "/v1/models").json["data"], "voices": api("GET", "/v1/voices").json["built_in"]}
for model in ("drama3", "ming", "fishaudio/drama-3", "inclusionAI/Ming-3.0-tts-0.5B", "Drama 3", "Ming", "tts-1"): results[model] = speak(model=model)
results["none"] = speak()
results["george"] = speak(voice="UK_George", model="ming")
results["george by key"] = speak(voice="ming:UK_George", model="ming")
results["retake"] = speak(input="A line to speak.", note="angrier", previous_takes=[{"take_id": results["george"]["take"]}])
results["cues"] = speak(input="[laughs] Hello there. <whisper>Quiet now.</whisper> [icy calm] Go.", model="ming")
results["flat"] = speak(model="ming", expressiveness=0.1)
(APP / "results.json").write_text(json.dumps(results, indent=1))
