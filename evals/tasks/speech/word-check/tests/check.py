# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

def check(g):
    results = json.loads((APP / "results.json").read_text())
    g("eighteen checks were made", len(results) == 18, len(results))
    for r in results: g(f"{r['expected']}: \"{r['checked against']}\"" + (f" for \"{r['said']}\"" if r["expected"] == "rejected" else ""), r["status"] == 0 and r["output"].startswith("{"), r["output"] + r["error"])

grade(check)
