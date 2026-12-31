// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import XCTest

final class DramaSetupTests: XCTestCase {
    var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "DramaSetupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func snapshot(shards: [String], present: [String]) throws -> ModelLocation {
        let dir = root.appending(path: "snapshot", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let map = Dictionary(uniqueKeysWithValues: shards.enumerated().map { ("tensor.\($0.offset)", $0.element) })
        try JSONSerialization.data(withJSONObject: ["weight_map": map]).write(to: dir.appending(path: "model.safetensors.index.json"))
        for name in present { try Data(count: 1000).write(to: dir.appending(path: name)) }
        return ModelLocation(directory: dir)
    }

    var codecDirectory: URL { root.appending(path: "Codec", directoryHint: .isDirectory) }
    var tuningDirectory: URL { root.appending(path: "Tuning", directoryHint: .isDirectory) }

    func testNoSnapshotReportsTheDownloadCommand() {
        let report = DramaSetup.check(location: nil, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)
        XCTAssertEqual(report.items.map(\.component), SpeechEngineID.drama3.install.components)
        XCTAssertFalse(report.isReady)
        XCTAssertTrue(report[.weights].fix?.contains("uvx --from huggingface_hub hf download fishaudio/drama-3") == true)
    }

    func testMissingShardIsNamed() throws {
        let location = try snapshot(shards: ["a.safetensors", "b.safetensors"],
                                    present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        let report = DramaSetup.check(location: location, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)
        XCTAssertTrue(report[.weights].isMissing)
        XCTAssertTrue(report[.weights].summary.contains("b.safetensors"), report[.weights].summary)
        XCTAssertFalse(report[.weights].summary.contains("a.safetensors"), report[.weights].summary)
        XCTAssertEqual(report[.tokenizer].state, .ready)
    }

    func testCompleteSnapshotWithoutCodecModelsNeedsOnlyTheConversion() throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        let report = DramaSetup.check(location: location, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)
        XCTAssertEqual(report[.weights].state, .ready)
        XCTAssertEqual(report[.codecCheckpoint].state, .ready)
        XCTAssertTrue(report[.codecModels].isMissing)
        XCTAssertTrue(report[.codecModels].fix?.contains("convert_codec.py") == true, report[.codecModels].fix ?? "")
        guard case .builtOnFirstLoad = report[.tuning].state else { return XCTFail("tuning: \(report[.tuning])") }
        XCTAssertEqual(report.items.filter { $0.isMissing && $0.component != .wordRecognizer }.map(\.component), [.codecModels])
    }

