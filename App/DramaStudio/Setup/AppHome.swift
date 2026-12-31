// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import Foundation

/// Where Drama Studio keeps its downloads and settings.
///
/// `DRAMA_STUDIO_HOME=<folder>` moves all of it into that folder, with the
/// settings in a `defaults.plist` there, and stops the app from using the
/// Hugging Face cache, so a first run can be tried without touching the real ones.
enum AppHome {
    static let override = StudioHome.override
    static let support = StudioHome.directory

    /// The folder the pinned revision of `engine` downloads into.
    static func models(for engine: SpeechEngineID) -> URL {
        support.appending(path: "Models/\(engine.install.plan.folderName)", directoryHint: .isDirectory)
    }

    /// The voice library: one JSON file per voice, with its clip beside it.
    static var voices: URL { support.appending(path: "Voices", directoryHint: .isDirectory) }

    /// Where the codec zip waits between its download and its unpacking.
    static var downloads: URL { support.appending(path: "Downloads", directoryHint: .isDirectory) }

    static var codec: URL { DramaCodec.defaultDirectory }

    static var tuning: URL { DramaSynthesizer.defaultTuningDirectory }

    static var usesHuggingFaceCache: Bool { override == nil }

    /// A suite named by an absolute path keeps its plist at that path.
    static let defaults: UserDefaults = override.flatMap { UserDefaults(suiteName: $0.appending(path: "defaults.plist").path) } ?? .standard
}
