// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import Foundation

/// The bearer token that guards the API from web pages that can reach
/// localhost. Health stays open so launchers can poll readiness.
public enum APIToken {
    /// In `DRAMA_STUDIO_HOME` when that is set, so a trial copy of the app
    /// keeps its own token.
    public static var defaultURL: URL { StudioHome.directory.appending(path: "api-token") }

    public static func loadOrCreate(at url: URL = defaultURL) throws -> String {
        if let existing = try? String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), !existing.isEmpty {
            return existing
        }
        var generator = SystemRandomNumberGenerator()
        let token = (0..<32).map { _ in String(format: "%02x", UInt8.random(in: 0...255, using: &generator)) }.joined()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let file = open(url.path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        guard file >= 0, fchmod(file, 0o600) == 0 else { throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path]) }
        try FileHandle(fileDescriptor: file, closeOnDealloc: true).write(contentsOf: Data((token + "\n").utf8))
        return token
    }

    public static func authorizes(_ request: HTTPRequest, token: String?) -> Bool {
        guard let token else { return true }
        if request.method == "GET", request.path == "/v1/health" { return true }
        guard let header = request.header("authorization"), header.lowercased().hasPrefix("bearer ") else { return false }
        let presented = Array(header.dropFirst("bearer ".count).trimmingCharacters(in: .whitespaces).utf8)
        let expected = Array(token.utf8)
        guard presented.count == expected.count else { return false }
        return zip(presented, expected).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
