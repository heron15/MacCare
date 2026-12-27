// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Packages of a Flutter app, and new ones from pub.dev.
struct PackagesPage: View {
    @Environment(FlutterCodeStore.self) private var store
    @State private var words = ""
    @State private var results: [PubPackage] = []
    @State private var searched = ""
    @State private var isSearching = false
    @State private var problem: String?
    @State private var toRemove: ProjectDependency?
    @State private var work: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Spacing.small) {
                PageSearchField(prompt: "Find a package on pub.dev", text: $words).onSubmit(search)
                Button("Search", action: search).disabled(words.isEmpty || isSearching)
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, 8)
            Divider()
            Form {
                if let problem { ProblemLabel(text: problem) }
                if isSearching { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
                if !searched.isEmpty { found }
                list("In the app", store.packages.filter { !$0.isForDevelopment })
                list("Only for development", store.packages.filter(\.isForDevelopment))
            }
            .formStyle(.grouped)
        }
        .bottomBar {
            let newer = store.packages.count(where: hasNewer)
            Text(store.latest.isEmpty ? "\(store.packages.count) packages" : "\(newer) of \(store.packages.count) have a newer version")
            Spacer()
            if store.isCheckingVersions { ProgressView().controlSize(.small) }
            Button("Check for New Versions") { Task { await store.checkVersions() } }
                .disabled(store.isCheckingVersions || store.packages.isEmpty)
                .help("Asks pub.dev about each package")
        }
        .confirmationDialog("Remove \(toRemove?.name ?? "")?", isPresented: Binding(get: { toRemove != nil }, set: { if !$0 { toRemove = nil } }), presenting: toRemove) { package in
            Button("Remove", role: .destructive) { store.removePackage(package.name) }
        } message: { package in
            Text(store.code.importedPackages.contains(package.name) ? "The code still imports it, so the app will show errors there." : "Runs “flutter pub remove \(package.name)” in Terminal.")
        }
        .onChange(of: words) { if words.isEmpty { (results, searched, problem) = ([], "", nil) } }
        .onDisappear { work?.cancel() }
    }

    private var found: some View {
        Section("pub.dev") {
            if results.isEmpty { Text("Nothing found for “\(searched)”.").foregroundStyle(.secondary) }
            ForEach(results) { package in
                LabeledContent {
                    if store.packages.contains(where: { $0.name == package.name }) {
                        Tag(text: "Added")
                    } else {
                        Menu("Add") {
                            Button("Only for Development") { store.addPackage(package.name, forDevelopment: true) }
                        } primaryAction: {
                            store.addPackage(package.name, forDevelopment: false)
                        }
                        .fixedSize()
                        .help("Runs “flutter pub add \(package.name)” in Terminal")
                    }
                } label: {
                    HStack(spacing: Spacing.small) {
                        PackageLink(name: package.name)
                        Text(package.version).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    Text(package.summary).lineLimit(2)
                    if let likes = package.likes, let downloads = package.downloads {
                        Text("\(likes.formatted(.number.notation(.compactName))) likes · \(downloads.formatted(.number.notation(.compactName))) downloads a month")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func list(_ title: String, _ packages: [ProjectDependency]) -> some View {
        if !packages.isEmpty {
            Section(title) {
                ForEach(packages) { package in
                    LabeledContent {
                        HStack(spacing: Spacing.small) {
                            if hasNewer(package), let latest = store.latest[package.name] { Text("\(latest) is out").font(.callout).foregroundStyle(.orange) }
                            Text(package.version ?? "Git or folder").font(.callout).monospacedDigit()
                            Button("Remove", systemImage: "trash") { toRemove = package }.labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove \(package.name)")
                        }
                    } label: {
                        HStack(spacing: Spacing.small) {
                            PackageLink(name: package.name)
                            if ProjectDependencies.looksUnused(package, imported: store.code.importedPackages) {
                                Tag(text: "Not imported").help("No Dart file imports it. Some packages work without that, so check before you remove it.")
                            }
                        }
                    }
                }
            }
        }
    }

    private func hasNewer(_ package: ProjectDependency) -> Bool {
        guard let latest = store.latest[package.name], let version = package.version else { return false }
        return PubClient.isNewer(latest, than: version) == true
    }

    private func search() {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        work?.cancel()
        (isSearching, problem) = (true, nil)
        work = Task {
            do {
                let new = try await PubClient().search(text)
                if !Task.isCancelled { (results, searched) = (new, text) }
            } catch {
                if !Task.isCancelled { problem = error.localizedDescription }
            }
            if !Task.isCancelled { isSearching = false }
        }
    }
}

private struct PackageLink: View {
    let name: String

    var body: some View {
        if let url = URL(string: "https://pub.dev/packages/\(name)") {
            Link(name, destination: url).foregroundStyle(.primary).lineLimit(1).help("Open on pub.dev")
        }
    }
}
