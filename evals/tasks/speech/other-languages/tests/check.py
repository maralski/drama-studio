# Copyright 2026 Peter Marelas
# SPDX-License-Identifier: Apache-2.0
import json
from studio import APP, characters, grade, reply, syllables

# Whisper listens to these, and hears an unstressed ending either way: "Lichter" and "Lichte" in the same clip. So they are
# compared by letters, where a whole wrong word still fails, and Chinese by sound.
BY = {"zh": (syllables, 0.98), "ja": (characters, 0.85), "ko": (characters, 0.85)}

def check(g):
    lines = json.loads((APP / "lines.json").read_text())
    italian = reply("it.wav")
    g("Italian is refused with the languages Ming speaks", italian.status == 400 and "Italian" in italian.text and "Spanish" in italian.text, f"{italian.status} {italian.text[:200]}")
    for language, locale in (("de", "de-DE"), ("fr", "fr-FR"), ("es", "es-ES"), ("ja", "ja-JP"), ("zh", "zh-CN"), ("ko", "ko-KR")):
        answer = reply(f"{language}.wav")
        if not g(f"{language} is spoken", answer.status == 200, answer.text[:200] if answer.status != 200 else ""): continue
        by, least = BY.get(language, (characters, 0.95))
        heard = g.speech(f"{language}.wav", lines[language], locale, least=least, by=by, pace=(3, 10) if language in BY else (6, 24))
        notices = json.loads(answer.headers.get("x-drama-notices", "[]"))
        if heard: g(f"{language}: a notice says so exactly when macOS has no speech model for it", any("only Whisper checked" in n for n in notices) == (heard.ear == "whisper"), notices)

grade(check)
