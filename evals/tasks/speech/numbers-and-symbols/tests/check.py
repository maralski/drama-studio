# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
from studio import grade

# How a listener may write what each line says. Apple's often leaves out a time's colon.
HEARD = [
    ["Captain Reyes logged 47 crates at pier 12 before dawn."],
    ["The ticket cost $3.50, and 25% of the seats were empty.", "The ticket cost three dollars and fifty cents, and twenty-five percent of the seats were empty."],
    ["Dr. Patel arrives at 3:45 p.m. on March 3rd, 2026.", "Doctor Patel arrives at 3:45 PM on March 3rd, 2026.",
     "Dr. Patel arrives at 345 p.m. on March 3rd, 2026."],
    ["It was 5°C outside, so we drove 120 km without the roof.", "It was five degrees Celsius outside, so we drove 120 kilometers without the roof."],
]

def check(g):
    for n, versions in enumerate(HEARD, 1): g.speech(f"{n}.wav", versions)

grade(check)
