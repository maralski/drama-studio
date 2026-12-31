// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation
import NaturalLanguage

package enum ScriptLanguage {
    /// The language of the user's macOS, which a line too short to tell is read in.
    package static var userLanguage: String {
        let language = Locale.Language(identifier: Locale.preferredLanguages.first ?? "en")
        let code = language.languageCode?.identifier ?? "en"
        return language.script.map { "\(code)-\($0.identifier)" } ?? code
    }

    /// The language a request is spoken and checked in: the one it names,
    /// else the one its text is written in.
    package static func language(of request: SpeechRequest) throws -> String {
        try request.language ?? identify(request.text, fallback: userLanguage)
    }

    /// The language `text` is written in. `fallback` answers for text the
    /// recognizer cannot tell in a script that language is written in: an
    /// uncertain result that allows for it, or a line of under four words.
    package static func identify(_ text: String, fallback: String? = nil) throws -> String {
        let spoken = withoutAmpersands(DirectorsNote.spokenWords(text), fallback: fallback)
        let enough = 4
        func hasEnoughWords(_ text: String, numbers: Bool = true) -> Bool {
            let tokenizer = NLTokenizer(unit: .word)
            tokenizer.string = text
            var count = 0
            tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
                if numbers || !text[range].contains(where: \.isNumber) { count += 1 }
                return count < enough
            }
            return count >= enough
        }
        func hasEnoughEvidence(_ text: String) -> Bool { hasEnoughWords(withoutMeasures(text), numbers: false) }
        return try choose(overall: evidence(spoken), segments: DirectorsNote.sentences(spoken).filter(hasEnoughEvidence).map(evidence),
                          short: !hasEnoughWords(spoken), mostlyNumbers: !hasEnoughEvidence(spoken), fallback: fallback)
    }

    /// A number and its unit, which say nothing about the language and still
    /// sway the recognizer: "120 km a 80 km/h" makes a Spanish line Portuguese.
    private static let measure = try! NSRegularExpression(pattern: #"\p{N}[\p{N}.,:]*\s?(?:km/h|[ckm]?m[²³]?|k?g|[°%€$£]\s?[CF]?)?(?!\p{L})"#)

    /// "&" hides the word that tells the language: "Rock & roll will never die." is German at 0.89 and with "and" English. So it is read in `fallback`.
    private static func withoutAmpersands(_ text: String, fallback: String?) -> String {
        guard let and = ["en": "and", "de": "und", "fr": "et", "es": "y"][code(fallback ?? "")] else { return text }
        return text.replacing(#/(?<before>\p{L}\s?)&(?=\s?\p{L})/#) { "\($0.output.before) \(and) " }
    }

    private static func withoutMeasures(_ text: String) -> String {
        measure.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
    }

    private static func evidence(_ text: String) -> [String: Double] {
        let detector = NLLanguageRecognizer()
        detector.processString(withoutMeasures(text))
        return Dictionary(uniqueKeysWithValues: detector.languageHypotheses(withMaximum: 3).map { ($0.key.rawValue, $0.value) })
    }

    package static func preferredLocale(language: String, installed: [Locale], preferences: [String]) -> Locale? {
        let requested = Locale(identifier: language).language
        let candidates = installed.filter {
            $0.language.languageCode == requested.languageCode
                && (requested.script == nil || Locale.Language(identifier: $0.language.maximalIdentifier).script == requested.script)
        }
        for preference in preferences {
            let id = Locale(identifier: preference).identifier(.bcp47)
            if let exact = candidates.first(where: { $0.identifier(.bcp47) == id }) { return exact }
        }
        return candidates.sorted { $0.identifier(.bcp47) < $1.identifier(.bcp47) }.first
    }

    /// On 164 everyday English lines of one to three words the recognizer
    /// named another language at 0.75 or more once ("Hi." as Catalan at 0.80)
    /// and never at 0.9; on 60 French, Spanish and German ones it named a
    /// wrong language at up to 0.93 and never at 0.95.
    static let shortLineConfidence = 0.95
    /// The languages it tells from under four words and some numbers. It took
    /// "Volume 2, No. 7, pp. 113–120." for Portuguese at 0.93 and "Level 2,
    /// bay 14." for Indonesian, but no such English line for one of these.
    private static let wellKnown: Set = ["en", "zh", "ja", "ko", "de", "fr", "es"]

    package static func choose(overall: [String: Double], segments: [[String: Double]], short: Bool = false, mostlyNumbers: Bool = false,
                               fallback: String? = nil) throws -> String {
        let strong = Set(segments.compactMap { scores -> String? in
            guard let best = best(of: scores), best.score >= 0.8 else { return nil }
            return code(best.language)
        })
        guard strong.count <= 1 else {
            throw SpeechVerificationError.language("this script mixes languages; generate each language separately")
        }
        let best = best(of: overall)
        let confident = best.map { $0.score >= 0.75 && $0.language != "und" && (strong.isEmpty || strong.contains(code($0.language))) } ?? false
        if let fallback, strong.isEmpty {
            let sameScript = best.map { $0.language == "und" || script($0.language) == script(fallback) } ?? true
            let few = short || mostlyNumbers && !(best.map { wellKnown.contains(code($0.language)) } ?? false)
            let sure = confident && !(few && best!.score < shortLineConfidence)
            // A longer line isn't in a language the recognizer gives no chance.
            let possible = few || overall.contains { code($0.key) == code(fallback) && $0.value >= 0.05 }
            // "La torre mide aprox. 300 metros." is Catalan at 0.52 and Spanish at 0.30.
            let known = Self.best(of: overall.filter { wellKnown.contains(code($0.key)) }).flatMap { $0.score * 2 >= best?.score ?? 0 ? $0.language : nil }
            if sameScript && !sure { return possible ? fallback : known ?? best?.language ?? fallback }
        }
        guard let best, confident else {
            throw SpeechVerificationError.language("the script's language is uncertain; use a complete sentence")
        }
        return best.language
    }

    /// The likeliest language. A Chinese sentence whose characters are the
    /// same in both scripts scores half for each, so a language's scripts count together.
    private static func best(of scores: [String: Double]) -> (language: String, score: Double)? {
        Dictionary(grouping: scores, by: { code($0.key) }).values.map { scripts in
            (scripts.max { ($0.value, $1.key) < ($1.value, $0.key) }!.key, scripts.reduce(0) { $0 + $1.value })
        }.max { $0.1 < $1.1 }
    }

    private static func code(_ language: String) -> String { String(language.prefix { $0 != "-" }) }

    private static func script(_ language: String) -> String? {
        Locale.Language(identifier: Locale.Language(identifier: language).maximalIdentifier).script?.identifier
    }

    /// The installed Apple speech model for `locale`'s language, or what this
    /// Mac lacks: the recognizer itself, or a model for the language, which
    /// covers one Apple has none for and one it has not downloaded.
    package static func appleModel(recognizerAvailable: Bool, locale: Locale?, installed: [Locale]) -> AppleRecognizer {
        guard recognizerAvailable else { return .missing(.recognizer) }
        guard let locale, let model = installed.first(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) })
                ?? installed.first(where: { $0.language.languageCode == locale.language.languageCode }) else {
            return .missing(.model)
        }
        return .model(model)
    }
}

/// Apple's half of the word check: the model it uses, or what this Mac lacks.
package enum AppleRecognizer: Equatable, Sendable {
    case model(Locale)
    case missing(SpeechNotice.AppleSpeech)
}
