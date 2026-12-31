// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
//
// ear: what the evals hear in an audio file, as JSON. It shares no code with
// Drama Studio, so a mistake in the app's own word check can't hide here.
//   ear FILE [--locale en-US]     words with their times, loudness, silences and pitch
//   ear FILE --no-words           the same without the transcript
//   ear --sound TEXT              a Chinese text's syllables: 她, 他 and 它 are all "ta"
// It never downloads a speech model. For a language macOS has none for, it asks
// Whisper: the weights the app checks its words with, but none of the app's code.
import AVFoundation
import Foundation
import Speech
import whisper

struct Problem: Error, CustomStringConvertible { var description: String }

func mono(_ url: URL) throws -> (samples: [Float], rate: Double, channels: Int) {
    let file = try AVAudioFile(forReading: url)
    guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
        return ([], file.fileFormat.sampleRate, Int(file.fileFormat.channelCount))
    }
    try file.read(into: buffer)
    let channels = Int(buffer.format.channelCount), count = Int(buffer.frameLength)
    var samples = [Float](repeating: 0, count: count)
    for channel in 0..<channels {
        let data = buffer.floatChannelData![channel]
        for i in 0..<count { samples[i] += data[i] / Float(channels) }
    }
    return (samples, file.fileFormat.sampleRate, channels)
}

/// Loudness of each 20 ms window in dB below full scale.
func levels(_ samples: [Float], window: Int) -> [Float] {
    stride(from: 0, to: samples.count, by: window).map { start in
        let part = samples[start..<min(start + window, samples.count)]
        let power = part.reduce(Float(0)) { $0 + $1 * $1 } / Float(part.count)
        return 10 * log10(max(power, 1e-10))
    }
}

/// The voice's pitch every 50 ms where there is one, by normalized autocorrelation at about 11 kHz.
func pitch(_ samples: [Float], rate: Double) -> [[Double]] {
    let step = max(1, Int((rate / 11_025).rounded())), low = rate / Double(step)
    let reduced = stride(from: 0, to: samples.count - step, by: step).map { i in samples[i..<(i + step)].reduce(0, +) / Float(step) }
    let window = Int(low * 0.045), hop = Int(low * 0.05), shortest = Int(low / 420), longest = Int(low / 65)
    var track: [[Double]] = []
    var start = 0
    while start + window + longest < reduced.count {
        defer { start += hop }
        let energy = (0..<window).reduce(Float(0)) { $0 + reduced[start + $1] * reduced[start + $1] }
        guard energy / Float(window) > 1e-5 else { continue }
        var scores = [Float](repeating: 0, count: longest + 1)
        for lag in shortest...longest {
            var cross: Float = 0, other: Float = 0
            for i in 0..<window { cross += reduced[start + i] * reduced[start + lag + i]; other += reduced[start + lag + i] * reduced[start + lag + i] }
            scores[lag] = cross / max((energy * other).squareRoot(), 1e-9)
        }
        let best = scores.max()!
        // The first strong peak, not the strongest: a multiple of the period scores as high.
        guard best > 0.6, let lag = (shortest + 1..<longest).first(where: { scores[$0] > 0.88 * best && scores[$0] >= scores[$0 - 1] && scores[$0] >= scores[$0 + 1] }) else { continue }
        track.append([Double(start) / low, low / Double(lag)])
    }
    return track
}

/// Whisper's words, with the times of the phrases they are in.
func whispered(_ samples: [Float], rate: Double, language: String) throws -> [(String, Double, Double)] {
    let repository = Bundle.main.executableURL!.resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../..")   // .build/evals/ear
    let model = ProcessInfo.processInfo.environment["EAR_MODEL"] ?? repository.appending(path: "Vendor/WordRecognition/Models/ggml-small.bin").standardizedFileURL.path
    whisper_log_set({ _, _, _ in }, nil)
    guard whisper_lang_id(language) >= 0, let context = whisper_init_from_file_with_params(model, whisper_context_default_params()) else {
        throw Problem(description: "Whisper can't transcribe \(language) with \(model)")
    }
    defer { whisper_free(context) }
    let from = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!, to = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    let input = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: AVAudioFrameCount(samples.count))!
    input.frameLength = input.frameCapacity
    samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
    let output = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(samples.count) * 16_000 / rate) + 1024)!
    var given = false
    AVAudioConverter(from: from, to: to)!.convert(to: output, error: nil) { _, status in
        status.pointee = given ? .endOfStream : .haveData
        defer { given = true }
        return given ? nil : input
    }
    var parameters = whisper_full_default_params(WHISPER_SAMPLING_BEAM_SEARCH)
    parameters.print_progress = false; parameters.print_timestamps = false
    let status = language.withCString { parameters.language = $0; return whisper_full(context, parameters, output.floatChannelData![0], Int32(output.frameLength)) }
    guard status == 0 else { throw Problem(description: "Whisper failed with \(status)") }
    return (0..<whisper_full_n_segments(context)).map {
        (String(cString: whisper_full_get_segment_text(context, $0)).trimmingCharacters(in: .whitespaces),
         Double(whisper_full_get_segment_t0(context, $0)) / 100, Double(whisper_full_get_segment_t1(context, $0)) / 100)
    }
}

