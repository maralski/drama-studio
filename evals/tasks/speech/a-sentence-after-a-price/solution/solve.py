# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

for n, (_, line) in enumerate(json.loads((APP / "lines.json").read_text())):
    api("POST", "/v1/audio/speech", {"input": line, "voice": "UK_George", "seed": 7}).saved(f"{n}.wav")
