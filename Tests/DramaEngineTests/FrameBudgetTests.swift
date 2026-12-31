// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import XCTest
@testable import DramaEngine

final class FrameBudgetTests: XCTestCase {
    private static func voice(_ reference: Drama3Prompt.Reference) -> ReferenceVoice {
        ReferenceVoice(name: "Joey", transcript: reference.transcript, encodings: [.drama3(codes: reference.codes)])
    }

    func testSlowReferenceSetsThePoemTiming() throws {
        let reference = Drama3Prompt.Reference(
            transcript: "Hey there my name is Joey and I love you",
            codes: Array(repeating: Array(repeating: 1, count: 142), count: 10))
        let text = "Here is a poem for you.\nThe morning light begins to break, Across the quiet, misty lake."
        let plan = try GenerationPlan(SpeechRequest(text: text, references: [Self.voice(reference)]))
        XCTAssertEqual(GenerationEstimate(outline: try SpeechOutline(SpeechRequest(text: text, references: [Self.voice(reference)]), engine: .drama3)).expectedFrames, [82, 227],
                       "A slow reference must not use the generic 16 characters/second timing.")
        let line = try XCTUnwrap(plan.chunks.last).line
        let expected = plan.expectedSeconds(for: line)
        XCTAssertEqual(FrameGenerator.frameBudget(for: line, config: GenerationConfig(), expectedSeconds: expected), 384)
        var fixed = GenerationConfig()
        fixed.frameCap = .fixed(100)
        XCTAssertEqual(FrameGenerator.frameBudget(for: line, config: fixed, expectedSeconds: expected), 100)
    }

    func testReferenceSilenceExtendsTheBudgetWithoutRaisingTheSpokenRetryThreshold() throws {
        let line = "Always verify important details"
        // A roughly 7.3 s reference can contain pauses or a long silent tail.
        // The complete 3.07 s EOS take must not be judged against that duration.
        let reference = Drama3Prompt.Reference(transcript: line,
            codes: Array(repeating: Array(repeating: 1, count: 157), count: 10))
        let config = GenerationConfig()
        let plan = try GenerationPlan(SpeechRequest(text: line, references: [Self.voice(reference)], config: config))
        let allowance = plan.expectedSeconds(for: line)
        XCTAssertEqual(allowance, 7.291065759637188, accuracy: 1e-9)
        XCTAssertEqual(GenerationEstimate(outline: try SpeechOutline(SpeechRequest(text: line, references: [Self.voice(reference)]), engine: .drama3)).expectedFrames, [157])
        XCTAssertEqual(FrameGenerator.frameBudget(for: line, config: config, expectedSeconds: allowance), 279)
        let expected = FrameGenerator.expectedSeconds(for: line)
        XCTAssertEqual(expected, 1.9375)
        XCTAssertFalse(FrameGenerator.shouldRetry(end: .eos, spokenSeconds: 3.07, expectedSeconds: expected, config: config.drama))
        XCTAssertTrue(FrameGenerator.shouldRetry(end: .eos, spokenSeconds: 1, expectedSeconds: expected, config: config.drama),
                      "The text-only threshold must still reject a short attempt.")
    }

    func testFastReferencesDoNotShortenTheDefaultAllowance() throws {
        let reference = Drama3Prompt.Reference(transcript: "Twelve chars",
            codes: Array(repeating: Array(repeating: 1, count: 10), count: 10))
        for references in [[], [reference]] {
            let plan = try GenerationPlan(SpeechRequest(text: "Twelve chars", references: references.map(Self.voice)))
            XCTAssertEqual(plan.expectedSeconds(for: "Twelve chars"), 0.75)
            let request = SpeechRequest(text: "Twelve chars", references: references.map(Self.voice))
            XCTAssertEqual(GenerationEstimate(outline: try SpeechOutline(request, engine: .drama3)).expectedFrames, [16])
        }
    }

    func testVoiceTimingAppliesWhenAnEarlierTakeSuppliesTheReference() throws {
        let take = Take(text: "Hey there my name is Joey and I love you",
                        context: .drama3(codes: Array(repeating: Array(repeating: 1, count: 142), count: 10)))
        let request = SpeechRequest(text: "Hey there my name is Joey and I love you", previousTakes: [take])
        XCTAssertEqual(GenerationEstimate(outline: try SpeechOutline(request, engine: .drama3)).expectedFrames, [142])
    }

