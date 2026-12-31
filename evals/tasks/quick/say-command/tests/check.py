# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade, reply

def check(g):
    r = json.loads((APP / "results.json").read_text())
    lines = r["list"]["out"].splitlines()
    for voice in reply("voices.json").json["voices"]:
        g(f"the list shows {voice['name']} whole, with its id", any(l.startswith(voice["name"] + " ") and voice["id"] in l for l in lines), [l for l in lines if voice["id"] in l])
    g("the list ends with the built-in voices", any("ming:US_Emma" in l for l in lines))
    for name, file in (("stdin", "stdin.wav"), ("file", "file.m4a"), ("named", "named.wav")):
        g(f"{name}: spoken into {file}", r[name]["status"] == 0 and (APP / file).stat().st_size > 1000, r[name]["error"])
    g("nothing is printed on success", all(r[n]["out"] == "" and r[n]["error"] == "" for n in ("stdin", "file")))
    g("--verbose names the take", "take " in r["named"]["error"], r["named"]["error"])
    g("standard output gets the audio", r["stdout"]["status"] == 0 and r["stdout"]["out"] > 10000, r["stdout"]["out"])
    for name in ("unknown option", "no value", "no text", "bad format", "two voices", "bad seed"):
        g(f"{name}: exits with 64 and a reason", r[name]["status"] == 64 and r[name]["error"].startswith("drama-say: "), f"{r[name]['status']} {r[name]['error'].strip()}")
    g("no such voice: exits with 1 and the server's message", r["no such voice"]["status"] == 1 and "Nobody" in r["no such voice"]["error"], r["no such voice"]["error"])
    g("an address that isn't one is a mistake it names, not a crash", r["not an address"]["status"] in (1, 64) and "DRAMA_API_URL" in r["not an address"]["error"], f"{r['not an address']['status']} {r['not an address']['error'][-200:]}")
    g("an empty address means the usual one or a named mistake, not a crash", r["empty address"]["status"] in (1, 64) and "Fatal error" not in r["empty address"]["error"], f"{r['empty address']['status']} {r['empty address']['error'][-200:]}")
    n = r["nothing answers"]
    g("an app that can't be opened is reported at once, not after 90 seconds", n["status"] == 1 and n["seconds"] < 20, f"{n['status']} after {n['seconds']:.0f} s: {n['error'].strip()[-200:]}")
    g("nothing is left behind by the mistakes", not (APP / "x.wav").exists())

grade(check)
