// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A line in the words it means, where an engine misreads the written form.
/// Only what the engine is given to say changes. The script line, which takes
/// keep and the word check reads, stays as it is.
enum EngineWording {
    /// The ways to say a line, one for each attempt in turn. Only a line with an
    /// English price in dollars and cents, or the like, has more than one.
    static func ming(_ text: String, language: String) -> [String] {
        guard language == "en" else { return [MingWording.spoken(degrees(text, language: language), language: language)] }
        let text = english(text)
        return Price.allCases.reduce(into: []) { wordings, price in
            let wording = unlikeMingsFrontend(text, price: price)
            if !wordings.contains(wording) { wordings.append(wording) }
        }
    }

    /// The ways to say "$1,450.50", the most natural first. The voice gets each
    /// of them right, but Apple's recognizer drops or garbles digits of some
    /// prices: it writes "$1,450." for the first way to say this one. No way is
    /// heard right for every price, and another seed doesn't change what it hears.
    private enum Price: CaseIterable {
        /// "1,450 dollars and 50 cents", but "8 pounds 95".
        case usual
        /// "1,450 dollars 50", but "8 pounds, 95 pence".
        case other
        /// Left to Ming, which says "one thousand four hundred fifty point five zero dollars".
        case written
    }

    static func drama3(_ text: String, language: String) -> String {
        degrees(language == "en" ? unlikeDrama3Reads(english(text)) : text, language: language)
    }

    /// Neither engine knows every abbreviation and unit. Ming says "Prof. Lee"
    /// as "profess Lee" and "6 hrs" as "six horrors", and Drama 3 "$45, incl.
    /// tax" as "in clone tax", "5 mi" as "five millimetres" and "WWII" as "WWW".
    private static func english(_ text: String) -> String {
        var text = replacing(street, in: text) { "\($0[1]!) Street" }
        text = replacing(worldWar, in: text) { ["I", "1"].contains($0[1]!) ? "World War One" : "World War Two" }
        text = replacing(webAddress, in: text) { $0[0]!.replacingOccurrences(of: ".", with: " dot ").replacingOccurrences(of: "/", with: " slash ") }
        text = replacing(WrittenForms.nameRange, in: text) { groups in
            let (first, last) = WrittenForms.rangeNames(groups)
            return "\(first) to \(last)"
        }
        text = replacing(shortName, in: text) { groups in WrittenForms.fullName(groups[0]!) }
        text = replacing(degreeRange, in: text) { groups in
            "\(groups[1]!) to \(groups[2]!) degrees" + (groups[3].map { $0 == "C" ? " Celsius" : " Fahrenheit" } ?? "")
        }
        text = replacing(allDay, in: text) { _ in "24/7" }
        text = replacing(duration, in: text) { groups in
            "\(groups[1]!) hour\(groups[1] == "1" ? "" : "s") \(groups[2]!) minute\(groups[2] == "1" ? "" : "s")"
        }
        text = replacing(pricePer, in: text) { " per \($0[1]!)" }
        text = replacing(area, in: text) { " square \($0[1] == "ft" ? "feet" : "miles")" }
        text = replacing(unit, in: text) { groups in
            let amount = groups[1]!
            return units[(groups[2] ?? groups[3])!].map { one, many in "\(amount) \(amount == "1" || amount.contains("/") ? one : many)" }
        }
        text = replacing(numberedPlace, in: text) { groups in
            let word = (groups[1] ?? groups[2])!
            return places[word.lowercased()].map { "\(word.first!.isUppercase ? $0.capitalized : $0) " }
        }
        return replacing(abbreviation, in: text) { groups in
            let word = groups[1]!
            return meanings[word.lowercased()].map { word.first!.isUppercase ? $0.capitalized : $0 }
        }
    }

