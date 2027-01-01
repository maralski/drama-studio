# Evals

Each eval is something a person or a program does with Drama Studio: speak a line with `drama-say`, clone a voice over the API, dictate, press Generate in the window. [Harbor](https://harborframework.com/docs) runs it on the real app, and a check looks at what came out: the audio, the replies, the window and the files. Speech is heard by `ear.swift`, which shares no code with the app's own word check.

    evals/run.sh                           # every task: quick, then speech, then window
    evals/run.sh quick                     # one group
    evals/run.sh speech -i 'clone-*' -k 3  # some tasks, three times each; what follows the group goes to `harbor run`
    evals/run.sh speech -a nop             # an agent that does nothing: every task must fail
    python3 evals/spoil.py .build/evals/<job>  # spoils the audio of a finished speech run: every check must notice
    harbor view .build/evals               # the results in a browser

`run.sh` builds the app first and exits with 0 only if every task passes. It prints one line for each task and the checks that failed.

| Group | Tasks | Needs | Time on an M3 Max |
|---|---|---|---|
| `quick` | 14 | no model: mock engines make placeholder tones | 1 minute |
| `speech` | 21 | Ming; Drama 3 for the tasks named `drama3-…` | 54 minutes |
| `window` | 3 | Ming for one; the Accessibility permission for the terminal, to read and press the app's window | 1 minute |

All of them need a Mac with macOS 26 or later, Apple's English speech model (dictation installs it), and:

    uv tool install harbor                     # tested with 0.31
    python3 tools/bootstrap_word_recognition.py

The engines' weights are taken from Drama Studio's own library, from the Hugging Face cache or from `MING_WEIGHTS` and `DRAMA_WEIGHTS`. The evals never download any. Without Drama 3 run `evals/run.sh speech -x 'drama3-*'`.

## How a task works

| | |
|---|---|
| `instruction.md` | What is asked for |
| `solution/solve.sh` | Does it, the way a person or a program would. Harbor's `oracle` agent runs it: the app is under test here, not an agent |
| `tests/check.py` | Looks at the result. Every named check must hold for the reward 1. `metric` adds a number that decides nothing, such as a speed |
| `environment/` | `app/` holds the files the task starts with, such as a script, and `setup.json` says what is running: `drama serve` or the app, on mock engines, Ming or Drama 3 |

`harness/mac.py` is the environment. Metal needs a Mac, so a trial runs on this one, in a folder of its own, with a home, a voice library and a port of its own. It never uses port 8780, never opens the installed app and plays nothing aloud. `run.sh` compares your own library before and after, and fails if anything in it changed. The folder is not a security boundary, so run only tasks from this repository. `harness/studio.py` has what the tasks share: the API, listening and grading.

**A new task:** copy one, run it with `-i name`, and see it fail with `-a nop`. Check what a listener or a caller would notice, not how the app got there. Voices differ from take to take, so allow for that, but fix the seed.

**A failed task:** `verifier/checks.json` in the trial's folder has the checks, `artifacts/app` the audio and the replies, and `program.txt` the server's output. Fix the app if the result is wrong and the check if the result is fine. Don't lower a bar to make a task pass.

## What the evals found so far

| Seen in a run | Changed |
|---|---|
| 29 of 65 everyday lines were refused on Ming and 21 of 28 on Drama 3: "9 a.m. sharp", "14:05", "Dr. Patel", "$1,299.99", "World War II". The voice said them right, the word check didn't know the forms (`everyday-lines`, `drama3-everyday-lines`) | The check reads times, dates, money, units, ordinals and abbreviations in every form a recognizer writes |
| The same in other languages: 16 of 59 lines refused, among them "14:05 Uhr", "9 heures" and "아홉 시" (`everyday-lines-in-six-languages`) | One spelling for both sides in each language; Chinese and Japanese compare by sound where the characters differ |
| Some forms really were misread: "1.299,99 €" without its cents, "1299元", "30 °C" in Spanish, "Prof. Lee" (`everyday-lines-in-six-languages`, `numbers-and-symbols`) | The engines are given these in words. The script stays as it was written |
| "im 3. Stock" and "Dr. Patel called" were cut into two sentences, and no voice says half a sentence right (`everyday-lines`, `live-text-as-written`) | The splitter knows abbreviations and ordinals in English, German, French and Spanish |
| Lines nobody had tried before: 11 of the first 34 and 29 of the next 40 were spoken. Ranges, "$85k", "1.2 miles", telephone numbers, "-8°C", "Lt. Gen." (`everyday-lines`, `drama3-everyday-lines`) | More forms in the check, and what an engine misreads is given to it in words. The last fresh set: 34 of 40 on Ming, 38 of 40 on Drama 3 and 34 of 36 in the other languages, before those lines were worked on. The version before spoke 20 of 40 on Ming and 22 of 36 in the other languages |
| Ranges and scores in other languages, "3-5天", "9:00〜18:00", "3 대 2": 15 of 30 were spoken, because Ming leaves out the word between the numbers or garbles it (`everyday-lines-in-six-languages`) | Ming is given 到, から, 에서, bis, à and a, and the check knows them |
| "-5度" was spoken as "5度" and passed (`everyday-lines-in-six-languages`) | A sign has a word in every language, and the check asks for it |
| "Rock & roll will never die." was refused on both engines: macOS takes it for German (`everyday-lines`) | "&" is read as "and" when the language is told |
| A whisper after a normal sentence was refused on Drama 3, because Apple's recognizer skips it (`drama3-cues-and-whispers`). The evals' own ear had the same gap | Whisper alone checks that join. The ear plays a skipped passage again by itself |
| Seen in the app and missed here, because every price was spoken alone: "$1,450.50" was refused in the second sentence of a script, which is spoken in a copy of the first one's voice. 49 of 60 new takes were spoken (`prices`, added for this) | A refused price is said another way, and a currency shares Apple's confidence in the number before it: 56 of 60, and 58 after later changes |
| Seen in the app too: a script with "$1,299.99" was refused with 4 of 8 seeds, although the price was right. Its first sentence ends in "sharp". The "p" was cut off the copy of its voice, the next sentence began with it, and Whisper heard "laptop." there (`one-script-eight-times`, added for this) | The copy ends after the last soft sound: 8 of 8 |
| And once more in the app: "We orbit the Sun." was refused six times for the price in the sentence before it, which had passed already. Beside another sentence Apple writes "$129.99" for a "$1,299.99" it heard right alone. Of sixty new takes with a sentence after a price, 53 were spoken, and 37 on 3.1.1 (`a-sentence-after-a-price`, added for this) | In a pair Apple must hear every word, and some number for each number. The digits count from the sentence alone, and Whisper hears them in the pair too: 55 of 60. The other five are refused for a word, such as "The fund did well." heard as "fun". The task leaves those scripts out |
| Dictated text was cut at "3.5" and inside a cue (`live-text-as-written`) | Live text uses the same splitter as a whole script |
| `drama serve --port abc` started on 8780, and `--voices` without a folder used the next option as one (`serve-options`) | An option that can't be used is an error |
| `DRAMA_STUDIO_HOME` moved some files and not others: voices, rules and MCP output still went to the usual library (`a-home-of-its-own`) | Everything follows it |
| `drama-say --list-voices` cut names with emoji in half (`say-command`) | Columns count characters as they are shown |
| A name that two voices share was "not found" when deleting (`voice-library`) | The reply says that there are two and asks for the id |