    func testCodecCheckpointIsNotNeededOnceTheModelsExist() throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "a.safetensors"])
        for name in ["DramaCodecEncoder.mlmodelc", "DramaCodecDecoder.mlmodelc", "DramaCodecProbe.mlmodelc"] {
            try FileManager.default.createDirectory(at: codecDirectory.appending(path: name), withIntermediateDirectories: true)
        }
        let report = DramaSetup.check(location: location, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)
        XCTAssertEqual(report[.codecCheckpoint].state, .ready)
        XCTAssertEqual(report[.codecModels].state, .ready)
        XCTAssertEqual(report.isReady, !report[.wordRecognizer].isMissing)
        XCTAssertFalse(report.isPrepared)
    }

    func testPrepareWithoutPythonThrowsTheCommands() async throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        do {
            try await DramaSetup.prepare(location: location, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)
            XCTFail("prepare succeeded without codec models or Python")
        } catch DramaSetupError.pythonRequired(let command) {
            XCTAssertTrue(command.contains("uv venv"), command)
            XCTAssertTrue(command.contains("--codec"), command)
            XCTAssertTrue(command.contains(location.directory.appending(path: "codec.pth").path), command)
        }
    }

    func testPrepareReportsAFailedConversion() async throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        do {
            try await DramaSetup.prepare(location: location, codecDirectory: codecDirectory, python: URL(filePath: "/usr/bin/false"),
                                         tuningDirectory: tuningDirectory)
            XCTFail("prepare succeeded with a Python that fails")
        } catch DramaSetupError.conversionFailed(let command, let status, _) {
            XCTAssertEqual(status, 1)
            XCTAssertTrue(command.hasPrefix("/usr/bin/false -I -B "), command)
        }
    }

    /// Catches a conversion that runs on for minutes because the cancellation came before its process did.
    func testPrepareStopsWhenCancelledBeforeTheConversionRuns() async throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        let python = root.appending(path: "slow-python")
        try Data("#!/bin/sh\nexec sleep 20\n".utf8).write(to: python)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)
        let start = ContinuousClock.now
        let work = Task { [codecDirectory, tuningDirectory] in
            try await DramaSetup.prepare(location: location, codecDirectory: codecDirectory, python: python, tuningDirectory: tuningDirectory)
        }
        work.cancel()
        do {
            try await work.value
            XCTFail("prepare succeeded after it was cancelled")
        } catch is CancellationError {}
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(10))
    }

    func testAnIndexThatCannotBeReadIsNotACompleteDownload() throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["config.json", "tokenizer.json", "codec.pth", "a.safetensors"])
        let index = location.directory.appending(path: "model.safetensors.index.json")
        for broken in ["{\"weight_map\": {\"a\": ", "{}", "{\"weight_map\": {}}"] {
            try Data(broken.utf8).write(to: index)
            let weights = DramaSetup.check(location: location, codecDirectory: codecDirectory, tuningDirectory: tuningDirectory)[.weights]
            XCTAssertTrue(weights.isMissing, broken)
            XCTAssertTrue(weights.summary.contains("model.safetensors.index.json"), weights.summary)
        }
    }

    func testPrepareStopsOnMissingWeights() async throws {
        let location = try snapshot(shards: ["a.safetensors"], present: ["tokenizer.json", "codec.pth"])
        do {
            try await DramaSetup.prepare(location: location, codecDirectory: codecDirectory, python: URL(filePath: "/usr/bin/false"),
                                         tuningDirectory: tuningDirectory)
            XCTFail("prepare succeeded without weights")
        } catch DramaSetupError.notReady(let report) {
            XCTAssertTrue(report[.weights].isMissing)
        }
    }

    func testMissingWordCheckerNamesTheStagingStep() throws {
        let item = DramaSetup.wordRecognizerItem(runtimeDirectory: root)
        XCTAssertTrue(item.isMissing)
        XCTAssertTrue(item.summary.contains("drama-word-recognizer"), item.summary)
        XCTAssertTrue(item.summary.contains("ggml-small.en.bin"), item.summary)
        XCTAssertTrue(item.fix?.contains("stage_word_recognition.py") == true, item.fix ?? "")
        XCTAssertTrue(item.fix?.contains(".uncheckedPreview") == true, item.fix ?? "")
    }

    func testStagedWordCheckerIsReady() throws {
        let helper = root.appending(path: "drama-word-recognizer")
        try Data().write(to: helper)
        try FileManager.default.createDirectory(at: root.appending(path: "WordVerification"), withIntermediateDirectories: true)
        try Data([0]).write(to: root.appending(path: "WordVerification/ggml-small.en.bin"))
        XCTAssertTrue(DramaSetup.wordRecognizerItem(runtimeDirectory: root).isMissing, "a helper that cannot run is not ready")
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let item = DramaSetup.wordRecognizerItem(runtimeDirectory: root)
        XCTAssertEqual(item.state, .ready)
        XCTAssertTrue(item.summary.contains("English only"), item.summary)
    }

    func testBundledConversionScriptShips() throws {
        let script = try XCTUnwrap(DramaSetup.conversionScript)
        XCTAssertTrue(FileManager.default.fileExists(atPath: script.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: script.deletingLastPathComponent().appending(path: "dac_reference/__init__.py").path))
    }

    func testRealInstallFindsItsFiles() throws {
        guard let location = ModelLocation.huggingFaceCache() else { throw XCTSkip("drama-3 not downloaded") }
        let report = DramaSetup.check(location: location)
        for item in report.items { print("\(item.component): \(item.summary)") }
        XCTAssertEqual(report[.weights].state, .ready)
        XCTAssertEqual(report[.tokenizer].state, .ready)
    }
}
