// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// English numbers as the set of readings they can have. One number becomes one
/// token, `#` followed by its readings joined with `|`, so token ordinals stay
/// one per spoken unit and two numbers match when their readings intersect.
/// Each reading starts with its `Kind`, so a digit-by-digit "three two one"
/// and a cardinal "three hundred twenty one" never match each other, while a
/// written "321" carries both. A currency becomes its own token after the
/// number: `¤dollar` when spoken, `¤?dollar` when only a symbol implies it,
/// and `¤?dollar|cent` when Apple's symbol may stand for either.
enum EnglishNumbers {
    enum Kind: Character {
        /// Digit by digit, leading zeros kept: "double oh seven" is 007.
        case digits = "d"
        /// "three hundred twenty one", "twelve hundred", "two point five million".
        case cardinal = "c"
        /// Two groups, the second always two digits: "seven forty seven" is 7.47,
        /// "nine thirty" is 9.30, "nineteen oh five" is 19.05.
        case paired = "t"
        /// "two point five" is 2.5.
        case decimal = "f"
        /// "nineties" is 90s.
        case decade = "s"
        /// An amount with its currency word inside: "four dollars ninety nine"
        /// is 4.99.
        case money = "m"
        /// Groups said one after another: "7 11 13" read "seven eleven
        /// thirteen" is 7.11.13.
        case groups = "g"

        func reading(_ value: some StringProtocol) -> Reading { Reading(kind: self, value: String(value)) }
    }

    struct Reading: Hashable {
        var kind: Kind
        var value: String
        var text: String { String(kind.rawValue) + value }
    }

    enum Piece {
        case word(String)
        case written(Set<Reading>, currency: String?)
    }

    /// What separates a piece from the one before it. A hyphen is only ever
    /// between two written numbers.
    enum Gap { case space, comma, hyphen, other }

