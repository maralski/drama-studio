# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import api, events

text = "First sentence here. Second one, a little longer. Third."
stream = api("GET", "/v1/audio/speech/stream", query={"input": text, "seed": 3}).saved("events.txt")
api("POST", "/v1/audio/speech", {"input": text, "seed": 3, "stream": True, "response_format": "pcm"}).saved("stream.pcm")
done = events(stream.body)[-1][1]
api("GET", f"/v1/takes/{done['take_id']}").saved("take.json")
