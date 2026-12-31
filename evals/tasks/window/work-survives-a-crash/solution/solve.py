# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import os, signal, subprocess, time
from studio import APP, HOME, Window, api, until

w = Window(); w.shows("Preview mode uses placeholder tones")
w.type("The ferry was late, and nobody knew why."); w.press("Generate"); w.shows("Takes (1)"); w.shows("generated in")
w.press("Generate"); w.shows("Takes (2)"); w.shows("generated in", "before.txt")
until(lambda: len(list((HOME / "Recovery.dramaproj/audio").glob("*.wav"))) == 2, "both takes to be saved"); time.sleep(3)
os.kill(int(w.pid), signal.SIGKILL); time.sleep(1)
again = subprocess.Popen(["DramaStudio"], env=os.environ | {"DRAMA_PREVIEW_ENGINE": "1"}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    w = Window(again.pid)
    w.shows("Recover", "offer.txt", seconds=60)
    w.press("Recover"); w.shows("Takes (2)", "after.txt", seconds=30)
finally:
    again.terminate(); again.wait(20)
