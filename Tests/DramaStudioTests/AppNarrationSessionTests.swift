// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import DramaServer
import XCTest
@testable import DramaStudio

@MainActor
final class AppNarrationSessionTests: XCTestCase {
    private var directory: URL!
    private var synthesizer: RecordingSynthesizer!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        synthesizer = RecordingSynthesizer()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func document() -> NarrationDocument {
        NarrationDocument(title: "Deck", source: .pptx, segments: [
            .init(index: 1, label: "Slide 1: Welcome", text: "Good morning, everyone."),
            .init(index: 2, label: "Slide 2: Agenda", text: "First we go through the numbers. Then we take your questions."),
            .init(index: 3, label: "Slide 3", text: "", skip: true),
            .init(index: 4, label: "Slide 4: Aside", text: "A word from our guest.", speakerTag: 1),
            .init(index: 5, label: "Slide 5: Close", text: "Thank you."),
        ])
    }

    private func makeSession(pronunciation: URL? = nil) -> SessionModel {
        let session = SessionModel(synthesizer: synthesizer, library: VoiceLibrary(directory: directory.appending(path: "voices")),
                                   pronunciationURL: pronunciation ?? directory.appending(path: "pronunciation.json"))
        session.playsWhileGenerating = false
        return session
    }

    private func finish(_ session: SessionModel, timeout: Double = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while session.state.isGenerating, Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(session.state.isGenerating, "the run finished")
    }

    func testSaveSelectedSectionVoiceAndRegenerateEditedSection() async throws {
        let session = makeSession()
        let guest = VoiceDesign(name: "Guest", description: "warm and measured")
        session.open(document())
        session.setVoice(.designed(guest), forSpeaker: 1)
        session.generate()
        await finish(session)
        let section = try XCTUnwrap(session.document?.segments[3])
        session.selectSegment(section.id)
        let take = try XCTUnwrap(session.visibleTakes.first)
        session.editorText = "New words for the guest."
        session.setSpeaker(2, for: section.id)
        XCTAssertTrue(session.saveVoice(fromTake: take.id, name: "Guest from take"))
        let voice = try XCTUnwrap(session.library.voices.first)
        XCTAssertEqual(voice.transcript, "A word from our guest.")
        XCTAssertEqual(voice.dramaCodes, take.take?.dramaCodes)
        XCTAssertEqual(session.voice(for: Speaker(index: 2, name: "Guest")), .library(voice.id))
        XCTAssertEqual(session.voice(for: Speaker(index: 0, name: "Narrator")), .modelDefault)
        session.narrateSelectedSection()
        await finish(session)
        XCTAssertEqual(synthesizer.requests.last?.text, "New words for the guest.")
        XCTAssertEqual(synthesizer.requests.last?.references, [voice])
    }

    func testImportingADeckOpensItAsADocumentWithItsFirstSectionSelected() throws {
        let session = makeSession()
        session.script = "An old script."
        let deck = directory.appending(path: "deck.pptx")
        try PPTXFixture.package(PPTXFixture.standard).write(to: deck)
        session.open(deck)
        XCTAssertNil(session.notice)
        XCTAssertEqual(session.document?.title, "Quarterly Review")
        XCTAssertEqual(session.document?.segments.count, 3)
        XCTAssertEqual(session.selectedSegmentID, session.document?.segments.first?.id)
        XCTAssertEqual(session.editorText, "Good morning, everyone.\nToday we cover the numbers.")
        XCTAssertEqual(session.script, "")
        XCTAssertEqual(session.title, "Quarterly Review")

        let notes = directory.appending(path: "notes.txt")
        try "Plain words.".write(to: notes, atomically: true, encoding: .utf8)
        session.open(notes)
        XCTAssertNil(session.document, "text imports as a plain script")
        XCTAssertEqual(session.script, "Plain words.")
    }

