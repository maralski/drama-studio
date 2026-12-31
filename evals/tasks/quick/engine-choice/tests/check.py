# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, grade

def check(g):
    r = json.loads((APP / "results.json").read_text())
    g("both engines are listed, one of them selected", [m["engine"] for m in r["models"]] == ["drama3", "ming"] and [m["selected"] for m in r["models"]].count(True) == 1, r["models"])
    for model, engine in (("drama3", "drama3"), ("ming", "ming"), ("fishaudio/drama-3", "drama3"), ("inclusionAI/Ming-3.0-tts-0.5B", "ming"), ("Drama 3", "drama3"), ("Ming", "ming"), ("tts-1", "drama3"), ("none", "drama3")):
        g(f"{model}: {engine} speaks", r[model]["status"] == 200 and r[model]["engine"] == engine, r[model])
    g("only Drama 3 reports frames", r["drama3"]["frames"] and not r["ming"]["frames"])
    g("the built-in voices name their engine", len(r["voices"]) > 200 and all(v["voice"] == f"{v['engine']}:{v['name']}" for v in r["voices"]), r["voices"][:1])
    for name in ("george", "george by key"): g(f"{name}: speaks on Ming", r[name]["status"] == 200 and r[name]["engine"] == "ming", r[name])
    g("a retake stays on the engine of its take", r["retake"]["status"] == 200 and r["retake"]["engine"] == "ming", r["retake"])
    said = " ".join(r["cues"]["notices"])
    g("what Ming can't perform is said, and only that", r["cues"]["status"] == 200 and "<whisper>" in said and "[icy calm]" in said and "[laughs]" not in said, r["cues"]["notices"])
    g("an expressiveness Ming ignores is said", len(r["flat"]["notices"]) == 1 and "xpressiveness" in r["flat"]["notices"][0], r["flat"]["notices"])

grade(check)
