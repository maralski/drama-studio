// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// What Ming is given to say in the languages its package prepares no text
/// for, where the model misreads the written form: it says 35000 in Chinese as
/// "三层五千", 10:30 in Japanese as if it were Chinese, "1.299,99 €" without its
/// cents, "Hauptstr." as "Hauptstar", "p. ex." as "PX" and "5º piso" as "cinco piso".
/// Only what Ming is given changes. The script line, which takes keep and the
/// word check reads, stays as it is. ``EngineWording`` does the same for English.
enum MingWording {
    static func spoken(_ text: String, language: String) -> String {
        let text = SpokenSpelling.withRanges(text, language: language)
        return switch language {
        case "zh": chinese(minus(text, "负"))
        case "ja": japanese(clock(minus(text, "マイナス"), hour: "時", minute: "分"))
        case "ko": clock(minus(text, "마이너스 "), hour: "시 ", minute: "분")
        case "de": european(text, "de", euro: "Euro", and: "und", cents: ("Cent", "Cent"), abbreviations: german)
        case "fr": european(text, "fr", euro: "euro", and: "et", cents: ("centime", "centimes"), abbreviations: french)
        case "es": european(text, "es", euro: "euro", and: "con", cents: ("céntimo", "céntimos"), abbreviations: spanish)
        default: text
        }
    }

    // MARK: - Chinese, Japanese and Korean

    private static let negative = try! NSRegularExpression(pattern: SpokenSpelling.sign)
    /// The sign of a number, which Ming leaves out.
    private static func minus(_ text: String, _ word: String) -> String { EngineWording.replacing(negative, in: text) { _ in word } }

