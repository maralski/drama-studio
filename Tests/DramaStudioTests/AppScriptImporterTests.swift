// Copyright 2026 Peter Marelas
// SPDX-License-Identifier: Apache-2.0
import AppKit
import XCTest
@testable import DramaStudio

final class AppScriptImporterTests: XCTestCase {
    @MainActor
    func testTextFromOlderAppsAndWindowsIsReadInItsOwnEncoding() throws {
        let directory = try temporaryDirectory(), western = "“It’s a café,” she said.\r\nIt costs 5 €."
        for (name, text, encoding) in [("utf8", western, String.Encoding.utf8), ("notepad", western, .utf16), ("windows", western, .windowsCP1252),
                                       ("japanese", "今日はいい天気ですね。散歩に行きましょう。", .shiftJIS)] {
            for suffix in ["txt", "srt"] {
                let file = directory.appending(path: "\(name).\(suffix)"), heading = suffix == "srt" ? "1\r\n00:00:01,000 --> 00:00:02,000\r\n" : ""
                try XCTUnwrap((heading + text).data(using: encoding)).write(to: file)
                XCTAssertEqual(try ScriptImporter.importFile(at: file).split(separator: "\n").joined(separator: " "),
                               text.replacingOccurrences(of: "\r\n", with: " "), file.lastPathComponent)
            }
            XCTAssertEqual(try NarrationDocument.importFile(at: directory.appending(path: "\(name).txt")).segments.map(\.text), [text.replacingOccurrences(of: "\r\n", with: "\n")])
        }
        let picture = directory.appending(path: "picture.txt")
        try Data((0..<64).map { UInt8(($0 * 37 + 131) % 256) }).write(to: picture)
        XCTAssertThrowsError(try ScriptImporter.importFile(at: picture)) { XCTAssertTrue($0.localizedDescription.hasPrefix("Couldn't read picture.txt"), "\($0)") }
    }

    func testMarkdownBecomesPlainProse() {
        let markdown = """
        # Chapter One

        It was a **dark** and _stormy_ night, said [the narrator](https://example.com).

        > She paused. [sighs]

        - First item
        2. Second item with `code`
        ***
        | Name | Line |
        |------|------|
        | Ann | Hi |

        ```
        let x = 1
        ```
        Keep snake_case and <whisper>quiet</whisper> <span>but drop span</span>.
        """
        XCTAssertEqual(ScriptImporter.plainText(fromMarkdown: markdown), """
        Chapter One

        It was a dark and stormy night, said the narrator.

        She paused. [sighs]

        First item
        Second item with code
        Name, Line
        Ann, Hi

        let x = 1
        Keep snake_case and <whisper>quiet</whisper> but drop span.
        """)
    }

    func testSubRipDropsIndicesAndTimestampsAndJoinsCues() {
        let srt = "1\r\n00:00:01,000 --> 00:00:02,500\r\nHello there.\r\n\r\n2\r\n00:00:03,000 --> 00:00:04,000\r\n<i>General</i> Kenobi,\r\nyou are bold.\r\n\r\n3\r\n00:00:05,000 --> 00:00:06,000\r\n1984\r\n"
        XCTAssertEqual(ScriptImporter.plainText(fromSubtitles: srt), "Hello there. General Kenobi, you are bold. 1984")
    }

    func testWebVTTDropsHeaderNotesIdentifiersAndVoiceSpans() {
        let vtt = """
        WEBVTT - Example

        NOTE This is a comment

        intro
        00:01.000 --> 00:02.000 align:start
        <v Roger>Welcome back.

        00:02.000 --> 00:03.000
        <v Roger>Welcome back.

        00:03.500 --> 00:05.000
        - Ready when you are.
        """
        XCTAssertEqual(ScriptImporter.plainText(fromSubtitles: vtt), "Welcome back. Ready when you are.")
    }

    @MainActor
    func testRichFormatsImportThroughTheirDocumentTypes() throws {
        let source = NSAttributedString(string: "Rich line one.\nRich line two.")
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        for format in [ImportFormat.rtf, .html, .docx] {
            let url = dir.appending(path: "script.\(format.extensions[0])")
            let data = try source.data(from: NSRange(location: 0, length: source.length), documentAttributes: [.documentType: format.documentType!])
            try data.write(to: url)
            XCTAssertEqual(try ScriptImporter.importFile(at: url), "Rich line one.\nRich line two.", "\(format)")
        }
        let rtfd = dir.appending(path: "script.rtfd")
        try source.fileWrapper(from: NSRange(location: 0, length: source.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
            .write(to: rtfd, options: .atomic, originalContentsURL: nil)
        XCTAssertEqual(try ScriptImporter.importFile(at: rtfd), "Rich line one.\nRich line two.")
    }

    func testDocxUsesOfficeOpenXML() {
        XCTAssertEqual(ImportFormat(url: URL(filePath: "/x/Script.DOCX"))?.documentType, .officeOpenXML)
    }

    @MainActor
    func testDocumentFormatsOpenAsDocumentsAndNeverAsScriptText() throws {
        XCTAssertEqual(ImportFormat.allCases.filter(\.opensAsDocument), [.pptx, .pdf, .epub])
        XCTAssertEqual(ImportFormat(url: URL(filePath: "/x/Deck.PPTX")), .pptx)
        XCTAssertEqual(ImportFormat(url: URL(filePath: "/x/notes.txt"))?.opensAsDocument, false, "text stays a plain script")
        XCTAssertEqual(ImportFormat.pptx.contentType.identifier, "org.openxmlformats.presentationml.presentation")
        XCTAssertEqual(ImportFormat.epub.contentType.identifier, "org.idpf.epub-container")
        XCTAssertEqual(ImportFormat.pdf.contentType.identifier, "com.adobe.pdf")
        XCTAssertThrowsError(try ScriptImporter.importFile(at: URL(filePath: "/tmp/deck.pptx")))
    }

    @MainActor
    func testUnsupportedFileIsAnInlineError() {
        XCTAssertThrowsError(try ScriptImporter.importFile(at: URL(filePath: "/tmp/clip.mp3"))) { error in
            XCTAssertEqual((error as? LocalizedError)?.errorDescription?.hasPrefix("Drama Studio can't import clip.mp3"), true)
        }
    }
}
