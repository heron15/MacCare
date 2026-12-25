// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import PDFKit

public struct SpreadsheetOptions: Sendable, Equatable, Codable {
    public enum Orientation: String, Sendable, Codable, CaseIterable, Identifiable {
        case automatic, portrait, landscape
        public var id: Self { self }
    }

    public var paper = PaperSize.a4
    public var orientation = Orientation.automatic
    /// Thin lines between cells, unless the sheet turns them off.
    public var showsGrid = true
    public var onlyFirstSheet = false
    /// Saves pictures instead of a PDF.
    public var pictures: ImageFormat?
    public var resolution = 150

    public init() {}
}

/// Saves the tables of Excel and CSV files as a PDF or as pictures.
public struct SpreadsheetConverter: Sendable {
    public static let fileExtensions = ["xlsx", "xlsm", "csv", "tsv"]

    public init() {}

    public func convert(_ source: URL, options: SpreadsheetOptions) async throws -> ConversionResult {
        try await inCancellableBackground {
            guard let file = try? Data(contentsOf: source, options: .mappedIfSafe) else { throw TextToolError("This file could not be read.") }
            let workbook = switch source.pathExtension.lowercased() {
            case "csv", "tsv", "txt": try CSVReader.read(file)
            default: try XLSXReader.read(file)
            }
            let sheets = options.onlyFirstSheet ? Array(workbook.sheets.prefix(1)) : workbook.sheets
            let pdf = FileManager.default.temporaryDirectory.appending(path: "MacCare-\(UUID().uuidString).pdf")
            defer { try? FileManager.default.removeItem(at: pdf) }
            let pageCount = try SheetRenderer(options: options).render(sheets, to: pdf)

            let name = source.deletingPathExtension().lastPathComponent, folder = source.deletingLastPathComponent()
            var result: ConversionResult
            if let format = options.pictures {
                guard let document = PDFDocument(url: pdf) else { throw TextToolError("The pages could not be created.") }
                var pictures = PDFImageOptions()
                pictures.format = format
                pictures.resolution = options.resolution
                result = try PDFRasterizer().save(document, pages: Array(0..<pageCount), name: name, in: folder, options: pictures)
            } else {
                result = ConversionResult(output: try NewFile.move(pdf, name: name, fileExtension: "pdf", in: folder), fileCount: 1)
            }
            if workbook.hasDrawings { result.note = "Without charts and pictures" }
            return result
        }
    }
}
