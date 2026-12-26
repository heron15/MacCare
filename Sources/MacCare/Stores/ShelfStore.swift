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

    private static let shakePreference = Preference(key: "shelf.shake", defaultValue: true)

    static let panelSize = CGSize(width: 280, height: 340)

    private(set) var files: [URL]
    private(set) var isTransferring = false
    var mode: TransferMode { didSet { Self.modePreference.save(mode) } }

    /// Shaking a dragged file opens the shelf next to it.
    var opensOnShake: Bool {
        didSet {
            Self.shakePreference.save(opensOnShake)
            updateShaking()
        }
    }

    @ObservationIgnored private var panel: FloatingPanel?
    @ObservationIgnored private var isActive = false
    /// Opened by a shake, and nothing was dropped yet.
    @ObservationIgnored private var isWaitingForDrop = false
    /// For files dragged out of MacCare itself.
    @ObservationIgnored private var ownDrag = ShakeDetector()
    @ObservationIgnored private lazy var shakeMonitor = ShakeMonitor { [weak self] in self?.openForDrop() } onEnd: { [weak self] in self?.dragEnded() }

    init() {
        files = Self.filesPreference.load().filter(FileManager.default.fileExists).map { URL(fileURLWithPath: $0) }
        mode = Self.modePreference.load()
        opensOnShake = Self.shakePreference.load()
    }

    func add(_ urls: [URL]) {
        isWaitingForDrop = false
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

    // MARK: - Shaking

    /// Called when the tool is turned on or off.
    func setActive(_ isOn: Bool) {
        isActive = isOn
        updateShaking()
        if !isOn { closePanel() }
    }

    private func updateShaking() { shakeMonitor.setRunning(isActive && opensOnShake) }

    func dragMoved(to point: CGPoint) {
        if isActive, opensOnShake, ownDrag.add(point, at: ProcessInfo.processInfo.systemUptime) { openForDrop() }
    }

    /// Closes a shelf that a shake opened when the file went somewhere else.
    func dragEnded() {
        ownDrag = ShakeDetector()
        guard isWaitingForDrop else { return }
        Task {
            // The mouse button is reported before the shelf gets the dropped files.
            try? await Task.sleep(for: .milliseconds(700))
            if isWaitingForDrop { closePanel() }
        }
    }

    private func openForDrop() {
        // Already open for this drag.
        guard !isWaitingForDrop else { return }
        // A shelf that is open far away comes to the file.
        let wasOpen = panel != nil
        closePanel()
        openPanel(nearPointer: true)
        isWaitingForDrop = !wasOpen
    }

    // MARK: - Window

    func togglePanel() {
        if panel == nil { openPanel() } else { closePanel() }
    }

    func closePanel() {
        panel?.close()
        panel = nil
        isWaitingForDrop = false
    }

    /// Opens where the user last left it, or next to the pointer.
    private func openPanel(nearPointer: Bool = false) {
        // Files may have been moved or deleted since the shelf was last open.
        remove(files.filter { !FileManager.default.fileExists(atPath: $0.path) })
        let panel = FloatingPanel(size: Self.panelSize)
        panel.setContent(ShelfView().environment(self))
        panel.onEscape = { [weak self] in self?.closePanel() }
        if nearPointer { panel.moveNearPointer() } else { panel.rememberFrame(key: "shelf.frame") }
        panel.orderFrontRegardless()
        self.panel = panel
    }
}
