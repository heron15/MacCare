// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Reads Excel workbooks (`.xlsx` and `.xlsm`). Uses the values Excel saved and runs no formulas or macros.
struct XLSXReader {
    private let archive: ZipArchive
    private var strings: [String] = []
    private var styles: [CellStyle] = []
    private var uses1904 = false

    static func read(_ data: Data) throws -> Workbook {
        // Old `.xls` files and files with a password share this start.
        if data.starts(with: [0xD0, 0xCF, 0x11, 0xE0]) {
            let isProtected = data.range(of: Data("EncryptedPackage".utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] })) != nil
            throw TextToolError(isProtected ? "This file has a password. Save it in Excel without one first." : "Old .xls files are not supported. Save it as .xlsx first.")
        }
        guard data.starts(with: [0x50, 0x4B]) else { throw TextToolError("This is not an Excel file, or it is damaged.") }
        var reader = XLSXReader(archive: try ZipArchive(data))
        return try reader.workbook()
    }

    private init(archive: ZipArchive) { self.archive = archive }

    // MARK: - Workbook

    private mutating func workbook() throws -> Workbook {
        guard let main = try archive.file("xl/workbook.xml") else { throw TextToolError("This is not an Excel file, or it is damaged.") }
        var paths: [String: String] = [:]
        if let relations = try archive.file("xl/_rels/workbook.xml.rels") {
            try XMLEvents.read(relations, onStart: { name, attributes in
                guard name == "Relationship", let id = attributes["Id"], let target = attributes["Target"] else { return }
                paths[id] = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
            })
        }

        var entries: [(name: String, path: String?)] = []
        var visible: [Int] = []
        var names: [(name: String, sheet: Int, value: String)] = []
        var current: (name: String, sheet: Int)?
        var is1904 = false
        try XMLEvents.read(main, onStart: { name, attributes in
            switch name {
            case "sheet":
                if attributes["state"] == nil || attributes["state"] == "visible" { visible.append(entries.count) }
                let id = attributes.first { $0.key.hasSuffix(":id") }?.value
                entries.append((attributes["name"] ?? "", id.flatMap { paths[$0] }))
            case "workbookPr": is1904 = attributes.flag("date1904")
            case "definedName": current = attributes["name"].flatMap { name in attributes["localSheetId"].flatMap(Int.init).map { (name, $0) } }
            default: break
            }
        }, onEnd: { name, text in
            if name == "definedName", let entry = current { names.append((entry.name, entry.sheet, text)) }
        })
        uses1904 = is1904
        try readStrings()
        styles = try StyleReader.read(archive)

        var workbook = Workbook()
        workbook.hasDrawings = archive.names.contains { $0.hasPrefix("xl/charts/") || $0.hasPrefix("xl/media/") }
        for index in visible {
            // Chart sheets have no cells.
            guard let path = entries[index].path, path.contains("worksheets/"), let data = try archive.file(path) else { continue }
            var sheet = try sheet(from: data)
            sheet.name = entries[index].name
            for entry in names where entry.sheet == index {
                let references = Self.references(in: entry.value)
                if entry.name == "_xlnm.Print_Area", references.count == 1 { sheet.printArea = CellRange(references[0]) }
                if entry.name == "_xlnm.Print_Titles" {
                    for reference in references {
                        let rows = reference.replacing("$", with: "").split(separator: ":").compactMap { Int($0) }
                        if rows.count == 2, rows[0] == 1, rows[1] >= 1 { sheet.headerRows = rows[1] }
                    }
                }
            }
            workbook.sheets.append(sheet)
        }
        return workbook
    }

    /// The parts after the sheet names in `'My Sheet'!$A$1:$B$2,'My Sheet'!$1:$1`.
    private static func references(in text: String) -> [Substring] {
        text.split(separator: ",").compactMap { part in part.lastIndex(of: "!").map { part[part.index(after: $0)...] } }
    }

    private mutating func readStrings() throws {
        guard let data = try archive.file("xl/sharedStrings.xml") else { return }
        var result: [String] = [], current = "", phonetic = false
        try XMLEvents.read(data, onStart: { name, _ in
            if name == "si" { current = "" }
            if name == "rPh" { phonetic = true }
        }, onEnd: { name, text in
            switch name {
            case "t" where !phonetic: current += text
            case "rPh": phonetic = false
            case "si": result.append(current)
            default: break
            }
        })
        strings = result
    }

    // MARK: - Sheets

    private func sheet(from data: Data) throws -> Sheet {
        var sheet = Sheet()
        var row = -1, column = -1
        var type = "", style = CellStyle(), value: String?, inline = "", isPhonetic = false

        try XMLEvents.read(data, onStart: { name, attributes in
            switch name {
            case "row":
                row = attributes.number("r").map { Int($0) - 1 } ?? row + 1
                column = -1
                sheet.rows[row] = Sheet.Row(height: attributes.number("ht"), isFixed: attributes.flag("customHeight"), isHidden: attributes.flag("hidden"))
            case "c":
                column = attributes["r"].flatMap { CellRange.position(Substring($0)) }?.column ?? column + 1
                type = attributes["t"] ?? "n"
                let index = attributes["s"].flatMap(Int.init) ?? 0
                style = styles.indices.contains(index) ? styles[index] : CellStyle()
                value = nil
                inline = ""
            case "rPh": isPhonetic = true
            case "col":
                guard let first = attributes.number("min"), let last = attributes.number("max"), last >= first, first >= 1 else { return }
                // One entry often covers all 16384 columns.
                for index in Int(first) - 1..<min(Int(last), Int(first) + 1000) {
                    sheet.columns[index] = Sheet.Column(width: attributes.number("width").map(Self.points), isHidden: attributes.flag("hidden"))
                }
            case "sheetFormatPr":
                if let width = attributes.number("defaultColWidth") { sheet.defaultColumnWidth = Self.points(width) }
                if let height = attributes.number("defaultRowHeight") { sheet.defaultRowHeight = height }
            case "sheetView": sheet.showsGrid = attributes["showGridLines"].map { $0 == "1" || $0 == "true" } ?? true
            case "pane":
                if attributes["state"]?.hasPrefix("frozen") == true, let rows = attributes.number("ySplit") { sheet.headerRows = Int(min(max(rows, 0), 1000)) }
            case "mergeCell": if let range = attributes["ref"].flatMap({ CellRange(Substring($0)) }) { sheet.merges.append(range) }
            case "pageSetup": sheet.isLandscape = attributes["orientation"].flatMap { $0 == "landscape" ? true : $0 == "portrait" ? false : nil }
            default: break
            }
        }, onEnd: { name, text in
            switch name {
            case "v": value = text
            case "t" where !isPhonetic: inline += text
            case "rPh": isPhonetic = false
            case "c":
                guard row >= 0, column >= 0 else { return }
                let cell = cell(type: type, value: value ?? inline, style: style)
                if !cell.text.isEmpty || style.fill != nil || style.hasBorder { sheet.rows[row]?.cells[column] = cell }
            default: break
            }
        })
        return sheet
    }

    private func cell(type: String, value: String, style: CellStyle) -> Cell {
        var cell = Cell(style: style)
        switch type {
        case "s": cell.text = style.format.text(Int(value).flatMap { strings.indices.contains($0) ? strings[$0] : nil } ?? "")
        case "str", "inlineStr": cell.text = style.format.text(value)
        case "b":
            cell.text = value == "1" ? "TRUE" : "FALSE"
            if style.horizontal == .general { cell.style.horizontal = .center }
        case "n":
            guard let number = Double(value) else { return cell }
            cell.text = style.format.text(number, uses1904: uses1904)
            cell.isNumber = true
        default: cell.text = value
        }
        return cell
    }

    /// Column widths are counted in digits of the default font, which are 7 pixels wide.
    private static func points(_ characters: Double) -> Double { (min(max(characters, 0), 255) * 7).rounded() * 0.75 }
}

extension [String: String] {
    func number(_ key: String) -> Double? { self[key].flatMap(Double.init).flatMap { $0.isFinite && abs($0) < 1e9 ? $0 : nil } }
    func flag(_ key: String) -> Bool { self[key] == "1" || self[key] == "true" }
}
