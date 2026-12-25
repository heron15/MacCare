// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Widths and heights of a sheet, in points.
struct SheetLayout {
    let rows: Range<Int>
    let columns: Range<Int>
    /// Distance of each row and column from the start, with one more entry for the end.
    let rowOffsets: [Double]
    let columnOffsets: [Double]

    private static let maximumRowHeight = 409.0
    static let maximumTextWidth = 220.0
    /// Empty cells with a border below the last text belong to a form. Far below they are only leftovers.
    private static let formRows = 60
    private static let formColumns = 10

    /// Nil when the sheet is empty.
    init?(_ sheet: Sheet, text: CellText) {
        guard let area = Self.area(of: sheet) else { return nil }
        let (rows, columns) = area
        let merged = Set(sheet.merges.map { [$0.rows.lowerBound, $0.columns.lowerBound] })
        func isMerged(_ row: Int, _ column: Int) -> Bool { merged.contains([row, column]) }

        var widths = columns.map { sheet.columns[$0]?.isHidden == true ? 0 : sheet.columns[$0]?.width ?? sheet.defaultColumnWidth }
        for row in rows {
            let cells = sheet.rows[row]?.cells ?? [:]
            for (column, cell) in cells where columns.contains(column) && !isMerged(row, column) {
                // A number that is cut off would look like another number, so its column always grows. Text makes only
                // columns without a width wider, as in files written by programs, and only when it cannot go on to the right.
                let isCutOff = sheet.columns[column]?.width == nil && !cell.style.wraps && cells[column + 1]?.text.isEmpty == false
                guard cell.isNumber || isCutOff else { continue }
                let index = column - columns.lowerBound
                // Most cells clearly fit, and measuring is slow.
                guard widths[index] > 0, Double(cell.text.count) * cell.style.font.size * 0.75 > widths[index] - 2 * CellText.padding else { continue }
                let width = text.block(cell.text, font: cell.style.font, wraps: false, width: 0).width + 2 * CellText.padding + 1
                widths[index] = max(widths[index], cell.isNumber ? width : min(width, Self.maximumTextWidth))
            }
        }

        let heights = rows.map { row -> Double in
            guard let entry = sheet.rows[row] else { return sheet.defaultRowHeight }
            if entry.isHidden { return 0 }
            if entry.isFixed, let height = entry.height { return height }
            return entry.cells.reduce(entry.height ?? sheet.defaultRowHeight) { height, item in
                let (column, cell) = item
                guard !cell.text.isEmpty, columns.contains(column), !isMerged(row, column), widths[column - columns.lowerBound] > 0 else { return height }
                guard cell.style.wraps else { return max(height, cell.style.font.size * 1.3) }
                let width = widths[column - columns.lowerBound] - 2 * CellText.padding
                return max(height, min(text.block(cell.text, font: cell.style.font, wraps: true, width: width).height + 3, Self.maximumRowHeight))
            }
        }
        self.rows = rows
        self.columns = columns
        columnOffsets = Self.offsets(widths)
        rowOffsets = Self.offsets(heights)
    }

    /// Width of the longest text in each column.
    static func textWidths(of sheet: Sheet) -> [Int: Double] {
        let text = CellText()
        return sheet.rows.values.reduce(into: [:]) { widths, row in
            for (column, cell) in row.cells {
                widths[column] = max(widths[column] ?? 0, text.block(cell.text, font: cell.style.font, wraps: false, width: 0).width + 2 * CellText.padding + 1)
            }
        }
    }

    func width(of columns: Range<Int>) -> Double { columnOffsets[columns.upperBound - self.columns.lowerBound] - columnOffsets[columns.lowerBound - self.columns.lowerBound] }
    func height(of rows: Range<Int>) -> Double { rowOffsets[rows.upperBound - self.rows.lowerBound] - rowOffsets[rows.lowerBound - self.rows.lowerBound] }

    /// Splits into parts that are no larger than the limit. `first` is the limit for the first part.
    func rowParts(first: Double, others: Double) -> [Range<Int>] { Self.parts(of: rows, offsets: rowOffsets, first: first, others: others) }
    func columnParts(limit: Double) -> [Range<Int>] { Self.parts(of: columns, offsets: columnOffsets, first: limit, others: limit) }

    private static func parts(of range: Range<Int>, offsets: [Double], first: Double, others: Double) -> [Range<Int>] {
        var parts: [Range<Int>] = [], start = range.lowerBound
        for index in range where index > start {
            let limit = parts.isEmpty ? first : others
            if offsets[index + 1 - range.lowerBound] - offsets[start - range.lowerBound] > limit + 0.01 {
                parts.append(start..<index)
                start = index
            }
        }
        return parts + [start..<range.upperBound]
    }

    private static func offsets(_ sizes: [Double]) -> [Double] {
        sizes.reduce(into: [0]) { $0.append($0[$0.count - 1] + $1) }
    }

    private static func area(of sheet: Sheet) -> (rows: Range<Int>, columns: Range<Int>)? {
        var lastRow = -1, lastColumn = -1
        for (row, entry) in sheet.rows { for (column, cell) in entry.cells where !cell.text.isEmpty { lastRow = max(lastRow, row); lastColumn = max(lastColumn, column) } }
        guard lastRow >= 0 else { return nil }
        if let area = sheet.printArea {
            let rowEnd = min(area.rows.upperBound, lastRow + formRows) + 1, columnEnd = min(area.columns.upperBound, lastColumn + formColumns) + 1
            if rowEnd > area.rows.lowerBound, columnEnd > area.columns.lowerBound { return (area.rows.lowerBound..<rowEnd, area.columns.lowerBound..<columnEnd) }
        }
        let (textRow, textColumn) = (lastRow, lastColumn)
        for (row, entry) in sheet.rows where row <= textRow + formRows {
            for (column, cell) in entry.cells where column <= textColumn + formColumns && cell.style.hasBorder { lastRow = max(lastRow, row); lastColumn = max(lastColumn, column) }
        }
        return (0..<lastRow + 1, 0..<lastColumn + 1)
    }
}
