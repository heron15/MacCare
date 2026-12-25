// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import CoreText
import Foundation

/// Draws the sheets of a workbook on pages.
struct SheetRenderer {
    let options: SpreadsheetOptions

    private static let margin = 34.0
    /// Below this size nobody can read the text, so the columns go on several pages instead.
    private static let minimumScale = 0.4
    private static let maximumPages = 5000
    private static let gridColor = CGColor(gray: 0.82, alpha: 1)

    private let text = CellText()

    init(options: SpreadsheetOptions) { self.options = options }

    /// Writes the PDF to `file` page by page, so long tables don't fill the memory. Returns the number of pages.
    func render(_ sheets: [Sheet], to file: URL) throws -> Int {
        guard let context = CGContext(file as CFURL, mediaBox: nil, nil) else { throw TextToolError("The PDF could not be created.") }
        defer { context.closePDF() }
        var pageCount = 0
        for sheet in sheets {
            guard let layout = SheetLayout(sheet, text: text) else { continue }
            pageCount += try draw(sheet, layout: layout, in: context, pagesBefore: pageCount)
        }
        guard pageCount > 0 else { throw TextToolError("There is nothing in this file to show.") }
        return pageCount
    }

    private func draw(_ sheet: Sheet, layout: SheetLayout, in context: CGContext, pagesBefore: Int) throws -> Int {
        let width = layout.width(of: layout.columns)
        guard width > 0 else { return 0 }
        let upright = options.paper.size
        let isLandscape = switch options.orientation {
        case .automatic: sheet.isLandscape == true || width > upright.width - 2 * Self.margin
        case .portrait: false
        case .landscape: true
        }
        let page = isLandscape ? CGSize(width: upright.height, height: upright.width) : upright
        let area = CGRect(origin: .zero, size: page).insetBy(dx: Self.margin, dy: Self.margin)
        let scale = max(min(1, area.width / width), Self.minimumScale)
        let height = area.height / scale

        // Rows that stay in place while scrolling are repeated on each page, unless they fill most of it.
        let headerEnd = min(max(sheet.headerRows, layout.rows.lowerBound), layout.rows.upperBound)
        let header = layout.rows.lowerBound..<headerEnd
        let headerHeight = layout.height(of: header) < height / 3 ? layout.height(of: header) : 0

        let columnParts = layout.columnParts(limit: area.width / scale)
        let rowParts = layout.rowParts(first: height, others: height - headerHeight)
        guard pagesBefore + rowParts.count * columnParts.count <= Self.maximumPages else {
            throw TextToolError("This table would fill more than \(Self.maximumPages) pages.")
        }
        for columns in columnParts {
            for rows in rowParts {
                try Task.checkCancellation()
                autoreleasepool {
                    var box = CGRect(origin: .zero, size: page)
                    context.beginPage(mediaBox: &box)
                    // From here on y grows downwards, like the rows.
                    context.translateBy(x: area.minX, y: page.height - area.minY)
                    context.scaleBy(x: scale, y: -scale)
                    if rows.lowerBound >= headerEnd, headerHeight > 0 {
                        SheetRegion(sheet: sheet, layout: layout, rows: header, columns: columns, text: text, showsGrid: options.showsGrid).draw(in: context, gridColor: Self.gridColor)
                        context.translateBy(x: 0, y: headerHeight)
                    }
                    SheetRegion(sheet: sheet, layout: layout, rows: rows, columns: columns, text: text, showsGrid: options.showsGrid).draw(in: context, gridColor: Self.gridColor)
                    context.endPage()
                }
            }
        }
        return rowParts.count * columnParts.count
    }
}

/// The part of a sheet that is on one page. Starts at the origin of the context.
private struct SheetRegion {
    let sheet: Sheet
    let layout: SheetLayout
    let rows: Range<Int>
    let columns: Range<Int>
    let text: CellText
    let showsGrid: Bool

    private struct Position: Hashable { let row, column: Int }

