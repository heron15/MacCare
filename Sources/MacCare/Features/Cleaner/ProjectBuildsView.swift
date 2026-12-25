// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// Build folders of all projects that use one technology.
struct ProjectBuildsView: View {
    let kind: ProjectKind
    @Environment(ProjectBuildStore.self) private var store
    @State private var isConfirming = false

    var body: some View {
        let projects = store.projects[kind, default: []]
        let selected = store.selected(of: kind)
        List(projects) { ProjectBuildRow(project: $0) }
            .disabled(store.cleaning != nil)
            .overlay { if projects.isEmpty { emptyState } }
            .bottomBar { actionBar(projects: projects, selected: selected) }
            .toolbar {
                Button("Scan Again", systemImage: "arrow.clockwise") { Task { await store.scan(kind) } }.disabled(isBusy)
            }
            // Runs again when a cleaning that was started on another page is done.
            .task(id: store.cleaning == nil) { await store.scanIfNeeded(kind) }
            .alert("Move ^[\(selected.count) folder](inflect: true) to the Trash?", isPresented: $isConfirming) {
                Button("Move to Trash", role: .destructive) { Task { await store.removeSelected(of: kind) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(confirmation(selected))
            }
            .cleanupReport(Bindable(store).report)
    }

    private var isBusy: Bool { store.scanning != nil || store.cleaning != nil }

    @ViewBuilder
    private var emptyState: some View {
        if !store.hasScanned(kind) {
            ProgressView("Looking for \(kind.title) projects…")
        } else {
            ContentUnavailableView {
                Label("Nothing to clean", systemImage: "checkmark.circle")
            } description: {
                Text(store.hasFolders ? "Your \(kind.title) projects have no build folders." : "Add the folder that contains your projects.")
            } actions: {
                SettingsLink { Text("Choose Folders…") }
            }
        }
    }

    @ViewBuilder
    private func actionBar(projects: [ProjectBuildStore.Project], selected: [ProjectBuild]) -> some View {
        if let cleaning = store.cleaning {
            ProgressView(value: Double(cleaning.completed), total: Double(cleaning.total)).frame(width: 140)
            Text("Moving \(cleaning.completed) of \(cleaning.total)")
        } else {
            if store.scanning == kind { ProgressView().controlSize(.small) }
            if !projects.isEmpty {
                Text("\(Format.disk(store.builds(of: kind).totalSize)) in ^[\(projects.count) project](inflect: true)").lineLimit(1)
            }
        }
        Spacer()
        Menu("Select") {
            Button("Build Folders") { store.select(of: kind) { !$0.needsInstall } }
            Button("Everything") { store.select(of: kind) { _ in true } }
            Divider()
            Button("Nothing") { store.select(of: kind) { _ in false } }
        }
        .fixedSize()
        .disabled(isBusy || projects.isEmpty)
        Button(selected.isEmpty ? "Clean" : "Clean \(Format.disk(selected.totalSize))") { isConfirming = true }
            .buttonStyle(.borderedProminent)
            .disabled(isBusy || selected.isEmpty)
    }

    private func confirmation(_ selected: [ProjectBuild]) -> String {
        var lines = ["\(Format.disk(selected.totalSize)) in total. Your code stays. Empty the Trash to free the space."]
        if selected.contains(where: { !$0.needsInstall }) {
            lines.append("Finished apps inside build folders go too, such as APK files. Copy the ones you want to keep first.")
        }
        if selected.contains(where: \.needsInstall) {
            lines.append("Before you work on these projects again, run \(kind.installCommand).")
        }
        return lines.joined(separator: "\n\n")
    }
}

/// One project, expandable to its folders.
private struct ProjectBuildRow: View {
    let project: ProjectBuildStore.Project
    @Environment(ProjectBuildStore.self) private var store
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(project.builds) { BuildFolderRow(build: $0) }
        } label: {
            HStack(spacing: Spacing.medium) {
                BuildToggle(title: project.name, builds: project.removable)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Spacing.small) {
                        Text(project.name).lineLimit(1).truncationMode(.middle)
                        let count = project.builds.count { store.selection.contains($0.id) }
                        if count > 0, count < project.builds.count { Tag(text: "\(count) of \(project.builds.count)") }
                        if let reason = project.blockedReason { Tag(text: reason) }
                    }
                    Text(Format.homeRelative(project.path)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: Spacing.small)
                if let date = project.lastChanged {
                    Text(date.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary).lineLimit(1).help("Last build or install")
                }
                Text(Format.disk(project.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
            }
            .padding(.vertical, 2)
        }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: project.path)) }
        }
    }
}

private struct BuildFolderRow: View {
    let build: ProjectBuild

    var body: some View {
        HStack(spacing: Spacing.medium) {
            BuildToggle(title: build.name, builds: build.item.blockedReason == nil ? [build] : [])
            Text(build.name).lineLimit(1).truncationMode(.middle).help(build.item.path)
            if build.needsInstall { Tag(text: "Install again").help("The project needs its packages installed again before it runs") }
            if let reason = build.item.blockedReason { Tag(text: reason) }
            Spacer(minLength: Spacing.small)
            Button("Show in Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([build.item.url]) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Show in Finder")
            Text(Format.disk(build.item.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .font(.callout)
    }
}

/// Checkbox for one or more folders. Off while there is nothing that can be removed.
private struct BuildToggle: View {
    let title: String
    let builds: [ProjectBuild]
    @Environment(ProjectBuildStore.self) private var store

    var body: some View {
        Toggle("Select \(title)", isOn: Binding(get: { store.isSelected(builds) }, set: { store.setSelected($0, builds) }))
            .toggleStyle(.checkbox)
            .labelsHidden()
            .disabled(builds.isEmpty)
    }
}

extension ProjectKind {
    var symbol: String {
        switch self {
        case .flutter: "iphone"
        case .nextJS: "n.square"
        case .react: "atom"
        case .node: "server.rack"
        case .python: "terminal"
        case .java: "cup.and.saucer"
        case .php: "p.square"
        case .rust: "gearshape.2"
        case .swift: "swift"
        case .go, .ruby: "chevron.left.forwardslash.chevron.right"
        }
    }

    var tint: Color {
        switch self {
        case .flutter: .cyan
        case .nextJS: .gray
        case .react: .blue
        case .node: .green
        case .python: .yellow
        case .java: .brown
        case .php: .indigo
        case .rust, .swift: .orange
        case .go: .teal
        case .ruby: .red
        }
    }

    /// Brings the packages of a project back.
    fileprivate var installCommand: String {
        switch self {
        case .flutter: "“flutter pub get”, and “pod install” for iOS"
        case .nextJS, .react, .node: "“npm install”, or the same with pnpm, yarn or bun"
        case .python: "“python3 -m venv” and “pip install” again"
        case .php: "“composer install”"
        case .swift: "“pod install”"
        case .java, .rust, .go, .ruby: "a build"
        }
    }
}
