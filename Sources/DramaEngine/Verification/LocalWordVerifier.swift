// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import AVFoundation
import Foundation
import Speech
import Synchronization
internal import WordRecognitionProtocol

/// Native recognition receives only audio and a language, never the script as
/// hints. Keep this bridge independent of the occupied synthesizer actor.
package struct LocalWordVerifier: Sendable {
    /// The language the words are compared in.
    let locale: Locale
    /// Apple's installed speech model for the language, or what this Mac
    /// lacks, in which case the independent recognizer alone checks the words.
    private let apple: AppleRecognizer
    private let independent: IndependentWordRecognizer
    /// What the request should know about how its words were checked.
    package var notices: [SpeechNotice] { Self.notices(apple, language: locale) }
    private let owner = UUID()
    private let plannedLines: [String]?

    /// A verifier for the planned `lines`, one per generated unit; nil unless the config requires word verification.
    /// `language` is the request's, or nil to tell it from the lines.
    package static func prepare(lines: [String], language: String? = nil, config: GenerationConfig, shouldContinue: () -> Bool) throws -> Self? {
        guard config.wordVerification == .required else { return nil }
        return try prepare(text: lines.joined(separator: " "), language: language, plannedLines: lines, shouldContinue: shouldContinue)
    }

    package static func prepare(text: String, shouldContinue: () -> Bool) throws -> Self {
        try prepare(text: text, language: nil, plannedLines: nil, shouldContinue: shouldContinue)
    }

    private static func prepare(text: String, language: String?, plannedLines: [String]?, shouldContinue: () -> Bool) throws -> Self {
        guard #available(macOS 26, *) else {
            throw SpeechVerificationError.unavailable("checked generation requires macOS 26 or later")
        }
        let deadline = ContinuousClock.now + .seconds(30)
        try WordCoverage.prepare()
        let spoken = DirectorsNote.spokenWords(text)
        guard !spoken.isEmpty else { throw PromptError.emptyText("spoken words") }
        let language = try checkedLanguage(of: spoken, named: language)
        let apple = try blocking(timeout: ContinuousClock.now.duration(to: deadline), shouldContinue: shouldContinue) {
            await appleRecognizer(language: language)
        }
        let independent = try IndependentWordRecognizer(language: recognitionLanguage(language), deadline: deadline, shouldContinue: shouldContinue)
        return Self(apple: apple, language: language, independent: independent, plannedLines: plannedLines)
    }

    init(apple: AppleRecognizer, language: String, independent: IndependentWordRecognizer, plannedLines: [String]?) {
        if case .model(let model) = apple { locale = model } else { locale = Locale(identifier: language) }
        self.apple = apple
        self.independent = independent
        self.plannedLines = plannedLines
    }

    /// The language `text` is spoken in, `language` when the request names
    /// one. Throws ``SpeechVerificationError/language(_:)`` when no word
    /// check can hear it: the script mixes languages, its language is
    /// uncertain, or Whisper doesn't know it. Needs no recognizer, so a
    /// server can refuse the request before it starts.
    package static func checkedLanguage(of text: String, named language: String?) throws -> String {
        let language = try language ?? ScriptLanguage.identify(text, fallback: ScriptLanguage.userLanguage)
        guard WordRecognitionAssets.multilingualLanguages.contains(recognitionLanguage(language)) else {
            let name = Locale(identifier: "en").localizedString(forLanguageCode: language) ?? language
            throw SpeechVerificationError.language("Drama Studio's speech recognizer doesn't know \(name), so it can't check words in it")
        }
        return language
    }

    @available(macOS 26, *)
    private static func appleRecognizer(language: String) async -> AppleRecognizer {
        let installed = await SpeechTranscriber.installedLocales
        let requested = ScriptLanguage.preferredLocale(language: language, installed: installed, preferences: Locale.preferredLanguages)
            ?? Locale(identifier: language)
        let locale = await SpeechTranscriber.supportedLocale(equivalentTo: requested)
        return ScriptLanguage.appleModel(recognizerAvailable: SpeechTranscriber.isAvailable, locale: locale, installed: installed)
    }

    private static func notices(_ apple: AppleRecognizer, language: Locale) -> [SpeechNotice] {
        guard case .missing(let missing) = apple else { return [] }
        return [.wordsCheckedByOneRecognizer(language: language.identifier(.bcp47), missing: missing)]
    }

    /// The notices a checked request for `text` will carry, known before it
    /// runs, for responses that send their notices ahead of the audio.
    /// Throws as ``checkedLanguage(of:named:)`` does, so a request the check
    /// can't hear fails before any response starts.
    package static func notices(text: String, language: String?, config: GenerationConfig) async throws -> [SpeechNotice] {
        guard #available(macOS 26, *), config.wordVerification == .required, !DirectorsNote.spokenWords(text).isEmpty else { return [] }
        let language = try checkedLanguage(of: text, named: language)
        return notices(await appleRecognizer(language: language), language: Locale(identifier: language))
    }

    /// Whisper's code for a BCP 47 language.
    static func recognitionLanguage(_ language: String) -> String {
        let base = Locale(identifier: language).language.languageCode?.identifier ?? language
        return ["nb": "no", "fil": "tl", "jv": "jw"][base] ?? base
    }

    package func check(samples: [Float], line: String, shouldContinue: () -> Bool) throws -> Bool {
        try check(samples: samples, line: line, boundary: nil, shouldContinue: shouldContinue)
    }

    package struct VerifiedRawUnit: Sendable {
        fileprivate let samples: [Float]
        fileprivate let index: Int
        fileprivate let owner: UUID
        package var verifiedSamples: [Float] { samples }
    }

    private struct AdjacentBoundary {
        let previous: VerifiedRawUnit
        let current: VerifiedRawUnit
        let previousLine: String
        let currentLine: String

        private static let whisper = try! NSRegularExpression(pattern: #"<whisper\b|\[[^\[\]]*whisper[^\[\]]*\]"#, options: .caseInsensitive)
        /// Whether one sentence is whispered and the other isn't. Apple's
        /// recognizer hears each of them alone, but after a normal voice it
        /// loses the start of a whisper or all of it.
        var meetsWhisper: Bool {
            let whispered = [previousLine, currentLine].map { Self.whisper.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
            return whispered[0] != whispered[1]
        }

        private static let openingCue = try! NSRegularExpression(pattern: #"^\s*(?:<[^<>]*>\s*)*\["#)
        /// The independent recognizer's `transcript`, and where the pair opens
        /// with a sound, also without its first word. It writes "But you
        /// should have seen his face." for a laugh before "You", having heard
        /// no such word in the same samples alone.
        func readings(of transcript: String) -> [String] {
            guard Self.openingCue.firstMatch(in: previousLine, range: NSRange(previousLine.startIndex..., in: previousLine)) != nil else { return [transcript] }
            return [transcript, String(transcript.drop { $0.isWhitespace }.drop { !$0.isWhitespace })]
        }
    }

    package func checkUnit(samples: [Float], at index: Int, shouldContinue: () -> Bool) throws -> VerifiedRawUnit? {
        guard let plannedLines, plannedLines.indices.contains(index) else {
            throw SpeechVerificationError.unavailable("a generated unit requires its prepared plan")
        }
        guard try check(samples: samples, line: plannedLines[index], shouldContinue: shouldContinue) else { return nil }
        guard shouldContinue() else { independent.cancel(); throw CancellationError() }
        return VerifiedRawUnit(samples: samples, index: index, owner: owner)
    }

    package func checkAdjacent(_ previous: VerifiedRawUnit, _ current: VerifiedRawUnit,
                               shouldContinue: () -> Bool) throws -> Bool {
        guard let plannedLines, previous.owner == owner, current.owner == owner,
              plannedLines.indices.contains(previous.index), plannedLines.indices.contains(current.index),
              current.index == previous.index + 1 else {
            throw SpeechVerificationError.unavailable("adjacent generated units must belong to this prepared plan")
        }
        let left = plannedLines[previous.index], right = plannedLines[current.index]
        return try check(samples: previous.samples + current.samples, line: left + " " + right,
                         boundary: AdjacentBoundary(previous: previous, current: current, previousLine: left, currentLine: right),
                         shouldContinue: shouldContinue)
    }

    private func check(samples: [Float], line: String, boundary: AdjacentBoundary?,
                       shouldContinue: () -> Bool) throws -> Bool {
        guard #available(macOS 26, *) else { throw SpeechVerificationError.unavailable("checked generation requires macOS 26 or later") }
        guard !samples.isEmpty else {
            SpeechAttemptAudit.record(samples: [], line: line, reason: "empty_audio", locale: locale.identifier)
            return false
        }
        let deadline = ContinuousClock.now + .seconds(30)
        let locale = locale
        /// Whisper's step, recorded when it fails.
        func independently<Value>(_ recognition: Recognition?, _ work: () throws -> Value) throws -> Value {
            do { return try work() } catch {
                SpeechAttemptAudit.record(samples: samples, line: line, reason: "independent_recognition_error", locale: locale.identifier,
                                          transcript: recognition?.text ?? "", error: error.localizedDescription)
                throw error
            }
        }
        // Whisper runs on the GPU and Apple's model elsewhere, so both listen at once.
        let clip = try independently(nil) { try independent.send(pcm16: PCM16.encode(samples), deadline: deadline, shouldContinue: shouldContinue) }
        var recognition: Recognition?
        // Both recognizers heard each sentence of a pair alone. Where a whisper
        // meets a normal voice, the independent one hears the pair by itself.
        if case .model(let native) = apple, boundary?.meetsWhisper != true {
            do {
                // A take whose last frame is silent has finished speaking and gets
                // an acoustic endpoint: 0.75 s of silence after it, for the
                // recognizer only, never in the generated samples. A take still
                // sounding at its end is cut mid-word and is judged as it is.
                let frame = ModelConstants.samplesPerFrame
                let endsSilent = samples.count >= frame && DramaSynthesizer.isSilent(samples[(samples.count - frame)...])
                let endpoint = endsSilent ? Array(repeating: Float(0), count: ModelConstants.sampleRate * 3 / 4) : []
                recognition = try Self.blocking(timeout: ContinuousClock.now.duration(to: deadline), shouldContinue: shouldContinue) {
                    try await Self.transcribe(samples + endpoint, locale: native)
                }
                recognition?.endsInSilence = endsSilent
            } catch {
                independent.cancel()
                SpeechAttemptAudit.record(samples: samples, line: line, reason: error is CancellationError ? "cancelled" : "recognition_error", locale: locale.identifier,
                                          error: error.localizedDescription)
                throw error
            }
        }
        guard shouldContinue() else { independent.cancel(); throw CancellationError() }
        let boundarySpan = boundary.flatMap { boundary in
            recognition?.boundaryWordSpan(previousLine: boundary.previousLine, currentLine: boundary.currentLine, locale: locale)
        }
        // Apple drops digits of a price depending on the words around it: "$129.99" for the "$1,299.99"
        // it heard in the same samples alone. So in a pair it needs the words, and some number for each
        // number. Another take of the second sentence can't change what it writes for the first.
        let nativeMatches = recognition.map {
            $0.matches(line: line, locale: locale) || boundarySpan != nil || boundary != nil && $0.matches(line: line, locale: locale, anyNumber: true)
        } ?? true
        let independentTranscript = nativeMatches
            ? try independently(recognition) { try independent.transcript(of: clip, deadline: deadline, shouldContinue: shouldContinue) } : ""
        let matches = nativeMatches && (boundary?.readings(of: independentTranscript) ?? [independentTranscript]).contains {
            Self.independentMatches(line: line, transcript: $0, locale: locale)
        }
        if !matches || boundarySpan != nil {
            let witness = boundary.map {
                SpeechAttemptAudit.BoundaryWitness(
                    session: owner, previousIndex: $0.previous.index, currentIndex: $0.current.index,
                    previousSamples: $0.previous.samples, currentSamples: $0.current.samples,
                    expectedTokenOrdinal: WordCoverage.expectedTokens($0.previousLine, locale: locale).count,
                    heardTokenOrdinal: boundarySpan.flatMap { span in
                        recognition?.spans[..<span].reduce(0) { count, item in
                            count + WordCoverage.recognizedTokens(item.text, line: line, locale: locale, profile: Recognition.profile).count
                        }
                    }, nativeSpanOrdinal: boundarySpan)
            }
            SpeechAttemptAudit.record(samples: samples, line: line, reason: matches ? "verified_boundary_word_matched" : (nativeMatches ? "independent_word_check_rejected" : "word_check_rejected"), locale: locale.identifier,
                                      transcript: recognition?.text ?? "", uncertainSpans: recognition?.uncertainSpans(locale: locale) ?? [],
                                      independentTranscript: independentTranscript,
                                      independentIdentity: independent.identity,
                                      confidenceSpans: recognition?.spans ?? [], boundary: witness)
        }
        guard shouldContinue() else { independent.cancel(); throw CancellationError() }
        guard ContinuousClock.now < deadline else { independent.cancel(); throw SpeechVerificationError.timedOut }
        return matches
    }

    /// The independent recognizer writes numbers as it heard them, so none of
    /// Apple's formatting losses are forgiven in its transcript.
    static func independentMatches(line: String, transcript: String, locale: Locale) -> Bool {
        WordCoverage.matches(line: line, transcript: transcript, locale: locale, profile: .exact)
    }

    /// Bounded wait; cancellation does not wait for a late framework callback.
    /// The detached task owns its buffers and cannot commit generation output.
    private static let nativeCapacity = DispatchSemaphore(value: 4)
    package static func blocking<Value: Sendable>(timeout: Duration = .seconds(30), shouldContinue: () -> Bool,
                                                 work: @escaping @Sendable () async throws -> Value) throws -> Value {
        let deadline = ContinuousClock.now + timeout
        guard shouldContinue() else { throw CancellationError() }
        while nativeCapacity.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            guard shouldContinue() else { throw CancellationError() }
            guard ContinuousClock.now < deadline else { throw SpeechVerificationError.timedOut }
        }
        guard ContinuousClock.now < deadline else { nativeCapacity.signal(); throw SpeechVerificationError.timedOut }
        let completion = Mutex<Result<Value, Error>?>(nil)
        let signal = DispatchSemaphore(value: 0)
        let worker = Task.detached {
            defer { nativeCapacity.signal() }
            let result: Result<Value, Error>
            do { result = .success(try await work()) } catch { result = .failure(error) }
            completion.withLock { $0 = result }
            signal.signal()
        }
        while signal.wait(timeout: .now() + .milliseconds(100)) == .timedOut {
            guard shouldContinue() else { worker.cancel(); throw CancellationError() }
            guard ContinuousClock.now < deadline else { worker.cancel(); throw SpeechVerificationError.timedOut }
        }
        guard shouldContinue() else { worker.cancel(); throw CancellationError() }
        guard ContinuousClock.now < deadline else { worker.cancel(); throw SpeechVerificationError.timedOut }
        return try completion.withLock { try $0!.get() }
    }

    /// Apple SpeechTranscriber's transcript with its word confidences.
    package struct Recognition: Sendable {
        package struct Span: Sendable {
            var text: String
            var confidence: Double
            var hasReportedConfidence: Bool = true
        }
        var text = ""
        var spans: [Span] = []
        /// Whether the take fell silent before it ended, so its last word is complete.
        var endsInSilence = false
        static let profile = WordCoverage.RecognizerProfile.apple

        /// Apple reports correct words at 0.35-0.49 often enough that 0.5 rejected
        /// half of all correct generated clips; the independent check still applies.
        static let confidenceFloor = 0.3
        /// A clipped final word also scores below this, so the last word keeps
        /// it. A complete last word on a take that ends in silence clears it
        /// because the recognizer hears the take with an endpoint appended. A
        /// number there often doesn't: Apple writes "€3.50" and "$25.4 billion"
        /// right at 0.33-0.49. After silence it counts like one inside the line.
        static let endOfAudioFloor = 0.5

        func uncertainSpans(locale: Locale, confidenceFloor: Double = Self.confidenceFloor) -> [String] {
            uncertainIndices(locale: locale, confidenceFloor: confidenceFloor).map { spans[$0].text }
        }

        private var last: Int? { spans.lastIndex { $0.text.contains { $0.isLetter || $0.isNumber } } }

        private func uncertainIndices(locale: Locale, confidenceFloor: Double = Self.confidenceFloor) -> [Int] {
            let last = last
            let endsInNumber = last.map { spans[$0].text.contains(where: \.isNumber) || EnglishNumbers.isScale(spans[$0].text) || isCurrency($0, locale: locale) } ?? false
            let lastFloor = endsInSilence && endsInNumber ? confidenceFloor : max(confidenceFloor, Self.endOfAudioFloor)
            return zip(spans.indices, confidences(locale: locale)).filter { $1 < ($0 == last ? lastFloor : confidenceFloor) }.map(\.0)
        }

        /// Whether the span is the "pounds" of "1250 pounds 50".
        private func isCurrency(_ index: Int, locale: Locale) -> Bool {
            index > 0 && spans[index - 1].text.contains(where: \.isNumber) && WordCoverage.isCurrency(spans[index].text, locale: locale)
        }

        /// Apple splits "one point two" into "one." at 0.7 and "2" at 0.15, in
        /// every clear take of it. The number has one confidence, the mean. It
        /// writes "1250 pounds 50" with "pounds" at 0.02 and is sure of the
        /// numbers, so a currency gets the mean and its number keeps its own.
        /// A currency that may be cut off at the end of a take keeps its own too.
        private func confidences(locale: Locale) -> [Double] {
            var confidences = spans.map(\.confidence)
            for index in spans.indices.dropLast() {
                let mean = (confidences[index] + confidences[index + 1]) / 2
                if WrittenForms.isSplitDecimal(spans[index].text, spans[index + 1].text) {
                    confidences[index] = mean; confidences[index + 1] = mean
                } else if isCurrency(index + 1, locale: locale), endsInSilence || index + 1 != last {
                    confidences[index + 1] = max(confidences[index + 1], mean)
                }
            }
            return confidences
        }

        func matches(line: String, locale: Locale, confidenceFloor: Double = Self.confidenceFloor, anyNumber: Bool = false) -> Bool {
            WordCoverage.matches(line: line, transcript: text, locale: locale, profile: Self.profile,
                                 uncertainSpans: uncertainSpans(locale: locale, confidenceFloor: confidenceFloor), anyNumber: anyNumber)
        }

        func boundaryWordSpan(previousLine: String, currentLine: String, locale: Locale) -> Int? {
            let previous = WordCoverage.expectedTokens(previousLine, locale: locale)
            let current = WordCoverage.expectedTokens(currentLine, locale: locale)
            let line = previousLine + " " + currentLine
            guard !previous.isEmpty, current.count > 1,
                  WordCoverage.expectedTokens(line, locale: locale) == previous + current,
                  let firstCurrent = WordCoverage.unambiguousHeardOrdinal(line: line, transcript: text, expectedOrdinal: previous.count,
                                                                          locale: locale, profile: Self.profile) else { return nil }
            // A date or another written form is one token but can cover several spans, so count the words it is written with.
            func written(_ text: String) -> [[String]] {
                WordCoverage.recognizedTokens(text, line: line, locale: locale, profile: Self.profile).map { WrittenForms.asWritten([$0]) }
            }
            let spanWords = spans.map { written($0.text).flatMap { $0 } }, words = written(text)
            guard spans.map(\.text).joined() == text, spanWords.flatMap({ $0 }) == words.flatMap({ $0 }) else { return nil }
            let first = words[..<firstCurrent].joined().count
            let uncertain = uncertainIndices(locale: locale)
            var ordinal = 0
            for (index, span) in spans.enumerated() {
                defer { ordinal += spanWords[index].count }
                // A number token can stand for several spoken words, so it never qualifies.
                guard ordinal == first, spanWords[index].count == 1, !WordCoverage.isNumber(spanWords[index][0]),
                      span.hasReportedConfidence, span.confidence.isFinite,
                      span.confidence > 0, uncertain.contains(index) else { continue }
                let remaining = uncertain.filter { $0 != index }.map { spans[$0].text }
                if WordCoverage.matches(line: line, transcript: text, locale: locale, profile: Self.profile,
                                        uncertainSpans: remaining) { return index }
            }
            return nil
        }
    }

    @available(macOS 26, *)
    private static func transcribe(_ samples: [Float], locale: Locale) async throws -> Recognition {
        try Task.checkCancellation()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("drama-word-check-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        guard FileManager.default.createFile(atPath: url.path, contents: PCM16.wav(samples), attributes: [.posixPermissions: 0o600]) else {
            throw SpeechVerificationError.unavailable("cannot write the recognition audio buffer")
        }
        let file = try AVAudioFile(forReading: url)
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [],
                                            attributeOptions: [.transcriptionConfidence])
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let reader = Task {
            var recognition = Recognition()
            for try await result in transcriber.results {
                try Task.checkCancellation()
                recognition.text += String(result.text.characters)
                for run in result.text.runs {
                    recognition.spans.append(.init(text: String(result.text[run.range].characters),
                                                   confidence: Double(run.transcriptionConfidence ?? 0),
                                                   hasReportedConfidence: run.transcriptionConfidence != nil))
                }
            }
            return recognition
        }
        return try await withTaskCancellationHandler {
            do {
                _ = try await analyzer.analyzeSequence(from: file)
                try await analyzer.finalizeAndFinishThroughEndOfInput()
                return try await reader.value
            } catch {
                reader.cancel()
                await analyzer.cancelAndFinishNow()
                throw error
            }
        } onCancel: {
            reader.cancel()
            Task { await analyzer.cancelAndFinishNow() }
        }
    }
}
