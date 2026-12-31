# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
"""report.py JOB [--expect 0]: one line for each trial of a Harbor job, with the checks that failed. Exits 1 unless every trial got the expected reward."""
import json, sys
from datetime import datetime
from pathlib import Path

job, expected = Path(sys.argv[1]), float(sys.argv[sys.argv.index("--expect") + 1]) if "--expect" in sys.argv else 1.0
good, rows = 0, []
for file in sorted(job.glob("*/result.json")):
    result, folder = json.loads(file.read_text()), file.parent
    rewards = ((result.get("verifier_result") or {}).get("rewards") or {})
    problem = (result.get("exception_info") or {}).get("exception_message", "")
    reward = rewards.get("reward")
    good += reward == expected
    seconds = (datetime.fromisoformat(result["finished_at"]) - datetime.fromisoformat(result["started_at"])).total_seconds()
    checks = folder / "verifier/checks.json"
    failed = [c for c in json.loads(checks.read_text()) if not c["holds"]] if checks.exists() else []
    metrics = ", ".join(f"{k} {v:g}" for k, v in rewards.items() if k != "reward")
    rows.append((reward == expected, f"{'pass' if reward == 1 else 'FAIL' if reward == 0 else 'none'}  {result['task_name'].split('/')[-1]:24} {seconds:6.1f} s  {metrics}".rstrip(), failed, problem, folder))
for ok, line, failed, problem, folder in rows:
    print(line)
    if expected == 1:
        for c in failed: print(f"        {c['check']}: {c['detail'][:300]}")
    if problem: print("        " + problem.strip().splitlines()[-1][:300])
print(f"{good} of {len(rows)} trials got the reward {expected:g}. Details in {job}")
sys.exit(0 if rows and good == len(rows) else 1)
