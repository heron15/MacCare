// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
@testable import MacCareCore

struct PageSelectionTests {
    @Test(arguments: [
        ("", [[0, 1, 2, 3, 4]]), ("2", [[1]]), ("1-3, 5", [[0, 1, 2], [4]]), ("4-", [[3, 4]]), (" 1 - 2 ;3", [[0, 1], [2]]), ("২-৩", [[1, 2]]), ("5,1", [[4], [0]]),
    ])
    func reads(text: String, expected: [[Int]]) throws { #expect(try PageSelection.parse(text, pageCount: 5) == expected) }

    @Test(arguments: ["0", "6", "3-1", "a", "1-9", "-2", "1--2"])
    func refuses(text: String) { #expect(throws: TextToolError.self) { try PageSelection.parse(text, pageCount: 5) } }
}

struct DocumentTests {
    private let home: TemporaryHome
    private var folder: URL { URL(fileURLWithPath: home.path) }

    init() throws { home = try TemporaryHome() }

    /// A PDF whose pages say “page 1”, “page 2” and so on. The second page is turned sideways.
    private func pdf(_ name: String, pages: Int, options: [PDFDocumentWriteOption: Any] = [:]) throws -> URL {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 200, height: 300)
        let context = try #require(CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil))
        for page in 1...pages {
            context.beginPDFPage(nil)
            context.textPosition = CGPoint(x: 20, y: 150)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: "page \(page)")), context)
            context.endPDFPage()
        }
        context.closePDF()
        let document = try #require(PDFDocument(data: data as Data))
        if pages > 1 { document.page(at: 1)?.rotation = 90 }
        let url = folder.appending(path: name + ".pdf")
        #expect(document.write(to: url, withOptions: options))
        return url
    }

    private func picture(_ name: String, width: Int, height: Int, format: ImageFormat) throws -> URL {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for x in 0..<width { context.setFillColor(CGColor(red: Double(x % 97) / 97, green: Double(x % 31) / 31, blue: 0.5, alpha: 1)); context.fill(CGRect(x: x, y: 0, width: 1, height: height)) }
        return try NewFile.write(ImageConverter(webP: nil).encode(context.makeImage()!, as: format, quality: 0.8), name: name, fileExtension: format.fileExtension, in: folder)
    }

    private func size(_ url: URL) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil)), image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return [image.width, image.height]
    }

    @Test func pagesBecomePictures() async throws {
        let file = try pdf("doc", pages: 12)
        var options = PDFImageOptions()
        options.resolution = 144
        let all = try await PDFRasterizer().convert(file, pages: "", password: "", options: options)
        let names = try FileManager.default.contentsOfDirectory(atPath: all.output.path).sorted()
        #expect(all.fileCount == 12 && names.first == "doc 01.png" && names.last == "doc 12.png")
        #expect(try size(all.output.appending(path: "doc 01.png")) == [400, 600])
        #expect(try size(all.output.appending(path: "doc 02.png")) == [600, 400])

        options.format = .jpeg
        let one = try await PDFRasterizer().convert(file, pages: "3", password: "", options: options)
        #expect(one.output.lastPathComponent == "doc.jpg")
    }

    @Test func splitting() async throws {
        let file = try pdf("doc", pages: 5)
        func split(_ mode: PDFSplitOptions.Mode, _ pages: String) async throws -> ConversionResult {
            var options = PDFSplitOptions()
            options.mode = mode
            return try await PDFSplitter().split(file, pages: pages, password: "", options: options)
        }
        #expect(try await split(.everyPage, "ignored").fileCount == 5)
        let chosen = try #require(PDFDocument(url: try await split(.chosenPages, "4-5, 1").output))
        #expect((0..<3).map { chosen.page(at: $0)?.string } == ["page 4", "page 5", "page 1"])
        let ranges = try await split(.everyRange, "1-2, 3-5")
        #expect(try FileManager.default.contentsOfDirectory(atPath: ranges.output.path).sorted() == ["doc 1-2.pdf", "doc 3-5.pdf"])
        await #expect(throws: TextToolError.self) { try await split(.chosenPages, " ") }
    }

    @Test func passwords() async throws {
        let file = try pdf("secret", pages: 2, options: [.userPasswordOption: "abc", .ownerPasswordOption: "xyz"])
        for password in ["", "no"] {
            await #expect(throws: TextToolError.self) { try await PDFRasterizer().convert(file, pages: "", password: password, options: PDFImageOptions()) }
        }
        #expect(try await PDFRasterizer().convert(file, pages: "", password: "abc", options: PDFImageOptions()).fileCount == 2)
        let merged = try #require(PDFDocument(data: try await PDFCombiner().combine([file], password: "xyz", options: PDFCombineOptions())))
        #expect(!merged.isLocked && merged.page(at: 0)?.string == "page 1")
    }

    @Test func combinesInOrder() async throws {
        let files = [try pdf("b", pages: 2), try picture("wide", width: 400, height: 200, format: .png), try pdf("a", pages: 1)]
        var options = PDFCombineOptions()
        options.paper = .a4
        let document = try #require(PDFDocument(data: try await PDFCombiner().combine(files, password: "", options: options)))
        #expect(document.pageCount == 4)
        #expect(document.page(at: 0)?.string == "page 1" && document.page(at: 1)?.rotation == 90)
        let wide = try #require(document.page(at: 2)?.bounds(for: .mediaBox))
        #expect(wide.width > wide.height && abs(wide.width - 841.89) < 1)
    }

    /// A photo must not grow into plain pixels.
    @Test func photosStaySmall() async throws {
        let photo = try picture("photo", width: 3000, height: 2000, format: .jpeg)
        let bytes = try Data(contentsOf: photo).count
        let best = try await PDFCombiner().combine([photo], password: "", options: PDFCombineOptions())
        #expect(best.count < bytes + 20_000)
        var options = PDFCombineOptions()
        options.isSmall = true
        #expect(try await PDFCombiner().combine([photo], password: "", options: options).count < bytes)
    }

    @Test func wrongFilesNameTheProblem() async throws {
        let file = folder.appending(path: "broken.pdf")
        try Data("no".utf8).write(to: file)
        await #expect(throws: TextToolError("broken.pdf: This is not a PDF, or it is damaged.")) { try await PDFCombiner().combine([file], password: "", options: PDFCombineOptions()) }
    }

    @Test func cancelledWorkLeavesNoFolder() async throws {
        let file = try pdf("long", pages: 300)
        let task = Task { try await PDFRasterizer().convert(file, pages: "", password: "", options: PDFImageOptions()) }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: (any Error).self) { try await task.value }
        #expect(!home.exists("long images"))
    }
}
