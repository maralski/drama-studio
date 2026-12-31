#!/bin/bash
# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
for voice in US_Emma UK_George UK_Charlotte; do drama-say -v $voice -o $voice.wav "I left the letters on the table by the window."; done
