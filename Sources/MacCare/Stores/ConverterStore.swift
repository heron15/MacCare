// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation
import UniformTypeIdentifiers

/// State of the Converter pages. Works only after a click on Convert, and saves nothing but the options.
@MainActor
@Observable
final class ConverterStore {
    private static let pdfImagePreference = Preference(key: "converter.pdfImages", defaultValue: PDFImageOptions())
    private static let sheetPreference = Preference(key: "converter.sheets", defaultValue: SpreadsheetOptions())
    private static let splitPreference = Preference(key: "converter.split", defaultValue: PDFSplitOptions())
    private static let videoPreference = Preference(key: "converter.video", defaultValue: VideoOptions())
    private static let gifPreference = Preference(key: "converter.gif", defaultValue: GIFOptions())

    let pdfImages = FileQueue<ConversionResult>()
    let sheets = FileQueue<ConversionResult>()
    let splits = FileQueue<ConversionResult>()
    let videos = FileQueue<ConversionResult>()
    let cuts = FileQueue<ConversionResult>()
    let gifs = FileQueue<ConversionResult>()
    let sounds = FileQueue<ConversionResult>()
    let pictures = CombineStore(preferenceKey: "converter.pictures", suggestedName: "Pictures")
    let merge = CombineStore(preferenceKey: "converter.merge", suggestedName: "Merged")

    var pdfImageOptions: PDFImageOptions { didSet { Self.pdfImagePreference.save(pdfImageOptions) } }
    var sheetOptions: SpreadsheetOptions { didSet { Self.sheetPreference.save(sheetOptions) } }
    var splitOptions: PDFSplitOptions { didSet { Self.splitPreference.save(splitOptions) } }
    var videoOptions: VideoOptions { didSet { Self.videoPreference.save(videoOptions) } }
    var gifOptions: GIFOptions { didSet { Self.gifPreference.save(gifOptions) } }
    /// Where a cut or a GIF starts and ends, as typed. Empty means the beginning and the end.
    var cutStart = ""
    var cutEnd = ""
    var gifStart = ""
    var gifEnd = ""
    /// Never saved.
    var password = ""
    var imagePages = ""
    var splitPages = ""

    let formats = ImageFormat.allCases.filter(\.isAvailable)

    init() {
        pdfImageOptions = Self.pdfImagePreference.load()
        sheetOptions = Self.sheetPreference.load()
        splitOptions = Self.splitPreference.load()
        videoOptions = Self.videoPreference.load()
        gifOptions = Self.gifPreference.load()
        if !formats.contains(pdfImageOptions.format) { pdfImageOptions.format = .png }
        if let format = sheetOptions.pictures, !formats.contains(format) { sheetOptions.pictures = nil }
    }

    func savePDFImages() {
        pdfImages.restart { [unowned self] in try await PDFRasterizer().convert($0, pages: imagePages, password: password, options: pdfImageOptions) }
    }

    func saveSheets() {
        sheets.restart { [unowned self] in try await SpreadsheetConverter().convert($0, options: sheetOptions) }
    }

    func compressVideos() {
        videos.restart { [unowned self] in try await VideoConverter().compress($0, options: videoOptions) }
    }

    func cutVideos() {
        cuts.restart { [unowned self] in try await VideoConverter().trim($0, from: cutStart, to: cutEnd) }
    }

    func makeGIFs() {
        gifs.restart { [unowned self] in try await VideoConverter().makeGIF($0, options: gifOptions, from: gifStart, to: gifEnd) }
    }

    func extractSound() {
        sounds.restart { try await VideoConverter().extractSound($0) }
    }

    func split() {
        splits.restart { [unowned self] in try await PDFSplitter().split($0, pages: splitPages, password: password, options: splitOptions) }
    }
}

/// An ordered list of files that become one PDF.
@MainActor
@Observable
final class CombineStore {
    struct Item: Identifiable {
        let id = UUID()
        let file: URL
    }

    private(set) var items: [Item] = []
    private(set) var isWorking = false
    private(set) var problem: String?
    /// The PDF that was created last.
    private(set) var output: URL?
    var password = ""
    var options: PDFCombineOptions { didSet { preference.save(options) } }

    @ObservationIgnored private let preference: Preference<PDFCombineOptions>
    @ObservationIgnored private let suggestedName: String
    @ObservationIgnored private var work: Task<Void, Never>?

    init(preferenceKey: String, suggestedName: String) {
        preference = Preference(key: preferenceKey, defaultValue: PDFCombineOptions())
        self.suggestedName = suggestedName
        options = preference.load()
    }

    var hasPDF: Bool { items.contains { $0.file.pathExtension.lowercased() == "pdf" } }

    func add(_ files: [URL]) {
        items += files.map { Item(file: $0) }
        problem = nil
    }

    func remove(_ id: Item.ID) { items.removeAll { $0.id == id } }
    func move(from source: IndexSet, to destination: Int) { items.move(fromOffsets: source, toOffset: destination) }
    /// Page 2 comes before page 10, as in Finder.
    func sortByName() { items.sort { $0.file.lastPathComponent.localizedStandardCompare($1.file.lastPathComponent) == .orderedAscending } }

    func clear() {
        stop()
        items = []
        problem = nil
        output = nil
    }

    func stop() {
        work?.cancel()
        isWorking = false
    }

    func create() {
        guard !isWorking, let first = items.first, let target = chooseTarget(near: first.file) else { return }
        isWorking = true
        problem = nil
        output = nil
        work = Task {
            do {
                try await save(to: target)
                guard !Task.isCancelled else { return }
                output = target
            } catch {
                guard !Task.isCancelled else { return }
                problem = error.localizedDescription
            }
            isWorking = false
        }
    }

    func save(to target: URL) async throws {
        let data = try await PDFCombiner().combine(items.map(\.file), password: password, options: options)
        try Task.checkCancellation()
        try await inBackground { try data.write(to: target, options: .atomic) }
    }

    /// The system asks before it replaces a file.
    private func chooseTarget(near file: URL) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.directoryURL = file.deletingLastPathComponent()
        panel.nameFieldStringValue = suggestedName + ".pdf"
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }
}
