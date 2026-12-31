# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
"""What the tasks' own scripts share: calling the API, listening to audio and grading. Standard library only."""
import difflib, http.client, json, os, re, statistics, subprocess, time, unicodedata
from pathlib import Path
from urllib.parse import urlencode, urlsplit

ROOT = Path(os.environ["ROOT"])
APP, HOME = ROOT / "app", ROOT / "home"


# --- calling the API

def token():
    file = HOME / "api-token"
    return file.read_text().strip() if file.exists() else ""


class Reply:
    def __init__(self, status, headers, body): self.status, self.headers, self.body = status, headers, body
    @property
    def text(self): return self.body.decode(errors="replace")
    @property
    def json(self): return json.loads(self.body)
    def saved(self, name):
        """Keeps the reply for the grader: the body, and the status and headers beside it."""
        (APP / name).write_bytes(self.body)
        (APP / f"{name}.reply").write_text(json.dumps({"status": self.status, "headers": self.headers}))
        return self


def connect(timeout=900): return http.client.HTTPConnection(urlsplit(os.environ["DRAMA_API_URL"]).netloc, timeout=timeout)


def api(method, path, body=None, headers=None, bearer=None, query=None):
    headers = dict(headers or {})
    if bearer is None: bearer = token()
    if bearer: headers["Authorization"] = f"Bearer {bearer}"
    if isinstance(body, dict): body = json.dumps(body); headers.setdefault("Content-Type", "application/json")
    if query: path += "?" + urlencode(query)
    line = connect(); line.request(method, path, body, headers)
    answer = line.getresponse()
    return Reply(answer.status, {k.lower(): v for k, v in answer.getheaders()}, answer.read())


def reply(name):
    """What `saved` kept."""
    kept = json.loads((APP / f"{name}.reply").read_text())
    return Reply(kept["status"], kept["headers"], (APP / name).read_bytes())


def events(body):
    """An event stream as [(name, data)], with the JSON of every event but audio read."""
    found = []
    for block in body.decode().split("\n\n"):
        fields = dict(line.split(": ", 1) for line in block.splitlines() if ": " in line)
        if fields: found.append((fields["event"], fields["data"] if fields["event"] == "audio" else json.loads(fields["data"])))
    return found


def until(holds, what, seconds=120):
    """Waits until `holds()` gives something, and returns it."""
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if found := holds(): return found
        time.sleep(0.2)
    raise RuntimeError(f"waited {seconds} s for {what}")


class Window:
    """The app's window through macOS's accessibility API: what a person can read in it, and the buttons they can press."""
    def __init__(self, pid=None): self.pid = str(pid or os.environ["DRAMA_PID"])
    def _do(self, what, *words):
        done = subprocess.run(["dsax", what, self.pid, *words], capture_output=True, text=True)
        if done.returncode: raise RuntimeError(done.stderr.strip())
        return done.stdout
    def tree(self): return self._do("tree")
    def press(self, label): self._do("press", label)
    def type(self, script): self._do("set", "AXTextArea", script)
    def menu(self, *path): return self._do("menu", *path)
    def shows(self, text, name=None, seconds=120):
        """Waits until the window shows a text; saves all it shows under a name."""
        tree = until(lambda: now if text in (now := self.tree()) else None, f"{text!r} in the window", seconds)
        if name: (APP / name).write_text(tree)
        return tree
    def idle(self): until(lambda: api("GET", "/v1/health", bearer="").json["busy"] is False, "the studio to be free")


# --- listening

NUMBERS = {w: str(n) for n, w in enumerate("zero one two three four five six seven eight nine ten eleven twelve".split())}


def words(text):
    """The words of a text as a transcript could spell them: no case, punctuation or accents, small numbers in digits."""
    text = "".join(c for c in unicodedata.normalize("NFKD", text.lower().replace("’", "'")) if not unicodedata.combining(c))
    return [NUMBERS.get(w, w) for w in re.findall(r"[^\W_]+(?:'[^\W_]+)?", text)]


def characters(text): return [c for c in unicodedata.normalize("NFKC", text.lower()) if c.isalnum()]


def syllables(text):
    """A Chinese text by its sound without the tones, in either script: a recognizer picks one of the characters that sound
    alike, such as 她 and 他."""
    return re.findall(r"[a-z]+|\d+", subprocess.run(["ear", "--sound", text], capture_output=True, text=True, check=True).stdout.lower())


