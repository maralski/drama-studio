# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import APP, Heard, grade, reply, words

def plain(text):
    """Its words without the numbers. The ear writes "$129.99" for some good takes of this price; `prices` grades digits."""
    return [w for w in words(text.replace("a.m.", "am").replace("&", "and")) if w.isalpha()]

def check(g):
    refused = {seed: reply(f"{seed}.wav").text[:120] for seed in range(1, 9) if reply(f"{seed}.wav").status != 200}
    g("no take is refused", not refused, refused)
    heard = {seed: Heard(f"{seed}.wav").text for seed in range(1, 9) if seed not in refused}
    script = plain((APP / "script.txt").read_text())
    wrong = {seed: text for seed, text in heard.items() if plain(text) != script}
    g("every word is heard, and no other", not wrong, wrong)

grade(check)
