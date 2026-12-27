// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Testing
@testable import MacCareCore

struct AndroidManifestTests {
    private let text = """
    <manifest xmlns:android="http://schemas.android.com/apk/res/android">
        <!-- <uses-permission android:name="android.permission.NFC"/> -->
        <uses-permission android:name="android.permission.INTERNET"/>
        <uses-permission
            android:name="android.permission.CAMERA"
            android:maxSdkVersion="32" />
        <application android:label="demo"/>
    </manifest>
    """

    @Test func readsOnlyRealEntries() {
        #expect(AndroidManifest.names(in: text) == ["android.permission.INTERNET", "android.permission.CAMERA"])
    }

    @Test func addingAndRemovingLeavesTheRest() throws {
        let added = try #require(AndroidManifest.adding("android.permission.NFC", to: text))
        #expect(AndroidManifest.names(in: added).last == "android.permission.NFC")
        #expect(added.contains("\n    <uses-permission android:name=\"android.permission.NFC\"/>\n    <application"))
        #expect(AndroidManifest.removing("android.permission.NFC", from: added) == text)
        #expect(AndroidManifest.adding("android.permission.INTERNET", to: text) == text)
        let less = try #require(AndroidManifest.removing("android.permission.CAMERA", from: text))
        #expect(AndroidManifest.names(in: less) == ["android.permission.INTERNET"])
        #expect(less.contains("<application") && less.contains("NFC") && !less.contains("maxSdkVersion"))
    }

    @Test func addsTheFirstOneBeforeTheApp() {
        let added = AndroidManifest.adding("android.permission.CAMERA", to: "<manifest>\n    <application/>\n</manifest>")
        #expect(added == "<manifest>\n    <uses-permission android:name=\"android.permission.CAMERA\"/>\n    <application/>\n</manifest>")
    }
}

struct ProjectDependenciesTests {
    @Test func readsVersionsAndLeavesOutTheSDK() {
        let list = ProjectDependencies.parse("""
        name: demo
        dependencies:
          flutter:
            sdk: flutter
          get: ^4.6.6 # state
          mine:
            git: https://example.com/mine.git
        dev_dependencies:
          flutter_test:
            sdk: flutter
          lints: "^5.0.0"
        flutter:
          uses-material-design: true
        """)
        #expect(list == [
            ProjectDependency(name: "get", version: "^4.6.6", isForDevelopment: false),
            ProjectDependency(name: "mine", version: nil, isForDevelopment: false),
            ProjectDependency(name: "lints", version: "^5.0.0", isForDevelopment: true),
        ])
        #expect(ProjectDependencies.looksUnused(list[0], imported: []))
        #expect(!ProjectDependencies.looksUnused(list[0], imported: ["get"]))
        #expect(!ProjectDependencies.looksUnused(list[2], imported: []))
    }

    @Test func commandsTakeOnlyRealNames() {
        #expect(ProjectDependencies.addCommand("get", forDevelopment: true) == "flutter pub add dev:get")
        #expect(ProjectDependencies.addCommand("get; rm -rf ~", forDevelopment: false) == nil)
        #expect(ProjectDependencies.removeCommand(["get", "a b"]) == nil)
        #expect(ProjectDependencies.removeCommand([]) == nil)
    }

    @Test func comparesVersions() {
        #expect(PubClient.isNewer("7.0.0", than: "^6.1.5") == true)
        #expect(PubClient.isNewer("6.1.5", than: "^6.1.5") == false)
        #expect(PubClient.isNewer("6.1.5", than: "any") == nil)
    }
}

struct OnlineAssetTests {
    @Test func buildsIconsAndSkipsMovingOnes() throws {
        let set = try JSONDecoder().decode(OnlineAssetClient.IconSet.self, from: Data("""
        {"prefix":"mdi","width":24,"height":24,"icons":{"home":{"body":"<path fill=\\"currentColor\\" d=\\"M1\\"/>"},"spin":{"body":"<animate/>"}},"aliases":{"house":{"parent":"home"}}}
        """.utf8))
        let icons = OnlineAssetClient.pictures(of: set)
        #expect(Set(icons.keys) == ["mdi:home", "mdi:house"])
        let svg = try #require(icons["mdi:home"])
        #expect(svg.contains("viewBox=\"0 0 24 24\""))
        #expect(OnlineAssetClient.painted(svg, color: "#1447E6").contains("fill=\"#1447E6\""))
        #expect(OnlineAssetClient.painted(svg, color: "\"/><script>").contains("fill=\"#000000\""))
    }

    @Test func trustsTheContentMoreThanTheServer() {
        #expect(OnlineAssetClient.fileExtension(of: Data([0x89, 0x50, 0x4E, 0x47, 0]), type: "text/plain") == "png")
        #expect(OnlineAssetClient.fileExtension(of: Data("RIFF0000WEBP".utf8), type: nil) == "webp")
        #expect(OnlineAssetClient.fileExtension(of: Data("<html>".utf8), type: "text/html") == nil)
    }
}
