// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct ClipboardDatabaseTests {
    private let database: ClipboardDatabase

    init() throws { database = try ClipboardDatabase(url: nil) }

    private func save(_ text: String, at time: TimeInterval, limit: Int = 100) async throws {
        try await database.save(.text(text), date: Date(timeIntervalSince1970: time), limit: limit)
    }

    @Test func keepsEveryKindOfContent() async throws {
        let contents: [ClipboardContent] = [.text("সোনার বাংলা 🇧🇩 'quoted'"), .image(png: Data([1, 2, 3])), .files(["/a b.txt", "/c"])]
        for content in contents { try await database.save(content, limit: 10) }
        var stored: [ClipboardContent] = []
        for item in try await database.items().sorted(by: { $0.id < $1.id }) {
            stored.append(try #require(try await database.content(of: item.id)))
        }
        #expect(stored == contents)
    }

    @Test func copyingAgainMovesToTopWithoutDuplicate() async throws {
        try await save("a", at: 1)
        try await save("b", at: 2)
        try await save("a", at: 3)
        #expect(try await database.items().map(\.preview) == ["a", "b"])
    }

    @Test func limitKeepsNewestAndPinned() async throws {
        try await save("pinned", at: 1)
        try await database.setPinned(true, id: try #require(try await database.items().first).id)
        for number in 2...6 { try await save("\(number)", at: Double(number), limit: 3) }
        #expect(try await database.items().map(\.preview) == ["pinned", "6", "5", "4"])
        try await database.applyLimit(1)
        #expect(try await database.items().map(\.preview) == ["pinned", "6"])
    }

    @Test func deletesOneOrAll() async throws {
        for number in 1...3 { try await save("\(number)", at: Double(number)) }
        let items = try await database.items()
        try await database.delete(items[1].id)
        #expect(try await database.items().map(\.preview) == ["3", "1"])
        #expect(try await database.content(of: items[1].id) == nil)

        try await database.setPinned(true, id: items[0].id)
        try await database.deleteAll(includingPinned: false)
        #expect(try await database.items().map(\.preview) == ["3"])
        try await database.deleteAll(includingPinned: true)
        #expect(try await database.items().isEmpty)
    }

    @Test func searchCoversWholeTextAndTreatsSymbolsLiterally() async throws {
        try await save(String(repeating: "x", count: 1000) + "Needle", at: 1)
        try await save("100% done", at: 2)
        try await save("100 done", at: 3)
        #expect(try await database.items(matching: "needle").count == 1)
        #expect(try await database.items(matching: "100%").map(\.preview) == ["100% done"])
        #expect(try await database.items(matching: "'; DROP TABLE items; --").isEmpty)
    }

    @Test func emptyAndOversizedContentIsNotStored() async throws {
        #expect(try await !database.save(.text(""), limit: 5))
        #expect(try await !database.save(.image(png: Data(count: ClipboardDatabase.maximumItemSize + 1)), limit: 5))
    }

    @Test func fileIsPrivateSurvivesReopenAndForgetsDeletedContent() async throws {
        let home = try TemporaryHome()
        let url = URL(fileURLWithPath: home.path + "/data/clipboard.sqlite")
        do {
            let file = try ClipboardDatabase(url: url)
            try await file.save(.text("top-secret-value"), limit: 5)
        }
        let file = try ClipboardDatabase(url: url)
        #expect(try await file.items().map(\.preview) == ["top-secret-value"])
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)

        try await file.deleteAll(includingPinned: true)
        for name in try FileManager.default.contentsOfDirectory(atPath: home.path + "/data") {
            let bytes = try Data(contentsOf: URL(fileURLWithPath: home.path + "/data/" + name))
            #expect(bytes.range(of: Data("top-secret-value".utf8)) == nil, "still present in \(name)")
        }
    }

    @Test func staysFastWithManyItems() async throws {
        for number in 0..<1000 { try await save("item \(number) " + String(repeating: "text ", count: 200), at: Double(number), limit: 1000) }
        let clock = ContinuousClock()
        let elapsed = try await clock.measure { _ = try await database.items(matching: "item 7") }
        #expect(elapsed < .milliseconds(200))
    }
}
