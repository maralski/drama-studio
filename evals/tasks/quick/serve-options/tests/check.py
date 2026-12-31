# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

NAMED = {"port abc": "--port", "port 70000": "--port", "unknown option": "--voice", "port without a number": "--port", "voices without a folder": "--voices",
         "voices then an option": "--voices", "engine nope": "--engine", "extra word": "loudly", "no command": "usage", "unknown command": "usage", "port taken": "in use"}

def check(g):
    results = json.loads((APP / "results.json").read_text())
    for name, word in NAMED.items():
        r = results[name]
        g(f"{name}: refused, saying why", r["status"] not in (0, "started") and word in r["output"], f"{r['status']} {r['output'].strip()[:200]}")
    g("help lists the options", results["help"]["status"] == 0 and all(o in results["help"]["output"] for o in ("--port", "--voices", "--engine", "--no-token")), results["help"]["output"])

grade(check)
