# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

WRITTEN = "Dr. Nguyen takes the SQL course in Leicester, not in Leicestershire."
SPOKEN = "Doctor Win takes the sequel course in Lester, not in Leicestershire."

def check(g):
    r = json.loads((APP / "results.json").read_text())
    g("the event stream speaks the respelled words, and only whole words", r["events"] == SPOKEN, r["events"])
    g("live text does too", r["live"] == SPOKEN, r["live"])
    g("drama-say does too, and its take remembers the line as written", r["say"]["text"] == SPOKEN and r["say"]["input"] == WRITTEN, r["say"])
    g("apply_pronunciation=false speaks it as written", r["off"] == WRITTEN, r["off"])

grade(check)
