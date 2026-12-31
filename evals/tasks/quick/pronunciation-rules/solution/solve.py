# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess
from studio import APP, HOME, api, events

RULES = {"Leicester": "Lester", "Dr. Nguyen": "Doctor Win", "SQL": "sequel"}
(HOME / "pronunciation.json").write_text(json.dumps({"rules": [{"match": m, "sayAs": s, "wholeWord": True, "caseSensitive": False} for m, s in RULES.items()]}))
LINE = "Dr. Nguyen takes the SQL course in Leicester, not in Leicestershire."
def spoken(body): return " ".join(d["text"] for n, d in events(body) if n == "sentence")
results = {
    "events": spoken(api("GET", "/v1/audio/speech/stream", query={"input": LINE}).body),
    "live": spoken(api("POST", "/v1/audio/speech/live", (LINE + "\n").encode(), {"Accept": "text/event-stream"}).body),
    "off": spoken(api("GET", "/v1/audio/speech/stream", query={"input": LINE, "apply_pronunciation": "false"}).body),
}
subprocess.run(["drama-say", "-o", "line.wav", "--verbose", LINE], check=True, stderr=open(APP / "say.txt", "w"))
take = (APP / "say.txt").read_text().split("take ")[1].split()[0]
results["say"] = api("GET", f"/v1/takes/{take}").json
(APP / "results.json").write_text(json.dumps(results, indent=1))
