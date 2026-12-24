// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import Foundation
import Testing
@testable import MacCareCore

struct TextLineTests {
    private func word(_ text: String, _ from: CGFloat, _ to: CGFloat, _ confidence: Double = 0.9) -> TextWord {
        TextWord(text: text, span: from...to, confidence: confidence)
    }

    private func line(_ words: [TextWord], x: CGFloat = 0, y: CGFloat = 0, width: CGFloat = 100) -> TextLine {
        TextLine(words: words, box: CGRect(x: x, y: y, width: width, height: 20))
    }

    @Test func knowsScripts() {
        #expect(word("Zoom", 0, 1).isLatin)
        #expect(!word("a", 0, 1).isLatin)
        #expect(!word("কs", 0, 1).isLatin)
        #expect(word("১০টায়,", 0, 1).isBangla)
        #expect(word("১০", 0, 1).isBangla && !word("১০", 0, 1).hasBanglaLetter)
        #expect(!word("8৪", 0, 1).isBangla && !word("...", 0, 1).isBangla)
    }

    @Test func takesEnglishFromMacOSAndTheRestFromTheBanglaReader() {
        let seen = line([word("आजाकव", 0, 40, 0.3), word("meeting", 45, 90, 0.3), word("मकाल", 95, 120, 0.3)])
        let merged = seen.merged(with: [word("আজকের", 1, 40), word("76616", 46, 89, 0.3), word("সকাল", 95, 121)])
        #expect(merged.text == "আজকের meeting সকাল")
    }

    @Test func banglaMistakenForLatinIsCorrected() {
        let seen = line([word("feature", 0, 40, 0.3), word("sobls", 45, 60, 0.3)])
        #expect(seen.merged(with: [word("ৎ৮", 0, 40, 0.2), word("১০টায়", 45, 60)]).text == "feature ১০টায়")
    }

    @Test(arguments: ["|", "1", "৷", "।"]) func repairsFullStop(_ mark: String) {
        #expect(line([]).merged(with: [word("হয়েছে", 0, 40), word(mark, 42, 44)]).text == "হয়েছে।")
    }

    @Test func fullStopIsNotInventedAfterNumbers() {
        #expect(line([]).merged(with: [word("রোড", 0, 40), word("২", 42, 50), word("1", 52, 54)]).text == "রোড ২ 1")
    }

    @Test func certainlyLatin() {
        #expect(line([word("Open", 0, 1), word("30", 2, 3)]).isCertainlyLatin)
        #expect(line([word("The", 0, 1, 0.3), word("project", 2, 3, 0.3), word("deadline", 4, 5, 0.3)]).isCertainlyLatin)
        #expect(!line([word("Open", 0, 1), word("करून", 2, 3)]).isCertainlyLatin)
        #expect(!line([word("86", 0, 1)]).isCertainlyLatin)
    }

    @Test func oneShortWordDoesNotMakeAPageBangla() {
        let page = [line((0..<50).map { word("word", CGFloat($0), CGFloat($0) + 1) })]
        #expect(!TextRecognizer.isBangla([word("দো", 0, 1)], of: page))
        #expect(TextRecognizer.isBangla([word("সকাল", 0, 1)], of: page))
        #expect(!TextRecognizer.isBangla([word("সকাল", 0, 1, 0.3)], of: page))
        #expect(TextRecognizer.isBangla([word("না", 0, 1)], of: [line([word("ना", 0, 1)])]))
    }

    @Test func layout() {
        let lines = [
            line([word("Name", 0, 40)], width: 40), line([word("MacCare", 60, 100)], x: 60, y: 2, width: 40), line([]),
            line([word("Next", 0, 40)], y: 30),
        ]
        #expect(TextLayout.text(of: lines, keepsLineBreaks: true) == "Name MacCare\nNext")
        #expect(TextLayout.text(of: lines, keepsLineBreaks: false) == "Name MacCare Next")
    }
}

