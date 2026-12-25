// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// The largest files in a folder. Scans only after a click, and stops when the page is left during a scan.
@MainActor
@Observable
final class LargeFilesStore {
    enum Phase: Equatable {
        case idle, scanning, ready
        case failed(String)
        case cleaning(completed: Int, total: Int)
    }

    enum Age: Int, CaseIterable, Identifiable {
        case any = 0, halfYear = 180, year = 365, twoYears = 730

        var id: Self { self }

        var title: String {
            switch self {
            case .any: "All files"
            case .halfYear: "Not changed for 6 months"
            case .year: "Not changed for 1 year"
            case .twoYears: "Not changed for 2 years"
            }
        }
    }

    struct Options: Codable, Equatable {
        /// In megabytes.
        var minimumSize = 100
    }

    private static let preference = Preference(key: "largeFiles.options", defaultValue: Options())

    private(set) var phase: Phase = .idle
    /// Files that fit the chosen age, largest first.
    private(set) var files: [LargeFile] = []
    private(set) var selection: Set<LargeFile.ID> = []
    /// The folder that was searched last.
    private(set) var folder = NSHomeDirectory()
    var options: Options { didSet { Self.preference.save(options) } }
    var age: Age = .any { didSet { if age != oldValue { updateFiles() } } }
    var report: CleanupReport?

    @ObservationIgnored private let finder = LargeFileFinder()
    /// Everything the scan found, whatever its age.
    private var found: [LargeFile] = []
    @ObservationIgnored private var scanning: Task<Void, Never>?

    init() { options = Self.preference.load() }

    var totalSize: Int64 { found.reduce(0) { $0 + $1.size } }
    var selectedFiles: [LargeFile] { files.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedFiles.reduce(0) { $0 + $1.size } }

    var isBusy: Bool {
        switch phase {
        case .scanning, .cleaning: true
        default: false
        }
    }

    func setSelected(_ isSelected: Bool, file: LargeFile) {
        if isSelected { selection.insert(file.id) } else { selection.remove(file.id) }
    }

    /// Asks for a folder and searches it.
    func chooseFolder() {
        guard !isBusy, let url = FolderPicker.choose(startingAt: folder, prompt: "Search Here") else { return }
        scan(url.path(percentEncoded: false).trimmingSuffix("/"))
    }

    func scan(_ folder: String? = nil) {
        guard !isBusy else { return }
        let folder = folder ?? self.folder
        guard finder.canSearch(folder) else {
            phase = .failed("Choose a folder inside your home folder, outside the Library.")
            return
        }
        self.folder = folder
        phase = .scanning
        found = []
        selection = []
        updateFiles()
        let minimumSize = Int64(options.minimumSize) * 1_000_000
        scanning = Task {
            do {
                let result = try await finder.scan(folder, minimumSize: minimumSize)
                guard !Task.isCancelled else { return }
                found = result
                updateFiles()
                phase = .ready
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// A scan of the whole home folder can take a while, so it ends when nobody waits for it.
    func stopScan() {
        guard phase == .scanning else { return }
        scanning?.cancel()
        phase = .idle
    }

    func removeSelected() async {
        let targets = selectedFiles
        guard phase == .ready, !targets.isEmpty else { return }
        phase = .cleaning(completed: 0, total: targets.count)
        let result = await finder.remove(targets, foundIn: folder) { [weak self] completed in
            // Often enough for the progress bar, without redrawing for every file.
            guard completed.isMultiple(of: 5) else { return }
            Task { @MainActor in
                guard let self, case .cleaning = self.phase else { return }
                self.phase = .cleaning(completed: completed, total: targets.count)
            }
        }
        found.removeAll { result.removedPaths.contains($0.path) }
        selection = []
        updateFiles()
        phase = .ready
        report = result
    }

    private func updateFiles() {
        let limit = Date.now.addingTimeInterval(-Double(age.rawValue) * 86_400)
        files = age == .any ? found : found.filter { $0.date < limit }
        selection.formIntersection(files.map(\.id))
    }
}

private extension String {
    func trimmingSuffix(_ suffix: String) -> String { hasSuffix(suffix) && count > suffix.count ? String(dropLast(suffix.count)) : self }
}
