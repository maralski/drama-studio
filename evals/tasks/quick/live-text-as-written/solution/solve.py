# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import os, time
from studio import APP, api, connect, token

for file in ("script.txt", "dialogue.txt"):
    script = (APP / file).read_text().splitlines()
    line = connect()
    line.putrequest("POST", "/v1/audio/speech/live")
    for name, value in (("Authorization", f"Bearer {token()}"), ("Accept", "text/event-stream"), ("Transfer-Encoding", "chunked")): line.putheader(name, value)
    line.endheaders()
    for text in script:
        data = (text + "\n").encode()
        line.send(b"%x\r\n%s\r\n" % (len(data), data)); time.sleep(0.1)
    line.send(b"0\r\n\r\n")
    kind = "-dialogue" if file == "dialogue.txt" else ""
    (APP / f"live{kind}.txt").write_bytes(line.getresponse().read())
    api("GET", "/v1/audio/speech/stream", query={"input": " ".join(script)}).saved(f"whole{kind}.txt")
