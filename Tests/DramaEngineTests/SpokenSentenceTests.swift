// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class SpokenSentenceTests: XCTestCase {
    func testTheResultNamesEachChunkWithTheFramesItSpoke() async throws {
        var config = GenerationConfig()
        config.seed = 3
        config.streaming = .defaultLowLatency
        let request = SpeechRequest(text: "The first sentence is here. <|speaker:1|>And a second one follows it.", config: config)
        var chunkFrames: [Int: Int] = [:]
        var result: SpeechResult?
        for try await event in MockSynthesizer(pace: .instant).synthesize(request) {
            switch event {
            case .audio(let samples, let chunk): chunkFrames[chunk] = samples.count
            case .finished(let r): result = r
            default: break
            }
        }
        let r = try XCTUnwrap(result)
        XCTAssertEqual(r.sentences.map(\.text), try GenerationPlan(request).chunks.map(\.line))
        XCTAssertEqual(r.sentences.map(\.samples), [0, 1].map { chunkFrames[$0] ?? -1 })
        XCTAssertEqual(r.sentences.reduce(0) { $0 + $1.samples }, r.take.sampleCount)
    }

    /// Catches "9 a." and "m. sharp." spoken as two sentences, which no
    /// attempt can say right, so the whole request failed.
    func testAPeriodInsideASentenceDoesNotCutIt() {
        for (text, sentences) in [
            ("Dr. Patel called Mrs. Jones. She was out.", ["Dr. Patel called Mrs. Jones.", "She was out."]),
            ("It starts at 9 a.m. sharp. Be there.", ["It starts at 9 a.m. sharp.", "Be there."]),
            ("It starts at 9 a.m. Be there.", ["It starts at 9 a.m.", "Be there."]),
            ("It starts at 9 A.M. Be there.", ["It starts at 9 A.M.", "Be there."]),
            ("It opens at 8 a.m. ET. Be there at 8 a.m. We wait.", ["It opens at 8 a.m. ET.", "Be there at 8 a.m.", "We wait."]),
            ("We meet in Rm. 12. It is $45, incl. tax.", ["We meet in Rm. 12.", "It is $45, incl. tax."]),
            ("Take Hwy. 101 to Bldg. 5. Then stop.", ["Take Hwy. 101 to Bldg. 5.", "Then stop."]),
            ("It is open Jun.–Aug. only. We met in Dec. Then it closed.", ["It is open Jun.–Aug. only.", "We met in Dec.", "Then it closed."]),
            ("Add 1 tsp. of salt to 5 oz. Then stir for 2 min. or so.", ["Add 1 tsp. of salt to 5 oz.", "Then stir for 2 min. or so."]),
            ("Es sind 5 Min. zu Fuß. Oder 2 Std. Dann ist es zu.", ["Es sind 5 Min. zu Fuß.", "Oder 2 Std.", "Dann ist es zu."]),
            ("It ends at 5 p.m. [laughs] Then we eat.", ["It ends at 5 p.m.", "[laughs] Then we eat."]),
            ("It ends at 5 p.m. [laughs] or so.", ["It ends at 5 p.m. [laughs] or so."]),
            ("The U.S. team beat the U.K. Army side.", ["The U.S. team beat the U.K. Army side."]),
            ("I read J. K. Rowling and George W. Bush. So did I. Then I slept.", ["I read J. K. Rowling and George W. Bush.", "So did I.", "Then I slept."]),
            ("Visit example.com or docs.example.com. Then sign in.", ["Visit example.com or docs.example.com.", "Then sign in."]),
            ("Take exit No. 5 on Dec. 31. Is that clear? No. Try again.", ["Take exit No. 5 on Dec. 31.", "Is that clear?", "No.", "Try again."]),
            ("Bring pens, paper, etc. to class. Bring pens, etc. Leave the rest.", ["Bring pens, paper, etc. to class.", "Bring pens, etc.", "Leave the rest."]),
            ("Fruit, e.g. Granny Smith apples. It has a Ph.D. in physics.", ["Fruit, e.g. Granny Smith apples.", "It has a Ph.D. in physics."]),
            ("Am 3. März kam er. Dann ging er.", ["Am 3. März kam er.", "Dann ging er."]),
            ("Mein Büro ist im 3. Stock. Der 2. Weltkrieg endete 1945.", ["Mein Büro ist im 3. Stock.", "Der 2. Weltkrieg endete 1945."]),
            ("Ich habe am 24.12. Geburtstag. Wir sind 3. Das reicht.", ["Ich habe am 24.12. Geburtstag.", "Wir sind 3.", "Das reicht."]),
            ("Das ist z. B. gut, d. h. es geht. Ludwig XIV. war König.", ["Das ist z. B. gut, d. h. es geht.", "Ludwig XIV. war König."]),
            ("Fr. Dr. Weiß wohnt in der Hauptstr. 12. Es kostet 3 Mio. Euro.", ["Fr. Dr. Weiß wohnt in der Hauptstr. 12.", "Es kostet 3 Mio. Euro."]),
            ("J.-P. Martin habite av. Foch, p. ex. au 3. Voilà.", ["J.-P. Martin habite av. Foch, p. ex. au 3.", "Voilà."]),
            ("La Dra. Ruiz vive en EE. UU. desde 1998. El n.º 5 es mío.", ["La Dra. Ruiz vive en EE. UU. desde 1998.", "El n.º 5 es mío."]),
            ("El Dr. Molina vive en el 5.º piso. Es la 2.ª puerta.", ["El Dr. Molina vive en el 5.º piso.", "Es la 2.ª puerta."]),
            ("Never mind. I am 12. It costs 3.50. That's all.", ["Never mind.", "I am 12.", "It costs 3.50.", "That's all."]),
            ("We need 3. Get them.", ["We need 3.", "Get them."]),
            ("Hello.There you are. ok. see you", ["Hello.", "There you are.", "ok.", "see you"]),
            ("<|speaker:0|> Ask Dr. No. <|speaker:1|> At 9 a.m. <|speaker:0|> Yes.",
             ["<|speaker:0|> Ask Dr. No.", "<|speaker:1|> At 9 a.m.", "<|speaker:0|> Yes."]),
            ("<whisper>See Mr. Hops. Now.</whisper>", ["<whisper>See Mr. Hops.</whisper>", "<whisper>Now.</whisper>"]),
            ("Marks \u{1}\u{2} stay. Ask Dr. Hops.", ["Marks \u{1}\u{2} stay.", "Ask Dr. Hops."]),
        ] {
            XCTAssertEqual(Drama3Chunking.splitSentencesTagged(text), sentences, text)
        }
    }

    /// What is said first has its periods back, and a take of the same turn is still known as one.
    func testAPlanForDrama3KeepsItsPeriods() throws {
        let line = "Ask Dr. Patel at 9 a.m. sharp. Then go."
        let request = SpeechRequest(text: line, note: "softer, i.e. calmer")
        let plan = try GenerationPlan(request)
        XCTAssertEqual(try SpeechOutline(request, engine: .drama3).lines, ["Ask Dr. Patel at 9 a.m. sharp.", "Then go."])
        XCTAssertEqual(plan.chunks[0].turn, "Direction: softer, i.e. calmer\nLine: [softer, i.e. calmer] Ask Dr. Patel at 9 a.m. sharp.")
        XCTAssertEqual(plan.turnText, "Direction: softer, i.e. calmer\nLine: [softer, i.e. calmer] Ask Dr. Patel at 9 a.m. sharp. [softer, i.e. calmer] Then go.")
        XCTAssertEqual(try SpeechOutline(request, engine: .ming).lines, try SpeechOutline(request, engine: .drama3).lines)
        XCTAssertEqual(GenerationPlan.turnText(text: line, note: request.note, character: request.character), plan.turnText)

        let codes = (0..<ModelConstants.numCodebooks).map { _ in Array(repeating: Int32(1), count: 4) }
        let same = Take(text: plan.turnText, context: .drama3(codes: codes)), other = Take(text: "Ask Dr. No.", context: .drama3(codes: codes))
        let again = try GenerationPlan(SpeechRequest(text: line, note: request.note, previousTakes: [same, other]))
        XCTAssertEqual(again.references.map(\.transcript), ["Ask Dr. Patel at 9 a.m. sharp. Then go."])
        XCTAssertEqual(again.history.map(\.text), ["Ask Dr. No."])
    }

    /// DramaTTS puts a retry's direction before every sentence it finds in a chunk's line, and it finds two in "Ask Dr. Patel."
    func testARetryOnDrama3DirectsAWholeSentence() throws {
        for (script, line) in [
            "Ask Dr. Patel at 9 a.m. sharp.": "Ask Dr Patel at 9 AM sharp.",
            "The U.S. team, e.g. J. K. Hall, won at 5 p.m.": "The US team, for example J K Hall, won at 5 PM.",
            "Take exit No. 5 to example.com, etc. by noon.": "Take exit number 5 to example dot com, etc by noon.",
            "Version 3.1 costs $2.50.": "Version 3.1 costs $2.50.",
        ] {
            let chunks = try GenerationPlan(SpeechRequest(text: script)).chunks
            XCTAssertEqual(chunks.map(\.turn), [script])
            XCTAssertEqual(chunks.map(\.line), [line])
            XCTAssertEqual(DirectorsNote.literalRetry(line: line, direction: nil).filter { $0 == "[" }.count, 1, line)
        }
        XCTAssertEqual(try GenerationPlan(SpeechRequest(text: "Am 3. März kommt Dr. Weiß aus München zurück.")).chunks.map(\.line),
                       ["Am 3. März kommt Dr. Weiß aus München zurück."], "only English is reworded")
    }

    func testDrama3IsGivenWhatItMisreadsInWords() throws {
        for (script, said) in [
            "It is 30°C today.": "It is 30 degrees Celsius today.",
            "It was -5 °C at dawn and 1°C by noon.": "It was -5 degrees Celsius at dawn and 1 degree Celsius by noon.",
            "It is 98.6°F.": "It is 98.6 degrees Fahrenheit.",
            "Turn it 90° to the left.": "Turn it 90° to the left.",
            "The bill came to $45, incl. tax.": "The bill came to $45, including tax.",
            "The house is 5 mi from here.": "The house is 5 miles from here.",
            "The board is 6 ft long and 10 in wide.": "The board is 6 feet long and 10 inches wide.",
            "The flat is 1,200 sq ft.": "The flat is 1,200 square feet.",
            "See Fig. 3 on p. 12.": "See Figure 3 on page 12.",
            "It should arrive by Jan. 9.": "It should arrive by January 9.",
            "He lives at 221B Baker Street.": "He lives at 221B Baker Street.",
            "The vote was 52–48 in favour.": "The vote was 52 to 48 in favour.",
            "The war (1939–1945) changed everything.": "The war (1939 to 1945) changed everything.",
            "Bake it for 25-30 mins, not 3 - 2.": "Bake it for 25 to 30 minutes, not 3 - 2.",
            "It trades at $3.50–$4.20, up 10–15%.": "It trades at $3.50 to $4.20, up 10 to 15%.",
            "See pp. 113–120 and 900–1,200.": "See pages 113 to 120 and 900 to 1,200.",
            "Call 555-0142 or 1-800-555-0142.": "Call 555-0142 or 1-800-555-0142.",
            "It's a 50-50 chance on 2026-10-05.": "It's a 50-50 chance on 2026-10-05.",
            "He earns $85k a year.": "He earns $85,000 a year.",
            "The shop is open 24-7.": "The shop is open 24/7.",
            "He remembers 9-11 at the 7-11 store.": "He remembers 9-11 at the 7-11 store.",
            "We orbit the Sun.": "We orbit the Sun.",
            "Heat it to -5°C–10°C.": "Heat it to -5 to 10 degrees Celsius.",
            "Lt. Gen. Ruiz met Capt. Cook.": "Lieutenant General Ruiz met Captain Cook.",
            "The Lakers beat the Celtics 112-104.": "The Lakers beat the Celtics 112 to 104.",
            "Ring (02) 9374 4000 before 5.": "Ring zero two, nine three seven four, four zero zero zero before 5.",
            "Ring 020 7946 0958, not 07700 900123.": "Ring zero two zero, seven nine four six, zero nine five eight, not zero seven seven zero zero, nine zero zero one two three.",
            "Ring +61 2 9374 4000 at 05:30.": "Ring +61 2 9374 4000 at 05:30.",
            "It costs £1.5K, not 10k.": "It costs £1,500, not 10k.",
            "WWII ended in 1945, WWI in 1918.": "World War Two ended in 1945, World War One in 1918.",
            "Order 2 x 500 ml bottles.": "Order 2 by 500 ml bottles.",
            "It takes approx. 45 min. by car.": "It takes approximately 45 minutes by car.",
        ] {
            let request = SpeechRequest(text: script), chunks = try GenerationPlan(request).chunks
            XCTAssertEqual(chunks.map(\.turn), [said])
            XCTAssertEqual(chunks.map(\.line), [said])
            XCTAssertEqual(try SpeechOutline(request, engine: .drama3).lines, [script])
        }
        XCTAssertEqual(EngineWording.drama3("Check Rev. B with Gen. Z.", language: "en"), "Check Rev. B with Gen. Z.", "a letter has no rank")
    }
}
