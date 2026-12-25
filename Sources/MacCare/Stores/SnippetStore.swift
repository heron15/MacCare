// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// The saved snippets, and the typing that turns a shortcut into its text.
@MainActor
@Observable
final class SnippetStore {
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private(set) var snippets: [Snippet]
    private(set) var errorMessage: String?
    /// The tool is on. Typing is only followed once macOS allows it.
    private(set) var isOn = false
    private(set) var isFollowingTyping = false

    /// Called after the clipboard was changed here, so the clipboard history does not record it.
    @ObservationIgnored var onPasteboardChange: () -> Void = {}
    @ObservationIgnored private let file: SnippetFile
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var monitor: SnippetMonitor?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    /// What was on the clipboard before a snippet was pasted, until it is put back.
    @ObservationIgnored private var kept: PasteboardSnapshot?
    @ObservationIgnored private var restoring: Task<Void, Never>?

    init(file: SnippetFile = SnippetFile(), pasteboard: NSPasteboard = .general) {
        self.file = file
        self.pasteboard = pasteboard
        snippets = file.load()
    }

    // MARK: - Editing

    func problem(with snippet: Snippet) -> String? { SnippetRules.problem(with: snippet, among: snippets) }

    /// Adds the snippet, or replaces the one with the same ID. Returns false when it cannot be saved.
    func save(_ snippet: Snippet) -> Bool {
        guard problem(with: snippet) == nil else { return false }
        var new = snippets
        if let index = new.firstIndex(where: { $0.id == snippet.id }) { new[index] = snippet } else { new.append(snippet) }
        return write(new)
    }

    func delete(_ snippet: Snippet) {
        _ = write(snippets.filter { $0.id != snippet.id })
    }

    private func write(_ new: [Snippet]) -> Bool {
        do {
            try file.save(new)
            snippets = new
            monitor?.snippets = new
            errorMessage = nil
            return true
        } catch {
            errorMessage = "The snippets could not be saved. \(error.localizedDescription)"
            return false
        }
    }

    // MARK: - Following what is typed

    func setActive(_ isOn: Bool) {
        guard isOn != self.isOn else { return }
        self.isOn = isOn
        waiting?.cancel()
        waiting = nil
        guard isOn else {
            monitor?.stop()
            monitor = nil
            isFollowingTyping = false
            return
        }
        // macOS only shows key presses to an app that has the permission, and gives no sign when it is granted.
        waiting = Task { [weak self] in
            while !Task.isCancelled, !Permission.accessibility.isGranted {
                try? await Task.sleep(for: .seconds(3), tolerance: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            self?.startMonitor()
        }
    }

    private func startMonitor() {
        let monitor = SnippetMonitor { [weak self] in self?.insert($0, replacingShortcut: true) }
        monitor.snippets = snippets
        monitor.start()
        self.monitor = monitor
        isFollowingTyping = true
    }

    // MARK: - Inserting

    /// Pastes the snippet into the app in front. Without the permission it is only copied.
    func insert(_ snippet: Snippet, replacingShortcut: Bool = false) {
        let clipboard = SnippetText.needsClipboard(snippet.text) ? (kept == nil ? pasteboard.string(forType: .string) : nil) : nil
        let text = SnippetText.filled(snippet.text, clipboard: clipboard)
        guard Permission.accessibility.isGranted else {
            Pasteboard.copy(text)
            Toast.shared.show("Copied. Press ⌘V to paste.")
            return
        }
        restoring?.cancel()
        // A second snippet right after the first must not keep the first one as "what was there before".
        if kept == nil { kept = PasteboardSnapshot(pasteboard) }
        if replacingShortcut { Keyboard.deleteBackward(times: snippet.shortcut.count) }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // Tells clipboard managers that this is not something the user copied.
        pasteboard.setData(Data(), forType: Self.transientType)
        onPasteboardChange()
        let change = pasteboard.changeCount
        restoring = Task { [weak self] in
            // The app has to take the deletions first, and read the clipboard before it changes back.
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            Keyboard.paste()
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            // If something new was copied in the meantime, that stays.
            if pasteboard.changeCount == change, let kept {
                kept.restore(to: pasteboard)
                onPasteboardChange()
            }
            kept = nil
        }
    }
}