    func testPassageMarkupDoesNotCountAsSpokenText() {
        for text in ["<whisper>Twelve chars</whisper>", "<slow>Twelve chars</slow>",
                     "<emphasis>Twelve chars</emphasis>", "<whisper><slow>Twelve chars</slow></whisper>"] {
            XCTAssertEqual(FrameGenerator.expectedSeconds(for: text), 0.75)
            XCTAssertEqual(FrameGenerator.frameBudget(for: text, config: GenerationConfig()), 68)
            XCTAssertEqual(GenerationEstimate(lines: [text]).expectedFrames, [16])
        }
    }

    /// "Save 20% on $1,299.99 today." has the characters of a two-second line and takes six to say, so a limit from its
    /// characters cut it off before "today" at every attempt. A Chinese character, too, takes longer to say than a letter.
    func testALineGetsTimeForWhatItSaysNotForItsCharacters() throws {
        let saidInSeconds = [
            "Save 20% on $1,299.99 today.": 6.0,
            "昨天晚上下了一场大雨，所以今天早上路上的积水很多，大家上班都迟到了。": 7.5,
            "昨日の夜は大雨が降ったので、今朝は道に水がたくさんたまっていて、みんな会社に遅れました。": 8.0,
            "어젯밤에 비가 많이 와서 오늘 아침에는 길에 물이 고여 있었고 모두 회사에 늦었습니다.": 6.5,
        ]
        for (line, seconds) in saidInSeconds {
            let request = SpeechRequest(text: line)
            let ming = try MingPlan(request)
            XCTAssertGreaterThan(Double(MingSynthesizer.stepCap(for: line, config: request.config, expectedSeconds: ming.expectedSeconds[0])) / 12.5, seconds * 1.3, line)
            let drama = try GenerationPlan(request)
            let options = drama.options(request.config, expectedSeconds: try SpeechOutline(request, engine: .drama3).expectedSeconds)
            let frames = FrameGenerator.frameBudget(for: line, config: options, expectedSeconds: drama.expectedSeconds(for: line))
            XCTAssertGreaterThan(Double(frames) / GenerationEstimate.audioFramesPerSecond, seconds * 1.3, line)
        }
        let plain = SpeechRequest(text: "The garden gate is closed.")
        XCTAssertEqual(try GenerationPlan(plain).options(plain.config, expectedSeconds: SpeechOutline(plain, engine: .drama3).expectedSeconds), plain.config.drama,
                       "a line of words keeps its limit")
        var fixed = SpeechRequest(text: "Save 20% on $1,299.99 today.")
        fixed.config.frameCap = .fixed(100)
        XCTAssertEqual(try GenerationPlan(fixed).options(fixed.config, expectedSeconds: SpeechOutline(fixed, engine: .drama3).expectedSeconds).frameCap, .fixed(100))
    }

    func testDefaultCapFollowsTheText() {
        XCTAssertEqual(GenerationConfig().frameCap, .fromText(margin: 1.5, floorSeconds: 2.0))
    }

    func testFromTextIsExpectedTimesMarginPlusFloorRoundedUpToFrames() {
        let cap = FrameCap.fromText(margin: 1.5, floorSeconds: 2.0)
        XCTAssertEqual(cap.frames(expectedSeconds: 3), 140, "(3 * 1.5 + 2) s * 44100 / 2048 = 139.97")
        XCTAssertEqual(cap.frames(expectedSeconds: 0), 44, "2 s = 43.07 frames")
        let sentence = "Twelve chars"
        XCTAssertEqual(FrameGenerator.expectedSeconds(for: sentence), 0.75)
        XCTAssertEqual(cap.frames(expectedSeconds: FrameGenerator.expectedSeconds(for: sentence)), 68)
    }

    func testFromTextClampsToTwoSecondsAndTheOldFixedCap() {
        let preview = FrameCap.fromText(margin: 1.2, floorSeconds: 1.0)
        XCTAssertEqual(preview.frames(expectedSeconds: 0), 43)
        XCTAssertEqual(preview.frames(expectedSeconds: 1), 48)
        XCTAssertEqual(FrameCap.fromText(margin: 1.5, floorSeconds: 2.0).frames(expectedSeconds: 60), 600)
    }

    func testFixedIsTakenAsGiven() {
        XCTAssertEqual(FrameCap.fixed(2048).frames(expectedSeconds: 1), 2048)
        XCTAssertEqual(FrameCap.fixed(10).frames(expectedSeconds: 30), 10)
    }

    func testMaxNewFramesPinsAFixedCapForTheCLI() {
        var config = GenerationConfig()
        config.maxNewFrames = 300
        XCTAssertEqual(config.frameCap, .fixed(300))
        XCTAssertEqual(config.maxNewFrames, 300)
    }
}
