// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Cleans up or numbers the names of many files at once. Shows every new name before anything changes.
struct RenameView: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(AppSection.rename.title)
            .toolbar {
                if store.folder != nil {
                    Button("Other Folder…", systemImage: "folder", action: store.chooseFolder).disabled(store.isBusy)
                    Button("Read Again", systemImage: "arrow.clockwise", action: store.reload).disabled(store.isBusy)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .idle:
            ContentUnavailableView {
                Label("Clean up file names", systemImage: AppSection.rename.symbol)
            } description: {
                Text("Cut or replace text in many names at once, or give all files one name with a number, such as Book 1 and Book 2. You see every new name first, and the file type never changes.")
            } actions: {
                Button("Choose a Folder…", action: store.chooseFolder).buttonStyle(.borderedProminent).controlSize(.large)
            }
        case let .failed(text):
            ContentUnavailableView {
                Label("Could not open this folder", systemImage: "exclamationmark.triangle")
            } description: {
                Text(text)
            } actions: {
                Button("Choose a Folder…", action: store.chooseFolder)
                if store.options.includesSubfolders {
                    Button("Leave Out Subfolders") { store.options.includesSubfolders = false }
                }
            }
        case .loading, .ready, .renaming:
            editor
        }
    }

    private var editor: some View {
        @Bindable var store = store
        return List {
            Picker("What to do", selection: $store.mode) {
                Text("Clean Up Names").tag(RenameStore.Mode.rules)
                Text("Same Name with Numbers").tag(RenameStore.Mode.numbers)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .listRowSeparator(.hidden)
            switch store.mode {
            case .rules:
                RenameRuleSection()
                RenameOptionSection()
            case .numbers:
                RenameNumberingSection()
            }
            if let failures = store.outcome?.failures, !failures.isEmpty {
                Section("Not renamed") {
                    ForEach(failures, id: \.step.from) { ProblemLabel(text: "\($0.name): \($0.message)") }
                }
            }
            RenameFileSection()
        }
        .disabled(store.phase == .renaming)
        .bottomBar {
            if store.isBusy {
                ProgressView().controlSize(.small)
                Text(store.phase == .renaming ? "Renaming…" : "Reading the folder…")
            } else {
                if let outcome = store.outcome {
                    StatusLabel(text: outcome.text, status: outcome.failures.isEmpty ? .good : .warning)
                }
                if store.canUndo { Button("Undo") { Task { await store.undoLast() } } }
                if store.outcome == nil { Text("\(store.selection.count) of \(store.items.count) selected") }
            }
            Spacer()
            Button("Rename ^[\(store.plan.ready.count) Item](inflect: true)") { Task { await store.rename() } }
                .buttonStyle(.borderedProminent)
                .disabled(!store.canRename)
        }
    }
}

// MARK: - Rules

private struct RenameRuleSection: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        Section {
            ForEach(store.rules) { RenameRuleRow(rule: $0) }
                .onMove(perform: store.moveRules)
            Button("Add Rule", systemImage: "plus", action: store.addRule).buttonStyle(.borderless)
        } header: {
            Text("Rules")
        } footer: {
            Text("Rules run from top to bottom. Drag to reorder: cut “site.com” before you replace dots.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct RenameRuleRow: View {
    let rule: RenameRule
    @Environment(RenameStore.self) private var store

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
            TextField("Text to find", text: binding(\.find), prompt: Text("Text to find, such as 1080p"))
                .autocorrectionDisabled()
            Picker("What to do", selection: binding(\.action)) {
                ForEach(RenameRule.Action.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            if rule.action == .text {
                TextField("New text", text: binding(\.replacement), prompt: Text("New text")).autocorrectionDisabled()
            }
            note.frame(width: 110, alignment: .trailing)
            Button("Remove Rule", systemImage: "minus.circle") { store.remove(rule) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Remove this rule")
        }
        .textFieldStyle(.roundedBorder)
        .padding(.vertical, 2)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .help(rule.problem ?? "")
    }

    @ViewBuilder
    private var note: some View {
        if rule.problem != nil {
            StatusLabel(text: "No / or :", status: .warning)
        } else if !rule.find.isEmpty {
            let count = store.plan.matches[rule.id] ?? 0
            Text(count == 0 ? "Not found" : "In ^[\(count) name](inflect: true)").font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
    }

    private func binding<Value>(_ field: WritableKeyPath<RenameRule, Value>) -> Binding<Value> {
        Binding {
            rule[keyPath: field]
        } set: {
            var new = rule
            new[keyPath: field] = $0
            store.update(new)
        }
    }
}

private extension RenameRule.Action {
    var title: String {
        switch self {
        case .remove: "Cut out"
        case .space: "Replace with a space"
        case .text: "Replace with…"
        }
    }
}

private struct RenameOptionSection: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Section("Options") {
            WrappingRow(spacing: Spacing.large) {
                Toggle("Whole words only", isOn: $store.options.wholeWords).help("Cutting “org” leaves “George” as it is")
                Toggle("Match case", isOn: $store.options.matchesCase).help("Treat “Hindi” and “hindi” as different")
                Toggle("Tidy up", isOn: $store.options.tidiesUp).help("Remove double spaces, empty brackets and loose signs that are left over")
                SubfolderToggle()
            }
        }
    }
}

private struct SubfolderToggle: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        Toggle("Include subfolders", isOn: Bindable(store).options.includesSubfolders).help("Also rename what is inside the folders").disabled(store.isBusy)
    }
}

