# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json, os, re, subprocess, time
from studio import APP

env = os.environ | {"DRAMA_PREVIEW_ENGINE": "1"}
def attempt(*options):
    """How a start that should fail ends. One still running after two seconds did start."""
    process = subprocess.Popen(["drama", *options], env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    try: output, _ = process.communicate(timeout=2)
    except subprocess.TimeoutExpired: process.kill(); output, _ = process.communicate(); return {"status": "started", "output": output}
    return {"status": process.returncode, "output": output}

# A port that is quietly ignored would mean 8780, where the studio of the person running this listens. The wrong engine beside it stops the start before that.
results = {name: attempt("serve", *options) for name, options in {
    "port abc": ["--port", "abc", "--engine", "nope"], "port 70000": ["--port", "70000", "--engine", "nope"], "unknown option": ["--port", "0", "--voice", str(APP / "Voices")],
    "port without a number": ["--engine", "nope", "--port"], "voices without a folder": ["--port", "0", "--voices"], "voices then an option": ["--voices", "--port", "0"],
    "engine nope": ["--port", "0", "--engine", "nope"], "extra word": ["--port", "0", "loudly"]}.items()}
results["no command"] = attempt()
results["unknown command"] = attempt("server")
results["help"] = attempt("serve", "--help")
first = subprocess.Popen(["drama", "serve", "--port", "0", "--no-token"], env=env, stdout=open(APP / "first.txt", "w"), stderr=subprocess.STDOUT)
port = None
for _ in range(100):
    port = re.search(r"127\.0\.0\.1:(\d+)", (APP / "first.txt").read_text())
    if port: break
    time.sleep(0.1)
results["port taken"] = attempt("serve", "--port", port[1]) if port else {"status": "no first server", "output": ""}
first.terminate(); first.wait()
(APP / "results.json").write_text(json.dumps(results, indent=1))
