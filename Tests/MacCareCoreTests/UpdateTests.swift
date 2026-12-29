// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CryptoKit
import Foundation
import Testing
@testable import MacCareCore

struct AppVersionTests {
    @Test func comparesVersions() throws {
        #expect(try #require(AppVersion("1.2.0")) < #require(AppVersion("1.10.0")))
        #expect(try #require(AppVersion("v1.2")) == #require(AppVersion("1.2.0")))
        #expect(try #require(AppVersion("2")) > #require(AppVersion("1.9.9")))
        #expect(AppVersion("1.2.0")?.description == "1.2.0")
        #expect(AppVersion("1.2-beta") == nil)
        #expect(AppVersion("") == nil)
        #expect(AppVersion("1..2") == nil)
    }

    @Test func readsARelease() throws {
        let json = """
        {"tag_name":"v1.2.0","body":"New tools","html_url":"https://github.com/owner/app/releases/tag/v1.2.0","assets":[
        {"name":"MacCare.dmg","browser_download_url":"https://github.com/owner/app/releases/download/v1.2.0/MacCare.dmg"},
        {"name":"MacCare.zip","browser_download_url":"https://github.com/owner/app/releases/download/v1.2.0/MacCare.zip"},
        {"name":"MacCare.zip.sig","browser_download_url":"https://github.com/owner/app/releases/download/v1.2.0/MacCare.zip.sig"}]}
        """
        let release = try UpdateFeed.parse(Data(json.utf8), archiveName: "MacCare.zip")
        #expect(release.archive?.lastPathComponent == "MacCare.zip")
        #expect(release.version == AppVersion("1.2.0"))
        #expect(release.notes == "New tools")
        #expect(release.canInstallItself)
    }

    @Test func refusesDownloadsFromElsewhere() throws {
        let json = """
        {"tag_name":"v1.2.0","html_url":"https://github.com/owner/app","assets":[
        {"name":"MacCare.zip","browser_download_url":"https://github.com/owner/app/MacCare.zip"},
        {"name":"MacCare.zip.sig","browser_download_url":"https://example.com/MacCare.zip.sig"}]}
        """
        #expect(!(try UpdateFeed.parse(Data(json.utf8), archiveName: "MacCare.zip")).canInstallItself)
        let plain = #"{"tag_name":"v1.2.0","html_url":"https://github.com/o/a","assets":[{"name":"MacCare.zip","browser_download_url":"http://github.com/o/a/MacCare.zip"}]}"#
        #expect(try UpdateFeed.parse(Data(plain.utf8), archiveName: "MacCare.zip").archive == nil)
        #expect(throws: UpdateError.unreadable) { try UpdateFeed.parse(Data("{}".utf8), archiveName: "MacCare.zip") }
    }

    /// A version from before the app could update itself is still announced. The user downloads it from its page.
    @Test func announcesAReleaseItCannotInstall() throws {
        let json = #"{"tag_name":"v1.1.0","html_url":"https://github.com/o/a/releases/tag/v1.1.0","assets":[{"name":"MacCare.dmg","browser_download_url":"https://github.com/o/a/MacCare.dmg"}]}"#
        let release = try UpdateFeed.parse(Data(json.utf8), archiveName: "MacCare.zip")
        #expect(release.version == AppVersion("1.1.0"))
        #expect(!release.canInstallItself)
        #expect(release.page.absoluteString == "https://github.com/o/a/releases/tag/v1.1.0")
    }

    @Test func refusesToReplaceAnAppThatWasNotMoved() {
        #expect(UpdateInstaller.obstacle(for: URL(fileURLWithPath: "/private/var/folders/x/AppTranslocation/1/d/MacCare.app")) == .moved)
        #expect(UpdateInstaller.obstacle(for: URL(fileURLWithPath: "/System/Applications/Calculator.app")) == .notReplaceable("Applications"))
    }
}

/// Builds a real signed app and its zip file in a temporary folder, and installs it over an older copy there.
struct UpdateInstallerTests {
    private let home: TemporaryHome
    private let key = Curve25519.Signing.PrivateKey()
    private let bundleID = "test.maccare.update"

    init() throws { home = try TemporaryHome() }

    private var installer: UpdateInstaller {
        var installer = UpdateInstaller(publicKey: key.publicKey.rawRepresentation.base64EncodedString(), bundleID: bundleID)
        installer.download = { from, to, progress in
            try FileManager.default.copyItem(at: from, to: to)
            progress(1)
        }
        return installer
    }

