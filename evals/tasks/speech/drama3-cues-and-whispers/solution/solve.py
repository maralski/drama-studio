# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import api

api("POST", "/v1/audio/speech", {
    "input": "[laughs] You should have seen his face. <whisper>Please don't tell anyone that I said so.</whisper> Now, everybody back to work!",
    "character": {"name": "Mara", "description": "warm middle-aged woman, clear and lively"}, "seed": 7,
}).saved("cues.wav")