    /// Ming's own text frontend reads "14:05" as "fourteen o five", which its
    /// voices say like "fourteen or five", "221B Baker Street" as "221 bytes",
    /// "£8.95" as "eight point nine five pounds", "Sat down" as "Saturday down"
    /// and the telephone number 555-1234 as "555 to 1234". No voice said "It's
    /// -8°C" clearly, which it reads as "negative eight", and each said "minus 8°C".
    private static func unlikeMingsFrontend(_ text: String, price: Price) -> String {
        var text = replacing(sat, in: text) { _ in "sat" }
        text = replacing(minus, in: text) { _ in "minus " }
        text = replacing(telephone, in: text) { groups in
            let parts = [groups[1]!, groups[2]!]
            guard !parts.allSatisfy({ $0.hasSuffix("0") }) else { return nil }
            return parts.map { $0.map { number(String($0))! }.joined(separator: " ") }.joined(separator: ", ")
        }
        text = replacing(clock, in: text) { groups in
            guard let hour = number(groups[1]!), let minute = number(groups[2]!) else { return nil }
            return "\(hour) oh \(minute)" + (groups[3].map { " \($0.uppercased())M" } ?? "")
        }
        text = replacing(amount, in: text) { groups in
            let (one, many, minor) = currencies[groups[1]!]!, whole = groups[2]!, fraction = Int(groups[3]!)!
            let major = "\(whole) \(whole == "1" ? one : many)", cents = "\(fraction) \(minor)\(fraction == 1 || minor == "pence" ? "" : "s")"
            if fraction == 0 { return major }
            if Int(whole) == 0 { return cents }
            let brief = fraction > 9 ? "\(major) \(fraction)" : nil
            return switch price {
            case .usual: (minor == "pence" ? brief : nil) ?? "\(major) and \(cents)"
            case .other: (minor == "pence" ? nil : brief) ?? "\(major), \(cents)"
            case .written: nil
            }
        }
        return replacing(letteredNumber, in: text) { groups in number(groups[1]!).map { "\($0) \(groups[2]!)" } }
    }

    /// Drama 3 reads "52–48" as "fifty-two forty-eight", which could be one
    /// number, "$85k" as "eighty-five calabucks", "2 x 500 ml" as "two dies
    /// 500" and "Lt. Gen. Ruiz" as "L.T. Jen and Ruiz", and leaves digits out of
    /// "(02) 9374 4000". A telephone number, a "50-50" chance,
    /// 9-11 and a 7-11 are no ranges, or may not be.
    private static func unlikeDrama3Reads(_ text: String) -> String {
        var text = replacing(nationalNumber, in: text) { groups in
            groups[0]!.split { !$0.isNumber }.map { $0.map { number(String($0))! }.joined(separator: " ") }.joined(separator: ", ")
        }
        text = replacing(numberRange, in: text) { groups in
            let first = groups[1]!, last = groups[3]!
            guard first != last, !["9-11", "7-11"].contains(groups[0]!), groups[2]!.contains("–") || max(first.count, last.count) <= 2 || first.count == last.count && (first < last || first.count == 3) else { return nil }
            return "\(first) to \(last)"
        }
        text = replacing(thousands, in: text) { groups in
            Double(groups[2]!).map { $0 * 1000 }.flatMap { $0 == $0.rounded() ? groups[1]! + Int($0).formatted(.number.locale(Locale(identifier: "en_US"))) : nil }
        }
        text = replacing(rank, in: text) { ranks[$0[1]!] }
        return replacing(times, in: text) { _ in "by" }
    }

