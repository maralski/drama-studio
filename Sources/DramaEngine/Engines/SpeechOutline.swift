// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// How an engine will cut and perform a request, known before it runs and
/// without its weights: the script line of each generation turn, how long
/// each should take, and what the engine cannot perform as written. The app
/// reads it for script lines, the estimate and notices; each synthesizer
/// reports the same notices in its result.
public struct SpeechOutline: Sendable, Equatable {
    public let engine: SpeechEngineID
    /// The script text of each turn, cues as written.
    public let lines: [String]
    /// Expected spoken seconds per turn, at 16 letters per second or the
    /// slowest reference voice's pace, digits and symbols counted as the words
    /// they are read as. On Drama 3 without reference voices, the first
    /// earlier Drama 3 take is the voice and sets the pace.
    public let expectedSeconds: [Double]
    public let notices: [SpeechNotice]

    /// - Throws: ``PromptError`` for a request the engine cannot take.
    public init(_ request: SpeechRequest, engine: SpeechEngineID) throws {
        self.engine = engine
        if [!request.references.isEmpty, request.character != nil, request.builtInVoice != nil].filter({ $0 }).count > 1 { throw PromptError.voiceConflict }
        try request.builtInVoice?.check(on: engine)
        let text = request.text
        guard !UnicodeWhitespace.strip(text).isEmpty else { throw PromptError.emptyText("text") }
        if request.note.flatMap(DirectorsNote.clean) != nil, DirectorsNote.sentences(text).isEmpty { throw PromptError.emptyText("line") }
        var config = request.config
        if engine == .ming {
            try MingCues.checkLanguage(of: request)
            config.chunking = .sentences
        }
        lines = GenerationPlan.lines(text: text, config: config)
        var voices = request.references.map { (DirectorsNote.spokenWords($0.transcript), $0.durationSeconds) }
        if voices.isEmpty, engine == .drama3, let take = request.previousTakes.first(where: { $0.context.engine == .drama3 }) {
            voices = [(DirectorsNote.spokenWords(DirectorsNote.spokenText(ofTurn: take.text, character: request.character)), take.durationSeconds)]
        }
        expectedSeconds = lines.map { SpokenPace.expectedSeconds(line: $0, voices: voices) }
        var notices: [SpeechNotice] = []
        let foreign = request.previousTakes.filter { $0.context.engine != engine }
        if let other = foreign.first { notices.append(.otherEngineTakes(other.context.engine, count: foreign.count)) }
        if engine == .ming { notices += MingCues.translate(lines: lines, note: request.note).notices }
        if !engine.capabilities.expressiveness, !request.config.hasDefaultSampling { notices.append(.ignoredExpressiveness) }
        self.notices = notices
    }
}

/// How long a line takes to speak: 16 letters per second, or slower when a
/// reference voice speaks its own transcript more slowly.
package enum SpokenPace {
    package static func expectedSeconds(line: String, voices: [(transcript: String, seconds: Double)] = []) -> Double {
        let secondsPerLetter = voices.reduce(1 / FrameGenerator.charactersPerSecond) { pace, voice in
            let count = letters(in: voice.transcript)
            guard count > 0 else { return pace }
            return max(pace, voice.seconds / Double(count))
        }
        return Double(letters(in: DirectorsNote.spokenWords(line))) * secondsPerLetter
    }

    /// The length of `text` read aloud, in Latin letters. "$1,299.99" is nine
    /// characters and some sixty letters, and one Chinese character takes as
    /// long to say as four letters.
    static func letters(in text: String) -> Int { text.reduce(0) { $0 + letters(for: $1) } }

    private static func letters(for character: Character) -> Int {
        let scalar = character.unicodeScalars.first!
        switch scalar.value {
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x3FFFF: return 4
        case 0xAC00...0xD7A3: return 3
        case 0x3041...0x30FF, 0xFF66...0xFF9D: return 2
        default: break
        }
        switch scalar.properties.generalCategory {
        case .decimalNumber, .otherNumber, .currencySymbol, .mathSymbol, .otherSymbol: return 8
        default: return character == "%" || character == "#" ? 8 : 1
        }
    }
}

extension GenerationConfig {
    /// Sampling as ``make(expressiveness:)`` sets it at the default expressiveness.
    var hasDefaultSampling: Bool {
        let standard = GenerationConfig.make(expressiveness: GenerationConfig.defaultExpressiveness)
        return temperature == standard.temperature && topP == standard.topP && topK == standard.topK
    }
}