    func testGenerateNarratesEachQueuedSectionWithHistoryFromTheSpeakersEarlierSection() async throws {
        let session = makeSession()
        session.open(document())
        let document = try XCTUnwrap(session.document)
        XCTAssertEqual(session.selectedSegmentID, document.segments[0].id)
        XCTAssertTrue(session.canGenerate)
        XCTAssertEqual(try session.castSpeakers.get().map(\.name), ["Narrator", "Speaker 1"])

        session.generate()
        await finish(session)
        XCTAssertEqual(session.state, .ready)
        let requests = synthesizer.requests
        XCTAssertEqual(requests.map(\.text), ["Good morning, everyone.", "First we go through the numbers. Then we take your questions.", "A word from our guest.", "Thank you."])
        let takes = document.segments.map { session.chosenTake(for: $0.id) }
        XCTAssertEqual(takes.map { $0 != nil }, [true, true, false, true, true], "one take per queued section")
        XCTAssertEqual(requests[1].previousTakes, [takes[0]!.take], "section 2 follows section 1")
        XCTAssertEqual(requests[2].previousTakes, [], "the guest has no earlier section")
        XCTAssertEqual(requests[3].previousTakes, [takes[0]!.take, takes[1]!.take], "the narrator's first and latest sections")

        let narration = session.narrationTakes
        XCTAssertEqual(narration.map(\.segmentID), [0, 1, 3, 4].map { document.segments[$0].id })
        XCTAssertEqual(narration.map(\.sampleRange.lowerBound), narration.indices.map { i in narration[..<i].reduce(0) { $0 + $1.sampleRange.count } })
        XCTAssertEqual(session.audio, narration.compactMap { session.chosenTake(for: $0.segmentID)?.samples }.flatMap { $0 })
        XCTAssertEqual(narration[1].sentences.map(\.text), ["First we go through the numbers.", "Then we take your questions."])
        XCTAssertEqual(narration[1].take, takes[1]?.take, "the timeline carries each section's codes")
        XCTAssertTrue(session.canExportSections)
        XCTAssertTrue(session.canExportSlidePackage)
    }

    func testARefusedRunKeepsTheNarrationsAudio() async throws {
        let session = makeSession()
        session.open(document())
        session.generate()
        await finish(session)
        let whole = session.audio
        XCTAssertGreaterThan(whole.count, 0)
        let last = try XCTUnwrap(session.document?.segments.last?.id)
        session.generationRefusal = { "Agree to the terms first." }
        for (name, attempt) in [("generate", { session.generate() }), ("one section", { session.narrateSection(last) })] {
            attempt()
            XCTAssertEqual(session.state, .failed("Agree to the terms first."), name)
            XCTAssertEqual(session.audio.count, whole.count, "\(name): playback and exports still have every section")
            XCTAssertEqual(session.narrationTakes.last?.sampleRange.upperBound, session.audio.count, name)
        }
        session.selectSegment(last)
        session.editorText = "Thank you all."
        session.generateChangedSections()
        XCTAssertEqual(session.audio.count, whole.count, "changed sections")

        // A run can also be refused at a later section, when the terms or the engine change under it.
        session.generationRefusal = { [synthesizer] in synthesizer!.requests.count >= 6 ? "Agree to the terms first." : nil }
        session.generate()
        await finish(session)
        XCTAssertEqual(session.state, .failed("Agree to the terms first."))
        XCTAssertEqual(session.narrationTakes.last?.sampleRange.upperBound, session.audio.count, "a refusal at a later section")
    }

