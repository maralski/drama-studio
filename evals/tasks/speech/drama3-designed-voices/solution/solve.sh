#!/bin/bash
# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
drama-say -e drama3 --seed 3 --character "Tobias: an old man with a very deep, gravelly voice, slow and tired" -o man.wav "I have never seen the sea this calm before."
drama-say -e drama3 --seed 3 --character "Pip: a cheerful little girl with a high, bright voice" -o girl.wav "I have never seen the sea this calm before."
