// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class WordCoverageTests: XCTestCase {
    private let english = Locale(identifier: "en_US")
    private let englishLocales = [Locale(identifier: "en_US"), Locale(identifier: "en_AU")]

    /// Checks each pair in every English locale, with either side as the
    /// script, heard by each recognizer profile.
    private func assertMatch(_ pairs: [(String, String)], _ expected: Bool,
                             heardBy profiles: [WordCoverage.RecognizerProfile] = [.exact, .apple],
                             file: StaticString = #filePath, line: UInt = #line) {
        assertHeard(pairs + pairs.map { ($1, $0) }, expected, heardBy: profiles, file: file, line: line)
    }

    /// Checks each (script, transcript) pair in one direction only.
    private func assertHeard(_ pairs: [(String, String)], _ expected: Bool,
                             heardBy profiles: [WordCoverage.RecognizerProfile] = [.exact, .apple],
                             file: StaticString = #filePath, line: UInt = #line) {
        for locale in englishLocales {
            for profile in profiles {
                for (script, heard) in pairs {
                    XCTAssertEqual(WordCoverage.matches(line: script, transcript: heard, locale: locale, profile: profile), expected,
                                   "\(locale.identifier) \(profile): \(script) | \(heard)", file: file, line: line)
                }
            }
        }
    }

    func testWrittenNumbersMatchEveryCommonSpokenReading() {
        assertMatch([
            ("It costs 1,200 dollars.", "It costs twelve hundred dollars."),
            ("It costs 1,200 dollars.", "It costs one thousand two hundred dollars."),
            ("Agent 007 reports for duty.", "Agent double oh seven reports for duty."),
            ("Agent 007 reports for duty.", "Agent zero zero seven reports for duty."),
            ("Call 555 0142 now.", "Call five five five oh one four two now."),
            ("Call 555-0142 now.", "Call 555 0142 now."),
            ("Call 555-0142 now.", "Call five five five, oh one four two now."),
            ("It weighs 4.99 grams.", "It weighs four point nine nine grams."),
            ("The rate is 2.5 percent.", "The rate is two point five percent."),
            ("Meet at 3:30.", "Meet at three thirty."),
            ("Meet at 3:30.", "Meet at 3.30."),
            ("In 2026 we left.", "In twenty twenty six we left."),
            ("In 2026 we left.", "In two thousand twenty-six we left."),
            ("In 2026 we left.", "In two thousand and twenty six we left."),
            ("In 1998 we left.", "In nineteen ninety-eight we left."),
            ("In 1905 we left.", "In nineteen oh five we left."),
            ("It costs $4.99.", "It costs four ninety-nine."),
            ("It costs $4.99.", "It costs 4 99."),
            ("They raised $2.5 million.", "They raised 2.5 million dollars."),
            ("They raised $2.5 million.", "They raised two point five million dollars."),
            ("They raised $2,500,000.", "They raised 2.5 million dollars."),
            ("About 100 came.", "About a hundred came."),
            ("About 700 came.", "About seven hundred came."),
            ("Back in the 1990s.", "Back in the nineteen nineties."),
            ("Back in the 90s.", "Back in the '90s."),
            ("Take the 5th door.", "Take the fifth door."),
            ("It fell 12%.", "It fell twelve percent."),
        ], true)
        assertHeard([("Board the 747 now.", "Board the seven forty seven now.")], true)
        assertMatch([("Call 555 0142 now.", "Call five five five one four two now."),
                     ("Room 0142 is open.", "Room one four two is open."),
                     ("Call 555. 0142 is mine.", "Call 5550142 is mine.")], false)
    }

    func testSpokenReadingsOfDifferentKindsAndSeparateNumbersNeverMerge() {
        assertMatch([
            ("Count down: three, two, one.", "Count down: three hundred twenty one."),
            ("Count down: three, two, one.", "Count down: 321."),
            ("Rooms 5, 6 and 7 are free.", "Rooms fifty six and seven are free."),
            ("Chapter 2, 3 and 4.", "Chapter 23 and 4."),
            ("In 2019, 300 people came.", "In 201, 9300 people came."),
            ("one two three four five six seven", "one million two hundred thirty four thousand five hundred sixty seven"),
            ("I have two, oh well.", "I have twenty well."),
            ("Rooms 5 6 and 7 are free.", "Rooms fifty six and seven are free."),
            ("Board the seven forty seven.", "Board the seven hundred forty seven."),
        ], false)
        assertMatch([
            ("Call me on 555 0142 when you land.", "Call me on 555 0142 when you land"),
            ("Call me on 555 0142 when you land.", "Call me on 555-0142 when you land."),
            ("Call me on 555 0142 when you land.", "Call me on 5550142 when you land."),
            ("Call me on five five five, oh one four two, when you land.", "Call me on 555 0142 when you land"),
            ("Call me on five five five, oh one four two, when you land.", "Call me on 555-0142 when you land."),
            ("Call me on five five five, oh one four two, when you land.", "Call me on 5550142 when you land."),
            ("Three. Two. One. Go!", "Three, two, one, go!"),
            ("In 2019, 300 people came.", "In 2019, 300 people came."),
            ("Oh oh oh, look at that.", "Oh, oh, oh, look at that."),
            ("Oh, one more thing.", "Oh one more thing."),
        ], true)
    }

    func testACenturyMatchesOnlyItsOwnHundreds() {
        assertMatch([
            ("The castle dates from the 1600s.", "The castle dates from the sixteen hundreds."),
            ("It was built in the 1900s.", "It was built in the nineteen hundreds."),
        ], true)
        assertHeard([("Back in the 1990s.", "Back in the 90s."), ("Back in the 1990s.", "Back in the nineties.")], true)
        assertHeard([("Back in the 90s.", "Back in the 1990s."), ("Back in the nineties.", "Back in the 1990s."),
                     ("Back in the nineteen nineties.", "Back in the 90s."),
                     ("The castle dates from the 1600s.", "The castle dates from the 00s.")], false)
        assertMatch([
            ("Back in the 1990s.", "Back in the eighteen nineties."),
            ("Back in the 1990s.", "Back in the 1890s."),
            ("Back in the 2020s.", "Back in the nineteen twenties."),
            ("Back in the 2020s.", "Back in the 1920s."),
            ("The castle dates from the 1600s.", "The castle dates from the 1700s."),
            ("The castle dates from the 1600s.", "The castle dates from the seventeen hundreds."),
            ("The castle dates from the 2000s.", "The castle dates from the 1900s."),
            ("The castle dates from the 1600s.", "The castle dates from the sixteen hundred."),
        ], false)
    }

    func testAHyphenJoinsOnlyIdentifiersAndOtherwiseReadsToOrThrough() {
        assertMatch([
            ("Pages 10-20 are missing.", "Pages ten to twenty are missing."),
            ("Read pages 10-20 before class.", "Read pages 10 through 20 before class."),
            ("Read pages 10-20 before class.", "Read pages ten thru twenty before class."),
            ("Pages 10-20 are missing.", "Pages 10 to 20 are missing."),
            ("The final score was 21 to 17.", "The final score was 21-17."),
            ("The final score was twenty-one to seventeen.", "The final score was 21-17."),
            ("Call 555-0142 now.", "Call 5550142 now."),
            ("Call 555-0142 now.", "Call five five five oh one four two now."),
            ("Call 1-800-555-0142 now.", "Call 18005550142 now."),
            ("The answer is 5 - 3.", "The answer is five minus three."),
        ], true)
        assertMatch([
            ("Pages 10-20 are missing.", "Pages 1020 are missing."),
            ("Read pages 10 to 20 before class.", "Read pages 10 through 20 before class."),
            ("Read pages 10-20 before class.", "Read pages 10 through 30 before class."),
            ("Read pages 10-20 before class.", "Read pages 10 and 20 before class."),
            ("The final score was 21-17.", "The final score was 2117."),
            ("The answer is 5 - 3.", "The answer is 53."),
        ], false)
    }

    func testARangeWordMayGoUnsaidOnlyBetweenNumbersReadDigitByDigit() {
        assertMatch([
            ("They had a 2-1 win.", "They had a two one win."),
            ("They had a 2-1 win.", "They had a two to one win."),
            ("They had a 2-1 win.", "They had a 2 1 win."),
            ("She works a 9-5 job.", "She works a nine five job."),
            ("They kept the 3-0 lead.", "They kept the three oh lead."),
        ], true)
        assertMatch([
            ("They had a 2-1 win.", "They had a twenty one win."),
            ("They had a 2-1 win.", "They had a 21 win."),
            ("They had a 2-1 win.", "They had a two two win."),
            ("They had a 2-1 win.", "They had a two and one win."),
            ("Pages 10-20 are missing.", "Pages ten twenty are missing."),
            ("Pages 10-20 are missing.", "Pages 10, 20 are missing."),
            ("The final score was 21-17.", "The final score was twenty one seventeen."),
            ("The answer is 5 - 3.", "The answer is five three."),
        ], false)
    }

    func testNumberWordsWithNoSingleReadingAreSeveralNumbers() {
        assertMatch([
            ("Nothing was the same since 9/11.", "Nothing was the same since nine eleven."),
            ("The shop is open 24/7.", "The shop is open twenty four seven."),
            ("Rooms 7 11 13 are free.", "Rooms seven eleven thirteen are free."),
            ("Rooms 7, 11, 13 are free.", "Rooms seven eleven thirteen are free."),
            ("Take twelve five now.", "Take 12 5 now."),
            ("Take twelve five now.", "Take twelve, five now."),
        ], true)
        assertMatch([
            ("Take twelve five now.", "Take 125 now."),
            ("Take twelve five now.", "Take 12.5 now."),
            ("Take twelve five now.", "Take 1 25 now."),
            ("Rooms 7 11 13 are free.", "Rooms seven one eleven three are free."),
            ("Rooms 7 11 13 are free.", "Rooms seventy one, one hundred thirteen are free."),
            ("The shop is open 24/7.", "The shop is open two forty seven."),
            ("Nothing was the same since 9/11.", "Nothing was the same since ninety one one."),
            ("Board the 747 now.", "Board the seventy four seven now."),
            ("Nothing was the same since nine eleven.", "Nothing was the same since 9, 1."),
        ], false)
    }

    func testABareHundredOrThousandIsANumberOnlyOnItsOwn() {
        assertMatch([
            ("He came third in the hundred metre sprint.", "He came third in the 100 metre sprint."),
            ("They sailed past the thousand islands.", "They sailed past the 1000 islands."),
            ("It was built in the nineteen hundreds.", "It was built in the 1900s."),
            ("There were hundreds of people.", "There were hundreds of people."),
        ], true)
        assertMatch([
            ("He came third in the hundred metre sprint.", "He came third in the 200 metre sprint."),
            ("There were hundreds of people.", "There were 100s of people."),
            ("There were hundreds of people.", "There were 100 of people."),
            ("The code is 25 100.", "The code is two five hundred."),
        ], false)
    }

    func testUnspacedCommaListsAreSeparateNumbers() {
        assertMatch([("Count 3,2,1 and go.", "Count 3, 2, 1 and go."),
                     ("Count 3,2,1 and go.", "Count three, two, one and go."),
                     ("The town has 12,500 residents.", "The town has twelve thousand five hundred residents.")], true)
        assertMatch([("Count 3,2,1 and go.", "Count 321 and go."),
                     ("Count 3,2,1 and go.", "Count three hundred twenty one and go.")], false)
    }

    func testPunctuationInsideASpokenDigitRunDoesNotMatter() {
        assertMatch([
            ("Three, two, one, go!", "Three two one go"),
            ("Three, two, one, go!", "3 2 1 go"),
            ("Three. Two. One. Go!", "3, 2, 1, go!"),
            ("I'll take two. Three if you have them.", "I'll take two three if you have them"),
            ("Table for two. Seven o'clock.", "Table for two seven o'clock"),
            ("Rooms 5, 6 and 7 are free.", "Rooms five six and seven are free."),
            ("Agent 007 reports for duty.", "Agent oh oh seven reports for duty."),
            ("Agent 007 reports for duty.", "Agent zero, zero, seven reports for duty."),
        ], true)
        assertMatch([
            ("Three, two, one, go!", "321 go"),
            ("Three, two, one, go!", "Three hundred twenty one go"),
            ("Rooms 5, 6 and 7 are free.", "Rooms fifty six and seven are free."),
            ("Table for two. Seven o'clock.", "Table for twenty seven o'clock"),
            ("Two, three.", "Twenty three."),
            ("Three two one go", "Three, two, go"),
            ("Agent 007 reports for duty.", "Agent oh seven reports for duty."),
            ("Meet at 10:5.", "Meet at ten five."),
        ], false)
    }

    func testClockTimesAndLeadingZerosDoNotReadAsCardinals() {
        assertMatch([
            ("Meet at 3:30.", "Meet at three hundred and thirty."),
            ("Meet at 1:30.", "Meet at one hundred and thirty."),
            ("Agent 007.", "Agent seven."),
            ("The first train is at 05:48.", "The first train is at 0549."),
            ("Dial 0548.", "Dial five hundred and forty-eight."),
        ], false)
        assertMatch([("The first train is at 05:48.", "The first train is at 0548."), ("The first train is at 0548.", "The first train is at 5:48.")], true)
        assertMatch([("Meet at 330.", "Meet at three hundred and thirty.")], true)
    }

    func testAppleFormattingLossesAreForgivenOnlyInAppleTranscripts() {
        let lossy = [
            ("The train leaves at 1:30 this afternoon.", "The train leaves at 130 this afternoon."),
            ("The train leaves at one thirty this afternoon.", "The train leaves at 130 this afternoon."),
            ("Meet at 3:30.", "Meet at 330."),
            ("Meet at 10:30.", "Meet at 1030."),
            ("Board the seven forty seven now.", "Board the 747 now."),
            ("Revenue reached 2.5 million dollars.", "Revenue reached $25 million."),
            ("Revenue reached two point five million dollars.", "Revenue reached $25 million."),
            ("It grew to 12.5 billion.", "It grew to 125 billion."),
            ("It grew to 1.25 billion.", "It grew to 125 billion."),
        ]
        assertHeard(lossy, true, heardBy: [.apple])
        assertHeard(lossy, false, heardBy: [.exact])
        assertHeard([
            ("Revenue reached 3.5 million dollars.", "Revenue reached $25 million."),
            ("Revenue reached 25 million dollars.", "Revenue reached $2.5 million."),
            ("Revenue reached 2 million dollars.", "Revenue reached $20 million."),
            ("It costs 2.5 dollars.", "It costs $25."),
            ("It weighs 2.5 hundred grams.", "It weighs 25 hundred grams."),
            ("The train leaves at 1:30 this afternoon.", "The train leaves at one hundred and thirty this afternoon."),
        ], false)
        assertMatch([
            ("In 1998 we left.", "In nineteen ninety-eight we left."),
            ("In 2026 we left.", "In twenty twenty six we left."),
            ("In 1905 we left.", "In nineteen oh five we left."),
        ], true)
    }

    func testCurrenciesMustAgreeButASymbolMayGoUnspoken() {
        assertMatch([
            ("It costs 50 cents.", "It costs 50 dollars."),
            ("It costs £5.", "It costs five dollars."),
            ("It costs €5.", "It costs five dollars."),
            ("It costs £5.", "It costs $5."),
            ("I paid 5 dollars.", "I paid 5."),
        ], false)
        assertMatch([
            ("They raised $2.5 million.", "They raised 2.5 million dollars."),
            ("It costs $4.99.", "It costs four ninety nine dollars."),
            ("It costs $4.99 a month.", "It costs four ninety-nine a month."),
            ("I paid 5 dollars.", "I paid $5."),
            ("I paid one dollar.", "I paid $1."),
            ("It costs 50¢.", "It costs fifty cents."),
            ("It costs £5.", "It costs five pounds."),
        ], true)
    }

    func testAmountsMatchTheirCommonSpokenForms() {
        assertMatch([
            ("It costs $4.99.", "It costs four dollars ninety nine."),
            ("It costs $4.99.", "It costs four dollars and ninety nine cents."),
            ("It costs $5.03.", "It costs five dollars and three cents."),
            ("It costs $5.00.", "It costs five dollars."),
            ("It costs $1.", "It costs a dollar."),
            ("It costs $1.50.", "It costs a dollar fifty."),
            ("It costs $0.99.", "It costs ninety nine cents."),
            ("It costs £5.50.", "It costs five pounds fifty."),
            ("The bike is €1,099.90.", "The bike is €1,099 and ¢90."),
            ("The €1,099.90 bike was stolen.", "The €1099, ¢90 bike was stolen."),
            ("The bike is €1,099.90.", "The bike is 1,099 euros and ¢90."),
            ("A stamp now costs 50 cents.", "A stamp now costs ¢50."),
            ("A stamp now costs fifty cents.", "A stamp now costs ¢50."),
            ("A stamp now costs 50 cents.", "A stamp now costs 50¢."),
            ("A stamp now costs 50 cents.", "A stamp now costs $.50."),
            ("A stamp now costs 50 cents.", "A stamp now costs $0.50."),
            ("A stamp now costs fifty cents.", "A stamp now costs $.50."),
        ], true)
        assertMatch([
            ("It costs $4.99.", "It costs four dollars nine."),
            ("It costs $4.99.", "It costs nine dollars ninety nine."),
            ("It costs $4.99.", "It costs four dollars ninety."),
            ("It costs $5.50.", "It costs five pounds fifty."),
            ("It costs $1.", "It costs a pound."),
            ("A stamp now costs 50 cents.", "A stamp now costs fifty dollars."),
            ("A stamp now costs $.50.", "A stamp now costs fifty dollars."),
            ("The bike is €1,099.90.", "The bike is €1,099."),
            ("The bike is €1,099.90.", "The bike is €1,099 and ¢9."),
            ("The bike is €1,099.90.", "The bike is €1,099 and €90."),
            ("The bike is €1,099.90.", "The bike is €109.90."),
            ("The bike is €1,099.", "The bike is €1,099 and ¢90."),
        ], false)
    }

    func testAppleMayWriteCentsAsABareDollarAmount() {
        let cents = [
            ("A stamp now costs 50 cents.", "A stamp now costs $50."),
            ("A stamp now costs ¢50.", "A stamp now costs $50."),
            ("It costs seventy-five cents.", "It costs $75."),
        ]
        assertHeard(cents, true, heardBy: [.apple])
        assertHeard(cents, false, heardBy: [.exact])
        assertHeard([("It costs fifty dollars.", "It costs $50.")], true)
        assertHeard([
            ("It costs $75.", "It costs 75 cents."),
            ("It costs 75 cents.", "It costs $75.00."),
            ("It costs 75 cents.", "It costs $750."),
            ("It costs 75 cents.", "It costs €75."),
            ("It costs 75 cents.", "It costs $76."),
            ("It costs 750 cents.", "It costs $750."),
        ], false)
    }

    func testWrongNumbersAndWordsStillFail() {
        assertMatch([
            ("Deliveries grew by 18% this quarter.", "Deliveries grew by 80% this quarter."),
            ("In 1998 we left.", "In 1989 we left."),
            ("It costs $4.99.", "It costs $9.99."),
            ("The value is 2.5.", "The value is 25."),
            ("The value is 2.5.", "The value is twenty five."),
            ("Meet at 3:30.", "Meet at 3:40."),
            ("Agent 007 reports for duty.", "Agent 008 reports for duty."),
            ("The new routes open on Monday.", "The new roads open on Monday."),
            ("The queen arrives at noon.", "The king arrives at noon."),
            ("The ship left the harbour, and nobody saw it again.", "The ship left the harbour."),
        ], false)
    }

    func testBritishAndAmericanSpellingsMatch() {
        assertMatch([
            ("The boat is in the harbour.", "The boat is in the harbor."),
            ("What colour is the theatre?", "What color is the theater?"),
            ("All right, let us go.", "Alright, let us go."),
            ("Ok, I will organise the grey programme.", "Okay, I will organize the gray program."),
            ("We travelled to analyse it.", "We traveled to analyze it."),
        ], true)
        assertMatch([("I promise.", "I promised."), ("The boat is in the harbour.", "The boat is in the harbors."),
                     ("The pan is aluminium.", "The pan is aluminum."), ("It is our speciality.", "It is our specialty.")], false)
    }

    func testAUnitAfterANumberMatchesItsAbbreviationButNoOtherUnit() {
        assertMatch([
            ("The parcel weighs 2.75 kilograms.", "The parcel weighs 2.75 kg."),
            ("It weighs 1 kg.", "It weighs one kilogram."),
            ("It weighs 2.75kg.", "It weighs two point seven five kilograms."),
            ("It is 25°C outside.", "It is 25 degrees Celsius outside."),
            ("Drive at 50 km/h.", "Drive at 50 kilometres per hour."),
            ("Drive at 50 mph.", "Drive at fifty miles per hour."),
            ("The board is 6 inches wide.", "The board is six inch wide."),
            ("It takes 5 min.", "It takes five minutes."),
        ], true)
        assertMatch([
            ("It is 5 km away.", "It is 5 miles away."),
            ("It weighs 5 kg.", "It weighs 5 g."),
            ("It is 25°C outside.", "It is 25 degrees Fahrenheit outside."),
            ("Add 5 ml.", "Add 5 l."),
            ("It takes 5 min.", "It takes 5 seconds."),
            ("It is 5 km away.", "It is 5 away."),
            ("It weighs 5 kg.", "It weighs 6 kilograms."),
            ("It took hours.", "It took hour."),
            ("Wait a second.", "Wait a sec."),
            ("Win 5 in a row.", "Win five inches a row."),
            ("Come home at 2 in the morning.", "Come home at two inches the morning."),
        ], false)
    }

    func testBritishUnitSpellingsNameTheSameUnit() throws {
        assertMatch([
            ("Add 250 ml of warm milk.", "Add 250 millilitres of warm milk."),
            ("Add 250 ml of warm milk.", "Add 250 milliliters of warm milk."),
            ("Add 250 ml of warm milk.", "Add two hundred fifty millilitres of warm milk."),
            ("It is 5 km away.", "It is 5 kilometres away."),
            ("Pour 2 l of water.", "Pour 2 litres of water."),
            ("Pour 2 cl of rum.", "Pour 2 centilitres of rum."),
        ], true)
        assertMatch([
            ("Add 250 ml of warm milk.", "Add 250 centilitres of warm milk."),
            ("Add 250 ml of warm milk.", "Add 250 millimetres of warm milk."),
            ("It is 5 km away.", "It is 5 metres away."),
        ], false)
        let url = try XCTUnwrap(EngineResources.bundle().url(forResource: "EnglishSpokenForms", withExtension: "json"))
        let units = try JSONDecoder().decode(WordCoverage.EnglishForms.self, from: Data(contentsOf: url)).units.keys
        let metric = units.filter { $0.hasSuffix("ter") || $0.hasSuffix("ters") }
        XCTAssertGreaterThanOrEqual(metric.count, 14)
        assertMatch(metric.map { ("It is 5 \($0).", "It is 5 \($0.replacingOccurrences(of: "ter", with: "tre")).") }, true)
    }

    func testAPossessiveApostropheIsSilentButAContractionIsNot() {
        assertMatch([
            ("My neighbour's favourite flavour.", "My neighbors favorite flavor."),
            ("My neighbours' favourite flavour.", "My neighbor's favorite flavor."),
            ("He's here.", "He is here."),
        ], true)
        assertMatch([
            ("It's tail is long.", "Its tail is long."),
            ("My neighbour's favourite flavour.", "My neighbour favourite flavour."),
            ("My neighbour's favourite flavour.", "My neighbourhood favourite flavour."),
        ], false)
    }

    func testCompoundSpacingMatches() {
        assertMatch([("The website is down.", "The web site is down."), ("Read the ebook.", "Read the e book.")], true)
        assertMatch([("The website is down.", "The web is down.")], false)
    }

    func testANumberGluedToAWordIsTheSameWordAndNumber() {
        assertMatch([("Running the Drama 3 model.", "Running the Drama3 model."),
                     ("Running the Drama three model.", "Running the Drama3 model.")], true)
        assertMatch([("Running the Drama 3 model.", "Running the Drama2 model."),
                     ("Running the Drama 3 model.", "Running the Drama model.")], false)
    }

    func testMissingOpeningSentenceIsRejectedEvenWithALongReaction() {
        XCTAssertFalse(WordCoverage.matches(line: "[clears throat] The garden gate is closed. The meeting begins on Monday.",
                                            transcript: "The meeting begins on Monday.", locale: english, profile: .exact))
    }

    func testEveryWordIncludingNegationAndRepetitionsIsRequiredInOrder() {
        let line = "No, no, he did not leave the gate open."
        for heard in ["No he did not leave the gate open", "No no he did leave the gate open",
                      "No no he did not leave the open gate", "No no he did not leave the gate open again"] {
            XCTAssertFalse(WordCoverage.matches(line: line, transcript: heard, locale: english, profile: .exact), heard)
        }
        XCTAssertTrue(WordCoverage.matches(line: line, transcript: line, locale: english, profile: .exact))
    }

    func testReactionsOnlyPermitExtraNonverbalSoundsWithoutDeletingRequiredWords() {
        XCTAssertTrue(WordCoverage.matches(line: "[laughs] He left.", transcript: "Ha ha! He left.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "[laughs] He left.", transcript: "Hah! He left.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "[laughs] He left.", transcript: "Ha ha! Left.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "He left.", transcript: "Ha ha! He left.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "[laughs] He left.", transcript: "Ha ha! She left.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "[clears throat] He left.", transcript: "Ahem. He left.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "[clears throat] He left.", transcript: "Ahem. Left.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "[clears throat] Ahem, he left.", transcript: "He left.", locale: english, profile: .exact))
    }

    func testCommonEnglishContractionsDoNotLoseNegation() {
        XCTAssertTrue(WordCoverage.matches(line: "I can't leave. What's the plan?", transcript: "I cannot leave. What is the plan?", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "What's the plan?", transcript: "whats the plan?", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "What's the plan?", transcript: "what the plan?", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "I can't leave.", transcript: "I can leave.", locale: english, profile: .exact))
    }

    func testMarkupIsNotSpeechButTaggedWordsAreStillRequired() {
        let line = "<|speaker:2|> [icy calm] <whisper>Wait here.</whisper> Then <emphasis>go.</emphasis>"
        XCTAssertTrue(WordCoverage.matches(line: line, transcript: "Wait here. Then go.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "Wait here.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "[laughs]", transcript: "ha ha", locale: english, profile: .exact))
    }

    func testTestedContractionsNumbersAndUnicodeNamesAreEquivalent() {
        XCTAssertTrue(WordCoverage.matches(line: "I’m here. You don't have 24 tickets, Élodie.",
                                           transcript: "I am here. You do not have twenty-four tickets, Elodie.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "You don't have 24 tickets, Élodie.",
                                            transcript: "You have twenty-four tickets, Élodie.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "Peter and Élodie are here.", transcript: "Peter is here.", locale: english, profile: .exact))
    }

    /// whisper writes a casually spoken "want to" as "wanna"; the words were still said.
    func testCasualSpellingsOfWantToAndGoingToAreEquivalentButNotToOtherWords() {
        XCTAssertTrue(WordCoverage.matches(line: "You want to know what happened?", transcript: "You wanna know what happened?", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "We're going to be late.", transcript: "We're gonna be late.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "I gotta go.", transcript: "I got to go.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "You want to know what happened?", transcript: "You know what happened?", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "You want to know what happened?", transcript: "You want a know what happened?", locale: english, profile: .exact))
    }

    /// Catches a correct take refused six times over: whisper wrote "its
    /// beam sweep across" as "its beams sweep across" on every retake.
    func testAFinalSBeforeAWordThatStartsWithSMayBeHeardOrNot() {
        assertMatch([("He watched its beam sweep across the dark water.", "He watched its beams sweep across the dark water."),
                     ("The cat sat down.", "The cats sat down."),
                     ("Let sleeping dogs lie.", "Lets sleeping dogs lie."),
                     ("The ship's sails shook.", "The ships sail shook.")], true)
        assertMatch([("He watched its beam move across the water.", "He watched its beams move across the water."),
                     ("He watched its beam sweep.", "He watched its beams weep."),
                     ("The beam swept across.", "The beams across."),
                     ("The beam sweeps.", "The beams."),
                     ("A storm came.", "As storm came."),
                     ("The beam sweep.", "The beamed sweep."),
                     ("The beam sweep.", "The beamss sweep."),
                     ("The beam sweep.", "The team sweep."),
                     ("Take 10 steps.", "Take 10s steps.")], false)
    }

    /// Catches "The ferry docked at dawn." refused on every attempt: whisper
    /// wrote "fairy" for the same audio Apple wrote "ferry" for.
    func testAWordHeardAsItsHomophoneMatchesButNoOtherWord() {
        assertMatch([("The ferry docked at dawn.", "The fairy docked at dawn."),
                     ("Two ferries crossed.", "Two fairies crossed.")], true)
        assertMatch([("The ferry docked at dawn.", "The furry docked at dawn."),
                     ("The ferry docked at dawn.", "The very docked at dawn."),
                     ("The ferry docked at dawn.", "The fair docked at dawn."),
                     ("The ferry docked at dawn.", "The docked at dawn."),
                     ("The ferry docked at dawn.", "The ferries docked at dawn.")], false)
    }

    private func assertHeard(_ pairs: [(String, String)], in language: String, _ expected: Bool,
                             file: StaticString = #filePath, line: UInt = #line) {
        let locale = Locale(identifier: language)
        for (script, heard) in pairs {
            XCTAssertEqual(WordCoverage.matches(line: script, transcript: heard, locale: locale, profile: .exact), expected,
                           "\(language): \(script) | \(heard)", file: file, line: line)
        }
    }

    /// Recognizers write accents a speaker can't be heard to say either way;
    /// a German umlaut is a different sound, so it never matches the plain vowel.
    func testAccentsThatAreNotHeardMatchButUmlautsDoNot() {
        assertHeard([("Sí, él está aquí.", "Si, el esta aqui."), ("Tengo 26 años.", "Tengo veintiseis años.")], in: "es", true)
        assertHeard([("J’habite à Paris.", "J'habite a Paris."), ("Je m'appelle Claire.", "Je m' appelle Claire.")], in: "fr", true)
        assertHeard([("Das ist schön.", "Das ist schoen."), ("Die Straße ist lang.", "Die Strasse ist lang.")], in: "de", true)
        assertHeard([("Das ist schön.", "Das ist schon."), ("Er hat gezählt.", "Er hat gezahlt.")], in: "de", false)
        assertHeard([("Sí, él está aquí.", "Sí, está aquí."), ("Tengo 26 años.", "Tengo veinte años."), ("Tengo un año.", "Tengo un ano.")], in: "es", false)
    }

    /// Chinese and Japanese have no spaces, so a recognizer's word breaks
    /// differ from the tokenizer's; every character must still be heard in order.
    func testChineseAndJapaneseCompareEveryCharacterWhateverTheWordBreaks() {
        assertHeard([("今天天气很好，我们一起去公园散步吧。", "今天 天气很好 我们一起去公园散步吧"),
                     ("今天天气很好。", "今天天氣很好。"),
                     ("我有3个苹果。", "我有三个苹果。")], in: "zh-Hans", true)
        assertHeard([("今天天气很好。", "今天天气不好。"), ("今天天气很好。", "今天天气好。"),
                     ("我有3个苹果。", "我有四个苹果。")], in: "zh-Hans", false)
        assertHeard([("今日はとても良い天気ですね。", "今日は とても 良い天気ですね"),
                     ("コーヒーを飲みます。", "こーひーを飲みます。")], in: "ja", true)
        assertHeard([("今日はとても良い天気ですね。", "今日は良い天気ですね。"),
                     ("今日はとても良い天気ですね。", "今日はとても良い天気でした。")], in: "ja", false)
    }

    /// Times, money, percentages and titles as Whisper wrote them down for correct takes, and as they are said.
    func testOtherLanguagesMatchTheWaysTheirFormsAreReadAloud() {
        let train = "Der Zug fährt heute um 14:05 Uhr ab.", price = "Das kostet 1.299,99 € im Laden."
        assertHeard([(train, "Der Zug fährt heute um 14.05 Uhr ab."), (train, "Der Zug fährt heute um 14 Uhr 5 ab."), (train, "Der Zug fährt heute um vierzehn Uhr fünf ab."),
                     (price, "Das kostet 1299,99 Euro im Laden."), (price, "Das kostet 1299 Euro 99 im Laden."), (price, "Das kostet 1299 Euro und 99 Cent im Laden."),
                     ("Das Treffen beginnt um 9:00 Uhr.", "Das Treffen beginnt um 9 Uhr."), ("Er ist fünfunddreißig Jahre alt.", "Er ist 35 Jahre alt."),
                     ("Etwa 12,5 % der Leute waren dagegen.", "Etwa 12,5 Prozent der Leute waren dagegen."),
                     ("Es sind 30 °C bei Dr. Weiß.", "Es sind dreißig Grad Celsius bei Doktor Weiß.")], in: "de", true)
        assertHeard([(train, "Der Zug fährt heute um 14.15 Uhr ab."), (train, "Der Zug fährt heute um 14 Uhr ab."), (price, "Das kostet 1299 im Laden."),
                     (price, "Das kostet 1299 Euro im Laden."), ("Er ist fünfunddreißig Jahre alt.", "Er ist 53 Jahre alt."),
                     ("Etwa 12,5 % der Leute waren dagegen.", "Etwa 12 Prozent der Leute waren dagegen.")], in: "de", false)

        let part = "Le train part à 14 h 05 aujourd'hui."
        assertHeard([(part, "Le train part à 14h05 aujourd'hui."), (part, "Le train part à quatorze heures cinq aujourd'hui."),
                     ("La réunion commence à 9 heures.", "La réunion commence à 9h."), ("M. Dupont arrive le 1er mars.", "Monsieur Dupont arrive le premier mars."),
                     ("Environ 12,5 % des gens étaient contre.", "Environ 12,5 pour cent des gens étaient contre."), ("Il a coûté 35 €.", "Il a coûté 35 euros.")], in: "fr", true)
        assertHeard([(part, "Le train part à 14h15 aujourd'hui."), ("La réunion commence à 9 heures.", "La réunion commence à 10h."),
                     ("M. Dupont arrive le 3 mars.", "Madame Dupont arrive le 3 mars.")], in: "fr", false)

        let sale = "El tren sale a las 14:05 hoy."
        assertHeard([(sale, "El tren sale a las 14.05. hoy."), (sale, "El tren sale a las catorce cinco hoy."), ("El Sr. García llega el 3 de marzo.", "El señor García llega el 3 de marzo."),
                     ("Cerca del 12,5 % votó en contra.", "Cerca del 12,5 por ciento votó en contra.")], in: "es", true)
        assertHeard([(sale, "El tren sale a las 14.05."), (sale, "El tren sale a las 4.05 hoy."), ("El Sr. García llega el 3 de marzo.", "La señora García llega el 3 de marzo.")], in: "es", false)
    }

    func testAppleMayWriteAnAmountInTwoParts() {
        assertHeard([("It costs £8.95 to send.", "It costs £8 95 to send."), ("It costs £8.05 to send.", "It costs £8 5 to send.")], true, heardBy: [.apple])
        assertHeard([("It costs £8.95 to send.", "It costs £8 95 to send."), ("Visit www.example.org today.", "Visit ww.example.org today.")], false, heardBy: [.exact])
        assertHeard([("Visit www.example.org today.", "Visit ww.example.org today.")], true, heardBy: [.apple])
        assertHeard([("It costs £8.95 to send.", "It costs £8 90 to send."), ("It costs £8.95 to send.", "It costs £8, 95 to send."), ("It costs £8 to send.", "It costs £8 95 to send."),
                     ("An apt remark about a fig.", "An apartment remark about a figure.")], false)
    }

    /// Whisper wrote "on 21st" for all six takes that Apple's recognizer heard with "the".
    func testOnlyWhisperMayLeaveOutTheArticleOfADay() {
        let pair = [("His appointment is on the 21st at 2:30pm.", "His appointment is on 21st at 2.30 pm.")]
        assertHeard(pair, true, heardBy: [.exact])
        assertHeard(pair, false, heardBy: [.apple])
    }

    /// Ordinals, dates, units and abbreviations, again as Whisper wrote them.
    func testOtherLanguagesMatchTheirWrittenFormsInFull() {
        let floor = "Mein Büro ist im 3. Stock.", street = "Frau Dr. Schmidt wohnt in der Hauptstr. 12."
        assertHeard([(floor, "Mein Büro ist im dritten Stock."), ("Der 2. Weltkrieg endete 1945.", "Der zweite Weltkrieg endete 1945."), ("Mein Büro ist im dritten Stock.", floor),
                     ("Am einundzwanzigsten Mai ist frei.", "Am 21. Mai ist frei."), ("Es sind nur noch drei. Das reicht.", "Es sind nur noch 3. Das reicht."),
                     ("Ich habe am 24.12. Geburtstag.", "Ich habe am 24. Dezember Geburtstag."), ("Ich habe am 24.12. Geburtstag.", "Ich habe am 24.12.Geburtstag."), ("Er kam am 03.05.2026 an.", "Er kam am 3. Mai 2026 an."),
                     ("Das Zimmer ist 20 m² groß.", "Das Zimmer ist 20 Quadratmeter groß."), ("Wir fuhren 120 km mit 80 km/h.", "Wir fuhren 120 km mit 80 Stundenkilometer."),
                     ("Der Umsatz stieg um 3,5 Mio. Euro.", "Der Umsatz stieg um 3,5 Millionen Euro."), ("Meine Nummer ist 030 1234567.", "Meine Nummer ist 030 1234 567."),
                     (street, "Frau Dr. Schmidt wohnt in der Hauptstraße, 12."), ("Das Spiel endete 3:2.", "Das Spiel endete drei zu zwei."),
                     ("Ein Dollar kostet ca. 0,92 €.", "Ein Dollar kostet circa 92 Cent."), ("Die Karte kostet 50 Cent.", "Die Karte kostet 0,50 Euro."),
                     ("Das kostet 20 € inkl. Versand, ggf. mehr.", "Das kostet zwanzig Euro inklusive Versand, gegebenenfalls mehr."),
                     ("Die Sitzung wurde auf den 12.3. um 10:30 Uhr verlegt.", "Die Sitzung wurde auf den 12. März um 10.30 Uhr verlegt.")], in: "de", true)
        assertHeard([(floor, "Mein Büro ist im vierten Stock."), ("Mein Büro ist im dritten Stock.", "Mein Büro ist im drei Stock."), (street, "Frau Schmidt wohnt in der Hauptstraße 12."),
                     ("Ich habe am 24.12. Geburtstag.", "Ich habe am 24. November Geburtstag."), ("Das Zimmer ist 20 m² groß.", "Das Zimmer ist 20 Meter groß."),
                     ("Meine Nummer ist 030 1234567.", "Meine Nummer ist 30 1234567."), ("Meine Nummer ist 0301234567.", "Meine Nummer ist 301234567."),
                     ("Ein Dollar kostet ca. 0,92 €.", "Ein Dollar kostet circa 92 Euro."), ("Ein Dollar kostet ca. 0,92 €.", "Ein Dollar kostet circa 0,22 Euro."),
                     ("Die Sitzung wurde auf den 12.3. um 10:30 Uhr verlegt.", "Die Sitzung wurde auf den 12. Mai um 10.30 Uhr verlegt.")], in: "de", false)

        let evening = "Je rentre vers huit heures et demie."
        assertHeard([(evening, "Je rentre vers 8h30."), ("Le film dure 2 heures et 10 minutes.", "Le film dure 2h10 min."), ("Mon bureau est au 3e étage.", "Mon bureau est au troisième étage."),
                     ("La chambre fait 20 m².", "La chambre fait 20 mètres carrés."), ("Nous avons roulé 120 km à 80 km/h.", "Nous avons roulé 120 kilomètres à 80 kilomètres à l'heure."),
                     ("Il y avait environ 1 250 personnes.", "Il y avait environ 1250 personnes."), ("Le match s'est terminé 3 à 2.", "Le match s'est terminé 3-2."),
                     ("Il est né le 24/12/1998.", "Il est né le 24 décembre 1998."), ("Un dollar vaut 0,92 €.", "Un dollar vaut 92 centimes."),
                     ("Il habite av. Victor Hugo, à env. 5 km.", "Il habite avenue Victor Hugo, à environ 5 kilomètres."), ("Des stylos, du papier, etc. pour demain.", "Des stylos, du papier, et cetera pour demain.")], in: "fr", true)
        assertHeard([(evening, "Je rentre vers 8h."), ("Mon bureau est au 3e étage.", "Mon bureau est au 4e étage."), ("Mon bureau est au troisième étage.", "Mon bureau est au trois étage."),
                     ("Il y avait environ 1 250 personnes.", "Il y avait environ 250 personnes.")], in: "fr", false)

        assertHeard([("La habitación mide 20 m².", "La habitación mide 20 metros cuadrados."), ("Mi oficina está en el 3.er piso.", "Mi oficina está en el tercer piso."),
                     ("Condujimos 120 km a 80 km/h.", "Condujimos 120 kilómetros a 80 kilómetros por hora."), ("La temperatura bajó a -5 °C.", "La temperatura bajó a -5 ºC."),
                     ("El partido terminó 3 a 2.", "El partido terminó 3-2."), ("Había unas 1.250 personas.", "Había unas 1,250 personas."),
                     ("La ciudad tiene 1.250.000 habitantes.", "La ciudad tiene 1,250,000 habitantes."), ("Un dólar vale 0,92 €.", "Un dólar vale 92 céntimos."),
                     ("Nació en EE. UU. y mide aprox. dos metros.", "Nació en Estados Unidos y mide aproximadamente dos metros."), ("Véase la pág. 12, etc.", "Véase la página 12, etcétera.")], in: "es", true)
        assertHeard([("Mi oficina está en el 3.er piso.", "Mi oficina está en el primer piso."), ("Había unas 1.250 personas.", "Había unas 250 personas.")], in: "es", false)

        assertHeard([("他一九九八年出生。", "他1998年出生"), ("二〇二六年是马年。", "2026年是馬年"), ("只要两百块。", "只要200块。"), ("房间里有2张桌子。", "房间里有两张桌子。"),
                     ("现在是晚上9:30。", "現在是晚上9點30分"), ("现在是晚上9:30。", "現在是晚上 9 點 30 分。"), ("我们九点半见。", "我们9:30见。"), ("他得了九点五分。", "他得了9.5分。"), ("我跑了5千米。", "我跑了5公里。")], in: "zh-Hans", true)
        assertHeard([("他一九九八年出生。", "他1999年出生"), ("只要两百块。", "只要300块。"), ("现在是晚上9:30。", "现在是晚上9点13分。")], in: "zh-Hans", false)
        assertHeard([("彼は一九九八年に生まれました。", "彼は1998年に生まれました"), ("七時半に起きます。", "7時30分に起きます。"), ("七時半に起きます。", "7 時 30 分 に 起きます。"),
                     ("今日の最高気温は32℃です。", "今日の最高気温は32度です。"), ("気温は摂氏20度です。", "気温は20度です。")], in: "ja", true)
        assertHeard([("今日の最高気温は32℃です。", "今日の最高気温は23度です。")], in: "ja", false)
        assertHeard([("내일 아침 일곱 시 반에 갑니다.", "내일 아침 7시 30분에 갑니다."), ("역까지 5 km입니다.", "역까지 5킬로미터입니다."),
                     ("기온이 30°C까지 올라갔습니다.", "기온이 30도까지 올라갔습니다."), ("기온이 30℃까지 올라갔습니다.", "기온이 섭씨 삼십 도까지 올라갔습니다.")], in: "ko", true)
        assertHeard([("기온이 30°C까지 올라갔습니다.", "기온이 13도까지 올라갔습니다."), ("기온이 30°C까지 올라갔습니다.", "기온이 30까지 올라갔습니다.")], in: "ko", false)
    }

    func testKoreanNumbersMatchInBothNumeralsWhateverTheSpaces() {
        assertHeard([("회의는 오전 아홉 시에 시작합니다.", "회의는 오전 9시에 시작합니다."), ("내일 아침 일곱 시 반에 공항에 갑니다.", "내일 아침 7시 반에 공항에 갑니다."),
                     ("그는 서울에서 십이 년 동안 살았습니다.", "그는 서울에서 12년 동안 살았습니다."), ("이 책은 만 오천 원이었습니다.", "이 책은 15,000원이었습니다."),
                     ("사과 스무 개와 커피 열한 잔 주세요.", "사과 20개와 커피 11잔 주세요."), ("삼 개월 걸렸습니다.", "3개월 걸렸습니다."),
                     ("약 12.5%가 반대했습니다.", "약 12.5 퍼센트가 반대했습니다."), ("그 책은 읽을 만합니다.", "그책은 읽을만합니다."),
                     ("저는 이제 할 수 있습니다.", "저는 이제 할수있습니다.")], in: "ko", true)
        assertHeard([("회의는 오전 아홉 시에 시작합니다.", "회의는 오전 10시에 시작합니다."), ("사과 스무 개 주세요.", "사과 21개 주세요."),
                     ("그는 서울에서 십이 년 동안 살았습니다.", "그는 서울에서 2년 동안 살았습니다.")], in: "ko", false)
    }

    /// Whisper wrote each of these for a correct take. The other characters are read the same, so what was said is the script.
    func testOtherCharactersWithTheSameReadingMatch() {
        assertHeard([("すみません、コーヒーを一杯ください。", "すみません、コーヒーをいっぱいください。"), ("水がたくさんたまっていて、遅れました。", "水がたくさん溜まっていて、遅れました。"),
                     ("今朝は雨でした。", "けさは雨でした。"), ("私の子供は学校で友達と遊んでいます。", "わたしの子どもは、学校で友達と遊んでいます。"),
                     ("会議は午前九時に始まります。", "会議は午前9時に始まります")], in: "ja", true)
        assertHeard([("コーヒーを一杯ください。", "コーヒーを二杯ください。"), ("今朝は雨でした。", "昨日は雨でした。"), ("猫が寝ています。", "犬が寝ています。")], in: "ja", false)
        assertHeard([("请拨打电话 555-0199。", "请播打电话 555-0199。"), ("大约12.5%的人反对。", "大约百分之十二点五的人反对。"), ("气温是30°C。", "气温是三十摄氏度。")], in: "zh-Hans", true)
        assertHeard([("我想买房子。", "我想卖房子。"), ("请拨打电话 555-0199。", "请拨打电话 5555-0199。")], in: "zh-Hans", false)
    }

    /// With one wrong word at the end, seven fractions took five seconds and each one more ten times as long.
    func testALineOfManyWrittenFormsIsComparedAtOnce() {
        let line = "Mix " + (20..<40).map { "1/2 cup of item \($0)" }.joined(separator: ", ") + " today."
        let start = ContinuousClock.now
        assertHeard([(line, line.replacingOccurrences(of: "1/2", with: "half a"))], in: "en_US", true)
        assertHeard([(line, line.replacingOccurrences(of: "today", with: "tonight"))], in: "en_US", false)
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(2))
    }

    /// It may be one, as in "Open 9-11", so "to" passes as well.
    func testNineElevenNeedsNoTo() {
        assertHeard([("He remembers 9-11.", "He remembers nine eleven."), ("He remembers 9-11.", "He remembers 9-11.")], true)
        assertHeard([("He remembers 9-11.", "He remembers 9."), ("He remembers 9-11.", "He remembers 9 to 12.")], false)
        assertHeard([("He remembers 9-11.", "He remembers 911.")], true, heardBy: [.apple])
        assertHeard([("He remembers 9-11.", "He remembers 911.")], false, heardBy: [.exact])
    }

    func testAHyphenAPeriodAndADateAreReadAsTheVoiceReadsThem() {
        assertHeard([("The shop is open 24-7.", "The shop is open twenty four seven."), ("Call (212)-555-0187 now.", "Call 212-555-0187 now."),
                     ("Turn it 5°-10° left.", "Turn it 5 to 10 degrees left."), ("Turn it 5°-10° left.", "Turn it 5 degrees to 10 degrees left."),
                     ("Heat it to 5°C-10°C.", "Heat it to 5 to 10 degrees Celsius."), ("We orbit the Sun.", "We orbit the sun."),
                     ("Closed on Sun.", "Closed on Sunday."), ("Open Mon., Tue. and Wed.", "Open Monday, Tuesday and Wednesday.")], in: "en_US", true)
        assertHeard([("The shop is open 24-7.", "The shop is open 24 to 7."), ("Call (212)-555-0187 now.", "Call 212 minus 555-0187 now."),
                     ("Turn it 5°-10° left.", "Turn it 5 degrees minus 10 degrees left."), ("We orbit the Sun.", "We orbit the Sunday."), ("Ask Jan.", "Ask January.")], in: "en_US", false)
        assertHeard([("歼-20战斗机很快。", "歼20战斗机很快。"), ("今天气温-5度。", "今天气温负5度。"), ("今天气温-5度。", "今天气温零下五度。"), ("昨天3度，-5度是今天。", "昨天三度，负五度是今天。"),
                     ("今天5℃-10℃。", "今天5到10摄氏度。"), ("今天5℃-10℃。", "今天5至10°C。")], in: "zh-Hans", true)
        assertHeard([("歼-20战斗机很快。", "歼负20战斗机很快。"), ("昨天3度，-5度是今天。", "昨天3度，5度是今天。"), ("今天5℃-10℃。", "今天5摄氏度零下10摄氏度。")], in: "zh-Hans", false)
        assertHeard([("アポロ-11号は月に行った。", "アポロ11号は月に行った。"), ("気温は5℃-10℃です。", "気温は5度から10度です。")], in: "ja", true)
        assertHeard([("누리호-3호가 발사되었다.", "누리호 3호가 발사되었다."), ("오늘 기온은 -5도입니다.", "오늘 기온은 마이너스 5도입니다."), ("오늘 기온은 -5도입니다.", "오늘 기온은 영하 5도입니다."),
                     ("기온은 5℃~10℃입니다.", "기온은 5도에서 10도입니다.")], in: "ko", true)
        assertHeard([("Hace 5°-10°C hoy.", "Hace 5 a 10 grados Celsius hoy.")], in: "es", true)
        assertHeard([("Siehe Kapitel 3.2.", "Siehe Kapitel 3.2."), ("Ich komme am 3.2.", "Ich komme am 3. Februar."), ("Geöffnet 24.12. bis 3.1.", "Geöffnet 24. Dezember bis 3. Januar.")], in: "de", true)
        assertHeard([("Siehe Kapitel 3.2.", "Siehe Kapitel 3. Februar.")], in: "de", false)
    }

    func testRockAndRollIsWrittenInManyWays() {
        for heard in ["Rock and roll", "Rock 'n' roll", "Rock n roll", "Rock 'n roll", "Rock ‘n’ Roll", "Rock’n’roll", "Rock-n-roll", "Rock N' roll"] { assertHeard([("Rock & roll will never die.", heard + " will never die.")], true) }
        assertHeard([("Solve for n first.", "Solve for and first."), ("Rock & roll will never die.", "Rock roll will never die.")], false)
        assertHeard([("Keep talkin' to me.", "Keep talkin’ to me.")], true)
    }

    func testARangeMatchesItsWordAndItsDash() {
        for (language, script, heard, wrong) in [
            ("zh-Hans", "这个需要3-5天。", ["这个需要三到五天。", "这个需要3至5天。", "这个需要3-5天。"], "这个需要三五天。"),
            ("zh-Hans", "营业时间是9:00-18:00。", ["营业时间是九点到十八点。", "营业时间是9:00到18:00。"], "营业时间是九点到八点。"),
            ("ja", "配送に3〜5日かかります。", ["配送に3から5日かかります。", "配送に3~5日かかります。"], "配送に3から4日かかります。"),
            ("ja", "営業時間は9:00〜18:00です。", ["営業時間は9時から18時です。", "営業時間は9:00から18:00です。"], "営業時間は9時から8時です。"),
            ("ko", "영업시간은 9:00~18:00입니다.", ["영업시간은 9시에서 18시입니다.", "영업시간은 9:00~18:00입니다."], "영업시간은 9시에서 17시입니다."),
            ("ko", "배송에 3~5일 걸립니다.", ["배송에 3에서 5일 걸립니다.", "배송에 3-5일 걸립니다."], "배송에 3에서 6일 걸립니다."),
            ("de", "Die Lieferung dauert 3–5 Tage.", ["Die Lieferung dauert drei bis fünf Tage.", "Die Lieferung dauert 3-5 Tage."], "Die Lieferung dauert drei fünf Tage."),
            ("de", "Wir haben von 9:00–18:00 Uhr geöffnet.", ["Wir haben von 9 bis 18 Uhr geöffnet.", "Wir haben von 9 Uhr bis 18 Uhr geöffnet."], "Wir haben von 9 bis 17 Uhr geöffnet."),
            ("de", "Das Spiel endete 3:2.", ["Das Spiel endete 3 zu 2.", "Das Spiel endete 3:2.", "Das Spiel endete 3-2."], "Das Spiel endete 3 zu 1."),
            ("es", "El horario es de 9:00–18:00.", ["El horario es de 9 a 18.", "El horario es de 9:00 a 18:00."], "El horario es de 9 a 17."),
            ("ko", "어제 점수는 3-2였습니다.", ["어제 점수는 3 대 2였습니다.", "어제 점수는 3:2였습니다."], "어제 점수는 3이였습니다."),
            ("ja", "昨日のスコアは3-2でした。", ["昨日のスコアは3対2でした。", "昨日のスコアは3-2でした。"], "昨日のスコアは3時でした。"),
            ("zh-Hans", "昨晚的比分是3-2。", ["昨晚的比分是三比二。", "昨晚的比分是3:2。"], "昨晚的比分是三二。"),
            ("fr", "La livraison prend 3–5 jours.", ["La livraison prend 3 à 5 jours.", "La livraison prend 3-5 jours."], "La livraison prend 3 jours."),
            ("es", "La entrega tarda 3–5 días.", ["La entrega tarda 3 a 5 días.", "La entrega tarda 3-5 días."], "La entrega tarda 3 o 5 días."),
        ] {
            assertHeard(heard.map { (script, $0) }, in: language, true)
            assertHeard([(script, wrong)], in: language, false)
        }
        assertHeard([("昨晚的比分是3-2。", "昨晚的比分是3-2。")], in: "zh-Hans", true)
        assertHeard([("Die Boeing 737-800 landet.", "Die Boeing 737 bis 800 landet."), ("Wir haben 24-7 geöffnet.", "Wir haben 24 zu 7 geöffnet."), ("Rechne 3 - 5 aus.", "Rechne 3 bis 5 aus.")], in: "de", false)
        assertHeard([("Calculez 8 - 5.", "Calculez 8 à 5.")], in: "fr", false)
        assertHeard([("Calcula 8 - 5.", "Calcula 8 a 5.")], in: "es", false)
        assertHeard([("Rufen Sie 555-1234 an.", "Rufen Sie 555-1234 an.")], in: "de", true)
    }

    /// Ming left the minus out of "Hoy hace -5 °C." in every take.
    func testALostMinusIsAWrongNumber() {
        for (language, line, right, wrong) in [
            ("en", "The balance is -$50.", ["The balance is minus $50.", "The balance is -$50."], "The balance is $50."),
            ("en", "It's -5°C today.", ["It's minus five degrees Celsius today.", "It's -5 degrees Celsius today."], "It's 5 degrees Celsius today."),
            ("de", "Der Kontostand beträgt -50 €.", ["Der Kontostand beträgt minus 50 Euro.", "Der Kontostand beträgt -50 Euro."], "Der Kontostand beträgt 50 Euro."),
            ("de", "Heute sind es -5 °C.", ["Heute sind es minus 5 Grad Celsius.", "Heute sind es -5 Grad Celsius."], "Heute sind es 5 Grad Celsius."),
            ("fr", "Le solde est de -50 €.", ["Le solde est de moins 50 euros.", "Le solde est de -50€."], "Le solde est de 50 euros."),
            ("fr", "Il fait -5 °C.", ["Il fait moins 5 degrés Celsius.", "Il fait -5 degrés Celsius."], "Il fait 5 degrés Celsius."),
            ("es", "El saldo es de -50 €.", ["El saldo es de menos 50 euros.", "El saldo es de -50 euros."], "El saldo es de 50 euros."),
            ("es", "Hoy hace -5 °C.", ["Hoy hace menos 5 grados Celsius.", "Hoy hace -5 grados Celsius."], "Hoy hace 5 grados Celsius."),
            ("ja", "今日の気温は-5℃です。", ["今日の気温はマイナス5度です。", "今日の気温は-5度です。"], "今日の気温は5度です。"),
            ("ko", "오늘 기온은 -5°C입니다.", ["오늘 기온은 영하 5도입니다.", "오늘 기온은 -5도입니다."], "오늘 기온은 5도입니다."),
            ("zh-Hans", "今天气温-5℃。", ["今天气温零下5摄氏度。", "今天气温-5°C。"], "今天气温5摄氏度。"),
            ("ja", "残高は-50ユーロです。", ["残高はマイナス50ユーロです。"], "残高は50ユーロです。"),
            ("ko", "잔액은 -50유로입니다.", ["잔액은 마이너스 50유로입니다."], "잔액은 50유로입니다."),
            ("zh-Hans", "增长率是-15%。", ["增长率是负百分之十五。", "增长率是-15%。"], "增长率是百分之十五。"),
        ] {
            assertHeard(right.map { (line, $0) }, in: language, true)
            assertHeard([(line, wrong)], in: language, false)
        }
    }

    /// Whisper always wrote "Apporter des stylos" for a correct "Apportez".
    func testFrenchEndingsThatSoundTheSameMatch() {
        assertHeard([("Apportez des stylos.", "Apporter des stylos."), ("Elle a mangé les données.", "Elle a manger les donnés."), ("Le premier hiver est passé.", "Le premier hiver est passé.")], in: "fr", true)
        assertHeard([("Elle passe devant nous.", "Elle passer devant nous."), ("Va chez Paul.", "Va cher Paul."), ("Elle a mangé.", "Elle a mangeait."), ("Apportez des stylos.", "Apporte des stylos.")], in: "fr", false)
    }

    /// macOS's tokenizer drops "跑了" from the first line and all but "今天" from the third, so neither was compared.
    func testSpacesAroundANumberHideNoWords() {
        assertHeard([("昨天我跑了 5 公里路。", "昨天我跑了5公里路"), ("昨天我跑了 5 公里路。", "昨天我跑了 5 公里路"), ("今天是2026年12月31日 。", "今天是2026年12月31日")], in: "zh-Hans", true)
        assertHeard([("昨天我跑了 5 公里路。", "昨天我走了 5 公里路"), ("今天是2026年12月31日 。", "今天不是2026年1月1日 。")], in: "zh-Hans", false)
        assertHeard([("약 12.5  %  의 사람들이 반대했습니다.", "약 12.5  %  의 사람들이 찬성했습니다."), ("약 이십 ~ 의 사람들이 반대했습니다.", "약 이십 ~ 의 사람들이 찬성했습니다.")], in: "ko", false)
    }

    /// The final-s, homophone and "wanna" rules describe English speech only.
    func testEnglishOnlyRulesDoNotApplyToOtherLanguages() {
        assertHeard([("Las casas sucias.", "Las casa sucias.")], in: "es", false)
        assertHeard([("Les amis sont là.", "Les ami sont là."), ("Le ferry part.", "Le fairy part.")], in: "fr", false)
        assertHeard([("He watched its beam sweep across the dark water.", "He watched its beams sweep across the dark water."),
                     ("The ferry docked at dawn.", "The fairy docked at dawn.")], in: "en", true)
    }

    func testAnUncertainMatchingWordCannotCertifySpeech() {
        let line = "[clears throat] The garden gate is closed."
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The garden gate is closed.", locale: english, profile: .exact, uncertainSpans: ["garden"]))
        XCTAssertTrue(WordCoverage.matches(line: line, transcript: "Ha! The garden gate is closed.", locale: english, profile: .exact, uncertainSpans: ["Ha!"]))
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The garden gate is closed.", locale: english, profile: .exact, uncertainSpans: ["closed."]))
        XCTAssertFalse(WordCoverage.matches(line: "[laughs] He left.", transcript: "He left.", locale: english, profile: .exact, uncertainSpans: ["He"]))
    }

    func testWrittenTitlesAreEquivalentButAnAcronymIsNotANameTitle() throws {
        try WordCoverage.prepare()
        XCTAssertTrue(WordCoverage.matches(line: "His name is Mister Hops.", transcript: "His name is Mr. Hops.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "Doctor Elodie is here.", transcript: "Dr. Elodie is here.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "MR results are ready.", transcript: "Mister results are ready.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "His name is Mister Hops.", transcript: "His name is Mr. Jones.", locale: english, profile: .exact))
    }

    func testACuedLineDropsAnySoundLabelButNeverAWord() {
        assertHeard([
            ("[gasps] Please wait here.", "*gasp* Please wait here."),
            ("[gasps] Please wait here.", "[Gasping] Please wait here."),
            ("[clears throat] Please wait here.", "(clears throat) Please wait here."),
            ("[whispers] Please wait here.", "(whispering) Please wait here."),
            ("<whisper>Please wait here.</whisper>", "(whispering) Please wait here."),
            ("[laughs] Please wait here.", "*gasp* Please wait here."),
            ("[giggles] Stop it, that tickles!", "(laughs) Stop it, that tickles."),
            ("[scoffs] As if anyone believes that story.", "*sniff* As if anyone believes that story."),
            ("[scoffs] As if anyone believes that story.", "(sighs) As if anyone believes that story."),
            ("[yawns] Is it morning already?", "(exhales) Is it morning already? [ Silence ]"),
            ("[coughs] Sorry, it's the dust in here.", "[coughing] Sorry, it's the dust in here. [BLANK_AUDIO]"),
            ("[icy calm] Put the letter down.", "[SOUND] Put the letter down."),
            ("[sighs] I said never.", "I said *never*."),
        ], true)
        assertHeard([
            ("Please wait here.", "*gasp* Please wait here."),
            ("<|speaker:1|> Please wait here.", "(sighs) Please wait here."),
            ("[gasps] Please wait here.", "Gasp, please wait here."),
            ("[gasps] Please say gasp.", "*gasp* Please say."),
            ("[gasps] He waits here.", "(gasps) Waits here."),
            ("[gasps] No, no, he did not wait.", "(gasps) No, he did not wait."),
            ("[sighs] I suppose we should start again.", "(sigh)"),
            ("[gasps] The door was open the whole time!", "[BLANK_AUDIO]"),
            ("[sighs] I suppose we should start again.", "*Sigh* I suppose we should stop again."),
            ("[coughs] Sorry, it's the dust in here.", "*coughs* Sorry, it's the smoke in here."),
            ("[groans] Not another Monday morning.", "(sigh) Not enough."),
            ("[sighs] I said never.", "I said *ever*."),
        ], false)
        XCTAssertFalse(WordCoverage.matches(line: "[gasps] Please wait here.", transcript: "(gasps) Please wait here.",
                                            locale: english, profile: .exact, uncertainSpans: ["Please"]))
        XCTAssertTrue(WordCoverage.matches(line: "[gasps] Please wait here.", transcript: "(gasps) Please wait here.",
                                           locale: english, profile: .exact, uncertainSpans: ["(gasps)"]))
    }

    func testAnyCueLetsAnInterjectionBeInsertedButNeverReplaceAWord() {
        assertHeard([
            ("[groans] Not another Monday morning.", "Ugh, not another Monday morning."),
            ("[groans] Not another Monday morning.", "Oh. Not another Monday morning."),
            ("[yawns] Is it morning already?", "Ugh. Is it morning already?"),
            ("[icy calm] Put the letter down.", "Mm. Put the letter down."),
            ("[sarcastic and deadpan] Oh good, another fire drill.", "Pfft. Oh good, another fire drill."),
        ], true)
        assertHeard([
            ("Not another Monday morning.", "Ugh, not another Monday morning."),
            ("<|speaker:0|> Not another Monday morning.", "Oh. Not another Monday morning."),
            ("[groans] Not another Monday morning.", "Ugh, not another morning."),
            ("[groans] Oh, not again.", "Ugh, not again."),
            ("[groans] Oh, not again.", "Not again."),
            ("[sarcastic and deadpan] Oh good, another fire drill.", "Oh good, another fire alarm."),
            ("[Enunciate each word precisely] The quick brown fox.", "The quick brown ugh."),
        ], false)
    }

    func testAParenthesizedStageDirectionIsACueButSpokenParenthesesAreWords() {
        let line = "(laughing) That is the worst idea I have ever heard."
        assertHeard([
            (line, "That is the worst idea I have ever heard."),
            (line, "(laughs) That is the worst idea I have ever heard."),
            (line, "Ha ha. That is the worst idea I have ever heard."),
            ("Fine. (Sighs heavily) Let us go.", "Fine. Let us go."),
            ("I know (beat) you did it.", "I know, you did it."),
        ], true)
        assertHeard([
            (line, "That is the worst idea I ever heard."),
            (line, "That is the best idea I have ever heard."),
            ("I told him (twice) already.", "I told him already."),
            ("(And I mean it) go home.", "Go home."),
            ("(She laughs) Go home.", "Go home."),
            ("(laughing at the sheer nerve of it) Go home.", "Go home."),
            ("I told him (twice) already.", "Ugh, I told him twice already."),
        ], false)
    }

    func testOldConfigurationDefaultsToRequiredChecks() throws {
        let old = Data(#"{"temperature":0.7,"maxRetries":0,"minSpokenRatio":0}"#.utf8)
        let config = try JSONDecoder().decode(GenerationConfig.self, from: old)
        XCTAssertEqual(config.wordVerification, .required)
        XCTAssertEqual(config.maxRetries, 0)
        XCTAssertEqual(try GenerationPlan(SpeechRequest(text: "Hello.", config: config)).streaming, .sentence)
        XCTAssertEqual(GenerationConfig.make(expressiveness: 0.5).wordVerification, .required)
    }

    func testNumericSignsDecimalsAndPercentCannotDisappear() {
        for (written, spoken) in [("-12", "minus twelve"), ("−12.5", "minus twelve point five"),
                                  ("+12.5", "plus twelve point five"), ("12.5%", "twelve point five percent"),
                                  (".5%", "zero point five percent")] {
            XCTAssertTrue(WordCoverage.matches(line: "The result is \(written).", transcript: "The result is \(spoken).", locale: english, profile: .exact), written)
        }
        XCTAssertFalse(WordCoverage.matches(line: "The temperature is -12 degrees.", transcript: "The temperature is twelve degrees.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "The result is +12.", transcript: "The result is twelve.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "Revenue rose 12.5%.", transcript: "Revenue rose twelve five.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "Revenue rose 12.5%.", transcript: "Revenue rose twelve point five.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "The result is 12.5.", transcript: "The result is twelve five.", locale: english, profile: .exact))
    }

    /// A script's dates, times, fractions and abbreviations as Ming and
    /// Drama 3 read them aloud and as the recognizers wrote them down.
    func testWrittenFormsMatchTheWaysTheyAreReadAloud() {
        assertHeard([
            ("The deadline is July 4 this year.", "The deadline is July 4th this year."),
            ("The deadline is July 4 this year.", "The deadline is the fourth of July this year."),
            ("The deadline is July 4th this year.", "The deadline is the 4th of July this year."),
            ("The concert is on December 12th.", "The concert is on December 12."),
            ("The concert is on December twelfth.", "The concert is on December 12."),
            ("On June 21, 2024, it rained.", "On the 21st of June 2024, it rained."),
            ("We met on 14 February 2019 in Paris.", "We met on 14th February, 2019 in Paris."),
            ("We met on 14 February 2019 in Paris.", "We met on February 14th 2019 in Paris."),
            ("We met on the 3rd of March.", "We met on the third of March."),
            ("The invoice is due on Dec. 31, 2026.", "The invoice is due on December 31st, 2026."),
            ("The invoice is due in Sept. 2026.", "The invoice is due in September 2026."),
            ("The release went out on 2026-10-05.", "The release went out on October 5, 2026."),
            ("The release went out on 2026-10-05.", "The release went out on the 5th of October 2026."),
            ("The form is dated 7/4/2026.", "The form is dated July 4th, 2026."),
            ("The form is dated 7/4/2026.", "The form is dated the 7th of April 2026."),
            ("The doors open at 9:00 and close at 5:00.", "The doors open at 9 o'clock and close at five."),
            ("The doors open at 9:00 and close at 5:00.", "The doors open at nine and close at 5 o'clock."),
            ("The doors open at nine and close at five o'clock.", "The doors open at 9:00 and close at 5:00."),
            ("Open 9:00-5:00.", "Open nine to five."),
            ("Your call is at 11:00 a.m. on Tuesday.", "Your call is at 11 AM on Tuesday."),
            ("The store closes at 10 PM tonight.", "The store closes at 10pm tonight."),
            ("Add 1/2 cup of sugar.", "Add one half cup of sugar."),
            ("Add ½ cup of sugar.", "Add half a cup of sugar."),
            ("Stir in 1 1/2 cups of flour.", "Stir in one and a half cups of flour."),
            ("Stir in 1½ cups of flour.", "Stir in one and a half cups of flour."),
            ("Stir in 1 1/2 cups of flour.", "Stir in 1.5 cups of flour."),
            ("Stir in one and a half cups of flour.", "Stir in 1.5 cups of flour."),
            ("Is that it? No. 5 more came.", "Is that it? No, five more came."),
            ("Well, 2 + 2 = 4 after all.", "Well, 2 +2 equals 4 after all."),
            ("Well, 2 + 2 = 4 after all.", "Well, two plus two equals four after all."),
            ("Two plus two equals four.", "2 + 2 = 4."),
            ("The room is 3 x 4 metres.", "The room is 3 by 4 metres."),
            ("Order 2 x 500 ml bottles.", "Order 2 X 500 millilitre bottles."),
            ("Order 2 x 500 ml bottles.", "Order two by five hundred millilitre bottles."),
            ("The alarm rang at oh five forty-eight.", "The alarm rang at 0548."),
            ("The alarm rang at oh five forty-eight.", "The alarm rang at 05:48."),
            ("The alarm rang at oh six thirty.", "The alarm rang at 0630."),
            ("The alarm rang at oh six thirty.", "The alarm rang at 06.30."),
            ("The alarm rang at oh six fifteen, not oh seven oh five.", "The alarm rang at 0615, not 0705."),
            ("The alarm rang at 05:08.", "The alarm rang at oh five oh eight."),
            ("We leave at oh nine hundred hours.", "We leave at 0900 hours."),
            ("Oh five forty people came.", "Oh, 5, 40 people came."),
            ("WWII ended in 1945.", "World War II ended in 1945."),
            ("WWII ended in 1945.", "World War 2 ended in 1945."),
            ("WWII ended in 1945.", "WW2 ended in 1945."),
            ("World War Two ended in 1945.", "WWII ended in 1945."),
            ("WWI ended in 1918.", "World War One ended in 1918."),
            ("I pay for Disney+ every month.", "I pay for Disney Plus every month."),
            ("My phone has 256 GB of storage.", "My phone has 256 gigabytes of storage."),
            ("The speed of light is 299,792 km/s.", "The speed of light is 299,792 kilometres per second."),
            ("The rent is $900/month.", "The rent is 900 dollars a month."),
            ("The rent is $900/month.", "The rent is $900 per month."),
            ("He lives at 221B Baker Street.", "He lives at 221 B Baker Street."),
            ("The board is 6 ft long and 10 in wide.", "The board is 6 foot long and 10 inches wide."),
            ("The ratio of boys to girls is 3:2.", "The ratio of boys to girls is 3 to 2."),
            ("We won 3:2.", "We won 3-2."),
            ("The screen is 16:9.", "The screen is 16 by 9."),
            ("The flat is 1,200 sq ft.", "The flat is 1200 SQFT."),
            ("The film lasts 2h 15m.", "The film lasts 2 hours, 15 minutes."),
            ("The film lasts 1h30.", "The film lasts one hour and thirty minutes."),
            ("We're open Mon–Fri, 9–5, and Sat 10–2.", "We're open Monday to Friday, 9 to 5, and Saturday 10 to 2."),
            ("The pool is open June–August.", "The pool is open June through August."),
            ("Volume 2, No. 7, pp. 113–120.", "Volume 2, number 7, pages 113 to 120."),
            ("The war (1939–1945) changed everything.", "The war, 1939 to 1945, changed everything."),
            ("He was king from 1998-2004.", "He was king from nineteen ninety-eight to two thousand and four."),
            ("Expect 200-300 people.", "Expect two hundred to three hundred people."),
            ("Expect 900–1,200 people.", "Expect 900 to 1,200 people."),
            ("Expect 900-1200 people.", "Expect 900 to 1,200 people."),
            ("The Lakers won 112-104.", "The Lakers won 112 to 104."),
            ("Lt. Gen. Ruiz retired in 2019.", "Lieutenant General Ruiz retired in 2019."),
            ("The baby weighed 7 lbs 6 oz at birth.", "The baby weighed 7 pounds, 6 ounces at birth."),
            ("The baby weighed 7 lbs 6 oz at birth.", "The baby weighed £7 6 ounces at birth."),
            ("Lunch - $50 at most - is on me.", "Lunch - $50 at most is on me."),
            ("It costs 7 pounds 60 at the shop.", "It costs £7.60 at the shop."),
            ("He was king from 1998 to 2004.", "He was king from 1998-2004."),
            ("My number is 555-1234.", "My number is 555 1234."),
            ("The part is number 1234-5678.", "The part is number one two three four five six seven eight."),
            ("The vote was 52–48 in favour.", "The vote was 52-48 in favor."),
            ("The parcel costs £8.95 to send.", "The parcel costs £8 and 95 pence to send."),
            ("The parcel costs £8.95 to send.", "The parcel costs £8.95 pence to send."),
            ("It's a 50-50 chance.", "It's a fifty-fifty chance."),
            ("He has 20-20 vision.", "He has 20 20 vision."),
            ("The parcel costs £8.95 to send.", "The parcel costs 8 pounds 95 pence to send."),
            ("Her class is on Thu at 3.", "Her class is on Thursday at 3."),
            ("Take Hwy 101, then exit 23A.", "Take Highway 101, then exit 23A."),
            ("The dinosaur weighed 8 tonnes.", "The dinosaur weighed 8 tons."),
            ("Visit www.example.org/help now.", "Visit www.example.org slash help now."),
            ("It costs £8.95 to send.", "It costs eight pounds ninety-five to send."),
            ("It costs £8.05 to send.", "It costs eight pounds and five pence to send."),
            ("It costs £0.50 to send.", "It costs 50 pence to send."),
            ("The meeting moved from Rm 204 to Rm 310.", "The meeting moved from room 204 to room 310."),
            ("Apt 4B is shown in Fig 3, vol 2.", "Apartment 4B is shown in figure 3, volume 2."),
            ("The file is 4.7MB in size.", "The file is 4.7 megabytes in size."),
            ("Buy a 60W bulb and a 12V battery.", "Buy a 60 watts bulb and a 12 volt battery."),
            ("Our car used 15 kWh on the trip.", "Our car used 15 kilowatt hours on the trip."),
            ("The router runs at 5 GHz.", "The router runs at 5 gigahertz."),
            ("The download runs at 100 Mbps.", "The download runs at 100 megabits per 2nd."),
            ("The song has 120 bpm.", "The song has 120 beats per minute."),
            ("A slice has 250 kcal.", "A slice has 250 kilocalories."),
            ("She rents it for 2 yrs.", "She rents it for 2 years."),
            ("Mix 250 ml of milk with 2 tbsp of honey.", "Mix 250 millilitres of milk with 2 tablespoons of honey."),
            ("The tank holds 15 gal of fuel.", "The tank holds 15 gallons of fuel."),
            ("The flat is 1,200 sq ft.", "The flat is 1200 square feet."),
            ("The 5K run starts at 7.", "The 5 k run starts at 7."),
            ("We have 10k users.", "We have ten thousand users."),
            ("It costs $10K.", "It costs $10,000."),
            ("The deal is worth $3.5M.", "The deal is worth $3.5 million."),
            ("They raised £2bn last year.", "They raised two billion pounds last year."),
            ("He lives in apt. 4B on the 2nd floor.", "He lives in apartment 4B on the second floor."),
            ("We meet in Rm. 12.", "We meet in room 12."),
            ("The bill came to $45, incl. tax.", "The bill came to $45, including tax."),
            ("He wrote E = mc² on the board.", "He wrote E equals MC squared on the board."),
            ("About 3/4 of the class passed.", "About three quarters of the class passed."),
            ("Add 3/4 cup of milk.", "Add three-quarter cup of milk."),
            ("About three quarters of the class passed.", "About 3/4 of the class passed."),
            ("About 2/3 of the class passed.", "About two thirds of the class passed."),
            ("Run 1/2 km more.", "Run half a kilometer more."),
            ("She is ranked #1 in the world.", "She is ranked number one in the world."),
            ("Take exit No. 5 on the left.", "Take exit number 5 on the left."),
            ("Take exit number five on the left.", "Take exit No. 5 on the left."),
            ("The answer is no. 5 people came.", "The answer is no. Five people came."),
            ("It was -5 degrees.", "It was negative five degrees."),
            ("It was minus five degrees.", "It was -5 degrees."),
            ("The balance is -$5.", "The balance is minus five dollars."),
            ("We grew 3x faster.", "We grew three times faster."),
            ("The room is 20 m² in size.", "The room is 20 square metres in size."),
            ("It holds 5 cm³ of water.", "It holds five cubic centimeters of water."),
            ("World War II changed everything.", "World War Two changed everything."),
            ("World War I changed everything.", "World War One changed everything."),
            ("King Henry VIII had six wives.", "King Henry the Eighth had six wives."),
            ("Open 24/7, all year round.", "Open twenty four seven, all year round."),
            ("Dial 9/11 now.", "Dial nine eleven now."),
            ("Cats, dogs & birds are welcome.", "Cats, dogs, and birds are welcome."),
            ("Rock & roll will never die.", "Rock 'n' roll will never die."),
            ("Ms. Chen lives on St. James Street.", "Miss Chen lives on Saint James Street."),
            ("Prof. Lee teaches on Main St. and Mt. Eden Rd.", "Professor Lee teaches on Main Street and Mount Eden Road."),
            ("It was England vs. France, cats vs dogs, etc.", "It was England versus France, cats versus dogs, et cetera."),
            ("I'd've gone if you'd asked me.", "I'd have gone if you'd asked me."),
            ("Her email is pat@example.com for now.", "Her email is Pat at example.com for now."),
            ("Her email is pat@example.com for now.", "Her email is pat atexample.com for now."),
            ("Visit www.example.com for the details.", "Visit www dot example dot com for the details."),
        ], true)
    }

    /// Each form still needs the right words: another day, another amount or
    /// a reading that leaves a word out never passes.
    func testWrittenFormsStillNeedTheRightWords() {
        assertHeard([
            ("The deadline is July 4 this year.", "The deadline is July 5th this year."),
            ("The deadline is July 4 this year.", "The deadline is July 14th this year."),
            ("The deadline is July 4 this year.", "The deadline is June 4th this year."),
            ("The deadline is July 4 this year.", "The deadline is the 4th this year."),
            ("The deadline is July 4 this year.", "The deadline is July this year."),
            ("The deadline is July fourth.", "The deadline is the 4th of July."),
            ("The deadline is the fourth of July.", "The deadline is July 4."),
            ("The deadline is July fourth.", "The deadline is 4 July."),
            ("The release went out on 2026-10-05.", "The release went out on October 5th."),
            ("The release went out on 2026-10-05.", "The release went out on May 10th, 2026."),
            ("The release went out on 2026-10-05.", "The release went out on October 5th, 2025."),
            ("The form is dated 7/4/2026.", "The form is dated July 7th, 2026."),
            ("The form is dated 13/4/2026.", "The form is dated April 4th, 2026."),
            ("The doors open at 9:00 and close at 5:00.", "The doors open at 9 o'clock and close at 6."),
            ("The doors open at 9:00 and close at 5:00.", "The doors open at 9 o'clock. And close."),
            ("The doors open at 9:30.", "The doors open at 9 o'clock."),
            ("Your call is at 11:00 a.m. today.", "Your call is at 11 p.m. today."),
            ("Add 1/2 cup of sugar.", "Add one cup of sugar."),
            ("Add 1/2 cup of sugar.", "Add one third cup of sugar."),
            ("Stir in 1 1/2 cups of flour.", "Stir in one half cups of flour."),
            ("Stir in 2 1/4 cups of flour.", "Stir in a quarter cups of flour."),
            ("Stir in 1 1/2 cups of flour.", "Stir in two and a half cups of flour."),
            ("Stir in 1 1/2 cups of flour.", "Stir in 2.5 cups of flour."),
            ("Take exit No. 5 on the left.", "Take exit no 5 on the left."),
            ("Well, 2 + 2 = 4 after all.", "Well, 2 2 equals 4 after all."),
            ("Well, 2 + 2 = 4 after all.", "Well, 2 minus 2 equals 4 after all."),
            ("Well, 2 + 2 = 4 after all.", "Well, 2 + 2 4 after all."),
            ("I pay for Disney+ every month.", "I pay for Disney every month."),
            ("I pay for Disney+ every month.", "I pay for Disney and every month."),
            ("My phone has 256 GB of storage.", "My phone has 256 megabytes of storage."),
            ("The speed of light is 299,792 km/s.", "The speed of light is 299,792 kilometres per hour."),
            ("The rent is $900/month.", "The rent is $900 a week."),
            ("He lives at 221B Baker Street.", "He lives at 221 Baker Street."),
            ("He lives at 221B Baker Street.", "He lives at 221 bytes Baker Street."),
            ("Our 5G network is fast.", "Our five grams network is fast."),
            ("There were 10 in the box.", "There were 10 inches the box."),
            ("The ratio of boys to girls is 3:2.", "The ratio of boys to girls is 2 to 3."),
            ("The film lasts 2h 15m.", "The film lasts 2 hours, 15 metres."),
            ("We're open Mon–Fri.", "We're open Monday, Friday."),
            ("The war (1939–1945) changed everything.", "The war, 1939 to 1946, changed everything."),
            ("The war (1939–1945) changed everything.", "The war, 1939, changed everything."),
            ("My number is 555-1234.", "My number is 555 to 1234."),
            ("The Lakers won 112-104.", "The Lakers won 112 to 114."),
            ("The baby weighed 7 lbs 6 oz at birth.", "The baby weighed £7 60 ounces at birth."),
            ("The alarm rang at oh five forty-eight.", "The alarm rang at 0558."),
            ("The alarm rang at oh five forty-eight.", "The alarm rang at 5:48."),
            ("We leave at oh nine hundred hours.", "We leave at 900 hours."),
            ("The alarm rang at oh six fifty.", "The alarm rang at 0615."),
            ("WWII ended in 1945.", "WWW ended in 1945."),
            ("WWII ended in 1945.", "World War One ended in 1945."),
            ("WWII ended in 1945.", "The war ended in 1945."),
            ("Order 2 x 500 ml bottles.", "Order 225, 500 millilitre bottles."),
            ("Order 2 x 500 ml bottles.", "Order 2 500 millilitre bottles."),
            ("The vote was 52–48 in favour.", "The vote was 5248 in favour."),
            ("The vote was 52–48 in favour.", "The vote was 52 in favour."),
            ("The parcel costs £8.95 to send.", "The parcel costs £8 and 59 pence to send."),
            ("The parcel costs £8 to send.", "The parcel costs £8 and 95 pence to send."),
            ("We saw £8 and 95 people.", "We saw £8.95 people."),
            ("It's a 50-50 chance.", "It's a fifty-sixty chance."),
            ("It's a 50-50 chance.", "It's a fifty chance."),
            ("We're open Mon–Fri.", "We're open Monday to Thursday."),
            ("Sat down, he said nothing.", "Saturday down, he said nothing."),
            ("Take Hwy 101, then exit 23A.", "Take High Y 101, then exit 23A."),
            ("It costs £8.95 to send.", "It costs eight pounds to send."),
            ("It costs £8.05 to send.", "It costs eight pounds fifty to send."),
            ("It costs £0.50 to send.", "It costs 50 pounds to send."),
            ("Our car used 15 kWh on the trip.", "Our car used 15 kilowatts on the trip."),
            ("The flat is 1,200 sq ft.", "The flat is 1200 square meters."),
            ("We have 10k users.", "We have ten users."),
            ("The deal is worth $3.5M.", "The deal is worth $3.5 billion."),
            ("The bill came to $45, incl. tax.", "The bill came to $45, excluding tax."),
            ("Well, 2 + 2 = 4 after all.", "Well, 2 plus 2 and 4 after all."),
            ("About 3/4 of the class passed.", "About three quarters of the class path."),
            ("About 3/4 of the class passed.", "About three of the class passed."),
            ("About 3/4 of the class passed.", "About one quarter of the class passed."),
            ("She is ranked #1 in the world.", "She is ranked one in the world."),
            ("She is ranked #1 in the world.", "She is ranked number two in the world."),
            ("It was -5 degrees.", "It was five degrees."),
            ("The balance is -$5.", "The balance is five dollars."),
            ("We grew 3x faster.", "We grew three faster."),
            ("The room is 20 m² in size.", "The room is 20 metres in size."),
            ("The room is 20 m² in size.", "The room is 20 square feet in size."),
            ("World War II changed everything.", "World War Three changed everything."),
            ("World War II changed everything.", "World War changed everything."),
            ("Malcolm X spoke here.", "Malcolm the tenth spoke here."),
            ("Open 24/7, all year round.", "Open twenty four, all year round."),
            ("Cats, dogs & birds are welcome.", "Cats, dogs, birds are welcome."),
            ("Ms. Chen lives on St. James Street.", "Mister Chen lives on Saint James Street."),
            ("Ms. Chen lives on St. James Street.", "Miss Chen lives on James Street."),
            ("It was England vs. France.", "It was England France."),
            ("The cat sat.", "The cat Saturday."),
            ("I'd've gone if you'd asked me.", "I have gone if you'd asked me."),
            ("Her email is pat@example.com for now.", "Her email is Pat Expo for now."),
            ("Her email is pat@example.com for now.", "Her email is pat example.com for now."),
            ("Visit example.com for the details.", "Visit example.org for the details."),
        ], false)
    }

    /// Apple writes some numbers in ways only its transcripts are forgiven for.
    func testApplesHalfWrittenNumbersAreForgivenOnlyInItsTranscripts() {
        let pairs = [
            ("Version 3.1 is out today.", "Version 3.one is out today."),
            ("The U.S. economy grew by 2.1% in Q2.", "The US economy grew by 2.one% in Q2."),
            ("Stir in 1 1/2 cups of flour.", "Stir in one.5 cups of flour."),
            ("Stir in 1 1/2 cups of flour.", "Stir in one. 5 cups of flour."),
            ("The city grew from 1.1 million to 1.4 million.", "The city grew from one.10000 to one.4 million."),
            ("The city grew from 1.1 million to 1.4 million.", "The city grew from one.1000000 to one.4 million."),
            ("The city grew from 1.1 million to 1.4 million.", "The city grew from 110000000 to 14 million."),
            ("Open 24/7, all year round.", "Open 247 all year round."),
            ("The balance is -$50.", "The balance is - $50."),
            ("The balance is minus $50.", "The balance is - $50."),
        ]
        assertHeard(pairs, true, heardBy: [.apple])
        assertHeard(pairs, false, heardBy: [.exact])
        assertHeard([("Version 3.1 is out today.", "Version 3.two is out today."), ("Version 3.1 is out today.", "Version 3."),
                     ("They raised 2.5 million.", "They raised 2.6 million."), ("Open 24/7.", "Open 248.")], false)
        assertHeard([("They raised 2.5 million.", "They raised 2.5 million."), ("It is 2.5 kg.", "It is 2.5 kilograms."),
                     ("Call 555 247 1234 now.", "Call 555 247 1234 now."), ("Call 555 247 1234 now.", "Call 555-247-1234 now.")], true)
    }

    /// A form is one token, so a word after it keeps its place in the transcript.
    func testAWordAfterAWrittenFormKeepsItsPlace() {
        let line = "We close on July 4. Then we rest."
        for (heard, place) in [("We close on July 4th. Then we rest.", 5), ("We close on the fourth of July. Then we rest.", 7), ("We close on July 4. Then we rest.", 4)] {
            XCTAssertEqual(WordCoverage.unambiguousHeardOrdinal(line: line, transcript: heard, expectedOrdinal: 4, locale: english, profile: .apple), place, heard)
        }
    }

    func testNumericOrdinalsMatchTheirSpokenForms() {
        for (written, spoken) in [("1st", "first"), ("2nd", "second"), ("3rd", "third"), ("4th", "fourth"),
                                  ("11th", "eleventh"), ("12th", "twelfth"), ("13th", "thirteenth"),
                                  ("20th", "twentieth"), ("21st", "twenty first"), ("22nd", "twenty second"),
                                  ("23rd", "twenty third"), ("101st", "one hundred first")] {
            XCTAssertTrue(WordCoverage.matches(line: "The \(spoken) door is open.", transcript: "The \(written) door is open.", locale: english, profile: .exact), written)
            XCTAssertTrue(WordCoverage.matches(line: "The \(written) door is open.", transcript: "The \(spoken) door is open.", locale: english, profile: .exact), written)
        }
        XCTAssertTrue(WordCoverage.matches(line: "The twenty first door is open.", transcript: "The ２１ＳＴ door is open.", locale: english, profile: .exact))
    }

    func testOrdinalFormattingCannotHideWrongNumbersOrMissingWords() {
        for heard in ["The 2nd door is open.", "The 1st door is open again.", "The 1st is open.",
                      "The 1th door is open.", "The 01st door is open.", "The +1st door is open.",
                      "The -1st door is open.", "The - 1st door is open.", "The + 1st door is open.",
                      "The −\n1st door is open.", "The 1st5 door is open."] {
            XCTAssertFalse(WordCoverage.matches(line: "The first door is open.", transcript: heard, locale: english, profile: .exact), heard)
        }
        XCTAssertFalse(WordCoverage.matches(line: "The first door is not open.", transcript: "The 1st door is open.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: "The first door is open.", transcript: "The 1st door is open.", locale: english, profile: .exact, uncertainSpans: ["1st"]))
        XCTAssertFalse(WordCoverage.matches(line: "The first door is open.", transcript: "The 1st door is open.", locale: Locale(identifier: "de_DE"), profile: .exact))
    }

    func testClockFormattingMatchesOnlyTheExpectedTimeAtItsPosition() {
        let line = "The meeting begins on Monday at nine thirty."
        for heard in ["The meeting begins on Monday at 9.30.", "The meeting begins on Monday at 9:30."] {
            XCTAssertTrue(WordCoverage.matches(line: line, transcript: heard, locale: english, profile: .exact), heard)
        }
        XCTAssertTrue(WordCoverage.matches(line: "The meeting begins at 9:30.", transcript: "The meeting begins at nine thirty.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "Meet at nine thirty and leave at ten forty five.", transcript: "Meet at 9.30 and leave at 10.45.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "The value is at nine point three. Meet at nine thirty.",
                                           transcript: "The value is at 9.30. Meet at 9.30.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "[sighs] Meet at nine thirty.", transcript: "Ha! Meet at 9.30.", locale: english, profile: .exact))
    }

    func testClockFormattingPreservesDecimalsSignsAndConfidence() {
        let line = "The meeting begins at nine thirty."
        for time in ["9.45", "10.30", "9.300", "9.30%", "9.30kg", "-9.30", "+9.30", "9.30.5", "9:30:45", "29.30"] {
            XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The meeting begins at \(time).", locale: english, profile: .exact), time)
        }
        XCTAssertFalse(WordCoverage.matches(line: "The meeting does not begin at nine thirty.", transcript: "The meeting begins at 9.30.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The meeting begins at 9.30.", locale: english, profile: .exact, uncertainSpans: ["9.30"]))
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The meeting begins at nine point three.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "The value is at 9.30.", transcript: "The value is at nine point three.", locale: english, profile: .exact))
        // A written pair "9.30" reads as "nine thirty", as in a price or an Australian clock time.
        XCTAssertTrue(WordCoverage.matches(line: "The value is 9.30.", transcript: "The value is nine thirty.", locale: english, profile: .exact))
        XCTAssertTrue(WordCoverage.matches(line: "Set it at nine thirty percent.", transcript: "Set it at 9.30 %.", locale: english, profile: .exact))
        for heard in ["Meet at 9.30-5.", "Meet at 9.30/5.", "Meet at 9.30 / 5.", "Meet at 9.30 +5.",
                      "Meet at 9.30 × 5.", "Meet at 9.30 * 5.", "Meet at 9.30 ÷ 5.", "Meet at 9.30 – 5."] {
            XCTAssertFalse(WordCoverage.matches(line: "Meet at nine thirty five.", transcript: heard, locale: english, profile: .exact), heard)
        }
        XCTAssertTrue(WordCoverage.matches(line: "Meet at nine thirty zero point five.", transcript: "Meet at 9.30 .5.", locale: english, profile: .exact))
        XCTAssertFalse(WordCoverage.matches(line: line, transcript: "The meeting begins at 9.30.", locale: Locale(identifier: "fr_FR"), profile: .exact))
    }
}