    private static let units: [String: Int] = Dictionary(uniqueKeysWithValues: zip(
        ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve",
         "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"], 0...))
    private static let tens: [String: Int] = Dictionary(uniqueKeysWithValues: zip(
        ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"], stride(from: 20, through: 90, by: 10)))
    private static let decades: [String: String] = Dictionary(uniqueKeysWithValues: tens.keys.map {
        (String($0.dropLast()) + "ies", $0)
    })
    /// A decade word ends a run: "nineteen nineties", "sixteen hundreds".
    private static let decadeWords = decades.merging(["hundreds": "hundred"]) { $1 }
    private static let largeScales = ["thousand": 1_000, "million": 1_000_000, "billion": 1_000_000_000,
                                      "trillion": 1_000_000_000_000]
    private static let scales = largeScales.merging(["hundred": 100]) { $1 }
    /// Whether a transcript's word is "hundred", "million." or another scale.
    static func isScale(_ word: String) -> Bool { scales[word.lowercased().filter(\.isLetter)] != nil }

    static func token(_ readings: Set<Reading>) -> String { "#" + readings.map(\.text).sorted().joined(separator: "|") }

    static func isNumber(_ token: String) -> Bool { token.hasPrefix("#") }

    private static func currency(_ token: String) -> Substring? {
        token.hasPrefix("¤") ? token.dropFirst().drop { $0 == "?" } : nil
    }

    static func isCurrency(_ token: String) -> Bool { token.hasPrefix("¤") }

    /// A currency symbol that the speaker may or may not have read aloud.
    static func isImpliedCurrency(_ token: String) -> Bool { token.hasPrefix("¤?") }

    /// A hyphen between two numbers that stay apart, which reads as any of
    /// its alternatives: "~through|thru|to".
    private static func alternatives(_ token: String) -> [Substring]? {
        token.hasPrefix("~") ? token.dropFirst().split(separator: "|") : nil
    }

    static func same(_ left: String, _ right: String) -> Bool {
        guard left != right else { return true }
        if let words = alternatives(left) { return words.contains(Substring(right)) }
        if let words = alternatives(right) { return words.contains(Substring(left)) }
        if isNumber(left), isNumber(right) {
            return !Set(left.dropFirst().split(separator: "|")).isDisjoint(with: right.dropFirst().split(separator: "|"))
        }
        guard let first = currency(left), let second = currency(right) else { return false }
        return !Set(first.split(separator: "|")).isDisjoint(with: second.split(separator: "|"))
    }

    /// How many of `tokens` together say `run`, whatever the punctuation
    /// between them: digit by digit, "three two one" is "3. 2. 1.", and group
    /// by group, "nine eleven" is "9/11".
    static func run(_ run: String, spelledBy tokens: ArraySlice<String>) -> Int? {
        digitRun(run, spelledBy: tokens) ?? groupRun(run, spelledBy: tokens)
    }

    /// A number with a reading other than its digits, such as 321 or "fifty
    /// six", never splits digit by digit. The word a range hyphen stands for
    /// may go unsaid, so "two one" is "2-1".
    private static func digitRun(_ run: String, spelledBy tokens: ArraySlice<String>) -> Int? {
        let whole = readings(of: run)
        guard isNumber(run), whole.allSatisfy({ $0.kind == .digits || $0.kind == .groups }) else { return nil }
        func length(_ rest: Substring, from index: Int) -> Int? {
            guard !rest.isEmpty else { return index - tokens.startIndex }
            guard index < tokens.endIndex else { return nil }
            if index > tokens.startIndex, alternatives(tokens[index]) != nil { return length(rest, from: index + 1) }
            guard isNumber(tokens[index]) else { return nil }
            for part in readings(of: tokens[index]) where part.kind == .digits && rest.hasPrefix(part.value) {
                if let count = length(rest.dropFirst(part.value.count), from: index + 1) { return count }
            }
            return nil
        }
        return values(Set(whole), .digits).lazy.compactMap { length(Substring($0), from: tokens.startIndex) }.first { $0 > 1 }
    }

    /// Each group is one token's whole number: "seven forty seven" may be
    /// "7, 47" but never "74, 7".
    private static func groupRun(_ run: String, spelledBy tokens: ArraySlice<String>) -> Int? {
        func groups(_ reading: Reading) -> [Substring] {
            switch reading.kind {
            case .groups, .paired: reading.value.split(separator: ".")
            case .cardinal, .digits: [Substring(reading.value)]
            default: []
            }
        }
        func length(_ rest: ArraySlice<Substring>, from index: Int) -> Int? {
            guard !rest.isEmpty else { return index - tokens.startIndex }
            guard index < tokens.endIndex, isNumber(tokens[index]) else { return nil }
            for part in readings(of: tokens[index]).map(groups) where !part.isEmpty && rest.starts(with: part) {
                if let count = length(rest.dropFirst(part.count), from: index + 1) { return count }
            }
            return nil
        }
        guard isNumber(run) else { return nil }
        return readings(of: run).lazy.filter { $0.kind == .groups || $0.kind == .paired }
            .compactMap { length(groups($0)[...], from: tokens.startIndex) }.first { $0 > 1 }
    }

    private static func readings(of token: String) -> [Reading] {
        token.dropFirst().split(separator: "|").compactMap { reading in
            Kind(rawValue: reading.first!).map { $0.reading(reading.dropFirst()) }
        }
    }

    /// A written group. `integer` may hold thousands commas; `separator` is
    /// "." or ":"; `decade` marks a trailing "s" or "'s"; `currency` is the
    /// currency a symbol beside it names.
    static func written(integer: String?, separator: String?, fraction: String?, decade: Bool, currency: String?,
                        profile: WordCoverage.RecognizerProfile) -> Piece? {
        let digits = (integer ?? "0").replacingOccurrences(of: ",", with: "")
        let significant = digits.drop { $0 == "0" }
        let trimmed = significant.isEmpty ? "0" : String(significant)
        if decade {
            guard separator == nil, let readings = decadeReadings(digits, inScript: profile == .script) else { return nil }
            return .written(readings, currency: currency)
        }
        guard let separator, let fraction else {
            guard digits == trimmed else {
                var readings: Set = [Kind.digits.reading(digits)]
                // "Oh five forty-eight" is written 0548 as well as 05:48.
                if digits.count == 4, trimmed.count == 3, Int(digits.suffix(2))! < 60 {
                    readings.insert(Kind.paired.reading(trimmed.prefix(1) + "." + digits.suffix(2)))
                }
                return .written(readings, currency: currency)
            }
            // Apple writes "seventy five cents" as $75.
            let currency = profile == .apple && currency == "dollar" && digits.count <= 2 ? "dollar|cent" : currency
            var readings: Set = [Kind.digits.reading(digits), Kind.cardinal.reading(digits)]
            // The exact recognizer writes "one thirty" as 1.30, so its 130 may be
            // "one hundred thirty"; a first pair that is no clock hour is a year.
            if (3...4).contains(digits.count), profile != .exact || Int(digits.dropLast(2))! > 12 {
                readings.insert(Kind.paired.reading(digits.dropLast(2) + "." + digits.suffix(2)))
            }
            return .written(readings, currency: currency)
        }
        // "Oh five forty-eight" is written 05:48 as well as 05.48.
        let hours: Set = digits.count == 2 && digits.hasPrefix("0") ? [Kind.digits.reading(digits + fraction)] : []
        if separator == ":" {
            guard fraction.count == 2 else { return nil }
            return .written(hours.union([Kind.paired.reading(trimmed + "." + fraction)]), currency: currency)
        }
        let shortened = String(fraction.reversed().drop { $0 == "0" }.reversed())
        var readings: Set = [Kind.decimal.reading(trimmed + "." + fraction),
                             shortened.isEmpty ? Kind.cardinal.reading(trimmed) : Kind.decimal.reading(trimmed + "." + shortened)]
        guard fraction.count == 2 else { return .written(readings, currency: currency) }
        readings.formUnion(hours.union([Kind.paired.reading(trimmed + "." + fraction), Kind.money.reading(trimmed + "." + fraction)]))
        if trimmed == "0", let currency, currency != "cent" {
            readings.insert(Kind.cardinal.reading(String(Int(fraction)!)))
            return .written(readings, currency: "cent")
        }
        return .written(readings, currency: currency)
    }

    /// A script's "1990s" may be read "nineties", but "1600s" never "hundreds"
    /// alone. A spoken century, or one a recognizer wrote, was heard, so it
    /// keeps only its full reading.
    private static func decadeReadings(_ digits: String, inScript: Bool) -> Set<Reading>? {
        guard [2, 4].contains(digits.count), digits.hasSuffix("0") else { return nil }
        let short = Kind.decade.reading(digits.suffix(2) + "s")
        guard digits.count == 4 else { return [short] }
        let full = Kind.decade.reading(digits + "s")
        return inScript && !digits.hasSuffix("00") ? [full, short] : [full]
    }

    /// Groups number words and written numbers into number tokens, turns a
    /// currency symbol or a currency word after a number into a currency token,
    /// names a unit after a number, and applies the spellings to the other words.
    static func tokens(_ pieces: [(piece: Piece, gap: Gap)], forms: WordCoverage.EnglishForms,
                       profile: WordCoverage.RecognizerProfile) -> [String] {
        func word(_ index: Int) -> String? {
            guard index < pieces.count, case .word(let word) = pieces[index].piece else { return nil }
            return word
        }
        func joinedWord(_ index: Int) -> String? { index < pieces.count && pieces[index].gap == .space ? word(index) : nil }
        func isDigit(_ word: String?) -> Bool { word == "oh" || word.flatMap { units[$0] }.map { $0 < 10 } == true }
        func startsRun(_ index: Int) -> Bool {
            guard let word = word(index) else { return false }
            if units[word] != nil || tens[word] != nil || decades[word] != nil { return true }
            switch word {
            case "a": return joinedWord(index + 1).map { scales[$0] != nil || forms.currency_words[$0] != nil } == true
            case "oh":
                var digit = index + 1
                while joinedWord(digit) == "oh" { digit += 1 }
                guard isDigit(joinedWord(digit)) else { return false }
                // "At oh five forty-eight" is a time, "Oh five hundred came" starts with a sigh.
                let isTime = index > 0 && pieces[index].gap == .space && joinedWord(digit + 1).map { tens[$0] != nil || units[$0] != nil || $0 == "hundred" } == true
                return digit > index + 1 || isDigit(joinedWord(digit + 1)) || isTime
            case "double", "triple", "point": return isDigit(joinedWord(index + 1))
            case "hundred", "thousand": return true
            default: return false
            }
        }
        func runEnd(from start: Int) -> Int {
            guard startsRun(start) else { return start }
            var end = start + 1, hasPoint = word(start) == "point"
            while let next = joinedWord(end), let previous = word(end - 1), decadeWords[previous] == nil {
                let continues: Bool
                switch next {
                case "double", "triple": continues = isDigit(joinedWord(end + 1))
                case "point": continues = !hasPoint && isDigit(joinedWord(end + 1)); hasPoint = true
                case "and": continues = scales[previous] != nil && joinedWord(end + 1).map { units[$0] != nil || tens[$0] != nil } == true
                default: continues = units[next] != nil || tens[next] != nil || decadeWords[next] != nil || scales[next] != nil || next == "oh"
                }
                guard continues else { break }
                end += 1
            }
            return end
        }

        var parts: [(part: Part, gap: Gap)] = []
        var index = 0
        while index < pieces.count {
            let gap = pieces[index].gap
            if case .written(var readings, let currency) = pieces[index].piece {
                let scale = joinedWord(index + 1).flatMap { scales[$0] }
                if profile == .apple, let scale, scale >= 1000 { readings.formUnion(pointInserted(readings)) }
                let scaled = scale.map { multiplied(readings, by: $0) } ?? []
                parts.append((.number(scaled.isEmpty ? readings : scaled, currency: currency), gap))
                index += scaled.isEmpty ? 1 : 2
                continue
            }
            let end = runEnd(from: index)
            if end > index {
                parts += numbers((index..<end).compactMap(word)).enumerated().map { ($1, $0 == 0 ? gap : .other) }
                index = end
            } else {
                parts.append((.word(word(index)!), gap)); index += 1
            }
        }

        func isUnit(_ index: Int) -> Bool {
            guard index < parts.count, case .word(let word) = parts[index].part else { return false }
            return forms.units[word] != nil
        }
        var merged: [Part] = []
        for (index, (part, gap)) in parts.enumerated() {
            if case .number(let right, nil) = part, case .number(let left, nil)? = merged.last,
               let both = joined(left, right, across: gap) {
                merged[merged.count - 1] = .number(both, currency: nil)
            } else if profile == .apple, gap == .space, !isUnit(index + 1), case .number(let right, nil) = part, case .number(let left, let currency?)? = merged.last,
                      case let amounts = amounts(left, cents: right), !amounts.isEmpty {
                // Apple writes "eight pounds ninety-five" as "£8 95", and "7 lbs 6 oz" as "£7 6 ounces".
                merged[merged.count - 1] = .number(amounts, currency: currency)
            } else {
                if gap == .hyphen { merged.append(.word("~" + forms.range_words.joined(separator: "|"))) }
                merged.append(part)
            }
        }

        let amounts = foldingAmounts(merged, forms: forms)
        var result: [String] = []
        for (offset, part) in amounts.enumerated() {
            switch part {
            case .number(let readings, let currency):
                result.append(token(readings))
                if let currency { result.append("¤?" + currency) }
            case .word(let word):
                let afterNumber = offset > 0 && isNumber(amounts[offset - 1])
                let spelled = forms.spellings[word] ?? forms.homophones[word] ?? word
                let spoken = afterNumber ? forms.units[spelled] ?? spelled : spelled
                if afterNumber, let currency = forms.currency_words[spoken] {
                    if result.last.map(isImpliedCurrency) == true { result.removeLast() }
                    result.append("¤" + currency)
                } else {
                    result += spoken.split(separator: " ").map(String.init)
                }
            }
        }
        return result
    }

    private enum Part { case word(String), number(Set<Reading>, currency: String?) }

    private static func isNumber(_ part: Part) -> Bool {
        switch part {
        case .number: true
        case .word(let word): word.first.map(WrittenForms.numberMarks.contains) == true
        }
    }

    /// "four dollars and ninety nine cents" becomes one amount followed by its currency, the
    /// same token as a written "$4.99", and so do "$4 and 99 cents" and Apple's "$4 and ¢99".
    /// "Seven pounds six ounces" is no amount.
    private static func foldingAmounts(_ parts: [Part], forms: WordCoverage.EnglishForms) -> [Part] {
        let currencyWords = forms.currency_words
        func word(_ index: Int) -> String? {
            guard index < parts.count, case .word(let word) = parts[index] else { return nil }
            return word
        }
        func isCent(_ index: Int) -> Bool { word(index).flatMap { currencyWords[$0] } == "cent" }
        /// "99 cents" or "¢99" at `index`, and the index after it.
        func cents(_ index: Int) -> (readings: Set<Reading>, end: Int)? {
            guard index < parts.count, case .number(let readings, let symbol) = parts[index] else { return nil }
            if symbol == "cent" { return (readings, index + 1) }
            return symbol == nil && isCent(index + 1) ? (readings, index + 2) : nil
        }
        /// The "ninety nine" of "four dollars ninety nine", unless a unit follows it.
        func bareCents(_ index: Int) -> (readings: Set<Reading>, end: Int)? {
            guard index < parts.count, case .number(let readings, nil) = parts[index], word(index + 1).flatMap({ forms.units[$0] }) == nil else { return nil }
            return (readings, index + 1)
        }
        var folded: [Part] = []
        var index = 0
        while index < parts.count {
            if case .number(let whole, let symbol?) = parts[index], symbol != "cent" {
                let minor = word(index + 1) == "and" ? index + 2 : index + 1
                if let cents = cents(minor), case let amounts = amounts(whole, cents: cents.readings), !amounts.isEmpty {
                    folded.append(.number(amounts, currency: symbol)); index = cents.end
                    continue
                }
                // Apple's "£8 95 pence" is £8.95 by now.
                if isCent(index + 1), whole.contains(where: { $0.kind == .money }) {
                    folded.append(parts[index]); index += 2
                    continue
                }
            }
            let minor = word(index + 2) == "and" ? index + 3 : index + 2
            guard case .number(let whole, nil) = parts[index], let major = word(index + 1),
                  let currency = currencyWords[major], currency != "cent", let cents = cents(minor) ?? bareCents(minor),
                  case let amounts = amounts(whole, cents: cents.readings), !amounts.isEmpty else {
                folded.append(parts[index]); index += 1
                continue
            }
            folded += [.number(amounts, currency: nil), .word(major)]
            index = cents.end
        }
        return folded
    }

    /// Every whole amount with every number of cents from 1 to 99.
    private static func amounts(_ whole: Set<Reading>, cents: Set<Reading>) -> Set<Reading> {
        let cents = values(cents, .cardinal).compactMap(Int.init).filter { (1...99).contains($0) }.map { String(format: "%02d", $0) }
        return Set(values(whole, .cardinal).filter { Int($0) != nil }.flatMap { whole in cents.map { Kind.money.reading(whole + "." + $0) } })
    }

    private static func values(_ readings: Set<Reading>, _ kind: Kind) -> [String] {
        readings.filter { $0.kind == kind }.map(\.value).sorted()
    }

    /// One identifier from two digit groups, as in a phone number. Groups
    /// separated by a space join when both can be read digit by digit; across a
    /// comma only spoken digit runs join, so "three, two, one" stays three numbers.
    /// Across a hyphen only an identifier joins, 555-0142 or 1-800; a score or
    /// range such as 21-17 stays two numbers and the hyphen reads "to".
    private static func joined(_ left: Set<Reading>, _ right: Set<Reading>, across gap: Gap) -> Set<Reading>? {
        func onlyDigits(_ readings: Set<Reading>) -> Bool { readings.allSatisfy { $0.kind == .digits } }
        let lefts = values(left, .digits), rights = values(right, .digits)
        guard !lefts.isEmpty, !rights.isEmpty else { return nil }
        switch gap {
        case .space: break
        case .comma: guard onlyDigits(left), onlyDigits(right) else { return nil }
        case .hyphen: guard onlyDigits(right) || (lefts + rights).contains(where: { $0.count >= 3 }) else { return nil }
        case .other: return nil
        }
        var readings = Set<Reading>()
        if gap == .space {
            let groups = values(left, .groups).isEmpty ? lefts : values(left, .groups)
            for first in groups { for second in rights { readings.insert(Kind.groups.reading(first + "." + second)) } }
        }
        for first in lefts {
            for second in rights {
                readings.insert(Kind.digits.reading(first + second))
                if gap == .space, second.count == 2, first.count <= 2, !first.hasPrefix("0") {
                    readings.insert(Kind.paired.reading(first + "." + second))
                }
            }
        }
        return readings
    }

    /// Apple writes "two point five million" as "25 million": the same digits
    /// with one point dropped.
    private static func pointInserted(_ readings: Set<Reading>) -> Set<Reading> {
        Set(values(readings, .cardinal).flatMap { digits in
            (1..<digits.count).map { Kind.decimal.reading(digits.prefix($0) + "." + digits.dropFirst($0)) }
                .filter { !$0.value.hasSuffix("0") }
        })
    }

    private static func multiplied(_ readings: Set<Reading>, by scale: Int) -> Set<Reading> {
        Set((values(readings, .cardinal) + values(readings, .decimal)).compactMap { value in
            Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")).map {
                Kind.cardinal.reading(NSDecimalNumber(decimal: $0 * Decimal(scale)).stringValue)
            }
        })
    }

    /// A run of number words with no single reading, such as "twenty four
    /// seven", is several numbers, each the longest start that has one. A
    /// bare "hundred" is 100 only on its own.
    private static func numbers(_ run: [String]) -> [Part] {
        if run == ["hundred"] || run == ["thousand"] { return [.number([Kind.cardinal.reading(String(scales[run[0]]!))], currency: nil)] }
        var parts: [Part] = []
        var rest = run[...]
        while !rest.isEmpty {
            let found = (1...rest.count).reversed().lazy.map { rest.prefix($0) }
                .map { (count: $0.count, readings: readings(Array($0))) }.first { !$0.readings.isEmpty }
            guard let found else { parts.append(.word(rest.removeFirst())); continue }
            parts.append(.number(found.readings, currency: nil))
            rest = rest.dropFirst(found.count)
        }
        return parts
    }

    private static func readings(_ run: [String]) -> Set<Reading> {
        guard let last = run.last else { return [] }
        if run == ["a"] { return [Kind.cardinal.reading("1")] }
        if let tensWord = decadeWords[last] {
            let spoken = readings(Array(run.dropLast()) + [tensWord])
            let years = values(spoken, .cardinal) + values(spoken, .paired).map { $0.replacingOccurrences(of: ".", with: "") }
            return Set(years.compactMap { decadeReadings($0, inScript: false) }.joined())
        }
        if run.first == "oh", digitSequence(run) == nil {
            // "Oh five forty-eight" and "oh nine hundred", which a recognizer writes 0548 and 0900.
            let time = readings(Array(run.dropFirst()))
            let hours = values(time, .paired).map { $0.replacingOccurrences(of: ".", with: "") } + values(time, .cardinal).filter { $0.hasSuffix("00") }
            return Set(hours.filter { $0.count == 3 }.map { Kind.digits.reading("0" + $0) })
        }
        if let point = run.firstIndex(of: "point") {
            var fraction = run[(point + 1)...], scale: Int?
            if let last = fraction.last, let large = largeScales[last] { scale = large; fraction = fraction.dropLast() }
            guard let whole = point == 0 ? 0 : cardinal(run[..<point]), !fraction.isEmpty,
                  fraction.allSatisfy({ $0 == "oh" || units[$0].map { $0 < 10 } == true }) else { return [] }
            let decimal = Kind.decimal.reading("\(whole)." + fraction.map { $0 == "oh" ? "0" : String(units[$0]!) }.joined())
            return scale.map { multiplied([decimal], by: $0) } ?? [decimal]
        }
        var readings = Set<Reading>()
        if let value = cardinal(run[...]) { readings.insert(Kind.cardinal.reading(String(value))) }
        if let digits = digitSequence(run) { readings.insert(Kind.digits.reading(digits)) }
        for split in 1..<min(3, run.count) {
            guard let first = small(run[..<split]) else { continue }
            let rest = run[split...]
            if let second = small(rest), second >= 10 {
                readings.insert(Kind.paired.reading("\(first).\(second)"))
            } else if rest.count == 2, rest.first == "oh", let digit = units[rest.last!], digit < 10 {
                readings.insert(Kind.paired.reading("\(first).0\(digit)"))
            }
        }
        if run.count > 1, let scale = largeScales[last] {
            readings.formUnion(multiplied(self.readings(Array(run.dropLast())), by: scale))
        }
        return readings
    }

    /// 0-99 from one or two words: "seven", "nineteen", "forty", "forty seven".
    private static func small(_ words: ArraySlice<String>) -> Int? {
        if words.count == 1 { return units[words.first!] ?? tens[words.first!] }
        guard words.count == 2, let ten = tens[words.first!], let unit = units[words.last!], (1...9).contains(unit) else { return nil }
        return ten + unit
    }

    /// Digit by digit: "five five five oh one", "double oh seven".
    private static func digitSequence(_ run: [String]) -> String? {
        var digits = "", repeats = 1
        for word in run {
            switch word {
            case "double": repeats = 2
            case "triple": repeats = 3
            case "oh": digits += String(repeating: "0", count: repeats); repeats = 1
            default:
                guard let digit = units[word], digit < 10 else { return nil }
                digits += String(repeating: String(digit), count: repeats); repeats = 1
            }
        }
        return repeats == 1 && !digits.isEmpty ? digits : nil
    }

    /// The standard cardinal, or nil when the words are not one well-formed
    /// number: "two thousand twenty six", "twelve hundred", "a hundred and five".
    private static func cardinal(_ words: ArraySlice<String>) -> Int? {
        var total = 0, index = words.startIndex, previousScale = Int.max
        func belowHundred(_ at: Int) -> (value: Int, next: Int)? {
            guard at < words.endIndex else { return nil }
            if let unit = units[words[at]] { return (unit, at + 1) }
            guard let ten = tens[words[at]] else { return nil }
            if at + 1 < words.endIndex, let unit = units[words[at + 1]], (1...9).contains(unit) { return (ten + unit, at + 2) }
            return (ten, at + 1)
        }
        func skipAnd() -> Bool {
            guard index < words.endIndex, words[index] == "and" else { return true }
            index += 1
            return belowHundred(index) != nil
        }
        while index < words.endIndex {
            var group: Int
            if words[index] == "a", index + 1 < words.endIndex, scales[words[index + 1]] != nil {
                group = 1; index += 1
            } else if let small = belowHundred(index) {
                group = small.value; index = small.next
            } else {
                return nil
            }
            if index < words.endIndex, words[index] == "hundred" {
                guard group > 0 else { return nil }
                group *= 100; index += 1
                guard skipAnd() else { return nil }
                if let small = belowHundred(index) { group += small.value; index = small.next }
            }
            if index < words.endIndex, let scale = largeScales[words[index]] {
                guard group > 0, group < 1000, scale < previousScale else { return nil }
                total += group * scale; previousScale = scale; index += 1
                guard skipAnd() else { return nil }
                continue
            }
            guard index == words.endIndex, previousScale == Int.max || group < 1000 else { return nil }
            return total + group
        }
        return previousScale == Int.max ? nil : total
    }
}
