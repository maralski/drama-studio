# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, subprocess
from studio import APP, grade, reply

TYPES = {"line.wav": "audio/wav", "line.m4a": "audio/mp4", "line.pcm": "audio/pcm", "alias.wav": "audio/wav"}

def check(g):
    for name, kind in TYPES.items():
        r = reply(name)
        g(f"{name}: spoken", r.status == 200, r.status)
        g(f"{name}: the content type says what it is", r.headers["content-type"].startswith(kind), r.headers["content-type"])
        samples, seconds = int(r.headers["x-drama-samples"]), float(r.headers["x-drama-seconds"])
        g(f"{name}: the headers agree on the length", abs(samples / 44100 - seconds) < 0.001, f"{samples} samples, {seconds} s")
        if name.endswith("pcm"):
            g(f"{name}: holds exactly those samples", len(r.body) == samples * 2, len(r.body))
            continue
        heard = json.loads(subprocess.run(["ear", str(APP / name), "--no-words"], capture_output=True, text=True, check=True).stdout)
        g(f"{name}: plays for that long", abs(heard["seconds"] - seconds) < 0.06, f"{heard['seconds']} s")
        g(f"{name}: is 44.1 kHz mono", (heard["rate"], heard["channels"]) == (44100, 1), f"{heard['rate']} Hz, {heard['channels']} channels")
        g(f"{name}: is not silent", heard["loudness"] > -45, heard["loudness"])

grade(check)
