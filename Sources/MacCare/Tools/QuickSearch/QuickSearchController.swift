// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// One thing Quick Search can open.
struct SearchItem: Identifiable {
    let id: String
    let title: String
    let kind: String
    let symbol: String
    var keywords = ""
    let open: @MainActor () -> Void
}

/// The search window that opens with a shortcut.
@MainActor
@Observable
final class QuickSearchController {
    private static let maximumResults = 40

    var query = "" { didSet { if query != oldValue { search() } } }
    private(set) var results: [SearchItem] = []
    var selectedID: SearchItem.ID?

    /// What can be found right away, and what takes a moment to read, such as ports.
    @ObservationIgnored private let items: () -> [SearchItem]
    @ObservationIgnored private let slowItems: () async -> [SearchItem]
    @ObservationIgnored private var all: [SearchItem] = []
    @ObservationIgnored private var panel: FloatingPanel?
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(items: @escaping () -> [SearchItem], slowItems: @escaping () async -> [SearchItem]) {
        self.items = items
        self.slowItems = slowItems
    }

    func toggle() {
        if panel == nil { open() } else { close() }
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        loading?.cancel()
        panel.onResignKey = nil
        panel.close()
        all = []
        results = []
    }

    func use(_ item: SearchItem) {
        close()
        item.open()
    }

    private func open() {
        all = items()
        query = ""
        search()
        loading = Task {
            let more = await slowItems()
            guard !Task.isCancelled else { return }
            all += more
            search(keepsSelection: true)
        }
        let panel = FloatingPanel(size: CGSize(width: 560, height: 400))
        panel.setContent(QuickSearchView().environment(self))
        panel.setContentSize(CGSize(width: 560, height: 400))
        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
        panel.onEscape = { [weak self] in self?.close() }
        panel.onResignKey = { [weak self] in self?.close() }
        let screen = NSScreen.underPointer.visibleFrame
        panel.setFrameOrigin(CGPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + screen.height * 0.72 - panel.frame.height / 2 - 60))
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    private func search(keepsSelection: Bool = false) {
        let query = query.trimmingCharacters(in: .whitespaces)
        results = query.isEmpty ? Array(all.prefix(Self.maximumResults)) : all
            .compactMap { item in SearchRanking.score(query, name: item.title, keywords: "\(item.kind) \(item.keywords)").map { (item, $0) } }
            .sorted { $0.1 > $1.1 }
            .prefix(Self.maximumResults).map(\.0)
        if !keepsSelection || !results.contains(where: { $0.id == selectedID }) { selectedID = results.first?.id }
    }

    private func handle(_ event: NSEvent) -> Bool {
        let index = results.firstIndex { $0.id == selectedID } ?? 0
        switch event.keyCode {
        case 125: if index + 1 < results.count { selectedID = results[index + 1].id }
        case 126: if index > 0 { selectedID = results[index - 1].id }
        case 36, 76: if results.indices.contains(index) { use(results[index]) }
        default: return false
        }
        return true
    }
}
