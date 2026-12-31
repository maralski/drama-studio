# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, HOME, grade, reply

def check(g):
    ids = json.loads((APP / "ids.json").read_text())
    for key in ids: g(f"{key}: added", reply(f"add-{key}.json").status == 201, reply(f"add-{key}.json").text[:200])
    g("the upload keeps its whole file name", reply("add-twin-2.json").json["source_file"] == "take 1; final.wav", reply("add-twin-2.json").json.get("source_file"))
    before = reply("before.json").json["voices"]
    g("all five are listed", sorted(v["name"] for v in before) == sorted(["Narrator", "Twin", "Twin", "AC/DC", "Zoë 🎭"]), [v["name"] for v in before])
    for name in ("Narrator", "AC-DC", "Zoë", "twin-2"): g(f"{name}: speaks", reply(f"say-{name}.wav").status == 200, reply(f"say-{name}.wav").status)
    twin = reply("delete-twin.txt")
    g("a name two voices have deletes neither, and says so", twin.status == 400 and "Twin" in twin.text and "more than one" in twin.text.lower(), f"{twin.status} {twin.text}")
    for key in ("slash", "emoji", "narrator"): g(f"{key}: deleted", reply(f"delete-{key}.txt").status == 200, f"{reply(f'delete-{key}.txt').status} {reply(f'delete-{key}.txt').text}")
    g("a voice that isn't there gets 404", reply("delete-nobody.txt").status == 404)
    left = [v["id"] for v in reply("after.json").json["voices"]]
    g("the twins are left", sorted(left) == sorted([ids["twin-1"], ids["twin-2"]]), left)
    g("and so are their files, alone", len(list((HOME / "Voices").glob("*.json"))) == 2, [f.name for f in (HOME / "Voices").iterdir()])

grade(check)
