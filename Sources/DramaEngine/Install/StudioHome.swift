// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// The folder everything Drama Studio keeps lives in: voices, pronunciation
/// rules, takes, downloads, the codec and what is built from the weights.
///
/// `DRAMA_STUDIO_HOME=<folder>` names another one, so a trial copy of the app
/// or the CLI can't read or change the usual one.
package enum StudioHome {
    package static var override: URL? {
        ProcessInfo.processInfo.environment["DRAMA_STUDIO_HOME"].flatMap { $0.isEmpty ? nil : URL(filePath: $0, directoryHint: .isDirectory) }
    }

    /// `~/Library/Application Support/DramaStudio` unless ``override`` is set.
    package static var directory: URL {
        override ?? URL.applicationSupportDirectory.appending(path: "DramaStudio", directoryHint: .isDirectory)
    }

    package static func folder(_ name: String) -> URL { directory.appending(path: name, directoryHint: .isDirectory) }
}
