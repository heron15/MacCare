// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct IdentityView: View {
    @Environment(IdentityStore.self) private var store

    var body: some View {
        List {
            if store.hasLoaded {
                Section("Signed in on this Mac") { AccountRows(accounts: store.accounts) }
                if let problem = store.problem { ProblemLabel(text: problem) }
            }
            ForEach(store.groups) { group in
                Section {
                    ForEach(group.projects) { IdentityRow(project: $0) }
                } header: {
                    GroupHeader(folder: group.folder)
                }
            }
        }
        .overlay {
            if !store.hasLoaded {
                ProgressView("Reading your projects…")
            } else if store.groups.isEmpty {
                ContentUnavailableView {
                    Label("No repositories found", systemImage: "person.badge.key")
                } description: {
                    Text(store.hasFolders ? "The folders in Settings contain no Git repositories." : "Add the folder that contains your projects.")
                } actions: {
                    SettingsLink { Text("Choose Folders…") }
                }
            }
        }
        .toolbar { Button("Refresh", systemImage: "arrow.clockwise") { Task { await store.load() } }.disabled(store.isLoading) }
        .task { await store.load() }
    }
}

private struct AccountRows: View {
    let accounts: DeveloperAccounts

    var body: some View {
        row("Git", [accounts.gitName, accounts.gitEmail].compactMap(\.self).joined(separator: " · "))
        row("GitHub", accounts.gitHubUser)
        row("Firebase", accounts.firebaseEmail)
        row("Google Cloud", accounts.googleCloudAccount)
    }

    private func row(_ title: String, _ value: String?) -> some View {
        LabeledContent(title) {
            if let value, !value.isEmpty {
                Text(value).textSelection(.enabled)
            } else {
                Text("Not set").foregroundStyle(.tertiary)
            }
        }
    }
}

/// Folder name and the address its projects should use.
private struct GroupHeader: View {
    let folder: String
    @Environment(IdentityStore.self) private var store
    @State private var isTyping = false
    @State private var typed = ""

    var body: some View {
        HStack {
            Text(Format.homeRelative(folder)).lineLimit(1).truncationMode(.head)
            Spacer()
            Menu(store.expected[folder].map { "Should use \($0)" } ?? "No rule") {
                ForEach(store.knownEmails, id: \.self) { email in
                    Button(email) { store.setExpected(email, forFolder: folder) }
                }
                Button("Other…") {
                    typed = store.expected[folder] ?? ""
                    isTyping = true
                }
                if store.expected[folder] != nil {
                    Divider()
                    Button("No Rule") { store.setExpected(nil, forFolder: folder) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("The email every repository in this folder should commit with")
        }
        .padding(.vertical, 2)
        .alert("Email for this folder", isPresented: $isTyping) {
            TextField("name@example.com", text: $typed)
            Button("Save") { store.setExpected(typed, forFolder: folder) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Repositories in \(folder.lastPathComponent) that commit with another address are marked.")
        }
    }
}

private struct IdentityRow: View {
    let project: Project
    @Environment(IdentityStore.self) private var store

    var body: some View {
        let identity = store.identities[project.id] ?? ProjectIdentity()
        let isMismatch = store.isMismatch(project)
        HStack(spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: Spacing.small) {
                    Text(project.name).font(.body.weight(.medium)).lineLimit(1)
                    if let firebase = identity.firebaseProject { Tag(text: "Firebase: \(firebase)") }
                }
                if let remote = identity.remote {
                    Text(remote).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                } else if project.isRepository {
                    Text("Not on a server").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Spacing.small)
            if project.isRepository {
                if isMismatch, let wanted = store.expectedEmail(for: project) {
                    Button("Use \(wanted)") { Task { await store.useExpectedEmail(in: project) } }.controlSize(.small)
                }
                Label {
                    Text(identity.email ?? "No email").textSelection(.enabled)
                } icon: {
                    if isMismatch { Image(systemName: Status.serious.symbol).foregroundStyle(Status.serious.color) }
                }
                .font(.callout)
                .foregroundStyle(isMismatch ? .primary : .secondary)
                .help(isMismatch ? "Commits here use another address than this folder should" : "Commits here use this address")
            }
        }
        .padding(.vertical, 3)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .contextMenu {
            if let email = identity.email { Button("Copy Email") { Pasteboard.copy(email) } }
            if let remote = identity.remote { Button("Copy Server Address") { Pasteboard.copy(remote) } }
            Button("Copy Path") { Pasteboard.copy(project.path) }
        }
    }
}

private extension String {
    var lastPathComponent: String { (self as NSString).lastPathComponent }
}
