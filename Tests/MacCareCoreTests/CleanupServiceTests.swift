// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct CleanupServiceTests {
    private let home: TemporaryHome
    private let megabytes = 2_000_000

    init() throws { home = try TemporaryHome() }

    private func makeService(activity: ActivitySnapshot = ActivitySnapshot()) -> CleanupService {
        var service = CleanupService(homeDirectory: home.path, rules: CleanupCatalog.rules)
        service.activity = { activity }
        let trash = home.path + "/fake-trash"
        service.moveToTrash = { url in
            try FileManager.default.createDirectory(atPath: trash, withIntermediateDirectories: true)
            try FileManager.default.moveItem(atPath: url.path, toPath: trash + "/" + url.lastPathComponent)
        }
        return service
    }

    private func scan(_ service: CleanupService) async -> [CleanupItem] {
        var items: [CleanupItem] = []
        for await event in service.scan(projectRoots: [home.path + "/Development"]) {
            if case let .found(item) = event { items.append(item) }
        }
        return items
    }

    @Test func scanFindsCoveredDataOnlyAndChangesNothing() async throws {
        try home.file(".gradle/caches/a", bytes: megabytes)
        try home.file("Library/Caches/com.apple.Safari/a", bytes: megabytes)
        try home.file("Documents/a", bytes: megabytes)
        try home.file("Development/web/package.json")
        try home.file("Development/web/node_modules/lib/a", bytes: megabytes)
        try home.file("Development/web/node_modules/lib/package.json")
        try home.file("Development/web/node_modules/lib/node_modules/b", bytes: megabytes)

        let items = await scan(makeService())
        #expect(Set(items.map(\.path)) == [
            home.path + "/.gradle/caches", home.path + "/Development/web/node_modules",
        ])
        #expect(items.allSatisfy { $0.size >= Int64(megabytes) })
        #expect(home.exists(".gradle/caches/a"))
    }

    @Test func removesPermanentlyOrToTrashAsTheRuleSays() async throws {
        try home.file(".gradle/caches/a", bytes: megabytes)
        try home.file("Library/Logs/App/log", bytes: megabytes)
        try home.file("Documents/keep")
        let service = makeService()

        let report = await service.remove(await scan(service), projectRoots: [])
        #expect(report.failures.isEmpty)
        #expect(report.freedBytes >= Int64(megabytes) && report.trashedBytes >= Int64(megabytes))
        #expect(!home.exists(".gradle/caches"))
        #expect(home.exists("fake-trash/App/log"))
        #expect(home.exists("Documents/keep"))
    }

    @Test func removingDoesNotFollowLinksInsideAFolder() async throws {
        let precious = try home.file("Documents/precious")
        try home.file(".gradle/caches/a", bytes: megabytes)
        try home.link(".gradle/caches/link", to: precious.deletingLastPathComponent)
        let service = makeService()
        let report = await service.remove(await scan(service), projectRoots: [])
        #expect(report.failures.isEmpty)
        #expect(!home.exists(".gradle/caches"))
        #expect(home.exists("Documents/precious"))
    }

    @Test func forgedItemIsRefused() async throws {
        let path = try home.file("Documents/precious")
        let item = CleanupItem(ruleID: "gradle-caches", path: path, title: "", size: 1, lastModified: nil, blockedReason: nil)
        let report = await makeService().remove([item], projectRoots: [])
        #expect(report.failures.count == 1)
        #expect(home.exists("Documents/precious"))
    }

    @Test func removesReadOnlyGoModules() async throws {
        try home.file("go/pkg/mod/lib/a", bytes: megabytes)
        for folder in ["go/pkg/mod/lib", "go/pkg/mod"] {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: home.path + "/" + folder)
        }
        let service = makeService()
        let report = await service.remove(await scan(service), projectRoots: [])
        #expect(report.failures.isEmpty)
        #expect(!home.exists("go/pkg/mod"))
    }

    @Test func dataInUseIsKept() async throws {
        try home.file(".gradle/caches/a", bytes: megabytes)
        try home.file("Library/Caches/Google/a", bytes: megabytes)
        try home.file("Development/web/package.json")
        try home.file("Development/web/node_modules/a", bytes: megabytes)
        let service = makeService(activity: ActivitySnapshot(
            bundleIDs: ["com.google.Chrome"], tools: [.gradle],
            workingDirectories: [home.path + "/Development/web/apps/site"]
        ))
        let items = await scan(service)
        #expect(items.count == 3)
        #expect(items.allSatisfy { $0.blockedReason != nil })

        let report = await service.remove(items, projectRoots: [home.path + "/Development"])
        #expect(report.failures.count == 3)
        #expect(report.removedPaths.isEmpty)
    }
}

struct CleanupCatalogTests {
    @Test func ruleIDsAreUnique() {
        #expect(Set(CleanupCatalog.rules.map(\.id)).count == CleanupCatalog.rules.count)
    }

    /// Guards against a future rule that covers a whole top-level folder.
    @Test func foldersAreSpecific() {
        for rule in CleanupCatalog.rules {
            guard case let .folders(folders) = rule.source else { continue }
            for folder in folders {
                #expect(folder.split(separator: "/").count >= 2, "\(folder) is too broad")
                #expect(!folder.contains("..") && !folder.hasPrefix("/") && !folder.hasSuffix("/"))
            }
        }
    }
}
