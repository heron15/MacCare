// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// Media that WhatsApp keeps on this Mac.
@MainActor
@Observable
final class WhatsAppStore {
    enum Phase: Equatable {
        case idle, scanning, notInstalled, accessDenied, unknownLayout, ready
        case failed(String)
        case cleaning(completed: Int, total: Int)
    }

    enum Age: Int, CaseIterable, Identifiable {
        case month = 30, quarter = 90, halfYear = 180, year = 365, any = 0

        var id: Self { self }

        var title: String {
            switch self {
            case .month: "Older than 30 days"
            case .quarter: "Older than 90 days"
            case .halfYear: "Older than 6 months"
            case .year: "Older than 1 year"
            case .any: "All files"
            }
        }
    }

    struct Group: Identifiable, Equatable {
        let kind: WhatsAppMediaKind
        /// Files older than the chosen age, largest first.
        let files: [WhatsAppFile]
        let size: Int64
        /// Everything of this kind, whatever its age.
        let totalSize: Int64

        var id: WhatsAppMediaKind { kind }
    }

    private(set) var phase: Phase = .idle
    private(set) var groups: [Group] = []
    private(set) var selection: Set<WhatsAppMediaKind> = []
    private(set) var isWhatsAppOpen = false
    var age: Age = .quarter { didSet { if age != oldValue { updateGroups() } } }
    var report: CleanupReport?

    @ObservationIgnored private let cleaner: WhatsAppCleaner
    @ObservationIgnored private var files: [WhatsAppFile] = []

    init(cleaner: WhatsAppCleaner = WhatsAppCleaner()) { self.cleaner = cleaner }

    // MARK: - Derived state

    var totalSize: Int64 { groups.reduce(0) { $0 + $1.totalSize } }
    var selectedFiles: [WhatsAppFile] { selectedGroups.flatMap(\.files) }
    var selectedCount: Int { selectedGroups.reduce(0) { $0 + $1.files.count } }
    var selectedSize: Int64 { selectedGroups.reduce(0) { $0 + $1.size } }

    private var selectedGroups: [Group] { groups.filter { selection.contains($0.kind) } }

    var isBusy: Bool {
        switch phase {
        case .scanning, .cleaning: true
        default: false
        }
    }

    func setSelected(_ isSelected: Bool, kind: WhatsAppMediaKind) {
        if isSelected { selection.insert(kind) } else { selection.remove(kind) }
    }

    // MARK: - Actions

    func scan() async {
        guard !isBusy else { return }
        phase = .scanning
        setFiles([])
        selection = []
        do {
            switch try await cleaner.scan() {
            case let .files(found):
                setFiles(found)
                phase = .ready
            case .notInstalled: phase = .notInstalled
            case .accessDenied: phase = .accessDenied
            case .unknownLayout: phase = .unknownLayout
            }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func removeSelected() async {
        let targets = selectedFiles
        guard phase == .ready, !targets.isEmpty else { return }
        phase = .cleaning(completed: 0, total: targets.count)
        let result = await cleaner.remove(targets) { [weak self] completed in
            // Often enough for the progress bar, without redrawing for each of thousands of files.
            guard completed.isMultiple(of: 25) else { return }
            Task { @MainActor in
                guard let self, case .cleaning = self.phase else { return }
                self.phase = .cleaning(completed: completed, total: targets.count)
            }
        }
        setFiles(files.filter { !result.removedPaths.contains($0.path) })
        selection = []
        phase = .ready
        report = result
    }

    /// Follows whether WhatsApp is open while the page is visible.
    func watchWhatsApp() async {
        while !Task.isCancelled {
            let isOpen = WhatsAppCleaner.isRunning
            if isOpen != isWhatsAppOpen { isWhatsAppOpen = isOpen }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func quitWhatsApp() { WhatsAppCleaner.quitWhatsApp() }

    private func setFiles(_ new: [WhatsAppFile]) {
        files = new
        updateGroups()
    }

    private func updateGroups() {
        let limit = Date.now.addingTimeInterval(-Double(age.rawValue) * 86_400)
        let byKind = Dictionary(grouping: files, by: \.kind)
        groups = WhatsAppMediaKind.allCases.compactMap { kind in
            guard let all = byKind[kind] else { return nil }
            let old = age == .any ? all : all.filter { $0.date < limit }
            return Group(kind: kind, files: old.sorted { $0.size > $1.size }, size: old.reduce(0) { $0 + $1.size }, totalSize: all.reduce(0) { $0 + $1.size })
        }
        selection.formIntersection(groups.filter { !$0.files.isEmpty }.map(\.kind))
    }
}
