// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Who a project commits as, and where it is pushed and deployed.
public struct ProjectIdentity: Sendable, Equatable {
    public var name: String?
    public var email: String?
    /// Such as `github.com/owner/repository`. A password inside the address is left out.
    public var remote: String?
    /// The Firebase project that `firebase deploy` would use.
    public var firebaseProject: String?

    public init() {}
}

/// The accounts the command line tools on this Mac are signed in with.
public struct DeveloperAccounts: Sendable, Equatable {
    public var gitName: String?
    public var gitEmail: String?
    public var gitHubUser: String?
    public var firebaseEmail: String?
    public var googleCloudAccount: String?

    public init() {}
}

/// Reads names and addresses from the settings of Git, GitHub, Firebase and Google Cloud.
/// Those files also hold login tokens, which are never returned, shown or kept.
public struct IdentityReader: Sendable {
    let homeDirectory: String
    let git: String?

    public init() { self.init(homeDirectory: NSHomeDirectory(), git: GitClient().executable) }

    init(homeDirectory: String, git: String?) {
        self.homeDirectory = homeDirectory
        self.git = git
    }

    // MARK: - Projects

    public func identity(of project: Project) async -> ProjectIdentity {
        (try? await inBackground { read(project) }) ?? ProjectIdentity()
    }

    func read(_ project: Project) -> ProjectIdentity {
        var identity = ProjectIdentity()
        if project.isRepository {
            let settings = gitSettings(["-C", project.path, "config", "--get-regexp", #"^(user\.name|user\.email|remote\.origin\.url)$"#])
            identity.name = settings["user.name"]
            identity.email = settings["user.email"]
            identity.remote = settings["remote.origin.url"].flatMap(Self.remoteName)
        }
        let active = firebaseSettings()?["activeProjects"] as? [String: String] ?? [:]
        identity.firebaseProject = ([project.path] + project.packages.map(\.path)).lazy.compactMap { folder in
            Self.firebaseProject(inFolder: folder, active: active[folder])
        }.first
        return identity
    }

    /// Sets the address for this repository only. Other projects keep theirs.
    public func setEmail(_ email: String, inRepository path: String) async throws {
        guard let git else { throw TextToolError("Git is not installed.") }
        guard email.wholeMatch(of: /[^\s@-][^\s@]*@[^\s@]+/) != nil else { throw TextToolError("This is not an email address.") }
        try await inBackground { _ = try CommandRunner.run(git, ["-C", path, "config", "--local", "user.email", email], timeout: 20) }
    }

    // MARK: - Accounts

    public func accounts() async -> DeveloperAccounts {
        (try? await inBackground { readAccounts() }) ?? DeveloperAccounts()
    }

    func readAccounts() -> DeveloperAccounts {
        var accounts = DeveloperAccounts()
        let settings = gitSettings(["config", "--global", "--get-regexp", #"^user\.(name|email)$"#])
        accounts.gitName = settings["user.name"]
        accounts.gitEmail = settings["user.email"]
        accounts.gitHubUser = text(".config/gh/hosts.yml").flatMap(Self.gitHubUser)
        accounts.firebaseEmail = (firebaseSettings()?["user"] as? [String: Any])?["email"] as? String
        let configuration = text(".config/gcloud/active_config")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "default"
        if configuration.wholeMatch(of: /[A-Za-z0-9_-]+/) != nil {
            accounts.googleCloudAccount = text(".config/gcloud/configurations/config_\(configuration)").flatMap(Self.googleCloudAccount)
        }
        return accounts
    }

    // MARK: - Reading

    /// Lines such as `user.email me@example.com`, by their key.
    private func gitSettings(_ arguments: [String]) -> [String: String] {
        // Git fails when no setting matches, which simply means there is none.
        guard let git, let output = try? CommandRunner.run(git, ["--no-optional-locks", "-c", "core.fsmonitor=false"] + arguments, timeout: 20) else { return [:] }
        var settings: [String: String] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1)
            if parts.count == 2 { settings[parts[0].lowercased()] = String(parts[1]) }
        }
        return settings
    }

    private func text(_ relativePath: String) -> String? {
        try? String(contentsOfFile: homeDirectory + "/" + relativePath, encoding: .utf8)
    }

    private func firebaseSettings() -> [String: Any]? {
        guard let data = FileManager.default.contents(atPath: homeDirectory + "/.config/configstore/firebase-tools.json") else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// `.firebaserc` names the projects. `active` is the one chosen with `firebase use`, as a name or an alias.
    static func firebaseProject(inFolder folder: String, active: String?) -> String? {
        guard let data = FileManager.default.contents(atPath: folder + "/.firebaserc"),
              let projects = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["projects"] as? [String: String] else { return active }
        return active.map { projects[$0] ?? $0 } ?? projects["default"]
    }

    /// `git@github.com:owner/repo.git` and `https://token@github.com/owner/repo.git` both become `github.com/owner/repo`.
    static func remoteName(_ address: String) -> String? {
        var text = address.trimmingCharacters(in: .whitespaces)
        if let scheme = text.firstRange(of: "://") {
            text = String(text[scheme.upperBound...])
        } else if let colon = text.firstIndex(of: ":"), !text[..<colon].contains("/") {
            // The short form `user@host:path`.
            text.replaceSubrange(colon...colon, with: "/")
        }
        if let at = text.firstIndex(of: "@"), !text[..<at].contains("/") { text = String(text[text.index(after: at)...]) }
        if text.hasSuffix(".git") { text.removeLast(4) }
        return text.isEmpty ? nil : text
    }

    /// The account of github.com in the settings file of GitHub's `gh`.
    static func gitHubUser(inHosts text: String) -> String? {
        var isGitHub = false
        for line in text.split(separator: "\n") {
            if !line.hasPrefix(" "), !line.hasPrefix("\t") {
                isGitHub = line.trimmingCharacters(in: .whitespaces) == "github.com:"
            } else if isGitHub, let match = line.wholeMatch(of: /\s+user:\s*(\S+)\s*/) {
                return String(match.output.1)
            }
        }
        return nil
    }

    static func googleCloudAccount(inConfiguration text: String) -> String? {
        text.split(separator: "\n").lazy.compactMap { $0.wholeMatch(of: /\s*account\s*=\s*(\S+)\s*/) }.first.map { String($0.output.1) }
    }
}
