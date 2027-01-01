// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import Foundation
import Synchronization
internal import MingTTS

/// Where the Ming-3.0-tts-0.5B checkpoint lives: `model.safetensors`,
/// `tokenizer.json` and, for cloning, `campplus.onnx`.
public struct MingLocation: Sendable, Equatable {
    /// Where a checkpoint folder came from, which decides how setup says to
    /// complete it.
    public enum Source: Sendable, Equatable {
        /// A snapshot `hf download` put in the ``HuggingFaceCache``.
        case huggingFaceCache
        /// The folder an app downloads the pinned revision into and resumes from its settings.
        case appDownload
        /// A folder someone named: `MING_WEIGHTS`, a command-line option or a setting.
        case named
    }

    public var directory: URL
    public var source: Source
    public init(directory: URL, source: Source = .named) {
        self.directory = directory
        self.source = source
    }

    /// The folder `MING_WEIGHTS` names, complete or not, so setup can say
    /// what it lacks; else the newest complete snapshot in the
    /// ``HuggingFaceCache``, or the newest one when none is complete; nil
    /// when there is neither.
    public static func find() -> MingLocation? {
        let environment = ProcessInfo.processInfo.environment
        let named = environment["MING_WEIGHTS"].map { !$0.isEmpty } ?? false
        return MingCheckpoint.find(environment: environment).map { MingLocation(directory: $0.directory, source: named ? .named : .huggingFaceCache) }
    }

    /// The files MingTTS reads: the weights, the tokenizer and, to clone a voice, the speaker encoder.
    public static let requiredFiles = MingCheckpoint.synthesisFiles + MingCheckpoint.cloningFiles

    /// The files of ``requiredFiles`` the folder lacks.
    public var missingFiles: [String] { MingCheckpoint(directory: directory).missingFiles }

    public var isComplete: Bool { missingFiles.isEmpty }
}

