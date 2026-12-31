// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Darwin
import Foundation
package import WordRecognitionProtocol

/// Each session owns one child, one model and one serial request stream. C
/// recognition never runs inside the app, so cancellation can reclaim it.
/// The child loads its model while the first speech is generated, and the
/// first transcript waits for it.
package final class IndependentWordRecognizer: @unchecked Sendable {
    private static let capacity = DispatchSemaphore(value: 4)
    private let pid: pid_t
    private let channel: RecognitionChannel
    private let language: String
    private let lock = NSLock()
    private var retired = false
    /// What the child says it runs, once it is ready.
    package private(set) var identity: RecognitionReady?
    /// Clips sent whose transcripts haven't been read, oldest first. The child answers in this order.
    private var unanswered: [UUID] = []

    /// Where the helper and the language's model must be: beside the
    /// executable, or in embedded hosts such as XCTest beside the engine
    /// resource bundle or up to three folders above it. Installed apps keep
    /// the model in Contents/Resources.
    package static func runtimeFiles(language: String, runtimeDirectory: URL? = nil) -> (helper: URL, model: URL) {
        var executableDirectory = URL(fileURLWithPath: Bundle.main.executablePath ?? CommandLine.arguments[0]).deletingLastPathComponent()
        if let runtimeDirectory {
            executableDirectory = runtimeDirectory
        } else if Bundle.main.bundleURL.pathExtension != "app", !hasHelper(executableDirectory) {
            // SwiftPM puts the resource bundle beside the helper. Xcode's build system embeds it in
            // the test bundle's Contents/Resources, three folders below the helper.
            let besideBundle = EngineResources.bundle().bundleURL.deletingLastPathComponent()
            let folders = sequence(first: besideBundle) { $0.deletingLastPathComponent() }.prefix(4)
            executableDirectory = folders.first(where: hasHelper) ?? besideBundle
        }
        let helper = executableDirectory.appendingPathComponent(WordRecognitionAssets.helperName)
        let resourceDirectory = Bundle.main.bundleURL.pathExtension == "app" ? Bundle.main.resourceURL! : executableDirectory
        let model = resourceDirectory.appendingPathComponent(WordRecognitionAssets.modelDirectory)
            .appendingPathComponent(WordRecognitionAssets.model(for: language).fileName)
        return (helper, model)
    }

    private static func hasHelper(_ directory: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: directory.appendingPathComponent(WordRecognitionAssets.helperName).path)
    }

    /// Launches the child without waiting for its model. A missing helper or
    /// model throws here, before anything is generated.
    package init(language: String, deadline: ContinuousClock.Instant, shouldContinue: () -> Bool, runtimeDirectory: URL? = nil) throws {
        while Self.capacity.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            guard shouldContinue() else { throw CancellationError() }
            guard .now < deadline else { throw SpeechVerificationError.timedOut }
        }
        var releaseReservation = true
        defer { if releaseReservation { Self.capacity.signal() } }
        guard shouldContinue() else { throw CancellationError() }
        let (helper, model) = Self.runtimeFiles(language: language, runtimeDirectory: runtimeDirectory)
        guard FileManager.default.isExecutableFile(atPath: helper.path), FileManager.default.fileExists(atPath: model.path) else {
            throw SpeechVerificationError.unavailable("the bundled independent recognition helper or model is missing; rebuild with tools/make_app.sh")
        }
        var descriptors: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_STREAM, 0, &descriptors) == 0 else {
            throw SpeechVerificationError.unavailable("cannot create the private recognition channel")
        }
        defer { close(descriptors[1]) }
        let parentChannel = try RecognitionChannel(descriptor: descriptors[0])
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else {
            throw SpeechVerificationError.unavailable("cannot prepare the recognition helper's descriptors")
        }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else {
            throw SpeechVerificationError.unavailable("cannot prepare the recognition helper's launch")
        }
        defer { posix_spawnattr_destroy(&attributes) }
        guard posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
              posix_spawn_file_actions_adddup2(&actions, descriptors[1], STDIN_FILENO) == 0,
              posix_spawn_file_actions_addopen(&actions, STDOUT_FILENO, "/dev/null", O_WRONLY, 0) == 0,
              posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0) == 0 else {
            throw SpeechVerificationError.unavailable("cannot isolate the recognition helper's descriptors")
        }
        let strings: [UnsafeMutablePointer<CChar>] = [helper.path, language, model.path, String(getpid())].map { value in
            value.withCString { Darwin.strdup($0)! }
        }
        defer { strings.forEach { free($0) } }
        var arguments: [UnsafeMutablePointer<CChar>?] = strings.map { $0 } + [nil]
        var child: pid_t = 0
        var environment: [UnsafeMutablePointer<CChar>?] = [nil]
        let status = posix_spawn(&child, helper.path, &actions, &attributes, &arguments, &environment)
        guard status == 0 else { throw SpeechVerificationError.unavailable("cannot launch the independent recognizer (\(status))") }
        pid = child; channel = parentChannel; self.language = language
        // Reservation transfers to the exclusively owned waitpid reaper.
        releaseReservation = false
    }

    deinit { retire() }

    /// Waits until the child has loaded its model and checks that it is the expected one.
    package func waitUntilReady(deadline: ContinuousClock.Instant, shouldContinue: () -> Bool) throws {
        try exclusively { try identify(deadline: deadline, shouldContinue: shouldContinue) }
    }

    private func identify(deadline: ContinuousClock.Instant, shouldContinue: () -> Bool) throws {
        guard identity == nil else { return }
        let reply = try channel.receive(RecognitionReply.self, deadline: deadline, maximumBytes: 256 * 1024, shouldContinue: shouldContinue)
        let asset = WordRecognitionAssets.model(for: language)
        guard case .ready(let ready) = reply,
              ready.protocolVersion == WordRecognitionAssets.protocolVersion,
              ready.configurationID == WordRecognitionAssets.configurationID,
              ready.modelID == asset.id, ready.modelSHA256 == asset.sha256,
              ready.languages.contains(language) else {
            throw SpeechVerificationError.unavailable("the independent recognizer did not identify the expected model and language")
        }
        guard shouldContinue() else { throw CancellationError() }
        guard ContinuousClock.now < deadline else { throw SpeechVerificationError.timedOut }
        identity = ready
    }

    /// Runs `work` as the child's only user. Any failure ends the session.
    private func exclusively<Value>(_ work: () throws -> Value) throws -> Value {
        guard lock.try() else { throw SpeechVerificationError.unavailable("the independent recognizer is already checking audio") }
        defer { lock.unlock() }
        guard !retired else { throw SpeechVerificationError.unavailable("the independent recognition session has stopped") }
        do {
            return try work()
        } catch {
            retireLocked()
            throw Self.translate(error)
        }
    }

    package func transcript(pcm16: Data, deadline: ContinuousClock.Instant, shouldContinue: () -> Bool) throws -> String {
        try transcript(of: send(pcm16: pcm16, deadline: deadline, shouldContinue: shouldContinue), deadline: deadline, shouldContinue: shouldContinue)
    }

    /// Gives the child a clip and returns while it listens. ``transcript(of:deadline:shouldContinue:)``
    /// waits for the words. A clip whose words nobody asks for costs the next one its time.
    package func send(pcm16: Data, deadline: ContinuousClock.Instant, shouldContinue: () -> Bool) throws -> UUID {
        try exclusively {
            try identify(deadline: deadline, shouldContinue: shouldContinue)
            let id = UUID()
            try channel.send(RecognitionRequest(id: id, language: language, pcm16: pcm16), deadline: deadline, shouldContinue: shouldContinue)
            unanswered.append(id)
            return id
        }
    }

    package func transcript(of clip: UUID, deadline: ContinuousClock.Instant, shouldContinue: () -> Bool) throws -> String {
        try exclusively {
            while !unanswered.isEmpty {
                let id = unanswered.removeFirst()
                let reply = try channel.receive(RecognitionReply.self, deadline: deadline, maximumBytes: 256 * 1024, shouldContinue: shouldContinue)
                guard case .transcript(id, let text) = reply, text.utf8.count <= 256 * 1024 else { break }
                guard shouldContinue() else { throw CancellationError() }
                guard ContinuousClock.now < deadline else { throw SpeechVerificationError.timedOut }
                if id == clip { return text }
            }
            throw SpeechVerificationError.unavailable("the independent recognizer returned an invalid response")
        }
    }

    package func cancel() { retire() }

    private static func translate(_ error: Error) -> Error {
        if error is CancellationError { return error }
        if case RecognitionChannelError.timedOut = error { return SpeechVerificationError.timedOut }
        if error is SpeechVerificationError { return error }
        return SpeechVerificationError.unavailable("the independent recognizer stopped or returned an invalid response")
    }
    private func retire() {
        lock.lock(); defer { lock.unlock() }
        retireLocked()
    }
    private func retireLocked() {
        guard !retired else { return }
        retired = true
        channel.shutdown()
        let child = pid
        // Only this reaper calls waitpid. Until it observes exit, the PID cannot
        // be reused. Capacity includes retiring children, including hung C calls.
        DispatchQueue.global().async {
            kill(child, SIGTERM)
            let grace = ContinuousClock.now + .milliseconds(200)
            var status: Int32 = 0
            while ContinuousClock.now < grace {
                let result = waitpid(child, &status, WNOHANG)
                if result == child || (result == -1 && errno == ECHILD) { Self.capacity.signal(); return }
                if result == -1 && errno != EINTR { break }
                usleep(10_000)
            }
            kill(child, SIGKILL)
            while waitpid(child, &status, 0) == -1 && errno == EINTR {}
            Self.capacity.signal()
        }
    }
}
