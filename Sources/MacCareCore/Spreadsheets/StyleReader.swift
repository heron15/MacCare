// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Reads the look of the cells from `styles.xml` and the theme.
struct StyleReader {
    private var theme: [SheetColor] = []
    private var fonts: [CellStyle.Font] = []
    private var fills: [SheetColor?] = []
    private var borders: [CellStyle] = []
    private var formats: [Int: String] = NumberFormat.builtIn
    private var styles: [CellStyle] = []

    static func read(_ archive: ZipArchive) throws -> [CellStyle] {
        guard let data = try archive.file("xl/styles.xml") else { return [] }
        var reader = StyleReader()
        if let name = archive.names.filter({ $0.hasPrefix("xl/theme/theme") }).min(), let theme = try archive.file(name) { try reader.readTheme(theme) }
        try reader.readStyles(data)
        return reader.styles
    }

    private mutating func readTheme(_ data: Data) throws {
        var colors: [SheetColor] = [], isInside = false
        try XMLEvents.read(data, onStart: { name, attributes in
            if name == "clrScheme" { isInside = true }
            guard isInside, name == "srgbClr" || name == "sysClr" else { return }
            colors.append((attributes["lastClr"] ?? attributes["val"]).flatMap(SheetColor.init(hex:)) ?? .black)
        }, onEnd: { name, _ in if name == "clrScheme" { isInside = false } })
        // The file lists dark before light, the numbers in cells mean light before dark.
        if colors.count >= 4 {
            colors.swapAt(0, 1)
            colors.swapAt(2, 3)
        }
        theme = colors
    }

    private mutating func readStyles(_ data: Data) throws {
        var reader = self
        /// The list the parser is in, such as `fonts` or `cellXfs`.
        var list = "", side = ""
        try XMLEvents.read(data, onStart: { name, attributes in
            switch (list, name) {
            case (_, "fonts"), (_, "fills"), (_, "borders"), (_, "cellXfs"), (_, "cellStyleXfs"), (_, "dxfs"): list = name
            case (_, "numFmt"):
                if list != "dxfs", let id = attributes["numFmtId"].flatMap(Int.init), let code = attributes["formatCode"] { reader.formats[id] = code }
            case ("fonts", "font"): reader.fonts.append(CellStyle.Font())
            case ("fonts", _): reader.readFont(name, attributes)
            case ("fills", "fill"): reader.fills.append(nil)
            case ("fills", "patternFill"): side = attributes["patternType"] ?? "none"
            case ("fills", "fgColor"): if side == "solid", !reader.fills.isEmpty { reader.fills[reader.fills.count - 1] = reader.color(attributes) }
            case ("borders", "border"): reader.borders.append(CellStyle())
            case ("borders", "left"), ("borders", "right"), ("borders", "top"), ("borders", "bottom"):
                side = name
                reader.setBorder(side, Self.width(attributes["style"]).map { CellStyle.Border(width: $0, color: .black) })
            case ("borders", "color"): if let color = reader.color(attributes) { reader.setBorderColor(side, color) }
            case ("borders", "diagonal"): side = ""
            case ("cellXfs", "xf"): reader.addStyle(attributes)
            case ("cellXfs", "alignment"): reader.readAlignment(attributes)
            default: break
            }
        }, onEnd: { name, _ in if name == list { list = "" } })
        self = reader
    }

    private mutating func readFont(_ name: String, _ attributes: [String: String]) {
        guard !fonts.isEmpty else { return }
        let last = fonts.count - 1
        let isOn = attributes["val"].map { $0 != "0" && $0 != "false" && $0 != "none" } ?? true
        switch name {
        case "b": fonts[last].isBold = isOn
        case "i": fonts[last].isItalic = isOn
        case "u": fonts[last].isUnderlined = isOn
        case "strike": fonts[last].isStruck = isOn
        case "sz": fonts[last].size = min(max(attributes.number("val") ?? 11, 1), 400)
        case "name": fonts[last].name = attributes["val"]
        case "color": fonts[last].color = color(attributes)
        default: break
        }
    }

