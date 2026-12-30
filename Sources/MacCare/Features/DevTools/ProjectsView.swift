// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// All projects on the left, and everything to do with the chosen one on the right.
struct ProjectsView: View {
    @Environment(ProjectsStore.self) private var store
    @Environment(DevicesStore.self) private var devices
    @State private var search = ""
    @State private var onlyUnfinished = false

    var body: some View {
        let shown = shown
        // A project that the filter hides must not stay open, so the first one takes its place.
        let current = shown.first { $0.id == store.selection } ?? shown.first
        let hasFlutter = current?.kinds.contains(.flutter) == true
        VStack(spacing: 0) {
            if !store.projects.isEmpty {
                ProjectFilterBar(onlyUnfinished: $onlyUnfinished)
                Divider()
            }
            if let current {
                HStack(spacing: 0) {
                    list(shown, current: current).frame(width: 250)
                    Divider()
                    ProjectDetail(project: current).id(current.id).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .searchable(text: $search, prompt: "Project")
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.load() } }.disabled(store.isLoading)
        }
        .task { await store.load() }
        // Looking for devices starts other programs, so it only happens while a Flutter app is shown. A paired phone
        // that comes into the Wi-Fi is connected on the way.
        .task(id: hasFlutter) { if hasFlutter { await devices.watch() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if hasFlutter { Task { await devices.refresh() } }
        }
    }

    private func list(_ projects: [Project], current: Project) -> some View {
        List(projects, selection: Binding(get: { current.id }, set: { if let id = $0 { store.selection = id } })) { ProjectRow(project: $0) }
            .contextMenu(forSelectionType: Project.ID.self) { ids in
                if let project = projects.first(where: { ids.contains($0.id) }) {
                    ForEach(store.editors) { editor in Button("Open in \(editor.name)") { Editors.open(project.path, in: editor) } }
                    Divider()
                    Button("Open Terminal") { store.openTerminal(at: project.path) }
                    Button("Show in Finder") { store.showInFinder(project) }
                    Button("Copy Path") { Pasteboard.copy(project.path) }
                }
            } primaryAction: { ids in
                if let project = projects.first(where: { ids.contains($0.id) }) { store.open(project) }
            }
    }

    private var shown: [Project] {
        store.projects.filter { project in
            store.filter.includes(project)
                && (search.isEmpty || SearchRanking.score(search, name: project.name, keywords: project.kinds.map(\.title).joined(separator: " ")) != nil)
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
        } else if onlyUnfinished, search.isEmpty {
            ContentUnavailableView("Everything is pushed", systemImage: "checkmark.circle")
        } else {
            ContentUnavailableView("Nothing found", systemImage: "magnifyingglass")
        }
    }
}

// MARK: - Filter

private struct ProjectFilterBar: View {
    @Binding var onlyUnfinished: Bool
    @Environment(ProjectsStore.self) private var store

