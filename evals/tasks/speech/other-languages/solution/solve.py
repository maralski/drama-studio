# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, api

for language, line in json.loads((APP / "lines.json").read_text()).items(): api("POST", "/v1/audio/speech", {"input": line, "seed": 1}).saved(f"{language}.wav")
