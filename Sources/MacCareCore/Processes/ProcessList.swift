// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Which processes to show, by whether they can be stopped.
public enum ProcessAccess: String, Sendable, CaseIterable, Identifiable {
    case quittable, locked, all

    public var id: Self { self }

    func includes(_ group: ProcessGroup) -> Bool {
        switch self {
        case .quittable: !group.protection.isProtected
        case .locked: group.protection.isProtected
        case .all: true
        }
    }
}

public struct ProcessFilter: Sendable, Equatable {
    /// Nil shows every kind.
    public var kind: ProcessKind?
    public var access: ProcessAccess
    public var searchText: String

    public init(kind: ProcessKind? = nil, access: ProcessAccess = .quittable, searchText: String = "") {
        self.kind = kind
        self.access = access
        self.searchText = searchText
    }

    func includes(_ group: ProcessGroup) -> Bool {
        (kind == nil || group.kind == kind) && access.includes(group) && matchesSearch(group)
    }

    private func matchesSearch(_ group: ProcessGroup) -> Bool {
        guard !searchText.isEmpty else { return true }
        return group.name.localizedCaseInsensitiveContains(searchText)
            || group.projectName?.localizedCaseInsensitiveContains(searchText) == true
            || group.ports.contains { String($0).hasPrefix(searchText) }
    }
}

/// The rows of the process table. New readings change the numbers but not the order,
/// so a row does not move away while the user is about to click it.
public struct ProcessList {
    public private(set) var rows: [ProcessGroup] = []

    public init() {}

    /// Sorts everything. For when the user opens the list, filters it or chooses an order.
    public mutating func sort(_ groups: [ProcessGroup], filter: ProcessFilter, by order: [KeyPathComparator<ProcessGroup>]) {
        rows = groups.filter(filter.includes).sorted(using: order)
    }

    /// Takes over new readings. Rows keep their place, and new processes are added at the end.
    public mutating func update(_ groups: [ProcessGroup], filter: ProcessFilter, by order: [KeyPathComparator<ProcessGroup>]) {
        // The first reading after the app starts has no CPU use yet, so its order means nothing.
        guard rows.contains(where: { $0.cpuPercent > 0 }) else { return sort(groups, filter: filter, by: order) }
        let places = Dictionary(rows.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        var kept: [(place: Int, group: ProcessGroup)] = []
        var new: [ProcessGroup] = []
        for group in groups where filter.includes(group) {
            if let place = places[group.id] { kept.append((place, group)) } else { new.append(group) }
        }
        rows = kept.sorted { $0.place < $1.place }.map(\.group) + new.sorted(using: order)
    }
}
