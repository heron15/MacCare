// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation

/// A word on a picture. Positions are pixels from the left edge of the picture.
struct TextWord: Equatable {
    var text: String
    var span: ClosedRange<CGFloat>
    /// 0 to 1.
    var confidence: Double

    /// Latin letters only. Can still be Bangla, because short Bangla words are often mistaken for Latin ones.
    var isLatin: Bool { latinLetters >= 2 }
    var isCertainlyLatin: Bool { latinLetters >= 4 }

    /// Zero if there are letters of another script.
    private var latinLetters: Int {
        let letters = text.unicodeScalars.filter(\.properties.isAlphabetic)
        return letters.allSatisfy { $0.value < 0x250 } ? letters.count : 0
    }

    var hasOtherLetters: Bool { text.unicodeScalars.contains { $0.properties.isAlphabetic && $0.value >= 0x250 } }

    /// Bangla letters or digits, and nothing of another script.
    var isBangla: Bool {
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic || $0.properties.numericType != nil }
        return !letters.isEmpty && letters.allSatisfy(Self.isBangla)
    }

    var hasBanglaLetter: Bool { text.unicodeScalars.contains { $0.properties.isAlphabetic && Self.isBangla($0) } }

    private static func isBangla(_ scalar: Unicode.Scalar) -> Bool { (0x0980...0x09FF).contains(scalar.value) }

    /// Measured on test pictures: from here on the Bangla reader is right far more often than wrong.
    var isSure: Bool { confidence >= 0.6 }

    /// How much of this word lies inside `other`, from 0 to 1.
    func overlap(with other: TextWord) -> CGFloat {
        let shared = min(span.upperBound, other.span.upperBound) - max(span.lowerBound, other.span.lowerBound)
        return max(0, shared) / max(1, span.upperBound - span.lowerBound)
    }
}

struct TextLine: Equatable {
    var words: [TextWord]
    /// Pixels, from the top left corner of the picture.
    var box: CGRect

    var text: String { words.map(\.text).joined(separator: " ") }

    /// Nothing in the line can be Bangla.
    var isCertainlyLatin: Bool {
        words.contains(where: \.isCertainlyLatin) && !words.contains(where: \.hasOtherLetters)
            && (words.allSatisfy { $0.confidence >= 0.5 } || words.count(where: \.isCertainlyLatin) * 2 >= words.count)
    }

    /// Joins what macOS and the Bangla reader saw in the same line: Latin words from the first, the rest from the second.
    func merged(with bangla: [TextWord]) -> TextLine {
        let latin = words.filter { word in
            word.isLatin && !bangla.contains { $0.isBangla && $0.isSure && word.overlap(with: $0) > 0.5 }
        }
        let rest = bangla.filter { word in !latin.contains { word.overlap(with: $0) > 0.5 } }
        return TextLine(words: Self.fixingEnd(of: (latin + rest).sorted { $0.span.lowerBound < $1.span.lowerBound }), box: box)
    }

    /// The Bangla full stop "।" is a plain vertical line, so it is often read as something else.
    private static func fixingEnd(of words: [TextWord]) -> [TextWord] {
        var words = words
        for index in words.indices { words[index].text = words[index].text.replacingOccurrences(of: "\u{09F7}", with: "।") }
        if words.count > 1, let last = words.last, ["।", "|", "1", "I", "l", "!"].contains(last.text), words[words.count - 2].hasBanglaLetter {
            words.removeLast()
            words[words.count - 1].text += "।"
        }
        return words
    }
}

/// Turns lines into the text that is copied.
enum TextLayout {
    static func text(of lines: [TextLine], keepsLineBreaks: Bool) -> String {
        var rows: [TextLine] = []
        for line in lines where !line.words.isEmpty {
            // Parts of one row, such as a label and its value, are found separately.
            if let last = rows.last, last.isLeft(of: line) {
                rows[rows.count - 1] = TextLine(words: last.words + line.words, box: last.box.union(line.box))
            } else {
                rows.append(line)
            }
        }
        return rows.map(\.text).joined(separator: keepsLineBreaks ? "\n" : " ")
    }
}

private extension TextLine {
    func isLeft(of other: TextLine) -> Bool {
        let shared = min(box.maxY, other.box.maxY) - max(box.minY, other.box.minY)
        return box.maxX <= other.box.minX && shared > 0.6 * max(box.height, other.box.height)
    }
}
