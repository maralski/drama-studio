# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import shutil, subprocess
from studio import APP, HOME, Window, until

w = Window(); w.shows("Generate")
w.type("The harbor lights came on at dusk, and the first boats turned for home."); w.press("Generate")
w.shows("Takes (1)", seconds=300); w.shows("generated in", "window.txt"); w.idle()
saved = until(lambda: list((HOME / "Recovery.dramaproj/audio").glob("*.wav")), "the take to be saved")
shutil.copy(saved[0], APP / "window.wav")
subprocess.run(["drama-say", "-o", "say.wav", "Two more boats came in after dark."], check=True)
