# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import re
from studio import APP, grade

def takes(tree): return re.findall(r"(Take \d · [\d.]+ s)", tree)

def check(g):
    before, offer, after = ((APP / f"{name}.txt").read_text() for name in ("before", "offer", "after"))
    g("two takes were made", len(set(takes(before))) == 2, takes(before))
    g("the app offers the work back", "Recover unsaved work?" in offer, offer[-800:])
    g("the script is back", "The ferry was late, and nobody knew why." in after)
    g("both takes are back, as long as they were", takes(after) == takes(before), takes(after))

grade(check)
