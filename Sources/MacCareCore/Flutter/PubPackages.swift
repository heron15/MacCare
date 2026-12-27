// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A package that a Flutter project names in its `pubspec.yaml`.
public struct ProjectDependency: Sendable, Equatable, Identifiable {
    public let name: String
    /// Such as `^6.1.5`. Nil for a package from Git, a folder or Flutter itself.
    public let version: String?
    public let isForDevelopment: Bool

    public var id: String { name }
}

/// A package on pub.dev.
public struct PubPackage: Sendable, Equatable, Identifiable {
    public let name: String
    public var summary = ""
    public var version = ""
    public var likes: Int?
    public var downloads: Int?

    public var id: String { name }
}

public enum ProjectDependencies {
    public static func read(_ project: String) async -> [ProjectDependency] {
        (try? await inBackground { parse(try String(contentsOfFile: project + "/pubspec.yaml", encoding: .utf8)) }) ?? []
    }

    /// Parts of the Flutter SDK are left out, because they cannot be removed or updated on their own.
    static func parse(_ text: String) -> [ProjectDependency] {
        var result: [ProjectDependency] = []
        var section: Bool?
        var pending: String?
        func flush() {
            if let name = pending, let section { result.append(ProjectDependency(name: name, version: nil, isForDevelopment: section)) }
            pending = nil
        }
        for line in text.split(whereSeparator: \.isNewline) where line.firstMatch(of: /^\s*(#|$)/) == nil {
            if line.first != " " {
                flush()
                section = line.hasPrefix("dependencies:") ? false : line.hasPrefix("dev_dependencies:") ? true : nil
            } else if let isForDevelopment = section, let match = line.firstMatch(of: /^  ([a-z0-9_]+):\s*["']?([^"'#]*)/) {
                flush()
                let version = match.output.2.trimmingCharacters(in: .whitespaces)
                if version.isEmpty { pending = String(match.output.1) } else { result.append(ProjectDependency(name: String(match.output.1), version: version, isForDevelopment: isForDevelopment)) }
            } else if line.contains("sdk:") {
                pending = nil
            }
        }
        flush()
        return result
    }

    /// Whether no Dart file imports it. Some packages work without that, so this is only a hint.
    public static func looksUnused(_ dependency: ProjectDependency, imported: Set<String>) -> Bool {
        let worksWithoutImport = ["cupertino_icons", "flutter_native_splash", "flutter_launcher_icons"].contains(dependency.name)
            // The part of a plugin for one platform.
            || dependency.name.contains(/_(android|ios|web|macos|windows|linux|storekit|foundation|darwin)$/)
        return !dependency.isForDevelopment && !worksWithoutImport && !imported.contains(dependency.name)
    }

    public static func isValidName(_ name: String) -> Bool { name.wholeMatch(of: /[a-z_][a-z0-9_]{0,63}/) != nil }

    /// Commands for Terminal, so Flutter picks a version that fits and the user sees what it says.
    public static func addCommand(_ name: String, forDevelopment: Bool) -> String? {
        isValidName(name) ? "flutter pub add \(forDevelopment ? "dev:" : "")\(name)" : nil
    }

    public static func removeCommand(_ names: [String]) -> String? {
        !names.isEmpty && names.allSatisfy(isValidName) ? "flutter pub remove \(names.joined(separator: " "))" : nil
    }
}

/// Searches pub.dev. Sends only the search words.
public struct PubClient: Sendable {
    public init() {}

    public func search(_ words: String) async throws -> [PubPackage] {
        struct Answer: Decodable {
            struct Package: Decodable { let package: String }
            let packages: [Package]
        }
        let words = words.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = URLComponents(string: "https://pub.dev/api/search")!
        parts.queryItems = [URLQueryItem(name: "q", value: words)]
        guard !words.isEmpty, let url = parts.url else { return [] }
        let names = try JSONDecoder().decode(Answer.self, from: await data(url)).packages.map(\.package).filter(ProjectDependencies.isValidName)
        return await packages(Array(names.prefix(12)), withScore: true)
    }

    /// Details in the order of the names. A package that does not answer keeps only its name.
    public func packages(_ names: [String], withScore: Bool) async -> [PubPackage] {
        await withTaskGroup(of: PubPackage.self) { group in
            var found: [String: PubPackage] = [:]
            for (index, name) in names.enumerated() {
                if index >= 6, let package = await group.next() { found[package.name] = package }
                group.addTask { await package(name, withScore: withScore) }
            }
            for await package in group { found[package.name] = package }
            return names.compactMap { found[$0] }
        }
    }

    private func package(_ name: String, withScore: Bool) async -> PubPackage {
        struct Details: Decodable {
            struct Latest: Decodable {
                struct Pubspec: Decodable { let description: String? }
                let version: String
                let pubspec: Pubspec
            }
            let latest: Latest
        }
        struct Score: Decodable { let likeCount: Int?, downloadCount30Days: Int? }
        var package = PubPackage(name: name)
        guard let url = URL(string: "https://pub.dev/api/packages/\(name)"), let details = try? JSONDecoder().decode(Details.self, from: await data(url)) else { return package }
        package.version = details.latest.version
        package.summary = (details.latest.pubspec.description ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if withScore, let score = try? JSONDecoder().decode(Score.self, from: await data(url.appending(path: "score"))) {
            (package.likes, package.downloads) = (score.likeCount, score.downloadCount30Days)
        }
        return package
    }

    /// Whether `^6.1.5` leaves out `7.0.0`. Nil when one of them is written in another way.
    public static func isNewer(_ latest: String, than constraint: String) -> Bool? {
        func numbers(_ text: String) -> [Int]? {
            text.firstMatch(of: /^\^?(\d+)\.(\d+)\.(\d+)/).map { [Int($0.output.1) ?? 0, Int($0.output.2) ?? 0, Int($0.output.3) ?? 0] }
        }
        guard let new = numbers(latest), let old = numbers(constraint) else { return nil }
        return old.lexicographicallyPrecedes(new)
    }

    private func data(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("MacCare (macOS app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await Self.session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw TextToolError("pub.dev answered with error \(status).") }
        return data
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}
