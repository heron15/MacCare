// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

struct ClipboardSettings: Codable, Equatable {
    var limit = 300
    var pastesDirectly = true
    var ignoredBundleIDs: [String] = []
}

@MainActor
@Observable
final class ClipboardStore {
    private static let preference = Preference(key: "clipboard.settings", defaultValue: ClipboardSettings())

    private(set) var items: [ClipboardItem] = []
    private(set) var errorMessage: String?
    var search = "" { didSet { if search != oldValue { reload() } } }
    var settings: ClipboardSettings {
        didSet {
            guard settings != oldValue else { return }
            Self.preference.save(settings)
            applySettings(limitChanged: settings.limit != oldValue.limit)
        }
    }

    @ObservationIgnored private let database: ClipboardDatabase?
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var monitor: ClipboardMonitor?
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(databaseURL: URL? = ClipboardStore.defaultDatabaseURL, pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        settings = Self.preference.load()
        do {
            database = try ClipboardDatabase(url: databaseURL)
        } catch {
            database = nil
            errorMessage = "The clipboard history could not be opened. \(error.localizedDescription)"
        }
        monitor = ClipboardMonitor(pasteboard: pasteboard) { [weak self] copy in self?.save(copy) }
        applySettings(limitChanged: false)
    }

    nonisolated static var defaultDatabaseURL: URL {
        URL.applicationSupportDirectory.appending(path: "MacCare/clipboard.sqlite")
    }

    // MARK: - Recording

    func setRecording(_ isOn: Bool) {
        if isOn {
            monitor?.start()
            reload()
        } else {
            monitor?.stop()
        }
    }

    /// What MacCare puts on the clipboard for a moment, such as a snippet, does not belong in the history.
    func skipCurrentContent() { monitor?.skip() }

    private func save(_ copy: ClipboardMonitor.Copy) {
        let limit = settings.limit
        perform { database in
            // Large images take a moment to convert, so this happens off the main thread.
            let prepared = await Task.detached(priority: .utility) { () -> (ClipboardContent, Data?)? in
                switch copy.content {
                case let .text(text): return (.text(text), nil)
                case let .files(paths): return (.files(paths), nil)
                case let .image(data):
                    guard let png = ImageCoding.png(fromImageData: data) else { return nil }
                    return (.image(png: png), ImageCoding.thumbnail(fromImageData: png, maximumPixels: 240))
                }
            }.value
            guard let (content, thumbnail) = prepared else { return }
            try await database.save(content, thumbnail: thumbnail, source: copy.sourceBundleID, limit: limit)
        }
    }

    // MARK: - Using items

    /// Puts the item on the clipboard. Returns false if it no longer exists.
    func copy(_ item: ClipboardItem) async -> Bool {
        guard let database, let content = try? await database.content(of: item.id) else { return false }
        pasteboard.clearContents()
        switch content {
        case let .text(text): pasteboard.setString(text, forType: .string)
        case let .image(png): pasteboard.setData(png, forType: .png)
        case let .files(paths): pasteboard.writeObjects(paths.map { URL(fileURLWithPath: $0) as NSURL })
        }
        return true
    }

    /// Saved texts that contain `text`, newest first. For Quick Search.
    func texts(matching text: String, limit: Int) async -> [ClipboardItem] {
        guard let database, let found = try? await database.items(matching: text, limit: limit * 4) else { return [] }
        return Array(found.filter { $0.kind == .text }.prefix(limit))
    }

    func setPinned(_ isPinned: Bool, item: ClipboardItem) { perform { try await $0.setPinned(isPinned, id: item.id) } }
    func delete(_ item: ClipboardItem) { perform { try await $0.delete(item.id) } }
    func deleteAll(includingPinned: Bool) { perform { try await $0.deleteAll(includingPinned: includingPinned) } }

    // MARK: - Database access

    func reload() {
        loading?.cancel()
        loading = Task {
            guard let database, let result = try? await database.items(matching: search), !Task.isCancelled else { return }
            items = result
        }
    }

    private func perform(_ work: @escaping (ClipboardDatabase) async throws -> Void) {
        guard let database else { return }
        Task {
            do {
                try await work(database)
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
            reload()
        }
    }

    private func applySettings(limitChanged: Bool) {
        monitor?.ignoredBundleIDs = Set(settings.ignoredBundleIDs)
        let limit = settings.limit
        if limitChanged { perform { try await $0.applyLimit(limit) } }
    }
}
