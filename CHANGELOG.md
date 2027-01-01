# Changelog

DramaEngine follows [semantic versioning](https://semver.org). The version is
`DramaEngineVersion.string` in `Sources/DramaEngine/Version.swift`. A major
release removes a public symbol or changes what one means, a minor release
adds one, and a patch release changes neither.

## Unreleased

- The take grid no longer jumps back to the row it left when takes change while
  it is still scrolling, for example when one is deleted. The scroll now ends
  where it was going.

## 3.1.2

The word check and the engines:

- Far fewer ordinary lines with numbers and abbreviations are refused. The
  voice said "The meeting starts at 9 a.m. sharp.", "World War II" or "14:05
  Uhr" right, but the check didn't know every way they are read aloud, or
  DramaEngine cut the sentence at "a.m.". Of 40 everyday English lines Ming
  spoke 20 before and 38 now, and of 36 in Chinese, Japanese, Korean, German,
  French and Spanish 22 before and 36 now. When those lines were new, it spoke
  34 and 34. Of the lines the evals keep it speaks 192 of 195 and 139 of 139,
  and Drama 3 speaks 70 of 71.
- Prices with cents are refused far less often on Ming. The voice said them
  right, but Apple's recognizer drops or garbles digits of some, such as
  "$1,450." for "$1,450.50". A refused price is now said another way: "1,450
  dollars and 50 cents", then "1,450 dollars 50", then the way Ming reads it by
  itself. Of thirty scripts with a price in the second sentence, in two voices,
  Ming now speaks 58 of 60 takes, and 3.1.1 spoke 40. When the scripts were
  new, it was 56. "$9,999" and "$9,999.99" stay the hardest, because Apple often
  writes "$999", however they are said: 6 of 18 takes are refused, and 3.1.1
  refused 17.
- A sentence is no longer refused because Apple's recognizer misreads the price
  before it. Each sentence is checked alone and then together with the one
  before, where Apple can write "$129.99" for a "$1,299.99" it heard right alone.
  Saying the second sentence again couldn't change that, so the take stopped. In
  a pair Apple must now hear every word, and a number for each number, and
  Whisper still checks the digits. This holds for both engines and in every
  language. Of the same thirty scripts with a sentence after the price, Ming
  speaks 55 of 60 takes, and 3.1.1 spoke 37.
- Apple's recognizer is sure of the numbers in "1250 pounds 50" and unsure of
  "pounds", even in clear speech. In English a currency now shares the
  confidence of the number before it. Whisper must still hear the same amount,
  and no other currency.
- On Ming a later sentence could begin with the last sound of the first one, as
  a faint tick. Later sentences copy the voice of the first, and that copy was
  cut too early: a soft ending, such as the "p" of "sharp", was missing. Whisper
  wrote down a word for the tick, which refused one script with a price for 4 of
  8 seeds. The cut now keeps soft endings. With the change to pairs above, 48 of
  48 seeds are spoken.
- Sentences are no longer cut at abbreviations and ordinals such as "Dr.",
  "No. 5", "e.g.", "z. B.", "im 3. Stock", "p. ex." and "EE. UU.", in a script
  or in live text.
- Ranges and scores are spoken in Chinese, Japanese, Korean, German, French and
  Spanish: "3-5天", "9:00〜18:00", "3–5 Tage", "3-2". Ming left out the word
  between the numbers or garbled it, and 15 of 30 such lines were refused.
- "Rock & roll will never die." is no longer taken for German.
- The check also knows ranges ("pp. 113–120", "1939–1945", "Mon–Fri"), rates
  ("$20/month"), ratios, scores ("112-104"), decimals ("1.2 miles"), telephone
  numbers, hours said in words, "WWII", web addresses, more units ("sq ft",
  "kWh") and, in German, French and Spanish, more abbreviations ("inkl.",
  "env.", "aprox.").
- A line that ends in a number, such as "a cake €3.50.", no longer fails because
  Apple's recognizer is less sure of digits than of words. When a take ends in
  silence, its last number needs the confidence of one inside the line, 0.3
  instead of 0.5.
- Forms an engine misreads are given to it in words: "30°C", "incl. tax", "6 ft",
  "$85k", "52–48" and "Lt. Gen. Ruiz" on Drama 3, "14:05", "£8.95", "-8°C",
  "555-1234", "Prof." and "221B" on Ming, and long numbers, amounts with cents
  and Japanese and Korean clock times on Ming in the languages its package
  prepares no text for. Scripts, takes and captions keep what you wrote.
- A minus sign the voice leaves out is noticed in Chinese, Japanese and Korean
  too: "-5度" spoken as "5度" is said again.
- A whispered sentence after a normal one no longer fails on Drama 3. Apple's
  recognizer loses the start of such a whisper, although it hears each sentence
  alone, so Whisper alone checks that join.
- A short line of mostly numbers, such as "Volume 2, No. 7, pp. 113–120.", is
  no longer taken for Portuguese or Indonesian, which Ming refuses to speak.
- A director's note whose emotion the opening sentence can't take on Ming,
  because a designed or built-in voice needs that sentence, is now reported.
- The length limit of a sentence counts what it says, not its characters, so a
  line full of digits isn't cut off.
- Chinese and Japanese compare every word. macOS's tokenizer skips some when a
  text has spaces, and those were never checked.
- The word-check policy is now revision 10. A saved take that was checked by an
  earlier one shows as unchecked until you generate it again.
- The first sentence comes 0.4 to 0.7 seconds sooner on Ming, because the
  recognizer loads while the voice speaks instead of before. Both recognizers
  now listen at the same time, which takes a third off the time spent checking:
  three sentences on Ming finish about a second sooner.

The app:

- Generate no longer empties a narrated document's audio when its request is
  refused.
- The pronunciation settings no longer overwrite rules they couldn't read.
- Space plays and pauses only in the main window, so it presses a button in
  Settings again.
- A failure to start playback during a generation is a notice and no longer
  ends the generation.
- **Import Script** and **Import Document** open text files in UTF-16 and in the
  regional encodings that older apps and Windows save. Before, only UTF-8.
- A port that can't be, such as 87800, is named in the menu bar. Before, the
  server quietly started on 8780.

`drama serve`, `drama-say` and `drama-mcp`:

- `DRAMA_STUDIO_HOME` moves everything. Before, `drama serve` kept its voices
  and pronunciation rules, and `drama-mcp` its output, in the usual folder.
- `drama serve` refuses an option it can't use. Before, `--port abc` started on
  8780 and an unknown option was ignored.
- Live text (`POST /v1/audio/speech/live`) isn't cut inside a decimal number
  or a cue.
- `DELETE /v1/voices/{name}` answers `400` when two voices have the name, not
  `404`. `POST /v1/voices` answers `429` while a generation runs.
- A seed that is out of range is named in the error. Before, the reply was
  "not valid JSON".
- The API token file is readable by its owner only from the moment it exists.
- With many voices, `drama serve` answers sooner: it reads a voice file again
  only when it has changed. With 50 voices that saves about 0.17 seconds on
  every request that names one.
- `drama-say --list-voices` keeps names with emoji whole.
- `drama-mcp` stops a tool call that the client cancels. Before, the line was
  spoken to its end and every later call waited for it.

For developers:

- `evals/` tests the app through the API, the command line, the MCP server and
  the window with [Harbor](https://harborframework.com/docs). It replaces
  `tools/word_check_eval`, `tools/cue_reliability.py`,
  `tools/verify_voice_design.py`, `tools/analyze_rejected_speech.py`,
  `tools/api_smoke.sh`, `word-check-lab` and the opt-in tests on the real
  models.
- `DRAMA_STUDIO_MUTED=1` makes the app play its takes without a sound.

## 3.1.1

- The release is signed with a Developer ID and notarized by Apple, so macOS
  opens the app without the **Open Anyway** step in System Settings. An
  ad-hoc-signed 3.1.0 or earlier updates to it in place. macOS may ask again
  for microphone access, because the app's signature changed.
- DramaEngine builds on DramaTTS 0.1.0, a Swift package that now holds the
  Fish Audio Drama 3 engine: the weights loader, the Metal kernels and their
  tuning, the sampler, the tokenizer, the prompt builder and the Core ML
  codec. Before, DramaEngine kept that code itself. The public API is
  unchanged. The `drama` CLI keeps `serve`, `setup` and `check-words`. The
  engine subcommands, such as `generate`, `bench`, `tune` and `dump`, moved to
  DramaTTS's `drama-tts` CLI with the same flags, and so did the evaluation
  (`eval/` and `docs/EVAL.md`). An app, CLI folder or framework built on
  DramaEngine ships two resource bundles, `DramaStudio_DramaEngine.bundle`
  and `DramaTTS_DramaTTS.bundle`.
- Ming clones a voice from the speech in a clip, without the silence at its
  ends. Before, **Add Voice** and `POST /v1/voices` encoded the whole clip,
  and a clip that ended in silence could make Ming stop a line early: with
  2 seconds of trailing silence, one test line in six failed its word check
  on every attempt. The library still keeps the clip as you gave it. A voice
  added before this keeps its encoding until you add it again. A silent clip
  is refused with "the clip is silent".

## 3.1.0

- Fix the word check not finding its helper in tests built with Xcode's
  build system, which `swift test` uses from Swift 6.4. The helper lookup
  assumed the engine's resource bundle sat beside the helper, and that build
  embeds it in the test bundle. 15 tests that run the real recognizers failed
  with "the bundled independent recognition helper or model is missing".
- DramaEngine builds against MingTTS 0.2.1 and takes Ming's sound tags, the
  files a checkpoint folder needs, each built-in voice's group and emotion,
  and the 15-second clone limit from the package. Before, it kept its own
  copies.
- A Ming folder no longer needs `config.json`, which the engine never read.
  `drama setup` and **Settings > General > Ming** stop listing it as missing.
  `MingLocation.requiredFiles` is now `model.safetensors`, `tokenizer.json`
  and `campplus.onnx`, and `MingLocation.missingFiles` names the ones a
  folder lacks.

## 3.0.0

Drama Studio adds a second engine, Ming: inclusionAI's Ming-3.0-tts-0.5B
through MingTTS 0.1.0, a Swift and Metal port. Its checkpoint is 3.0 GB
against Drama 3's 41.5 GB, so on a Mac with less than 64 GB of memory, use
Ming instead of Drama 3.

- The setup window starts with **Choose a speech engine**. It recommends and
  selects Ming on a Mac with less than 64 GB of memory, and Drama 3
  otherwise. Choosing Drama 3 below 64 GB shows a warning first. The Ming
  path has no terms, codec or tuning step and never downloads Drama 3.
  **Choose Another Engine** goes back from the warning, the terms, a
  download or a failure, and keeps partial downloads. An install that already
  agreed to the Fish Audio terms counts as a Drama 3 install.
- **Settings > General** adds Ming with **Download (3.0 GB)** or
  **Choose Folder…**, and adds Drama 3 with **Set Up Drama 3…**, which runs
  the Drama 3 setup steps, terms included, in the main window.
- The Fish Audio terms gate Drama 3 only. Ming's MIT License asks for no
  agreement. **Settings > General > About** names both licenses.
- The Inspector's **Engine** picker and the Speech menu switch engines. Only
  one engine is in memory at a time. A retake runs on the engine that made
  its take. A take's tile names the engine that made it when both engines are
  installed or the take is from the engine that is not selected.
- Ming performs 14 fixed cue tags and five emotions. Drama Studio maps common
  cues such as `[laughs]` and `[sighs]` to them and leaves out the rest. A
  passage tag's words are spoken plainly. Each change is a notice that names
  the engine, such as "Ming can't perform [shouting], so it was left out.",
  in the app's notice banner and take tile, the HTTP API
  (`X-Drama-Notices`, and `notices` in the `done` event), `drama-say` and the
  MCP tools.
- On Ming, **Insert Cue** disables the cues Ming can't perform and marks them
  "(not on Ming)", the Expressiveness slider is disabled, and the note
  suggestions are Ming's five emotions. A request that sets Expressiveness
  away from the default gets the notice "Ming ignores the Expressiveness
  setting."
- Ming's 241 built-in voices can be chosen. Before, an unvoiced line on Ming
  always spoke as `US_Emma`. In the app, the voice picker under **Cast** has
  **Choose a Built-in Voice…**, a grouped, searchable list, and a project
  saves the choice. The HTTP API's `voice` takes a built-in voice's name, such
  as `UK_George`, on every speech route, and `GET /v1/voices` lists the names
  in a new `built_in` array beside `voices`. `drama-say -v` and the MCP
  `synthesize_speech` tool take the same names, and `drama-say -v '?'` and
  `list_voices` list them. A library voice wins a name both have, so existing
  clients behave as before; `ming:US_Emma` always means the built-in voice,
  even if a library voice has that exact name, and `POST /v1/voices` refuses
  it as a new voice's name. A retake of a take spoken in a library voice that
  was deleted since fails with `400` instead of turning into the built-in
  voice of the same name. A
  built-in voice on another engine fails with "Drama 3 can't speak in
  UK_George, a built-in Ming voice; switch to Ming or choose another voice",
  which the API returns with `400`. DramaEngine adds `BuiltInVoice`,
  `SpeechEngineID.builtInVoices` and `SpeechRequest.builtInVoice`.
- **Add Voice** advises 5 to 15 seconds of speech for Ming and 5 to 20 for
  Drama 3. Ming encodes the whole clip, and a clip over 15 seconds gets a
  warning, not a refusal.
- Ming takes Chinese (`zh-Hans` and `zh-Hant`), and a script in a language
  Ming does not speak fails before generation with "Ming can't speak
  Italian; it speaks Chinese, English, Japanese, Korean, German, French, and
  Spanish". The API returns it with `400`.
- A voice saved before voices kept their recording can't speak on Ming until
  Drama 3 is set up, because only Drama 3's codec can recreate its clip.
- The status line reads "4.2 s of audio · 1.8x real time · generated in
  2.3 s" for the selected take.
- Fix the take grid cutting off rows. The grid was as tall as the space left
  under a fixed-height panel, which at the default window size was less than
  two rows, and it scrolled to the newest take. The grid now shows whole rows
  only. It is as tall as the rows that fit in 160 points from the row at its
  top, which is two rows of plain tiles, or one row of tiles that carry a
  status line and a long note, so its height can change by a few points as
  you scroll past tiles of different heights. Scrolling with a wheel, a
  trackpad or the scroller comes to rest on a row's top edge, one slow turn
  of a wheel moves one row, and the last rows rest with nothing under them.
  Selecting a take scrolls only as far as showing its row requires. A window
  resize that changes the number of columns brings the selected take back
  into view; deleting a take or editing the script leaves the grid on the row
  you scrolled to. Drag the grid's top edge up to show more rows. On release
  the height settles on the nearest whole rows, and it never takes the editor
  below 220 points or the script text below one line, in a shorter window
  too. Drag the edge back down for the
  automatic height.
- The HTTP API lists every installed engine in `GET /v1/models`, takes the
  engine in the speech body's `model` field or the `model` query parameter,
  and names the engine in `X-Drama-Engine` and `X-Drama-Model`. A file
  response carries `X-Drama-Samples`; `X-Drama-Frames` and
  `X-Drama-Generated-Frames` are Drama 3 only. `GET /v1/takes/{id}` returns
  `samples`, with `frames` and `codes_base64` for a Drama 3 take.
- `drama setup` reports both engines and takes `--ming-weights`. `drama serve`
  serves every installed engine and takes `--engine drama3|ming` (or
  `DRAMA_ENGINE`), `--ming-weights` and `--voices`.
- `drama-say` takes `-e` or `--engine`, and `--verbose` names the engine that
  made the take.
- The API's `401` message names the token file the server reads, which is in
  `DRAMA_STUDIO_HOME` when that is set.
- The MCP `synthesize_speech` tool takes an `engine`, and `studio_status`
  lists every installed engine.
- Every speech route takes `language`, a BCP 47 code such as `en` or
  `zh-Hans`, in the JSON body or the query string. The engine speaks and
  checks the text in that language and skips detection, so a wrong code fails
  the word check. A value that is not a language code gets `400`, and so does
  a language Ming does not speak on Ming. The MCP `synthesize_speech` tool
  takes `language`, and `drama-say` takes `-l` or `--language`.
- A script in a language this Mac has no Apple speech model for no longer
  fails with `500`. The bundled Whisper model alone checks its words, and the
  take carries the notice "This Mac has no Apple speech model for Spanish, so
  only Whisper checked the words." in the app, `X-Drama-Notices`, the MCP tools
  and `drama-say`. On a Mac where Apple speech recognition isn't available
  at all, the notice says "Apple speech recognition isn't available on this
  Mac, so only Whisper checked the words." Drama Studio downloads no speech
  model. A script whose language the check cannot hear (it mixes languages,
  its language is uncertain, or Whisper does not know it) fails with `400`
  instead of `500` on every speech route. A streamed response refuses it
  before it starts, instead of sending `200` and then an `error` event, and
  the refused request does not hold the one generation slot. The live route
  refuses a `language` Whisper does not know up front; a sentence whose
  language it cannot tell still ends the session with an `error` event.
- The word check compares other languages with their own rules. Spanish,
  French, Italian and Catalan ignore accents except "ñ", German spells out
  umlauts and "ß", and Chinese and Japanese compare character by character
  with traditional and simplified Chinese, and katakana and hiragana, as one.
  The shared final s rule now applies only to English, like the other English
  rules. The acceptance policy is revision 9, so takes checked under an
  earlier revision show "earlier word check".
- A line whose language the engine cannot tell is read in the macOS user's
  language, when the text is in a script that language uses. A line cannot be
  told when the recognizer is uncertain, or when the line has fewer than four
  words and the recognizer is less than 0.95 sure. "Hi." no longer fails as
  Catalan, and "Goodbye." no longer fails with "the script's language is
  uncertain". In a live session, such a sentence takes the language of the
  sentence before it.
- A failed event stream, from `GET /v1/audio/speech/stream` or the live route
  with `Accept: text/event-stream`, ends as a complete chunked body after its
  `error` event. Before, it closed without the last chunk and curl exited
  with code 18. A failed raw PCM stream still ends without the last chunk,
  because raw PCM has no other way to report the failure.
- The app's API server answers while the **Recover unsaved work?** alert is
  open. Before, `GET /v1/health`, the voice routes and every speech request
  waited until the alert was answered, so a launcher polling `/v1/health`
  timed out. `/v1/health` now also answers while the app's main thread is
  busy, and its `busy` field still reports a generation in the window.
- New public API: `MingSynthesizer`, `MingLocation`, `MingVoiceEncoding`,
  `SpeechEngines`, `EngineCapabilities`, `CueSupport`, `EngineInstall`,
  `HuggingFaceCache`, `SpeechNotice`, `SpeechOutline`, `EngineDescription`,
  `VoiceEncodingStore`, `DramaSetup.check(ming:)`, `SpeechResult.notices`,
  `SpeechRequest.language`, `SpeechNotice.wordsCheckedByOneRecognizer(language:missing:)`,
  `SpeechNotice.AppleSpeech`
  and `SpeechVerificationError.language(_:)`.
  `EngineInstall` names each engine's `publisher`, `license` (an
  `EngineInstall.License` with `requiresAgreement`), `recommendedMemory`
  and `downloadBytes`. `EngineCapabilities` has `expressiveness` and
  `noteEmotions`. `SpeechNotice.message(on:)` names the engine that ran the
  request, and `SpeechNotice.ignoredExpressiveness` reports an Expressiveness
  setting the engine ignores. `SpeechEngines.Factory.placeholder(_:)` holds
  the selection before any engine is installed.
- DramaEngine depends on the MingTTS package. `MING_PACKAGE_PATH` builds
  against a local checkout.

Breaking: voices, takes and sentence timing no longer assume Drama 3, so a
second engine can share them.

- `Take` holds `text` and a `TakeContext`; `.drama3(codes:)` carries the
  codes. `frameCount` and `frames` are gone; `sampleCount` and
  `durationSeconds` remain. Takes saved with `codes` still decode.
- `ReferenceVoice` holds `encodings`, one `VoiceEncoding` per
  `SpeechEngineID`, and `clipSampleCount`. Voices saved with `codes` decode
  with a Drama 3 encoding.
- `SpokenSentence` counts `samples` instead of `frames`. Records saved with
  `frames` still decode.
- `SpeechSynthesizer` replaces `encodeReference(audioURL:transcript:name:)`
  with `encodeVoice(samples:transcript:)` and the `cloneVoice` extension, drops
  `decode(frames:)`, and adds `engineDescription` and `isTuned`.
- `SpeechResult.frames` is gone. `Drama3Prompt.HistoryTurn` is its own type.
- `SetupReport.location` is now `directory: URL?`, and the report names its
  `engine`. `DramaSetup.downloadCommand` is now
  `SpeechEngineID.install.downloadCommand`.
- `DramaCodec.loadAudio` is now `ReferenceAudio.load(url:)`, which reads the
  whole file in blocks. `ReferenceAudio.write(_:to:)` stores a clip.
  `DramaCodec.recreateClip(of:directory:)` decodes a voice's Drama 3 codes.
- The app's project format is 5. It still opens formats 1 to 4. The voice
  library keeps each voice's clip beside its JSON file.
- The word check hears a take that ends in silence with 0.75 s of silence
  appended, so a complete final word on a take with little trailing silence
  clears the 0.5 floor on the first pass. A take still sounding at its last
  sample is heard as it is. The separate end-of-audio confirmation pass and its
  0.9 floor are gone. The acceptance policy is revision 8, so takes checked
  under an earlier revision show "earlier word check".
- The word check takes a word with a final s and the same word without it as
  the same before a word that starts with s, when both have three letters or
  more: "beam sweep" matches "beams sweep". The two s sounds run together, and
  Apple's transcriber and whisper wrote different forms for the same takes.
- The word check's `homophones` table in `EnglishSpokenForms.json` accepts
  "fairy" for "ferry" and "fairies" for "ferries".
- Those two fixes end false rejections of correct takes that were already on
  `main`. A 20-second Drama 3 paragraph that failed for some seeds now passes
  for seeds 100 to 104. "The ferry docked at dawn." failed all six attempts on
  both engines because whisper heard "fairy". The acceptance policy stays at
  revision 8.

## 2.1.3

- Accept the different ways the same words are spoken and written in the
  word check. English numbers match by value and kind: digits, cardinal,
  paired ("nine thirty"), decimal, decade, money and units. A different value
  or kind never matches. UK and US spellings, unit abbreviations, possessive
  apostrophes and compound spacing also match.
- Accept Apple's lossy number formats, such as "130" for "one thirty", only
  from the Apple transcript. The independent recognizer still needs an exact
  reading.
- Check currency. "£12" no longer matches speech that says "twelve dollars".
- Keep leading zeros. "Agent 007" no longer matches "Agent seven".
- Accept every cue, including typed `[cues]` and directions such as
  `(laughing)`. On a cued line, ignore short recognition labels and inserted
  sounds such as "ugh"; every scripted word is still required.
- Lower Apple's per-word confidence floor from 0.5 to 0.3 for interior words.
  The final word keeps 0.5 and end-of-audio confirmation.
- Bump the acceptance policy to revision 7. Takes checked under an earlier
  revision show "earlier word check" until they are generated again.
- Match the expected words about 16 times faster by compiling patterns once.
- Add `tools/word_check_eval`, which measures the check on 841 recorded
  Drama 3 clips. Across them, correct clips accepted rose from 255/508 to
  426/508, and wrong clips accepted fell from 3/241 to 0/241.

## 2.1.2

- Compare the installed codec archive's recorded SHA-256 with the release's
  digest at setup. Reuse matching models across app releases and download
  changed or missing codecs. Older installs without a recorded digest need
  one verified download. Verify cached archives before reuse and record the
  new digest only after all three models are installed.

## 2.1.1

- Show background app downloads as a horizontal progress bar that follows
  the download task's actual progress. Clear the bar when the download ends
  or fails, and use the existing spinner for checking and verification.

## 2.1.0

- Keep assigned library voices matched to their speakers across screenplay
  sentences. Untagged reference clips now use their cast index instead of all
  being labeled speaker 0. Preserve explicit reference speaker tags.
- Add regression coverage for multi-voice prompts and the Herald and Engineer
  screenplay. Verify playback with the saved Herald and Newsreader voices.

## 2.0.0

- Save a voice from a selected complete, word-checked take, including Model
  default takes. Name the voice and select it automatically for future reads.
  Preserve the selected take's original words and codes after script edits
  and project reopening, without changing the export selection.
- Use Metal for the independent word recognizer. Preserve model integrity,
  native confidence checks, and independent transcript verification.
- Accept guarded English ordinal and clock formatting equivalents during
  word verification. Preserve decimal values, signs, negation, word order,
  and uncertainty checks.
- Remove Quick Preview from the app, HTTP API, MCP tool, and say command.
  Existing projects retain their audio and drop the obsolete preview setting
  when saved.
- Breaking API changes: replace
  `GenerationConfig.make(expressiveness:quickPreview:)` with
  `GenerationConfig.make(expressiveness:)`. Remove
  `SpeechParameters.quickPreview`, `SayCommand.quickPreview`, and the
  `drama-say --quick` option. Normal app and API generation use word checks.
- Preserve reference speaker tags when a single-speaker script uses a
  nonzero speaker number.

## 1.1.0

- Display takes in a resizable, scrolling card panel and add take deletion.
  Remove the redundant dice generation action.
- Check generated words locally before releasing normal speech, including
  designed-voice previews and adjacent sentence boundaries. Retry rejected
  attempts and report exhaustion instead of creating a completed take.
  Quick Preview remains unchecked.
- Keep voice-design auditions and main generation on the same checked path,
  improve retry directions, and preserve cue reactions during word comparison.
- Checked generation requires macOS 26 and an installed on-device speech
  model for the script language. Bundle the independent word recognizer.
- Known limitations: some Mia and Hila requests can still exhaust retries.
  Voice and cue reliability is not guaranteed for every input.
- Keep model status across settings tabs and show a neutral state while checking.
  Use Settings > Updates for all update controls and installation confirmation.
- Add Clear Script and Clear Section actions, resizable take cards,
  and screenplay errors with format examples and help.
- Reuse parsed script status across UI controls and calculate waveform peaks
  away from the main thread. Refresh waveforms when equal-length takes change.
- Document system requirements and distinguish recommended memory from tested
  hardware. Correct model-location help and partial-streaming examples.

## 1.0.3

- Fit setup windows to their content instead of inheriting the editor's large
  default or restored size. Long setup messages scroll while action buttons
  remain visible; completing setup returns to a resizable editor. (#10)
- Include the usage-sharing screen in layout coverage and add a regression
  for short setup content and long errors. (#10)

## 1.0.2

- Retry incomplete chunks before normal playback for every voice. Keep short
  sentences separate, allow pauses before speech finishes, and give slow
  reference voices more generation time. Quick Preview retains partial streaming. (#8)
- Make optional silence-stop checkpoints deterministic for seeded generation. (#8)
- Preserve all takes, voice assignments, and export selections in projects.
  Add recovery drafts, Save As, unsaved-work prompts, and regeneration of
  changed sections. Project format 2 requires this app version. (#9)
- Separate auditioning from export selection and warn about outdated or
  incomplete audio. Adapt the studio and dialogs to smaller windows. (#9)
- Download verified app updates in the background and ask before restarting.
  Wait for project quit approval before starting the installer. (#7, #9)
- Add optional anonymous usage counts, sent only after explicit consent.
  Scripts, audio, transcripts, and voice information are excluded.

## 1.0.1

- Preserve retry safeguards for streamed laughter, emotion cues, passage tags,
  and director's notes. These requests send completed sentences when retries
  are enabled, so failed attempts can be replaced before playback. Plain text
  and Quick Preview retain partial streaming. (#6)
- Exclude passage markup from speech timing estimates and frame budgets. (#1)
- Stop showing a false "stopped early" warning when reopening saved projects. (#2)
- Decode form-encoded spaces in API query text while preserving encoded plus
  signs and URL paths. (#5)
- Compare streamed audio with its own take in the API smoke test, and make
  session progress tests independent of polling timing. (#3, #4)

- `GenerationConfig.topP` at 1 or above now applies no nucleus cut: every
  candidate up to `topK` stays eligible. Before, the cut compared the
  cumulative mass against 1 on rounding noise, so on peaked rows the CPU
  reference and the GPU sampler cut at different places and their random
  streams drifted apart from the next row on (1073 of 2000 picks differed on
  real tower logits at topK 600; now 0 of 60,000). Top-p below 1, which is
  the whole range of the app's Expressiveness slider, is unchanged, and the
  default-setting parity tests still pass.

## 1.0.0

The first release of DramaEngine as a library for other macOS apps.

- One package dependency gives the engine: `ModelLocation`,
  `DramaSynthesizer` and the `SpeechSynthesizer` protocol, `SpeechRequest`,
  `SpeechEvent`, `SpeechResult`, `Take`, `ReferenceVoice`, `VoiceDesign`,
  `GenerationConfig` with `Chunking`, `StreamingMode` and `FrameCap`,
  `GenerationEstimate`, `StreamedAudio`, `Drama3Chunking.splitSentencesTagged`,
  `Drama3Prompt.render`, `DramaCodec`, and `MockSynthesizer`.
- `DramaSetup` checks an install without loading the model and prepares it:
  it builds the Core ML codec models with the bundled `convert_codec.py`
  through a Python you name, and tunes the kernels for the Mac.
- `PronunciationDictionary` and `PronunciationRule` moved from `DramaServer`
  to `DramaEngine`. Code that used them through `import DramaServer` now
  needs `import DramaEngine`.
- Engine internals (the model, the frame generator, the tokenizer, the
  autotuner, the Metal context, the prompt builder's token rows) are
  `package`: the repository's own targets use them, other packages cannot.
- Every public symbol has a doc comment, and every public value type is
  `Sendable`. A DocC catalog covers getting the model, voices, and
  streaming.
- `tools/make_xcframework.sh` builds `DramaEngine.xcframework` for macOS on
  Apple silicon, with the Metal kernel sources and the codec conversion
  script inside the framework.
- `GenerationConfig` adds three defaults for lines with performance cues.
  `stopOnLoop` (true) stops a chunk whose main tokens repeat in a cycle, as
  a laughter loop does. `retryWithoutEOSBelow` (1.0) generates a chunk
  again when the loop guard stopped it, or when it stopped before the end
  of speech with less audio than its text expects. `capSecondsPerCue` (1.5)
  gives a text-derived frame cap 1.5 s for each bracket cue. On 8 cue lines
  every sentence came out in 95% of 40 runs, against 80% of 55 runs
  before. Set the three to false, 0 and 0 for the earlier behaviour.
- Of two attempts at a chunk, the engine now keeps one that reached the
  end of speech over one that did not, then the one with more speech.
- `GenerationConfig.make(expressiveness:quickPreview:)` runs from steady
  (0) through the vendor's sampling (0.5, the default) to the Hugging Face
  Space's (1: temperature 1.0, top-p 0.9, no top-k), linear between. Above
  the middle `topK` is 4097, every candidate. Measured over the 165-row
  reliability study: no prose row lost, every sentence of the cue lines,
  fewer retries, 0.007 more word error rate on prose.
- The silence stop reads the newest frames through a third Core ML model,
  `DramaCodecProbe`, the fp16 decoder exported at 64 frames (353 MB):
  `DramaCodec.probeFrames`, `probeContext`, `probeName` and `modelNames`,
  and `CodecError.wrongShape` for a model file built at another frame count.
  A reading costs 190 ms instead of a 1.6 s 512-frame decode, so the stop
  fires 9 to 21 frames after the audio holds 2 s of silence where before it
  never fired on the cue lines; `convert_codec.py` writes the probe beside
  the other two models, `DramaSetup` requires it, and the conversion venv
  recipe pins `numpy<2.4`.
