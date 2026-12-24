// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CryptoKit
import Foundation

/// Clipboard history on this Mac. Metadata and content live in separate tables, so listing
/// and searching never load large images.
public actor ClipboardDatabase {
    public static let maximumItemSize = 50_000_000
    private static let previewLength = 300

    private let connection: SQLiteConnection

    /// Pass nil to keep everything in memory.
    public init(url: URL?) throws {
        if let url {
            let manager = FileManager.default
            try manager.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
            // Created up front so that the file is never readable by other users.
            if !manager.fileExists(atPath: url.path) {
                manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }
        }
        connection = try SQLiteConnection(path: url?.path ?? ":memory:")
        // secure_delete overwrites removed content instead of leaving it in the file.
        try connection.execute("""
            PRAGMA journal_mode = WAL;
            PRAGMA synchronous = NORMAL;
            PRAGMA foreign_keys = ON;
            PRAGMA secure_delete = ON;
            CREATE TABLE IF NOT EXISTS items (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                kind INTEGER NOT NULL,
                hash BLOB NOT NULL UNIQUE,
                preview TEXT NOT NULL,
                size INTEGER NOT NULL,
                date REAL NOT NULL,
                source TEXT,
                pinned INTEGER NOT NULL DEFAULT 0,
                thumbnail BLOB
            );
            CREATE INDEX IF NOT EXISTS items_by_date ON items (pinned DESC, date DESC);
            CREATE TABLE IF NOT EXISTS contents (
                item INTEGER PRIMARY KEY REFERENCES items (id) ON DELETE CASCADE,
                data BLOB NOT NULL
            );
            PRAGMA user_version = 1;
            """)
    }

    /// Adds content, or moves it to the top if it is already there. Returns false if it was not stored.
    @discardableResult
    public func save(
        _ content: ClipboardContent, thumbnail: Data? = nil, source: String? = nil, date: Date = .now, limit: Int
    ) throws -> Bool {
        let (kind, data, preview) = try Self.encode(content)
        guard !data.isEmpty, data.count <= Self.maximumItemSize else { return false }
        let hash = Data(SHA256.hash(data: Data([UInt8(kind.rawValue)]) + data))

        try connection.transaction {
            let existing = try connection.query("SELECT id FROM items WHERE hash = ?", [.blob(hash)]) { $0.integer(0) }
            if let id = existing.first {
                try connection.run("UPDATE items SET date = ? WHERE id = ?", [.real(date.timeIntervalSince1970), .integer(id)])
                return
            }
            try connection.run(
                "INSERT INTO items (kind, hash, preview, size, date, source, thumbnail) VALUES (?, ?, ?, ?, ?, ?, ?)",
                [
                    .integer(kind.rawValue), .blob(hash), .text(preview), .integer(Int64(data.count)),
                    .real(date.timeIntervalSince1970), source.map(SQLValue.text) ?? .null, thumbnail.map(SQLValue.blob) ?? .null,
                ]
            )
            try connection.run(
                "INSERT INTO contents (item, data) VALUES (?, ?)", [.integer(connection.lastInsertedID), .blob(data)]
            )
            try removeOldest(keeping: limit)
        }
        return true
    }

    /// Pinned items first, then newest first. Search covers the whole text, not only the preview.
    public func items(matching search: String = "", limit: Int = 300) throws -> [ClipboardItem] {
        let columns = "id, kind, preview, size, date, source, pinned, thumbnail"
        let order = "ORDER BY pinned DESC, date DESC, id DESC LIMIT ?"
        guard !search.isEmpty else {
            return try connection.query("SELECT \(columns) FROM items \(order)", [.integer(Int64(limit))], map: Self.item)
        }
        let pattern = "%" + search.reduce(into: "") { $0 += "\\%_".contains($1) ? "\\\($1)" : String($1) } + "%"
        return try connection.query(
            """
            SELECT \(columns) FROM items WHERE preview LIKE ?1 ESCAPE '\\' OR (kind != \(ClipboardKind.image.rawValue)
            AND EXISTS (SELECT 1 FROM contents WHERE item = id AND CAST(data AS TEXT) LIKE ?1 ESCAPE '\\'))
            \(order.replacingOccurrences(of: "?", with: "?2"))
            """,
            [.text(pattern), .integer(Int64(limit))], map: Self.item
        )
    }

    public func content(of id: Int64) throws -> ClipboardContent? {
        try connection.query(
            "SELECT kind, data FROM items JOIN contents ON item = id WHERE id = ?", [.integer(id)]
        ) { row in
            guard let kind = ClipboardKind(rawValue: row.integer(0)), let data = row.blob(1) else {
                throw DatabaseError(message: "damaged entry")
            }
            return try Self.decode(kind, data)
        }.first
    }

    public func setPinned(_ isPinned: Bool, id: Int64) throws {
        try connection.run("UPDATE items SET pinned = ? WHERE id = ?", [.integer(isPinned ? 1 : 0), .integer(id)])
    }

    public func delete(_ id: Int64) throws {
        try connection.run("DELETE FROM items WHERE id = ?", [.integer(id)])
    }

    public func deleteAll(includingPinned: Bool) throws {
        try connection.run("DELETE FROM items" + (includingPinned ? "" : " WHERE pinned = 0"))
        // Removes the content from the write-ahead log too, and gives the space back.
        try connection.execute("PRAGMA wal_checkpoint(TRUNCATE); VACUUM; PRAGMA wal_checkpoint(TRUNCATE);")
    }

    public func applyLimit(_ limit: Int) throws {
        try connection.transaction { try removeOldest(keeping: limit) }
    }

    /// Pinned items never count towards the limit.
    private func removeOldest(keeping limit: Int) throws {
        try connection.run(
            "DELETE FROM items WHERE id IN (SELECT id FROM items WHERE pinned = 0 ORDER BY date DESC, id DESC LIMIT -1 OFFSET ?)",
            [.integer(Int64(limit))]
        )
    }

    // MARK: - Encoding

    private static func encode(_ content: ClipboardContent) throws -> (ClipboardKind, Data, String) {
        switch content {
        case let .text(text):
            let start = text.drop { $0.isWhitespace }.prefix(previewLength)
            return (.text, Data(text.utf8), String(start))
        case let .image(png):
            return (.image, png, "Image")
        case let .files(paths):
            return (.files, paths.isEmpty ? Data() : try JSONEncoder().encode(paths), paths.map(\.lastPathComponent).joined(separator: ", "))
        }
    }

    private static func decode(_ kind: ClipboardKind, _ data: Data) throws -> ClipboardContent {
        switch kind {
        case .text: .text(String(decoding: data, as: UTF8.self))
        case .image: .image(png: data)
        case .files: .files(try JSONDecoder().decode([String].self, from: data))
        }
    }

    private static func item(_ row: SQLiteConnection.Row) throws -> ClipboardItem {
        ClipboardItem(
            id: row.integer(0),
            kind: ClipboardKind(rawValue: row.integer(1)) ?? .text,
            preview: row.text(2) ?? "",
            size: row.integer(3),
            date: Date(timeIntervalSince1970: row.real(4)),
            sourceBundleID: row.text(5),
            isPinned: row.integer(6) != 0,
            thumbnail: row.blob(7)
        )
    }
}
