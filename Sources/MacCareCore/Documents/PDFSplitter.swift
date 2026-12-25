// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import PDFKit

public struct PDFSplitOptions: Sendable, Equatable, Codable {
    public enum Mode: String, Sendable, Codable, CaseIterable, Identifiable {
        case everyPage, chosenPages, everyRange
        public var id: Self { self }
    }

    public var mode = Mode.everyPage

    public init() {}
}

/// Takes pages out of a PDF. The original stays as it is.
public struct PDFSplitter: Sendable {
    public init() {}

    public func split(_ source: URL, pages: String, password: String, options: PDFSplitOptions) async throws -> ConversionResult {
        try await inCancellableBackground {
            let document = try PDFReader.openForPages(source, password: password)
            let name = source.deletingPathExtension().lastPathComponent
            let parent = source.deletingLastPathComponent()
            if options.mode != .everyPage, pages.allSatisfy(\.isWhitespace) { throw TextToolError("Write the pages you want, such as 1-3, 5.") }
            let ranges = try PageSelection.parse(options.mode == .everyPage ? "" : pages, pageCount: document.pageCount)

            let parts: [[Int]] = switch options.mode {
            case .everyPage: ranges.flatMap(\.self).map { [$0] }
            case .chosenPages: [ranges.flatMap(\.self)]
            case .everyRange: ranges
            }
            if parts.count == 1 {
                return ConversionResult(output: try NewFile.write(try Self.data(document, parts[0]), name: name + " pages", fileExtension: "pdf", in: parent), fileCount: 1)
            }
            let digits = String(document.pageCount).count
            func label(_ page: Int) -> String { String(repeating: "0", count: digits - String(page + 1).count) + String(page + 1) }
            let folder = try NewFile.folder(name + " pages", in: parent) { folder in
                for part in parts {
                    try Task.checkCancellation()
                    let pages = part.count == 1 ? label(part[0]) : "\(label(part[0]))-\(label(part[part.count - 1]))"
                    try autoreleasepool { _ = try NewFile.write(try Self.data(document, part), name: "\(name) \(pages)", fileExtension: "pdf", in: folder) }
                }
            }
            return ConversionResult(output: folder, fileCount: parts.count)
        }
    }

    private static func data(_ document: PDFDocument, _ pages: [Int]) throws -> Data {
        let output = PDFDocument()
        for index in pages {
            guard let page = document.page(at: index)?.copy() as? PDFPage else { throw TextToolError("Page \(index + 1) could not be read.") }
            output.insert(page, at: output.pageCount)
        }
        guard let data = output.dataRepresentation() else { throw TextToolError("The PDF could not be created.") }
        return data
    }
}