    /// Drama 3 says "30°C" as "thirty degrees cease" in English, both engines
    /// trip over it in Spanish and Korean, and Ming over "℃", its one-character
    /// form, in Chinese and Japanese. In these four Ming also leaves out the
    /// minus before it.
    private static func degrees(_ text: String, language: String) -> String {
        let to = ["en": " to ", "es": " a ", "ko": "에서 ", "ja": "から", "zh": "到"][language]
        let text = to.map { to in replacing(temperatureRange, in: text) { groups in "\(groups[1]!)\(to)\(groups[2]!)" } } ?? text
        return replacing(temperature, in: text) { groups in
            let sign = groups[1] ?? "", number = groups[2]!, celsius = groups[3]!.contains(#/[C℃]/#), scale = celsius ? "Celsius" : "Fahrenheit"
            return switch language {
            case "en": "\(sign)\(number) degree\(number == "1" ? "" : "s") \(scale)"
            case "es": "\(sign.isEmpty ? "" : "menos ")\(number) grado\(number == "1" ? "" : "s") \(scale)"
            case "ko": "\(celsius ? "" : "화씨 ")\(sign.isEmpty ? "" : "영하 ")\(number)도"
            case "ja": "\(celsius ? "" : "華氏")\(sign.isEmpty ? "" : "マイナス")\(number)度"
            case "zh": "\(sign.isEmpty ? "" : "零下")\(number)\(celsius ? "摄" : "华")氏度"
            default: "\(sign)\(number) °\(celsius ? "C" : "F")"
            }
        }
    }

    /// English `text` without the periods that end no sentence: "Ask Dr Patel at 9 AM".
    static func withoutInnerPeriods(_ text: String) -> String {
        let periods = InnerPeriods(in: text), hidden = periods.hidden(text)
        guard let mark = periods.mark, hidden.contains(mark) else { return text }
        let rules = [("\(mark)(?=[^\\p{L}\\p{N}]*$)", "."), ("([AaPp])\(mark)[Mm]\\b\(mark)?", nil), ("\\b[Nn]o\(mark)(?=\\s*[0-9])", "number"),
                     ("\\be\(mark)g\\b\(mark)?", "for example"), ("\\bi\(mark)e\\b\(mark)?", "that is"),
                     ("(?<=[0-9])\(mark)(?=[0-9])", "."), ("(?<=[\\p{L}\\p{N}]{2})\(mark)(?=\\p{Ll}{2})", " dot "), (mark, "")]
        return rules.reduce(hidden) { text, rule in
            replacing(try! NSRegularExpression(pattern: rule.0), in: text) { rule.1 ?? "\($0[1]!.uppercased())M" }
        }
    }

    private static let clock = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}:.])([01]?[0-9]|2[0-4]):0([1-9])(?![\p{N}:])(?:\s*([AaPp])\.?[Mm]\b\.?)?"#)
    private static let minus = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,:/$£€%°)–-])[−-](?=[$£€]?[0-9])"#)
    private static let sat = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])Sat(?![\p{L}\p{N}'])"#)
    /// "Main St." is a street and "St. James" a saint, which Ming knows.
    private static let street = try! NSRegularExpression(pattern: #"\b(\p{Lu}\p{L}+|[0-9]+(?:st|nd|rd|th)) St\.(?!\s+\p{Lu})"#)
    private static let webAddress = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}@/.:-])www\.[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/[\p{L}\p{N}_-]+)*"#)
    /// Days and months, those that are also words only with their period or before a number.
    private static let shortName = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.'-])(?:(?:Tues?|Wed|Thu(?:rs?)?|Fri)\b\.?|(?:Mon|Sat|Sun|Jan|Mar)(?=\s[0-9])|(?:Feb|Apr|Jun|Jul|Aug|Sept?|Oct|Nov|Dec)(?:\.|(?=\s[0-9])))(?![\p{L}\p{N}'])|"#
            + WrittenForms.doubtfulName)
    private static let allDay = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,/–-])24-7(?![\p{L}\p{N}/–-]|[.,][0-9])"#)
    /// 5°-10° and 5°C–10°C, not 5°-10°C, whose first number could be anything.
    private static let degreeRange = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,−-])([−-]?[0-9]+(?:\.[0-9]+)?)\s?°\s?(?:[CF]\b)?\s?[–-]\s?([0-9]+(?:\.[0-9]+)?)\s?°(?:\s?([CF])\b)?"#)
    private static let area = try! NSRegularExpression(pattern: #"(?<=[0-9])\s?sq\.?\s?(ft|mi)\b\.?"#)
    private static let duration = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,:/-])([0-9]{1,2})\s?h(?:rs?)?\s?([0-9]{1,2})\s?m(?:ins?)?(?![\p{L}\p{N}])"#)
    private static let pricePer = try! NSRegularExpression(pattern: #"(?<=[$£€][0-9.,]{1,12})/(\p{Ll}{3,})(?![\p{L}\p{N}/])"#)
    /// $45.99, not in a range or with a scale, which Ming reads right.
    private static let amount = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}+−–—-]|[–—-]\s)([$£€])\s?([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.([0-9]{2})(?![\p{L}\p{N}%/]|[.,][0-9]|\s?[–—-]\s?[$£€]?[0-9]|\s(?:thousand|million|billion|trillion|[KkMmBb]n?)\b)"#)
    /// "Forty-five dollars and ninety-nine cents" and "eight pounds ninety-five".
    private static let currencies = ["$": ("dollar", "dollars", "cent"), "€": ("euro", "euros", "cent"), "£": ("pound", "pounds", "pence")]
    private static let units = ["hrs": ("hour", "hours"), "min": ("minute", "minutes"), "mins": ("minute", "minutes"), "secs": ("second", "seconds"), "yr": ("year", "years"), "yrs": ("year", "years"),
                                "wk": ("week", "weeks"), "wks": ("week", "weeks"), "tbsp": ("tablespoon", "tablespoons"), "tsp": ("teaspoon", "teaspoons"),
                                "gal": ("gallon", "gallons"), "qt": ("quart", "quarts"), "yd": ("yard", "yards"), "yds": ("yard", "yards"),
                                "mi": ("mile", "miles"), "ft": ("foot", "feet"), "in": ("inch", "inches"), "lb": ("pound", "pounds"), "lbs": ("pound", "pounds"), "oz": ("ounce", "ounces"),
                                "mph": ("mile per hour", "miles per hour"), "kph": ("kilometer per hour", "kilometers per hour"),
                                "kWh": ("kilowatt hour", "kilowatt hours"), "kcal": ("kilocalorie", "kilocalories"), "bpm": ("beat per minute", "beats per minute"),
                                "Mbps": ("megabit per second", "megabits per second"), "Gbps": ("gigabit per second", "gigabits per second")]
    /// "10 in" is a length only before what it measures.
    private static let unit = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,/])([0-9][0-9,]*(?:\.[0-9]+)?(?:/[0-9]+)?)\s?(?:(hrs|mins?|secs|yrs?|wks?|tbsp|tsp|gal|qt|yds?|mi|ft|lbs?|oz|mph|kph|kWh|kcal|bpm|[MG]bps)\b(?!/)|(in)(?=\.?\s(?:wide|long|tall|high|deep|thick|across)\b))\.?"#)
    /// Page, room and flat numbers.
    private static let places = ["fig": "figure", "vol": "volume", "rm": "room", "apt": "apartment", "ext": "extension", "hwy": "highway", "rte": "route", "bldg": "building",
                                 "ch": "chapter", "p": "page", "pp": "pages"]
    private static let numberedPlace = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.'-])(?:([Ff]ig|[Vv]ol|[Rr]m|[Aa]pt|[Ee]xt|[Hh]wy|[Rr]te|[Bb]ldg)\.?\s|([Cc]h|pp?)\.\s?)(?=[0-9])"#)
    /// 221B and seat 14A, whose letter is no unit.
    private static let letteredNumber = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,:$£€#/-])([0-9]{1,4})([ABFJN])(?![\p{L}\p{N}])"#)
    private static let meanings = ["incl": "including", "excl": "excluding", "prof": "professor", "sen": "senator", "rep": "representative", "dept": "department", "approx": "approximately",
                                   "ave": "avenue", "rd": "road", "blvd": "boulevard", "corp": "corporation"]
    private static let abbreviation = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])([Pp]rof|[Dd]ept|[Aa]pprox|[Ii]ncl|[Ee]xcl|Sen|Rep|Ave|Rd|Blvd|Corp)\.(?!\p{L})"#)
    private static let worldWar = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])WW(II?|[12])(?![\p{L}\p{N}'-])"#)
    /// 555-1234, not in a longer number.
    private static let telephone = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,:/$£€+#–-]|[0-9)]\s)([2-9][0-9]{2})-([0-9]{4})(?![\p{L}\p{N}%]|[.,:/–-][0-9])"#)
    /// (02) 9374 4000, 020 7946 0958 and 07700 900123.
    private static let nationalNumber = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,:/$£€+#–-]|[0-9)]\s)(?:\(0[0-9]{1,4}\)|0[0-9]{1,4})(?:[ -][0-9]{3,6}){1,2}(?![\p{L}\p{N}%]|[ .,:/–-][0-9])"#)
    private static let ranks = ["Gen": "General", "Lt": "Lieutenant", "Capt": "Captain", "Sgt": "Sergeant", "Col": "Colonel", "Maj": "Major", "Gov": "Governor", "Rev": "Reverend"]
    /// Before a name, such as Ruiz or J. K. Ruiz, not in "Rev. B" or "Gen. Z".
    private static let rank = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.'-])(Gen|Lt|Capt|Sgt|Col|Maj|Gov|Rev)\.(?=\s\p{Lu}(?:[\p{Ll}'’]|\.\s?\p{Lu}))"#)
    private static let thousands = try! NSRegularExpression(pattern: #"([$£€])\s?([0-9]{1,3}(?:\.[0-9]+)?)\s?[kK](?![\p{L}\p{N}])"#)
    /// 2 x 500 ml, not in an equation.
    private static let times = try! NSRegularExpression(pattern: #"(?<=[0-9]\s)x(?=\s[0-9])(?![^.;!?]*=)"#)
    private static let numberRange = try! NSRegularExpression(
        pattern: #"(?<![\p{L}\p{N}.,:/$£€–-])([$£€]?[1-9][0-9,]*(?:\.[0-9]+)?)(\s?–\s?|-)([$£€]?[1-9][0-9,]*(?:\.[0-9]+)?)(?![\p{L}\p{N}]|[.,:/–-][0-9])"#)
    /// The first number of 5℃-10℃, whose unit the second one has too.
    private static let temperatureRange = try! NSRegularExpression(
        pattern: #"(?<![\p{Latin}\p{N}.,])([−-]?[0-9]+(?:[.,][0-9]+)?)\s?(?:[°º](?:\s?[CF])?|[℃℉度도])\s?[~〜～–-]\s?([0-9]+(?:[.,][0-9]+)?(?=\s?(?:[°º]\s?[CF]|[℃℉])))"#)
    private static let temperature = try! NSRegularExpression(pattern: #"(?<![\p{Latin}\p{N}.,])((?<![0-9]\s?[°º℃℉度도])[−-])?([0-9]+(?:[.,][0-9]+)?)\s?([°º]\s?[CF]|[℃℉])(?![\p{Latin}\p{N}])"#)

    private static func number(_ digits: String) -> String? {
        Int(digits).flatMap { WordCoverage.spellOut(NSNumber(value: $0), locale: Locale(identifier: "en_US")) }
    }

    /// A match that ended the text with a period still does.
    static func replacing(_ pattern: NSRegularExpression, in text: String, with words: ([String?]) -> String?) -> String {
        var result = text
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            let groups = (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
            guard let range = Range(match.range, in: text), let words = words(groups) else { continue }
            let endsText = groups[0]!.hasSuffix(".") && !text[range.upperBound...].contains { $0.isLetter || $0.isNumber }
            result.replaceSubrange(range, with: words + (endsText ? "." : ""))
        }
        return result
    }
}

extension SpeechRequest {
    /// The code of the language the request is spoken in, without a region: English when the script's language is uncertain.
    var languageCode: String {
        (try? ScriptLanguage.language(of: self)).flatMap { Locale.Language(identifier: $0).languageCode?.identifier } ?? "en"
    }
}
