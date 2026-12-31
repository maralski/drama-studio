// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class ScriptLanguageTests: XCTestCase {
    func testInstalledLocaleSelectionHonorsPreferencesAndDoesNotDependOnAssetOrder() {
        let australian = Locale(identifier: "en_AU"), american = Locale(identifier: "en_US"), canadian = Locale(identifier: "en_CA")
        for installed in [[canadian, american, australian], [american, australian, canadian], [australian, canadian, american]] {
            XCTAssertEqual(ScriptLanguage.preferredLocale(language: "en", installed: installed, preferences: ["en-AU"]), australian)
            XCTAssertEqual(ScriptLanguage.preferredLocale(language: "en", installed: installed, preferences: ["en-US", "en-AU"]), american)
            XCTAssertEqual(ScriptLanguage.preferredLocale(language: "en", installed: installed, preferences: ["fr-FR"]), australian)
        }
        XCTAssertNil(ScriptLanguage.preferredLocale(language: "fr", installed: [australian], preferences: ["en-AU"]))
        XCTAssertEqual(ScriptLanguage.preferredLocale(language: "zh-Hans", installed: [Locale(identifier: "zh_Hant_TW"), Locale(identifier: "zh_Hans_CN")],
                                                     preferences: ["zh-Hant-TW"]), Locale(identifier: "zh_Hans_CN"))
    }

    func testConfidenceAndMixedLanguagePolicy() throws {
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["en": 0.99], segments: [["en": 0.99], ["en": 0.95]]), "en")
        XCTAssertThrowsError(try ScriptLanguage.choose(overall: ["en": 0.5, "fr": 0.5], segments: []))
        XCTAssertThrowsError(try ScriptLanguage.choose(overall: [:], segments: []))
        XCTAssertThrowsError(try ScriptLanguage.choose(overall: ["en": 0.9], segments: [["en": 0.99], ["ja": 0.99]]))
    }

    /// Catches a one-word line refused as uncertain, or read in whatever
    /// language the recognizer guessed: "Hi." came back Catalan at 0.80.
    func testALineTooShortToTellIsReadInTheFallbackLanguage() throws {
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["en": 0.23, "nl": 0.13], segments: [], short: true, fallback: "en"), "en")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["ca": 0.80, "tr": 0.07], segments: [], short: true, fallback: "en"), "en")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["it": 0.93], segments: [], short: true, fallback: "fr"), "fr")
        XCTAssertEqual(try ScriptLanguage.choose(overall: [:], segments: [], short: true, fallback: "en"), "en")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["es": 0.98], segments: [], short: true, fallback: "en"), "es", "a short line the recognizer is sure of keeps its language")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["ja": 1.0], segments: [], short: true, fallback: "en"), "ja", "another script is never the fallback's language")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["zh-Hant": 0.80, "zh-Hans": 0.20], segments: [], short: true, fallback: "en"), "zh-Hant")
        XCTAssertThrowsError(try ScriptLanguage.choose(overall: ["bg": 0.53, "ru": 0.42], segments: [], short: true, fallback: "en"))
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["ca": 0.80], segments: [], short: true), "ca", "without a fallback, detection decides as before")

        XCTAssertEqual(try ScriptLanguage.choose(overall: ["es": 0.80], segments: [], fallback: "en"), "es", "a longer line needs only 0.75")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["en": 0.5, "nl": 0.4], segments: [], fallback: "en"), "en", "an uncertain longer line is read in the fallback")
        XCTAssertThrowsError(try ScriptLanguage.choose(overall: ["en": 0.9], segments: [["en": 0.99], ["ja": 0.99]], fallback: "en"), "the fallback never hides mixed languages")

        for line in ["Hi.", "Goodbye.", "No.", "Hello.", "Okay.", "[laughs] Stop!", "42."] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en"), "en", line)
        }
        XCTAssertEqual(try ScriptLanguage.identify("こんにちは。", fallback: "en"), "ja")
        XCTAssertEqual(try ScriptLanguage.identify("Guten Morgen. Wie geht es dir heute?", fallback: "en"), "de")
        XCTAssertThrowsError(try ScriptLanguage.identify("Goodbye."), "detection alone cannot tell")
    }

    /// "They have lived in Beijing for twelve years" is written the same in both scripts, and was refused as uncertain.
    func testAChineseSentenceBothScriptsShareIsChinese() throws {
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["zh-Hant": 0.47, "zh-Hans": 0.47, "ja": 0.06], segments: [["zh-Hant": 0.47, "zh-Hans": 0.47]], fallback: "en"), "zh-Hans")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["zh-Hans": 0.9, "zh-Hant": 0.1], segments: [["zh-Hans": 1], ["zh-Hant": 0.55, "zh-Hans": 0.43]], fallback: "en"), "zh-Hans",
                       "nor does it make a script mix languages")
        for line in ["他在北京住了十二年。", "今天是2026年12月31日。", "他在北京住了十二年。价格是1299元。"] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en").prefix(2), "zh", line)
        }
    }

    /// Both Spanish lines were taken for English, the user's language, spoken as English and refused.
    func testALongerLineIsNotReadInALanguageThatIsRuledOut() throws {
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["es": 0.51, "ca": 0.49], segments: [], fallback: "en"), "es")
        XCTAssertEqual(try ScriptLanguage.choose(overall: [:], segments: [], fallback: "en"), "en")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["ca": 0.52, "es": 0.30, "ro": 0.17], segments: [], fallback: "en"), "es", "an uncertain line is likelier in a language the engines speak")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["pt": 0.70, "es": 0.20], segments: [], fallback: "en"), "pt", "unless it is far likelier in another")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["ca": 0.80, "es": 0.10], segments: [], fallback: "en"), "ca")
        for line in ["El tren llega a las 7:30.", "Condujimos 120 km a 80 km/h por la autopista."] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en"), "es", line)
        }
        for line in ["It ran 5 km at 20 km/h.", "Call 555-0199 before noon.", "2 + 2 = 4", "12, 13, 14, 15, 16."] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en"), "en", line)
        }
    }

    /// The first two were taken for Portuguese and Indonesian, which Ming refuses to speak.
    func testALineOfMostlyNumbersNeedsMoreEvidenceForAnUnusualLanguage() throws {
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["pt": 0.93], segments: [], mostlyNumbers: true, fallback: "en"), "en")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["pt": 0.96], segments: [], mostlyNumbers: true, fallback: "en"), "pt")
        XCTAssertEqual(try ScriptLanguage.choose(overall: ["fr": 0.91], segments: [], mostlyNumbers: true, fallback: "en"), "fr")
        for (line, language) in ["Volume 2, No. 7, pp. 113–120.": "en", "Level 2, bay 14.": "en", "Apt. 4B, 221 Baker St.": "en", "Chapter 3, page 45.": "en",
                                 "Er wiegt 72,5 kg.": "de", "Hauptstr. 12, 10115 Berlin.": "de", "Il pèse 72,5 kg.": "fr", "Capítulo 3, página 45.": "es"] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en"), language, line)
        }
    }

    func testAnAmpersandIsReadAsAWord() throws {
        for (line, language) in [("Rock & roll will never die.", "en"), ("Will Smith & Co. never die.", "en"), ("Die Musik & der Tanz gefallen mir sehr.", "de"), ("Le pain & le vin sont sur la table.", "fr")] {
            XCTAssertEqual(try ScriptLanguage.identify(line, fallback: "en"), language, line)
        }
        XCTAssertEqual(try ScriptLanguage.identify("Die Musik & der Tanz gefallen mir sehr.", fallback: "de"), "de")
    }

    func testARequestsLanguageIsItsOwnBeforeItsTexts() throws {
        var request = SpeechRequest(text: "Guten Morgen. Wie geht es dir heute?")
        XCTAssertEqual(try ScriptLanguage.language(of: request), "de")
        request.language = "en"
        XCTAssertEqual(try ScriptLanguage.language(of: request), "en")
        XCTAssertEqual(try ScriptLanguage.language(of: SpeechRequest(text: "Goodbye.")), ScriptLanguage.userLanguage)
    }

    func testAnAppleModelChecksOnlyWhenTheRecognizerRunsAndTheLanguageIsInstalled() {
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(ScriptLanguage.appleModel(recognizerAvailable: false, locale: english, installed: [english]), .missing(.recognizer),
                       "an installed model is no use without the recognizer, and the notice must say so")
        XCTAssertEqual(ScriptLanguage.appleModel(recognizerAvailable: true, locale: nil, installed: [english]), .missing(.model))
        XCTAssertEqual(ScriptLanguage.appleModel(recognizerAvailable: true, locale: Locale(identifier: "fr_FR"), installed: [english]), .missing(.model))
        let australian = Locale(identifier: "en_AU")
        XCTAssertEqual(ScriptLanguage.appleModel(recognizerAvailable: true, locale: english, installed: [australian]), .model(australian))
        guard case .model(let exact) = ScriptLanguage.appleModel(recognizerAvailable: true, locale: english,
                                                                  installed: [australian, Locale(identifier: "en-US")]) else { return XCTFail("no model") }
        XCTAssertEqual(exact.identifier(.bcp47), "en-US")
    }

    /// Streamed responses send these before the audio, so they must refuse
    /// what the engine's own check would, and name the notice it would add.
    func testNoticesBeforeTheRunRefuseWhatTheCheckCannotHear() async throws {
        guard #available(macOS 26, *) else { throw XCTSkip("checked generation requires macOS 26") }
        for (text, language, reason) in [("ᎣᏏᏲ", "chr" as String?, "doesn't know Cherokee"),
                                         ("This is a complete English sentence. これは日本語で書かれた完全な文章です。", nil, "mixes languages")] {
            do {
                _ = try await LocalWordVerifier.notices(text: text, language: language, config: GenerationConfig())
                XCTFail("\(reason): no error")
            } catch SpeechVerificationError.language(let message) {
                XCTAssertTrue(message.contains(reason), message)
            }
        }
        var unchecked = GenerationConfig()
        unchecked.wordVerification = .uncheckedPreview
        let skipped = try await LocalWordVerifier.notices(text: "ᎣᏏᏲ", language: "chr", config: unchecked)
        XCTAssertEqual(skipped, [], "an unchecked request has no word check to refuse it")
    }

    /// The request, not the Mac, is at fault, so this is a bad request and
    /// fails before any recognizer starts.
    func testALanguageNoRecognizerKnowsFailsAsTheRequestsLanguage() {
        guard #available(macOS 26, *) else { return }
        XCTAssertThrowsError(try LocalWordVerifier.prepare(lines: ["ᎣᏏᏲ. ᏙᎯᏧ?"], language: "chr", config: GenerationConfig(), shouldContinue: { true })) {
            guard case SpeechVerificationError.language = $0 else { return XCTFail("Unexpected \($0)") }
            XCTAssertEqual($0.localizedDescription,
                           "Cannot check the generated words: Drama Studio's speech recognizer doesn't know Cherokee, so it can't check words in it.")
        }
    }

    /// whisper names some languages by older codes.
    func testTheIndependentRecognizerHearsEachLanguageByItsWhisperCode() {
        XCTAssertEqual(LocalWordVerifier.recognitionLanguage("zh-Hans"), "zh")
        XCTAssertEqual(LocalWordVerifier.recognitionLanguage("es-MX"), "es")
        XCTAssertEqual(LocalWordVerifier.recognitionLanguage("nb"), "no")
        XCTAssertEqual(LocalWordVerifier.recognitionLanguage("jv"), "jw")
    }

    func testActualEnglishCueScriptIsIdentifiedWithoutReadingTheCueAsSpeech() throws {
        XCTAssertEqual(try ScriptLanguage.identify("[with bright eager excitement] They said yes! [gasps] They actually said yes, and we start on Monday!"), "en")
    }
    func testMixedScriptFailsBeforeAnyModelLoadOrAudioEvent() async throws {
        guard #available(macOS 26, *) else { throw XCTSkip("native word verification requires macOS 26") }
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let engine = DramaSynthesizer(location: ModelLocation(directory: missing), codecDirectory: missing)
        var events = 0
        do {
            for try await _ in engine.synthesize(SpeechRequest(text: "This is a complete English sentence. これは日本語で書かれた完全な文章です。")) { events += 1 }
            XCTFail("A mixed-language request became successful")
        } catch let error as SpeechVerificationError {
            XCTAssertTrue(error.localizedDescription.contains("mixes languages"))
        }
        XCTAssertEqual(events, 0)
        XCTAssertFalse(engine.isLoaded)
    }

}
