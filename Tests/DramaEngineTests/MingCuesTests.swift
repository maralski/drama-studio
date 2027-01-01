// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class MingCuesTests: XCTestCase {
    func testReactionCuesBecomeMingTags() {
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[laughs]"), .tag("[Laughter]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[chuckles]"), .tag("[Laughter]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[sighs]"), .tag("[Sigh]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[coughs]"), .tag("[Cough]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[breathes heavily]"), .tag("[Breathing]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[gasps]"), .tag("[Surprise-ah]"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[ Laughs ]"), .tag("[Laughter]"), "spacing and case do not matter")
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[laughs nervously]"), .tag("[Laughter]"), "leading words decide")
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[Laughter]"), .tag("[Laughter]"), "a typed Ming tag passes through")
    }

    /// What the user sees and the takes keep is the script as written.
    /// Each of these was misread at most or all of six attempts as it is written, and read as it is given here.
    func testAHyphenIsAMinusOnlyWhereANumberCanHaveOne() {
        for (language, script, given) in [
            ("zh", "今天5℃-10℃。", "今天5到10摄氏度。"), ("zh", "昨天3度，-5度是今天。", "昨天3度，负5度是今天。"), ("zh", "3月气温-5度。", "3月气温负5度。"), ("zh", "余额是-50元。", "余额是负50元。"),
            ("zh", "歼-20战斗机很快。", "歼-20战斗机很快。"), ("zh", "2020年-2025年很忙。", "2020年到2025年很忙。"), ("zh", "今天气温是3度-5度。", "今天气温是3度到5度。"),
            ("ja", "アポロ-11号は月に行った。", "アポロ-11号は月に行った。"), ("ja", "気温は5℃-10℃です。", "気温は5から10度です。"),
            ("ko", "누리호-3호가 발사되었다.", "누리호-3호가 발사되었다."), ("ko", "오늘은 -5도입니다.", "오늘은 마이너스 5도입니다."), ("ko", "기온은 5℃~10℃입니다.", "기온은 5에서 10도입니다."),
            ("es", "Hace 5°-10°C hoy.", "Hace 5 a 10 grados Celsius hoy."),
            ("de", "Siehe Kapitel 3.2.", "Siehe Kapitel 3.2."), ("de", "Ich komme am 3.2.", "Ich komme am 3. Februar."), ("de", "Montag, 3.2. um acht.", "Montag, 3. Februar um acht."),
        ] { XCTAssertEqual(EngineWording.ming(script, language: language), [given]) }
    }

    func testRangesAreGivenWithTheirWord() {
        for (language, script, given) in [
            ("zh", "这个需要3-5天。", "这个需要3到5天。"), ("zh", "营业时间是9:00-18:00。", "营业时间是九点到十八点。"), ("zh", "请翻到第10-12页。", "请翻到第10到12页。"), ("zh", "票价是50～80元。", "票价是50到80元。"),
            ("ja", "配送に3〜5日かかります。", "配送に3から5日かかります。"), ("ja", "営業時間は9:00〜18:00です。", "営業時間は9時から18時です。"), ("ja", "2020年〜2025年に住んでいました。", "2020年から2025年に住んでいました。"),
            ("ko", "배송에 3~5일 걸립니다.", "배송에 3에서 5일 걸립니다."), ("ko", "영업시간은 9:00~18:00입니다.", "영업시간은 9시에서 18시입니다."),
            ("de", "Die Lieferung dauert 3–5 Tage.", "Die Lieferung dauert 3 bis 5 Tage."), ("de", "Wir haben von 9:00–18:00 Uhr geöffnet.", "Wir haben von 9:00 bis 18:00 Uhr geöffnet."), ("de", "Lesen Sie die Seiten 10-12.", "Lesen Sie die Seiten 10 bis 12."),
            ("fr", "La livraison prend 3–5 jours.", "La livraison prend 3 à 5 jours."), ("fr", "Le magasin est ouvert de 9 h–18 h.", "Le magasin est ouvert de 9 h à 18 h."), ("fr", "Ils ont gagné 3-2 hier soir.", "Ils ont gagné 3 à 2 hier soir."),
            ("zh", "昨晚的比分是3-2。", "昨晚的比分是3比2。"), ("ja", "昨日のスコアは3-2でした。", "昨日のスコアは3対2でした。"), ("ko", "어제 점수는 3-2였습니다.", "어제 점수는 3 대 2였습니다."),
            ("ja", "試合は10-12時です。", "試合は10から12時です。"), ("ko", "경기는 3-5일에 열립니다.", "경기는 3에서 5일에 열립니다."), ("de", "Bayern gewann mit 3-2.", "Bayern gewann mit 3 zu 2."),
            ("de", "Das Spiel endete 3:2.", "Das Spiel endete 3 zu 2."), ("de", "Das Spiel endete 3-2.", "Das Spiel endete 3 zu 2."),
            ("es", "La entrega tarda 3–5 días.", "La entrega tarda 3 a 5 días."), ("es", "Ganaron 3-2 anoche.", "Ganaron 3 a 2 anoche."),
        ] { XCTAssertEqual(EngineWording.ming(script, language: language), [given]) }
        for (language, script) in [("zh", "请拨打电话555-0199。"), ("ja", "電話は03-1234-5678です。"), ("ja", "3-2です。"), ("de", "Der Zug fährt um 14:05 Uhr."),
                                   ("zh", "8 - 5等于3。"), ("ja", "ボーイング737-800型機。"), ("fr", "Calculez 8 - 5."), ("es", "Calcula 3 - 5 = -2."), ("de", "Rechne 3 - 5 aus."), ("de", "Die Boeing 737-800 landet."),
                                   ("fr", "Le Boeing 737-800 atterrit."), ("de", "Wir haben 24-7 geöffnet."), ("fr", "Ouvert 24-7."), ("es", "El 11-9 cambió el mundo."), ("de", "Der Saal 3-2 ist frei."), ("de", "Psalm 23:4 lesen."),
                                   ("es", "Llame al 91-234."), ("fr", "La loi 49-3 est passée."), ("de", "Die Formel 4-4-2 gewinnt."), ("de", "Rufen Sie 555-1234 an."), ("fr", "Appelez le 555-1234."), ("es", "Nació el 2026-10-05.")] {
            XCTAssertEqual(EngineWording.ming(script, language: language), [script])
        }
    }

    func testLongNumbersAndAmountsAreSpelledOutInOtherLanguages() {
        func check(_ language: String, _ pairs: [(String, String)], file: StaticString = #filePath, line: UInt = #line) {
            for (script, given) in pairs { XCTAssertEqual(EngineWording.ming(script, language: language), [given], file: file, line: line) }
        }
        check("zh", [("去年有35000人参加。", "去年有三万五千人参加。"), ("价格是1299元。", "价格是一千二百九十九元。"), ("这座桥长1,200米。", "这座桥长一千二百米。"), ("共1003元", "共一千零三元"),
                          ("他1998年出生。", "他1998年出生。"), ("公司有350名员工。", "公司有三百五十名员工。"), ("请拨打13800138000。", "请拨打13800138000。"), ("型号A1200", "型号A1200"),
                     ("这件大衣打八折后是680元。", "这件大衣打八折后是六百八十元。"), ("我住在302房间。", "我住在三零二房间。"), ("他住在12楼1205室。", "他住在12楼一二零五室。"), ("今天气温-5℃。", "今天气温零下5摄氏度。"), ("增长率是-15%。", "增长率是负百分之十五。"), ("今年的销售额增长了15%。", "今年的销售额增长了百分之十五。"),
                     ("约12.5%的人反对。", "约百分之十二点五的人反对。"), ("明天最高气温35℃。", "明天最高气温35摄氏度。"),
                     ("会议改到上午10:30。", "会议改到上午十点三十分。"), ("飞机14:05起飞，2:00到。", "飞机十四点零五分起飞，两点到。")])
        check("ja", [("会場には千二百人がいました。", "会場には1200人がいました。"), ("会議は10:30に始まり、09:05に終わります。", "会議は10時30分に始まり、9時5分に終わります。"), ("二千五百円です。", "2500円です。"), ("この服は三千円です。", "この服は三千円です。"), ("千葉に行きます。", "千葉に行きます。"),
                     ("家賃は15,000円です。", "家賃は1万5000円です。"), ("150,000円", "15万円"), ("この服は3,500円です。", "この服は3500円です。"),
                     ("今日の最高気温は32℃です。", "今日の最高気温は32度です。"), ("今日の気温は-5℃です。", "今日の気温はマイナス5度です。"), ("残高は−50ユーロです。", "残高はマイナス50ユーロです。"),
                     ("電話は03-1234-5678です。", "電話は03-1234-5678です。")])
        check("de", [("Das kostet 1.299,99 € im Laden.", "Das kostet eintausendzweihundertneunundneunzig Euro und 99 Cent im Laden."), ("Das Rad kostet 1299 €.", "Das Rad kostet eintausendzweihundertneunundneunzig Euro."), ("Der Computer kostet 899 €.", "Der Computer kostet achthundertneunundneunzig Euro."),
                     ("Die Stadt hat 1.250.000 Einwohner.", "Die Stadt hat eine Million zweihundertfünfzigtausend Einwohner."), ("Er zahlt 35 € im Jahr 1998.", "Er zahlt 35 € im Jahr 1998."),
                     ("Der Umsatz stieg um 3,5 Mio. Euro.", "Der Umsatz stieg um 3,5 Millionen Euro."), ("Sie wohnt in der Hauptstr. 12.", "Sie wohnt in der Hauptstraße 12."),
                     ("Es sind 30 ℃.", "Es sind 30 °C."), ("Ein Dollar kostet ca. 0,92 €.", "Ein Dollar kostet ca. 92 Cent."),
                     ("Die Sitzung ist am 12.3. um 10:30 Uhr.", "Die Sitzung ist am 12. März um 10:30 Uhr."), ("Er kam am 03.05.2026.", "Er kam am 3. Mai 2026."), ("Version 12.3 ist da.", "Version 12.3 ist da."), ("Das macht 20 € zzgl. Versand.", "Das macht 20 € zuzüglich Versand."),
                     ("Hr. Weber kommt heute später.", "Herr Weber kommt heute später.")])
        check("fr", [("Ce pantalon coûte 35,99 €.", "Ce pantalon coûte 35 euros et 99 centimes."), ("Il coûte 1 299,99 €.", "Il coûte mille deux cent quatre-vingt-dix-neuf euros et 99 centimes."), ("C'est 1,01 €.", "C'est 1 euro et 1 centime."), ("Il y avait env. 200 personnes dans la salle.", "Il y avait environ 200 personnes dans la salle."),
                     ("Il habite 12 av. Victor Hugo à Paris.", "Il habite 12 avenue Victor Hugo à Paris."), ("Prenez des fruits, p. ex. des pommes.", "Prenez des fruits, par exemple des pommes.")])
        check("es", [("Mi oficina está en el 3.er piso.", "Mi oficina está en el tercer piso."), ("Cuesta 35,99 €.", "Cuesta 35 euros con 99 céntimos."), ("La ciudad tiene 1.250.000 habitantes.", "La ciudad tiene un millón doscientos cincuenta mil habitantes."),
                     ("Hace 30 °C en la calle.", "Hace 30 grados Celsius en la calle."), ("Hoy hace -5 °C.", "Hoy hace menos 5 grados Celsius."), ("El Dr. Molina vive en el 5.º piso.", "El Dr. Molina vive en el quinto piso."),
                     ("Es la 2ª puerta.", "Es la segunda puerta."), ("Estamos a 5º bajo cero.", "Estamos a 5º bajo cero."), ("El n.º 5 es mío.", "El número 5 es mío."), ("Un dólar vale aprox. 0,92 €.", "Un dólar vale aproximadamente 92 céntimos."),
                     ("Vive en la avda. de América.", "Vive en la avenida de América."), ("La fruta, p. ej. la manzana, es sana.", "La fruta, por ejemplo la manzana, es sana."),
                     ("Véase la pág. 12 del libro.", "Véase la página 12 del libro."), ("El Sr. Gómez y la Sra. López viven aquí.", "El señor Gómez y la señora López viven aquí.")])
        check("ko", [("이 옷은 35,000원입니다.", "이 옷은 35,000원입니다."), ("회의는 10:30에 시작해서 12:00에 끝납니다.", "회의는 10시 30분에 시작해서 12시에 끝납니다."), ("기온이 30°C까지 올라갔습니다.", "기온이 30도까지 올라갔습니다."), ("오늘 기온은 -5°C입니다.", "오늘 기온은 영하 5도입니다."),
                     ("3-5개를 샀습니다.", "3에서 5개를 샀습니다.")])
    }

    /// Ming's opening sentence describes or names the voice, so it has no emotion.
    func testAnEmotionTheOpeningSentenceCannotTakeIsNamed() throws {
        let text = "It is over. Go away."
        let clip = try MingVoiceEncoding(transcript: "Hi.", sampleCount: 3528, latents: Array(repeating: 0, count: 64), speakerEmbedding: Array(repeating: 0, count: 192))
        XCTAssertEqual(try MingPlan(SpeechRequest(text: "[furious, barely holding it together] " + text)).notices, [.unsupportedCue("[furious, barely holding it together]")])
        XCTAssertEqual(try MingPlan(SpeechRequest(text: text, note: "much angrier")).notices, [.unsupportedCue("[much angrier]")])
        XCTAssertEqual(try MingPlan(SpeechRequest(text: text, note: "softer")).notices, [.unsupportedNote("softer")])
        let voice = ReferenceVoice(name: "Ann", transcript: "Hi.", encodings: [.ming(reference: clip)])
        XCTAssertEqual(try MingPlan(SpeechRequest(text: text, references: [voice], note: "much angrier")).notices, [], "a cloned voice leaves it room")
    }

    func testWhatMingMisreadsIsSpelledOutOnlyInItsOwnText() throws {
        let said = [
            "The train leaves at 14:05 today.": "The train leaves at fourteen oh five today.",
            "Wake me at 9:05 a.m., please.": "Wake me at nine oh five AM, please.",
            "It ended at 20:07.": "It ended at twenty oh seven.",
            "Prof. Lee asked Sen. White.": "Professor Lee asked Senator White.",
            "The dept. store on Main St. is closed.": "The department store on Main Street is closed.",
            "He lives on 5th St.": "He lives on 5th Street.",
            "It is approx. 5 miles along Park Rd.": "It is approximately 5 miles along Park Road.",
            "He lives at 221B Baker Street.": "He lives at two hundred twenty-one B Baker Street.",
            "He lives in apt. 4B on the 2nd floor.": "He lives in apartment four B on the 2nd floor.",
            "Mix 250 ml of milk with 2 tbsp of honey.": "Mix 250 ml of milk with 2 tablespoons of honey.",
            "Add 1/2 tsp. of salt and 1 tbsp of oil.": "Add 1/2 teaspoon of salt and 1 tablespoon of oil.",
            "We flew for 6 hrs at 30,000 ft.": "We flew for 6 hours at 30,000 feet.",
            "The board is 1 ft long and 10 in wide.": "The board is 1 foot long and 10 inches wide.",
            "The flat is 1,200 sq. ft. in size.": "The flat is 1,200 square feet in size.",
            "We meet Mon. at 3 in Rm. 12.": "We meet Monday at 3 in Room 12.",
            "Come on Sat 10 Jan.": "Come on Saturday 10 January.",
            "Sat down, he said nothing.": "sat down, he said nothing.",
            "The limit here is 65 mph.": "The limit here is 65 miles per hour.",
            "See Fig. 3 on p. 12.": "See Figure 3 on page 12.",
            "The bill came to $45, incl. tax.": "The bill came to $45, including tax.",
            "Turn left onto Hwy 101, then take exit 23A.": "Turn left onto Highway 101, then take exit twenty-three A.",
            "We're open Mon–Fri, 9–5.": "We're open Monday to Friday, 9–5.",
            "The pool is open Jun.–Aug. only.": "The pool is open June to August only.",
            "Her class is on Thu. at 3.": "Her class is on Thursday at 3.",
            "The film lasts 2h 15m.": "The film lasts 2 hours 15 minutes.",
            "Visit www.example.org/help now.": "Visit www dot example dot org slash help now.",
            "It costs £8.95 to send.": "It costs 8 pounds 95 to send.",
            "It costs £8.05 to send.": "It costs 8 pounds and 5 pence to send.",
            "It costs $1,299.05, or $20.50/month.": "It costs 1,299 dollars and 5 cents, or 20 dollars and 50 cents per month.",
            "A pen is $0.99 and a cup €1.00.": "A pen is 99 cents and a cup 1 euro.",
            "My number is 555-1234.": "My number is five five five, one two three four.",
            "It's -8°C in Oslo.": "It's minus 8°C in Oslo.",
            "The balance is −$5, not 5-10.": "The balance is minus $5, not 5-10.",
            "It takes 45 min. by car.": "It takes 45 minutes by car.",
            "WWII ended in 1945.": "World War Two ended in 1945.",
            "Come Sat. or Sun. and bring Jan.": "Come Saturday or Sunday and bring Jan.",
            "It opens in Jan.": "It opens in January.",
            "Turn it 5°-10° left.": "Turn it 5 to 10 degrees left.",
            "Heat it to 5°C–10°C.": "Heat it to 5 to 10 degrees Celsius.",
        ]
        for (script, words) in said {
            let chunk = try XCTUnwrap(MingPlan(SpeechRequest(text: script)).chunks.first)
            XCTAssertEqual(chunk.wording(attempt: 0), words)
            XCTAssertEqual([chunk.line, chunk.spoken.text], [script, script], "the takes and the word check keep the script's words")
        }
        for script in ["Ms. Chen lives on St. James Street.", "Wake me at 9:15 a.m., please.", "The score was 2:0 at 10:00.", "He asked his prof about the rep.",
                       "Buy a 60W bulb and a 12V battery.", "There were 10 in the box.", "The 5K run starts at 7.", "The Sun and the Mon met in 1990.",
                       "They raised $2.50 million at $3.50–$4.20 a share.", "The deal is worth $3.5M.", "Visit example.org/help now.",
                       "Expect 900-1200 people.", "Call (555) 010-4477 or 1-800-555-0142.", "Order 2 x 500 ml bottles.", "He earns $85k a year.",
                       "We orbit the Sun.", "Ask Jan.", "Between the Earth and Sun.", "Call (212)-555-0187 now."] {
            XCTAssertEqual(EngineWording.ming(script, language: "en"), [script])
        }
        XCTAssertEqual(try MingPlan(SpeechRequest(text: "Der Zug fährt heute um 14:05 Uhr ab.")).chunks.map(\.wordings), [["Der Zug fährt heute um 14:05 Uhr ab."]])
    }

    /// Apple's recognizer hears no wording of a price right for every price, however often the voice repeats it.
    func testARefusedPriceIsSaidAnotherWay() throws {
        let ways = [
            "The rent went up to $1,450.50.": ["The rent went up to 1,450 dollars and 50 cents.", "The rent went up to 1,450 dollars 50.", "The rent went up to $1,450.50."],
            "The sofa is £1,250.50, incl. tax.": ["The sofa is 1,250 pounds 50, including tax.", "The sofa is 1,250 pounds, 50 pence, including tax.", "The sofa is £1,250.50, including tax."],
            "The car is €4,200.05.": ["The car is 4,200 euros and 5 cents.", "The car is 4,200 euros, 5 cents.", "The car is €4,200.05."],
        ]
        for (script, wordings) in ways {
            let chunk = try XCTUnwrap(MingPlan(SpeechRequest(text: script)).chunks.first)
            let attempts = (0..<6).map { (text: chunk.wording(attempt: $0), guidance: MingSynthesizer.guidance(attempt: $0)) }
            XCTAssertEqual(attempts.prefix(3).map(\.text), wordings)
            for wording in wordings {
                XCTAssertEqual(Set(attempts.filter { $0.text == wording }.map(\.guidance)).count, 2, "each way has two attempts that differ")
            }
            XCTAssertEqual([chunk.line, chunk.spoken.text], [script, script])
        }
        for script in ["A pen is $0.99 and a cup €1.00.", "He lives at 221B Baker Street.", "Das kostet 1.299,99 € im Laden.", "It rained all day."] {
            XCTAssertEqual(try MingPlan(SpeechRequest(text: script)).chunks.map(\.wordings.count), [1], "\(script) has one way to say it")
        }
    }

    func testStylesLiftToEmotionsAndTheRestIsUnsupported() {
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[with bright eager excitement]"), .style("happy"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[heavy, deflated sadness]"), .style("sad"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[furious, barely holding it together]"), .style("angry"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[breathless and terrified]"), .style("fearful"))
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[icy calm]"), .unsupported)
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("[pause]"), .unsupported)
        XCTAssertEqual(SpeechEngineID.ming.cueSupport("<whisper>"), .unsupported)
        XCTAssertEqual(SpeechEngineID.drama3.cueSupport("[anything at all]"), .native)
    }

    func testEveryTagInTheTableIsOneMingSpells() {
        for case .tag(let tag) in MingCues.table.values {
            XCTAssertTrue(MingCues.tags.contains(tag), "\(tag) is not a Ming tag")
        }
        XCTAssertEqual(SpeechEngineID.ming.capabilities.cues, .fixed(MingCues.tags))
        XCTAssertEqual(MingCues.tags.count, 14)
    }

    func testTheWordCheckNeverExpectsAMingTagToBeSpoken() {
        for tag in MingCues.tags {
            XCTAssertEqual(DirectorsNote.spokenWords("Oh \(tag) no, really."), "Oh no, really.", tag)
            XCTAssertEqual(WordCoverage.expectedTokens("Oh \(tag) no.", locale: Locale(identifier: "en_US")),
                           WordCoverage.expectedTokens("Oh no.", locale: Locale(identifier: "en_US")), tag)
        }
    }

    func testTranslationSwapsTagsKeepsWordsAndReportsTheRest() {
        let translation = MingCues.translate(lines: ["[laughs] Oh no. [sighs] <whisper>not again</whisper> fine.", "[laughs nervously] Go [pause] now."], note: nil)
        XCTAssertEqual(translation.lines.map(\.text), ["[Laughter] Oh no. [Sigh] not again fine.", "[Laughter] Go now."])
        XCTAssertEqual(translation.lines.map { $0.style?.emotion }, [nil, nil])
        XCTAssertEqual(translation.notices, [.unsupportedCue("<whisper>"), .approximatedCue("[laughs nervously]", as: "[Laughter]"), .unsupportedCue("[pause]")])
    }

    func testAStyleHoldsForLaterSentencesUntilAnotherReplacesIt() {
        let translation = MingCues.translate(lines: ["[heavy, deflated sadness] It is over.", "Nothing left.", "[with bright eager excitement] Or is it? [icy calm] No."], note: nil)
        XCTAssertEqual(translation.lines.map { $0.style?.emotion }, [.sad, .sad, .happy])
        XCTAssertEqual(translation.lines.map(\.text), ["It is over.", "Nothing left.", "Or is it? No."])
        XCTAssertEqual(translation.notices, [.unsupportedCue("[icy calm]")])
    }

    func testANoteNamesTheEmotionAndWinsOverCues() {
        let directed = MingCues.translate(lines: ["[heavy, deflated sadness] It is over."], note: "much angrier, bite the words")
        XCTAssertEqual(directed.lines.map { $0.style?.emotion }, [.angry])
        XCTAssertEqual(directed.notices, [.unsupportedCue("[heavy, deflated sadness]")])
        let vague = MingCues.translate(lines: ["It is over."], note: "softer and warmer")
        XCTAssertEqual(vague.lines.map { $0.style?.emotion }, [nil])
        XCTAssertEqual(vague.notices, [.unsupportedNote("softer and warmer")])
    }

    func testSpeakerTagsPickTheSpeakerAndLeaveTheText() {
        let translation = MingCues.translate(lines: ["<|speaker:1|> [laughs] Hi there.", "<|speaker:0|> Hello."], note: nil)
        XCTAssertEqual(translation.lines.map(\.speaker), [1, 0])
        XCTAssertEqual(translation.lines.map(\.text), ["[Laughter] Hi there.", "Hello."])
        XCTAssertEqual(translation.notices, [])
    }

    func testCapabilitiesTableNamesBothEngines() {
        XCTAssertEqual(SpeechEngineID.drama3.capabilities.cues, .freeForm)
        XCTAssertTrue(SpeechEngineID.drama3.capabilities.history)
        XCTAssertFalse(SpeechEngineID.ming.capabilities.history)
        XCTAssertFalse(SpeechEngineID.ming.capabilities.passageTags)
        XCTAssertEqual(SpeechEngineID.ming.capabilities.samplesPerStep, 3528)
        XCTAssertEqual(SpeechEngineID.drama3.capabilities.samplesPerStep, 2048)
        XCTAssertEqual(SpeechEngineID.ming.capabilities.builtInVoices.count, 241)
        XCTAssertTrue(SpeechEngineID.ming.capabilities.builtInVoices.contains("US_Emma"))
        XCTAssertEqual(SpeechEngineID.ming.capabilities.languages, .only(["zh", "en", "ja", "ko", "de", "fr", "es"]))
    }

    /// Catches Chinese refused because the language recognizer names it with
    /// a script (`zh-Hans`, `zh-Hant`), and a language Ming does not speak
    /// passing the pre-flight, so the API answered 500 from the word check, or
    /// a stream failed after its 200, instead of a 400 that names the limit.
    func testOutlineTakesMingsLanguagesAndRefusesOthers() throws {
        for text in ["你好，今天天气很好。我们去公园散步吧。", "早安。今天天氣很好，我們去公園散步吧。", "Guten Morgen. Wie geht es dir heute?",
                     "Buenos días. ¿Cómo estás hoy? Hace un tiempo precioso.", "こんにちは。今日はいい天気ですね。"] {
            XCTAssertNoThrow(try SpeechOutline(SpeechRequest(text: text), engine: .ming), text)
        }
        XCTAssertEqual(MingCues.languageCode("zh-Hant"), "zh")
        let italian = SpeechRequest(text: "Buongiorno, come stai oggi? Spero che tu stia molto bene.")
        XCTAssertThrowsError(try SpeechOutline(italian, engine: .ming)) { error in
            guard case .engineUnsupported(.ming, let what)? = error as? PromptError else { return XCTFail("\(error)") }
            XCTAssertTrue(what.contains("Italian"), what)
        }
        XCTAssertNoThrow(try SpeechOutline(italian, engine: .drama3))
    }

    /// Catches "Hi." refused as Catalan: a line too short to tell is in the
    /// request's language, else the user's, and only a named or certain
    /// language Ming does not speak is refused.
    func testOutlineTakesALineTooShortToTellItsLanguage() throws {
        for text in ["Hi.", "No.", "Salut.", "Goodbye."] {
            var request = SpeechRequest(text: text)
            request.language = "en"
            XCTAssertNoThrow(try SpeechOutline(request, engine: .ming), text)
            request.language = "ca"
            XCTAssertThrowsError(try SpeechOutline(request, engine: .ming), text) { error in
                guard case .engineUnsupported(.ming, let what)? = error as? PromptError else { return XCTFail("\(error)") }
                XCTAssertTrue(what.contains("Catalan"), what)
            }
        }
        try XCTSkipUnless(MingCues.languageCode(ScriptLanguage.userLanguage) != nil, "this Mac's language is one Ming does not speak")
        for text in ["Hi.", "No.", "Salut.", "Goodbye."] {
            XCTAssertNoThrow(try SpeechOutline(SpeechRequest(text: text), engine: .ming), text)
        }
    }
}
