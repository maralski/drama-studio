# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
"""A Harbor environment for Drama Studio. Metal, Core ML and Apple's speech recognizer exist only on a Mac, so a trial
runs on this one, in a folder of its own, instead of in a Linux container. It is a folder, not a security boundary: run
only this repository's tasks in it.

What keeps a trial away from your own Drama Studio:
  - DRAMA_STUDIO_HOME is a folder of the trial, and so is the user home that macOS reports to the programs
    (CFFIXED_USER_HOME). Code that forgets the first still can't reach your voices, rules or takes.
  - The API takes a free port, never 8780.
  - DRAMA_APP_PATH names an empty folder, so a client that finds no server can't open the installed app.

A task's environment/app is what is in /app when the trial starts, and its environment/setup.json says what is running:
  {"run": "server"}            `drama serve`, the default; "app" for the Mac app; "nothing" for tasks that start it themselves
  {"engine": "mock"}           placeholder tones, the default; "ming" or "drama3" for the real engine on this Mac"""
import asyncio, json, os, plistlib, re, shutil, signal, socket, subprocess, tempfile, time, urllib.request
from pathlib import Path

from harbor.environments.base import BaseEnvironment, ExecResult
from harbor.environments.capabilities import EnvironmentCapabilities

EVALS = Path(__file__).resolve().parents[1]
REPO = EVALS.parent
BIN = Path(os.environ.get("DRAMA_EVAL_BIN") or REPO / ".build/release")
TOOLS = REPO / ".build/evals"
SUPPORT = Path.home() / "Library/Application Support/DramaStudio"
MAPPED = r"(?<![\w}./-])(/(?:logs|tests|solution|app|runtime|installed-agent))(?=[/\s\"';)]|$)"


def newest(*places):
    """The first folder that exists. A place ending in /snapshots stands for the newest snapshot in it."""
    for place in filter(None, places):
        place = Path(place)
        found = sorted(place.glob("*"), key=lambda p: p.stat().st_mtime) if place.name == "snapshots" else [place]
        if found and found[-1].is_dir(): return found[-1]


HUB = Path(os.environ.get("HF_HUB_CACHE") or Path(os.environ.get("HF_HOME") or Path.home() / ".cache/huggingface") / "hub")
def ming(): return newest(os.environ.get("MING_WEIGHTS"), *SUPPORT.glob("Models/Ming-*"), HUB / "models--inclusionAI--Ming-3.0-tts-0.5B/snapshots")
def drama3(): return newest(os.environ.get("DRAMA_WEIGHTS"), *SUPPORT.glob("Models/drama-3-*"), HUB / "models--fishaudio--drama-3/snapshots")


