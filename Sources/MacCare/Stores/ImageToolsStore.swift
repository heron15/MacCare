// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// Makes pictures smaller and creates app icons.
@MainActor
@Observable
final class ImageToolsStore {
    private static let optionsPreference = Preference(key: "images.options", defaultValue: ImageOptions())

    let queue = FileQueue<ImageResult>()
    private(set) var isCreatingIcons = false
    private(set) var iconProblem: String?
    var options: ImageOptions { didSet { Self.optionsPreference.save(options) } }

    @ObservationIgnored private let converter = ImageConverter()

    let formats = ImageFormat.allCases.filter(\.isAvailable)

    init() {
        options = Self.optionsPreference.load()
        if let format = options.format, !formats.contains(format) { options.format = nil }
    }

    var savedBytes: Int64 {
        queue.entries.compactMap(\.output).filter { $0.output != nil }.reduce(0) { $0 + $1.oldBytes - $1.newBytes }
    }

    /// Starts right away.
    func add(_ files: [URL]) {
        queue.add(files)
        queue.start { [unowned self] in try await converter.convert($0, options: options) }
    }

    func createIcons(from file: URL) async {
        guard !isCreatingIcons, let folder = FolderPicker.choose(startingAt: file.deletingLastPathComponent().path, prompt: "Save Here") else { return }
        isCreatingIcons = true
        iconProblem = nil
        defer { isCreatingIcons = false }
        do {
            NSWorkspace.shared.activateFileViewerSelecting([try await IconSet.create(from: file, in: folder)])
        } catch {
            iconProblem = error.localizedDescription
        }
    }
}
