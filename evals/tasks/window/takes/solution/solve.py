# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, shutil, time
from studio import APP, HOME, Window, api, until

w = Window()
w.shows("Preview mode uses placeholder tones", "start.txt")
w.type("The harbor lights came on at dusk. <whisper>Nobody saw it.</whisper>"); w.press("Generate")
w.shows("Takes (1)"); w.shows("generated in", "one.txt")
w.press("angry"); w.press("Retake")
w.shows("Takes (2)"); w.shows("generated in", "two.txt")
w.press("Delete Take 2"); w.shows("Delete this take?", "sure.txt"); w.press("Delete Take 2")
w.shows("Takes (1)", "deleted.txt")
saved = until(lambda: list((HOME / "Recovery.dramaproj/audio").glob("*.wav")), "the take to be saved")
shutil.copy(saved[0], APP / "take.wav")
w.type("This is a long line that keeps the studio busy for a while. " * 40); w.press("Generate")
until(lambda: api("GET", "/v1/health", bearer="").json["busy"], "the long take to start"); time.sleep(1)
api("POST", "/v1/audio/speech", {"input": "Me too."}).saved("meanwhile.txt")
start = time.monotonic(); w.menu("Speech", "Stop Generating"); w.idle()
(APP / "stop-seconds.txt").write_text(str(time.monotonic() - start))
time.sleep(1); w.shows("Generate", "stopped.txt")
api("POST", "/v1/audio/speech", {"input": "Now me."}).saved("after.wav")
