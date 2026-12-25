// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The version of a Flutter app, such as `1.4.2+37`. The number after the plus is the build number the stores count.
public struct PubspecVersion: Sendable, Equatable, CustomStringConvertible {
    public enum Part: Sendable, CaseIterable {
        case major, minor, patch, build
    }

    public var major: Int
    public var minor: Int
    public var patch: Int
    public var build: Int?

    public init?(_ text: String) {
        guard let match = text.wholeMatch(of: /(\d{1,9})\.(\d{1,9})\.(\d{1,9})(?:\+(\d{1,9}))?/),
              let major = Int(match.output.1), let minor = Int(match.output.2), let patch = Int(match.output.3) else { return nil }
        (self.major, self.minor, self.patch) = (major, minor, patch)
        build = match.output.4.flatMap { Int($0) }
    }

    /// The next version. Every store wants a higher build number for each upload, so it always goes up with the version.
    public func raised(_ part: Part) -> PubspecVersion {
        var next = self
        switch part {
        case .major: (next.major, next.minor, next.patch) = (major + 1, 0, 0)
        case .minor: (next.minor, next.patch) = (minor + 1, 0)
        case .patch: next.patch = patch + 1
        case .build: break
        }
        next.build = (build ?? 0) + 1
        return next
    }

    public var description: String { "\(major).\(minor).\(patch)" + (build.map { "+\($0)" } ?? "") }
}

/// Reads and changes the `version:` line of a `pubspec.yaml`. Everything else in the file stays as it is.
public enum Pubspec {
    /// The line with its start, the version and whatever follows it, such as a comment.
    private static var versionLine: Regex<(Substring, Substring, Substring, Substring)> {
        /(?m)^(version:[ \t]*["']?)(\d+\.\d+\.\d+(?:\+\d+)?)(["']?[ \t]*(?:#.*)?)$/
    }

    static func version(in text: String) -> PubspecVersion? {
        text.firstMatch(of: versionLine).flatMap { PubspecVersion(String($0.output.2)) }
    }

    static func name(in text: String) -> String? {
        text.firstMatch(of: /(?m)^name:[ \t]*["']?([A-Za-z0-9_]+)/).map { String($0.output.1) }
    }

    /// Nil when the file has no version line this can read.
    static func replacingVersion(in text: String, with version: PubspecVersion) -> String? {
        guard let match = text.firstMatch(of: versionLine) else { return nil }
        return text.replacingCharacters(in: match.range, with: match.output.1 + version.description + match.output.3)
    }

    /// Writes the next version into the file and returns it.
    static func raise(_ part: PubspecVersion.Part, inFolder folder: String) throws -> PubspecVersion {
        let file = URL(fileURLWithPath: folder + "/pubspec.yaml")
        let text = try String(contentsOf: file, encoding: .utf8)
        guard let next = version(in: text)?.raised(part), let changed = replacingVersion(in: text, with: next) else {
            throw TextToolError("The version in pubspec.yaml must look like 1.0.0+1.")
        }
        try changed.write(to: file, atomically: true, encoding: .utf8)
        return next
    }
}
