#!/bin/bash
# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
# Runs Drama Studio's evals with Harbor. See evals/README.md.
#   evals/run.sh                           every task: quick, then speech, then window
#   evals/run.sh quick                     the tasks that need no model
#   evals/run.sh speech -i 'clone-*' -k 3  some tasks, three times each; what follows the name goes to `harbor run`
#   evals/run.sh quick -a nop              an agent that does nothing: every task must fail, or its check would pass without the app
set -euo pipefail
main() {   # read whole before it starts, so an edit during a long run can't change it
cd "$(dirname "$0")/.."
if [ $# -eq 0 ]; then
  failed=0
  for config in quick speech window; do "$0" "$config" || failed=1; done
  exit $failed
fi
config=$1; shift
[ -f "evals/configs/$config.yaml" ] || { echo "There is no evals/configs/$config.yaml. Choose one of: $(ls evals/configs | sed 's/\.yaml//' | tr '\n' ' ')" >&2; exit 64; }
command -v harbor >/dev/null || { echo "The evals need Harbor: uv tool install harbor" >&2; exit 1; }

if [ -z "${DRAMA_EVAL_BIN:-}" ]; then
  swift build -c release 2>&1 | tail -1
  python3 tools/stage_word_recognition.py --bin .build/release | tail -1
fi
mkdir -p .build/evals
if [ ! .build/evals/ear -nt evals/ear.swift ]; then
  whisper=$PWD/Vendor/WordRecognition/whisper.xcframework/macos-arm64_x86_64
  swiftc -O -parse-as-library -target arm64-apple-macos26.0 -F "$whisper" -framework whisper -Xlinker -rpath -Xlinker "$whisper" evals/ear.swift -o .build/evals/ear
fi
[ .build/evals/dsax -nt .claude/skills/verify/dsax.swift ] || swiftc -O .claude/skills/verify/dsax.swift -o .build/evals/dsax

# The library of the person who runs this must be the same afterwards.
library() { find "$HOME/Library/Application Support/DramaStudio" -maxdepth 2 \( -path '*/Voices/*' -o -path '*/Output/*' -o -path '*/Recordings/*' -o -name pronunciation.json -o -name api-token \) -type f -print0 2>/dev/null | sort -z | xargs -0 shasum; }
before=$(library)

job="$config-$(date +%m%d-%H%M%S)"
# Harbor applies a task filter only to a dataset named beside it.
for a in "$@"; do case $a in -i|-x|--include-task-name|--exclude-task-name) set -- -p "evals/tasks/$config" "$@"; break;; esac; done
alone() { if [ "$config" = quick ]; then "$@"; else tools/with-gpu-lock "$@"; fi; }   # mock engines leave the GPU free
PYTHONPATH=evals/harness alone harbor run -c "evals/configs/$config.yaml" --job-name "$job" -y -q "$@" > ".build/evals/$job.log" 2>&1 || { tail -30 ".build/evals/$job.log" >&2; }

[ "$before" = "$(library)" ] || { echo "FAIL: your own Drama Studio library changed during the evals. That is a bug in the app or in a task." >&2; exit 2; }
expect=1; case " $* " in *" nop "*) expect=0;; esac
python3 evals/report.py ".build/evals/$job" --expect "$expect"
}
main "$@"; exit