/// Ming-3.0-tts-0.5B behind the same protocol as Drama 3. Requests run one
/// at a time on this actor. Loading maps 2.8 GB of weights; an M3 Max
/// generates about 60 steps of 80 ms a second, five times real time.
///
/// Each sentence is one Ming request, verified and retried like a Drama 3
/// chunk. A cloned voice conditions every sentence; a designed or built-in
/// voice speaks the first sentence, whose audio is then encoded and cloned
/// for the rest, as Ming's own style tasks do. The finished take's opening
/// sentences are encoded the same way so a later take can continue the voice.
public actor MingSynthesizer: SpeechSynthesizer {
    /// The longest take excerpt a later take clones. Longer references leave
    /// Ming's 512-position cache too little room to generate.
    package static let excerptSeconds = 10.0
    public nonisolated let location: MingLocation
    private var model: MingTTSModel?
    private var loading: Task<MingTTSModel, Error>?
    private nonisolated let loaded = Mutex(false)

    public init(location: MingLocation) { self.location = location }

    public nonisolated var engineDescription: EngineDescription {
        EngineDescription(engine: .ming, modelID: SpeechEngineID.ming.install.repo, snapshot: location.directory.lastPathComponent, isMock: false)
    }

    /// Ming has no kernel tuning: false once loaded.
    public nonisolated var isTuned: Bool? { loaded.withLock { $0 } ? false : nil }
    public nonisolated var isLoaded: Bool { loaded.withLock { $0 } }

    public func load(onPhase: @escaping @Sendable (String) -> Void) async throws {
        _ = try await loadedModel(onPhase: onPhase)
    }

    private func loadedModel(onPhase: @escaping @Sendable (String) -> Void = { _ in }) async throws -> MingTTSModel {
        if let model { return model }
        if let loading { return try await loading.value }
        onPhase("Mapping weights")
        let task = Task.detached(priority: .userInitiated) { [location] in try MingTTSModel(directory: location.directory) }
        loading = task
        defer { loading = nil }
        let model = try await task.value
        self.model = model
        loaded.withLock { $0 = true }
        return model
    }

    /// Encodes a clip for cloning, loading the engine if needed. About 260 ms
    /// for a 12 s clip on an M3 Max.
    public func encodeVoice(samples: [Float], transcript: String) async throws -> VoiceEncoding {
        let model = try await loadedModel()
        return .ming(reference: try Self.encode(try Self.speech(in: samples), transcript: transcript, with: model))
    }

    /// A clip without the silence at its ends. A reference that ends in
    /// silence teaches Ming to stop: with 2 s of it, one line in six ran out
    /// of attempts, and none did once it was trimmed.
    package static func speech(in clip: [Float]) throws -> [Float] {
        let speech = trimSilence(clip, sampleRate: ModelConstants.sampleRate)
        guard !speech.isEmpty else { throw EngineError.badVoiceEncoding("the clip is silent") }
        return speech
    }

    static func encode(_ samples: [Float], transcript: String, with model: MingTTSModel) throws -> MingVoiceEncoding {
        let reference: MingReferenceVoice
        do {
            reference = try model.encodeReference(samples: samples, sampleRate: ModelConstants.sampleRate, transcript: transcript)
        } catch MingTTSError.badInput(let problem) {
            throw EngineError.badVoiceEncoding(problem)
        }
        return try MingVoiceEncoding(transcript: reference.transcript, sampleCount: samples.count,
                                     latents: reference.latents, speakerEmbedding: reference.speakerEmbedding)
    }

    public nonisolated func synthesize(_ request: SpeechRequest) -> AsyncThrowingStream<SpeechEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await self.run(request, continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    struct Attempt: ChunkAttempt {
        /// The wording it speaks.
        var text: String
        var samples: [Float]
        var end: FrameGenerator.ChunkEnd
        var spokenSeconds: Double
        var steps: Int
        var prefillSeconds: Double
        var decodeSeconds: Double
    }

    private func run(_ request: SpeechRequest, continuation: AsyncThrowingStream<SpeechEvent, Error>.Continuation) async throws {
        let plan = try MingPlan(request)
        let config = request.config
        let verifier = try LocalWordVerifier.prepare(lines: plan.chunks.map(\.spoken.text), language: request.language, config: config, shouldContinue: { !Task.isCancelled })
        let language = plan.language.flatMap(MingLanguage.init(id:)) ?? .english
        continuation.yield(.loadingModel(progress: 0, detail: "Mapping weights"))
        let model = try await loadedModel { detail in continuation.yield(.loadingModel(progress: 0, detail: detail)) }
        continuation.yield(.loadingModel(progress: 1, detail: "Ready"))
        let shouldContinue = { !Task.isCancelled }

        var timings = SpeechTimings()
        var chain = VerifiedChunkChain(verifier)
        var sentences: [SpokenSentence] = []
        var samples: [Float] = []
        var chunkSamples: [[Float]] = []
        var chunkTexts: [String] = []
        var finishedByEOS = true
        var conditioning = MingConditioning.zeroSpeaker
        var cloned = plan.voice.references
        let baseSeed = config.seed ?? UInt64.random(in: 0...UInt64.max)

        for (index, chunk) in plan.chunks.enumerated() {
            guard shouldContinue() else { throw CancellationError() }
            continuation.yield(.chunkStarted(index: index, count: plan.chunks.count, text: chunk.line))
            guard !UnicodeWhitespace.strip(chunk.wording(attempt: 0)).isEmpty else {
                sentences.append(SpokenSentence(text: chunk.line, samples: 0))
                chunkSamples.append([])
                chunkTexts.append("")
                continue
            }
            let task: MingTask
            if let reference = plan.reference(for: chunk, among: cloned) {
                conditioning = .clone(try reference.mingReference())
                task = chunk.spoken.style.map { .emotion($0.emotion.ming) } ?? .plain
            } else {
                task = plan.voice.openingTask
            }
            let expected = FrameGenerator.expectedSeconds(for: chunk.line)
            let maxSteps = Self.stepCap(for: chunk.line, config: config, expectedSeconds: plan.expectedSeconds[index])
            var promptReported = false
            func attempt(_ number: Int) throws -> Attempt {
                guard shouldContinue() else { throw CancellationError() }
                var options = SynthesisOptions()
                options.cfg = Self.guidance(attempt: number)
                options.seed = baseSeed &+ UInt64(number)
                options.maxSteps = maxSteps
                let text = chunk.wording(attempt: number)
                let mingRequest = try MingRequest(text: text, task: task, language: language, conditioning: conditioning)
                var pcm: [Float] = []
                var steps = 0
                let start = Date()
                let reports = try model.synthesize(mingRequest, options: options) { _, chunkPCM in
                    try Task.checkCancellation()
                    if !promptReported {
                        promptReported = true
                        continuation.yield(.prefill(rows: 0))
                    }
                    pcm += chunkPCM
                    steps = pcm.count / MingVoiceEncoding.samplesPerLatent
                    continuation.yield(.frame(index: max(0, steps - 1), maxFrames: maxSteps))
                }
                let wall = Date().timeIntervalSince(start)
                let prefill = reports.reduce(0) { $0 + $1.prefillSeconds }
                let generated = reports.reduce(0) { $0 + $1.steps }
                let end: FrameGenerator.ChunkEnd = reports.allSatisfy(\.stopped) ? .eos : .frameCap
                let spoken = max(0, Double(pcm.count) / Double(ModelConstants.sampleRate) - DramaSynthesizer.trailingSilenceSeconds(pcm))
                return Attempt(text: text, samples: pcm, end: end, spokenSeconds: spoken, steps: generated, prefillSeconds: prefill, decodeSeconds: max(0, wall - prefill))
            }
            var result = try ChunkAttempts.run(index: index, maxRetries: max(0, config.maxRetries), expectedSeconds: expected, config: config,
                                               shouldContinue: shouldContinue, attempt: { number in
                                                   let attempt = try attempt(number)
                                                   timings.prefillSeconds += attempt.prefillSeconds
                                                   timings.decodeSeconds += attempt.decodeSeconds
                                                   timings.framesGenerated += attempt.steps
                                                   return attempt
                                               }, verify: { attempt in
                                                   let start = Date()
                                                   defer { timings.verificationSeconds += Date().timeIntervalSince(start) }
                                                   return try chain.accept(attempt.samples, at: index, shouldContinue: shouldContinue)
                                               }) { number, spoken in
                continuation.yield(.retry(chunkIndex: index, attempt: number))
            }
            if let verified = try chain.commit() { result.samples = verified }
            finishedByEOS = finishedByEOS && result.end == .eos
            samples += result.samples
            chunkSamples.append(result.samples)
            chunkTexts.append(result.text)
            sentences.append(SpokenSentence(text: chunk.line, samples: result.samples.count))
            if !result.samples.isEmpty { continuation.yield(.audio(samples: result.samples, chunkIndex: index)) }
            if cloned.isEmpty, !result.samples.isEmpty {
                cloned = [try Self.encode(Self.trimmed(result.samples), transcript: result.text, with: model)]
            }
        }
        try Task.checkCancellation()
        guard !samples.isEmpty else { throw PromptError.emptyText("spoken words") }
        let excerpt = Self.excerpt(chunks: chunkTexts, samples: chunkSamples)
        let encodeStart = Date()
        let reference = try Self.encode(Self.trimmed(excerpt.samples), transcript: excerpt.transcript, with: model)
        timings.codecSeconds += Date().timeIntervalSince(encodeStart)
        let take = Take(text: plan.turnText, context: .ming(reference: reference, sampleCount: samples.count))
        continuation.yield(.finished(SpeechResult(take: take, samples: samples, timings: timings, finishedByEOS: finishedByEOS, sentences: sentences,
                                                wordCoverage: config.wordVerification == .required ? .recognized : .unchecked,
                                                notices: plan.notices + (verifier?.notices ?? []))))
    }

    /// The flow head's classifier-free guidance scale per attempt. Ming's
    /// reference uses 2.0. After a `[Laughter]` tag the model can keep
    /// laughing to the step cap instead of returning to the words; on the
    /// harness's cue lines 3.0 made that worse (21 of 36 first passes against
    /// 24), 1.5 best (29) and 1.0 close (27, no line exhausted). Which scale
    /// a voice derails at is the voice's own, and a new seed alone rarely
    /// rescues it, so the first attempt runs at 1.5 and retries cycle through
    /// the other two.
    package static let guidanceLadder: [Float] = [1.5, 1.0, 2.0]

    package static func guidance(attempt: Int) -> Float {
        guidanceLadder[attempt % guidanceLadder.count]
    }

    /// The most steps one sentence may run: the configured frame cap in
    /// seconds, plus ``GenerationConfig/capSecondsPerCue`` per cue as Drama 3
    /// allows, in 80 ms steps.
    package static func stepCap(for line: String, config: GenerationConfig, expectedSeconds: Double) -> Int {
        let frames = FrameGenerator.frameBudget(for: line, config: config, expectedSeconds: expectedSeconds)
        let seconds = Double(frames) * Double(ModelConstants.samplesPerFrame) / Double(ModelConstants.sampleRate)
        return max(1, Int((seconds * SpeechEngineID.ming.capabilities.stepsPerSecondOfAudio).rounded(.up)))
    }

    /// The opening sentences of a take, whole, up to ``excerptSeconds``; at
    /// least the first sentence that has audio.
    package static func excerpt(chunks: [String], samples: [[Float]]) -> (transcript: String, samples: [Float]) {
        var transcript: [String] = []
        var audio: [Float] = []
        let limit = Int(excerptSeconds * Double(ModelConstants.sampleRate))
        for (text, pcm) in zip(chunks, samples) where !pcm.isEmpty {
            if !audio.isEmpty, audio.count + pcm.count > limit { break }
            transcript.append(text)
            audio += pcm
        }
        return (transcript.joined(separator: " "), audio)
    }

    /// Spoken sentences without the silence after them, cut as ``speech(in:)``
    /// cuts a clip: 50 ms after the last 10 ms that are louder than 1% of the
    /// peak. A whole silent frame can hold the "p" of "sharp". Without it, a
    /// voice cloned from "shar" began the next sentence with that "p", and
    /// Whisper heard a word in it. The silence in front stays.
    static func trimmed(_ samples: [Float]) -> [Float] {
        let window = ModelConstants.sampleRate / 100, floor = (samples.lazy.map(abs).max() ?? 0) * 0.01
        let end = stride(from: samples.count, to: 0, by: -window).first { end in
            let sound = samples[max(0, end - window)..<end]
            return (sound.reduce(0) { $0 + $1 * $1 } / Float(sound.count)).squareRoot() > floor
        } ?? 0
        return Array(samples.prefix(end + 5 * window))
    }
}

extension MingPlan.Voice {
    /// The task of a chunk that speaks before there is audio to clone.
    var openingTask: MingTask {
        switch self {
        case .design(let description): .voiceDesign(description)
        case .builtIn(let name): .builtInVoice(MingVoice(ip: name))
        case .clone: .plain
        }
    }
}

extension MingVoiceEncoding {
    func mingReference() throws -> MingReferenceVoice {
        try MingReferenceVoice(transcript: transcript, latents: latents, speakerEmbedding: speakerEmbedding)
    }
}

extension MingCues.Emotion {
    var ming: MingEmotion {
        switch self {
        case .happy: .happy
        case .sad: .sad
        case .angry: .angry
        case .fearful: .fearful
        case .surprised: .surprised
        }
    }
}