class Heard:
    """What the ear hears in a file. See evals/ear.swift."""
    def __init__(self, file, locale="en-US", words=True):
        self.file, self.exists = APP / file, (APP / file).exists()
        if not self.exists: raise FileNotFoundError(f"{file} was not made")
        done = subprocess.run(["ear", str(self.file), "--locale", locale] + ([] if words else ["--no-words"]), capture_output=True, text=True)
        if done.returncode: raise RuntimeError(done.stderr.strip())
        found = json.loads(done.stdout)
        self.seconds, self.text, self.words, self.track, self.gaps = found["seconds"], found.get("text", ""), found.get("words", []), found["pitch"], found["gaps"]
        self.rate, self.channels, self.clipped, self.loudness = found["rate"], found["channels"], found["clipped"], found["loudness"]
        self.head, self.tail, self.ear = found["head"], found["tail"], found.get("ear")

    def match(self, text, by=words):
        """How much of the text and nothing else is heard, in order: 1 is every word."""
        return difflib.SequenceMatcher(None, by(text), by(self.text), autojunk=False).ratio()

    def pitch(self, start=0.0, end=1e9):
        """The median pitch in Hz from `start` to `end` seconds."""
        voiced = [hz for t, hz in self.track if start <= t < end]
        return statistics.median(voiced) if voiced else 0.0

    def span(self, phrase):
        """When a phrase is heard, as (start, end) in seconds, or None."""
        want = words(phrase)
        have = [(w, a, b) for text, a, b in self.words for w in words(text)]
        for i in range(len(have) - len(want) + 1):
            if [h[0] for h in have[i:i + len(want)]] == want: return have[i][1], have[i + len(want) - 1][2]

    def pause(self, phrase):
        """How long the silence after a phrase is, in seconds; None if it isn't heard."""
        span = self.span(phrase)
        if not span: return None
        after = min((a for _, a, _ in self.words if a >= span[1] - 0.01), default=self.seconds)
        return max((round(b - a, 2) for a, b in self.gaps if a < after + 0.1 and b > span[1] - 0.1), default=0)

    def voiced(self, start=0.0, end=1e9):
        """The share of the time from `start` to `end` that has a pitch: near 0 in a whisper."""
        end = min(end, self.seconds)
        return sum(start <= t < end for t, _ in self.track) * 0.05 / max(end - start, 0.05)


# --- grading

class Grade:
    """Collects named checks and writes Harbor's reward: 1 when every one holds, else 0."""
    def __init__(self): self.checks, self.metrics = [], {}

    def __call__(self, what, holds, detail=""):
        self.checks.append({"check": what, "holds": bool(holds), "detail": str(detail)})
        print("ok  " if holds else "FAIL", what, f"[{detail}]" if detail != "" else "", flush=True)
        return bool(holds)

    def metric(self, name, value):
        """A number worth following that decides nothing, because it depends on the Mac and on what else runs."""
        self.metrics[name] = round(value, 3)
        print("     ", name, self.metrics[name], flush=True)

    def speech(self, file, text, locale="en-US", least=0.97, by=words, pace=(6, 24)):
        """A sound recording of exactly this text, or of one of several ways to write it: every word, at a human pace, not
        clipped and without dead air."""
        try: heard = Heard(file, locale)
        except (FileNotFoundError, RuntimeError) as problem:
            self(f"{file} can be heard", False, problem); return None
        match, text = max((heard.match(t, by), t) for t in ([text] if isinstance(text, str) else text))
        self(f"{file} says the text", match >= least, f"{match:.2f} of it: {heard.text}")
        if pace:
            rate = len(re.sub(r"\[[^\]]*\]|<[^>]*>|\s", "", text)) / max(heard.seconds - heard.tail, 0.01)
            self(f"{file} has a human pace", pace[0] <= rate <= pace[1], f"{rate:.1f} characters a second over {heard.seconds} s")
        self(f"{file} is not clipped", heard.clipped < 20, f"{heard.clipped} samples at full scale")
        self(f"{file} is loud enough to hear", heard.loudness > -38, f"{heard.loudness} dB")
        self(f"{file} has no dead air", heard.head < 1 and heard.tail < 1.5 and all(b - a < 2.5 for a, b in heard.gaps), f"head {heard.head}, tail {heard.tail}, gaps {heard.gaps}")
        return heard

    def everyday(self, least):
        """Everyday lines, one by one: the pairs [locale, line] of lines.json, spoken into 0.wav, 1.wav and so on. Few may be
        refused, and the plain words of the others must be heard. What else a line holds can be written down in many ways;
        numbers-and-symbols grades that."""
        lines = json.loads((APP / "lines.json").read_text())
        refused = [n for n in range(len(lines)) if reply(f"{n}.wav").status != 200]
        self.metric("lines_spoken", 1 - len(refused) / len(lines))
        self(f"at least {least:.0%} of the {len(lines)} lines are spoken", len(refused) <= round((1 - least) * len(lines), 6),
             {lines[n][1]: reply(f"{n}.wav").text[:120] for n in refused})
        wrong = {}
        for n in set(range(len(lines))) - set(refused):
            locale, line = lines[n]
            by, shortest = {"zh": (syllables, 1), "ja": (characters, 1), "ko": (characters, 1)}.get(locale[:2], (words, 4))
            said = re.sub(r"\S+\.(?=\s)|[°º]\s?[CF]|[℃℉]", "", line)   # without its abbreviations and degrees
            plain, heard = [w for w in by(said) if w.isalpha() and not w.isnumeric() and len(w) >= shortest], Heard(f"{n}.wav", locale)
            there = by(heard.text)
            missing = [w for w in plain if w not in there]
            if len(missing) > max(1, len(plain) // 4): wrong[line] = heard.text
        self("the words of every spoken line are heard", not wrong, wrong)

    def finish(self):
        passed = bool(self.checks) and all(c["holds"] for c in self.checks)
        (ROOT / "logs/verifier/checks.json").write_text(json.dumps(self.checks, indent=1, ensure_ascii=False))
        (ROOT / "logs/verifier/reward.json").write_text(json.dumps({"reward": 1 if passed else 0} | self.metrics))


def grade(check):
    """Runs a task's check. What it can't even read counts as a failed check, not as a broken eval."""
    g = Grade()
    try: check(g)
    except Exception as problem: g(f"the result can be graded", False, f"{type(problem).__name__}: {problem}")
    g.finish()
