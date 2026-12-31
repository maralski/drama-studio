# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade, reply

def check(g):
    answer = reply("cues.wav")
    g("Drama 3 made it, with nothing left out", answer.headers.get("x-drama-engine") == "drama3" and "x-drama-notices" not in answer.headers, answer.headers.get("x-drama-notices", answer.status))
    heard = g.speech("cues.wav", "You should have seen his face. Please don't tell anyone that I said so. Now, everybody back to work!", least=0.95)
    if not heard: return
    whisper, before, after = (heard.span(phrase) for phrase in ("don't tell anyone that I said so", "you should have seen his face", "everybody back to work"))
    if g("all three sentences are heard whole", whisper and before and after, heard.text):
        g("the whisper is whispered: it has less of a pitch than the rest", heard.voiced(*whisper) < 0.6 * min(heard.voiced(*before), heard.voiced(*after)),
          f"{heard.voiced(*whisper):.2f} of it is voiced; {heard.voiced(*before):.2f} before and {heard.voiced(*after):.2f} after")

grade(check)
