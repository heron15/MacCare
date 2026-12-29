// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A file or folder that can get a new name.
public struct RenameItem: Sendable, Equatable, Identifiable {
    public let path: String
    public let isFolder: Bool
    /// Where it is below the listed folder, such as `Anime/2016`. Nil when it is directly in it.
    public let subfolder: String?
    public let created: Date
    /// The part of the name that rules can change.
    public let baseName: String
    /// With its dot, such as `.mp4`. Empty for folders. Never changes.
    public let fileExtension: String

    public var id: String { path }
    public var name: String { baseName + fileExtension }
    public var folder: String { path.deletingLastPathComponent }

    public init(path: String, isFolder: Bool, subfolder: String? = nil, created: Date = .distantPast) {
        self.path = path
        self.created = created
        self.subfolder = subfolder
        self.isFolder = isFolder
        let name = path.lastPathComponent
        // What follows the last dot of a folder is part of its name, as in `Dark.2017`.
        fileExtension = isFolder ? "" : Self.fileExtension(of: name)
        baseName = String(name.dropLast(fileExtension.count))
    }

    private static func fileExtension(of name: String) -> String {
        let last = (name as NSString).pathExtension
        guard !last.isEmpty else { return "" }
        let rest = (name as NSString).deletingPathExtension
        // `backup.tar.gz` has two that belong together.
        let isArchive = (rest as NSString).pathExtension.lowercased() == "tar"
        return isArchive ? String(rest.suffix(4)) + "." + last : "." + last
    }
}

public struct RenameChange: Sendable, Equatable {
    public enum Problem: Sendable, Equatable {
        case nothingLeft, hidden, nameTaken
    }

    public let item: RenameItem
    public let newBaseName: String
    /// Set when the item keeps its name.
    public fileprivate(set) var problem: Problem?

    /// Always ends with the extension the file already has.
    public var newName: String { newBaseName + item.fileExtension }

    fileprivate init(item: RenameItem, newBaseName: String) {
        self.item = item
        self.newBaseName = newBaseName
        if newBaseName.allSatisfy(\.isWhitespace) {
            problem = .nothingLeft
        } else if newBaseName.hasPrefix(".") {
            problem = .hidden
        }
    }
}

/// What the rules or the numbering would do to the selected items. Changes nothing on disk.
public struct RenamePlan: Sendable {
    /// Only items whose name would be different.
    public let changes: [RenameItem.ID: RenameChange]
    /// How many selected items each rule found its text in.
    public let matches: [RenameRule.ID: Int]
    /// The changes that can be carried out, in the order of the list.
    public let ready: [RenameChange]

    public init() { self.init(items: [], selection: [], rules: [], options: RenameOptions()) }

    public init(items: [RenameItem], selection: Set<RenameItem.ID>, rules: [RenameRule], options: RenameOptions) {
        let formatter = RenameFormatter(rules: rules, options: options)
        var matches: [RenameRule.ID: Int] = [:]
        var found: [RenameChange] = []
        for item in items where selection.contains(item.id) {
            let result = formatter.format(item.baseName)
            for rule in result.matched { matches[rule, default: 0] += 1 }
            if result.name != item.baseName { found.append(RenameChange(item: item, newBaseName: result.name)) }
        }

        self.init(items: items, found: found, matches: matches)
    }

    /// Numbers the selected items in the order of the list.
    public init(items: [RenameItem], selection: Set<RenameItem.ID>, numbering: RenameNumbering) {
        let chosen = numbering.isUsable ? items.filter { selection.contains($0.id) && (numbering.includesFolders || !$0.isFolder) } : []
        let found = chosen.enumerated().map { RenameChange(item: $1, newBaseName: numbering.baseName(numbering.start + $0)) }
        self.init(items: items, found: found.filter { $0.newBaseName != $0.item.baseName }, matches: [:])
    }

    private init(items: [RenameItem], found: [RenameChange], matches: [RenameRule.ID: Int]) {
        var found = found
        let owners = Dictionary(items.map { (Self.key($0.folder, $0.name), $0.id) }) { first, _ in first }
        let keys = found.map { Self.key($0.item.folder, $0.newName) }
        let wanted = Dictionary(keys.map { ($0, 1) }, uniquingKeysWith: +)
        for index in found.indices where found[index].problem == nil && wanted[keys[index], default: 0] > 1 { found[index].problem = .nameTaken }

        // The name of another item is only free when that item gets a new one. An item that has to keep its name can
        // block the next, so this goes on until nothing changes.
        var leaving = Set(found.filter { $0.problem == nil }.map(\.item.id))
        var isSettled = false
        while !isSettled {
            isSettled = true
            for index in found.indices where found[index].problem == nil {
                guard let owner = owners[keys[index]], owner != found[index].item.id, !leaving.contains(owner) else { continue }
                found[index].problem = .nameTaken
                leaving.remove(found[index].item.id)
                isSettled = false
            }
        }

        self.matches = matches
        changes = Dictionary(found.map { ($0.item.id, $0) }) { first, _ in first }
        ready = found.filter { $0.problem == nil }
    }

    /// Most disks see `Dark.mkv` and `dark.mkv` as the same name.
    static func key(_ folder: String, _ name: String) -> String {
        folder + "/" + name.precomposedStringWithCanonicalMapping.lowercased()
    }
}
