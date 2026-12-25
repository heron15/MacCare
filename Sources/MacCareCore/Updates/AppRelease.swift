// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A version such as `1.2.0`. A missing part counts as zero, so `1.2` equals `1.2.0`.
public struct AppVersion: Sendable, Hashable, Comparable, CustomStringConvertible {
    let parts: [Int]

    /// Accepts `1.2.0` and the tag `v1.2.0`.
    public init?(_ text: String) {
        let fields = text.trimmingCharacters(in: .whitespaces).trimmingPrefix("v").split(separator: ".", omittingEmptySubsequences: false)
        var parts = fields.compactMap { field in field.allSatisfy(\.isNumber) ? Int(field) : nil }
        guard !parts.isEmpty, parts.count == fields.count, parts.count <= 4 else { return nil }
        while parts.count > 1, parts.last == 0 { parts.removeLast() }
        self.parts = parts
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) {
            let (left, right) = (index < lhs.parts.count ? lhs.parts[index] : 0, index < rhs.parts.count ? rhs.parts[index] : 0)
            if left != right { return left < right }
        }
        return false
    }

    public var description: String { (parts + Array(repeating: 0, count: max(0, 3 - parts.count))).map(String.init).joined(separator: ".") }
}

/// A published version of the app.
public struct AppRelease: Sendable, Equatable {
    public let version: AppVersion
    /// What changed, as written for the release.
    public let notes: String
    /// Its page in the browser.
    public let page: URL
    /// The app as a zip file, and the signature of that file. Both are missing in versions from before the app could update itself.
    let archive: URL?
    let signature: URL?

    /// Without a signature the app cannot tell that the download is genuine, so the user installs it by hand.
    public var canInstallItself: Bool { archive != nil && signature != nil }
}

public enum UpdateError: LocalizedError, Equatable {
    case unreadable
    case notGenuine
    case damaged
    case moved
    case notReplaceable(String)
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .unreadable: "The list of versions could not be read. Try again later."
        case .notGenuine: "The download is not signed by the developer of this app, so it was not installed."
        case .damaged: "The download is damaged. Try again."
        case .moved: "Move MacCare to the Applications folder first, then open it from there."
        case let .notReplaceable(folder): "MacCare cannot change \(folder). Download the new version and replace the app yourself."
        case let .failed(message): message
        }
    }
}

/// Reads the newest version from the project's releases on GitHub.
public struct UpdateFeed: Sendable {
    let address: URL
    let archiveName: String

    /// `repository` is `owner/name`. A zip file is used, because it can be unpacked without opening a disk image.
    public init(repository: String, archiveName: String = "MacCare.zip") {
        address = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        self.archiveName = archiveName
    }

    /// Nil when nothing is published yet.
    public func latest() async throws -> AppRelease? {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MacCare", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard status == 200 else { throw UpdateError.unreadable }
        return try Self.parse(data, archiveName: archiveName)
    }

    static func parse(_ data: Data, archiveName: String) throws -> AppRelease {
        struct Release: Decodable {
            struct Asset: Decodable {
                let name: String
                let browser_download_url: URL
            }

            let tag_name: String
            let body: String?
            let html_url: URL
            let assets: [Asset]
        }
        guard let release = try? JSONDecoder().decode(Release.self, from: data), let version = AppVersion(release.tag_name) else { throw UpdateError.unreadable }
        func asset(_ name: String) -> URL? {
            // Only encrypted downloads from GitHub itself are accepted.
            release.assets.first { $0.name == name }.map(\.browser_download_url).flatMap { $0.scheme == "https" && $0.host() == "github.com" ? $0 : nil }
        }
        return AppRelease(version: version, notes: release.body ?? "", page: release.html_url, archive: asset(archiveName), signature: asset(archiveName + ".sig"))
    }
}