    func testNarrateThisSectionReplacesOnlyThatSectionsChosenTake() async throws {
        let session = makeSession()
        session.open(document())
        let document = try XCTUnwrap(session.document)
        session.generate()
        await finish(session)
        let before = document.segments.map { session.chosenTake(for: $0.id) }

        session.selectSegment(document.segments[1].id)
        XCTAssertTrue(session.canNarrateSection)
        session.narrateSelectedSection()
        await finish(session)

        XCTAssertEqual(synthesizer.requests.count, 5)
        XCTAssertEqual(synthesizer.requests.last?.text, "First we go through the numbers. Then we take your questions.")
        XCTAssertEqual(synthesizer.requests.last?.previousTakes, [before[0]!.take!], "history is the earlier section, never the later ones")
        let section = try XCTUnwrap(session.sectionTakes[document.segments[1].id])
        XCTAssertEqual(section.takes.map(\.number), [1, 2])
        XCTAssertEqual(section.chosenID, section.takes[1].id)
        XCTAssertNotEqual(section.takes[1].samples, before[1]!.samples)
        for index in [0, 3, 4] {
            XCTAssertEqual(session.chosenTake(for: document.segments[index].id)?.id, before[index]?.id, "section \(index + 1) kept its take")
        }
        XCTAssertEqual(session.visibleTakes.count, 2, "the strip shows the selected section's takes")
        XCTAssertEqual(session.audio, session.narrationTakes.compactMap { session.chosenTake(for: $0.segmentID)?.samples }.flatMap { $0 })

        session.selectTake(section.takes[0].id)
        XCTAssertEqual(session.sectionTakes[document.segments[1].id]?.chosenID, section.takes[1].id, "audition leaves the export unchanged")
        XCTAssertEqual(session.visibleSelectedTakeID, section.takes[0].id)
        session.useSelectedTakeForExport()
        XCTAssertEqual(session.sectionTakes[document.segments[1].id]?.chosenID, section.takes[0].id)
        XCTAssertTrue(session.audio == session.narrationTakes.compactMap { session.chosenTake(for: $0.segmentID)?.samples }.flatMap { $0 })
    }

    func testSkippingASectionRemovesItFromTheAudioAndTheQueue() async throws {
        let session = makeSession()
        session.open(document())
        let document = try XCTUnwrap(session.document)
        session.generate()
        await finish(session)
        let first = try XCTUnwrap(session.chosenTake(for: document.segments[0].id))

        session.setSkip(true, for: document.segments[0].id)
        XCTAssertEqual(session.narrationTakes.first?.segmentID, document.segments[1].id)
        XCTAssertEqual(session.audio.count, session.narrationTakes.reduce(0) { $0 + $1.sampleRange.count })
        XCTAssertFalse(session.audio.starts(with: first.samples.prefix(100)))
        XCTAssertEqual(SectionRequests.queue(try XCTUnwrap(session.document)).count, 3)

        session.generate()
        await finish(session)
        XCTAssertEqual(synthesizer.requests.suffix(3).map(\.text), ["First we go through the numbers. Then we take your questions.", "A word from our guest.", "Thank you."])
        XCTAssertEqual(synthesizer.requests[4].previousTakes, [], "the skipped first section is no longer history")
        XCTAssertEqual(session.chosenTake(for: document.segments[0].id)?.id, first.id, "a skipped section keeps its take")

        session.setSkip(false, for: document.segments[0].id)
        XCTAssertTrue(session.audio.starts(with: first.samples))
    }

    func testFlattenToScriptTurnsTheDocumentIntoAPlainScript() async throws {
        let session = makeSession()
        session.open(document())
        session.generate()
        await finish(session)
        session.flattenToScript()
        XCTAssertNil(session.document)
        XCTAssertEqual(session.script, "<|speaker:0|>Good morning, everyone.\n\n<|speaker:0|>First we go through the numbers. Then we take your questions.\n\n<|speaker:1|>A word from our guest.\n\n<|speaker:0|>Thank you.")
        XCTAssertEqual(session.editorText, session.script)
        XCTAssertTrue(session.sectionTakes.isEmpty)
        XCTAssertTrue(session.audio.isEmpty)
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(try session.castSpeakers.get().map(\.index), [0, 1])
    }

