// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// The `flutter` a project uses, and what it needs around it.
struct FlutterTool: Sendable, Equatable {
    let executable: String
    let environment: [String: String]

    /// Looks where the project says, then where Terminal would find it.
    static func find(for folder: String, homeDirectory: String = NSHomeDirectory(), shell: [String: String]? = nil) throws -> FlutterTool {
        let shell = shell ?? shellEnvironment
        let path = shell["PATH"] ?? ""
        let candidates = [folder + "/.fvm/flutter_sdk/bin/flutter", sdk(ofProject: folder).map { $0 + "/bin/flutter" }].compactMap(\.self)
            + path.split(separator: ":").map { $0 + "/flutter" }
            + InstalledTool.folders.map { $0 + "/flutter" }
            + ["flutter", "develop/flutter", "development/flutter", "fvm/default"].map { "\(homeDirectory)/\($0)/bin/flutter" }
        guard let executable = candidates.first(where: { $0.hasPrefix("/") && FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw TextToolError("Flutter was not found. Make sure “flutter” works in Terminal.")
        }
        var environment = shell
        environment["PATH"] = [path, InstalledTool.searchPath].filter { !$0.isEmpty }.joined(separator: ":")
        return FlutterTool(executable: executable, environment: environment)
    }

    /// Flutter writes the place of its SDK into this file at the first Android build.
    static func sdk(ofProject folder: String) -> String? {
        guard let text = try? String(contentsOfFile: folder + "/android/local.properties", encoding: .utf8) else { return nil }
        return FlutterReleaseReader.properties(in: text)["flutter.sdk"]?.replacingOccurrences(of: "\\", with: "")
    }

    /// An app opened from Finder does not get what the user set up for Terminal, so the user's shell is asked once.
    private static let shellEnvironment: [String: String] = {
        let environment = ProcessInfo.processInfo.environment
        let shell = environment["SHELL"].flatMap { ["zsh", "bash"].contains($0.lastPathComponent) ? $0 : nil } ?? "/bin/zsh"
        // Printed between marks, because a profile may print text of its own.
        let output = try? CommandRunner.run(shell, ["-ilc", "echo; for n in PATH JAVA_HOME ANDROID_HOME; do eval \"echo MACCARE:$n=\\$$n\"; done"], timeout: 10)
        return variables(in: output ?? "")
    }()

    static func variables(in output: String) -> [String: String] {
        var variables: [String: String] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            if let match = line.wholeMatch(of: /MACCARE:([A-Z_]+)=(.+)/) { variables[String(match.output.1)] = String(match.output.2) }
        }
        return variables
    }
}

/// Builds an APK to try on a phone.
public enum FlutterBuild {
    /// One processor type makes the file much smaller. Nearly every phone since 2017 has the 64-bit one.
    static func arguments(includes32Bit: Bool) -> [String] {
        ["build", "apk", "--release", "--target-platform", includes32Bit ? "android-arm,android-arm64" : "android-arm64"]
    }

    /// Reports what Flutter prints. The build stops when the stream is no longer read.
    public static func apk(in folder: String, includes32Bit: Bool) -> AsyncStream<CommandEvent> {
        AsyncStream { continuation in
            let task = Task.detached {
                do {
                    let tool = try FlutterTool.find(for: folder)
                    for await event in CommandStream.run(tool.executable, arguments(includes32Bit: includes32Bit), environment: tool.environment, folder: folder) {
                        continuation.yield(event)
                    }
                } catch {
                    continuation.yield(.line(error.localizedDescription))
                    continuation.yield(.ended(status: -1))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// The APK a build that began at `start` left behind.
    public static func newestAPK(in folder: String, since start: Date = .distantPast) -> FlutterArtifact? {
        FlutterReleaseReader.artifacts(in: folder).first { $0.kind == .apk && $0.date >= start }
    }

    /// The line that says why a build failed. Gradle and Dart print a lot around it.
    public static func problem(in lines: [String]) -> String {
        let lines = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let place = lines.firstIndex(where: { $0.hasPrefix("* What went wrong:") }), place + 1 < lines.endIndex {
            return lines[(place + 1)...].prefix { !$0.hasPrefix("* ") }.prefix(3).joined(separator: "\n")
        }
        let dart = lines.first { $0.contains(/^\S+\.dart:\d+:\d+: Error:/) }
        return String((dart ?? lines.last { $0.localizedCaseInsensitiveContains("error") } ?? lines.last ?? "The build failed.").prefix(400))
    }
}
