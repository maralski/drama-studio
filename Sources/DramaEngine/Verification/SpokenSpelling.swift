// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// One spelling for what a script and a recognizer write differently and a
/// voice says the same, in the languages other than English that Ming speaks:
/// "14:05 Uhr" and "14 Uhr 5", "9 h" and "9 heures", "9시" and "아홉 시". Both
/// sides of a comparison are spelled this way, so it can't change which words
/// were said. ``WrittenForms`` does the same for English.
enum SpokenSpelling {
    /// `text`, folded to lower case, in the one spelling. German writes "3."
    /// for both "third" and a three that ends a sentence, so `ordinals` reads
    /// it as "third" before a word, and a comparison tries it both ways.
    static func unified(_ text: String, language: String, ordinals: Bool = false) -> String {
        var text = withRanges(text, language: language)
        for (pattern, spoken) in (rules[language] ?? []) + (ordinals && language == "de" ? germanOrdinals : []) {
            text = pattern.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: spoken)
        }
        switch language {
        case "zh", "ja": return withDigits(text)
        case "ko": return withKoreanNumerals(text)
        default: return text
        }
    }

    /// Chinese and Japanese in Latin letters, as they sound: a recognizer often
    /// writes a word in other characters than the script, 溜まって for たまって or
    /// 播打 for 拨打. Korean as it is, since only its spaces vary. Nil for a
    /// language where the words themselves have to match.
    static func reading(_ text: String, language: String) -> String? {
        switch language {
        case "zh": return text.applyingTransform(.mandarinToLatin, reverse: false)?.filter { !$0.isWhitespace }
        case "ja":
            // The tokenizer reads these two in their formal way.
            let text = text.replacingOccurrences(of: "明日", with: "あした").replacingOccurrences(of: "私", with: "わたし")
            let whole = CFRange(location: 0, length: text.utf16.count)
            let tokenizer = CFStringTokenizerCreate(nil, text as CFString, whole, kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)!
            var latin = ""
            while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
                let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
                latin += CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String
                    ?? (text as NSString).substring(with: NSRange(location: range.location, length: range.length))
            }
            return latin
        case "ko": return text
        default: return nil
        }
    }

    // MARK: - Ranges and scores

    private static let range = try! NSRegularExpression(
        pattern: #"(?<![\p{Latin}\p{N}.,:/~〜～–-])([1-9][0-9]{0,3})(:[0-5][0-9])?(\s?(?:[年月日号時时点度%％년월일시도]|(?:h|[Uu]hr)\b))?(\s?[~〜～–]\s?|-)([1-9][0-9]{0,3})(:[0-5][0-9])?(?![0-9:/~〜～–-]|[.,][0-9])(\s?[\p{L}%％])?"#)
    private static let scores: [String: (NSRegularExpression, String)] = [
        "zh": (try! NSRegularExpression(pattern: #"(?<=(?:比分|比数|比數)\p{L}{0,3})([0-9]{1,3})\s?[-–:：比]\s?([0-9]{1,3})(?![0-9:-])"#), "比"),
        "ja": (try! NSRegularExpression(pattern: #"(?<=(?:スコア|得点)\p{L}{0,3})([0-9]{1,3})\s?[-–:：対]\s?([0-9]{1,3})(?![0-9:-])"#), "対"),
        "ko": (try! NSRegularExpression(pattern: #"(?<=(?:점수|스코어)\p{L}{0,2}\s{0,2})([0-9]{1,3})\s?[-–:：대]\s?([0-9]{1,3})(?![0-9:-])"#), " 대 "),
        "de": (try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}.,:/–-]|[Pp]salm )([0-9]{1,2}):([0-9])(?![\p{N}:/–-]|[.,][0-9])|(?<=\b(?:endete|endet|gewann|gewannen|gewinnt|gewonnen|verlor|verloren|stand|steht|führt|führen)\s(?:mit\s)?)([0-9]{1,2})-([0-9]{1,2})(?![\p{N}:/–-]|[.,][0-9])"#, options: .caseInsensitive), " zu "),
        "fr": (try! NSRegularExpression(pattern: #"(?<=\b(?:gagné|gagnent|gagne|perdu|score de|score est de|mènent|mène|battu|terminé)\s(?:par\s)?)([0-9]{1,2})-([0-9]{1,2})(?![\p{N}:/–-]|[.,][0-9])"#, options: .caseInsensitive), " à "),
        "es": (try! NSRegularExpression(pattern: #"(?<=\b(?:gan[oó]|ganaron|ganan|ganado|perdi[oó]|perdieron|perdido|marcador es|marcador fue|termin[oó]|acab[oó]|empataron|quedaron)\s(?:por\s)?)([0-9]{1,2})-([0-9]{1,2})(?![\p{N}:/–-]|[.,][0-9])"#, options: .caseInsensitive), " a "),
    ]
    /// What follows a range that has a plain hyphen, such as 3-5天. Without one, 3-2 is a score.
    private static let counted = ["zh": "天日年月周岁歲页頁个個人元块塊度点點时時分秒级名位次倍米公千小厘毫平%％届条章节", "ja": "日年月週歳才ペ頁個人円度時分秒階名回倍キメセ%％つ枚本冊章", "ko": "일년월주세살쪽페개명원도시분초층권배%％장"]

    /// 3-5天, 9:00〜18:00 and "3–5 Tage" with the word that is said between the two numbers. ``MingWording`` gives Ming the same words.
    /// A plain hyphen may also stand in a subtraction, a telephone number, a model such as 737-800 or a name such as 24-7, so it
    /// needs more evidence than the other dashes. What isn't surely a range or a score stays as it is.
    static func withRanges(_ text: String, language: String) -> String {
        guard let to = ["zh": "到", "ja": "から", "ko": "에서 ", "de": " bis ", "fr": " à ", "es": " a "][language] else { return text }
        var text = text
        if let (pattern, word) = scores[language] {
            text = EngineWording.replacing(pattern, in: text) { groups in groups[1...].compactMap { $0 }.joined(separator: word) }
        }
        return EngineWording.replacing(range, in: text) { groups in
            let first = Int(groups[1]!)!, last = Int(groups[5]!)!, dash = groups[4]!.trimmingCharacters(in: .whitespaces), next = groups[7] ?? ""
            let isTime = groups[2] != nil && groups[6] != nil, rises = first < last
            let isRange = if "~〜～".contains(dash) || isTime { true }
                else if let counted = counted[language] { groups[3] != nil || rises && (dash == "–" || next.last.map(counted.contains) ?? false) }
                else if dash == "–" { rises }
                // 90-120 and 1939-1945, not 91-234 or 737-800.
                else { rises && ![9, 7].contains { $0 == first && last == 11 } && (first < 100 ? last <= 2 * max(first, 50) : first > 1000 && last < 2100) }
            return isRange ? "\(groups[1]!)\(groups[2] ?? "")\(groups[3] ?? "")\(to)\(groups[5]!)\(groups[6] ?? "")\(next)" : nil
        }
    }

    // MARK: - The rules

    private typealias Rules = [(String, String)]
    private static func table(_ rules: Rules) -> [(NSRegularExpression, String)] {
        rules.map { (try! NSRegularExpression(pattern: $0), $1) }
    }
    /// 1.299,50, 1 299,50 and Whisper's 1,299 as 1299.50 and 1299, and a telephone number, which starts with 0, as its digits whatever the groups.
    private static let numbers: Rules = [
        (#"(?<=(?<![0-9.,])0[0-9 /-]{1,16})[ /-](?=[0-9])"#, ""), (#"(?<=(?<![0-9.,])0(?=[0-9]{2})[0-9]{0,16})(?=[0-9])"#, " "),
        (#"(?<=[0-9])\.(?=[0-9]{3}(?![0-9]))|(?<=(?<![0-9.,])[1-9][0-9]{0,2}(?:[ ,][0-9]{3}){0,3})[ ,](?=[0-9]{3}(?![0-9]))"#, ""), (#"(?<=[0-9]),(?=[0-9])"#, "."),
    ]
    /// Spaces next to a Chinese or Japanese character, which a recognizer sets as it likes: "9 點 30 分".
    private static let spaces: Rules = [(#"(?<![\p{Latin}0-9])\s+|\s+(?![\p{Latin}0-9])"#, "")]
    /// 1,299 as 1299.
    private static let thousandCommas: Rules = [(#"(?<=[0-9]),(?=[0-9]{3}(?![0-9]))"#, "")]
    /// "€ 3.50", "3.50 euros" and "3 euros and 50 cents" as "3 euros 50", and "50 cents" as "0 euros 50".
    private static func euros(_ word: String) -> Rules {
        [(#"€\s?([0-9]+(?:\.[0-9]+)?)"#, "$1 €"), (#"€|\beuros?\b"#, " \(word) "), (#"([0-9]+)\.([0-9]{2})\s+"# + word, "$1 \(word) $2"),
         (word + #"\s+(?:(?:und|et|con|y)\s+)?([0-9]{1,2})\s+(?:cents?|centimes?|c[ée]ntimos?)\b"#, "\(word) $1"),
         (#"(?<![0-9.,])([0-9]{1,2})\s+(?:cents?|centimes?|c[ée]ntimos?)\b"#, "0 \(word) $1")]
    }
    /// The hyphen that is a number's sign in Chinese, Japanese or Korean. Before degrees or a percentage it is one, but in the
    /// range 3度-5度. Before any other number it is one only where a number can start: 2020年-2025年 and 歼-20 have none.
    static let sign = #"(?:(?<![\p{Latin}\p{N}/)）°℃℉%％−-]|[0-9][.,:]|[0-9]\s?(?:[度도]|摄氏度|攝氏度|华氏度|華氏度))[−-](?=[0-9]+(?:\.[0-9]+)?\s?(?:[度도°℃℉%％]|摄氏|攝氏|华氏|華氏|パーセント|퍼센트))"#
        + #"|(?:(?<![^\s,，、。;；:：(（「『“"'=~〜～])(?<![0-9][,:\s])|(?<=[是为為到至约約从從はがを]|余额|餘額|残高|잔액))[−-](?=[0-9]))"#
    /// The word for a sign, which the spelled-out numbers of the other languages have, and in place of the word for "below zero".
    private static func minus(_ word: String, belowZero: String) -> Rules {
        [(sign, word), (belowZero + #"\s?(?=[0-9〇零一二三四五六七八九十영일이삼사오육칠팔구십])"#, word)]
    }
    /// One temperature or percentage to another, as the first number, the word for "to" and the second.
    private static func degreeRange(_ to: String, _ others: String) -> Rules {
        [(#"(?<=[0-9])\s?(?:摄氏度|[度도]|°\s?c?)\s?(?:[~〜–-]|"# + others + #")\s?(?=[0-9]+(?:\.[0-9]+)?\s?(?:[度도°]|摄氏))"#, to),
         (#"(?<=[0-9])\s?(?:"# + others + #")\s?(?=[0-9]+(?:\.[0-9]+)?\s?(?:[度도°]|摄氏))"#, to)]
    }
    /// What stands before a date without a year, as in "am 24.12.".
    static let beforeGermanDate = #"\b(?:[Aa]m|[Vv]om|[Bb]is(?: zum)?|[Zz]um|[Dd]e[nmr]|[Aa]b|[Ss]eit|[Uu]nd|[Oo]der|[Mm]ontag|[Dd]ienstag|[Mm]ittwoch|[Dd]onnerstag|[Ff]reitag|[Ss]amstag|[Ss]onntag),? "#
    /// What stands after one, as in "24.12. bis 3.1.".
    static let afterGermanDate = #"\s(?:bis|um|ab)\s"#
    /// A unit after a number, in full.
    private static func units(_ names: KeyValuePairs<String, String>) -> Rules { names.map { (#"(?<=[0-9])\s?(?:"# + $0 + #")(?![\p{Latin}\p{N}/'])\.?"#, " \($1)") } }
    /// The words that stand for each other, as the last one.
    private static func words(_ names: KeyValuePairs<String, String>) -> Rules { names.map { (#"(?<!\p{L})(?:"# + $0 + ")", $1) } }
    /// 24.12.2026 with the month's name, and in German 24.12. beside a word that goes with a date.
    private static func dates(_ separator: String, _ months: String, joined: (String) -> String) -> Rules {
        months.split(separator: " ").enumerated().flatMap { month, name in
            let number = separator + "0?\(month + 1)" + separator, first = #"(?<=(?<![0-9.,/])[0-9]{1,2})"#
            let withYear = (first + number + #"(?=[0-9]{4}(?![0-9]))"#, joined(String(name)))
            guard separator != "/" else { return [withYear] }
            return [withYear, (#"(?<="# + beforeGermanDate + "[0-9]{1,2})" + number + #"(?=\s|$)"#, joined(String(name))),
                    (first + number + "(?=" + afterGermanDate + ")", joined(String(name)))]
        }
    }

    private static let rules: [String: [(NSRegularExpression, String)]] = [
        "de": table([(#"(?<=[0-9]\.)(?=\p{L}{3})"#, " ")] + dates(#"\."#, "januar februar märz april mai juni juli august september oktober november dezember") { ". \($0) " } + numbers + euros("euro") + [
            (#"(?<![0-9.:])([0-9]{1,2})[.:]([0-9]{2})\s*uhr\b|(?<![0-9.:])([0-9]{1,2}):([0-9]{2})(?![0-9:])"#, "$1$3 uhr $2$4"),
            (#"\bein uhr\b"#, "1 uhr"), (#"\buhr 00\b"#, "uhr"), (#"(?<=[0-9])\s+uhr(?= bis [0-9]{1,2} uhr)"#, ""), (#"(?<=[0-9])\s?:\s?(?=[0-9])"#, " zu "), ("%", " prozent "), (#"°\s?c\b"#, " grad celsius "),
        ] + units(["km/h": "kilometer pro stunde", "km": "kilometer", "cm": "zentimeter", "mm": "millimeter", "m2": "quadratmeter", "m3": "kubikmeter", "m": "meter",
                   "kg": "kilogramm", "g": "gramm", "l": "liter", "min": "minuten", "std": "stunden", "sek": "sekunden"])
          + words([#"stundenkilometer\b|kilometern? (?:die|in der) stunde\b"#: "kilometer pro stunde", #"kilo\b"#: "kilogramm", #"mio\."#: "millionen", #"mrd\."#: "milliarden",
                   #"dr\."#: "doktor", #"prof\."#: "professor", #"nr\."#: "nummer", #"st\."#: "sankt", #"ca\."#: "circa", #"usw\."#: "und so weiter", #"bzw\."#: "beziehungsweise",
                   #"inkl\."#: "inklusive", #"zzgl\."#: "zuzüglich", #"ggf\."#: "gegebenenfalls", #"evtl\."#: "eventuell", #"vgl\."#: "vergleiche", #"bspw\."#: "beispielsweise",
                   #"hr\."#: "herr", #"z\.\s?b\."#: "zum beispiel", #"d\.\s?h\."#: "das heisst"]) + [(#"(?<=\p{L})str\."#, "strasse")]),
        "fr": table(dates("/", "janvier février mars avril mai juin juillet août septembre octobre novembre décembre") { " \($0) " } + numbers + euros("euros") + [
            (#"(?<![0-9.:])([0-9]{1,2})\s?(?:h|heures?|:)\s?([0-9]{2})(?![0-9:])"#, "$1 heures $2"), (#"(?<=[0-9])\s?h\b|\bheure\b"#, " heures"),
            (#"\bheures et demie?\b"#, "heures 30"), (#"\bheures et quart\b"#, "heures 15"),
            (#"\bheures (?:et )?([0-9]{1,2})\s?min(?:utes?)?\b"#, "heures $1"), (#"\bheures 00\b"#, "heures"),
            (#"(?<=[0-9])(?:-|\s?à\s?)(?=[0-9])"#, " a "), (#"%|\bpourcents?\b"#, " pour cent "), (#"°\s?c\b"#, " degrés celsius "),
            (#"(?<=[0-9])\s?(?:[eè]me|nde?)\b"#, "e"), (#"\b1[eè]re\b|\bpremi[eè]re\b"#, "1re"), (#"\bpremier\b"#, "1er"),
        ] + "deux trois quatr cinqu six sept huit neuv dix onz douz treiz quatorz quinz seiz".split(separator: " ").enumerated().map { ("\\b\($1)i[eè]me\\b", "\($0 + 2)e") }
          + units(["km/h": "kilometres heure", "km": "kilometres", "cm": "centimetres", "mm": "millimetres", "m2": "metres carrés", "m3": "metres cubes", "m": "metres",
                   "kg": "kilogrammes", "g": "grammes", "l": "litres", "min": "minutes"])
          + words([#"kilom[eè]tres?[ -](?:[aà] l' ?|par )? ?heures?\b"#: "kilometres heure", #"kilos?\b"#: "kilogrammes", #"m\.(?=\s)"#: "monsieur", #"mme\b\.?"#: "madame",
                   #"mlle\b\.?"#: "mademoiselle", #"dr\b\.?"#: "docteur", #"n°\s?(?=[0-9])"#: "numero ", #"p\.\s?ex\."#: "par exemple",
                   #"env\."#: "environ", #"av\."#: "avenue", #"bd\b\.?"#: "boulevard", #"et ?c[eé]t[eé]ra\b"#: "etc"])
          // "Apporter", "apportez" and "apportées" sound the same.
          + [(#"(?<=\p{L}{3})(?:er|ez|ée?s?)\b"#, "ez")]),
        "es": table(dates("/", "enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre") { " de \($0) de " } + [
            (#"(?<![0-9.:])([0-9]{1,2}):00(?= a [0-9])|(?<=[0-9] a )([0-9]{1,2}):00(?![0-9:])"#, "$1$2"),
            (#"(?<![0-9.:])([0-9]{1,2}):([0-9]{2})(?![0-9:])|(?<=\blas? )([0-9]{1,2})\.([0-9]{2})(?![0-9])"#, "$1$3 $2$4"),
        ] + numbers + euros("euros") + [
            (#"(?<=[0-9])\s?[°o](?:\s?c)?(?=\s?(?:[–-]|a)\s?[0-9]+\s?°)"#, ""), (#"(?<=[0-9])-(?=[0-9])"#, " a "), ("%", " por ciento "), (#"(?<=[0-9])\s?[°o]\s?c\b"#, " grados celsius "), (#"(?<![0-9])([0-9]{1,2})\.?(?:er|o|a)\b"#, "$1o"),
        ] + "primer segund tercer cuart quint sext s[eé]ptim octav noven d[eé]cim".split(separator: " ").enumerated().map { ("\\b\($1)[oa]\($1.hasSuffix("er") ? "?" : "")\\b", "\($0 + 1)o") }
          + units(["km/h": "kilometros por hora", "km": "kilometros", "cm": "centimetros", "mm": "milimetros", "m2": "metros cuadrados", "m3": "metros cubicos", "m": "metros",
                   "kg": "kilogramos", "g": "gramos", "l": "litros", "min": "minutos"])
          + words([#"kilos\b"#: "kilogramos", #"sr\b\.?"#: "señor", #"sra\b\.?"#: "señora", #"srta\b\.?"#: "señorita", #"dr\b\.?"#: "doctor", #"dra\b\.?"#: "doctora",
                   #"n\.\s?o\s?(?=[0-9])"#: "numero ", #"p\.\s?ej\."#: "por ejemplo", #"uds?\."#: "usted",
                   #"aprox\."#: "aproximadamente", #"av(?:da)?\."#: "avenida", #"p[aá]g\."#: "pagina", #"n[uú]m\."#: "numero", #"ee\.\s?uu\."#: "estados unidos",
                   #"etc\b\.?"#: "etcetera"])),
        "zh": table(minus("负", belowZero: "零下") + [("(?<=[0-9年月日号点度%])至(?=[0-9])", "到")] + degreeRange("到", "[到至]") + spaces + thousandCommas + [
            (#"([0-9]+(?:\.[0-9]+)?)\s?%"#, "百分之$1"), (#"([0-9]+(?:\.[0-9]+)?)\s?°\s?c\b"#, "$1摄氏度"),
            (#"(?<![0-9:])([0-9]{1,2}):([0-9]{2})(?![0-9:])"#, "$1点$2"), ("(?<=[0-9][点點])00分?(?![0-9])", ""), ("[点點]半", "点30"), (#"((?:[点點]|[0-9]\.)(?:[0-9]{1,2}|[零一二三四五六七八九十]{1,3}))分(?![钟鐘])"#, "$1"),
            ("[两兩]", "二"),
        ] + units(["km|千米": "公里", "kg|千克": "公斤", "cm": "厘米", "m2": "平方米", "m": "米"])),
        "ja": table(minus("マイナス", belowZero: "氷点下") + degreeRange("から", "から") + spaces + thousandCommas + [
            ("%", "パーセント"), (#"(?<![0-9:])([0-9]{1,2}):([0-9]{2})(?![0-9:])"#, "$1時$2分"), ("(?<=[0-9]時)00分", ""), ("時半", "時30分"), (#"¥\s?([0-9]+)"#, "$1円"), ("摂氏", ""), (#"(?<=[0-9])\s?°\s?c(?!\p{Latin})"#, "度"),
        ] + units(["km|キロメートル": "キロ", "kg|キログラム": "キロ", "cm": "センチ", "m2": "平方メートル", "m": "メートル"])),
        "ko": table(minus("마이너스 ", belowZero: "영하") + degreeRange("에서 ", "에서") + thousandCommas + [
            ("%|프로(?!\\p{L})", "퍼센트"), (#"(?<![0-9:])([0-9]{1,2}):([0-9]{2})(?![0-9:])"#, "$1시 $2분"), ("(?<=[0-9]시) 00분", ""), (#"시\s?반(?=에|이|은|까지|부터|쯤|\P{L}|$)"#, "시 30분"), (#"₩\s?([0-9]+)"#, "$1원"), (#"섭씨\s?"#, ""), (#"(?<=[0-9])\s?°\s?c(?!\p{Latin})"#, "도"),
        ] + units(["km": "킬로미터", "kg": "킬로그램", "cm": "센티미터", "m2": "제곱미터", "m": "미터"]) + [(#"[0-9]+(?:\.[0-9]+)?"#, " $0 ")]),
    ]

    /// "dritten" and "3." before a word as "3te".
    private static let germanOrdinals: [(NSRegularExpression, String)] = table((1...99).compactMap { number in
        let stem = [1: "erst", 3: "dritt", 7: "siebt", 8: "acht"][number]
            ?? WordCoverage.spellOut(NSNumber(value: number), locale: Locale(identifier: "de"))?.replacingOccurrences(of: "\u{AD}", with: "").appending(number < 20 ? "t" : "st")
        return stem.map { (#"\b"# + $0.replacingOccurrences(of: "ß", with: "ss") + #"e[nrsm]?\b"#, "\(number)te") }
    } + [(#"(?<![0-9.,])([0-9]{1,2})\.(?=\s+\p{L})"#, "$1te")])

    /// 一九九八 as 1998: two or more digits in a row that no 十 or 百 makes a number of.
    private static let characterDigits = try! NSRegularExpression(pattern: "(?<![十百千万億亿])[〇零一二三四五六七八九]{2,}(?![十百千万億亿])")
    private static func withDigits(_ text: String) -> String {
        WordCoverage.replacing(characterDigits, in: text) { run in
            String(run.map { Character(String(Array("零一二三四五六七八九").firstIndex(of: $0) ?? 0)) })
        }
    }

    /// Before these counters a number up to 99 is read in Korean's own
    /// numerals. 개월 (months) and 번 (a number or a time) take the others.
    private static let koreanCount = try! NSRegularExpression(pattern: #"(?<![0-9.,])([1-9][0-9]?)\s?(?=시|살|개(?!월)|명|마리|잔|권|번째|달|병)"#)
    private static func withKoreanNumerals(_ text: String) -> String {
        let tens = ["", "열", "스물", "서른", "마흔", "쉰", "예순", "일흔", "여든", "아흔"], ones = ["", "한", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉"]
        return WordCoverage.replacing(koreanCount, in: text) { digits in
            Int(digits).map { $0 == 20 ? "스무 " : tens[$0 / 10] + ones[$0 % 10] + " " }
        }
    }
}
