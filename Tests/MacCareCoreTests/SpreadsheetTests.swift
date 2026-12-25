// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import PDFKit
import Testing
@testable import MacCareCore

struct NumberFormatTests {
    @Test(arguments: [
        ("General", 1234.5, "1234.5"), ("General", 0.1 + 0.2, "0.3"), ("General", 8_801_712_345_678, "8801712345678"), ("General", -7, "-7"),
        ("0", 2.5, "3"), ("0.00", 1.005, "1.01"), ("0.00", -0.001, "0.00"), ("#,##0", 1_234_567, "1,234,567"), ("#,##0", 12, "12"), ("#,##0.00", 999.999, "1,000.00"),
        ("0000", 42, "0042"), ("0,000", 5, "0,005"), ("#,##0.##", 5, "5."), ("#", 0, ""), (".00", 12.5, "12.50"),
        ("0%", 0.256, "26%"), ("0.0%", 0.2567, "25.7%"), ("0.00E+00", 12345, "1.23E+04"), ("0.0E+0", 0.00012, "1.2E-4"),
        ("#,##0;(#,##0)", -1234, "(1,234)"), ("0;-0;\"nil\"", 0, "nil"), ("#,##0.0,\"K\"", 12_345, "12.3K"),
        ("[$৳-845] #,##0.00", 1500, "৳ 1,500.00"), ("\"Tk \"0", 5, "Tk 5"), ("0\\x", 5, "5x"),
        (#"[>=10000000]##\,##\,##\,##0;[>=100000]##\,##\,##0;##,##0"#, 12_345_678, "1,23,45,678"),
        (#"[>=10000000]##\,##\,##\,##0;[>=100000]##\,##\,##0;##,##0"#, 123_456, "1,23,456"),
        (#"[>=10000000]##\,##\,##\,##0;[>=100000]##\,##\,##0;##,##0"#, 950, "950"),
    ])
    func numbers(code: String, value: Double, expected: String) { #expect(NumberFormat(code).text(value) == expected) }

    /// 46381 is 25 December 2026.
    @Test(arguments: [
        ("dd/mm/yyyy", 46381, "25/12/2026"), ("m/d/yy", 46381, "12/25/26"), ("dddd, d mmmm yyyy", 46381, "Friday, 25 December 2026"), ("d-mmm-yy", 46381, "25-Dec-26"),
        ("h:mm AM/PM", 0.75, "6:00 PM"), ("hh:mm:ss", 0.5, "12:00:00"), ("yyyy-mm-dd hh:mm", 46381.25, "2026-12-25 06:00"), ("[h]:mm", 1.5, "36:00"), ("mm:ss.0", 0.0007, "01:00.4"),
        ("dd/mm/yyyy", 1, "01/01/1900"), ("dd/mm/yyyy", 61, "01/03/1900"),
    ])
    func dates(code: String, value: Double, expected: String) { #expect(NumberFormat(code).text(value) == expected) }

    @Test func otherStart() { #expect(NumberFormat("yyyy-mm-dd").text(0, uses1904: true) == "1904-01-01") }
    @Test func textFormat() { #expect(NumberFormat("\"ID \"@").text("7") == "ID 7") }
}

struct SpreadsheetTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    /// Builds a small workbook. `cells` is the content of `sheetData`.
    private func workbook(_ cells: String, extra: String = "", names: String = "", styles: String = "") throws -> URL {
        try home.write("x/xl/workbook.xml", #"<workbook xmlns:r="r"><sheets><sheet name="One" sheetId="1" r:id="a"/><sheet name="Two" state="hidden" sheetId="2" r:id="b"/></sheets><definedNames>\#(names)</definedNames></workbook>"#)
        try home.write("x/xl/_rels/workbook.xml.rels", #"<Relationships><Relationship Id="a" Target="worksheets/sheet1.xml"/><Relationship Id="b" Target="/xl/worksheets/sheet2.xml"/></Relationships>"#)
        try home.write("x/xl/sharedStrings.xml", "<sst><si><t>Hello</t></si><si><r><t>Rich </t></r><r><t>text</t></r><rPh><t>no</t></rPh></si></sst>")
        try home.write("x/xl/styles.xml", "<styleSheet>\(styles)</styleSheet>")
        for number in 1...2 { try home.write("x/xl/worksheets/sheet\(number).xml", "<worksheet>\(number == 1 ? extra : "")<sheetData>\(number == 1 ? cells : #"<row r="1"><c r="A1"><v>999</v></c></row>"#)</sheetData></worksheet>") }
        let file = home.path + "/book.xlsx"
        _ = try CommandRunner.run("/usr/bin/ditto", ["-c", "-k", home.path + "/x", file])
        return URL(fileURLWithPath: file)
    }

    private func read(_ file: URL) throws -> Workbook { try XLSXReader.read(Data(contentsOf: file)) }

    @Test func cellsOfEveryType() throws {
        let book = try read(workbook(#"<row r="2"><c r="B2" t="s"><v>0</v></c><c t="s"><v>1</v></c><c r="E2"><v>1.5</v></c><c r="F2" t="b"><v>1</v></c><c r="G2" t="inlineStr"><is><t>In</t></is></c><c r="H2" t="e"><v>#N/A</v></c><c r="I2" t="s"><v>99</v></c></row>"#))
        #expect(book.sheets.map(\.name) == ["One"])
        let cells = try #require(book.sheets.first?.rows[1]?.cells)
        #expect(cells.mapValues(\.text) == [1: "Hello", 2: "Rich text", 4: "1.5", 5: "TRUE", 6: "In", 7: "#N/A"])
        #expect(cells[4]?.isNumber == true && cells[1]?.isNumber == false)
    }

    @Test func styles() throws {
        let styles = """
        <numFmts><numFmt numFmtId="170" formatCode="0.0&quot; kg&quot;"/></numFmts><fonts><font/><font><b/><sz val="14"/><color rgb="FFFF0000"/><name val="Arial"/></font></fonts>\
        <fills><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="solid"><fgColor indexed="13"/></patternFill></fill></fills>\
        <borders><border/><border><left/><top style="thick"><color rgb="FF0000FF"/></top></border></borders>\
        <cellStyleXfs><xf/></cellStyleXfs><cellXfs><xf/><xf numFmtId="170" fontId="1" fillId="1" borderId="1"><alignment horizontal="center" vertical="top" wrapText="1"/></xf></cellXfs>
        """
        let cell = try #require(try read(workbook(#"<row r="1"><c r="A1" s="1"><v>2</v></c></row>"#, styles: styles)).sheets.first?.rows[0]?.cells[0])
        #expect(cell.text == "2.0 kg")
        #expect(cell.style.font == CellStyle.Font(name: "Arial", size: 14, isBold: true, color: SheetColor(red: 1, green: 0, blue: 0)))
        #expect(cell.style.fill == SheetColor(red: 1, green: 1, blue: 0))
        #expect(cell.style.top == CellStyle.Border(width: 2, color: SheetColor(red: 0, green: 0, blue: 1)) && cell.style.left == nil)
        #expect(cell.style.horizontal == .center && cell.style.vertical == .top && cell.style.wraps)
    }

    @Test func printAreaAndRepeatedRows() throws {
        let names = #"<definedName name="_xlnm.Print_Area" localSheetId="0">'One'!$A$1:$B$3</definedName><definedName name="_xlnm.Print_Titles" localSheetId="0">'One'!$1:$2</definedName>"#
        let sheet = try #require(try read(workbook(#"<row r="1"><c r="A1"><v>1</v></c><c r="F1"><v>5</v></c></row><row r="9"><c r="A9"><v>1</v></c></row>"#, names: names)).sheets.first)
        #expect(sheet.headerRows == 2)
        let layout = try #require(SheetLayout(sheet, text: CellText()))
        #expect(layout.rows == 0..<3 && layout.columns == 0..<2)
    }

    @Test func pdfHasAllRowsAndRepeatsTheHeader() async throws {
        let rows = (2...200).map { #"<row r="\#($0)"><c r="A\#($0)" t="str"><v>line\#($0)end</v></c></row>"# }.joined()
        let file = try workbook(#"<row r="1"><c r="A1" t="str"><v>Header</v></c></row>"# + rows, extra: #"<sheetViews><sheetView><pane ySplit="1" state="frozen"/></sheetView></sheetViews>"#)
        let result = try await SpreadsheetConverter().convert(file, options: SpreadsheetOptions())
        #expect(result.output.lastPathComponent == "book.pdf" && result.note == nil)
        let pdf = try #require(PDFDocument(url: result.output))
        #expect(pdf.pageCount > 2)
        let text = pdf.string ?? ""
        for row in 2...200 { #expect(text.contains("line\(row)end")) }
        #expect((0..<pdf.pageCount).allSatisfy { pdf.page(at: $0)?.string?.contains("Header") == true })
        #expect(!text.contains("999"))

        var options = SpreadsheetOptions()
        options.pictures = .png
        let pictures = try await SpreadsheetConverter().convert(file, options: options)
        #expect(pictures.fileCount == pdf.pageCount && pictures.output.lastPathComponent == "book images")
        // Nothing is replaced.
        #expect(try await SpreadsheetConverter().convert(file, options: SpreadsheetOptions()).output.lastPathComponent == "book 2.pdf")
    }

    /// A number that is cut off would look like another one.
    @Test func columnsGrowForNumbers() throws {
        let sheet = try #require(try read(workbook(#"<row r="1"><c r="A1"><v>123456789012</v></c></row>"#, extra: #"<cols><col min="1" max="1" width="3"/></cols>"#)).sheets.first)
        #expect(try #require(SheetLayout(sheet, text: CellText())).width(of: 0..<1) > 60)
    }

    @Test func badFilesGiveAReason() async throws {
        for (name, content) in [("old.xls", Data([0xD0, 0xCF, 0x11, 0xE0, 0])), ("text.xlsx", Data("hello".utf8)), ("cut.xlsx", Data([0x50, 0x4B, 3, 4])), ("blank.csv", Data())] {
            let file = URL(fileURLWithPath: home.path + "/" + name)
            try content.write(to: file)
            await #expect(throws: TextToolError.self) { try await SpreadsheetConverter().convert(file, options: SpreadsheetOptions()) }
        }
        // Every way to cut a good file off must fail cleanly too.
        let good = try Data(contentsOf: workbook(#"<row r="1"><c r="A1"><v>1</v></c></row>"#))
        for length in stride(from: 0, to: good.count, by: 7) { #expect(throws: (any Error).self) { try XLSXReader.read(good.prefix(length)) } }
        for index in stride(from: 0, to: good.count, by: 3) {
            var damaged = good
            damaged[index] ^= 0xFF
            _ = try? XLSXReader.read(damaged)
        }
    }

    @Test func csv() throws {
        #expect(CSVReader.rows("a;\"b;\"\"c\"\"\nd\";e\r\n1;;2", separator: ";") == [["a", "b;\"c\"\nd", "e"], ["1", "", "2"]])
        let book = try CSVReader.read(Data("Name\tAmount\nRahim\t1,250.50\n".utf8))
        #expect(book.sheets[0].rows[1]?.cells[1]?.text == "1,250.50" && book.sheets[0].rows[1]?.cells[1]?.isNumber == true)
    }
}
