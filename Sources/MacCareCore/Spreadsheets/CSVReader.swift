// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Reads tables saved as text, with commas, semicolons or tabs between the cells.
enum CSVReader {
    static func read(_ data: Data) throws -> Workbook {
        let text = try decode(data)
        let separator = separator(of: text)
        var sheet = Sheet()
        func isNumber(_ text: String) -> Bool { text.wholeMatch(of: /[-+]?[0-9][0-9,]*(\.[0-9]+)?%?/) != nil }
        for (row, values) in rows(text, separator: separator).enumerated() {
            var cells: [Int: Cell] = [:]
            for (column, value) in values.enumerated() where !value.isEmpty {
                var style = CellStyle()
                style.wraps = true
                style.vertical = .top
                cells[column] = Cell(text: value, isNumber: isNumber(value), style: style)
            }
            sheet.rows[row] = Sheet.Row(cells: cells)
        }
        // There are no widths in the file, so each column fits its text, up to a limit.
        for (column, width) in SheetLayout.textWidths(of: sheet) { sheet.columns[column] = Sheet.Column(width: min(width, SheetLayout.maximumTextWidth)) }
        return Workbook(sheets: [sheet])
    }

    private static func decode(_ data: Data) throws -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]), let text = String(data: data, encoding: .utf16) { return text }
        guard !data.prefix(4096).contains(0) else { throw TextToolError("This is not a text table.") }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? String(decoding: data, as: UTF8.self)
        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    private static func separator(of text: String) -> Character {
        let line = text.prefix { !$0.isNewline }
        return [",", ";", "\t", "|"].max { a, b in line.count { $0 == a } < line.count { $0 == b } } ?? ","
    }

    static func rows(_ text: String, separator: Character) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], cell = ""
        var isQuoted = false, wasQuote = false
        for character in text {
            if isQuoted {
                if character == "\"" { isQuoted = false; wasQuote = true } else { cell.append(character) }
                continue
            }
            if character == "\"" {
                // Two quotes inside a quoted cell stand for one.
                if wasQuote { cell.append("\""); isQuoted = true } else if cell.isEmpty { isQuoted = true } else { cell.append(character) }
            } else if character == separator {
                row.append(cell)
                cell = ""
            } else if character.isNewline {
                rows.append(row + [cell])
                (row, cell) = ([], "")
            } else {
                cell.append(character)
            }
            wasQuote = false
        }
        if !row.isEmpty || !cell.isEmpty { rows.append(row + [cell]) }
        return rows
    }
}
