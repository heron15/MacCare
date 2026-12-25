// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct EnvCompareView: View {
    @Environment(EnvStore.self) private var store
    @State private var isTargeted = false
    @State private var reloads = 0

    private struct Choice: Equatable {
        let template: String?
        let file: String?
        let reloads: Int
    }

    var body: some View {
        Group {
            if store.folder == nil { introduction } else { contents }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isTargeted ? AnyShapeStyle(.tint.opacity(0.1)) : AnyShapeStyle(.clear))
        .dropDestination(for: URL.self) { items, _ in
            guard let item = items.first else { return false }
            store.open(item.hasDirectoryPath ? item.path : item.deletingLastPathComponent().path)
            return true
        } isTargeted: { isTargeted = $0 }
        .toolbar {
            if store.folder != nil {
                Button("Refresh", systemImage: "arrow.clockwise") { reloads += 1 }
                Button("Choose Folder…", systemImage: "folder", action: choose)
            }
        }
        .task(id: Choice(template: store.template, file: store.file, reloads: reloads)) { await store.compare() }
    }

    private var introduction: some View {
        ContentUnavailableView {
            Label("Compare .env files", systemImage: "key")
        } description: {
            Text("Choose the project folder that contains .env and .env.example, or drop it here. Only names are shown, never values.")
        } actions: {
            Button("Choose Folder…", action: choose).buttonStyle(.borderedProminent).controlSize(.large)
        }
    }

    private var contents: some View {
        @Bindable var store = store
        return Form {
            Section(Format.homeRelative(store.folder ?? "")) {
                if store.files.count < 2 {
                    Text(store.files.isEmpty ? "This folder has no .env files." : "This folder has only one .env file, so there is nothing to compare.")
                        .foregroundStyle(.secondary)
                } else {
                    filePicker("Needed", $store.template)
                    filePicker("Your file", $store.file)
                }
                if let problem = store.problem { ProblemLabel(text: problem) }
            }
            if let comparison = store.comparison { results(comparison) }
        }
        .formStyle(.grouped)
    }

    private func filePicker(_ title: String, _ selection: Binding<String?>) -> some View {
        Picker(title, selection: selection) {
            ForEach(store.files, id: \.self) { Text(($0 as NSString).lastPathComponent).tag(Optional($0)) }
        }
    }

    private func results(_ comparison: EnvComparison) -> some View {
        Section {
            ForEach(comparison.rows) { row in
                LabeledContent {
                    StatusLabel(text: row.state.title, status: row.state.status)
                } label: {
                    Text(row.name).monospaced().textSelection(.enabled)
                }
            }
        } header: {
            HStack {
                Text(comparison.count(.missing) == 0 ? "Nothing is missing" : "\(comparison.count(.missing)) missing")
                Spacer()
                if comparison.count(.missing) > 0 { CopyButton(title: "Copy Missing", text: comparison.missingLines).controlSize(.small) }
            }
        }
    }

    private func choose() {
        if let url = FolderPicker.choose(startingAt: store.folder) { store.open(url.path) }
    }
}

private extension EnvComparison.State {
    var title: String {
        switch self {
        case .missing: "Missing"
        case .empty: "Empty"
        case .extra: "Not in the other file"
        case .present: "Set"
        }
    }

    var status: Status {
        switch self {
        case .missing: .critical
        case .empty, .extra: .warning
        case .present: .good
        }
    }
}
