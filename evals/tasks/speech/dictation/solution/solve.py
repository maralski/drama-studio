# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import base64, json, threading, time, wave
from studio import APP, connect, token

LINES = (APP / "script.txt").read_text().splitlines()
line = connect()
line.putrequest("POST", "/v1/audio/speech/live?voice=US_Emma")
for name, value in (("Authorization", f"Bearer {token()}"), ("Accept", "text/event-stream"), ("Transfer-Encoding", "chunked")): line.putheader(name, value)
line.endheaders()
start, times, wire = time.monotonic(), {}, line.sock   # http.client lets go of its socket once the answer starts
sounded = threading.Event()

def write():
    for text in LINES:
        if text == LINES[-1]: sounded.wait(180)   # on a busy Mac the first sentence takes longer than the other lines
        data = (text + "\n").encode(); wire.sendall(b"%x\r\n%s\r\n" % (len(data), data)); times["last line sent"] = time.monotonic() - start
        time.sleep(3)
    wire.sendall(b"0\r\n\r\n")
writer = threading.Thread(target=write); writer.start()
answer, sound, sentences, event = None, b"", [], ""
time.sleep(0.5); answer = line.getresponse()
for row in answer:
    row = row.decode().strip()
    if row.startswith("event: "): event = row[7:]
    if row.startswith("data: ") and event == "audio":
        times.setdefault("first sound", time.monotonic() - start); sounded.set(); sound += base64.b64decode(row[6:])
    if row.startswith("data: ") and event == "sentence": sentences.append(json.loads(row[6:])["text"])
writer.join()
times |= {"end": time.monotonic() - start, "last event": event}
with wave.open(str(APP / "dictation.wav"), "wb") as f: f.setnchannels(1); f.setsampwidth(2); f.setframerate(44100); f.writeframes(sound)
(APP / "times.json").write_text(json.dumps(times | {"sentences": sentences}, indent=1))
