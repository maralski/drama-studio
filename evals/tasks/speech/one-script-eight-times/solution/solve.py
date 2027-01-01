# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import APP, api

for seed in range(1, 9): api("POST", "/v1/audio/speech", {"input": (APP / "script.txt").read_text(), "seed": seed}).saved(f"{seed}.wav")
