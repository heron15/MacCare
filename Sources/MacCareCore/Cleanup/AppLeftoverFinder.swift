// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Security

/// What the signature of an app tells about its shared folders.
struct AppSignature: Sendable, Equatable {
    /// Of the developer, such as `4FG648TM2A`. Several of their apps have the same.
    var team: String?
    /// Folders in Group Containers that the app and its widgets and extensions may use.
    var groups: Set<String> = []

    static func read(_ path: String) -> AppSignature {
        let extensions = ((try? FileManager.default.contentsOfDirectory(atPath: path + "/Contents/PlugIns")) ?? []).filter { $0.hasSuffix(".appex") }
        var result = readOne(path)
        for name in extensions { result.groups.formUnion(readOne(path + "/Contents/PlugIns/" + name).groups) }
        return result
    }

    private static func readOne(_ path: String) -> AppSignature {
        var code: SecStaticCode?
        var information: CFDictionary?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let values = information as? [String: Any] else { return AppSignature() }
        let entitlements = values[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        return AppSignature(team: values[kSecCodeInfoTeamIdentifier as String] as? String, groups: Set(entitlements?["com.apple.security.application-groups"] as? [String] ?? []))
    }
}

/// Looks for everything an app keeps outside of itself. Reads only.
///
/// A file that carries the ID or exact name of the app surely belongs to it. Folders that only look like it are found
/// too, but marked, so the user decides.
struct AppLeftoverFinder {
    struct Match: Equatable {
        let path: String
        let isCertain: Bool
    }

    let homeDirectory: String
    /// The Library of all users.
    let systemLibrary: String
    var signature: (_ app: String) -> AppSignature = AppSignature.read

    /// `installed` are all apps, so files of another one are never taken.
    func matches(for app: InstalledApp, among installed: [InstalledApp]) -> [Match] {
        let others = installed.filter { $0.path != app.path }
        // A second copy of the app uses the same files.
        guard !others.contains(where: { $0.bundleID == app.bundleID }) else { return [] }
        let owner = Owner(app, others: others)

        let found = inLibrary(owner) + inSystemLibrary(owner) + groupContainers(owner) + makerFolders(owner) + hiddenFolders(owner)
        // The disk does not tell upper and lower case apart, so one folder can be found twice. The certain one stays.
        var seen: Set<String> = []
        return (found.filter(\.isCertain) + found.filter { !$0.isCertain }).filter { Self.isRealItem($0.path) && seen.insert($0.path.lowercased()).inserted }
    }

    // MARK: - Library

    private func inLibrary(_ owner: Owner) -> [Match] {
        let library = homeDirectory + "/Library"
        let id = owner.app.bundleID
        var certain = [
            "Application Support/\(id)", "Caches/\(id)", "Preferences/\(id).plist", "Saved Application State/\(id).savedState",
            "HTTPStorages/\(id)", "HTTPStorages/\(id).binarycookies", "WebKit/\(id)", "Logs/\(id)", "Containers/\(id)",
            "Application Scripts/\(id)", "Cookies/\(id).binarycookies", "LaunchAgents/\(id).plist",
        ]
        for name in owner.exactNames { certain += Self.nameFolders.map { "\($0)/\(name)" } }
        // Helpers of the app, such as `com.example.app.helper.plist`.
        for folder in ["Preferences", "Preferences/ByHost", "Caches", "LaunchAgents", "Application Scripts", "Containers"] {
            certain += Self.names(in: library + "/" + folder).filter { $0.hasPrefix(id + ".") && owner.owns($0) }.map { folder + "/" + $0 }
        }
        certain += launchFiles(in: library + "/LaunchAgents", of: owner).map { "LaunchAgents/" + $0 }

        // Such as `beekeeper-studio` for Beekeeper Studio.
        let similar = Self.nameFolders.flatMap { folder in
            Self.names(in: library + "/" + folder).filter { !Self.sharedNames.contains($0.lowercased()) && owner.looksLikeItsName($0) }.map { folder + "/" + $0 }
        }
        return certain.map { Match(path: library + "/" + $0, isCertain: true) } + similar.map { Match(path: library + "/" + $0, isCertain: false) }
    }

