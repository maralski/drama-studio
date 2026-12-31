// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// English written forms that are read aloud in more than one way: "July 4"
/// is "July fourth" or "the fourth of July", "1/2" is "one half" or "half a"
/// and "World War II" is "World War Two". `WordCoverage` compares each as one
/// token, `=` and then its readings joined with `;`, a reading being its own
/// tokens joined with spaces. The first reading is the form as it is written.
///
/// In a script, a form has every common reading. In a transcript it stands for
/// what a recognizer writes that way, so "December 12" may be "December
/// twelfth" but never "the twelfth of December".
enum WrittenForms {
    private struct Form {
        let pattern: NSRegularExpression
        /// Whether the form is a number, so a unit or a range's hyphen may follow it.
        var isNumber = true
        /// What a match's groups may say, or nil when it is no such form.
        let readings: @Sendable (_ groups: [String?], WordCoverage.RecognizerProfile) -> [String]?

        init(_ pattern: String, isNumber: Bool = true, _ readings: @escaping @Sendable ([String?], WordCoverage.RecognizerProfile) -> [String]?) {
            self.init(try! NSRegularExpression(pattern: pattern), isNumber: isNumber, readings)
        }

        init(_ pattern: NSRegularExpression, isNumber: Bool = true, _ readings: @escaping @Sendable ([String?], WordCoverage.RecognizerProfile) -> [String]?) {
            self.pattern = pattern
            self.isNumber = isNumber
            self.readings = readings
        }
    }

    /// Private characters, each standing for one form in the text.
    static let numberMarks: ClosedRange<Character> = "\u{E000}"..."\u{EFFF}"
    private static let wordMarks: ClosedRange<Character> = "\u{F000}"..."\u{F8FF}"
    static func isMark(_ character: Character) -> Bool { numberMarks.contains(character) || wordMarks.contains(character) }

