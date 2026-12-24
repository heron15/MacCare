// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import Vision

/// Reads the text on a picture. Everything happens on this Mac.
///
/// macOS finds the lines and reads English. It cannot read Bangla, so those lines go to `BanglaReader`,
/// and the English words inside them are still taken from macOS.
public struct TextRecognizer: Sendable {
    private let bangla: BanglaReader?

    /// Without a Bangla reader only English is read.
    public init(bangla: BanglaReader?) {
        self.bangla = bangla
    }

    public var readsBangla: Bool { bangla != nil }

    /// Loads the models of macOS, so the first real picture does not have to wait for them.
    public func prepare() async {
        guard let context = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let empty = context.makeImage() else { return }
        if readsBangla { _ = try? Self.read(empty, languages: Self.linesOfAnyScript) }
        _ = try? Self.read(empty, languages: Self.english)
    }

    /// Empty if there is no text.
    public func text(in image: CGImage, keepsLineBreaks: Bool = true) async throws -> String {
        let lines = try banglaLines(in: image) ?? Self.read(image, languages: Self.english)
        return TextLayout.text(of: lines, keepsLineBreaks: keepsLineBreaks)
    }

    /// Nil if there is no Bangla on the picture.
    private func banglaLines(in image: CGImage) throws -> [TextLine]? {
        guard let bangla else { return nil }
        var lines = try Self.read(image, languages: Self.linesOfAnyScript)
        let unsure = lines.indices.filter { !lines[$0].isCertainlyLatin }
        let words = try bangla.read(unsure.map { lines[$0].box }, in: image)
        guard Self.isBangla(words.joined(), of: lines) else { return nil }
        for (index, words) in zip(unsure, words) { lines[index] = lines[index].merged(with: words) }
        return lines
    }

    /// Icons and symbols can look like a single Bangla letter, so one short word is not enough on a full page.
    static func isBangla(_ words: some Sequence<TextWord>, of lines: [TextLine]) -> Bool {
        let sure = words.filter { $0.isBangla && $0.hasBanglaLetter && $0.isSure }
        let total = lines.reduce(0) { $0 + $1.words.count }
        return sure.contains { $0.text.unicodeScalars.count >= 3 } || !sure.isEmpty && sure.count * 10 >= total
    }

    private static let english = ["en-US"]
    /// Hindi is the closest script macOS knows. The letters come out wrong, but every line and word is found.
    private static let linesOfAnyScript = ["hi-IN", "en-US"]

    private static func read(_ image: CGImage, languages: [String]) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        request.usesLanguageCorrection = languages == english
        try VNImageRequestHandler(cgImage: image).perform([request])

        let size = CGSize(width: image.width, height: image.height)
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let string = candidate.string
            let words = string.split(separator: " ").map { word in
                let box = (try? candidate.boundingBox(for: word.startIndex..<word.endIndex))?.boundingBox ?? observation.boundingBox
                return TextWord(text: String(word), span: box.minX * size.width...box.maxX * size.width, confidence: Double(candidate.confidence))
            }
            let box = observation.boundingBox
            return TextLine(words: words, box: CGRect(
                x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height
            ))
        }
    }
}
