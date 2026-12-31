# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import api

line = {"input": "One sentence to say. Then another one.", "seed": 7}
for kind in ("wav", "m4a", "pcm"):
    api("POST", "/v1/audio/speech", line | {"response_format": kind}).saved(f"line.{kind}")
api("POST", "/v1/tts", {"text": line["input"], "seed": 7}).saved("alias.wav")
