// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// Files waiting on the shelf. Only their locations are kept, the files stay where they are
/// until they are moved or copied somewhere.
@MainActor
@Observable
final class ShelfStore {
    private static let filesPreference = Preference(key: "shelf.files", defaultValue: [String]())
    private static let modePreference = Preference(key: "shelf.mode", defaultValue: TransferMode.move)

    static let panelSize = CGSize(width: 280, height: 340)

    private(set) var files: [URL]
    private(set) var isTransferring = false
    var mode: TransferMode { didSet { Self.modePreference.save(mode) } }

    @ObservationIgnored private var panel: FloatingPanel?

    init() {
        files = Self.filesPreference.load().filter(FileManager.default.fileExists).map { URL(fileURLWithPath: $0) }
        mode = Self.modePreference.load()
    }

    func add(_ urls: [URL]) {
        let known = Set(files.map(\.path))
        files += urls.filter { $0.isFileURL && !known.contains($0.path) }
        save()
    }

    func remove(_ urls: [URL]) {
        let paths = Set(urls.map(\.path))
        files.removeAll { paths.contains($0.path) }
        save()
    }

    /// Asks for a folder and moves or copies everything there.
    func transferAll() async {
        guard !isTransferring, !files.isEmpty,
              let folder = FolderPicker.choose(prompt: mode == .move ? "Move Here" : "Copy Here") else { return }
        isTransferring = true
        let result = await FileTransfer.transfer(files, to: folder, mode: mode)
        isTransferring = false
        remove(result.completed)
        if result.failures.isEmpty {
            Toast.shared.show(mode == .move ? "Files moved" : "Files copied", file: folder)
        } else {
            let names = result.failures.map { "\($0.source.lastPathComponent): \($0.message)" }.joined(separator: "\n")
            ToolAlert.show("Some files stayed on the shelf", names)
        }
    }

    private func save() { Self.filesPreference.save(files.map(\.path)) }

    // MARK: - Window

    func togglePanel() {
        if panel == nil { openPanel() } else { closePanel() }
    }

    func closePanel() {
        panel?.close()
        panel = nil
    }

    private func openPanel() {
        // Files may have been moved or deleted since the shelf was last open.
        remove(files.filter { !FileManager.default.fileExists(atPath: $0.path) })
        let panel = FloatingPanel(size: Self.panelSize)
        panel.setContent(ShelfView().environment(self))
        panel.onEscape = { [weak self] in self?.closePanel() }
        panel.rememberFrame(key: "shelf.frame")
        panel.orderFrontRegardless()
        self.panel = panel
    }
}
