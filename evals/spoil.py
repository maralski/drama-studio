# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
"""spoil.py JOB: do the checks notice bad audio? Takes the trials of a finished job that passed, spoils what they recorded in a few
ways and grades each copy again. Every one must now fail. Exits 1 if a check lets one through. Makes no speech with the app."""
import json, os, shutil, statistics, struct, subprocess, sys, tempfile, tomllib
from pathlib import Path

EVALS = Path(__file__).resolve().parent
sys.path.insert(0, str(EVALS / "harness"))
os.environ |= {"ROOT": "/", "PATH": f"{EVALS.parent}/.build/evals:{os.environ['PATH']}", "PYTHONPATH": str(EVALS / "harness"), "PYTHONDONTWRITEBYTECODE": "1"}


def rewrite(file, change):
    """`change` gets the frames of a WAV of any sample format, as a list."""
    data, at, chunks = file.read_bytes(), 12, []
    while at + 8 <= len(data):
        size = min(struct.unpack_from("<I", data, at + 4)[0], len(data) - at - 8)
        chunks.append((data[at:at + 4], data[at + 8:at + 8 + size])); at += 8 + size + size % 2
    frame = struct.unpack_from("<H", dict(chunks)[b"fmt "], 12)[0]
    def new(name, body):
        if name == b"data": body = b"".join(change([body[i:i + frame] for i in range(0, len(body) // frame * frame, frame)]))
        return name + struct.pack("<I", len(body)) + body + bytes(len(body) % 2)
    body = b"WAVE" + b"".join(new(*chunk) for chunk in chunks if chunk[0] in (b"fmt ", b"data"))
    file.write_bytes(b"RIFF" + struct.pack("<I", len(body)) + body)

def say(file, voice, text): subprocess.run(["say", "-v", voice, "-o", str(file), "--data-format=LEI16@44100", text], check=True)

def another_voice(file):
    """The same words, from someone else: a woman for a man, and a man for a woman."""
    heard = json.loads(subprocess.run(["ear", str(file)], capture_output=True, text=True, check=True).stdout)
    pitch = statistics.median(hz for _, hz in heard["pitch"])
    say(file, "Samantha" if pitch < 150 else "Daniel", heard["text"])

WAYS = {
    "silence": lambda file: rewrite(file, lambda sound: [bytes(len(f)) for f in sound]),
    "cut short": lambda file: rewrite(file, lambda sound: sound[:len(sound) * 3 // 5]),
    "other words": lambda file: say(file, "Samantha", "None of this is what the script asked for."),
    "middle missing": lambda file: rewrite(file, lambda sound: sound[:len(sound) // 3] + sound[len(sound) * 2 // 3:]),
    "another voice": another_voice,
}

graded = missed = 0
for trial in sorted(Path(sys.argv[1]).glob("*/result.json")):
    result, name = json.loads(trial.read_text()), json.loads(trial.read_text())["task_name"].split("/")[-1]
    task = next(EVALS.glob(f"tasks/*/{name}"), None)
    if not task: continue   # renamed or removed since
    keywords = tomllib.loads((task / "task.toml").read_text())["task"]["keywords"]
    if "speech" not in keywords or "word check" in keywords or ((result.get("verifier_result") or {}).get("rewards") or {}).get("reward") != 1: continue
    for way, spoil in WAYS.items():
        if way == "another voice" and "voices" not in keywords: continue
        root = Path(tempfile.mkdtemp(prefix="spoil-"))
        shutil.copytree(trial.parent / "artifacts/app", root / "app"); (root / "logs/verifier").mkdir(parents=True)
        takes = [f for f in (root / "app").glob("*.wav") if not f.name.startswith("clip")]
        for take in takes:
            if take.read_bytes()[:4] == b"RIFF": spoil(take)
        done = subprocess.run([sys.executable, str(task / "tests/check.py")], env=os.environ | {"ROOT": str(root)}, capture_output=True, text=True)
        reward = json.loads((root / "logs/verifier/reward.json").read_text())["reward"]
        failed = [c["check"] for c in json.loads((root / "logs/verifier/checks.json").read_text()) if not c["holds"]]
        graded += 1; missed += reward != 0
        print(f"{'ok  ' if reward == 0 else 'MISSED'}  {name:26} {way:14} {'; '.join(failed)[:150]}", flush=True)
        shutil.rmtree(root)
print(f"{graded - missed} of {graded} spoiled takes were noticed")
sys.exit(0 if graded and not missed else 1)