    private mutating func setBorder(_ side: String, _ border: CellStyle.Border?) {
        guard !borders.isEmpty else { return }
        let last = borders.count - 1
        switch side {
        case "left": borders[last].left = border
        case "right": borders[last].right = border
        case "top": borders[last].top = border
        case "bottom": borders[last].bottom = border
        default: break
        }
    }

    private mutating func setBorderColor(_ side: String, _ color: SheetColor) {
        guard let last = borders.last else { return }
        let border = switch side { case "left": last.left; case "right": last.right; case "top": last.top; case "bottom": last.bottom; default: nil as CellStyle.Border? }
        if let border { setBorder(side, CellStyle.Border(width: border.width, color: color)) }
    }

    private static func width(_ style: String?) -> Double? {
        switch style {
        case nil, "none": nil
        case "hair": 0.25
        case "medium", "mediumDashed", "mediumDashDot", "mediumDashDotDot", "slantDashDot": 1.25
        case "thick", "double": 2
        default: 0.6
        }
    }

    private mutating func addStyle(_ attributes: [String: String]) {
        func index(_ key: String) -> Int { attributes[key].flatMap(Int.init) ?? 0 }
        let border = index("borderId")
        var style = borders.indices.contains(border) ? borders[border] : CellStyle()
        if fonts.indices.contains(index("fontId")) { style.font = fonts[index("fontId")] }
        if fills.indices.contains(index("fillId")) { style.fill = fills[index("fillId")] }
        style.format = NumberFormat(formats[index("numFmtId")] ?? "General")
        styles.append(style)
    }

    private mutating func readAlignment(_ attributes: [String: String]) {
        guard !styles.isEmpty else { return }
        let last = styles.count - 1
        styles[last].horizontal = switch attributes["horizontal"] {
        case "left", "justify", "fill": .left
        case "center", "centerContinuous", "distributed": .center
        case "right": .right
        default: .general
        }
        styles[last].vertical = switch attributes["vertical"] {
        case "top", "justify": .top
        case "center", "distributed": .center
        default: .bottom
        }
        styles[last].wraps = attributes.flag("wrapText") || attributes["horizontal"] == "justify"
        styles[last].indent = Int(min(max(attributes.number("indent") ?? 0, 0), 50))
    }

    // MARK: - Colors

    /// Nil for the automatic color.
    private func color(_ attributes: [String: String]) -> SheetColor? {
        let base: SheetColor? = if let hex = attributes["rgb"] { SheetColor(hex: hex) }
            else if let index = attributes["theme"].flatMap(Int.init) { theme.indices.contains(index) ? theme[index] : nil }
            else if let index = attributes["indexed"].flatMap(Int.init) { Self.indexed(index) }
            else { nil }
        return base?.tinted(attributes.number("tint") ?? 0)
    }

    /// The fixed colors of old Excel versions. The first 8 are there twice.
    private static func indexed(_ index: Int) -> SheetColor? {
        let position = index < 8 ? index : index - 8
        return palette.indices.contains(position) ? SheetColor(hex: palette[position]) : nil
    }

    private static let palette = """
    000000 FFFFFF FF0000 00FF00 0000FF FFFF00 FF00FF 00FFFF 800000 008000 000080 808000 800080 008080 C0C0C0 808080 \
    9999FF 993366 FFFFCC CCFFFF 660066 FF8080 0066CC CCCCFF 000080 FF00FF FFFF00 00FFFF 800080 800000 008080 0000FF \
    00CCFF CCFFFF CCFFCC FFFF99 99CCFF FF99CC CC99FF FFCC99 3366FF 33CCCC 99CC00 FFCC00 FF9900 FF6600 666699 969696 \
    003366 339966 003300 333300 993300 993366 333399 333333
    """.split(separator: " ").map(String.init)
}
