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
    /// A file or app whose own icon is shown in place of the symbol.
    var iconPath: String?
    let open: @MainActor () -> Void
}

/// Where Quick Search gets its items from.
struct SearchSources {
    /// Known without looking anything up.
    let ready: @MainActor () -> [SearchItem]
    /// Take a moment to read, such as apps and ports. Each list is added when it arrives.
    let slow: [@MainActor () async -> [SearchItem]]
    /// Looked up for the typed text, such as files.
    let typed: @MainActor (String) async -> [SearchItem]
}

/// The search window that opens with a shortcut. Nothing is kept or looked up while it is closed.
@MainActor
@Observable
final class QuickSearchController {
    private static let maximumResults = 40
    /// Typing a word fires one lookup, not one per letter.
    private static let typingPause = Duration.milliseconds(180)

    var query = "" { didSet { if query != oldValue { search(); find() } } }
    private(set) var results: [SearchItem] = []
    var selectedID: SearchItem.ID?

    @ObservationIgnored private let sources: SearchSources
    @ObservationIgnored private var all: [SearchItem] = []
    @ObservationIgnored private var found: [SearchItem] = []
    @ObservationIgnored private var panel: FloatingPanel?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var finding: Task<Void, Never>?

    init(sources: SearchSources) {
        self.sources = sources
    }

    func toggle() {
        if panel == nil { open() } else { close() }
    }

    func close() {
        guard let panel else { return }
        self.panel = nil
        loading?.cancel()
        finding?.cancel()
        panel.onResignKey = nil
        panel.close()
        all = []
        found = []
        results = []
    }

    func use(_ item: SearchItem) {
        close()
        item.open()
    }

    private func open() {
        all = sources.ready()
        query = ""
        search()
        loading = Task {
            await withTaskGroup(of: [SearchItem].self) { group in
                for source in sources.slow { group.addTask { await source() } }
                for await more in group {
                    guard !Task.isCancelled else { return }
                    all += more
                    search(keepsSelection: true)
                }
            }
        }
        let panel = FloatingPanel(size: CGSize(width: 600, height: 420))
        panel.setContent(QuickSearchView().environment(self))
        panel.setContentSize(CGSize(width: 600, height: 420))
        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
        panel.onEscape = { [weak self] in self?.close() }
        panel.onResignKey = { [weak self] in self?.close() }
        let screen = NSScreen.underPointer.visibleFrame
        panel.setFrameOrigin(CGPoint(x: screen.midX - panel.frame.width / 2, y: screen.minY + screen.height * 0.72 - panel.frame.height / 2 - 60))
        self.panel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    private var text: String { query.trimmingCharacters(in: .whitespaces) }

    private func search(keepsSelection: Bool = false) {
        let text = text
        var new: [SearchItem] = []
        if let value = Calculator.result(of: text) {
            let plain = Calculator.plain(value)
            new.append(SearchItem(id: "calculation", title: "= \(Calculator.readable(value))", kind: "Copy", symbol: "equal.circle") {
                Pasteboard.copy(plain)
                Toast.shared.show("Copied \(plain)")
            })
        }
        new += text.isEmpty ? Array(all.prefix(Self.maximumResults)) : all
            .compactMap { item in SearchRanking.score(text, name: item.title, keywords: "\(item.kind) \(item.keywords)").map { (item, $0) } }
            .sorted { $0.1 > $1.1 }
            .prefix(Self.maximumResults).map(\.0)
        results = new + found
        if !keepsSelection || !results.contains(where: { $0.id == selectedID }) { selectedID = results.first?.id }
    }

    /// Looks up what depends on the text. The last answer stays in the list until the next one is there, so the rows do not blink.
    private func find() {
        finding?.cancel()
        let text = text
        guard text.count >= 2 else {
            if !found.isEmpty {
                found = []
                search()
            }
            return
        }
        finding = Task {
            try? await Task.sleep(for: Self.typingPause)
            guard !Task.isCancelled else { return }
            let new = await sources.typed(text)
            guard !Task.isCancelled else { return }
            found = new
            search(keepsSelection: true)
        }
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