class MacEnvironment(BaseEnvironment):
    def __init__(self, *args, **kwargs):
        self.root = Path(tempfile.mkdtemp(prefix="ds-", dir="/private/tmp"))
        self.home, self.user = self.root / "home", self.root / "user"
        self.program = None
        self.port = 0
        super().__init__(*args, **kwargs)

    @staticmethod
    def type() -> str: return "mac"
    @property
    def capabilities(self): return EnvironmentCapabilities()
    def _validate_definition(self): pass

    def real(self, path) -> Path:
        path = str(path)
        return self.root / path.lstrip("/") if re.match(MAPPED, path) else Path(path)

    def variables(self) -> dict:
        kept = {k: v for k, v in os.environ.items() if k in ("USER", "LOGNAME", "TMPDIR", "LANG", "DEVELOPER_DIR")}
        no_app = self.root / "no-app.app"
        return kept | {
            "PATH": f"{BIN}:{TOOLS}:{os.environ['PATH']}", "PYTHONPATH": str(EVALS / "harness"), "PYTHONDONTWRITEBYTECODE": "1",
            "ROOT": str(self.root), "HOME": str(self.user), "CFFIXED_USER_HOME": str(self.user), "DRAMA_STUDIO_HOME": str(self.home),
            "DRAMA_API_URL": f"http://127.0.0.1:{self.port}", "DRAMA_APP_PATH": str(no_app), "REAL_SUPPORT": str(SUPPORT),
            "DRAMA_STUDIO_MUTED": "1",   # the app plays each new take by itself
            "DRAMA_PID": str(self.program.pid) if self.program else "",
        }

    async def start(self, force_build: bool):
        for folder in ("logs/agent", "logs/verifier", "logs/artifacts", "tests", "solution", "app", "home/Voices", "user", "no-app.app"):
            (self.root / folder).mkdir(parents=True, exist_ok=True)
        if (given := self.environment_dir / "app").is_dir(): shutil.copytree(given, self.root / "app", dirs_exist_ok=True)
        file = self.environment_dir / "setup.json"
        setup = json.loads(file.read_text()) if file.exists() else {}
        engine, what = setup.get("engine", "mock"), setup.get("run", "server")
        for name, find in (("ming", ming), ("drama3", drama3)):
            if engine == name and not find(): raise RuntimeError(f"This task needs {name}, which is not on this Mac. See evals/README.md.")
        if engine == "drama3": self._lend_drama3()
        if what == "server": await self._serve(engine)
        if what == "app": await self._open_app(engine)

    def _lend_drama3(self):
        """Clones, which cost no space and no time, so a trial can't change yours."""
        usual = self.user / "Library/Application Support/DramaStudio"
        usual.mkdir(parents=True)
        for name in ("Codec", "Tuning", "Packed"):
            if not (SUPPORT / name).is_dir(): continue
            subprocess.run(["cp", "-Rc", SUPPORT / name, self.home / name], check=True)
            (usual / name).symlink_to(self.home / name)

    async def _serve(self, engine):
        command = [BIN / "drama", "serve", "--port", "0", "--voices", self.home / "Voices"]
        if engine != "mock": command += ["--engine", engine]
        if engine != "mock" and ming(): command += ["--ming-weights", ming()]
        if engine == "drama3": command += ["--model", drama3()]
        await self._launch(command, {"DRAMA_PREVIEW_ENGINE": "1"} if engine == "mock" else {})
        found = await self._until(lambda: re.search(r"http://127\.0\.0\.1:(\d+)", self._output()), 60, "the server to listen")
        self.port = int(found[1])
        await self._until(lambda: "model loaded" in self._output(), 600, "the model to load")

    async def _open_app(self, engine):
        """The app with its setup already answered: this engine, no usage sharing, no updates and the API on a free port."""
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0)); self.port = s.getsockname()[1]
        chosen = "ming" if engine == "mock" else engine
        settings = {"usageSharing.v1": "disabled", "apiServerPort": self.port, "apiServerStartsWithApp": True, "automaticallyUpdatesApp": False,
                    "streamsAudio": False, "setupEngine": chosen, "speechEngine": chosen}
        if engine == "ming": settings["mingDirectory"] = str(ming())
        if engine == "drama3": settings |= {"modelDirectory": f"{drama3()}/", "termsAcceptedVersion": "fish-audio-community-license-1.0"}
        (self.home / "defaults.plist").write_bytes(plistlib.dumps(settings))
        await self._launch([BIN / "DramaStudio"], {"DRAMA_PREVIEW_ENGINE": "1"} if engine == "mock" else {})
        def answers():
            try: return urllib.request.urlopen(f"http://127.0.0.1:{self.port}/v1/health", timeout=2).status == 200
            except OSError: return False
        await self._until(answers, 90, "the app's API to answer")

    async def _launch(self, command, extra):
        with open(self.root / "logs/program.txt", "wb") as log:
            self.program = await asyncio.create_subprocess_exec(*map(str, command), cwd=self.root / "app", env=self.variables() | extra,
                                                                start_new_session=True, stdin=asyncio.subprocess.DEVNULL, stdout=log, stderr=log)

    def _output(self): return (self.root / "logs/program.txt").read_text(errors="replace")

    async def _until(self, ready, seconds, what):
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            if found := await asyncio.to_thread(ready): return found
            if self.program.returncode is not None: raise RuntimeError(f"It ended with {self.program.returncode} while waiting for {what}:\n{self._output()[-2000:]}")
            await asyncio.sleep(0.1)
        raise RuntimeError(f"Waited {seconds} s for {what}:\n{self._output()[-2000:]}")

    async def stop(self, delete: bool):
        if self.program:
            for sign, seconds in ((signal.SIGTERM, 10), (signal.SIGKILL, 5)):
                if self.program.returncode is not None: break
                try: os.killpg(self.program.pid, sign)
                except ProcessLookupError: pass
                try: await asyncio.wait_for(self.program.wait(), seconds)
                except asyncio.TimeoutError: pass
            shutil.copy(self.root / "logs/program.txt", self.trial_paths.trial_dir / "program.txt")
        shutil.rmtree(self.root, ignore_errors=True)

    async def upload_file(self, source_path, target_path):
        target = self.real(target_path); target.parent.mkdir(parents=True, exist_ok=True); shutil.copy2(source_path, target)
    async def upload_dir(self, source_dir, target_dir):
        shutil.copytree(source_dir, self.real(target_dir), dirs_exist_ok=True)
    async def download_file(self, source_path, target_path):
        Path(target_path).parent.mkdir(parents=True, exist_ok=True); shutil.copy2(self.real(source_path), target_path)
    async def download_dir(self, source_dir, target_dir):
        shutil.copytree(self.real(source_dir), target_dir, dirs_exist_ok=True)

    async def exec(self, command, cwd=None, env=None, timeout_sec=None, user=None):
        command = re.sub(MAPPED, rf"{self.root}\1", command)
        process = await asyncio.create_subprocess_exec("/bin/bash", "-c", command, cwd=self.real(cwd or "/app"), env=self.variables() | (self._merge_env(env) or {}),
                                                       start_new_session=True, stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
        try:
            out, err = await asyncio.wait_for(process.communicate(), timeout_sec)
        except (asyncio.TimeoutError, asyncio.CancelledError):
            os.killpg(process.pid, signal.SIGKILL); raise
        return ExecResult(stdout=out.decode(errors="replace"), stderr=err.decode(errors="replace"), return_code=process.returncode)
