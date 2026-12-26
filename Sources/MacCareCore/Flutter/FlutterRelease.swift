// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// A file that `flutter build` created for a store.
public struct FlutterArtifact: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, CaseIterable {
        case apk, appBundle, ipa

        /// What to run in the project folder.
        public var command: String {
            switch self {
            case .apk: "flutter build apk --release"
            case .appBundle: "flutter build appbundle --release"
            case .ipa: "flutter build ipa --release"
            }
        }
    }

    public let kind: Kind
    public let path: String
    public let size: Int64
    public let date: Date

    public var id: String { path }
}

/// Where `flutter run` starts an app.
public struct FlutterTarget: Sendable, Hashable, Identifiable {
    /// What Flutter calls the device.
    public let id: String
    public let name: String

    public static let mac = FlutterTarget(id: "macos", name: "This Mac")
    public static let chrome = FlutterTarget(id: "chrome", name: "Chrome")

    /// Flutter picks the device itself, or asks in Terminal when there are several.
    public static let automaticCommand = "flutter run"

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// Nil while the device cannot run an app.
    public init?(device: Device) {
        guard device.state == .ready else { return nil }
        self.init(id: device.serial ?? device.id, name: device.name)
    }

    /// What to run in the project folder.
    public var command: String { "flutter run -d \(AndroidClient.quoted(id))" }
}

/// What a Flutter project says about its next release.
public struct FlutterProjectInfo: Sendable, Equatable {
    public var name: String?
    public var version: PubspecVersion?
    /// The app's name for Google Play, such as `com.example.app`.
    public var androidID: String?
    public var iosID: String?
    public var artifacts: [FlutterArtifact] = []
    /// Places on this Mac the app can run without a phone or simulator.
    public var localTargets: [FlutterTarget] = []

    public init() {}
}

/// The fingerprints of a key that signs the Android app. Firebase and Google sign-in ask for them.
public struct SigningKey: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable {
        case debug, release
    }

    public let kind: Kind
    public let keystore: String
    public let sha1: String
    public let sha256: String

    public var id: String { keystore }
}

/// Reads a Flutter project for its release. Builds nothing itself.
public struct FlutterReleaseReader: Sendable {
    let homeDirectory: String
    let keytool: String?

    public init() {
        let environment = ProcessInfo.processInfo.environment
        let folders = [
            "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin", "/opt/homebrew/opt/openjdk/bin", "/usr/local/opt/openjdk/bin",
            environment["JAVA_HOME"].map { $0 + "/bin" },
        ].compactMap(\.self)
        // `/usr/bin/keytool` is left out: without Java it only offers to install it.
        self.init(homeDirectory: NSHomeDirectory(), keytool: folders.map { $0 + "/keytool" }.first(where: FileManager.default.isExecutableFile))
    }

    init(homeDirectory: String, keytool: String?) {
        self.homeDirectory = homeDirectory
        self.keytool = keytool
    }

    public var canReadKeys: Bool { keytool != nil }

    // MARK: - Project

    public func info(of folder: String) async -> FlutterProjectInfo {
        (try? await inBackground { Self.read(folder) }) ?? FlutterProjectInfo()
    }

    public func raise(_ part: PubspecVersion.Part, in folder: String) async throws -> PubspecVersion {
        try await inBackground { try Pubspec.raise(part, inFolder: folder) }
    }

    static func read(_ folder: String) -> FlutterProjectInfo {
        var info = FlutterProjectInfo()
        if let pubspec = try? String(contentsOfFile: folder + "/pubspec.yaml", encoding: .utf8) {
            info.name = Pubspec.name(in: pubspec)
            info.version = Pubspec.version(in: pubspec)
        }
        info.androidID = ["build.gradle.kts", "build.gradle"].lazy
            .compactMap { try? String(contentsOfFile: folder + "/android/app/" + $0, encoding: .utf8) }.compactMap(androidID).first
        info.iosID = (try? String(contentsOfFile: folder + "/ios/Runner.xcodeproj/project.pbxproj", encoding: .utf8)).flatMap(iosID)
        info.artifacts = artifacts(in: folder)
        info.localTargets = [(FlutterTarget.mac, "macos"), (.chrome, "web")].filter { FileManager.default.fileExists(atPath: folder + "/" + $0.1) }.map(\.0)
        return info
    }

