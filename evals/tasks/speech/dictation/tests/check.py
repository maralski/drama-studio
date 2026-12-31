# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

def check(g):
    g.speech("dictation.wav", (APP / "script.txt").read_text())
    times = json.loads((APP / "times.json").read_text())
    g("the first sentence sounds while the script is still being written", times["first sound"] < times["last line sent"], times)
    g("the session ends with done", times["last event"] == "done", times["last event"])

grade(check)
