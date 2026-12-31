# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

captain = {"name": "Captain", "description": "gravelly old male voice", "scene": "a storm-battered tavern"}
def speak(**body):
    r = api("POST", "/v1/audio/speech", body)
    return r.headers.get("x-drama-take-id"), r
first, _ = speak(input="Ye want to know? Pray ye never find out.", character=captain)
second, _ = speak(note="angrier", previous_takes=[{"take_id": first}])
third, _ = speak(note="whispered", previous_takes=[{"take_id": second}])
takes = {name: api("GET", f"/v1/takes/{i}").json for name, i in (("first", first), ("second", second), ("third", third))}
for n in range(20): last, _ = speak(input=f"Line number {n}.")
_, forgotten = speak(note="softer", previous_takes=[{"take_id": first}])
(APP / "results.json").write_text(json.dumps({"ids": [first, second, third], "takes": takes, "last": api("GET", f"/v1/takes/{last}").status,
    "gone": api("GET", f"/v1/takes/{first}").status, "forgotten": {"status": forgotten.status, "text": forgotten.text[:300]}}, indent=1))