    @discardableResult
    private func makeApp(in folder: String, version: String, bundleID: String? = nil) throws -> URL {
        let app = home.path + "/\(folder)/Sample.app"
        try home.write("\(folder)/Sample.app/Contents/MacOS/Sample", "#!/bin/sh\necho \(version)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app + "/Contents/MacOS/Sample")
        let info: [String: Any] = [
            "CFBundleIdentifier": bundleID ?? self.bundleID, "CFBundleShortVersionString": version, "CFBundleExecutable": "Sample", "CFBundlePackageType": "APPL",
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: URL(fileURLWithPath: app + "/Contents/Info.plist"))
        _ = try CommandRunner.run("/usr/bin/codesign", ["--force", "--sign", "-", app])
        return URL(fileURLWithPath: app)
    }

    /// The zip file with `version` of the app in it, and its signature.
    private func makeRelease(version: String, bundleID: String? = nil, signedWith signer: Curve25519.Signing.PrivateKey? = nil) throws -> AppRelease {
        let folder = "release-\(UUID().uuidString)"
        let app = try makeApp(in: folder + "/content", version: version, bundleID: bundleID)
        let archive = URL(fileURLWithPath: home.path + "/\(folder)/Sample.zip")
        _ = try CommandRunner.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", app.path, archive.path])
        let signature = try (signer ?? key).signature(for: UpdateSignature.digest(of: archive)).base64EncodedString()
        let signatureFile = URL(fileURLWithPath: archive.path + ".sig")
        try signature.write(to: signatureFile, atomically: true, encoding: .utf8)
        return AppRelease(version: AppVersion(version)!, notes: "", page: archive, archive: archive, signature: signatureFile)
    }

    private func installedVersion(_ app: URL) -> String? { UpdateInstaller.info(of: app)?.version.description }

    @Test func replacesTheAppWithTheNewVersion() async throws {
        let app = try makeApp(in: "Applications", version: "1.0.0")
        let release = try makeRelease(version: "2.0.0")
        let fraction = Progress()
        try await installer.install(release, over: app, current: AppVersion("1.0.0")) { fraction.set($0) }
        #expect(installedVersion(app) == "2.0.0")
        #expect(fraction.value == 1)
        // The new copy is complete and still signed.
        #expect((try? CommandRunner.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])) != nil)
        #expect(try CommandRunner.run(app.path + "/Contents/MacOS/Sample", []) == "2.0.0\n")
        // Nothing of the download stays behind next to the app.
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path + "/Applications") == ["Sample.app"])
    }

    @Test func refusesADownloadSignedBySomeoneElse() async throws {
        let app = try makeApp(in: "Applications", version: "1.0.0")
        let release = try makeRelease(version: "2.0.0", signedWith: Curve25519.Signing.PrivateKey())
        await #expect(throws: UpdateError.notGenuine) { try await installer.install(release, over: app, current: AppVersion("1.0.0")) }
        #expect(installedVersion(app) == "1.0.0")
    }

    @Test func refusesADownloadThatWasChanged() async throws {
        let app = try makeApp(in: "Applications", version: "1.0.0")
        let release = try makeRelease(version: "2.0.0")
        let handle = try FileHandle(forWritingTo: #require(release.archive))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("x".utf8))
        try handle.close()
        await #expect(throws: UpdateError.notGenuine) { try await installer.install(release, over: app, current: AppVersion("1.0.0")) }
        #expect(installedVersion(app) == "1.0.0")
    }

    @Test func refusesAnOlderVersionAndAnotherApp() async throws {
        let app = try makeApp(in: "Applications", version: "3.0.0")
        let old = try makeRelease(version: "2.0.0")
        await #expect(throws: UpdateError.self) { try await installer.install(old, over: app, current: AppVersion("3.0.0")) }
        let other = try makeRelease(version: "9.0.0", bundleID: "test.maccare.other")
        await #expect(throws: UpdateError.damaged) { try await installer.install(other, over: app, current: AppVersion("3.0.0")) }
        #expect(installedVersion(app) == "3.0.0")
    }

    @Test func refusesAReleaseWithoutSignature() async throws {
        let app = try makeApp(in: "Applications", version: "1.0.0")
        let signed = try makeRelease(version: "2.0.0")
        let release = AppRelease(version: signed.version, notes: "", page: signed.page, archive: signed.archive, signature: nil)
        await #expect(throws: UpdateError.notGenuine) { try await installer.install(release, over: app, current: AppVersion("1.0.0")) }
        #expect(installedVersion(app) == "1.0.0")
    }
}

private final class Progress: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = 0.0

    var value: Double { lock.withLock { stored } }
    func set(_ value: Double) { lock.withLock { stored = value } }
}

struct OldPermissionTests {
    @Test func resetsOnlyThisApp() {
        let permission = OldPermission(bundleID: "local.maccare.app") { #expect($0 == ["reset", "Accessibility", "local.maccare.app"]) }
        #expect(permission.forget(.accessibility))
    }

    /// Without a valid ID the command would reach every app, so it must not run at all.
    @Test(arguments: ["", " ", "maccare", "-x", "a.b c"]) func neverRunsWithoutAnApp(id: String) {
        #expect(!OldPermission(bundleID: id) { _ in Issue.record("must not run") }.forget(.screenRecording))
    }

    @Test func reportsARefusal() {
        #expect(!OldPermission(bundleID: "local.maccare.app") { _ in throw CancellationError() }.forget(.screenRecording))
    }
}