/// The words Apple's recognizer hears, or nil where macOS has no model for the language.
func words(_ url: URL, locale name: String) async throws -> [(String, Double, Double)]? {
    guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: name)),
          await SpeechTranscriber.installedLocales.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) else { return nil }
    let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange])
    let analyzer = SpeechAnalyzer(modules: [transcriber])
    let reader = Task {
        var found: [(String, Double, Double)] = []
        for try await result in transcriber.results {
            for run in result.text.runs {
                let text = String(result.text[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { continue }
                found.append((text, run.audioTimeRange?.start.seconds ?? -1, run.audioTimeRange?.end.seconds ?? -1))
            }
        }
        return found
    }
    if let last = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: url)) { try await analyzer.finalizeAndFinish(through: last) }
    else { await analyzer.cancelAndFinishNow() }
    return try await reader.value
}

/// Apple's recognizer now and then skips a passage, most often a whisper after a normal voice, that it hears well alone.
/// So whatever sounds for a second or more without a word is played to it once more by itself.
func withSkipped(_ found: [(String, Double, Double)], _ samples: [Float], rate: Double, loud: [Double], locale: String) async throws -> [(String, Double, Double)] {
    var all = found, from = 0.0
    for (start, end) in found.map({ ($0.1, $0.2) }) + [(Double(samples.count) / rate, 0)] where start >= 0 {
        defer { from = max(from, end) }
        let sounding = loud.filter { $0 >= from && $0 < start }
        guard Double(sounding.count) * 0.02 >= 1 else { continue }
        let part = samples[Int(max(0, sounding.first! - 0.1) * rate)..<min(samples.count, Int(min(sounding.last! + 0.2, start) * rate))]
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!, buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(part.count))!
        buffer.frameLength = buffer.frameCapacity
        for (i, sample) in part.enumerated() { buffer.floatChannelData![0][i] = sample }
        let url = FileManager.default.temporaryDirectory.appending(path: "ear-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        // The file is complete once its writer is gone.
        try { try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer) }()
        let offset = Double(part.startIndex) / rate
        all += (try await words(url, locale: locale) ?? []).map { ($0.0, $0.1 + offset, $0.2 + offset) }
    }
    return all.sorted { $0.1 < $1.1 }
}

func rounded(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }

@main
struct Ear {
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        var locale = "en-US", transcribes = true
        if let i = arguments.firstIndex(of: "--locale"), i + 1 < arguments.count { locale = arguments[i + 1]; arguments.removeSubrange(i...(i + 1)) }
        if let i = arguments.firstIndex(of: "--no-words") { transcribes = false; arguments.remove(at: i) }
        if arguments.count == 2, arguments[0] == "--sound" {
            print(arguments[1].applyingTransform(.mandarinToLatin, reverse: false)?.applyingTransform(.stripCombiningMarks, reverse: false) ?? "")
            return
        }
        guard arguments.count == 1 else { FileHandle.standardError.write(Data("usage: ear FILE [--locale en-US] [--no-words]\n".utf8)); exit(64) }
        do {
            let url = URL(fileURLWithPath: arguments[0])
            let (samples, rate, channels) = try mono(url)
            let window = max(1, Int(rate * 0.02)), level = levels(samples, window: window)
            let loud = level.indices.filter { level[$0] > -45 }
            var gaps: [[Double]] = []
            for (a, b) in zip(loud, loud.dropFirst()) where Double(b - a - 1) * 0.02 >= 0.25 { gaps.append([rounded(Double(a + 1) * 0.02), rounded(Double(b) * 0.02)]) }
            let seconds = Double(samples.count) / rate
            var heard: [String: Any] = [
                "seconds": rounded(seconds), "rate": rate, "channels": channels,
                "peak": rounded(Double(samples.lazy.map(abs).max() ?? 0)), "clipped": samples.lazy.filter { abs($0) >= 0.9999 }.count,
                "loudness": rounded(Double(loud.map { level[$0] }.reduce(0, +)) / Double(max(loud.count, 1))),
                "head": rounded(Double(loud.first ?? level.count) * 0.02), "tail": rounded(max(0, seconds - Double((loud.last ?? -1) + 1) * 0.02)),
                "gaps": gaps, "pitch": pitch(samples, rate: rate).map { $0.map(rounded) },
            ]
            if transcribes {
                var apple = loud.isEmpty ? [] : try await words(url, locale: locale)
                if let once = apple, !loud.isEmpty { apple = try await withSkipped(once, samples, rate: rate, loud: loud.map { Double($0) * 0.02 }, locale: locale) }
                let found = try apple ?? whispered(samples, rate: rate, language: String(locale.prefix(2)))
                heard["ear"] = apple == nil ? "whisper" : "apple"
                heard["words"] = found.map { [$0.0, rounded($0.1), rounded($0.2)] as [Any] }
                heard["text"] = found.map(\.0).joined(separator: " ")
            }
            print(String(decoding: try JSONSerialization.data(withJSONObject: heard, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self))
        } catch {
            FileHandle.standardError.write(Data("ear: \(error)\n".utf8))
            exit(1)
        }
    }
}