    /// Services and settings that an installer put there for all users.
    private func inSystemLibrary(_ owner: Owner) -> [Match] {
        guard !owner.isFromApple else { return [] }
        let helpers = Set(["LaunchServices", "LaunchDaemons"].flatMap { Self.names(in: owner.app.path + "/Contents/Library/" + $0) })
        var result: [Match] = []
        for folder in Self.nameFolders + ["Preferences", "LaunchAgents", "LaunchDaemons", "PrivilegedHelperTools"] {
            let path = systemLibrary + "/" + folder
            let started = folder.hasPrefix("Launch") ? Set(launchFiles(in: path, of: owner)) : []
            for name in Self.names(in: path) {
                let base = name.hasSuffix(".plist") ? String(name.dropLast(6)) : name
                if owner.owns(name) || started.contains(name) || helpers.contains(base) || helpers.contains(base + ".plist") {
                    result.append(Match(path: path + "/" + name, isCertain: true))
                } else if !Self.nameFolders.contains(folder), owner.isOfItsMakerAlone(name) {
                    result.append(Match(path: path + "/" + name, isCertain: false))
                } else if Self.nameFolders.contains(folder), !Self.sharedNames.contains(name.lowercased()), owner.looksLikeItsName(name) {
                    result.append(Match(path: path + "/" + name, isCertain: false))
                }
            }
        }
        return result
    }

    /// Files that tell macOS to start a program inside the app.
    private func launchFiles(in folder: String, of owner: Owner) -> [String] {
        Self.names(in: folder).filter { name in
            guard name.hasSuffix(".plist"), let data = FileManager.default.contents(atPath: folder + "/" + name),
                  let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return false }
            let program = list["Program"] as? String ?? (list["ProgramArguments"] as? [String])?.first
            return program?.hasPrefix(owner.app.path + "/") == true
        }
    }

    // MARK: - Shared folders

    private func groupContainers(_ owner: Owner) -> [Match] {
        let folder = homeDirectory + "/Library/Group Containers"
        let names = Self.names(in: folder)
        guard !names.isEmpty else { return [] }
        let own = signature(owner.app.path)
        var result: [Match] = []
        var unsure: [String] = []
        for name in names {
            let bare = Self.withoutPrefix(name, team: own.team)
            if owner.owns(bare) {
                result.append(Match(path: folder + "/" + name, isCertain: true))
            } else if owner.isFromApple || !bare.hasPrefix("com.apple."), !owner.isOfOtherApp(bare),
                      own.groups.contains(name) || own.team.map({ name.hasPrefix($0 + ".") }) == true {
                unsure.append(name)
            }
        }
        guard !unsure.isEmpty else { return result }
        // Reading all other signatures takes a moment, so it is only done when it matters.
        let others = owner.others.map { signature($0.path) }
        result += unsure.filter { name in
            !others.contains { $0.groups.contains(name) || (!own.groups.contains(name) && $0.team != nil && $0.team == own.team) }
        }.map { Match(path: folder + "/" + $0, isCertain: false) }
        return result
    }

    /// `4FG648TM2A.group.com.example.app` is `com.example.app`.
    private static func withoutPrefix(_ name: String, team: String?) -> String {
        var name = Substring(name)
        if let team, name.hasPrefix(team + ".") { name = name.dropFirst(team.count + 1) }
        if name.hasPrefix("group.") { name = name.dropFirst(6) }
        return String(name)
    }

    /// Such as `Google/Chrome`. Only the folder of the app is taken, never the one of the maker.
    private func makerFolders(_ owner: Owner) -> [Match] {
        guard !owner.isFromApple else { return [] }
        return Self.nameFolders.flatMap { folder -> [Match] in
            let path = homeDirectory + "/Library/" + folder
            return Self.names(in: path).filter(owner.isMaker).flatMap { maker in
                Self.names(in: path + "/" + maker).filter { owner.looksLikeItsName(Self.withoutVersion($0)) }.map { Match(path: "\(path)/\(maker)/\($0)", isCertain: false) }
            }
        }
    }

    /// `AndroidStudio2026.1.3` is `AndroidStudio`.
    private static func withoutVersion(_ name: String) -> String {
        let end = name.lastIndex { !$0.isNumber && $0 != "." }
        return end.map { String(name[...$0]) } ?? name
    }

    /// Such as `~/.vscode`. Command line tools use these too.
    private func hiddenFolders(_ owner: Owner) -> [Match] {
        guard !owner.isFromApple else { return [] }
        let hidden = Self.names(in: homeDirectory).filter { $0.hasPrefix(".") && !Self.protectedNames.contains($0.dropFirst().lowercased()) && owner.looksLikeItsName(String($0.dropFirst())) }
        let inside = [".config", ".cache", ".local/share", ".local/state"].flatMap { folder in
            Self.names(in: homeDirectory + "/" + folder).filter { !Self.protectedNames.contains($0.lowercased()) && owner.looksLikeItsName($0) }.map { folder + "/" + $0 }
        }
        return (hidden + inside).map { Match(path: homeDirectory + "/" + $0, isCertain: false) }
    }

