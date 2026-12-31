# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import base64
from studio import events, grade, reply

def check(g):
    r = reply("events.txt")
    g("the events come as an event stream", r.status == 200 and r.headers["content-type"] == "text/event-stream", r.headers["content-type"])
    found = events(r.body)
    names = [n for n, _ in found]
    g("audio, then its sentence, for each of three, then done", [n for i, n in enumerate(names) if n != "audio" or names[i - 1:i] != ["audio"]] == ["audio", "sentence"] * 3 + ["done"], names)
    sentences = [d for n, d in found if n == "sentence"]
    g("the sentences are the script's, in order", [s["text"] for s in sentences] == ["First sentence here.", "Second one, a little longer.", "Third."], sentences)
    g("they are numbered from 0", [s["index"] for s in sentences] == [0, 1, 2])
    done, pcm = found[-1][1], b"".join(base64.b64decode(d) for n, d in found if n == "audio")
    g("done counts the samples that were sent", len(pcm) == done["samples"] * 2, f"{len(pcm)} bytes, {done['samples']} samples")
    g("the sentence lengths add up to the take", abs(sum(s["seconds"] for s in sentences) - done["seconds"]) < 0.01, done["seconds"])
    g("the take id was in the headers before the audio", r.headers["x-drama-take-id"] == done["take_id"])
    g("raw PCM is announced as such", (r.headers["x-drama-sample-rate"], r.headers["x-drama-format"]) == ("44100", "pcm_s16le_mono"))
    chunks = reply("stream.pcm")
    g("chunked PCM holds as many whole samples", chunks.status == 200 and len(chunks.body) == done["samples"] * 2, len(chunks.body))
    take = reply("take.json")
    g("the take can be fetched", take.status == 200 and take.json["samples"] == done["samples"] and take.json["input"].startswith("First sentence here."), take.text[:200])

grade(check)
