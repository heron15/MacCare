// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

/// Uses a made-up WhatsApp folder in a temporary home. Never touches real chats.
struct WhatsAppTests {
    private let home: TemporaryHome
    private let container = "Library/Group Containers/group.net.whatsapp.WhatsApp.shared/"

    init() throws { home = try TemporaryHome() }

    private func cleaner(openApps: Set<String> = []) -> WhatsAppCleaner {
        let trash = home.path + "/fake-trash"
        return WhatsAppCleaner(homeDirectory: home.path) { service in
            service.activity = { ActivitySnapshot(bundleIDs: openApps) }
            service.moveToTrash = { url in
                try FileManager.default.createDirectory(atPath: trash, withIntermediateDirectories: true)
                try FileManager.default.moveItem(atPath: url.path, toPath: trash + "/" + url.lastPathComponent)
            }
        }
    }

    private func files(_ scan: WhatsAppScan) -> [WhatsAppFile] { if case let .files(files) = scan { files } else { [] } }

    private func makeFolder() throws {
        try home.file(container + "ChatStorage.sqlite")
        try home.file(container + "ContactsV2.sqlite")
        try home.file(container + "Media/Profile/me.jpg")
        for name in ["a.jpg", "b.MP4", "c.opus", "d.pdf", "e.thumb", "f.sqlite", "g", ".hidden.jpg", "h.mmsthumb"] {
            try home.file(container + "Message/Media/88017@s.whatsapp.net/1/2/" + name, bytes: 5000)
        }
    }

    @Test func findsOnlyMediaOfChats() async throws {
        try makeFolder()
        try home.link(container + "Message/Media/link.jpg", to: home.path + "/" + container + "Media/Profile/me.jpg")
        let found = files(try await cleaner().scan())
        #expect(Set(found.map { $0.path.lastPathComponent }) == ["a.jpg", "b.MP4", "c.opus", "d.pdf"])
        #expect(Set(found.map(\.kind)) == Set(WhatsAppMediaKind.allCases))
        #expect(found.allSatisfy { $0.size >= 5000 && $0.date.timeIntervalSinceNow > -60 })
    }

    @Test func otherStates() async throws {
        #expect(try await cleaner().scan() == .notInstalled)
        try home.file(container + "ChatStorage.sqlite")
        #expect(try await cleaner().scan() == .unknownLayout)
        chmod(home.path + "/" + container, 0)
        #expect(try await cleaner().scan() == .accessDenied)
        chmod(home.path + "/" + container, 0o755)
    }

    @Test func movesToTrashAndKeepsTheRest() async throws {
        try makeFolder()
        let found = files(try await cleaner().scan())
        let report = await cleaner().remove(found.filter { $0.kind != .documents })
        #expect(report.removedPaths.count == 3 && report.failures.isEmpty && report.freedBytes == 0 && report.trashedBytes >= 15_000)
        #expect(home.exists("fake-trash/a.jpg"))
        for name in ["ChatStorage.sqlite", "ContactsV2.sqlite", "Media/Profile/me.jpg", "Message/Media/88017@s.whatsapp.net/1/2/d.pdf", "Message/Media/88017@s.whatsapp.net/1/2/e.thumb"] {
            #expect(home.exists(container + name))
        }
    }

    @Test func nothingIsRemovedWhileWhatsAppIsOpen() async throws {
        try makeFolder()
        let found = files(try await cleaner().scan())
        let report = await cleaner(openApps: ["net.whatsapp.WhatsApp"]).remove(found)
        #expect(report.removedPaths.isEmpty && report.failures.count == 4)
    }

    /// The list from a scan is not trusted.
    @Test func refusesEverythingElse() async throws {
        try makeFolder()
        try home.file("Documents/a.jpg")
        try home.folder(container + "Message/Media/folder.jpg")
        try home.link(container + "Message/Media/link.jpg", to: home.path + "/Documents/a.jpg")
        try home.link(container + "Message/Media/away", to: home.path + "/Documents")
        let media = container + "Message/Media/"
        let wrong = [
            container + "ChatStorage.sqlite", container + "Media/Profile/me.jpg", "Documents/a.jpg", media + "folder.jpg", media + "link.jpg",
            media + "away/a.jpg", media + "../../../../../Documents/a.jpg", media + "88017@s.whatsapp.net/1/2/f.sqlite", media + "88017@s.whatsapp.net/1/2/.hidden.jpg",
        ].map { WhatsAppFile(path: home.path + "/" + $0, kind: .photos, size: 1, date: .now) }
        let report = await cleaner().remove(wrong)
        #expect(report.removedPaths.isEmpty && report.failures.count == wrong.count)
        #expect(home.exists("Documents/a.jpg") && home.exists(container + "ChatStorage.sqlite"))
    }
}