    var body: some View {
        // Every filter stays visible, also in a narrow window.
        WrappingRow(spacing: Spacing.small) {
            ForEach(store.filters, id: \.self) { filter in
                FilterChip(title: filter.title, symbol: filter.symbol, count: store.projects.count(where: filter.includes), isOn: store.filter == filter) {
                    store.filter = filter
                }
            }
            FilterChip(title: "Not pushed", symbol: "arrow.up.circle", count: store.projects.count(where: store.needsAttention), isOn: onlyUnfinished) {
                onlyUnfinished.toggle()
            }
            .help("Show only projects with changes that are not committed or not pushed. Works together with the other filters.")
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct FilterChip: View {
    let title: String
    let symbol: String
    let count: Int
    let isOn: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(height: 14)
                Text(title).fontWeight(.medium)
                Text("\(count)").monospacedDigit().opacity(0.65)
            }
            .font(.callout)
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(isHovered ? 0.12 : 0.07)), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private extension ProjectsStore.Filter {
    var title: String {
        switch self {
        case .all: "All"
        case let .kind(kind): kind.title
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case let .kind(kind): kind.symbol
        case .other: "folder"
        }
    }
}

// MARK: - List

private struct ProjectRow: View {
    let project: Project
    @Environment(ProjectsStore.self) private var store

    var body: some View {
        HStack(spacing: 9) {
            ProjectIcon(project: project, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(project.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Text(project.kinds.isEmpty ? "Other" : project.kinds.map(\.title).joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if store.needsAttention(project) {
                Circle().fill(.orange).frame(width: 7, height: 7)
                    .help("Has changes that are not committed or not pushed")
                    .accessibilityLabel("Not pushed")
            }
        }
        .padding(.vertical, 3)
        .help(Format.homeRelative(project.path))
    }
}

private struct ProjectIcon: View {
    let project: Project
    let size: CGFloat

    var body: some View {
        let kind = project.kinds.first
        IconTile(symbol: kind?.symbol ?? "folder", tint: kind?.tint ?? .gray, size: size)
    }
}

// MARK: - One project

private struct ProjectDetail: View {
    let project: Project
    @Environment(ProjectsStore.self) private var store
    @Environment(FlutterReleaseStore.self) private var flutter
    @Environment(FlutterCodeStore.self) private var code
    /// Nil until the user chooses a part of the project.
    @State private var packageID: ProjectPackage.ID?

    var body: some View {
        VStack(spacing: 0) {
            header
            if let package, package.kind == .flutter, code.page != .run {
                FlutterCodePage(package: package).id(package.id)
            } else if let package {
                Form {
                    if package.kind == .flutter { FlutterSections(package: package) }
                    CommandSection(package: package)
                }
                .formStyle(.grouped)
                .task { if package.kind == .flutter { await flutter.watch(package.path) } }
                // Another part starts at the top, without what was chosen for the last one.
                .id(package.id)
            } else {
                ContentUnavailableView("Nothing to run", systemImage: "terminal", description: Text("MacCare does not know how this project is started. Open it in your editor or in Terminal."))
            }
        }
    }

    private var package: ProjectPackage? {
        if let chosen = project.packages.first(where: { $0.id == packageID }) { return chosen }
        // With a filter on, its part of a mixed project is the one the user is looking for.
        if case let .kind(kind) = store.filter, let match = project.packages.first(where: { $0.kind == kind }) { return match }
        return project.packages.first
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.medium) {
                ProjectIcon(project: project, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.name).font(.title2.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(Format.homeRelative(project.path)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    if let status = store.statuses[project.id] { GitStatusView(status: status) }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: Spacing.small) {
                openButton
                Button("Terminal", systemImage: "terminal") { store.openTerminal(at: package?.path ?? project.path) }
                Button("Finder", systemImage: "folder") { store.showInFinder(project) }
            }
            if project.packages.count > 1 {
                Picker("Part", selection: Binding(get: { package?.id }, set: { packageID = $0 })) {
                    ForEach(project.packages) { Text($0.path == project.path ? $0.kind.title : "\($0.name) · \($0.kind.title)").tag(Optional($0.id)) }
                }
                .fixedSize()
                .help("This project has more than one part")
            }
            if package?.kind == .flutter {
                @Bindable var code = code
                Picker("Page", selection: $code.page) {
                    ForEach(FlutterCodeStore.Page.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(.horizontal, Spacing.large)
        .padding(.top, Spacing.large)
        .padding(.bottom, Spacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var openButton: some View {
        if let editor = store.editor {
            Menu("Open in \(editor.name)") {
                ForEach(store.editors) { other in
                    Button(other.name) {
                        // The last one used becomes the button.
                        store.editorID = other.id
                        store.open(project)
                    }
                }
            } primaryAction: {
                store.open(project)
            }
            .fixedSize()
        }
    }
}

private struct CommandSection: View {
    let package: ProjectPackage
    @Environment(ProjectsStore.self) private var store

    var body: some View {
        let commands = commands
        if !commands.isEmpty {
            Section {
                ForEach(commands) { command in
                    LabeledContent {
                        Button("Run", systemImage: "play.fill") { store.openTerminal(at: package.path, command: command.line) }
                            .controlSize(.small)
                    } label: {
                        Text(command.line).font(.system(.callout, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    }
                }
            } header: {
                Text("Commands")
            } footer: {
                Text("Commands run in Terminal.").font(.caption).foregroundStyle(.secondary)
            }
        } else {
            Section { Text("No commands found for this project.").foregroundStyle(.secondary) }
        }
    }

    /// Running and building a Flutter app have sections of their own.
    private var commands: [ProjectCommand] {
        guard package.kind == .flutter else { return package.commands }
        return package.commands.filter { $0.line != FlutterTarget.automaticCommand && !$0.line.hasPrefix("flutter build") }
    }
}

private struct GitStatusView: View {
    let status: GitStatus

    var body: some View {
        HStack(spacing: Spacing.small) {
            Label(status.branch, systemImage: "arrow.triangle.branch").lineLimit(1).truncationMode(.middle)
            if status.changedFiles > 0 { Text("\(status.changedFiles) changed").foregroundStyle(.orange).fixedSize() }
            if status.ahead > 0 { Text("\(status.ahead) to push").foregroundStyle(.orange).fixedSize() }
            if status.behind > 0 { Text("\(status.behind) to pull").fixedSize() }
            if !status.hasUpstream { Text("Not on a server").fixedSize() }
            if status.changedFiles == 0, status.ahead == 0, status.behind == 0, status.hasUpstream { Text("Up to date").foregroundStyle(.green).fixedSize() }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("As of the last time you fetched. MacCare does not contact the server.")
    }
}