    private static let time = try! NSRegularExpression(pattern: #"(?<![0-9:.])([01]?[0-9]|2[0-4]):([0-5][0-9])(?![0-9:])"#)
    /// 10:30 as 10時30分 or 10시 30분.
    private static func clock(_ text: String, hour: String, minute: String) -> String {
        EngineWording.replacing(time, in: text) { groups in
            let minutes = Int(groups[2]!)!
            return "\(Int(groups[1]!)!)" + (minutes == 0 ? hour.trimmingCharacters(in: .whitespaces) : "\(hour)\(minutes)\(minute)")
        }
    }

    /// Room 1205, digit by digit.
    private static let chineseRoom = try! NSRegularExpression(pattern: #"(?<![\p{Latin}0-9.,:/-])[1-9][0-9]{2,3}(?=\s?[房室])"#)
    /// 680, 1299 and 12,999 in characters. A year, a house and a bus line stay
    /// as they are, and so does a longer run of digits, such as a telephone number.
    private static let chineseNumber = try! NSRegularExpression(
        pattern: #"(?<![\p{Latin}0-9.,:/-])(?:[0-9]{4}(?=\s?年)|([0-9]{1,3}(?:,[0-9]{3})+|[1-9][0-9]{2,5})(\.[0-9]+)?(?!\s?[\p{Latin}/:房室号路-]|[.,]?[0-9]))"#)
    /// 15% as 百分之十五.
    private static let chinesePercentage = try! NSRegularExpression(pattern: #"(?<![\p{Latin}0-9.,:/-])([0-9]+(?:\.[0-9]+)?)\s?[%％]"#)
    private static func chinese(_ text: String) -> String {
        func characters(_ number: String) -> String? { words(number, "zh_Hans")?.replacingOccurrences(of: "〇", with: "零") }
        var text = EngineWording.replacing(chinesePercentage, in: text) { groups in characters(groups[1]!).map { "百分之" + $0 } }
        // 10:30 as 十点三十分.
        text = EngineWording.replacing(time, in: text) { groups in
            let hour = Int(groups[1]!)!, minute = Int(groups[2]!)!
            guard let hours = hour == 2 ? "两" : characters(String(hour)), let minutes = characters(String(minute)) else { return nil }
            return "\(hours)点" + (minute == 0 ? "" : (minute < 10 ? "零" : "") + minutes + "分")
        }
        text = EngineWording.replacing(chineseRoom, in: text) { groups in String(groups[0]!.map { Array("零一二三四五六七八九")[$0.wholeNumberValue!] }) }
        return EngineWording.replacing(chineseNumber, in: text) { groups in groups[1].flatMap { characters($0 + (groups[2] ?? "")) } }
    }

    /// 千二百 as 1200, and 15,000 as 1万5000.
    private static let japaneseThousands = try! NSRegularExpression(
        pattern: "(?<![〇一-九百千万億0-9])([二-九]?)千(?=[一-九百十])(?:([二-九]?)百)?(?:([二-九]?)十)?([一-九]?)(?![〇一-九百千万億0-9])"
            .replacingOccurrences(of: "一-九", with: "一二三四五六七八九十").replacingOccurrences(of: "二-九", with: "二三四五六七八九"))
    private static let japaneseNumber = try! NSRegularExpression(
        pattern: #"(?<![\p{Latin}0-9.,:/-])([0-9]{1,3}(?:,[0-9]{3})+|[1-9][0-9]{4,7})(?!\s?[\p{Latin}/:-]|[.,]?[0-9])"#)
    private static func japanese(_ text: String) -> String {
        /// What a character before 千, 百 or 十 counts: nothing without the place, one without a character.
        func digit(_ group: String?) -> Int { group.map { $0.first.flatMap { Array("〇一二三四五六七八九").firstIndex(of: $0) } ?? 1 } ?? 0 }
        let text = EngineWording.replacing(japaneseThousands, in: text) { groups in
            "\(digit(groups[1]) * 1000 + digit(groups[2]) * 100 + digit(groups[3]) * 10 + (groups[4] == "" ? 0 : digit(groups[4])))"
        }
        return EngineWording.replacing(japaneseNumber, in: text) { groups in
            guard let value = Int(groups[1]!.filter(\.isNumber)), value < 100_000_000 else { return nil }
            let (tens, rest) = value.quotientAndRemainder(dividingBy: 10_000)
            return (tens == 0 ? "" : "\(tens)万") + (rest == 0 ? "" : "\(rest)")
        }
    }

    // MARK: - German, French and Spanish

    private static func table(_ rules: [(String, String)]) -> [(NSRegularExpression, String)] { rules.map { (try! NSRegularExpression(pattern: $0), $1) } }
    private static let german = table([(#"\b1 Mio\."#, "1 Million"), (#"\bMio\."#, "Millionen"), (#"\b1 Mrd\."#, "1 Milliarde"), (#"\bMrd\."#, "Milliarden"),
                                       (#"(?<=\p{L})str\."#, "straße"), (#"\bStr\."#, "Straße"), (#"\bzzgl\."#, "zuzüglich"), (#"\bHr\."#, "Herr")])
    private static let french = table([(#"\benv\."#, "environ"), (#"\b[Aa]v\.(?=\s\p{L})"#, "avenue"), (#"\bp\.\s?ex\."#, "par exemple")])
    /// "5º" may also be a temperature, so without its period it is an ordinal only before a noun.
    private static let spanish = table([(#"\b1\.?er\b"#, "primer"), (#"\b3\.?er\b"#, "tercer"), (#"\b[Nn]\.?\s?º\s?(?=[0-9])"#, "número "),
                                        (#"\baprox\."#, "aproximadamente"), (#"\b[Aa]vda\."#, "avenida"), (#"\bp\.\s?ej\."#, "por ejemplo"), (#"\bpág\."#, "página"),
                                        (#"\bSr\."#, "señor"), (#"\bSra\."#, "señora")]
        + "primer segund tercer cuart quint sext séptim octav noven décim".split(separator: " ").enumerated().flatMap { index, stem in
            [("º", "o"), ("ª", "a")].map { sign, ending in
                (#"(?<![\p{L}\p{N}.,])\#(index + 1)(?:\.\s?\#(sign)|\#(sign)(?=\s+(?!bajo\b|sobre\b|de\b|en\b|a\b|y\b|o\b|con\b)\p{Ll}))"#, stem + ending)
            }
        })

    private static let grouped = #"[0-9]{1,3}(?:[. \x{A0}\x{202F}][0-9]{3})+"#
    /// € 35,99, 35,99 € and 1.299 Euro.
    private static let amount = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,])(?:€\s?("# + grouped + #"|[0-9]+)(?:,([0-9]{2}))?|("# + grouped + #"|[0-9]+)(?:,([0-9]{2}))?\s?(?:€|EUR\b|[Ee]uros?\b))(?![\p{L}\p{N}]|[.,][0-9])"#)
    private static let groupedNumber = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,])("# + grouped + #")(?![\p{L}\p{N}]|[.,][0-9])"#)

    /// 24.12.2026, and 12.3. beside a word that goes with a date: "Kapitel 3.2." ends with a number.
    private static let germanDate = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,])(3[01]|[12][0-9]|0?[1-9])\.(1[0-2]|0?[1-9])\.(?:\s?([12][0-9]{3})|(?<="# + SpokenSpelling.beforeGermanDate + #"[0-9]{1,2}\.[0-9]{1,2}\.)|(?="# + SpokenSpelling.afterGermanDate + #"))(?![\p{L}\p{N}])"#)
    private static let germanMonths = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]

    private static func european(_ text: String, _ locale: String, euro: String, and: String, cents: (one: String, many: String),
                                 abbreviations: [(NSRegularExpression, String)]) -> String {
        var text = text
        if locale == "de" {
            text = EngineWording.replacing(germanDate, in: text) { groups in
                "\(Int(groups[1]!)!). \(germanMonths[Int(groups[2]!)! - 1])" + (groups[3].map { " " + $0 } ?? "")
            }
        }
        for (pattern, spoken) in abbreviations { text = EngineWording.replacing(pattern, in: text) { _ in spoken } }
        text = EngineWording.replacing(amount, in: text) { groups in
            let digits = (groups[1] ?? groups[3]!).filter(\.isNumber), fraction = (groups[2] ?? groups[4]).flatMap { Int($0) } ?? 0
            // Ming says "899 €" as "829 Euro" or "699 euros", and two digits right.
            guard let value = Int(digits), value >= 100 || fraction > 0, let number = value >= 100 ? words(digits, locale) : digits else { return nil }
            let small = "\(fraction) \(fraction == 1 ? cents.one : cents.many)"
            return value == 0 ? small : "\(number) \(euro)\(value == 1 || locale == "de" ? "" : "s")" + (fraction == 0 ? "" : " \(and) \(small)")
        }
        return EngineWording.replacing(groupedNumber, in: text) { words($0[1]!.filter(\.isNumber), locale) }
    }

    private static func words(_ digits: String, _ locale: String) -> String? {
        let number = NSDecimalNumber(string: digits.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier: "en_US_POSIX"))
        return WordCoverage.spellOut(number, locale: Locale(identifier: locale))?.replacingOccurrences(of: "\u{AD}", with: "")
    }
}
