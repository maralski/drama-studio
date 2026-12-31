// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// The periods of a script that end no sentence: "Dr. Patel", "9 a.m. sharp",
/// "the U.S. team", "example.com", "im 3. Stock", "z. B.". DramaTTS cuts a script at every period but
/// a decimal's, and half of "9 a.m. sharp" cannot be spoken right. So its
/// splitter is shown a mark no script has in place of each, and the periods
/// are put back in what it returns.
///
/// Where a period could be either, as in "back in the U.S. Then", it counts
/// as inner: two sentences spoken in one turn are still right.
struct InnerPeriods {
    /// Stands for a hidden period, one byte like it; nil when every candidate is taken.
    let mark: String?

    init(in text: String) {
        mark = (1...8).lazy.map { String(UnicodeScalar(UInt8($0))) }.first { !text.contains($0) }
    }

    func hidden(_ text: String) -> String {
        guard let mark, text.contains(".") else { return text }
        return Self.inner.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: mark)
    }

    func shown(_ text: String) -> String { mark.map { text.replacingOccurrences(of: $0, with: ".") } ?? text }

    /// Always stand before what they belong to.
    private static let titles = ["Mr", "Mrs", "Ms", "Mx", "Messrs", "Dr", "Drs", "Prof", "St", "Sr", "Sra", "Srta", "Hr", "Mme", "Mlle", "Rev", "Hon",
                                 "Gov", "Sen", "Rep", "Gen", "Col", "Maj", "Capt", "Cmdr", "Lt", "Sgt", "Cpl", "Pvt", "Adm", "Mt", "Ft",
                                 "vs", "approx", "[Ii]ncl", "[Ee]xcl", "e\\.g", "i\\.e", "cf",
                                 "Fr", "bzw", "evtl", "inkl", "zzgl", "ggf", "vgl", "bspw", "Mio", "Mrd", "MM", "Ste", "[Aa]v", "[Bb]d", "Dra", "Avda", "aprox"]
    /// Before a German ordinal or date, whose noun has a capital like a new sentence: "im 3. Stock", "am 24.12. Geburtstag".
    private static let beforeOrdinals = ["[Ii]m", "(?<!\\bI )[Aa]m", "[Zz]u[mr]", "[Vv]om", "[Bb]eim", "[Dd](?:er|ie|as|en|em|es)"]
    /// Words in their own right, so abbreviations only before a number: "No. 5", "Dec. 31".
    private static let beforeNumbers = ["[Nn]os?", "Nr", "[Vv]ol", "[Ff]igs?", "[Cc]h", "[Ss]ec", "[Aa]rt", "[Pp]t", "pp?", "ca?", "[Ee]st", "[Tt]el", "[Ee]xt", "[Aa]pt", "[Rr]m", "[Hh]wy", "[Rr]te", "[Bb]ldg", "[Vv]er",
                                        "[Ss]tr", "\\p{L}{3,20}str", "Abb", "Kap", "[Ee]nv", "[Nn]úm", "[Pp]ágs?",
                                        "Jan", "Feb", "Mar", "Apr", "Jun", "Jul", "Aug", "Sept?", "Oct", "Nov", "Dec"]
    /// May end a sentence, and do when the next word has a capital.
    private static let mayEndSentences = ["(?<![\\p{L}\\p{N}])\\p{L}\\.\\p{L}", "\\bPh\\.D", "\\b(?:[Ee]tc|al|Jr|Inc|Ltd|Co|Corp|[Dd]ept|Ave|Blvd|Rd|Mon|Tues?|Wed|Thu(?:rs)?|Fri|Sat|Sun|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept?|Oct|Nov|Dec|usw|Uds?|\\p{L}{3,20}str|[XVI]{2,6})"]
    /// After a number, and like those may end a sentence.
    private static let units = ["tbsp", "tsp", "hrs?", "mins?", "secs?", "yrs?", "wks?", "gal", "lbs?", "oz", "ft", "in", "mi", "qt", "pt", "yds?", "Std", "Min", "Sek", "Stk", "Tsd"]
    private static let germanMonths = ["Januar", "Jänner", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]
    private static let newSentence = #"\s+(?:(?:\[[^\[\]]*\]|<[^<>]*>)\s*)*["'“”‘’(¿¡]*[\p{Lu}\p{Lt}\p{Lo}]"#

    private static let inner: NSRegularExpression = {
        let words = { (list: [String]) in #"(?<=\b(?:"# + list.joined(separator: "|") + "))" }
        return try! NSRegularExpression(pattern: [
            #"(?<=[\p{L}\p{N}])\.(?=[\p{Ll}\p{N}])"#,                                       // example.com, the first in "a.m."
            #"(?<=\b[AaPp]\.[Mm])\.(?=\s+(?:[A-Z]{1,4}T|UTC)\b)"#,                          // 8 a.m. ET
            #"(?<=\p{Lu})\.(?=\p{Lu})|(?<=\bPh)\.(?=D\b)"#,                                 // the first in "U.S."
            #"(?<=(?<![\p{L}\p{N}])[\p{Lu}&&[^I]])(?<!\b[AP]\.M)\.(?=\s+\p{Lu})"#,          // J. K. Rowling, U.S. Army
            #"(?<=[\p{L}\p{N}])\.(?=[–—-][\p{L}\p{N}])|(?<=\b[Nn]|[0-9])\.(?=\s?[ºª])"#,       // J.-P. Martin, Jun.–Aug., n.º 5, 5.º piso
            words(["z", "d", "p", "EE"]) + #"\.(?=\s?(?:B|h|e[xj]|UU)\.)"#,                  // the first in "z. B.", "d. h.", "p. ex." and "EE. UU."
            words(["z\\.\\s?B", "d\\.\\s?h", "p\\.\\s?e[xj]", "EE\\.\\s?UU"]) + #"\.(?=[\s,])"#,
            words(titles) + #"\.(?=\s)"#,
            words(beforeOrdinals.map { $0 + #"\s[0-9]{1,2}(?:\.[0-9]{1,2})?"# }) + #"\.(?=\s+\p{Lu})"#,
            words(beforeNumbers) + #"\.(?=\s*\p{N})"#,
            "(?<=" + mayEndSentences.joined(separator: "|") + #")\.(?!"# + newSentence + ")",
            #"(?<=[0-9]\s?(?:sq\.?\s?)?(?:"# + units.joined(separator: "|") + #"))\.(?!"# + newSentence + ")",      // 1 tsp. of salt, 90 sq. ft. each
            #"(?<=[0-9]\s?sq)\.(?=\s?\p{Ll})"#,
            #"(?<=(?<![\p{N}.,:])\p{N}{1,2})\.(?=\s+(?:\p{Ll}|(?:"# + germanMonths.joined(separator: "|") + #")\b))"#,   // am 3. März
        ].map { "(?:\($0))" }.joined(separator: "|"))
    }()
}
