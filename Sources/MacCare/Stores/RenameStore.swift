// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// The Rename Files page: one folder, the rules or the numbering, and what they would do to the selected files.
/// Only the settings are saved.
@MainActor
@Observable
final class RenameStore {
    enum Phase: Equatable {
        case idle, loading, ready, renaming
        case failed(String)
    }

    enum Mode: String, Codable, CaseIterable, Identifiable {
        case rules, numbers

        var id: Self { self }
    }

    /// What happened last, until the next rename or folder.
    struct Outcome {
        let text: String
        let failures: [RenameReport.Failure]
    }

    /// Enough to go back to how everything was.
    private struct Undo {
        let steps: [RenameStep]
        let deselected: Set<RenameItem.ID>
    }

    private static let rulePreference = Preference(key: "rename.rules", defaultValue: [RenameRule(find: ".", action: .space)])
    private static let optionPreference = Preference(key: "rename.options", defaultValue: RenameOptions())
    private static let modePreference = Preference(key: "rename.mode", defaultValue: Mode.rules)
    private static let numberingPreference = Preference(key: "rename.numbering", defaultValue: RenameNumbering())
    private static let orderPreference = Preference(key: "rename.order", defaultValue: RenameOrder.name)

    private(set) var phase: Phase = .idle
    private(set) var folder: String?
    private(set) var items: [RenameItem] = []
    private(set) var selection: Set<RenameItem.ID> = []
    /// Always fits the items, the selection and the settings.
    private(set) var plan = RenamePlan()
    private(set) var outcome: Outcome?
    private(set) var rules: [RenameRule] {
        didSet {
            Self.rulePreference.save(rules)
            updatePlan()
        }
    }
    var mode: Mode {
        didSet {
            Self.modePreference.save(mode)
            updatePlan()
        }
    }
    var numbering: RenameNumbering {
        didSet {
            guard numbering != oldValue else { return }
            Self.numberingPreference.save(numbering)
            updatePlan()
        }
    }
    var order: RenameOrder {
        didSet {
            guard order != oldValue else { return }
            Self.orderPreference.save(order)
            guard order != .custom else { return }
            items = order.sorted(items)
            updatePlan()
        }
    }
    var options: RenameOptions {
        didSet {
            guard options != oldValue else { return }
            Self.optionPreference.save(options)
            if options.includesSubfolders != oldValue.includesSubfolders { reload() } else { updatePlan() }
        }
    }

    @ObservationIgnored private let renamer = FileRenamer()
    @ObservationIgnored private var loading: Task<Void, Never>?
    private var undo: Undo?

    init() {
        rules = Self.rulePreference.load()
        options = Self.optionPreference.load()
        mode = Self.modePreference.load()
        numbering = Self.numberingPreference.load()
        order = Self.orderPreference.load()
    }

    var isBusy: Bool { phase == .loading || phase == .renaming }
    var canRename: Bool { phase == .ready && !plan.ready.isEmpty }
    var canUndo: Bool { phase == .ready && undo != nil }
    var isAllSelected: Bool { !items.isEmpty && selection.count == items.count }

    // MARK: - Folder

    func chooseFolder() {
        let start = folder ?? URL.downloadsDirectory.path(percentEncoded: false)
        guard !isBusy, let url = FolderPicker.choose(startingAt: start, prompt: "Open") else { return }
        open(url.path(percentEncoded: false))
    }

    func open(_ folder: String) {
        guard phase != .renaming else { return }
        self.folder = folder
        outcome = nil
        undo = nil
        if order == .custom { order = .name }
        load(deselected: [])
    }

    /// Reads the folder again. What was not selected stays that way.
    func reload() {
        guard phase != .renaming, folder != nil else { return }
        load(deselected: deselected)
    }

    private func load(deselected: Set<RenameItem.ID>) {
        loading?.cancel()
        phase = .loading
        loading = Task { await read(deselected: deselected) }
    }

    private func read(deselected: Set<RenameItem.ID>) async {
        guard let folder else { return }
        do {
            let found = try await renamer.items(in: folder, includesSubfolders: options.includesSubfolders)
            guard !Task.isCancelled else { return }
            show(found, deselected: deselected)
            phase = .ready
        } catch {
            guard !Task.isCancelled else { return }
            show([], deselected: [])
            phase = .failed(error.localizedDescription)
        }
    }

    private func show(_ found: [RenameItem], deselected: Set<RenameItem.ID>) {
        items = order.sorted(found)
        selection = Set(found.map(\.id)).subtracting(deselected)
        updatePlan()
    }

    // MARK: - Selection

    private var deselected: Set<RenameItem.ID> { Set(items.map(\.id)).subtracting(selection) }

    func setSelected(_ isSelected: Bool, item: RenameItem) {
        if isSelected { selection.insert(item.id) } else { selection.remove(item.id) }
        updatePlan()
    }

    func setAllSelected(_ isSelected: Bool) {
        selection = isSelected ? Set(items.map(\.id)) : []
        updatePlan()
    }

    /// The numbers follow the order of the list.
    func moveItems(from source: IndexSet, to destination: Int) {
        items.move(fromOffsets: source, toOffset: destination)
        order = .custom
        updatePlan()
    }

    // MARK: - Rules

    func addRule() { rules.append(RenameRule()) }
    func remove(_ rule: RenameRule) { rules.removeAll { $0.id == rule.id } }
    func moveRules(from source: IndexSet, to destination: Int) { rules.move(fromOffsets: source, toOffset: destination) }

    func update(_ rule: RenameRule) {
        guard let index = rules.firstIndex(where: { $0.id == rule.id }), rules[index] != rule else { return }
        rules[index] = rule
    }

    private func updatePlan() {
        plan = switch mode {
        case .rules: RenamePlan(items: items, selection: selection, rules: rules, options: options)
        case .numbers: RenamePlan(items: items, selection: selection, numbering: numbering)
        }
    }

    // MARK: - Renaming

    func rename() async {
        guard canRename else { return }
        phase = .renaming
        let before = deselected
        let report = await renamer.rename(plan.ready)
        undo = report.completed.isEmpty ? nil : Undo(steps: report.completed, deselected: before)
        outcome = Outcome(text: "\(report.completed.count.formatted()) renamed", failures: report.failures)
        await read(deselected: report.newPaths(of: before))
    }

    func undoLast() async {
        guard canUndo, let undo else { return }
        phase = .renaming
        let report = await renamer.undo(undo.steps)
        self.undo = report.failures.isEmpty ? nil : Undo(steps: report.stepsLeftToUndo, deselected: undo.deselected)
        outcome = Outcome(text: "\(report.completed.count.formatted()) changed back", failures: report.failures)
        await read(deselected: undo.deselected)
    }
}
