// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ProjectsView: View {
    @Environment(ProjectsStore.self) private var store
    @State private var search = ""
    @State private var onlyUnfinished = false

    var body: some View {
        @Bindable var store = store
        List(shown) { ProjectRow(project: $0) }
            .overlay { if shown.isEmpty { emptyState } }
            .searchable(text: $search, prompt: "Project")
            .toolbar {
                Toggle("Not pushed", systemImage: "arrow.up.circle", isOn: $onlyUnfinished)
                    .help("Show only projects with changes that are not committed or not pushed")
                if store.editors.count > 1 {
                    Picker("Open with", selection: Binding(get: { store.editor?.id ?? "" }, set: { store.editorID = $0 })) {
                        ForEach(store.editors) { Text($0.name).tag($0.id) }
                    }
                    .help("Editor for the Open button")
                }
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.load() } }.disabled(store.isLoading)
            }
            .task { await store.load() }
    }

    private var shown: [Project] {
        store.projects.filter { project in
            (search.isEmpty || SearchRanking.score(search, name: project.name, keywords: project.kinds.map(\.title).joined(separator: " ")) != nil)
                && (!onlyUnfinished || store.needsAttention(project))
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if !store.hasLoaded {
            ProgressView("Looking for projects…")
        } else if store.projects.isEmpty {
            ContentUnavailableView {
                Label("No projects found", systemImage: "folder")
            } description: {
                Text(store.hasFolders ? "The folders in Settings contain no projects." : "Add the folder that contains your projects.")
            } actions: {
                SettingsLink { Text("Choose Folders…") }
            }
        } else {
            ContentUnavailableView(onlyUnfinished ? "Everything is pushed" : "Nothing found", systemImage: onlyUnfinished ? "checkmark.circle" : "magnifyingglass")
        }
    }
}

private struct ProjectRow: View {
    let project: Project
    @Environment(ProjectsStore.self) private var store

    var body: some View {
        HStack(spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Spacing.small) {
                    Text(project.name).font(.body.weight(.medium)).lineLimit(1)
                    ForEach(project.kinds.prefix(3), id: \.self) { Tag(text: $0.title) }
                }
                Text(Format.homeRelative(project.path)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Spacing.small)
            if let status = store.statuses[project.id] { GitStatusView(status: status) }
            Menu("Run", systemImage: "play") {
                Button("Open Terminal") { store.openTerminal(at: project.path) }
                ForEach(project.packages.filter { !$0.commands.isEmpty }) { package in
                    Section(package.path == project.path ? package.kind.title : "\(package.name) · \(package.kind.title)") {
                        ForEach(package.commands) { command in
                            Button(command.line) { store.openTerminal(at: package.path, command: command.line) }
                        }
                    }
                }
            }
            .fixedSize()
            Button("Open") { store.open(project) }.help("Open in \(store.editor?.name ?? "Finder")")
        }
        .controlSize(.small)
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contextMenu {
            ForEach(store.editors) { editor in Button("Open in \(editor.name)") { Editors.open(project.path, in: editor) } }
            Divider()
            Button("Show in Finder") { store.showInFinder(project) }
            Button("Copy Path") { Pasteboard.copy(project.path) }
        }
    }
}

private struct GitStatusView: View {
    let status: GitStatus

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Label(status.branch, systemImage: "arrow.triangle.branch").lineLimit(1).truncationMode(.middle).frame(maxWidth: 160, alignment: .trailing)
            HStack(spacing: Spacing.small) {
                if status.changedFiles > 0 { Text("\(status.changedFiles) changed").foregroundStyle(.orange) }
                if status.ahead > 0 { Text("\(status.ahead) to push").foregroundStyle(.orange) }
                if status.behind > 0 { Text("\(status.behind) to pull") }
                if !status.hasUpstream { Text("Not on a server") }
                if status.changedFiles == 0, status.ahead == 0, status.behind == 0, status.hasUpstream { Text("Up to date") }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("As of the last time you fetched. MacCare does not contact the server.")
    }
}
