// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Observation

/// Which account each project uses. Read when the page opens, not in the background.
@MainActor
@Observable
final class IdentityStore {
    /// Projects that lie next to each other, such as everything for one client.
    struct Group: Identifiable {
        let folder: String
        let projects: [Project]

        var id: String { folder }
    }

    private static let expectedPreference = Preference(key: "identity.expected", defaultValue: [String: String]())
    private static let parallelChecks = 4

    private(set) var accounts = DeveloperAccounts()
    private(set) var groups: [Group] = []
    private(set) var identities: [Project.ID: ProjectIdentity] = [:]
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var problem: String?
    /// The email every project inside a folder should commit with, by folder.
    private(set) var expected: [String: String] { didSet { Self.expectedPreference.save(expected) } }

    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let reader = IdentityReader()

    init(settings: SettingsStore) {
        self.settings = settings
        expected = Self.expectedPreference.load()
    }

    var hasFolders: Bool { !settings.projectRoots.isEmpty }

    /// Every address in use, for choosing the expected one.
    var knownEmails: [String] {
        Set(identities.values.compactMap(\.email) + [accounts.gitEmail].compactMap(\.self) + expected.values).sorted()
    }

    var mismatchCount: Int { groups.flatMap(\.projects).count(where: isMismatch) }

    func expectedEmail(for project: Project) -> String? { expected[project.path.deletingLastPathComponent] }

    /// A repository that would commit with another address than its folder asks for.
    func isMismatch(_ project: Project) -> Bool {
        guard project.isRepository, let wanted = expectedEmail(for: project), let identity = identities[project.id] else { return false }
        return identity.email?.caseInsensitiveCompare(wanted) != .orderedSame
    }

    func setExpected(_ email: String?, forFolder folder: String) {
        let email = email?.trimmingCharacters(in: .whitespaces)
        expected[folder] = email?.isEmpty == false ? email : nil
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        async let foundAccounts = reader.accounts()
        // Only what has an account to show: a repository, or a Firebase project found below.
        let projects = await ProjectFinder(roots: settings.projectRoots).find()
        accounts = await foundAccounts

        var found: [Project.ID: ProjectIdentity] = [:]
        let reader = reader
        await withTaskGroup(of: (Project.ID, ProjectIdentity).self) { group in
            for (index, project) in projects.enumerated() {
                if index >= Self.parallelChecks, let result = await group.next() { found[result.0] = result.1 }
                if Task.isCancelled { return }
                group.addTask { (project.id, await reader.identity(of: project)) }
            }
            for await result in group { found[result.0] = result.1 }
        }
        guard !Task.isCancelled else { return }
        identities = found
        let shown = projects.filter { $0.isRepository || found[$0.id]?.firebaseProject != nil }
        groups = Dictionary(grouping: shown, by: \.path.deletingLastPathComponent)
            .map { Group(folder: $0.key, projects: $0.value) }
            .sorted { $0.folder.localizedStandardCompare($1.folder) == .orderedAscending }
        hasLoaded = true
    }

    /// Makes the repository commit with the address its folder asks for.
    func useExpectedEmail(in project: Project) async {
        guard let email = expectedEmail(for: project) else { return }
        do {
            try await reader.setEmail(email, inRepository: project.path)
            identities[project.id] = await reader.identity(of: project)
            problem = nil
            Toast.shared.show("\(project.name) now commits as \(email)")
        } catch {
            problem = error.localizedDescription
        }
    }
}

private extension String {
    var deletingLastPathComponent: String { (self as NSString).deletingLastPathComponent }
}
