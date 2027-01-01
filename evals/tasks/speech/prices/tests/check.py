# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, re
from studio import APP, Heard, grade, reply

TENS = dict(zip("twenty thirty forty fifty sixty seventy eighty ninety".split(), "23456789"))
ONES = dict(zip("one two three four five six seven eight nine".split(), "123456789"))

def digits(text):
    """Its digits in a row. The ear may write cents in words: "$7,350, and seventy five cents"."""
    text = re.sub(rf"\b({'|'.join(TENS)})(?:[ -]({'|'.join(ONES)}))?\b", lambda m: TENS[m[1]] + ONES.get(m[2], "0"), text.lower())
    return "".join(re.findall(r"\d", text))

def check(g):
    g.everyday(least=0.95)
    wrong = {}
    for n, (_, line) in enumerate(json.loads((APP / "lines.json").read_text())):
        if reply(f"{n}.wav").status != 200: continue
        # "$1,450.50", "1450 dollars 50" and "1,450 dollars and 50 cents" are all the same amount.
        heard = Heard(f"{n}.wav").text
        if digits(line) not in digits(heard): wrong[line] = heard
    g("every spoken price is heard to the cent", not wrong, wrong)

grade(check)