    func draw(in context: CGContext, gridColor: CGColor) {
        let bounds = rect(rows, columns)
        guard bounds.width > 0, bounds.height > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        // Half of the outer lines lies outside.
        context.clip(to: bounds.insetBy(dx: -1, dy: -1))

        if showsGrid, sheet.showsGrid { drawGrid(in: context, bounds: bounds, color: gridColor) }

        let merges = sheet.merges.filter { $0.rows.overlaps(rows) && $0.columns.overlaps(columns) }.compactMap(clamped)
        var covered: [Position: CellRange] = [:]
        for merge in merges {
            for row in merge.rows.clamped(to: closed(rows)) { for column in merge.columns.clamped(to: closed(columns)) { covered[Position(row: row, column: column)] = merge } }
        }

        // Backgrounds first, because text can reach into the next cells.
        for merge in merges { fill(rect(merge), with: cell(merge.rows.lowerBound, merge.columns.lowerBound)?.style.fill?.cgColor ?? .white, in: context, inset: 0.3) }
        forEachCell { row, column, cell in
            if let color = cell.style.fill, covered[Position(row: row, column: column)] == nil { fill(rect(row, column), with: color.cgColor, in: context, inset: 0) }
        }
        for merge in merges {
            if let cell = cell(merge.rows.lowerBound, merge.columns.lowerBound), !cell.text.isEmpty { drawText(cell, in: rect(merge), room: rect(merge), context: context) }
        }
        forEachCell { row, column, cell in
            guard !cell.text.isEmpty, covered[Position(row: row, column: column)] == nil else { return }
            let own = rect(row, column)
            guard own.width > 0, own.height > 0 else { return }
            drawText(cell, in: own, room: room(for: cell, row: row, column: column) { covered[Position(row: row, column: $0)] == nil }, context: context)
        }
        forEachCell { row, column, cell in
            if cell.style.hasBorder { drawBorders(cell.style, row: row, column: column, merge: covered[Position(row: row, column: column)], in: context) }
        }
    }

    // MARK: - Geometry

    private func closed(_ range: Range<Int>) -> ClosedRange<Int> { range.lowerBound...range.upperBound - 1 }

    /// The part of a merged area that is inside the printed cells.
    private func clamped(_ merge: CellRange) -> CellRange? {
        guard merge.rows.overlaps(layout.rows), merge.columns.overlaps(layout.columns) else { return nil }
        var merge = merge
        merge.rows = merge.rows.clamped(to: closed(layout.rows))
        merge.columns = merge.columns.clamped(to: closed(layout.columns))
        return merge
    }

    private func rect(_ rows: Range<Int>, _ columns: Range<Int>) -> CGRect {
        CGRect(
            x: layout.columnOffsets[columns.lowerBound - layout.columns.lowerBound] - layout.columnOffsets[self.columns.lowerBound - layout.columns.lowerBound],
            y: layout.rowOffsets[rows.lowerBound - layout.rows.lowerBound] - layout.rowOffsets[self.rows.lowerBound - layout.rows.lowerBound],
            width: layout.width(of: columns), height: layout.height(of: rows)
        )
    }

    private func rect(_ row: Int, _ column: Int) -> CGRect { rect(row..<row + 1, column..<column + 1) }
    private func rect(_ merge: CellRange) -> CGRect { rect(Range(merge.rows), Range(merge.columns)) }
    private func cell(_ row: Int, _ column: Int) -> Cell? { sheet.rows[row]?.cells[column] }

    private func forEachCell(_ body: (Int, Int, Cell) -> Void) {
        for row in rows {
            guard let entry = sheet.rows[row], !entry.isHidden else { continue }
            for (column, cell) in entry.cells where columns.contains(column) { body(row, column, cell) }
        }
    }

    /// Long text goes on over empty cells next to it.
    private func room(for cell: Cell, row: Int, column: Int, isFree: (Int) -> Bool) -> CGRect {
        guard !cell.isNumber, !cell.style.wraps else { return rect(row, column) }
        func isEmpty(_ column: Int) -> Bool { columns.contains(column) && isFree(column) && self.cell(row, column)?.text.isEmpty != false }
        var first = column, last = column
        if cell.style.horizontal != .right { while isEmpty(last + 1) { last += 1 } }
        if cell.style.horizontal == .right || cell.style.horizontal == .center { while isEmpty(first - 1) { first -= 1 } }
        return rect(row..<row + 1, first..<last + 1)
    }

