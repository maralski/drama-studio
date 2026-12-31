# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

def check(g):
    r = json.loads((APP / "results.json").read_text())
    first, second, third = r["ids"]
    takes = r["takes"]
    g("three takes, each with its own id", len({first, second, third}) == 3 and None not in r["ids"], r["ids"])
    g("every retake speaks the same line", {t["input"] for t in takes.values()} == {"Ye want to know? Pray ye never find out."}, [t["input"] for t in takes.values()])
    g("the note is a direction in the second take", "Direction: angrier" in takes["second"]["text"], takes["second"]["text"])
    g("the third is made after the first and the second", takes["third"]["previous_take_ids"] == [first, second], takes["third"]["previous_take_ids"])
    g("a take is kept with its audio codes", takes["first"]["frames"] > 0 and len(takes["first"]["codes_base64"]) > 100)
    g("the server keeps the latest takes", r["last"] == 200, r["last"])
    g("the twenty-first take back is gone", r["gone"] == 404, r["gone"])
    g("retaking it says that takes are forgotten, and how many are kept", r["forgotten"]["status"] == 404 and "20" in r["forgotten"]["text"], r["forgotten"])

grade(check)