// MARK: - Numbers

private struct RenameNumberingSection: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Section {
            LabeledContent("Name") {
                TextField("Name", text: $store.numbering.name, prompt: Text("Such as Book"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .frame(maxWidth: 260)
            }
            if let problem = store.numbering.problem { ProblemLabel(text: problem) }
            Picker("Looks like", selection: $store.numbering.style) {
                ForEach(RenameNumbering.Style.allCases) { Text(example($0)).tag($0) }
            }
            LabeledContent("First number") {
                HStack(spacing: Spacing.small) {
                    TextField("First number", value: start, format: .number.grouping(.never))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                    Stepper("First number", value: start, in: RenameNumbering.startRange).labelsHidden()
                }
            }
            Picker("Digits", selection: $store.numbering.digits) {
                ForEach(RenameNumbering.digitRange, id: \.self) { Text(String(repeating: "0", count: $0 - 1) + "1").tag($0) }
            }
            Picker("Order", selection: $store.order) {
                ForEach(RenameOrder.allCases.filter { $0 != .custom || store.order == .custom }) { Text($0.title).tag($0) }
            }
            WrappingRow(spacing: Spacing.large) {
                SubfolderToggle()
                Toggle("Number folders too", isOn: $store.numbering.includesFolders)
            }
        } header: {
            Text("Name and number")
        } footer: {
            Text("Numbers follow the list below. Drag the files to change their order.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var start: Binding<Int> {
        Binding {
            store.numbering.start
        } set: {
            store.numbering.start = min(max($0, RenameNumbering.startRange.lowerBound), RenameNumbering.startRange.upperBound)
        }
    }

    private func example(_ style: RenameNumbering.Style) -> String {
        var numbering = store.numbering
        numbering.style = style
        if numbering.name.allSatisfy(\.isWhitespace) { numbering.name = "Book" }
        return numbering.baseName(numbering.start)
    }
}

private extension RenameOrder {
    var title: String {
        switch self {
        case .name: "By name"
        case .oldestFirst: "Oldest first"
        case .newestFirst: "Newest first"
        case .custom: "My own order"
        }
    }
}

// MARK: - Files

private struct RenameFileSection: View {
    @Environment(RenameStore.self) private var store

    var body: some View {
        Section {
            ForEach(store.items) { RenameFileRow(item: $0).moveDisabled(store.mode != .numbers) }
                .onMove(perform: store.moveItems)
            if store.items.isEmpty, store.phase == .ready { Text("This folder is empty.").foregroundStyle(.secondary) }
        } header: {
            HStack {
                Toggle("Select All", isOn: Binding(get: { store.isAllSelected }, set: store.setAllSelected))
                    .toggleStyle(.checkbox)
                    .disabled(store.items.isEmpty)
                Spacer()
                if let folder = store.folder { Text(Format.homeRelative(folder)).lineLimit(1).truncationMode(.middle) }
            }
            .padding(.vertical, 4)
        }
    }
}

private struct RenameFileRow: View {
    let item: RenameItem
    @Environment(RenameStore.self) private var store

    var body: some View {
        let change = store.plan.changes[item.id]
        HStack(spacing: Spacing.medium) {
            Toggle(isOn: Binding(get: { store.selection.contains(item.id) }, set: { store.setSelected($0, item: item) })) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel("Select \(item.name)")
            Image(systemName: item.isFolder ? "folder" : "doc").foregroundStyle(.secondary).frame(width: 16).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let change, change.problem == nil {
                    Text(change.newName)
                    Text(item.name).font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(item.name).foregroundStyle(store.selection.contains(item.id) ? .primary : .secondary)
                    if let change, let problem = change.problem { StatusLabel(text: problem.text(for: change), status: .warning) }
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .help(item.name)
            Spacer(minLength: Spacing.small)
            if let subfolder = item.subfolder { Text("in \(subfolder)").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head) }
            FinderButton(file: URL(fileURLWithPath: item.path))
        }
        .padding(.vertical, 2)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

private extension RenameChange.Problem {
    func text(for change: RenameChange) -> String {
        switch self {
        case .nothingLeft: "Keeps its name, because nothing would be left of it"
        case .hidden: "Keeps its name, because a dot at the start would hide it"
        case .nameTaken: "Keeps its name, because “\(change.newName)” would exist twice"
        }
    }
}
