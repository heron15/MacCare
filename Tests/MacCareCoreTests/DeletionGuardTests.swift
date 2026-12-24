// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct DeletionGuardTests {
    private let home: TemporaryHome
    private let sut: DeletionGuard
    private let gradle = CleanupCatalog.rule("gradle-caches")!
    private let appCaches = CleanupCatalog.rule("app-caches")!
    private let builds = CleanupCatalog.rule("project-builds")!

    init() throws {
        home = try TemporaryHome()
        sut = DeletionGuard(homeDirectory: home.path, projectRoots: [home.path + "/Development"])
    }

    @Test func allowsFolderNamedByRule() throws {
        try sut.validate(home.folder(".gradle/caches"), rule: gradle)
    }

    @Test(arguments: ["Documents", ".ssh", ".gradle", ".gradle/caches/x", "Library", "Library/Caches"])
    func rejectsAnythingElse(relativePath: String) throws {
        let path = try home.folder(relativePath)
        for rule in CleanupCatalog.rules {
            #expect(throws: DeletionError.notCovered) { try sut.validate(path, rule: rule) }
        }
    }

    @Test func rejectsHomeRootAndTraversal() {
        for path in [home.path, "/", "", "/System", "relative", home.path + "/.gradle/../.ssh", home.path + "/.gradle/caches/../caches"] {
            #expect(throws: DeletionError.notCovered) { try sut.validate(path, rule: gradle) }
        }
    }

    @Test func rejectsLinkedFolder() throws {
        let target = try home.folder("Documents")
        try home.folder(".gradle")
        try home.link(".gradle/caches", to: target)
        #expect(throws: DeletionError.symbolicLink) { try sut.validate(home.path + "/.gradle/caches", rule: gradle) }
    }

    @Test func rejectsLinkedParent() throws {
        try home.folder("Documents/caches")
        try home.link(".gradle", to: home.path + "/Documents")
        #expect(throws: DeletionError.symbolicLink) { try sut.validate(home.path + "/.gradle/caches", rule: gradle) }
    }

    @Test func rejectsExcludedAppCaches() throws {
        try sut.validate(home.folder("Library/Caches/com.example.app"), rule: appCaches)
        for name in ["com.apple.Safari", "go-build"] {
            let path = try home.folder("Library/Caches/" + name)
            #expect(throws: DeletionError.notCovered) { try sut.validate(path, rule: appCaches) }
        }
    }

    @Test func projectFoldersNeedMarkerAndRoot() throws {
        let build = try home.folder("Development/app/build")
        #expect(throws: DeletionError.notCovered) { try sut.validate(build, rule: builds) }
        try home.file("Development/app/pubspec.yaml")
        try sut.validate(build, rule: builds)

        try home.file("Elsewhere/app/pubspec.yaml")
        let outside = try home.folder("Elsewhere/app/build")
        #expect(throws: DeletionError.notCovered) { try sut.validate(outside, rule: builds) }
    }

    @Test func missingItemIsReported() {
        #expect(throws: DeletionError.missing) { try sut.validate(home.path + "/.gradle/caches", rule: gradle) }
    }
}
