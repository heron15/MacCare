// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Names of the variables in a `.env` file. Values are only checked for being empty and never kept.
public struct EnvFile: Sendable, Equatable {
    public struct Variable: Sendable, Equatable {
        public let name: String
        public let isEmpty: Bool
    }

    public let variables: [Variable]

    public init(parsing text: String) {
        var variables: [Variable] = []
        var lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)[...]
        while let line = lines.popFirst() {
            guard let match = line.firstMatch(of: /^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_.-]*)\s*=\s*(.*)$/) else { continue }
            var value = match.2
            // Text in quotes can go on for several lines, such as a private key.
            if let quote = value.first, "\"'`".contains(quote) {
                value = value.dropFirst()
                var isEmpty = value.first == quote
                while !Self.isClosed(value, by: quote), let next = lines.popFirst() {
                    value = next
                    isEmpty = false
                }
                variables.append(Variable(name: String(match.1), isEmpty: isEmpty))
            } else {
                let plain = value.hasPrefix("#") ? "" : value.trimmingCharacters(in: .whitespaces)
                variables.append(Variable(name: String(match.1), isEmpty: plain.isEmpty))
            }
        }
        // The last one counts when a name appears twice.
        var positions: [String: Int] = [:]
        self.variables = variables.reduce(into: []) { result, variable in
            if let index = positions[variable.name] { result[index] = variable } else {
                positions[variable.name] = result.count
                result.append(variable)
            }
        }
    }

    private static func isClosed(_ value: Substring, by quote: Character) -> Bool {
        var isEscaped = false
        for character in value {
            if character == quote, !isEscaped { return true }
            isEscaped = character == "\\" && !isEscaped && quote == "\""
        }
        return false
    }

    /// Files such as `.env`, `.env.local` and `.env.example` directly in a folder.
    public static func files(in folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
            .filter { $0 == ".env" || $0.hasPrefix(".env.") || $0.hasSuffix(".env") }
            .map { folder + "/" + $0 }
            .filter { var isFolder: ObjCBool = false; return FileManager.default.fileExists(atPath: $0, isDirectory: &isFolder) && !isFolder.boolValue }
            .sorted()
    }

    public static func read(_ path: String) async throws -> EnvFile {
        try await inBackground {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            guard data.count < 2_000_000 else { throw TextToolError("This file is too large to be an .env file.") }
            return EnvFile(parsing: String(decoding: data, as: UTF8.self))
        }
    }
}

public struct EnvComparison: Sendable, Equatable {
    public enum State: Int, Sendable, Comparable {
        case missing, empty, extra, present

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Row: Sendable, Equatable, Identifiable {
        public let name: String
        public let state: State
        public var id: String { name }
    }

    /// Problems first, each group in the order of the files.
    public let rows: [Row]

    /// `template` names what is needed, `file` is what the app really reads.
    public init(template: EnvFile, file: EnvFile) {
        let own = Dictionary(uniqueKeysWithValues: file.variables.map { ($0.name, $0) })
        let needed = Set(template.variables.map(\.name))
        let rows = template.variables.map { variable -> Row in
            guard let found = own[variable.name] else { return Row(name: variable.name, state: .missing) }
            return Row(name: variable.name, state: found.isEmpty ? .empty : .present)
        } + file.variables.filter { !needed.contains($0.name) }.map { Row(name: $0.name, state: .extra) }
        self.rows = rows.enumerated().sorted { ($0.element.state, $0.offset) < ($1.element.state, $1.offset) }.map(\.element)
    }

    public func count(_ state: State) -> Int { rows.count { $0.state == state } }

    /// Lines to paste into the file.
    public var missingLines: String { rows.filter { $0.state == .missing }.map { $0.name + "=" }.joined(separator: "\n") }
}
