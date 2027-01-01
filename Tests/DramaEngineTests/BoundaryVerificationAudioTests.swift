// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class BoundaryVerificationAudioTests: XCTestCase {
    private func samples(_ name: String) throws -> [Float] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "wav", subdirectory: "Fixtures"))
        return try ReferenceAudio.load(url: url)
    }
    private func verifier(_ text: String) throws -> LocalWordVerifier {
        let config = GenerationConfig()
        return try XCTUnwrap(LocalWordVerifier.prepare(lines: GenerationPlan(SpeechRequest(text: text, config: config)).chunks.map(\.line),
                                                        config: config, shouldContinue: { true }))
    }
    func testNightOwlPairUsesOnlyThePlanBoundExperiment() throws {
        let line = "[gasps] <whisper>The blue window is open. Please close it quietly.</whisper>"
        let checker = try verifier(line)
        let original = try samples("night-owl-boundary")
        var caller = Array(original[..<94_208])
        let left = try XCTUnwrap(checker.checkUnit(samples: caller, at: 0, shouldContinue: { true }))
        caller[0] = 1
        XCTAssertEqual(left.verifiedSamples, Array(original[..<94_208]))
        let right = try XCTUnwrap(checker.checkUnit(samples: Array(original[94_208...]), at: 1, shouldContinue: { true }))
        XCTAssertTrue(try checker.checkAdjacent(left, right, shouldContinue: { true }))
        XCTAssertFalse(try checker.check(samples: original, line: line, shouldContinue: { true }),
                       "Arbitrary complete-file checks must not acquire the generated-boundary exception")
        XCTAssertThrowsError(try checker.checkAdjacent(right, left, shouldContinue: { true }))
        let other = try verifier(line)
        XCTAssertThrowsError(try other.checkAdjacent(left, right, shouldContinue: { true }))
        XCTAssertThrowsError(try checker.checkAdjacent(left, right, shouldContinue: { false }))
        XCTAssertThrowsError(try checker.checkAdjacent(left, right, shouldContinue: { true }),
                             "Cancellation retires the session instead of reviving earlier proofs")
    }
    /// Drama 3 said both sentences. Apple's recognizer hears each alone, but in the pair it writes
    /// "Everyone was asleep. down the stairs in the dark."
    func testAWhisperAfterANormalVoiceIsHeardByTheIndependentRecognizer() throws {
        let clip = try samples("whisper-after-voice"), voice = "Everyone was asleep. ", seam = 92_160
        func pair(_ whispered: String, second: ArraySlice<Float>? = nil) throws -> Bool? {
            let checker = try verifier(voice + whispered)
            guard let left = try checker.checkUnit(samples: Array(clip[..<seam]), at: 0, shouldContinue: { true }),
                  let right = try checker.checkUnit(samples: Array(second ?? clip[seam...]), at: 1, shouldContinue: { true }) else { return nil }
            return try checker.checkAdjacent(left, right, shouldContinue: { true })
        }
        XCTAssertEqual(try pair("<whisper>We crept down the stairs in the dark.</whisper>"), true)
        XCTAssertEqual(try pair("[whispering] We crept down the stairs in the dark."), true)
        XCTAssertEqual(try pair("We crept down the stairs in the dark."), false, "nothing says it is a whisper, so both recognizers must hear the pair")
        XCTAssertNil(try pair("<whisper>We crept down the stairs in the park.</whisper>"), "alone, both must hear the right words")
        XCTAssertNil(try pair("<whisper>We crept down the stairs in the dark.</whisper>", second: clip[(seam + 40_000)...]), "a whisper without its first words")
    }
    /// Ming said both sentences right. Apple hears "$1,299.99" in the first one alone and "$129.99" in the
    /// pair, so the app refused six takes of the second sentence, each for the same price.
    func testAPriceHeardRightAloneDoesNotFailTheSentenceAfterIt() throws {
        let clip = try samples("price-before-a-sentence"), seam = 239_904, next = " We orbit the Sun."
        let checker = try verifier("The new laptop costs $1,299.99." + next)
        let left = try XCTUnwrap(checker.checkUnit(samples: Array(clip[..<seam]), at: 0, shouldContinue: { true }))
        let right = try XCTUnwrap(checker.checkUnit(samples: Array(clip[seam...]), at: 1, shouldContinue: { true }))
        XCTAssertTrue(try checker.checkAdjacent(left, right, shouldContinue: { true }))
        XCTAssertNil(try verifier("The new laptop costs $129.99." + next).checkUnit(samples: Array(clip[..<seam]), at: 0, shouldContinue: { true }),
                     "alone, the digits count")
    }
    func testOriginalHumanRejectedCaptainPairStillFails() throws {
        let line = "[low and menacing] Ye want to know what's out past the reef? [pause] Pray ye never find out."
        let checker = try verifier(line)
        let original = try samples("captain-joined-refray")
        let left = try XCTUnwrap(checker.checkUnit(samples: Array(original[..<206_848]), at: 0, shouldContinue: { true }))
        let right = try XCTUnwrap(checker.checkUnit(samples: Array(original[206_848...]), at: 1, shouldContinue: { true }))
        XCTAssertFalse(try checker.checkAdjacent(left, right, shouldContinue: { true }),
                       "Raw proofs cannot excuse the joined refray substitution")
    }
    func testWrongWordAndClippedEndingCannotAcquireRawProofs() throws {
        let garden = try verifier("The garden gate is closed.")
        XCTAssertNil(try garden.checkUnit(samples: samples("golden-instead-of-garden"),
                                         at: 0, shouldContinue: { true }))
        let monday = try verifier("The meeting begins on Monday.")
        let original = try samples("terminal-monday")
        XCTAssertNotNil(try monday.checkUnit(samples: original, at: 0, shouldContinue: { true }))
        XCTAssertNil(try monday.checkUnit(samples: Array(original.prefix(90_846)), at: 0, shouldContinue: { true }))
        XCTAssertNil(try monday.checkUnit(samples: Array(original.prefix(107_604)), at: 0, shouldContinue: { true }))
    }
    /// Both recognizers hear the quiet sentence correctly, alone and joined, so only the wrong word fails
    /// these clips. The joined check can miss that word: beside "The first door is open." both write
    /// "garden". Checking each unit on its own is what keeps a wrong word out of a pair.
    func testWrongWordComponentsCannotHideInsideEitherMixedOrder() throws {
        let quietLine = "<whisper>Please close it quietly.</whisper>"
        let gardenLine = "The garden gate is closed."
        let quiet = try Array(samples("night-owl-boundary")[94_208...]), golden = try samples("golden-instead-of-garden")
        for goldenFirst in [false, true] {
            let line = goldenFirst ? gardenLine + " " + quietLine : quietLine + " " + gardenLine
            let checker = try verifier(line)
            XCTAssertNotNil(try checker.checkUnit(samples: quiet, at: goldenFirst ? 1 : 0, shouldContinue: { true }))
            XCTAssertNil(try checker.checkUnit(samples: golden, at: goldenFirst ? 0 : 1, shouldContinue: { true }))
            XCTAssertFalse(try checker.check(samples: goldenFirst ? golden + quiet : quiet + golden,
                                             line: line, shouldContinue: { true }))
        }
    }

    func testTextOnlyDiagnosticCannotMintRawProofs() throws {
        let checker = try LocalWordVerifier.prepare(text: "The meeting begins on Monday.", shouldContinue: { true })
        XCTAssertThrowsError(try checker.checkUnit(samples: samples("terminal-monday"),
                                                  at: 0, shouldContinue: { true }))
    }
}
