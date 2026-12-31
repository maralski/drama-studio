# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, os
from pathlib import Path
from studio import APP, HOME, grade, reply

def check(g):
    g("the voice was added", reply("voice.json").status == 201, reply("voice.json").text[:200])
    g("it is in the new folder", len(list(HOME.glob("Voices/*.json"))) == 1, sorted(p.name for p in HOME.iterdir()))
    g("the new folder's pronunciation rule is used", json.loads((APP / "spoken.json").read_text()) == ["A train to Lester."], (APP / "spoken.json").read_text())
    made = [m for m in json.loads((APP / "mcp.json").read_text()) if m.get("id") == 2][0]["result"]["structuredContent"]["path"]
    g("the MCP server writes to the new folder", Path(made).resolve().is_relative_to(HOME.resolve()) and Path(made).stat().st_size > 1000, made)
    usual = Path(os.environ["CFFIXED_USER_HOME"]) / "Library/Application Support/DramaStudio"
    g("the usual folder was never used", not usual.exists(), [str(p.relative_to(usual)) for p in usual.rglob("*")] if usual.exists() else "")

grade(check)
