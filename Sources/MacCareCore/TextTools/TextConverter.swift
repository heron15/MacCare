// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CryptoKit
import Foundation

public struct TextToolError: LocalizedError, Equatable {
    public let errorDescription: String?

    init(_ message: String) { errorDescription = message }
}

/// Small conversions developers often need. Nothing leaves the Mac.
public enum TextConverter {
    public struct Row: Sendable, Equatable, Identifiable {
        public let title: String
        public let value: String
        public var id: String { title }
    }

    // MARK: - Base64 and URL

    public static func base64(_ text: String, isURLSafe: Bool) -> String {
        let encoded = Data(text.utf8).base64EncodedString()
        guard isURLSafe else { return encoded }
        return encoded.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// Accepts normal and URL-safe Base64, with or without padding and line breaks.
    public static func decodeBase64(_ text: String) throws -> String {
        guard let data = base64Data(text) else { throw TextToolError("This is not Base64.") }
        guard let decoded = String(data: data, encoding: .utf8) else {
            throw TextToolError("This is Base64 of a file (\(data.count) bytes), not of text.")
        }
        return decoded
    }

    private static func base64Data(_ text: String) -> Data? {
        var plain = text.filter { !$0.isWhitespace }.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while plain.hasSuffix("=") { plain.removeLast() }
        plain += String(repeating: "=", count: (4 - plain.count % 4) % 4)
        return Data(base64Encoded: plain)
    }

    /// Encodes everything that has a meaning in a URL, for use as one query value.
    public static func encodeURL(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? text
    }

    public static func decodeURL(_ text: String) throws -> String {
        guard let decoded = text.replacingOccurrences(of: "+", with: " ").removingPercentEncoding else {
            throw TextToolError("A % is not followed by two hexadecimal digits, or the result is not text.")
        }
        return decoded
    }

    // MARK: - JWT

    public struct Token: Sendable, Equatable {
        public let header: String
        public let payload: String
        public let expires: Date?
        public let issued: Date?
    }

    /// Reads a token. Does not check its signature, which needs the server's key.
    public static func decodeJWT(_ text: String) throws -> Token {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = trimmed.lowercased().hasPrefix("bearer ") ? String(trimmed.dropFirst(7)) : trimmed
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { throw TextToolError("A JWT has three parts with dots between them. This has \(parts.count).") }
        func json(_ part: Substring, _ name: String) throws -> JSONValue {
            guard let data = base64Data(String(part)), let value = try? JSONValue(parsing: String(decoding: data, as: UTF8.self)) else {
                throw TextToolError("The \(name) of this token is damaged.")
            }
            return value
        }
        let payload = try json(parts[1], "payload")
        return Token(
            header: try json(parts[0], "header").text(), payload: payload.text(),
            expires: date("exp", in: payload), issued: date("iat", in: payload)
        )
    }

    private static func date(_ key: String, in value: JSONValue) -> Date? {
        guard case let .object(members) = value, case let .number(text) = members.first(where: { $0.key == key })?.value else { return nil }
        return Double(text).map(Date.init(timeIntervalSince1970:))
    }

    // MARK: - Time

    /// Understands Unix time in seconds, milliseconds, microseconds or nanoseconds, and ISO 8601 dates.
    public static func date(from text: String) throws -> Date {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let number = Double(text), number.isFinite {
            let divisor: Double = switch abs(number) {
            case ..<1e11: 1
            case ..<1e14: 1e3
            case ..<1e17: 1e6
            default: 1e9
            }
            let seconds = number / divisor
            guard abs(seconds) < 1e11 else { throw TextToolError("This number is too large for a date.") }
            return Date(timeIntervalSince1970: seconds)
        }
        for style in [Date.ISO8601FormatStyle(includingFractionalSeconds: true), Date.ISO8601FormatStyle()] {
            if let date = try? style.parse(text) { return date }
        }
        // Without a time zone, the date is meant in the time of this Mac.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        throw TextToolError("Enter a Unix time such as 1767225600, or a date such as 2026-01-01T00:00:00Z.")
    }

    public static func describe(_ date: Date, now: Date = .now) -> [Row] {
        let seconds = date.timeIntervalSince1970
        return [
            Row(title: "Unix seconds", value: String(Int(seconds.rounded(.down)))),
            Row(title: "Unix milliseconds", value: String(Int((seconds * 1000).rounded()))),
            Row(title: "ISO 8601", value: date.formatted(.iso8601)),
            Row(title: "This Mac's time", value: date.formatted(date: .complete, time: .standard)),
            Row(title: "From now", value: date.formatted(.relative(presentation: .numeric))),
        ]
    }

    // MARK: - Hash and UUID

    public static func hashes(of text: String) -> [Row] {
        let data = Data(text.utf8)
        func hex(_ digest: some Sequence<UInt8>) -> String { digest.map { String(format: "%02x", $0) }.joined() }
        return [
            Row(title: "MD5", value: hex(Insecure.MD5.hash(data: data))),
            Row(title: "SHA-1", value: hex(Insecure.SHA1.hash(data: data))),
            Row(title: "SHA-256", value: hex(SHA256.hash(data: data))),
            Row(title: "SHA-512", value: hex(SHA512.hash(data: data))),
        ]
    }

    public static func uuids(count: Int) -> [String] {
        (0..<max(0, min(count, 1000))).map { _ in UUID().uuidString.lowercased() }
    }
}
