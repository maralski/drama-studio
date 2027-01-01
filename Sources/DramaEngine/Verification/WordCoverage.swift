// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation
import NaturalLanguage
import Synchronization

/// Compares an audio-only transcript with the requested words. No aggregate
/// error threshold: even one missing word, repetition or negation fails.
package enum WordCoverage {
    /// Who wrote the text, which decides how its numbers may have been said.
    package enum RecognizerProfile: Sendable {
        /// The line as written, read aloud in any of its numbers' common ways.
        case script
        /// Keeps what was said: "one thirty" is 1.30 and "one hundred thirty" is 130.
        case exact
        /// Apple's SpeechTranscriber writes both as 130, and "two point five
        /// million" as 25 million, so its numbers also get those readings.
        case apple
    }

    /// The open word lists, from EnglishSpokenForms.json. The closed grammar
    /// of numbers, such as "twenty" or "thousand", lives in `EnglishNumbers`.
    struct EnglishForms: Decodable {
        var titles: [String: String] = [:]
        /// What an abbreviation may be read as, besides as it is written: "St"
        /// is "saint|street". A key that ends with a period needs it.
        var abbreviations: [String: String] = [:]
        var contractions: [String: String] = [:]
        var reaction_pattern = "(?!)"
        /// Sounds a recognizer writes as words, which a cued line may insert.
        var reaction_words: Set<String> = []
        /// The first word of a parenthesized stage direction: "(laughing)".
        var direction_words: [String] = []
        var spellings: [String: String] = [:]
        /// A word a recognizer writes for another that sounds the same in the
        /// engines' voices, as that other word: "fairy" is "ferry".
        var homophones: [String: String] = [:]
        /// What a hyphen between two numbers may be read as.
        var range_words: [String] = []
        /// A unit right after a number, abbreviated or spelled out, singular or
        /// plural, as one singular name: "kg" and "kilograms" are "kilogram".
        var units: [String: String] = [:]
        /// Unit symbols that are not words, as the unit words they stand for.
        var unit_symbols: [String: String] = [:]
        /// A currency word after a number, as one singular name.
        var currency_words: [String: String] = [:]
        /// A currency symbol beside a written number, as its currency name.
        var currency_symbols: [String: String] = [:]
    }
    private static let forms = Result { () throws -> EnglishForms in
        guard let url = EngineResources.bundle().url(forResource: "EnglishSpokenForms", withExtension: "json") else {
            throw SpeechVerificationError.unavailable("the word-normalization resource is missing")
        }
        return try JSONDecoder().decode(EnglishForms.self, from: Data(contentsOf: url))
    }
    private static var englishForms: EnglishForms { (try? forms.get()) ?? EnglishForms() }
    package static func prepare() throws { _ = try forms.get() }
    /// Whether a word of an English transcript is "pounds", "cents." or another currency.
    static func isCurrency(_ word: String, locale: Locale) -> Bool {
        LanguageRules(locale).english && englishForms.currency_words[word.lowercased().filter(\.isLetter)] != nil
    }

    private static func alternation(_ words: some Collection<String>) -> String {
        words.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
    }
    private static let titlePattern = try! NSRegularExpression(
        pattern: "\\b(" + alternation(englishForms.titles.keys) + ")\\.?(?=\\s+\\p{L})")
    private static let abbreviationPattern = WrittenForms.pattern(abbreviations: englishForms.abbreviations)
    private static let contractionPattern = try! NSRegularExpression(
        pattern: "\\b(" + alternation(englishForms.contractions.keys) + ")\\b")
    /// A parenthesized stage direction of up to four words, as opposed to
    /// spoken words that happen to be in parentheses.
    private static let direction = "\\(\\s*(?:" + alternation(englishForms.direction_words) + #")(?![\p{L}'])(?:[\s-]+[\p{L}']+){0,3}\s*\)"#
    private static let directionPattern = try! NSRegularExpression(pattern: direction, options: .caseInsensitive)
    /// A cue performed rather than read: a [cue], a <passage> tag or a direction.
    private static let cue = try! NSRegularExpression(pattern: #"\[[^\[\]]*\]|</?[A-Za-z][^<>]*>|"# + direction, options: .caseInsensitive)
    /// A recognizer's label for a sound: "(laughs)", "[BLANK_AUDIO]", "*sniff*".
    private static let annotation = try! NSRegularExpression(
        pattern: #"\(\s*[\p{L}_][\p{L}_' -]{0,39}\)|\[\s*[\p{L}_][\p{L}_' -]{0,39}\]|\*\s*[\p{L}_][\p{L}_' -]{0,39}\*"#)
    private static let cannot = try! NSRegularExpression(pattern: #"\bcannot\b"#)
    /// The apostrophe of a possessive is silent: neighbor's, neighbors, neighbors'.
    private static let possessive = try! NSRegularExpression(pattern: #"(?<=\p{L})'(?=s(?!\p{L}))|(?<=\p{L}s)'(?!\p{L})"#)
    /// Between two numbers with a space each side. A minus before a number is among the `WrittenForms`.
    private static let minus = try! NSRegularExpression(pattern: #"(?<=\d )[−-](?= \d)"#)
    /// "Salt & pepper" and "rock 'n' roll".
    private static let ampersand = try! NSRegularExpression(pattern: #"\s*&\s*|(?<=\p{L})[\s-]?['‘’]n['‘’][\s-]?(?=\p{L})|(?<=\p{L})[\s-](?:['‘’]n|n['‘’])[\s-](?=\p{L})|(?<=\brock)[\s-]n[\s-](?=roll)"#, options: .caseInsensitive)
    private static let unitSymbol = try! NSRegularExpression(pattern: "(" + alternation(englishForms.unit_symbols.keys) + ")")
    private static let unitAfterDigits = try! NSRegularExpression(
        pattern: #"(?<=[0-9])(?=(?:"# + alternation(englishForms.units.keys.filter { $0.count > 1 || $0 == "w" || $0 == "v" }) + #"|[ap]\.?m)(?!\p{L}))"#)
    private static let digitsAfterLetters = try! NSRegularExpression(pattern: #"(?<=\p{L})(?=[0-9])"#)
    private static let digits = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.])[−-]?(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)(?![\p{L}\p{N}]|\.[0-9])"#)
    private static let writtenNumber = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}_.:])(?:([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:([.:])([0-9]+))?|\.([0-9]+))('?s)?(?![\p{L}\p{N}_]|[.:][0-9]|,[0-9]{3}(?![0-9]))"#)
    /// A hyphen beside anything but two numbers, a form that is a number being one.
    private static let wordHyphen = try! NSRegularExpression(pattern: #"-(?![0-9\x{E000}-\x{EFFF}])|(?<![0-9\x{E000}-\x{EFFF}])-"#)
    private static let spellOutFormatters = Mutex<[String: NumberFormatter]>([:])

    static func spellOut(_ value: NSNumber, locale: Locale) -> String? {
        spellOutFormatters.withLock { cache in
            let formatter = cache[locale.identifier] ?? {
                let formatter = NumberFormatter()
                formatter.locale = locale
                formatter.numberStyle = .spellOut
                cache[locale.identifier] = formatter
                return formatter
            }()
            return formatter.string(from: value)
        }
    }

    static func replacing(_ regex: NSRegularExpression, in text: String, with replacement: (String) -> String?) -> String {
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range(at: match.numberOfRanges > 1 ? 1 : 0), in: text),
                  let whole = Range(match.range, in: result),
                  let spoken = replacement(String(text[range])) else { continue }
            result.replaceSubrange(whole, with: spoken)
        }
        return result
    }

    /// How one language's words are compared. English has its own number,
    /// contraction and spelling grammar; other languages get only rules that
    /// cannot change which words were said.
    struct LanguageRules {
        var english = false
        /// Marks a recognizer writes either way for the same sound: "si" and
        /// "sí", "a" and "à". Letters whose mark is a different sound are
        /// spelled out first: "schön" is "schoen", never "schon", and "año"
        /// is "anyo", never "ano".
        var foldsDiacritics = false
        var spelledOut: [String: String] = [:]
        /// Written without spaces, so each character is a token and the
        /// recognizer's word breaks don't matter.
        var characters = false
        /// One spelling for characters that are read the same: traditional
        /// and simplified Chinese, katakana and hiragana.
        var transform: (StringTransform, reverse: Bool)?

        init(_ locale: Locale) {
            switch locale.language.languageCode?.identifier ?? "" {
            case "en": english = true
            case "de": foldsDiacritics = true; spelledOut = ["ä": "ae", "ö": "oe", "ü": "ue"]
            case "es": foldsDiacritics = true; spelledOut = ["ñ": "ny"]
            case "fr", "it", "ca": foldsDiacritics = true
            case "zh", "yue": characters = true; transform = (StringTransform("Hant-Hans"), false)
            case "ja": characters = true; transform = (.hiraganaToKatakana, true)
            default: break
            }
        }
    }

    package static func tokens(_ text: String, locale: Locale, profile: RecognizerProfile, ordinals: Bool = false) -> [String] {
        let rules = LanguageRules(locale)
        guard rules.english else { return tokens(text, locale: locale, rules: rules, ordinals: ordinals) }
        let (text, readings) = WrittenForms.setApart(text, abbreviations: abbreviationPattern, meaning: englishForms.abbreviations, profile: profile)
        return englishTokens(text, locale: locale, profile: profile).map { token in
            guard let mark = token.first, let readings = readings[mark] else { return token }
            return WrittenForms.token(readings.map { englishTokens($0, locale: locale, profile: profile) })
        }
    }

    private static func folded(_ text: String, locale: Locale) -> String {
        text.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: "’", with: "'")
            .folding(options: [.caseInsensitive, .widthInsensitive], locale: locale)
    }

    private static func englishTokens(_ text: String, locale: Locale, profile: RecognizerProfile) -> [String] {
        var text = folded(replacing(titlePattern, in: text) { englishForms.titles[$0] }, locale: locale)
        func replaceAll(_ pattern: NSRegularExpression, with spoken: String) {
            text = pattern.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: spoken)
        }
        text = text.folding(options: .diacriticInsensitive, locale: locale)
        replaceAll(cannot, with: "can not")
        text = expandingOrdinals(text)
        text = replacing(contractionPattern, in: text) { englishForms.contractions[$0] }
        replaceAll(ampersand, with: " and ")
        replaceAll(possessive, with: "")
        replaceAll(minus, with: " minus ")
        replaceAll(digitsAfterLetters, with: " ")
        text = text.replacingOccurrences(of: "%", with: " percent ")
        text = replacing(unitSymbol, in: text) { englishForms.unit_symbols[$0].map { " \($0) " } }
        replaceAll(unitAfterDigits, with: " ")
        replaceAll(wordHyphen, with: " ")
        return EnglishNumbers.tokens(englishPieces(text, profile: profile), forms: englishForms, profile: profile)
    }

    private static func tokens(_ text: String, locale: Locale, rules: LanguageRules, ordinals: Bool) -> [String] {
        let language = locale.language.languageCode?.identifier ?? "und"
        var text = SpokenSpelling.unified(folded(text, locale: locale), language: language, ordinals: ordinals).replacingOccurrences(of: "'", with: " ")
        text = text.replacingOccurrences(of: "%", with: " percent_symbol ")
        // A number sits between characters with no space, so set it apart to read it.
        if rules.characters {
            text = text.replacingOccurrences(of: #"[0-9]+(?:\.[0-9]+)?"#, with: " $0 ", options: .regularExpression)
        }
        for match in digits.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text) else { continue }
            let numeric = String(text[range]).replacingOccurrences(of: "−", with: "-")
            let value: NSNumber
            if let integer = Int64(numeric) { value = NSNumber(value: integer) }
            else {
                guard numeric.filter(\.isNumber).count <= 18 else { continue }
                value = NSDecimalNumber(string: numeric, locale: Locale(identifier: "en_US_POSIX"))
            }
            guard value.doubleValue.isFinite, let spoken = spellOut(value, locale: locale) else { continue }
            // German number words come with soft hyphens, which would cut them up, and with the ß that folding writes as ss.
            text.replaceSubrange(range, with: folded(spoken.replacingOccurrences(of: "\u{AD}", with: ""), locale: locale).replacingOccurrences(of: "-", with: " "))
        }
        text = text.replacingOccurrences(of: "-", with: " ")
        for (letter, spelled) in rules.spelledOut { text = text.replacingOccurrences(of: letter, with: spelled) }
        if rules.foldsDiacritics { text = text.folding(options: .diacriticInsensitive, locale: locale) }
        if let (transform, reverse) = rules.transform { text = text.applyingTransform(transform, reverse: reverse) ?? text }
        func spoken(_ character: Character) -> Bool { character.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains) }
        if rules.characters { return text.filter(spoken).map(String.init) }
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(NLLanguage(rawValue: language))
        tokenizer.string = text
        var words: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = String(text[range])
            if word.contains(where: spoken) { words.append(word) }
            return true
        }
        // The tokenizer can skip words after a run of spaces, and a skipped word would go uncompared.
        guard words.joined().filter(spoken).count == text.filter(spoken).count else { return text.split { !spoken($0) }.map(String.init) }
        return words
    }

    private static func englishPieces(_ text: String, profile: RecognizerProfile) -> [(piece: EnglishNumbers.Piece, gap: EnglishNumbers.Gap)] {
        var numbers: [(range: Range<String.Index>, piece: EnglishNumbers.Piece)] = text.indices.filter { WrittenForms.isMark(text[$0]) }
            .map { ($0..<text.index(after: $0), .word(String(text[$0]))) }
        for match in writtenNumber.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func group(_ index: Int) -> String? { Range(match.range(at: index), in: text).map { String(text[$0]) } }
            guard let range = Range(match.range, in: text) else { continue }
            let currency = text[..<range.lowerBound].last.flatMap { englishForms.currency_symbols[String($0)] }
                ?? text[range.upperBound...].first.flatMap { englishForms.currency_symbols[String($0)] }
            guard let piece = EnglishNumbers.written(integer: group(1), separator: group(2) ?? group(4).map { _ in "." },
                                                     fraction: group(3) ?? group(4), decade: group(5) != nil,
                                                     currency: currency, profile: profile) else { continue }
            numbers.append((range, piece))
        }
        var found = numbers
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(.english)
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = text[range]
            if word.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains),
               !numbers.contains(where: { $0.range.overlaps(range) }) {
                found.append((range, .word(String(word))))
            }
            return true
        }
        found.sort { $0.range.lowerBound < $1.range.lowerBound }
        return found.indices.map { index in
            let between = index > 0 ? text[found[index - 1].range.upperBound..<found[index].range.lowerBound] : "."
            let gap: EnglishNumbers.Gap = between.allSatisfy(\.isWhitespace) ? .space
                : between.allSatisfy({ $0.isWhitespace || $0 == "," }) ? .comma
                : between == "-" || between == "–" ? .hyphen : .other
            return (found[index].piece, gap)
        }
    }

    package static func isNumber(_ token: String) -> Bool { EnglishNumbers.isNumber(token) }

    /// The tokens the line speaks, without its markup or stage directions.
    package static func expectedTokens(_ line: String, locale: Locale, ordinals: Bool = false) -> [String] {
        let spoken = DirectorsNote.spokenWords(line)
        let ns = spoken as NSString
        return tokens(directionPattern.stringByReplacingMatches(in: spoken, range: NSRange(location: 0, length: ns.length), withTemplate: " "),
                      locale: locale, profile: .script, ordinals: ordinals)
    }

    /// With `anyNumber` the transcript needs a number wherever the line has one, but may have another.
    package static func matches(line: String, transcript: String, locale: Locale, profile: RecognizerProfile,
                                uncertainSpans: [String] = [], anyNumber: Bool = false) -> Bool {
        let digits = anyNumber ? withoutDigits : { $0 }
        let expected = digits(expectedTokens(line, locale: locale))
        let heard = digits(recognizedTokens(transcript, line: line, locale: locale, profile: profile))
        let reactions = hasCue(line)
        let english = LanguageRules(locale).english
        for span in uncertainSpans {
            let words = digits(recognizedTokens(span, line: line, locale: locale, profile: profile)).filter { $0 != "#" }
            let insertedReaction = reactions && words.allSatisfy(nonverbal)
                && words.allSatisfy { !expected.contains($0) }
            if !words.isEmpty && !insertedReaction { return false }
        }
        if match(expected: expected, heard: heard, reactions: reactions, english: english) != nil { return true }
        let language = locale.language.languageCode?.identifier ?? "und"
        if language == "de" {
            return match(expected: expectedTokens(line, locale: locale, ordinals: true),
                         heard: recognizedTokens(transcript, line: line, locale: locale, profile: profile, ordinals: true), reactions: reactions, english: false) != nil
        }
        guard !expected.isEmpty, let said = SpokenSpelling.reading(expected.joined(), language: language) else { return false }
        return said == SpokenSpelling.reading(heard.joined(), language: language)
    }

    /// The tokens with one `#` for each run of numbers and currencies, such as the
    /// "1000, 250.50 pounds" or "$1,450.50.50" that Apple can write for a price.
    private static func withoutDigits(_ tokens: [String]) -> [String] {
        tokens.reduce(into: []) { result, token in
            if let readings = WrittenForms.readings(of: token) { result.append(WrittenForms.token(readings.map(withoutDigits))) }
            else if !token.contains(where: \.isNumber), !EnglishNumbers.isCurrency(token) { result.append(token) }
            else if result.suffix(2) == ["#", "and"] { result.removeLast() }
            else if result.last != "#" { result.append("#") }
        }
    }

    package static func recognizedTokens(_ transcript: String, line: String, locale: Locale, profile: RecognizerProfile, ordinals: Bool = false) -> [String] {
        var text = removingAnnotations(transcript, line: line, locale: locale)
        // Apple writes "minus fifty dollars" as "- $50". In a line without a minus that dash is a pause.
        if profile == .apple, signed.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil {
            text = replacing(detachedSign, in: text) { _ in "-" }
        }
        return tokens(text, locale: locale, profile: profile, ordinals: ordinals)
    }

    private static let signed = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.])[−-][$£€]?[0-9]|\b(?:minus|negative)\b"#, options: .caseInsensitive)
    private static let detachedSign = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.])[−-]\s(?=[$£€][0-9])"#)

    private static let ordinalNumber = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}_.+−-])([1-9][0-9]{0,3})(st|nd|rd|th)(?![\p{L}\p{N}_]|\.[0-9])"#)

    /// "fourth" for 4 and "twenty first" for 21.
    static func ordinal(_ value: Int) -> String? {
        guard var words = spellOut(NSNumber(value: value), locale: Locale(identifier: "en_US"))?.replacingOccurrences(of: "-", with: " ")
            .split(separator: " ").map(String.init), let last = words.last else { return nil }
        let irregular = ["one": "first", "two": "second", "three": "third", "five": "fifth",
                         "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
        words[words.count - 1] = irregular[last] ?? (last.hasSuffix("y") ? String(last.dropLast()) + "ieth" : last + "th")
        return words.joined(separator: " ")
    }

    private static func expandingOrdinals(_ source: String) -> String {
        var text = source
        for match in ordinalNumber.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            let ns = text as NSString
            guard let value = Int(ns.substring(with: match.range(at: 1))) else { continue }
            let suffix = (11...13).contains(value % 100) ? "th" : [1: "st", 2: "nd", 3: "rd"][value % 10] ?? "th"
            guard ns.substring(with: match.range(at: 2)) == suffix, let spoken = ordinal(value),
                  let range = Range(match.range, in: text) else { continue }
            let prefix = text[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !["+", "-", "−"].contains(prefix.last.map(String.init) ?? "") else { continue }
            text.replaceSubrange(range, with: spoken)
        }
        return text
    }

    package static func unambiguousHeardOrdinal(line: String, transcript: String, expectedOrdinal: Int, locale: Locale,
                                                profile: RecognizerProfile) -> Int? {
        let expected = expectedTokens(line, locale: locale)
        let reactions = hasCue(line)
        guard expected.indices.contains(expectedOrdinal),
              !(reactions && nonverbal(expected[expectedOrdinal])),
              let ordinals = match(expected: expected, heard: recognizedTokens(transcript, line: line, locale: locale, profile: profile),
                                   reactions: reactions, english: LanguageRules(locale).english) else { return nil }
        return ordinals[expectedOrdinal]
    }

    /// A cued line may hold sounds the script does not spell out.
    private static func hasCue(_ line: String) -> Bool {
        cue.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil
    }

    /// Returns, for each expected token, the ordinal of the heard token that
    /// matched it. Spacing may differ inside a compound: "web site" == "website",
    /// punctuation inside a run of digits: "three two one" == "3, 2, 1", and
    /// and in English a final s before a word that starts with s: "beams
    /// sweep" == "beam sweep". A currency only a symbol implies may be absent
    /// from the other side, but never replaced by a different currency.
    private static func match(expected: [String], heard: [String], reactions: Bool, english: Bool) -> [Int]? {
        var failed: Set<[ArraySlice<String>]> = []
        return match(expected: expected, heard: heard, reactions: reactions, english: english, failed: &failed)
    }

    /// `failed` holds the rests of both sides that were compared in vain. A line with seven fractions meets the same rests thousands of times.
    private static func match(expected: [String], heard: [String], reactions: Bool, english: Bool, failed: inout Set<[ArraySlice<String>]>) -> [Int]? {
        func joinable(_ tokens: [String], _ index: Int) -> Bool {
            index + 1 < tokens.count && !isNumber(tokens[index]) && !isNumber(tokens[index + 1])
        }
        func optional(_ tokens: [String], _ index: Int, against other: String?) -> Bool {
            index < tokens.count && EnglishNumbers.isImpliedCurrency(tokens[index]) && !(other.map(EnglishNumbers.isCurrency) ?? false)
        }
        /// A final s runs into a word that starts with s as one long s, so
        /// "beam sweep" and "beams sweep" sound alike and a recognizer writes
        /// either. Words of three letters or more: "a" is not "as".
        func sharesS(_ word: String, _ other: String, before following: String?, _ otherFollowing: String?) -> Bool {
            guard let following, following == otherFollowing, following.hasPrefix("s"), !isNumber(following) else { return false }
            let (short, long) = word.count < other.count ? (word, other) : (other, word)
            return short.count >= 3 && long == short + "s" && !isNumber(short)
        }
        var next = 0, ordinal = 0
        var ordinals: [Int] = []
        while ordinal < heard.count {
            let word = heard[ordinal]
            // A written form matches when one of its readings does, and the rest of the line after it.
            if next < expected.count, let readings = WrittenForms.readings(of: expected[next]) {
                let rests = [expected[next...], heard[ordinal...]]
                guard !failed.contains(rests) else { return nil }
                for reading in readings {
                    if let rest = match(expected: reading + expected[(next + 1)...], heard: Array(heard[ordinal...]), reactions: reactions, english: english, failed: &failed) {
                        return ordinals + [ordinal + rest[0]] + rest[reading.count...].map { ordinal + $0 }
                    }
                }
                failed.insert(rests)
                return nil
            }
            if let readings = WrittenForms.readings(of: word) {
                let rests = [expected[next...], heard[ordinal...]]
                guard !failed.contains(rests) else { return nil }
                for reading in readings {
                    if let rest = match(expected: Array(expected[next...]), heard: reading + heard[(ordinal + 1)...], reactions: reactions, english: english, failed: &failed) {
                        return ordinals + rest.map { ordinal + max(0, $0 - reading.count + 1) }
                    }
                }
                failed.insert(rests)
                return nil
            }
            if next < expected.count, EnglishNumbers.same(word, expected[next]) {
                ordinals.append(ordinal); next += 1; ordinal += 1
            } else if english, next < expected.count, sharesS(word, expected[next], before: ordinal + 1 < heard.count ? heard[ordinal + 1] : nil,
                                                      next + 1 < expected.count ? expected[next + 1] : nil) {
                ordinals.append(ordinal); next += 1; ordinal += 1
            } else if next < expected.count, joinable(expected, next), word == expected[next] + expected[next + 1] {
                ordinals += [ordinal, ordinal]; next += 2; ordinal += 1
            } else if next < expected.count, joinable(heard, ordinal), word + heard[ordinal + 1] == expected[next] {
                ordinals.append(ordinal); next += 1; ordinal += 2
            } else if next < expected.count, let count = EnglishNumbers.run(word, spelledBy: expected[next...]) {
                ordinals += Array(repeating: ordinal, count: count); next += count; ordinal += 1
            } else if next < expected.count, let count = EnglishNumbers.run(expected[next], spelledBy: heard[ordinal...]) {
                ordinals.append(ordinal); next += 1; ordinal += count
            } else if optional(expected, next, against: word) {
                ordinals.append(ordinal); next += 1
            } else if optional(heard, ordinal, against: next < expected.count ? expected[next] : nil) {
                ordinal += 1
            } else if reactions && nonverbal(word) {
                ordinal += 1
            } else {
                return nil
            }
        }
        while optional(expected, next, against: nil) {
            ordinals.append(ordinal); next += 1
        }
        return !expected.isEmpty && next == expected.count ? ordinals : nil
    }

    /// On a cued line, drops each sound label that holds none of the script's
    /// words; a label never stands in for a word the line needs.
    private static func removingAnnotations(_ transcript: String, line: String, locale: Locale) -> String {
        let labels = annotation.matches(in: transcript, range: NSRange(transcript.startIndex..., in: transcript))
        guard !labels.isEmpty, hasCue(line) else { return transcript }
        let script = Set(WrittenForms.asWritten(expectedTokens(line, locale: locale)))
        var text = transcript
        for label in labels.reversed() {
            guard let range = Range(label.range, in: text), script.isDisjoint(with: tokens(String(text[range]), locale: locale, profile: .script)) else { continue }
            text.replaceSubrange(range, with: " ")
        }
        return text
    }

    private static func nonverbal(_ word: String) -> Bool {
        englishForms.reaction_words.contains(word)
            || word.range(of: englishForms.reaction_pattern, options: .regularExpression) != nil
    }
}
