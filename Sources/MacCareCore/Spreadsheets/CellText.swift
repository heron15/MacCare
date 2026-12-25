// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import CoreText

/// Measures and draws the text of cells. Used by one thread only, because it keeps fonts.
final class CellText {
    /// Space between the text and the sides of its cell.
    static let padding = 2.5

    struct Block {
        let lines: [CTLine]
        let width: Double
        let lineHeight: Double
        let ascent: Double
        var height: Double { lineHeight * Double(lines.count) }
    }

    private var fonts: [CellStyle.Font: [NSAttributedString.Key: Any]] = [:]

    /// Breaks lines at `width` when `wraps` is set, and otherwise keeps everything on one line.
    func block(_ text: String, font: CellStyle.Font, wraps: Bool, width: Double) -> Block {
        let attributes = attributes(for: font)
        var lines: [CTLine] = []
        if wraps {
            for paragraph in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                let string = NSAttributedString(string: paragraph.isEmpty ? " " : String(paragraph), attributes: attributes)
                let typesetter = CTTypesetterCreateWithAttributedString(string)
                var start = 0
                while start < string.length {
                    let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, max(width, 1)))
                    lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count)))
                    start += count
                }
            }
        } else {
            let line = String(text.map { $0.isNewline ? " " : $0 })
            lines = [CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes))]
        }

        // Scripts such as Bangla come from another font that can be taller.
        var ascent = 0.0, descent = 0.0, widest = 0.0
        for line in lines {
            var lineAscent: CGFloat = 0, lineDescent: CGFloat = 0
            widest = max(widest, CTLineGetTypographicBounds(line, &lineAscent, &lineDescent, nil) - CTLineGetTrailingWhitespaceWidth(line))
            ascent = max(ascent, lineAscent)
            descent = max(descent, lineDescent)
        }
        return Block(lines: lines, width: widest, lineHeight: (ascent + descent) * 1.08, ascent: ascent)
    }

    private func attributes(for font: CellStyle.Font) -> [NSAttributedString.Key: Any] {
        if let known = fonts[font] { return known }
        var traits: NSFontDescriptor.SymbolicTraits = []
        if font.isBold { traits.insert(.bold) }
        if font.isItalic { traits.insert(.italic) }
        // Calibri and other Office fonts are often missing. Arial is on every Mac and about as wide.
        let base = font.name.flatMap { NSFont(name: $0, size: font.size) } ?? NSFont(name: "Arial", size: font.size) ?? .systemFont(ofSize: font.size)
        let styled = NSFont(descriptor: base.fontDescriptor.withSymbolicTraits(traits), size: font.size) ?? base
        var attributes: [NSAttributedString.Key: Any] = [
            .font: styled, NSAttributedString.Key(kCTForegroundColorAttributeName as String): (font.color ?? .black).cgColor,
        ]
        if font.isUnderlined { attributes[NSAttributedString.Key(kCTUnderlineStyleAttributeName as String)] = CTUnderlineStyle.single.rawValue }
        fonts[font] = attributes
        return attributes
    }
}

extension SheetColor {
    var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}