    static func androidID(inGradle text: String) -> String? {
        text.firstMatch(of: /applicationId\s*=?\s*["']([A-Za-z0-9_.]+)["']/).map { String($0.output.1) }
    }

    /// The first one that is not a test or an extension.
    static func iosID(inProject text: String) -> String? {
        text.matches(of: /PRODUCT_BUNDLE_IDENTIFIER = "?([A-Za-z0-9_.-]+)"?;/).map { String($0.output.1) }.first { !$0.hasSuffix("Tests") }
    }

    /// Release files only. With flavors and one APK per processor there can be several of a kind.
    static func artifacts(in folder: String) -> [FlutterArtifact] {
        let manager = FileManager.default
        func files(_ kind: FlutterArtifact.Kind, in subfolder: String, suffix: String) -> [FlutterArtifact] {
            let path = folder + "/" + subfolder
            return ((try? manager.contentsOfDirectory(atPath: path)) ?? []).filter { $0.hasSuffix(suffix) }.compactMap { name in
                guard let attributes = try? manager.attributesOfItem(atPath: path + "/" + name), attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
                return FlutterArtifact(kind: kind, path: path + "/" + name, size: (attributes[.size] as? NSNumber)?.int64Value ?? 0, date: (attributes[.modificationDate] as? Date) ?? .distantPast)
            }
        }
        let bundles = "build/app/outputs/bundle"
        let bundleFolders = ((try? manager.contentsOfDirectory(atPath: folder + "/" + bundles)) ?? []).filter { $0.lowercased().hasSuffix("release") }
        return (files(.apk, in: "build/app/outputs/flutter-apk", suffix: "release.apk")
            + bundleFolders.flatMap { files(.appBundle, in: bundles + "/" + $0, suffix: ".aab") }
            + files(.ipa, in: "build/ios/ipa", suffix: ".ipa"))
            .sorted { $0.date > $1.date }
    }

    // MARK: - Keys

    /// The debug key of this Mac, and the release key named in `android/key.properties` if there is one.
    public func keys(of folder: String) async throws -> [SigningKey] {
        try await inBackground {
            var keys: [SigningKey] = []
            let debug = homeDirectory + "/.android/debug.keystore"
            if FileManager.default.fileExists(atPath: debug) {
                keys.append(try key(.debug, keystore: debug, alias: "androiddebugkey", password: "android"))
            }
            if let text = try? String(contentsOfFile: folder + "/android/key.properties", encoding: .utf8) {
                let properties = Self.properties(in: text)
                if let file = properties["storeFile"], let alias = properties["keyAlias"], let password = properties["storePassword"],
                   let keystore = Self.keystore(file, inProject: folder) {
                    keys.append(try key(.release, keystore: keystore, alias: alias, password: password))
                }
            }
            return keys
        }
    }

    private func key(_ kind: SigningKey.Kind, keystore: String, alias: String, password: String) throws -> SigningKey {
        guard let keytool else { throw TextToolError("Install Android Studio or Java to read signing keys.") }
        // The password goes through the environment, where other programs cannot see it, unlike an argument.
        let output = try CommandRunner.run(
            keytool, ["-list", "-v", "-keystore", keystore, "-alias", alias, "-storepass:env", "MACCARE_STOREPASS"],
            environment: ["MACCARE_STOREPASS": password], timeout: 60
        )
        guard let (sha1, sha256) = Self.fingerprints(in: output) else { throw TextToolError("The key \(alias) in \(keystore.lastPathComponent) could not be read.") }
        return SigningKey(kind: kind, keystore: keystore, sha1: sha1, sha256: sha256)
    }

    static func fingerprints(in output: String) -> (sha1: String, sha256: String)? {
        func value(_ name: String) -> String? {
            output.split(whereSeparator: \.isNewline).lazy.map { $0.trimmingCharacters(in: .whitespaces) }
                .first { $0.hasPrefix(name + ":") }.map { $0.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces) }
        }
        guard let sha1 = value("SHA1"), let sha256 = value("SHA256") else { return nil }
        return (sha1, sha256)
    }

    /// `key=value` lines. Gradle reads the same file.
    static func properties(in text: String) -> [String: String] {
        var properties: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2 { properties[parts[0]] = parts[1] }
        }
        return properties
    }

    /// Gradle looks for the file from `android/app`. Some projects name it from `android` or with its full path.
    static func keystore(_ file: String, inProject folder: String) -> String? {
        let candidates = file.hasPrefix("/") ? [file] : [folder + "/android/app/" + file, folder + "/android/" + file]
        return candidates.map { ($0 as NSString).standardizingPath }.first(where: FileManager.default.fileExists)
    }
}
