# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, wave
from studio import APP, grade

TOOLS = {"synthesize_speech", "retake_with_note", "list_voices", "add_voice", "delete_voice", "studio_status"}

def check(g):
    a = json.loads((APP / "session.json").read_text())
    result = lambda name: a[name].get("result", {})
    value = lambda name: result(name).get("structuredContent", {})
    g("it greets with its protocol version", result("hello").get("protocolVersion") == "2025-06-18" and result("hello")["serverInfo"]["name"], a["hello"])
    g("it answers a ping", a["ping"].get("result") == {}, a["ping"])
    g("it lists its six tools, each with a schema", {t["name"] for t in result("tools")["tools"]} == TOOLS and all(t["inputSchema"]["type"] == "object" for t in result("tools")["tools"]))
    g("the status names the engine and the address", value("status").get("speech_engine") == "drama3" and value("status")["api_url"].startswith("http://127.0.0.1:"), value("status"))
    g("the new voice is listed", value("add").get("name") == "Fox" and any(v["id"] == value("add")["id"] for v in value("voices")["voices"]))
    for name in ("speak", "retake"):
        made = value(name)
        with wave.open(made["path"].replace("/private/tmp", "/tmp")) as f: seconds = f.getnframes() / f.getframerate()
        g(f"{name}: wrote the WAV it reports", abs(seconds - made["seconds"]) < 0.01 and made["samples"] == round(seconds * 44100), made)
    g("the retake is a take of its own", value("retake")["take_id"] != value("speak")["take_id"])
    g("a cancelled call gets no answer, writes no file and frees the studio", result("status after cancelling").get("structuredContent", {}).get("api_url")
      and a["seconds to stop"] < 5 and not (APP / "out/given-up.wav").exists(), f"{a['seconds to stop']:.1f} s; {a['status after cancelling']}")
    g("the voice was deleted", value("delete").get("deleted") == value("add")["id"], a["delete"])
    for name, word in (("no text", "text"), ("gone voice", "Fox")):
        g(f"{name}: the tool reports an error in words", result(name).get("isError") is True and word in result(name)["content"][0]["text"], a[name])
    g("no such tool: an error that names it", "sing" in json.dumps(a["no such tool"]) and ("error" in a["no such tool"] or result("no such tool").get("isError")), a["no such tool"])
    g("no such method: JSON-RPC's own error", a["no such method"].get("error", {}).get("code") == -32601, a["no such method"])
    g("not JSON: a parse error, and the session goes on to its end", a["not JSON"].get("error", {}).get("code") == -32700 and a["exit"] == 0, a["not JSON"])

grade(check)
