# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import APP, api

api("POST", "/v1/audio/speech", {"input": (APP / "script.txt").read_text(), "voice": "US_Emma"}).saved("cues.wav")