    // MARK: - Parts

    /// Folders in a Library where apps use their name.
    private static let nameFolders = ["Application Support", "Caches", "Logs"]
    /// Names that several apps of one maker share.
    private static let sharedNames: Set<String> = ["google", "microsoft", "adobe", "apple", "jetbrains", "mozilla", "steam", "electron", "java", "python", "node"]
    /// Keys, accounts and settings that no app owns alone.
    private static let protectedNames: Set<String> = ["ssh", "gnupg", "config", "local", "cache", "trash", "aws", "kube", "git", "gitconfig", "npm", "profile", "terminal"]

    private static func names(in folder: String) -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] }

    private static func isRealItem(_ path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && info.st_mode & S_IFMT != S_IFLNK
    }

    /// The names of the app, and which of them other apps also have.
    private struct Owner {
        let app: InstalledApp
        let others: [InstalledApp]
        let isFromApple: Bool
        /// As the app writes them. Empty for apps of Apple, which share folders with macOS.
        let exactNames: [String]
        private let looseNames: Set<String>
        private let maker: Set<String>

        init(_ app: InstalledApp, others: [InstalledApp]) {
            self.app = app
            self.others = others
            isFromApple = app.bundleID.hasPrefix("com.apple.")
            let otherNames = Set(others.flatMap { [$0.name, $0.ownName].compactMap(\.self) }.map { $0.lowercased() })
            var exact: [String] = []
            if !isFromApple {
                for name in [app.name, app.ownName].compactMap(\.self) where !exact.contains(name) {
                    let lowercased = name.lowercased()
                    if AppUninstaller.isPlainName(name), name.count >= 3, !AppLeftoverFinder.sharedNames.contains(lowercased), !otherNames.contains(lowercased) { exact.append(name) }
                }
            }
            exactNames = exact
            maker = Self.maker(of: app)
            looseNames = isFromApple ? [] : Self.looseNames(of: app).subtracting(others.flatMap(Self.looseNames))
        }

        /// Whether the ID stands in the name. A longer ID can also be another app, which keeps its files.
        func owns(_ name: String) -> Bool {
            (name == app.bundleID || name.hasPrefix(app.bundleID + ".")) && !isOfOtherApp(name)
        }

        func isOfOtherApp(_ name: String) -> Bool {
            // An ID that is the beginning of this one belongs to a parent app, and does not take the files of this one.
            others.contains { other in (name == other.bundleID || name.hasPrefix(other.bundleID + ".")) && !app.bundleID.hasPrefix(other.bundleID + ".") }
        }

        /// `com.docker.socket` next to Docker, when no other app of the same maker is installed.
        func isOfItsMakerAlone(_ name: String) -> Bool {
            let parts = app.bundleID.split(separator: ".")
            guard parts.count >= 3, !["github", "gitlab", "sourceforge"].contains(parts[1].lowercased()) else { return false }
            let prefix = parts.prefix(2).joined(separator: ".") + "."
            return name.hasPrefix(prefix) && !others.contains { $0.bundleID.hasPrefix(prefix) }
        }

        func looksLikeItsName(_ name: String) -> Bool { looseNames.contains(Self.plain(name)) }
        func isMaker(_ name: String) -> Bool { maker.contains(Self.plain(name)) }

        private static func plain(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }

        /// `com.google.Chrome` is made by `google`.
        private static func maker(of app: InstalledApp) -> Set<String> {
            let parts = app.bundleID.split(separator: ".").map(String.init)
            guard parts.count >= 3 else { return [] }
            let name = plain(parts[1])
            return [name, name + "software"]
        }

        /// Without spaces and signs: `googlechrome` and `chrome` for Google Chrome.
        private static func looseNames(of app: InstalledApp) -> Set<String> {
            let general: Set<String> = ["app", "desktop", "mac", "macos", "osx", "client", "browser", "helper", "main", "studio", "editor", "player", "launcher"]
            let last = app.bundleID.split(separator: ".").last.map(String.init) ?? ""
            var names = Set([app.name, app.ownName, last].compactMap(\.self).map(plain))
            for maker in maker(of: app) { names.formUnion(names.filter { $0.hasPrefix(maker) }.map { String($0.dropFirst(maker.count)) }) }
            return names.filter { $0.count >= 3 && !general.contains($0) && !AppLeftoverFinder.sharedNames.contains($0) }
        }
    }
}
