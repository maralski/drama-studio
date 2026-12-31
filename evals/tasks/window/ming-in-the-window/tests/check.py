# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import re
from studio import APP, grade

def check(g):
    heard = g.speech("window.wav", ["The harbor lights came on at dusk, and the first boats turned for home.", "The harbor lights came on at dusk, and the 1st boats turned for home."])
    label = re.search(r"\| (Take 1 · ([\d.]+) s[^|]*)\|", (APP / "window.txt").read_text())
    g("the take is listed with its length", heard and label and abs(heard.seconds - float(label[2])) < 0.06, label and label[1])
    g("its words were checked", label and "unchecked" not in label[1], label and label[1])
    g.speech("say.wav", "Two more boats came in after dark.")

grade(check)
