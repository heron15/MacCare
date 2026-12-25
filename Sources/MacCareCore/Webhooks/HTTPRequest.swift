// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation

public struct WebhookRequest: Sendable, Equatable, Identifiable {
    public struct Header: Sendable, Equatable {
        public let name: String
        public let value: String
    }

    public let id = UUID()
    public let date: Date
    public let method: String
    /// Path with its query, such as `/stripe?test=1`.
    public let path: String
    public let headers: [Header]
    public let body: Data

    public static func == (a: Self, b: Self) -> Bool { a.id == b.id }

    public func header(_ name: String) -> String? { headers.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.value }

    /// Readable body: JSON is laid out, and nil means it is not text.
    public var bodyText: String? {
        guard let text = String(data: body, encoding: .utf8) else { return nil }
        return (try? JSONValue(parsing: text).text()) ?? text
    }

    /// Command that sends the same request again.
    public func curl(baseURL: String) -> String {
        let automatic: Set<String> = ["host", "content-length", "connection", "transfer-encoding", "accept-encoding", "expect"]
        var parts = ["curl -X \(AndroidClient.quoted(method)) \(AndroidClient.quoted(baseURL + path))"]
        parts += headers.filter { !automatic.contains($0.name.lowercased()) }.map { "-H \(AndroidClient.quoted("\($0.name): \($0.value)"))" }
        if !body.isEmpty, let text = String(data: body, encoding: .utf8) { parts.append("--data-raw \(AndroidClient.quoted(text))") }
        return parts.joined(separator: " \\\n  ")
    }
}

/// Reads one HTTP/1.1 request that arrives in pieces.
struct HTTPRequestParser {
    enum Progress: Equatable {
        case incomplete
        case complete(WebhookRequest)
        /// HTTP status to answer with.
        case refused(Int)
    }

    static let maximumHeader = 64 * 1024
    static let maximumBody = 5 * 1024 * 1024

    private var buffer = Data()

    mutating func add(_ data: Data) -> Progress {
        buffer.append(data)
        guard let end = buffer.firstRange(of: Data("\r\n\r\n".utf8)) else {
            return buffer.count > Self.maximumHeader ? .refused(431) : .incomplete
        }
        guard end.lowerBound <= Self.maximumHeader else { return .refused(431) }
        let lines = String(decoding: buffer[..<end.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let start = lines[0].split(separator: " ")
        guard start.count == 3, start[2].hasPrefix("HTTP/1") else { return .refused(400) }
        let headers = lines.dropFirst().compactMap { line -> WebhookRequest.Header? in
            guard let colon = line.firstIndex(of: ":") else { return nil }
            return .init(name: String(line[..<colon]), value: line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
        }
        func header(_ name: String) -> String? { headers.first { $0.name.lowercased() == name }?.value }

        let rest = buffer[end.upperBound...]
        let body: Data
        if header("transfer-encoding")?.lowercased().contains("chunked") == true {
            switch Self.joinChunks(rest) {
            case let .success(data?): body = data
            case .success(nil): return rest.count > Self.maximumBody * 2 ? .refused(413) : .incomplete
            case let .failure(refusal): return .refused(refusal.status)
            }
        } else {
            let text = header("content-length") ?? "0"
            guard let length = Int(text), length >= 0 else { return .refused(400) }
            guard length <= Self.maximumBody else { return .refused(413) }
            guard rest.count >= length else { return .incomplete }
            body = Data(rest.prefix(length))
        }
        return .complete(WebhookRequest(date: .now, method: String(start[0]), path: String(start[1]), headers: headers, body: body))
    }

    private struct Refusal: Error { let status: Int }

    /// Returns nil while the last chunk is missing.
    private static func joinChunks(_ data: Data) -> Result<Data?, Refusal> {
        var rest = data
        var body = Data()
        while let lineEnd = rest.firstRange(of: Data("\r\n".utf8)) {
            let line = String(decoding: rest[..<lineEnd.lowerBound], as: UTF8.self)
            guard let size = Int(line.split(separator: ";").first ?? "", radix: 16), size >= 0 else { return .failure(Refusal(status: 400)) }
            if size == 0 { return .success(body) }
            guard body.count + size <= maximumBody else { return .failure(Refusal(status: 413)) }
            let chunk = rest[lineEnd.upperBound...]
            guard chunk.count >= size + 2 else { return .success(nil) }
            body += chunk.prefix(size)
            rest = chunk.dropFirst(size + 2)
        }
        return .success(nil)
    }
}
