// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Tables of a spreadsheet file, as they look on the screen.
struct Workbook {
    var sheets: [Sheet] = []
    /// Content that is in the file but not in `sheets`.
    var hasDrawings = false
}

struct Sheet {
    struct Column { var width: Double? = nil; var isHidden = false }
    struct Row { var height: Double? = nil; var isFixed = false; var isHidden = false; var cells: [Int: Cell] = [:] }

    var name = ""
    /// Rows and columns count from 0.
    var rows: [Int: Row] = [:]
    var columns: [Int: Column] = [:]
    var defaultColumnWidth = 48.0
    var defaultRowHeight = 15.0
    var merges: [CellRange] = []
    var printArea: CellRange?
    /// Rows at the top that are repeated on each page.
    var headerRows = 0
    var showsGrid = true
    var isLandscape: Bool?
}

struct Cell {
    var text = ""
    var isNumber = false
    var style = CellStyle()
}

struct CellRange: Equatable {
    var rows: ClosedRange<Int>
    var columns: ClosedRange<Int>

    /// Reads `A1` or `A1:C3`, with or without `$`.
    init?(_ reference: Substring) {
        let ends = reference.split(separator: ":").compactMap(Self.position)
        guard let first = ends.first, let last = ends.last, last.row >= first.row, last.column >= first.column else { return nil }
        rows = first.row...last.row
        columns = first.column...last.column
    }

    static func position(_ reference: Substring) -> (row: Int, column: Int)? {
        var column = 0, row = 0
        for byte in reference.utf8 {
            switch byte {
            case UInt8(ascii: "$"): continue
            case UInt8(ascii: "A")...UInt8(ascii: "Z") where row == 0: column = column * 26 + Int(byte) - 64
            case UInt8(ascii: "0")...UInt8(ascii: "9") where column > 0: row = row * 10 + Int(byte) - 48
            default: return nil
            }
            // The largest sheet Excel allows.
            guard column <= 16_384, row <= 1_048_576 else { return nil }
        }
        return row > 0 && column > 0 ? (row - 1, column - 1) : nil
    }
}

struct SheetColor: Hashable {
    var red, green, blue: Double

    static let black = SheetColor(red: 0, green: 0, blue: 0)

    init(red: Double, green: Double, blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

    /// Reads `RRGGBB` or `AARRGGBB`.
    init?(hex: String) {
        guard hex.count >= 6, let value = UInt32(hex.suffix(6), radix: 16) else { return nil }
        self.init(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    /// Lighter for positive values, darker for negative ones.
    func tinted(_ tint: Double) -> SheetColor {
        func change(_ value: Double) -> Double { tint < 0 ? value * (1 + max(tint, -1)) : value + (1 - value) * min(tint, 1) }
        return SheetColor(red: change(red), green: change(green), blue: change(blue))
    }
}

struct CellStyle: Hashable {
    enum Horizontal { case general, left, center, right }
    enum Vertical { case top, center, bottom }
    struct Border: Hashable { var width: Double; var color: SheetColor }
    struct Font: Hashable {
        var name: String?
        var size = 11.0
        var isBold = false, isItalic = false, isUnderlined = false, isStruck = false
        var color: SheetColor?
    }

    var font = Font()
    var fill: SheetColor?
    var top, bottom, left, right: Border?
    var horizontal = Horizontal.general
    var vertical = Vertical.bottom
    var wraps = false
    var indent = 0
    var format = NumberFormat.general

    var hasBorder: Bool { top != nil || bottom != nil || left != nil || right != nil }
}
