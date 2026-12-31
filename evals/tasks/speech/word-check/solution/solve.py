# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess
from studio import APP

LINES = [
    "The ferry leaves at seven, and it never waits.", "She hid the key under the third stone.", "Turn left at the bridge and follow the river north.", "We counted forty boats before the rain began.",
    "My grandfather built this table from a single oak.", "The doctor said that she could travel in May.", "Nobody told the children why the music stopped.", "He paid nineteen dollars for a broken clock.",
]
WRONG = [
    (0, "The ferry leaves at eleven, and it never waits."), (1, "She hid the key under the first stone."), (2, "Turn right at the bridge and follow the river north."), (3, "We counted forty boats before the rain."),
    (4, "My grandfather built this lovely table from a single oak."), (5, "The doctor said that she could not travel in May."), (6, "Nobody told the children the children why the music stopped."), (7, "He paid ninety dollars for a broken clock."),
    (0, "The ferry never leaves at seven, and it waits."), (1, "Turn left at the bridge and follow the river north."),
]
for n, line in enumerate(LINES):
    subprocess.run(["say", "-v", ("Daniel", "Samantha")[n % 2], "-o", f"{n}.wav", "--data-format=LEI16@44100", line], check=True)
results = []
for n, text, expected in [(n, line, "accepted") for n, line in enumerate(LINES)] + [(n, line, "rejected") for n, line in WRONG]:
    done = subprocess.run(["drama", "check-words", f"{n}.wav", text, expected], capture_output=True, text=True)
    results.append({"said": LINES[n], "checked against": text, "expected": expected, "status": done.returncode, "output": done.stdout, "error": done.stderr[-300:]})
(APP / "results.json").write_text(json.dumps(results, indent=1))
