// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import DramaEngine
import DramaServer
import Foundation

/// One command's options. What it does not know ends the program: with a
/// misspelled `--port` it would otherwise serve on the usual one.
struct Options {
    private var values: [String: String] = [:]
    private var flags: Set<String> = []

    init(_ command: String, _ arguments: some Sequence<String>, values names: Set<String>, flags switches: Set<String> = []) {
        var rest = Array(arguments)[...]
        while let argument = rest.popFirst() {
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let name = parts[0].hasPrefix("--") ? String(parts[0].dropFirst(2)) : ""
            if switches.contains(name), parts.count == 1 {
                flags.insert(name)
            } else if names.contains(name) {
                guard let value = parts.count == 2 ? parts[1] : rest.popFirst(), !value.isEmpty, parts.count == 2 || !value.hasPrefix("--") else {
                    misuse("--\(name) needs a value", of: command)
                }
                values[name] = value
            } else {
                misuse(argument.hasPrefix("-") ? "unknown option \(parts[0])" : "\"\(argument)\" is one word too many", of: command)
            }
        }
    }

    subscript(_ name: String) -> String? { values[name] }
    func has(_ name: String) -> Bool { flags.contains(name) }
}

func fail(_ m: String, status: Int32 = 1) -> Never { FileHandle.standardError.write((m + "\n").data(using: .utf8)!); exit(status) }

let usages = [
    "serve": "usage: drama serve [--port N] [--engine drama3|ming] [--model DIR] [--ming-weights DIR] [--voices DIR] [--no-token]",
    "setup": "usage: drama setup [--model DIR] [--ming-weights DIR]",
    "check-words": "usage: drama check-words WAV SCRIPT accepted|rejected",
]

func misuse(_ problem: String, of command: String) -> Never { fail("drama \(command): \(problem)\n\(usages[command]!)", status: EX_USAGE) }

/// drama setup [--model <dir>] [--ming-weights <dir>]: what each engine's
/// install has and what it lacks, with the fix for each gap. Reads files only.
/// Exits 1 when no engine is ready.
func setup(_ args: Options) -> Never {
    let reports = [
        DramaSetup.check(location: args["model"].map { ModelLocation(directory: URL(fileURLWithPath: $0)) } ?? .huggingFaceCache()),
        DramaSetup.check(ming: args["ming-weights"].map { MingLocation(directory: URL(fileURLWithPath: $0)) } ?? MingLocation.find()),
    ]
    for report in reports {
        print("\(report.engine.capabilities.name), \(report.engine.install.repo): \(report.isReady ? "ready" : "not ready")")
        for item in report.items {
            let mark = switch item.state {
            case .ready: "ok     "
            case .missing: "missing"
            case .builtOnFirstLoad: "later  "
            }
            print("  \(mark) \(item.component.rawValue): \(item.summary)")
            if let fix = item.fix { print("          \(fix)") }
        }
    }
    exit(reports.contains(where: \.isReady) ? 0 : 1)
}