struct BanglaReaderTests {
    @Test func parsesRows() {
        let rows = BanglaReader.parse("0\t12\t40\t96\tআজ\nbroken\n1\t5\t9\t-1\ta\tb\n")
        #expect(rows == [
            .init(picture: 0, left: 12, right: 40, confidence: 0.96, text: "আজ"),
            .init(picture: 1, left: 5, right: 9, confidence: -0.01, text: "a\tb"),
        ])
    }

    @Test func missingProgramMeansNoReader() {
        #expect(BanglaReader(program: URL(fileURLWithPath: "/nowhere"), modelFolder: URL(fileURLWithPath: "/nowhere")) == nil)
    }

    /// Text in any colors reaches the reader as dark on white.
    @Test(arguments: [(NSColor.white, NSColor.black), (.black, .white), (.systemRed, .white), (.darkGray, .lightGray)])
    func alwaysDarkOnWhite(_ background: NSColor, _ text: NSColor) throws {
        let image = try #require(picture("Text", background: background, color: text))
        let line = try #require(LinePicture(image, box: CGRect(x: 0, y: 0, width: image.width, height: image.height)))
        #expect(line.pixels.first == 255)
        #expect(line.pixels.contains(0))
        #expect(line.pixels.count(where: { $0 > 128 }) > line.pixels.count / 2)
    }

    @Test func positionsSurviveScaling() throws {
        let image = try #require(picture("Text", background: .white, color: .black))
        let line = try #require(LinePicture(image, box: CGRect(x: 20, y: 10, width: 60, height: 20)))
        let header = try #require(String(data: line.pgm.prefix(while: { $0 != 10 }), encoding: .utf8)).split(separator: " ")
        #expect(line.pgm.count == header.joined(separator: " ").utf8.count + 1 + Int(header[1])! * Int(header[2])!)
        #expect(abs(line.positionInScreenshot(12) - 18) < 0.01)
    }

    @Test func boxOutsideThePictureIsSkipped() throws {
        let image = try #require(picture("Text", background: .white, color: .black))
        #expect(LinePicture(image, box: CGRect(x: 5000, y: 0, width: 50, height: 20)) == nil)
    }
}

struct CommandInputTests {
    @Test func largeInputComesBack() throws {
        let input = Data(repeating: 65, count: 2_000_000)
        #expect(try CommandRunner.run("/bin/cat", [], input: input).utf8.count == input.count)
    }

    /// A tool that quits without reading must not end the app.
    @Test func toolThatDoesNotRead() throws {
        #expect(try CommandRunner.run("/usr/bin/true", [], input: Data(count: 5_000_000)).isEmpty)
    }
}

/// Reads real pictures. Bangla needs the reader from `scripts/build-ocr.sh`.
@Suite(.serialized) struct TextRecognizerTests {
    private static let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["OCR_DIR"] ?? ".build/ocr")
    private static let reader = BanglaReader(program: folder.appending(path: "BanglaReader"), modelFolder: folder)

    @Test func english() async throws {
        let image = try #require(picture("Open System Settings\nTotal: 42 files", background: .white, color: .black))
        let recognizer = TextRecognizer(bangla: Self.reader)
        #expect(try await recognizer.text(in: image) == "Open System Settings\nTotal: 42 files")
        #expect(try await recognizer.text(in: image, keepsLineBreaks: false) == "Open System Settings Total: 42 files")
    }

    @Test func emptyPicture() async throws {
        let image = try #require(picture(" ", background: .white, color: .black))
        #expect(try await TextRecognizer(bangla: Self.reader).text(in: image).isEmpty)
    }

    @Test(.enabled(if: reader != nil), arguments: [NSColor.white, .black])
    func banglaAndEnglishTogether(_ background: NSColor) async throws {
        let text = "আজকের meeting সকালে\nবাংলাদেশের রাজধানী ঢাকা"
        let image = try #require(picture(text, background: background, color: background == .white ? .black : .white))
        let result = try await TextRecognizer(bangla: Self.reader).text(in: image)
        #expect(result.precomposedStringWithCanonicalMapping == text.precomposedStringWithCanonicalMapping)
    }
}

private func picture(_ text: String, background: NSColor, color: NSColor) -> CGImage? {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: color]
    let size = (text as NSString).size(withAttributes: attributes)
    guard let context = CGContext(
        data: nil, width: Int(size.width) + 40, height: Int(size.height) + 40, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    context.setFillColor(background.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    (text as NSString).draw(at: CGPoint(x: 20, y: 20), withAttributes: attributes)
    return context.makeImage()
}