    // MARK: - Drawing

    private func fill(_ rect: CGRect, with color: CGColor, in context: CGContext, inset: Double) {
        context.setFillColor(color)
        context.fill(rect.insetBy(dx: inset, dy: inset))
    }

    private func drawGrid(in context: CGContext, bounds: CGRect, color: CGColor) {
        context.setStrokeColor(color)
        context.setLineWidth(0.4)
        for column in columns.lowerBound...columns.upperBound {
            let x = layout.columnOffsets[column - layout.columns.lowerBound] - layout.columnOffsets[columns.lowerBound - layout.columns.lowerBound]
            context.move(to: CGPoint(x: x, y: 0))
            context.addLine(to: CGPoint(x: x, y: bounds.maxY))
        }
        for row in rows.lowerBound...rows.upperBound {
            let y = layout.rowOffsets[row - layout.rows.lowerBound] - layout.rowOffsets[rows.lowerBound - layout.rows.lowerBound]
            context.move(to: CGPoint(x: 0, y: y))
            context.addLine(to: CGPoint(x: bounds.maxX, y: y))
        }
        context.strokePath()
    }

    private func drawText(_ cell: Cell, in rect: CGRect, room: CGRect, context: CGContext) {
        let style = cell.style
        let padding = CellText.padding, indent = Double(style.indent) * 7
        let block = text.block(cell.text, font: style.font, wraps: style.wraps, width: rect.width - 2 * padding - indent)
        let horizontal = style.horizontal == .general ? (cell.isNumber ? .right : .left) : style.horizontal

        let top = switch style.vertical {
        case .top: rect.minY + 1
        case .center: rect.midY - block.height / 2
        case .bottom: rect.maxY - block.height - 1
        }
        context.saveGState()
        defer { context.restoreGState() }
        // Letters such as Bangla vowel signs can reach a little above or below a tight row.
        context.clip(to: room.insetBy(dx: 0.3, dy: -2))
        if showsGrid, sheet.showsGrid, room.width > rect.width, style.fill == nil, block.width > rect.width - 2 * padding {
            // The grid would run through text that goes on over the next cells.
            let start = switch horizontal { case .right: rect.maxX - block.width - 2 * padding; case .center: rect.midX - block.width / 2 - padding; default: rect.minX }
            fill(CGRect(x: start, y: rect.minY, width: block.width + 2 * padding, height: rect.height).intersection(room), with: .white, in: context, inset: 0.3)
        }
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for (index, line) in block.lines.enumerated() {
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            let x = switch horizontal {
            case .right: rect.maxX - padding - indent - width
            case .center: rect.midX - width / 2
            default: rect.minX + padding + indent
            }
            // Text that is too tall keeps its first lines.
            let baseline = max(top, min(rect.minY + 1, rect.maxY - block.lineHeight)) + block.ascent + Double(index) * block.lineHeight
            context.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line, context)
            if style.font.isStruck {
                context.setFillColor((style.font.color ?? .black).cgColor)
                context.fill(CGRect(x: x, y: baseline - style.font.size * 0.3, width: width, height: max(0.5, style.font.size / 16)))
            }
        }
    }

    private func drawBorders(_ style: CellStyle, row: Int, column: Int, merge: CellRange?, in context: CGContext) {
        let rect = rect(row, column)
        guard rect.width > 0, rect.height > 0 else { return }
        func line(_ border: CellStyle.Border?, isOuter: Bool, from start: CGPoint, to end: CGPoint) {
            // Lines inside a merged area are not visible.
            guard let border, merge == nil || isOuter else { return }
            context.setStrokeColor(border.color.cgColor)
            context.setLineWidth(border.width)
            context.strokeLineSegments(between: [start, end])
        }
        let corners = (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY))
        context.setLineCap(.square)
        line(style.top, isOuter: merge?.rows.lowerBound == row, from: corners.0, to: corners.1)
        line(style.bottom, isOuter: merge?.rows.upperBound == row, from: corners.2, to: corners.3)
        line(style.left, isOuter: merge?.columns.lowerBound == column, from: corners.0, to: corners.2)
        line(style.right, isOuter: merge?.columns.upperBound == column, from: corners.1, to: corners.3)
    }
}
