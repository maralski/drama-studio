# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, statistics
from studio import APP, grade

def check(g):
    g.speech("stream.wav", (APP / "script.txt").read_text())
    runs = json.loads((APP / "runs.json").read_text())
    # Shares of the whole time, which hold on a slow or busy Mac too. The seconds are metrics, not checks.
    share = statistics.median(r["first sound"] / r["end"] for r in runs)
    g("the first sentence comes in the first half of the time", share < 0.5, [round(r["first sound"] / r["end"], 2) for r in runs])
    late = [sum(b[0] - a[0] > 0.05 for a, b in zip(r["pieces"], r["pieces"][1:])) for r in runs]
    g("the other four come one after another", min(late) >= 3, f"{late} waits between pieces")
    g.metric("first_sound_seconds", statistics.median(r["first sound"] for r in runs))
    g.metric("speed", statistics.median(r["seconds of sound"] / r["end"] for r in runs))

grade(check)
