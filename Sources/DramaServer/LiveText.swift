// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import Foundation

/// Bytes of a newline-delimited body to whole lines, `\n` or `\r\n` ended.
public struct LineSplitter: Sendable {
    private var pending = Data()

    public init() {}

    public mutating func feed(_ data: Data) -> [String] {
        pending.append(data)
        var lines: [String] = []
        while let newline = pending.firstIndex(of: 10) {
            var line = pending[pending.startIndex..<newline]
            if line.last == 13 { line = line.dropLast() }
            lines.append(String(decoding: line, as: UTF8.self))
            pending = Data(pending[(newline + 1)...])
        }
        return lines
    }

    /// The unterminated last line, if any.
    public mutating func finish() -> [String] {
        defer { pending = Data() }
        return pending.isEmpty ? [] : [String(decoding: pending, as: UTF8.self)]
    }
}

/// Text that arrives a line at a time, cut into the sentences the engine
/// speaks as soon as each one is complete. The splitter of whole scripts makes
/// every cut, so a script sent in lines is spoken in the same sentences.
public struct LiveText: Sendable {
    private let rules: PronunciationDictionary
    /// The text still to speak, after the speaker and passage tags in force where it starts.
    private var pending = ""

    /// `rules` rewrite each sentence before it is spoken. A mark they take out ends no sentence: "Dr." in "Dr. Smith" when they say "Doctor".
    public init(rules: PronunciationDictionary = PronunciationDictionary()) { self.rules = rules }

    /// The sentences `line` completes. An empty line flushes the rest.
    public mutating func append(line: String) -> [String] {
        // The two characters `split` hides matches behind have no sound.
        let line = line.filter { $0 != "\u{F8FE}" && $0 != "\u{F8FF}" }
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return flush() }
        pending += pending.isEmpty ? line : " " + line
        let closing = Tags(at: pending).closing
        /// The sentences when `next` follows, the last of them without it.
        func cut(before next: String) -> [String] {
            var sentences = split(pending + " " + next + closing)
            sentences.append(sentences.removeLast().dropLast(next.count + closing.count).trimmingCharacters(in: .whitespaces))
            return sentences
        }
        // Only the last sentence can still change, by a word more or by the end of a cue left open, so the splitter is shown both.
        // A "[" that is still open after this much text is not a cue.
        var sentences = cut(before: pending.count < 400 ? "]x" : "xx")
        // "Take exit No." may go on with a number and "im 3." with a noun. A "No." alone is an answer.
        if sentences.dropLast().last?.contains(" ") == true {
            sentences = [sentences, cut(before: "5x"), cut(before: "Xx")].min { $0.count < $1.count }!
        }
        pending = sentences.removeLast()
        return sentences
    }

    /// The rest, finished or not. The speaker stays, and an open passage ends.
    public mutating func flush() -> [String] {
        let tags = Tags(at: pending)
        defer { pending = tags.speaker }
        return pending == tags.inForce ? [] : split(pending + tags.closing)
    }

    private func split(_ text: String) -> [String] {
        // A match whose replacement ends no sentence is hidden from the splitter behind characters no script has.
        var hidden: [String] = []
        let shown = rules.apply(to: text) { rule, match in
            guard Drama3Chunking.splitSentencesTagged(rule.sayAs + " x").count == 1 else { return match }
            hidden.append(match)
            return "\u{F8FE}\(hidden.count - 1)\u{F8FF}"
        }
        let sentences = Drama3Chunking.splitSentencesTagged(shown)
        return hidden.isEmpty ? sentences : sentences.map { $0.replacing(#/\u{F8FE}(\d+)\u{F8FF}/#) { hidden[Int($0.1)!] } }
    }

    /// The speaker tag and the passages, such as `<whisper>`, in force at the end of a text.
    private struct Tags {
        var speaker = ""
        private var passages: [Substring] = []

        init(at text: String) {
            for match in text.matches(of: #/<\|speaker:\d+\|>|<(/?)([A-Za-z][\w\-]*)>/#) {
                guard let name = match.2 else {
                    speaker = String(match.0)
                    passages = []   // the splitter ends open passages at a speaker tag
                    continue
                }
                if match.1 != "/" { passages.append(name) } else if passages.last == name { passages.removeLast() }
            }
        }

        var closing: String { passages.reversed().map { "</\($0)>" }.joined() }
        var inForce: String { (speaker + " " + passages.map { "<\($0)>" }.joined()).trimmingCharacters(in: .whitespaces) }
    }
}

/// How a streaming response frames audio and progress.
enum StreamFraming: Sendable {
    /// Raw 16-bit PCM in HTTP chunks, and nothing else.
    case pcm
    /// Server-Sent Events.
    case events

    init?(_ delivery: Delivery) {
        switch delivery {
        case .pcmStream: self = .pcm
        case .events: self = .events
        case .file: return nil
        }
    }

    var headers: [String: String] {
        var headers = ["X-Drama-Sample-Rate": String(AudioEncoding.sampleRate), "X-Drama-Format": "pcm_s16le_mono"]
        switch self {
        case .pcm: headers["Content-Type"] = AudioFormat.pcm.contentType
        case .events:
            headers["Content-Type"] = "text/event-stream"
            headers["Cache-Control"] = "no-cache"
        }
        return headers
    }

    func audio(_ samples: [Float]) -> Data {
        guard !samples.isEmpty else { return Data() }
        switch self {
        case .pcm: return AudioEncoding.pcm16(samples)
        case .events: return Self.event("audio", AudioEncoding.pcm16(samples).base64EncodedString())
        }
    }

    func sentence(index: Int, text: String, seconds: Double) -> Data {
        message("sentence", ["index": index, "text": text, "seconds": seconds])
    }

    func done(_ fields: [String: Any]) -> Data { message("done", fields) }

    func error(_ message: String) -> Data { self.message("error", ["message": message]) }

    /// Ends a response that failed. An event stream has said so in its
    /// `error` event and ends as a complete body. Raw PCM has no other way
    /// to say it, so its body ends without the chunk that completes it.
    func finish(_ out: AsyncThrowingStream<Data, Error>.Continuation, after error: Error) {
        switch self {
        case .events: out.finish()
        case .pcm: out.finish(throwing: error)
        }
    }

    private func message(_ name: String, _ fields: [String: Any]) -> Data {
        guard case .events = self else { return Data() }
        let rounded = fields.mapValues { value -> Any in
            guard let number = value as? Double else { return value }
            return NSDecimalNumber(string: String(format: "%.3f", number))
        }
        let json = (try? JSONSerialization.data(withJSONObject: rounded, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
        return Self.event(name, String(decoding: json, as: UTF8.self))
    }

    private static func event(_ name: String, _ data: String) -> Data {
        Data("event: \(name)\ndata: \(data)\n\n".utf8)
    }
}
