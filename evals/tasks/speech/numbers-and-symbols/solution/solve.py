# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import subprocess
from studio import APP

for n, line in enumerate((APP / "script.txt").read_text().splitlines(), 1): subprocess.run(["drama-say", "-v", "US_Emma", "-o", f"{n}.wav", line], check=True)