    /// `text` with a mark in place of each form, and what each mark may say.
    static func setApart(_ text: String, abbreviations: NSRegularExpression, meaning: [String: String],
                         profile: WordCoverage.RecognizerProfile) -> (text: String, readings: [Character: [String]]) {
        var text = text.map { isMark($0) ? " " : $0.isASCII ? String($0) : vulgarFraction($0) ?? String($0) }.joined()
        var readings: [Character: [String]] = [:]
        func replace(_ pattern: NSRegularExpression, isNumber: Bool, _ said: ([String?]) -> [String]?) {
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                let groups = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
                let first = (isNumber ? numberMarks : wordMarks).lowerBound.unicodeScalars.first!.value
                guard let range = Range(match.range, in: text), let said = said(groups),
                      let mark = Unicode.Scalar(first + UInt32(readings.count)).map(Character.init), isMark(mark) else { continue }
                readings[mark] = said
                // A sign or "#" stands right before its number, so keep them two words.
                text.replaceSubrange(range, with: isNumber ? String(mark) : " \(mark) ")
            }
        }
        for form in forms + (profile == .apple ? applesDecimals : []) { replace(form.pattern, isNumber: form.isNumber) { form.readings($0, profile) } }
        replace(abbreviations, isNumber: false) { groups in
            let word = groups[1] ?? groups[2]!
            return (meaning[word] ?? meaning[word + "."]).map { [word] + $0.components(separatedBy: "|") }
        }
        return (text, readings)
    }

    /// Finds the abbreviations in `table`. A key that ends with a period needs it: "Sat." is Saturday, "Sat" is not.
    static func pattern(abbreviations table: [String: String]) -> NSRegularExpression {
        func any(_ words: [String]) -> String {
            words.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        }
        let dotted = table.keys.filter { $0.hasSuffix(".") }.map { String($0.dropLast()) }
        return try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])(?:("# + any(dotted) + #")\.|("# + any(table.keys.filter { !$0.hasSuffix(".") })
                                            + #")\.?)(?![\p{L}\p{N}'])"#)
    }

    static func token(_ readings: [[String]]) -> String {
        var kept: [String] = []
        for reading in readings.map({ $0.joined(separator: " ") }) where !reading.isEmpty && !kept.contains(reading) { kept.append(reading) }
        return kept.count == 1 && !kept[0].contains(" ") ? kept[0] : "=" + kept.joined(separator: ";")
    }

    /// The readings of a form's token, or nil for any other token.
    static func readings(of token: String) -> [[String]]? {
        guard token.hasPrefix("=") else { return nil }
        return token.dropFirst().split(separator: ";").map { $0.split(separator: " ").map(String.init) }
    }

    /// `tokens` with each form as the words it is written with.
    static func asWritten(_ tokens: some Sequence<String>) -> [String] { tokens.flatMap { readings(of: $0)?.first ?? [$0] } }

    // MARK: - The forms

    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let shortMonth = #"(?:Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept?|Oct|Nov|Dec)\b\.?"#
    private static let month = "(" + months.joined(separator: "|") + "|" + shortMonth + ")"
    private static let day = "(3[01]|[12][0-9]|0?[1-9])(st|nd|rd|th)?"
    private static let start = #"(?<![\p{L}\p{N}]|\p{N}[.,:/–-]|[$£€#+−-])"#
    private static let end = #"(?![\p{L}\p{N}%°]|\s?[.,:/–-]\p{N})"#

    private static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    /// Of a month or a day of the week.
    /// Days and months that are also words or first names. "The Sun." and "Ask Jan." end with those, so at the end of a
    /// sentence the short form needs a word before it that goes with a date.
    static let doubtfulName = #"(?<![\p{L}\p{N}.'-])(?:(?:Mon|Sat|Sun|Jan|Mar)\.(?=,|\s[\p{Ll}0-9])"#
        + #"|(?<=\b(?:[Oo]n|[Ee]very|[Uu]ntil|[Nn]ext|[Ll]ast|[Tt]his|[Ss]ince|[Ii]n|[Mm]id|[Ee]arly|[Ll]ate|[0-9]{1,2}(?:st|nd|rd|th)?|\.,? and|\. or)\s)(?:Mon|Sat|Sun|Jan|Mar)\.)(?![\p{L}\p{N}'])"#
    static func fullName(_ short: String) -> String { (months + weekdays).first { $0.hasPrefix(short.prefix(3)) }! }

    private static let weekday = #"(Mon|Tues?|Wed(?:nes)?|Thu(?:rs?)?|Fri|Sat(?:ur)?|Sun)(?:day)?\b\.?"#
    /// Mon–Fri and June–August.
    static let nameRange = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])(?:"# + weekday + #"\s?[–—-]\s?"# + weekday + "|" + month + #"\s?[–—-]\s?"# + month + #")(?![\p{L}\p{N}'])"#)
    /// The first and the last name of a ``nameRange``, in full.
    static func rangeNames(_ groups: [String?]) -> (first: String, last: String) {
        (fullName((groups[1] ?? groups[3])!), fullName((groups[2] ?? groups[4])!))
    }

    /// A day of a month, month first, day first or in either order.
    private static func date(_ day: String, _ month: String, year: String = "", monthFirst: Bool? = nil) -> [String] {
        guard let nth = Int(day).flatMap(WordCoverage.ordinal) else { return [] }
        let monthThenDay = ["\(month) \(nth)", "\(month) the \(nth)"], dayThenMonth = ["the \(nth) of \(month)", "\(nth) of \(month)", "\(nth) \(month)"]
        return ((monthFirst != false ? monthThenDay : []) + (monthFirst != true ? dayThenMonth : [])).map { "\($0) \(year)" }
    }

    private static func fraction(whole: String?, _ over: String, _ under: String) -> [String] {
        guard let n = Int(over), let d = Int(under), d > 1, let nth = WordCoverage.ordinal(d) else { return [] }
        var parts = d == 2 ? (n == 1 ? ["1 half", "a half", "half a", "half an", "half"] : ["\(n) halves"]) : ["\(n) \(nth)\(n == 1 ? "" : "s")"]
        // "Three quarters of a cup" and "a three-quarter cup".
        if d == 4 { parts += ["\(n) quarter\(n == 1 ? "" : "s")"] + (n == 3 ? ["3 quarter"] : []) }
        if n == 1, d > 2 { parts += parts.map { "a" + $0.dropFirst() } }
        // "One half" is no way to say 1 1/2, so only a counted part may do without "and".
        return whole.map { whole in parts.map { "\(whole) and \($0)" } + parts.filter { $0.first!.isNumber }.map { "\(whole) \($0)" } } ?? parts
    }

    /// What follows the slash in 5 km/s, besides words such as the one in $20/month.
    private static let per = ["s": "second", "sec": "second", "min": "minute", "h": "hour", "hr": "hour", "kg": "kilogram", "lb": "pound", "l": "liter", "L": "liter"]
    private static let lengths = ["km": ("kilometer", "kilometers"), "cm": ("centimeter", "centimeters"), "mm": ("millimeter", "millimeters"), "m": ("meter", "meters"),
                                  "mi": ("mile", "miles"), "ft": ("foot", "feet"), "in": ("inch", "inches"), "yd": ("yard", "yards")]

    private static let forms: [Form] = [
        // pat@example.com, example.com and www.example.com/help.
        Form(#"(?<![\p{L}\p{N}@.])(?:([\p{L}\p{N}._+-]+)@)?((?:[\p{L}\p{N}-]{2,}\.)+\p{Ll}{2,}(?:/[\p{L}\p{N}_-]+)*)(?![\p{L}\p{N}@]|\.\p{L})"#, isNumber: false) { g, profile in
            // Apple often writes "www" as "ww".
            let address = profile == .apple && g[2]!.hasPrefix("ww.") ? "w" + g[2]! : g[2]!
            let written = (g[1].map { $0 + " at " } ?? "") + address, slashes = written.replacingOccurrences(of: "/", with: " slash ")
            return [written, slashes].flatMap { [$0, $0.replacingOccurrences(of: ".", with: " dot ")] }
        },
        // 2026-10-05, then 7/4/2026 and 4.7.2026, which have either order. A recognizer hears a date as words.
        Form(start + #"([12][0-9]{3})-(1[0-2]|0?[1-9])-(3[01]|[12][0-9]|0?[1-9])(?![\p{N}-])"#) { g, profile in
            guard profile == .script else { return nil }
            let name = months[Int(g[2]!)! - 1]
            return [g[0]!] + date(g[3]!, name, year: g[1]!) + date(g[3]!, name).map { "\(g[1]!) \($0)" }
        },
        Form(start + #"([0-9]{1,2})([/.])([0-9]{1,2})\2([12][0-9]{3})(?![\p{N}/])"#) { g, profile in
            guard profile == .script else { return nil }
            let first = Int(g[1]!)!, second = Int(g[3]!)!
            return [g[0]!] + [(first, second), (second, first)].filter { (1...12).contains($0) && (1...31).contains($1) }
                .flatMap { date(String($1), months[$0 - 1], year: g[4]!) }
        },
        // 1939–1945, pages 113-120, 900-1200, 1,200–1,500 people and a score of 112-104. Another shorter group before a longer one, as in 555-1234, is a phone number.
        Form(start + #"([1-9][0-9]{0,2}(?:,[0-9]{3})+|[1-9][0-9]{2,3})(\s?[–-]\s?)([1-9][0-9]{0,2}(?:,[0-9]{3})+|[1-9][0-9]{2,3})"# + end) { g, _ in
            let (first, last) = (g[1]!, g[3]!), sizes = [first, last].compactMap { Int($0.replacingOccurrences(of: ",", with: "")) }
            guard sizes[0] < sizes[1] || sizes[0] != sizes[1] && first.count == 3 && last.count == 3, first.count == last.count || last.contains(",") || g[2]!.contains("–") || sizes.allSatisfy({ $0 % 10 == 0 }) else { return nil }
            return [g[0]!, "\(first) to \(last)", "\(first) through \(last)"]
        },
        // Open 24-7, no range.
        Form(start + "24-7" + end) { _, _ in ["24. 7"] },
        // The day and the shop. Apple writes both as one number.
        Form(start + "([79])-11" + end) { g, profile in [g[0]!, "\(g[1]!). 11"] + (profile == .apple ? ["\(g[1]!)11"] : []) },
        // 5°-10° and 5°C–10°C.
        Form(#"(?<![\p{L}\p{N}.,−-])([−-]?[0-9]+(?:\.[0-9]+)?)\s?°\s?([CF]\b)?\s?[–-]\s?([0-9]+(?:\.[0-9]+)?)\s?°(\s?[CF]\b)?"#, isNumber: false) { g, _ in
            let first = g[1]!.replacing(#/^[−-]/#, with: "minus "), last = "\(g[3]!)°\(g[4] ?? "")"
            return ["\(first) to \(last)", "\(first)°\(g[2] ?? "") to \(last)"]
        },
        // 50-50 and 20-20 vision.
        Form(start + #"([0-9]{1,2})[–-]\1"# + end) { g, _ in [g[0]!, "\(g[1]!). \(g[1]!)"] },
        // March 3, March 3rd and Dec. 31; then 3 March and 3rd March; then Dec. 2026.
        Form(start + month + #"\s+"# + day + end) { g, profile in
            guard profile == .script || g[3] == nil else { return nil }
            let name = fullName(g[1]!)
            return ["\(name) \(g[2]!)\(g[3] ?? "")"] + date(g[2]!, name, monthFirst: profile == .script ? nil : true)
        },
        Form(start + #"(?:([Tt]he)\s+)?"# + day + #"\s+"# + month + #"(?![\p{L}\p{N}])"#) { g, profile in
            guard profile == .script || g[3] == nil else { return nil }
            let name = fullName(g[4]!)
            return ["\(g[1] ?? "") \(g[2]!)\(g[3] ?? "") \(name)"] + date(g[2]!, name, monthFirst: profile == .script ? nil : false)
        },
        Form(start + "(" + shortMonth + #")\s+([12][0-9]{3})(?!\p{N})"#) { g, _ in [g[0]!, "\(fullName(g[1]!)) \(g[2]!)"] },
        // Mon–Fri, then the days that are also words: Sat 10–2.
        Form(nameRange, isNumber: false) { g, _ in
            let (first, last) = rangeNames(g)
            return ["\(first) to \(last)", "\(first) through \(last)"]
        },
        Form(#"(?<![\p{L}\p{N}.'-])(Mon|Sat|Sun)(?=,?\s[0-9])"#, isNumber: false) { g, _ in [g[0]!, fullName(g[0]!)] },
        Form(doubtfulName, isNumber: false) { g, _ in [g[0]!, fullName(g[0]!)] },
        // Whisper writes "on the 21st" as "on 21st".
        Form(#"(?<=\b[Oo]n )[0-9]{1,2}(?:st|nd|rd|th)(?![\p{L}\p{N}])"#, isNumber: false) { g, profile in profile == .exact ? [g[0]!, "the \(g[0]!)"] : nil },
        // 2h 15m and 1h30.
        Form(start + #"([0-9]{1,2})\s?h(?:rs?)?\s?([0-9]{1,2})(?:\s?m(?:ins?)?)?(?![\p{L}\p{N}]|[.:][0-9])"#, isNumber: false) { g, _ in
            ["\(g[1]!) hours \(g[2]!) minutes", "\(g[1]!) hours and \(g[2]!) minutes", "\(g[1]!) hours \(g[2]!)"]
        },
        // 3:2 and 16:9. What can be a time is one.
        Form(start + #"([0-9]{1,3}):([0-9]|[6-9][0-9]|[0-9]{3})(?![\p{N}:]|\s?[AaPp]\.?[Mm])"#) { g, _ in ["\(g[1]!) to \(g[2]!)", "\(g[1]!) by \(g[2]!)"] },
        // 9:00, also in 9:00-5:00.
        Form(#"(?<![\p{L}\p{N}]|\p{N}[.,:/]|[$£€#+−])(2[0-4]|1[0-9]|0?[0-9]):00(?![\p{L}\p{N}:])"#) { g, _ in
            [g[0]!, "\(Int(g[1]!)!) o'clock", "\(Int(g[1]!)!)"]
        },
        // 1/2, 3/4 and 1 1/2, and 9/11 and 24/7, which are said as they are written.
        Form(start + #"(?:([0-9]{1,3})\s+)?([0-9]{1,3})/([1-9][0-9]{0,2})(?![\p{N}/%]|[.,:]\p{N})"#) { g, _ in [g[0]!] + fraction(whole: g[1], g[2]!, g[3]!) },
        // 1.5, which is also how a recognizer writes "one and a half".
        Form(start + #"([0-9]{1,3})\.5"# + end + noScale) { g, _ in [g[0]!, "\(g[1]!) and a half"] },
        // Apple writes "twenty four seven" as 247, which can also be part of a phone number.
        Form(start + #"(?<!\p{N}\s)247(?!\s\p{N})"# + end) { g, profile in profile == .apple ? [g[0]!, "24. 7"] : nil },
        // World War II, Henry VIII and Part IV. A lone I, V or X is more often a letter.
        Form(#"(?<![\p{L}\p{N}.'-])(?:(?=[XVI]{2})(X{0,3})(IX|IV|V?I{0,3})|(?<=World War )(I))(?![\p{L}\p{N}'-]|\.\p{L})"#) { g, _ in
            let ones = ["I": 1, "II": 2, "III": 3, "IV": 4, "V": 5, "VI": 6, "VII": 7, "VIII": 8, "IX": 9][g[2] ?? g[3]!] ?? 0
            let value = (g[1]?.count ?? 0) * 10 + ones
            return [g[0]!, "\(value)"] + (WordCoverage.ordinal(value).map { ["the \($0)"] } ?? [])
        },
        // WWII and WW2.
        Form(#"(?<![\p{L}\p{N}.'-])WW(I{1,2}|[12])(?![\p{L}\p{N}'-])"#, isNumber: false) { g, _ in
            let war = g[1]!.hasPrefix("I") ? g[1]!.count : Int(g[1]!)!
            return ["WW \(war)", "World War \(war)"]
        },
        Form(start + #"([0-9]+(?:\.[0-9]+)?)x(?![\p{L}\p{N}])"#) { g, _ in [g[0]!, "\(g[1]!) times"] },
        // 5K, $10k and $3.5M.
        Form(#"(?<![\p{L}\p{N}.,:])([0-9]+(?:\.[0-9]+)?)\s?[kK](?![\p{L}\p{N}])"#) { g, _ in
            ["\(g[1]!) k"] + (Double(g[1]!).map { $0 * 1000 }.flatMap { $0 == $0.rounded() ? ["\(Int($0))"] : nil } ?? [])
        },
        Form(#"(?<![\p{L}\p{N}.,])([$£€][0-9]+(?:\.[0-9]+)?)\s?(?:([Mm]n?)|[Bb]n?)(?![\p{L}\p{N}])"#) { g, _ in ["\(g[1]!) \(g[2] != nil ? "million" : "billion")"] },
        // 221B and seat 14A. Letters that are units, as in 5m, stay with their number.
        Form(#"(?<![\p{L}\p{N}.,:$£€#-])([0-9]{1,4})([A-FIJNO-RTUYZa-fijno-rtuyz])(?![\p{L}\p{N}']|\.\p{L})"#, isNumber: false) { g, _ in ["\(g[1]!) \(g[2]!)"] },
        // Apt 4B and Fig 3, but an apt remark and a ripe fig.
        Form(#"(?<![\p{L}\p{N}.'-])(?:([Aa]pt)|[Ff]ig)(?=\s[0-9])"#, isNumber: false) { g, _ in [g[0]!, g[1] == nil ? "figure" : "apartment"] },
        // 10 in wide, but there were 10 in the box.
        Form(#"(?<=[0-9]\s?)in\.?(?=\s(?:wide|long|tall|high|deep|thick|across)\b|[.,;:!?)]|\s*$)"#, isNumber: false) { _, _ in ["in", "inch"] },
        // 15 kWh.
        Form(#"(?<=[0-9]|[0-9]\s)(kWh|Wh|mAh)(?![\p{L}\p{N}])"#, isNumber: false) { g, _ in
            ["kWh": ["kilowatt"], "Wh": ["watt"]][g[1]!, default: ["milliamp", "milliampere"]].flatMap { ["\($0) hours", "\($0) hour"] }
        },
        // 1,200 sq ft, and Apple's 1200 SQFT.
        Form(#"(?<=[0-9]|[0-9]\s)(?i:sq\.?\s?(km|cm|m|mi|ft|in|yd))(?![\p{L}\p{N}])\.?"#, isNumber: false) { g, _ in
            [lengths[g[1]!.lowercased()]!].flatMap { ["square \($0.1)", "square \($0.0)"] }
        },
        // 5 km/s and $20/month.
        Form(#"(?<=[0-9]\s?(?:[ckm]?m|mi|ft|[KkMGT]B|[mk]?g)|[$£€][0-9.,]{1,12})/(\p{L}+)(?![\p{L}\p{N}/])"#, isNumber: false) { g, _ in
            let one = per[g[1]!] ?? g[1]!
            return ["per \(one)", "\(one == "hour" ? "an" : "a") \(one)"]
        },
        // 20 m² and 5 cm³.
        Form(#"(?<=[0-9]|[0-9]\s)(km|cm|mm|m|mi|ft|in|yd)([²³])(?![\p{L}\p{N}])"#, isNumber: false) { g, _ in
            let (one, many) = lengths[g[1]!]!, (before, after) = g[2] == "²" ? ("square", "squared") : ("cubic", "cubed")
            return ["\(before) \(many)", "\(before) \(one)", "\(many) \(after)", "\(one) \(after)"]
        },
        // x² and E = mc².
        Form(#"(?<=[\p{L}\p{N}])[²³]"#, isNumber: false) { g, _ in [g[0] == "²" ? "squared" : "cubed"] },
        // 2 + 2 = 4, 3 × 4 and Disney+.
        Form(#"\+"#, isNumber: false) { _, _ in ["plus"] },
        Form(#"="#, isNumber: false) { _, _ in ["equals", "is"] },
        Form(#"×|(?<=[0-9]\s)[xX](?=\s[0-9])"#, isNumber: false) { g, _ in ["times", "by"] + (g[0] == "×" ? [] : ["x"]) },
        Form(#"÷"#, isNumber: false) { _, _ in ["divided by"] },
        // #1 and No. 5. At the start of a sentence, "No. 5" may also be an answer and a count.
        Form(#"(?<![\p{L}\p{N}])#\s?(?=\p{N})"#, isNumber: false) { _, _ in ["number", "hashtag"] },
        Form(#"(?<=[\p{L}\p{N},]\s)No\.\s?(?=\p{N})"#, isNumber: false) { _, _ in ["number"] },
        Form(#"(?<![\p{L}\p{N}])[Nn]o\.\s?(?=\p{N})"#, isNumber: false) { _, _ in ["no", "number"] },
        // The sign of a number or an amount.
        Form(#"(?<![\p{L}\p{N}.)°])[−-](?=[$£€]?\.?[0-9])"#, isNumber: false) { _, _ in ["minus", "negative"] },
    ]

    /// "½" as " 1/2", which the compatibility mapping would run into a whole number before it: "1½" as "11⁄2".
    private static func vulgarFraction(_ character: Character) -> String? {
        let parts = String(character).precomposedStringWithCompatibilityMapping.split(separator: "\u{2044}", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && !parts[1].isEmpty ? " \(parts[0])/\(parts[1])" : nil
    }

    private static let digitWords = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
    private static let digitWord = "(" + digitWords.joined(separator: "|") + ")"
    /// In "2.5 million" the scale belongs to the number.
    private static let noScale = #"(?!\s+(?:hundred|thousand|million|billion|trillion))"#
    private static func digits(_ part: String) -> String { digitWords.firstIndex(of: part.lowercased()).map(String.init) ?? part }

    /// Whether two words of Apple's are one decimal, "one." and "5".
    static func isSplitDecimal(_ first: String, _ second: String) -> Bool {
        let whole = first.trimmingCharacters(in: .whitespaces).lowercased(), fraction = second.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
        return whole.hasSuffix(".") && digitWords.contains(String(whole.dropLast())) && !fraction.isEmpty && fraction.allSatisfy(\.isNumber)
    }

    /// What only Apple writes for "three point one" and "one point five" or "one and a half": "3.one", "one.5" and "one. 5".
    /// It writes "one point one million" as "one.1000000" and even "one.10000" or "110000000".
    private static let applesDecimals: [Form] = [
        Form("(?i)" + start + digitWord + #"\.1(0{4,6}|0{9})(?!\p{N})"#) { g, _ in ["\(digits(g[1]!)).1 \(g[2]!.count == 9 ? "billion" : "million")"] },
        Form(start + #"110{6,8}"# + end) { g, _ in [g[0]!, "1.1 million"] },
        Form("(?i)" + start + digitWord + #"\.\s?([0-9]+)\s+(thousand|million|billion|trillion)(?!\p{L})"#) { g, _ in ["\(digits(g[1]!)).\(g[2]!) \(g[3]!)"] },
        Form("(?i)" + start + #"([0-9]+)\."# + digitWord + #"(?![\p{L}\p{N}])"#) { g, _ in ["\(g[1]!).\(digits(g[2]!))"] },
        Form("(?i)" + start + digitWord + #"\.\s?([0-9]+)"# + end + noScale) { g, _ in
            [g[0]!, "\(digits(g[1]!)).\(g[2]!)"] + (g[2] == "5" ? ["\(digits(g[1]!)) and a half"] : [])
        },
    ]
}
