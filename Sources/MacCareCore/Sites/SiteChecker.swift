// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import Security

public struct SiteResult: Sendable, Equatable {
    public enum Health: Sendable, Equatable {
        case up
        case down(String)
    }

    public let date: Date
    public let health: Health
    public let milliseconds: Int?
    /// When the site's certificate ends. Nil for plain http.
    public let certificateEnd: Date?

    public var isUp: Bool { health == .up }

    public func daysOfCertificateLeft(from now: Date = .now) -> Int? {
        certificateEnd.map { Int(($0.timeIntervalSince(now) / 86_400).rounded(.down)) }
    }
}

/// Asks a site for its first answer. Nothing is stored and no cookies are kept.
public struct SiteChecker: Sendable {
    public init() {}

    /// Turns `example.com` into a full address. Nil when it is not one.
    public static func address(from text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text.contains("://") ? text : "https://" + text), ["http", "https"].contains(url.scheme?.lowercased()),
              let host = url.host(), !host.isEmpty, host == "localhost" || host.contains(".") || host.contains(":") else { return nil }
        return url
    }

    public func check(_ url: URL) async -> SiteResult {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let certificate = CertificateReader()
        let start = ContinuousClock.now
        do {
            // Reads only the headers. The page itself is not downloaded.
            let (_, response) = try await session.bytes(from: url, delegate: certificate)
            let time = Int((ContinuousClock.now - start) / .milliseconds(1))
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            return SiteResult(date: .now, health: Self.health(ofStatus: code), milliseconds: time, certificateEnd: certificate.end)
        } catch {
            return SiteResult(date: .now, health: .down(error.localizedDescription), milliseconds: nil, certificateEnd: certificate.end)
        }
    }

    /// An API that asks for a login, another method or a pause is still running.
    static func health(ofStatus code: Int) -> SiteResult.Health {
        if (200..<400).contains(code) || [401, 403, 405, 429].contains(code) { return .up }
        return .down("It answers with error \(code).")
    }
}

/// Notes when the certificate ends and leaves the decision about trusting it to macOS.
private final class CertificateReader: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date?

    var end: Date? { lock.withLock { date } }

    func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        if let trust = challenge.protectionSpace.serverTrust,
           let certificate = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first,
           let end = SecCertificateCopyNotValidAfterDate(certificate) as Date? {
            // The first one belongs to the address the user entered, not to where it leads.
            lock.withLock { date = date ?? end }
        }
        return (.performDefaultHandling, nil)
    }
}
