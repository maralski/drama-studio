# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import base64, json, subprocess
from urllib.parse import quote
from studio import APP, api

WORDS = "The quick brown fox jumps over the lazy dog."
subprocess.run(["say", "-o", "clip.wav", "--data-format=LEI16@44100", WORDS], check=True)
clip = (APP / "clip.wav").read_bytes()
ids = {}
def add(key, name, **audio): ids[key] = api("POST", "/v1/voices", {"name": name, "transcript": WORDS} | audio).saved(f"add-{key}.json").json.get("id")

add("narrator", "Narrator", audio_base64=base64.b64encode(clip).decode())
add("twin-1", "Twin", audio_path=str(APP / "clip.wav"))
form = b"".join(b'--b0\r\nContent-Disposition: form-data; name="%s"%s\r\n\r\n%s\r\n' % part for part in (
    (b"name", b"", b"Twin"), (b"transcript", b"", WORDS.encode()), (b"file", b'; filename="take 1; final.wav"', clip))) + b"--b0--\r\n"
ids["twin-2"] = api("POST", "/v1/voices", form, {"Content-Type": "multipart/form-data; boundary=b0"}).saved("add-twin-2.json").json.get("id")
add("slash", "AC/DC", audio_path=str(APP / "clip.wav"))
add("emoji", "Zoë 🎭", audio_path=str(APP / "clip.wav"))
for name in ("Narrator", "AC/DC", "Zoë 🎭", ids["twin-2"]):
    api("POST", "/v1/audio/speech", {"input": "Hello.", "voice": name}).saved(f"say-{list(ids)[list(ids.values()).index(name)] if name in ids.values() else name.split()[0].replace('/', '-')}.wav")
api("GET", "/v1/voices").saved("before.json")
for key, name in (("twin", "Twin"), ("slash", "AC/DC"), ("emoji", "Zoë 🎭"), ("nobody", "Nobody"), ("narrator", ids["narrator"])):
    api("DELETE", "/v1/voices/" + quote(name, safe="")).saved(f"delete-{key}.txt")
api("GET", "/v1/voices").saved("after.json")
(APP / "ids.json").write_text(json.dumps(ids))
