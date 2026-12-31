# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, os, re, subprocess, time
from studio import APP, HOME, api, events

HOME.joinpath("Voices").rmdir()   # nothing is prepared for it
HOME.joinpath("pronunciation.json").write_text(json.dumps({"rules": [{"match": "Leicester", "sayAs": "Lester", "wholeWord": True, "caseSensitive": False}]}))
log = open(APP / "server.txt", "w")
server = subprocess.Popen(["drama", "serve", "--port", "0"], env=os.environ | {"DRAMA_PREVIEW_ENGINE": "1"}, stdout=log, stderr=log)
try:
    for _ in range(100):
        found = re.search(r"http://[\d.]+:\d+", (APP / "server.txt").read_text())
        if found: break
        time.sleep(0.1)
    os.environ["DRAMA_API_URL"] = found[0]
    subprocess.run(["say", "-o", "clip.wav", "--data-format=LEI16@44100", "The quick brown fox jumps over the lazy dog."], check=True)
    api("POST", "/v1/voices", {"name": "Fox", "transcript": "The quick brown fox jumps over the lazy dog.", "audio_path": str(APP / "clip.wav")}).saved("voice.json")
    stream = api("GET", "/v1/audio/speech/stream", query={"input": "A train to Leicester."})
    (APP / "spoken.json").write_text(json.dumps([d["text"] for n, d in events(stream.body) if n == "sentence"]))
    calls = [{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "eval", "version": "1"}}},
             {"jsonrpc": "2.0", "method": "notifications/initialized"},
             {"jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": {"name": "synthesize_speech", "arguments": {"text": "Hello there."}}}]
    done = subprocess.run(["drama-mcp"], input="".join(json.dumps(c) + "\n" for c in calls), capture_output=True, text=True, timeout=120)
    (APP / "mcp.json").write_text(json.dumps([json.loads(l) for l in done.stdout.splitlines()]))
finally:
    server.terminate(); server.wait()
