// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

/// Something an Android app asks for in its `AndroidManifest.xml`.
public struct AndroidPermission: Sendable, Hashable, Identifiable {
    /// Such as `android.permission.CAMERA`.
    public let name: String
    public let title: String

    public var id: String { name }
    /// Such as `CAMERA`.
    public var shortName: String { String(name.split(separator: ".").last ?? "") }

    init(_ name: String, _ title: String) {
        self.name = name.contains(".") ? name : "android.permission." + name
        self.title = title
    }

    /// What apps really use. Others can be added by name.
    public static let common: [AndroidPermission] = [
        .init("INTERNET", "Internet"), .init("ACCESS_NETWORK_STATE", "See whether there is a connection"), .init("ACCESS_WIFI_STATE", "See the Wi-Fi connection"),
        .init("CAMERA", "Camera"), .init("RECORD_AUDIO", "Microphone"), .init("MODIFY_AUDIO_SETTINGS", "Change sound settings"),
        .init("POST_NOTIFICATIONS", "Notifications (Android 13)"), .init("VIBRATE", "Vibrate"), .init("SCHEDULE_EXACT_ALARM", "Alarms at an exact time"),
        .init("ACCESS_FINE_LOCATION", "Exact location"), .init("ACCESS_COARSE_LOCATION", "Rough location"), .init("ACCESS_BACKGROUND_LOCATION", "Location in the background"),
        .init("READ_MEDIA_IMAGES", "Photos (Android 13)"), .init("READ_MEDIA_VIDEO", "Videos (Android 13)"), .init("READ_MEDIA_AUDIO", "Music (Android 13)"),
        .init("READ_EXTERNAL_STORAGE", "Read files (before Android 13)"), .init("WRITE_EXTERNAL_STORAGE", "Write files (before Android 10)"),
        .init("READ_CONTACTS", "Read contacts"), .init("WRITE_CONTACTS", "Change contacts"), .init("READ_CALENDAR", "Read calendar"), .init("WRITE_CALENDAR", "Change calendar"),
        .init("CALL_PHONE", "Call a number"), .init("READ_PHONE_STATE", "Phone state"), .init("BLUETOOTH_CONNECT", "Connect to Bluetooth devices"), .init("BLUETOOTH_SCAN", "Find Bluetooth devices"),
        .init("USE_BIOMETRIC", "Fingerprint or face"), .init("NFC", "NFC"), .init("ACTIVITY_RECOGNITION", "Steps and activity"), .init("WAKE_LOCK", "Keep the phone awake"),
        .init("RECEIVE_BOOT_COMPLETED", "Start after the phone restarts"), .init("FOREGROUND_SERVICE", "Work that goes on in the background"),
        .init("SYSTEM_ALERT_WINDOW", "Show over other apps"), .init("REQUEST_INSTALL_PACKAGES", "Install other apps"), .init("com.android.vending.BILLING", "Google Play purchases"),
        .init("com.google.android.gms.permission.AD_ID", "Advertising ID"),
    ]
}

/// Reads and changes the permissions of a Flutter project. Leaves everything else in the file as it is.
public struct AndroidManifest: Sendable {
    let file: URL

    public init(project: String) { file = URL(fileURLWithPath: project + "/android/app/src/main/AndroidManifest.xml") }

    /// Nil when the project has no Android part.
    public func permissions() async -> [AndroidPermission]? {
        guard let text = try? await inBackground({ try String(contentsOf: file, encoding: .utf8) }) else { return nil }
        return Self.names(in: text).map { name in AndroidPermission.common.first { $0.name == name } ?? AndroidPermission(name, "") }
    }

    public func set(_ name: String, isOn: Bool) async throws {
        try await inBackground {
            let name = name.contains(".") ? name : "android.permission." + name.uppercased()
            guard name.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+/) != nil else { throw TextToolError("Write a name such as CAMERA.") }
            let old = try String(contentsOf: file, encoding: .utf8)
            guard let new = isOn ? Self.adding(name, to: old) : Self.removing(name, from: old) else { throw TextToolError("AndroidManifest.xml looks different than expected. Change it by hand.") }
            if new != old { try Data(new.utf8).write(to: file, options: .atomic) }
        }
    }

    // MARK: - The file

    private static func entry(_ name: String) -> Regex<Substring> {
        // With the line it stands on. Attributes such as `maxSdkVersion` can be on lines of their own.
        // swiftlint:disable:next force_try
        try! Regex("(?:\\r?\\n[ \\t]*)?<uses-permission\\b(?![^>]*tools:node)[^>]*\\bandroid:name\\s*=\\s*[\"']" + NSRegularExpression.escapedPattern(for: name) + "[\"'][^>]*?(?:/>|>\\s*</uses-permission>)", as: Substring.self)
    }

    /// Comments hold examples and old entries, which do not count.
    private static func withoutComments(_ text: String) -> String { text.replacing(/<!--[\s\S]*?-->/, with: "") }

    static func names(in text: String) -> [String] {
        var seen: Set<String> = []
        return withoutComments(text).matches(of: /<uses-permission\b(?![^>]*tools:node)[^>]*\bandroid:name\s*=\s*["']([^"']+)["']/).map { String($0.output.1) }.filter { seen.insert($0).inserted }
    }

    static func adding(_ name: String, to text: String) -> String? {
        if names(in: text).contains(name) { return text }
        let lineEnd = text.utf8.contains(13) ? "\r\n" : "\n"
        let comments = text.ranges(of: /<!--[\s\S]*?-->/)
        func isReal(_ place: String.Index) -> Bool { !comments.contains { $0.contains(place) } }
        let line = "<uses-permission android:name=\"\(name)\"/>"
        if let last = text.ranges(of: /<uses-permission\b[^>]*>/).last(where: { isReal($0.lowerBound) }), text[last].hasSuffix("/>") {
            return text.replacingCharacters(in: last.upperBound..<last.upperBound, with: lineEnd + indent(before: last.lowerBound, in: text) + line)
        }
        guard let application = text.ranges(of: /<application\b/).first(where: { isReal($0.lowerBound) }) else { return nil }
        return text.replacingCharacters(in: application.lowerBound..<application.lowerBound, with: line + lineEnd + indent(before: application.lowerBound, in: text))
    }

    static func removing(_ name: String, from text: String) -> String? {
        let comments = text.ranges(of: /<!--[\s\S]*?-->/)
        var result = text
        for place in text.ranges(of: entry(name)).reversed() where !comments.contains(where: { $0.contains(place.upperBound) }) { result.removeSubrange(place) }
        return names(in: result).contains(name) ? nil : result
    }

    private static func indent(before place: String.Index, in text: String) -> String {
        String(text[..<place].reversed().prefix { $0 == " " || $0 == "\t" }.reversed())
    }
}
