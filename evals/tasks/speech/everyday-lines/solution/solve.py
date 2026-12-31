# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

for n, (_, line) in enumerate(json.loads((APP / "lines.json").read_text())):
    api("POST", "/v1/audio/speech", {"input": line, "seed": 7, "voice": ["US_Emma", "UK_George"][n % 2]}).saved(f"{n}.wav")
