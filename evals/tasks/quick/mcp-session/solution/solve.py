# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess, time
from studio import APP, api, until

WORDS = "The quick brown fox jumps over the lazy dog."
subprocess.run(["say", "-o", "clip.wav", "--data-format=LEI16@44100", WORDS], check=True)
server = subprocess.Popen(["drama-mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
answers, last = {}, 0

def send(message): server.stdin.write((message if isinstance(message, str) else json.dumps(message)) + "\n"); server.stdin.flush()
def ask(name, method, params=None):
    global last
    last += 1
    send({"jsonrpc": "2.0", "id": last, "method": method} | ({"params": params} if params is not None else {}))
    answers[name] = json.loads(server.stdout.readline())
    return answers[name].get("result", {})
def call(step, tool, **arguments): return ask(step, "tools/call", {"name": tool, "arguments": arguments}).get("structuredContent", {})

ask("hello", "initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "eval", "version": "1"}})
send({"jsonrpc": "2.0", "method": "notifications/initialized"})
ask("ping", "ping")
ask("tools", "tools/list")
call("status", "studio_status")
voice = call("add", "add_voice", audio_path=str(APP / "clip.wav"), transcript=WORDS, name="Fox")
call("voices", "list_voices")
take = call("speak", "synthesize_speech", text="A line to speak. And one more.", voice="Fox", output_path=str(APP / "out/line.wav"))
call("retake", "retake_with_note", take_id=take["take_id"], note="angrier", output_path=str(APP / "out/retake.wav"))

def busy(): return api("GET", "/v1/health", bearer="").json["busy"]
last += 1
send({"jsonrpc": "2.0", "id": last, "method": "tools/call", "params": {"name": "synthesize_speech", "arguments": {
    "text": "A long line that the client gives up on. " * 60, "output_path": str(APP / "out/given-up.wav")}}})
until(busy, "the long line to start", 20)
send({"jsonrpc": "2.0", "method": "notifications/cancelled", "params": {"requestId": last, "reason": "the user stopped it"}})
start = time.monotonic()
call("status after cancelling", "studio_status")
until(lambda: not busy(), "the studio to be free", 60)
answers["seconds to stop"] = time.monotonic() - start

call("delete", "delete_voice", id=voice["id"])
call("no text", "synthesize_speech", text="  ")
call("gone voice", "synthesize_speech", text="Hi.", voice="Fox", output_path=str(APP / "out/never.wav"))
call("no such tool", "sing")
ask("no such method", "tools/sing")
send("this is not JSON"); answers["not JSON"] = json.loads(server.stdout.readline())
server.stdin.close()
answers["exit"] = server.wait(timeout=10)
(APP / "session.json").write_text(json.dumps(answers, indent=1))
