# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess, time
from studio import APP, api, connect, token

long = connect()
long.request("POST", "/v1/audio/speech", json.dumps({"input": "This is a long line that keeps the studio busy for a while. " * 12, "stream": True}),
             {"Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
answer = long.getresponse(); answer.read(4096)
api("POST", "/v1/audio/speech", {"input": "Me too."}).saved("second.txt")
said = subprocess.run(["drama-say", "-o", "never.wav", "Me too."], capture_output=True, text=True)
(APP / "say.json").write_text(json.dumps({"status": said.returncode, "error": said.stderr}))
subprocess.run(["say", "-o", "clip.wav", "--data-format=LEI16@44100", "The quick brown fox jumps over the lazy dog."], check=True)
start = time.monotonic()
api("POST", "/v1/voices", {"name": "Fox", "transcript": "The quick brown fox jumps over the lazy dog.", "audio_path": str(APP / "clip.wav")}).saved("voice.txt")
(APP / "voice-seconds.txt").write_text(str(time.monotonic() - start))
api("GET", "/v1/health", bearer="").saved("busy.json")
answer.close(); long.close()
start = time.monotonic()
while time.monotonic() - start < 10:
    after = api("POST", "/v1/audio/speech", {"input": "Now me."})
    if after.status == 200: break
    time.sleep(0.2)
after.saved("after.wav")
(APP / "freed.txt").write_text(str(time.monotonic() - start))