/// drama serve [--port 8780] [--no-token] [--engine drama3|ming] [--model <dir>] [--ming-weights <dir>] [--voices <dir>]:
/// the app's HTTP API, headless, on every installed engine. `--engine`, else
/// DRAMA_ENGINE, picks the one requests use when they name none; it defaults
/// to Drama 3 when installed. DRAMA_PREVIEW_ENGINE=1 serves mocks of both
/// engines, as in the app; MING_WEIGHTS or the Hugging Face cache locates Ming.
/// `--voices` names the voice library, by default the app's.
func serve(_ args: Options) throws -> Never {
    guard let port = args["port"].map({ UInt16($0) }) ?? APIService.defaultPort else { misuse("--port must be between 0 and 65535", of: "serve") }
    let named = args["engine"] ?? ProcessInfo.processInfo.environment["DRAMA_ENGINE"].flatMap { $0.isEmpty ? nil : $0 }
    let chosen = named.map { name -> SpeechEngineID in
        guard let engine = SpeechEngineID(rawValue: name) else {
            misuse("\(args["engine"] == nil ? "DRAMA_ENGINE" : "--engine") must be drama3 or ming", of: "serve")
        }
        return engine
    }
    var factories: [SpeechEngineID: SpeechEngines.Factory] = [:]
    var gaps: [SpeechEngineID: String] = [:]
    if ProcessInfo.processInfo.environment["DRAMA_PREVIEW_ENGINE"] == "1" {
        for engine in SpeechEngineID.allCases { factories[engine] = .mock(engine) }
    } else {
        let drama = args["model"].map { ModelLocation(directory: URL(fileURLWithPath: $0)) } ?? ModelLocation.huggingFaceCache()
        if let drama, drama.isComplete, DramaCodec.modelsExist() {
            factories[.drama3] = .drama3(location: drama, codecDirectory: DramaCodec.defaultDirectory)
        } else {
            gaps[.drama3] = "no complete Drama 3 install; pass --model <dir> or run `drama setup` for what is missing"
        }
        if let ming = args["ming-weights"].map({ MingLocation(directory: URL(fileURLWithPath: $0)) }) ?? MingLocation.find(), ming.isComplete {
            factories[.ming] = .ming(location: ming)
        } else {
            gaps[.ming] = "no complete Ming checkpoint; pass --ming-weights <dir>, set MING_WEIGHTS, or run `drama setup` for what is missing"
        }
    }
    guard let engine = chosen ?? SpeechEngineID.allCases.first(where: { factories[$0] != nil }) else {
        fail(SpeechEngineID.allCases.compactMap { gaps[$0] }.joined(separator: "\n"))
    }
    guard factories[engine] != nil else { fail(gaps[engine] ?? "\(engine.capabilities.name) isn't installed") }
    for (other, gap) in gaps where other != engine { FileHandle.standardError.write("\(other.capabilities.name) not served: \(gap)\n".data(using: .utf8)!) }
    let voices = args["voices"].map { VoiceDirectory(url: URL(fileURLWithPath: $0, isDirectory: true)) } ?? VoiceDirectory()
    let synthesizer = try SpeechEngines(selected: engine, factories: factories, voices: voices)
    let served = SpeechEngineID.allCases.filter { factories[$0] != nil }.map(\.capabilities.name).joined(separator: " and ")
    let token = args.has("no-token") ? nil : try APIToken.loadOrCreate()
    let service = APIService(synthesizer: synthesizer, voices: voices, token: token, version: "cli")
    let server = APIServer(service: service, port: port) { state in
        switch state {
        case .listening(let port):
            print("Drama API on http://127.0.0.1:\(port) (\(service.info.kind.rawValue): \(served); \(engine.capabilities.name) by default)")
            print(token == nil ? "no bearer token (--no-token)" : "bearer token in \(APIToken.defaultURL.path)")
            fflush(stdout)
        case .failed(let message):
            fail("API server failed: \(message)")
        case .stopped, .starting:
            break
        }
    }
    server.start()
    Task.detached {
        do {
            try await synthesizer.load { FileHandle.standardError.write("loading: \($0)\n".data(using: .utf8)!) }
            FileHandle.standardError.write("model loaded\n".data(using: .utf8)!)
        } catch {
            fail("model failed to load: \(error)")
        }
    }
    dispatchMain()
}

let usage = "usage: drama <serve|setup|check-words> [options]"
let arguments = CommandLine.arguments.dropFirst()
let command = arguments.first ?? ""
let options = arguments.dropFirst()
if ["help", "--help", "-h"].contains(command) {
    print(options.first.flatMap { usages[$0] } ?? usage)
    exit(0)
}
if let help = usages[command], options.contains(where: { ["--help", "-h"].contains($0) }) {
    print(help)
    exit(0)
}
switch command {
case "serve": try serve(Options(command, options, values: ["port", "engine", "model", "ming-weights", "voices"], flags: ["no-token"]))
case "setup": setup(Options(command, options, values: ["model", "ming-weights"]))
case "check-words": exit(WordCheckDiagnostic.run(Array(options)))
default: fail(command.isEmpty ? usage : "drama has no command \(command)\n\(usage)", status: EX_USAGE)
}