    func testSaveThenOpenRoundTripsSourceCastingSettingsTakesAndAudio() async throws {
        let session = makeSession()
        session.open(document())
        let voice = ReferenceVoice(name: "Ann", transcript: "Hi.", encodings: [.drama3(codes: Array(repeating: [1, 2, 3], count: 10))])
        try session.library.add(voice, clip: nil)
        session.setVoice(.library(voice.id), forSpeaker: 1)
        session.expressiveness = 0.8
        session.generate()
        await finish(session)
        let bundle = directory.appending(path: "Deck.dramaproj")
        session.saveProject(to: bundle)
        XCTAssertNil(session.notice)
        XCTAssertEqual(session.recentProjects, [bundle])

        let reopened = makeSession()
        XCTAssertFalse(reopened.canExport)
        reopened.open(bundle)
        XCTAssertNil(reopened.notice)
        XCTAssertEqual(reopened.source, session.source)
        XCTAssertEqual(reopened.speakerVoices, [1: .library(voice.id)])
        XCTAssertEqual(reopened.expressiveness, 0.8)
        XCTAssertEqual(reopened.narrationTakes, session.narrationTakes, "ranges, sentences and codes survive")
        XCTAssertEqual(reopened.audio, session.audio)
        XCTAssertEqual(reopened.state, .ready)
        XCTAssertTrue(reopened.canExport)
        XCTAssertTrue(reopened.canExportSections)
        XCTAssertEqual(reopened.chosenTake(for: session.document!.segments[1].id)?.duration, session.chosenTake(for: session.document!.segments[1].id)?.duration)
        XCTAssertEqual(reopened.recentProjects, [bundle])

        reopened.selectSegment(session.document!.segments[4].id)
        reopened.narrateSelectedSection()
        await finish(reopened)
        let last = try XCTUnwrap(synthesizer.requests.last)
        let first = try XCTUnwrap(session.chosenTake(for: session.document!.segments[0].id))
        let second = try XCTUnwrap(session.chosenTake(for: session.document!.segments[1].id))
        XCTAssertEqual(last.previousTakes, [first.take, second.take], "checked history survives reopening")

        let folder = directory.appending(path: "slides")
        reopened.exportSlidePackage(to: folder, as: .wav16)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["README.txt", "slide-01.wav", "slide-02.wav", "slide-04.wav", "slide-05.wav"])
        let captions = directory.appending(path: "deck.srt")
        reopened.exportCaptions(to: captions, as: .srt)
        XCTAssertTrue(try String(contentsOf: captions, encoding: .utf8).contains("First we go through the numbers."))
    }

    func testCheckedSectionHistorySurvivesSaveAndOpen() async throws {
        let session = makeSession()
        let deck = document()
        session.open(deck)
        session.generate()
        await finish(session)
        let first = try XCTUnwrap(session.chosenTake(for: deck.segments[0].id))
        let second = try XCTUnwrap(session.chosenTake(for: deck.segments[1].id))
        XCTAssertTrue(first.wordsChecked)
        XCTAssertTrue(second.wordsChecked)
        let bundle = directory.appending(path: "Checked.dramaproj")
        XCTAssertTrue(session.saveProject(to: bundle))
        let reopened = makeSession()
        XCTAssertTrue(reopened.openProject(from: bundle))
        reopened.narrateSection(deck.segments[4].id)
        await finish(reopened)
        XCTAssertEqual(synthesizer.requests.last?.previousTakes, [first.take!, second.take!])
    }

    func testPlainScriptProjectRoundTripsItsExportedTake() async throws {
        let session = makeSession()
        session.script = "A plain line that is long enough. Another one that is also long."
        session.generate()
        await finish(session)
        let bundle = directory.appending(path: "Plain.dramaproj")
        session.saveProject(to: bundle)

        let reopened = makeSession()
        reopened.openProject(from: bundle)
        XCTAssertEqual(reopened.script, "A plain line that is long enough. Another one that is also long.")
        XCTAssertEqual(reopened.audio, session.audio)
        XCTAssertEqual(reopened.takes.count, 1)
        XCTAssertEqual(reopened.takes.first?.sentences.map(\.text), ["A plain line that is long enough.", "Another one that is also long."])
        XCTAssertEqual(reopened.captionTakes.first?.sentences, session.captionTakes.first?.sentences)
        XCTAssertTrue(reopened.canExportCaptions)
    }

    func testProjectPreservesAllTakesAndExportChoice() async throws {
        let session = makeSession()
        session.script = "The first version of our narration."
        session.generate()
        await finish(session)
        session.useSelectedTakeForExport()
        let exported = session.exportSamples
        session.generate()
        await finish(session)
        XCTAssertEqual(session.takes.count, 2)
        let bundle = directory.appending(path: "AllTakes.dramaproj")
        session.saveProject(to: bundle)
        let reopened = makeSession()
        reopened.openProject(from: bundle)
        XCTAssertEqual(reopened.takes.count, 2)
        XCTAssertEqual(reopened.keptTakeID, session.keptTakeID)
        XCTAssertEqual(reopened.selectedTakeID, session.selectedTakeID)
        XCTAssertEqual(reopened.exportSamples, exported)
    }

    func testEditedDocumentWarnsUntilUpdatedAndPreservesHistoryOnReopen() async throws {
        let session = makeSession()
        let deck = directory.appending(path: "review.pptx")
        try PPTXFixture.package(PPTXFixture.standard).write(to: deck)
        session.open(deck)
        session.generate()
        await finish(session)
        let firstID = try XCTUnwrap(session.document?.segments.first?.id)
        let original = try XCTUnwrap(session.chosenTake(for: firstID))
        let otherIDs = session.document!.segments.dropFirst().map(\.id)
        let untouched = otherIDs.map { session.chosenTake(for: $0)?.id }
        let bundle = directory.appending(path: "Review.dramaproj")
        XCTAssertTrue(session.saveProject(to: bundle))
        XCTAssertFalse(session.hasUnsavedChanges)

        session.editorText = "These are the revised quarterly results."
        XCTAssertTrue(session.hasUnsavedChanges)
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Needs regeneration")
        XCTAssertNotNil(session.exportWarning)
        XCTAssertTrue(session.saveProject(to: bundle))
        let reopened = makeSession()
        reopened.openProject(from: bundle)
        XCTAssertEqual(reopened.sectionStatus(reopened.selectedSegment!), "Needs regeneration")
        XCTAssertEqual(reopened.chosenTake(for: firstID)?.basis?.text, "Good morning, everyone.\nToday we cover the numbers.")
        XCTAssertFalse(reopened.hasUnsavedChanges)

        let requestCount = synthesizer.requests.count
        reopened.generateChangedSections()
        await finish(reopened)
        XCTAssertEqual(synthesizer.requests.count, requestCount + 1)
        XCTAssertEqual(reopened.sectionStatus(reopened.selectedSegment!), "Ready")
        XCTAssertNil(reopened.exportWarning)
        XCTAssertEqual(otherIDs.map { reopened.chosenTake(for: $0)?.id }, untouched)
        XCTAssertEqual(reopened.visibleTakes.count, 2)
        let updated = try XCTUnwrap(reopened.chosenTake(for: firstID))
        let output = reopened.exportSamples
        reopened.selectTake(original.id)
        XCTAssertTrue(reopened.exportSamples == output, "audition cannot change the file to be exported")
        reopened.useSelectedTakeForExport()
        XCTAssertNotNil(reopened.exportWarning)
        reopened.selectTake(updated.id)
        reopened.useSelectedTakeForExport()
        XCTAssertNil(reopened.exportWarning)
        let wav = directory.appending(path: "review.wav")
        reopened.export(to: wav, as: .wavFloat)
        XCTAssertTrue(try StudioProject.readSamples(from: wav) == output)
        let captions = directory.appending(path: "review.srt")
        reopened.exportCaptions(to: captions, as: .srt)
        let text = try String(contentsOf: captions, encoding: .utf8)
        XCTAssertTrue(text.contains("These are the revised quarterly results."))
        XCTAssertFalse(text.contains("Good morning, everyone."))
        XCTAssertTrue(reopened.saveProject(to: bundle))
        let final = makeSession()
        final.openProject(from: bundle)
        XCTAssertTrue(final.exportSamples == output)
        XCTAssertEqual(final.chosenTake(for: firstID)?.id, updated.id)
        XCTAssertEqual(final.visibleTakes.count, 2)
        XCTAssertNil(final.exportWarning)
        if let path = ProcessInfo.processInfo.environment["DRAMA_UI_FIXTURE_DIRECTORY"] {
            let destination = URL(filePath: path)
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: bundle, to: destination.appending(path: "Review.dramaproj"))
            try FileManager.default.copyItem(at: deck, to: destination.appending(path: "review.pptx"))
        }
    }

    func testCancelledReplacementPreservesUnsavedWorkAndFailedSaveStaysDirty() async throws {
        let session = makeSession()
        XCTAssertFalse(session.hasUnsavedChanges)
        session.script = "Keep this unsaved script."
        session.generate()
        await finish(session)
        let ids = session.takes.map(\.id)
        session.confirmReplacement = { _ in false }
        session.open(document())
        session.cast(Examples.cast[0])
        let textFile = directory.appending(path: "replacement.txt")
        try "Replacement text.".write(to: textFile, atomically: true, encoding: .utf8)
        session.importScript(from: textFile)
        XCTAssertEqual(session.script, "Keep this unsaved script.")
        XCTAssertEqual(session.takes.map(\.id), ids)
        XCTAssertTrue(session.hasUnsavedChanges)
        let blocker = directory.appending(path: "not-a-directory")
        try Data().write(to: blocker)
        XCTAssertFalse(session.saveProject(to: blocker.appending(path: "failed.dramaproj")))
        XCTAssertTrue(session.hasUnsavedChanges)
        XCTAssertNil(session.projectURL)
        XCTAssertNotNil(session.notice)

        let saved = directory.appending(path: "Saved.dramaproj")
        session.confirmReplacement = { _ in session.saveProject(to: saved) }
        session.open(document())
        XCTAssertNotNil(session.document)
        XCTAssertNil(session.projectURL, "an import must not overwrite the previous project")
        let restored = makeSession()
        restored.openProject(from: saved)
        XCTAssertEqual(restored.script, "Keep this unsaved script.")
        XCTAssertEqual(restored.takes.map(\.id), ids)
        XCTAssertFalse(restored.hasUnsavedChanges)
        session.confirmReplacement = { _ in false }
        session.flattenToScript()
        XCTAssertNotNil(session.document)
    }

    func testVoiceAndSpeakerChangesMarkAudioOutdatedAndUndoingTextRestoresReady() async throws {
        let session = makeSession()
        session.open(document())
        session.generate()
        await finish(session)
        let section = try XCTUnwrap(session.selectedSegment)
        session.editorText = "Changed."
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Needs regeneration")
        session.editorText = section.text
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Ready")
        session.setSpeaker(2, for: section.id)
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Needs regeneration")
        session.setSpeaker(0, for: section.id)
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Ready")
        session.setVoice(.surprise, forSpeaker: 0)
        XCTAssertEqual(session.sectionStatus(session.selectedSegment!), "Needs regeneration")
    }

    func testLegacyProjectOpensWithUnverifiedAudioWarning() async throws {
        let session = makeSession()
        session.script = "An old project without generation history."
        session.generate()
        await finish(session)
        var project = StudioProject(title: "Legacy", script: session.script, expressiveness: 0.5,
                                    takes: session.captionTakes)
        project.version = 1
        let bundle = directory.appending(path: "Legacy.dramaproj")
        try project.save(to: bundle, audio: session.exportSamples)
        let reopened = makeSession()
        reopened.openProject(from: bundle)
        XCTAssertTrue(reopened.canExport)
        XCTAssertNotNil(reopened.exportWarning)
        XCTAssertFalse(reopened.hasUnsavedChanges)
    }

    func testRecoveryKeepsUnsavedEditsAndOriginalProjectDestination() async throws {
        let session = makeSession()
        session.script = "This is the saved version."
        session.generate()
        await finish(session)
        let original = directory.appending(path: "Original.dramaproj")
        XCTAssertTrue(session.saveProject(to: original))
        session.script = "These edits have not been saved."
        let recovery = RecoveryStore(url: directory.appending(path: "Recovery.dramaproj"))
        try await recovery.update(session.projectSnapshot)
        XCTAssertTrue(session.hasUnsavedChanges, "writing a draft is not saving the project")
        XCTAssertEqual(session.projectURL, original)
        XCTAssertEqual(try StudioProject.load(from: original).script, "This is the saved version.")
        let restored = makeSession()
        restored.openProject(from: recovery.url, recovering: true)
        XCTAssertEqual(restored.script, "These edits have not been saved.")
        XCTAssertEqual(restored.projectURL, original)
        XCTAssertTrue(restored.hasUnsavedChanges)
        XCTAssertNotNil(restored.exportWarning)
        XCTAssertTrue(restored.saveProject(to: original))
        try await recovery.update(nil)
        let exists = await recovery.exists()
        XCTAssertFalse(exists)
        XCTAssertEqual(try StudioProject.load(from: original).script, "These edits have not been saved.")
    }

    func testCorruptArchiveDoesNotReplaceTheOpenProject() async throws {
        let session = makeSession()
        session.script = "A generated line for the archive."
        session.generate()
        await finish(session)
        let bundle = directory.appending(path: "Broken.dramaproj")
        XCTAssertTrue(session.saveProject(to: bundle))
        var project = try StudioProject.load(from: bundle)
        project.archive!.plainTakes.append(project.archive!.plainTakes[0])
        try JSONEncoder().encode(project).write(to: bundle.appending(path: "project.json"))
        session.script = "Preserve this unsaved work."
        session.openProject(from: bundle)
        XCTAssertEqual(session.script, "Preserve this unsaved work.")
        XCTAssertTrue(session.hasUnsavedChanges)
        XCTAssertNotNil(session.notice)
    }

    func testPronunciationRewritesTheRequestTextOnly() async throws {
        let url = directory.appending(path: "rules.json")
        try PronunciationDictionary(rules: [PronunciationRule(match: "GIF", sayAs: "jif")]).save(to: url)
        let session = makeSession(pronunciation: url)
        session.script = "Open the GIF in the viewer now. Then send it to the team."
        session.generate()
        await finish(session)
        XCTAssertEqual(synthesizer.requests.last?.text, "Open the jif in the viewer now. Then send it to the team.")
        XCTAssertEqual(session.takes.last?.sentences.map(\.text), ["Open the GIF in the viewer now.", "Then send it to the team."], "sentences keep the script's spelling for highlighting")

        session.retake(note: "as a GIF fan")
        await finish(session)
        XCTAssertEqual(synthesizer.requests.last?.note, "as a GIF fan")
        XCTAssertEqual(synthesizer.requests.last?.text, "Open the jif in the viewer now. Then send it to the team.")

        try PronunciationDictionary().save(to: url)
        session.generate()
        await finish(session)
        XCTAssertEqual(synthesizer.requests.last?.text, "Open the GIF in the viewer now. Then send it to the team.", "the dictionary is read again at every Generate")
    }

    func testHighlightNamesTheSentenceAtAPosition() async throws {
        let session = makeSession()
        session.script = "<|speaker:0|> The first sentence is right here. The second sentence ends it all."
        session.generate()
        await finish(session)
        let spans = session.sentenceSpans
        XCTAssertEqual(spans.map(\.text), ["<|speaker:0|> The first sentence is right here.", "<|speaker:0|> The second sentence ends it all."])
        XCTAssertEqual(spans.last?.range.upperBound, session.audio.count)
        XCTAssertEqual(session.highlight(at: 0), SpokenHighlight(segmentID: nil, index: 0, texts: spans.map(\.text)))
        XCTAssertEqual(session.highlight(at: spans[1].range.lowerBound)?.index, 1)
        XCTAssertNil(session.highlight(at: session.audio.count))

        session.open(document())
        session.generate()
        await finish(session)
        let document = try XCTUnwrap(session.document)
        let second = try XCTUnwrap(session.narrationTakes.first { $0.segmentID == document.segments[1].id })
        let highlight = try XCTUnwrap(session.highlight(at: second.sampleRange.lowerBound + 5))
        XCTAssertEqual(highlight, SpokenHighlight(segmentID: document.segments[1].id, index: 0, texts: ["First we go through the numbers.", "Then we take your questions."]))
        XCTAssertEqual(session.playingSegment(at: second.sampleRange.upperBound - 1), document.segments[1].id)
    }

    func testEditorEditsTheSelectedSectionAndCuesGoIntoIt() throws {
        let session = makeSession()
        session.open(document())
        let document = try XCTUnwrap(session.document)
        XCTAssertEqual(session.editorText, "Good morning, everyone.")
        session.selectSegment(document.segments[1].id)
        session.editorText = "Numbers first."
        XCTAssertEqual(session.document?.segments[1].text, "Numbers first.")
        XCTAssertEqual(session.document?.segments[0].text, "Good morning, everyone.")
        session.insert(PerformanceCue.all[0])
        XCTAssertEqual(session.document?.segments[1].text, "Numbers first. [laughs]")
        XCTAssertEqual(session.script, "", "a document has no plain script")
        session.setSpeaker(2, for: document.segments[1].id)
        XCTAssertEqual(try session.castSpeakers.get().map(\.index), [0, 1, 2])
    }
}
