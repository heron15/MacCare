// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import CryptoKit
import Foundation

/// Checks that a download comes from the developer. The developer signs the SHA-256 of the file with a private key,
/// and the app carries the matching public key.
public struct UpdateSignature: Sendable {
    let publicKey: Data?

    /// `publicKey` is the Ed25519 key in Base64.
    public init(publicKey: String) { self.publicKey = Data(base64Encoded: publicKey) }

    func isGenuine(_ file: URL, signature: String) -> Bool {
        guard let publicKey, let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
              let signature = Data(base64Encoded: signature.trimmingCharacters(in: .whitespacesAndNewlines)),
              let digest = try? Self.digest(of: file) else { return false }
        return key.isValidSignature(signature, for: digest)
    }

    /// Read in pieces, so a large file needs little memory.
    static func digest(of file: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty { hash.update(data: data) }
        return Data(hash.finalize())
    }
}

/// Replaces the app with a newer version. Nothing is changed before the download has passed every check,
/// and everything that was downloaded is removed again afterwards.
public struct UpdateInstaller: Sendable {
    let signature: UpdateSignature
    let bundleID: String
    var download: @Sendable (_ from: URL, _ to: URL, _ progress: @escaping @Sendable (Double) -> Void) async throws -> Void = Downloader.download

    public init(publicKey: String, bundleID: String) {
        signature = UpdateSignature(publicKey: publicKey)
        self.bundleID = bundleID
    }

    /// Why the app at this place cannot be replaced, if so.
    public static func obstacle(for app: URL) -> UpdateError? {
        // macOS runs an app from a hidden copy while it is still where it was downloaded.
        if app.path.contains("/AppTranslocation/") { return .moved }
        let folder = app.deletingLastPathComponent().path
        let manager = FileManager.default
        return manager.isWritableFile(atPath: folder) && manager.isDeletableFile(atPath: app.path) ? nil : .notReplaceable(folder.lastPathComponent)
    }

    /// `progress` goes from 0 to 1 while the download runs.
    public func install(_ release: AppRelease, over app: URL, current: AppVersion?, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        if let obstacle = Self.obstacle(for: app) { throw obstacle }
        guard let archiveAddress = release.archive, let signatureAddress = release.signature else { throw UpdateError.notGenuine }

        // On the disk of the app, so the last step is a rename and cannot stop halfway.
        let work = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let archive = work.appending(path: "update.zip")
        let signatureFile = work.appending(path: "update.sig")
        try await download(signatureAddress, signatureFile) { _ in }
        try await download(archiveAddress, archive, progress)
        try Task.checkCancellation()

        let new = try await inBackground { try prepare(archive: archive, signatureFile: signatureFile, in: work, newerThan: current) }
        try Task.checkCancellation()
        do {
            _ = try FileManager.default.replaceItemAt(app, withItemAt: new)
        } catch {
            throw UpdateError.notReplaceable(app.deletingLastPathComponent().lastPathComponent)
        }
    }

    /// Checks the download and unpacks the app from it. Returns the unpacked app.
    /// Nothing is unpacked before the signature has been checked, so a file from anyone else is never opened.
    func prepare(archive: URL, signatureFile: URL, in work: URL, newerThan current: AppVersion?) throws -> URL {
        guard let signatureText = try? String(contentsOf: signatureFile, encoding: .utf8), signature.isGenuine(archive, signature: signatureText) else {
            throw UpdateError.notGenuine
        }
        let unpacked = work.appending(path: "unpacked", directoryHint: .isDirectory)
        guard (try? CommandRunner.run("/usr/bin/ditto", ["-x", "-k", archive.path, unpacked.path], timeout: 180)) != nil else { throw UpdateError.damaged }

        let names = (try? FileManager.default.contentsOfDirectory(atPath: unpacked.path)) ?? []
        guard let new = names.filter({ $0.hasSuffix(".app") }).map({ unpacked.appending(path: $0) }).first(where: { Self.info(of: $0)?.bundleID == bundleID }),
              let version = Self.info(of: new)?.version else { throw UpdateError.damaged }
        // An old version with a valid signature must not be able to replace a newer one.
        if let current, version <= current { throw UpdateError.failed("This version is not newer than the one you have.") }
        guard (try? CommandRunner.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", new.path], timeout: 120)) != nil else { throw UpdateError.damaged }
        return new
    }

    static func info(of app: URL) -> (bundleID: String, version: AppVersion)? {
        guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bundleID = list["CFBundleIdentifier"] as? String,
              let version = (list["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init) else { return nil }
        return (bundleID, version)
    }
}

/// Saves a file from the internet and reports how far it is.
enum Downloader {
    /// Nothing the app downloads is larger. A wrong address must not fill the disk.
    private static let largestFile: Int64 = 500_000_000

    @Sendable
    static func download(from address: URL, to file: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        request.setValue("MacCare", forHTTPHeaderField: "User-Agent")
        let transfer = Transfer()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let task = URLSession.shared.downloadTask(with: request) { location, response, error in
                    transfer.observation = nil
                    do {
                        guard let location, (response as? HTTPURLResponse)?.statusCode == 200 else { throw error ?? UpdateError.unreadable }
                        // The temporary file is gone when this block returns.
                        try FileManager.default.moveItem(at: location, to: file)
                        continuation.resume()
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
                transfer.observation = task.progress.observe(\.fractionCompleted) { value, _ in
                    if value.totalUnitCount > largestFile { task.cancel() } else if transfer.advance(to: value.fractionCompleted) { progress(value.fractionCompleted) }
                }
                transfer.task = task
                // The cancellation may have come before the task was stored.
                if Task.isCancelled { task.cancel() }
                task.resume()
            }
        } onCancel: {
            transfer.task?.cancel()
        }
    }

    /// Lets the cancellation reach a download that is in progress.
    private final class Transfer: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: (task: URLSessionDownloadTask?, observation: NSKeyValueObservation?) = (nil, nil)
        private var percent = -1

        /// True once per percent, so the progress is not reported thousands of times.
        func advance(to fraction: Double) -> Bool {
            lock.withLock {
                let new = Int(fraction * 100)
                defer { percent = max(percent, new) }
                return new > percent
            }
        }

        var task: URLSessionDownloadTask? {
            get { lock.withLock { stored.task } }
            set { lock.withLock { stored.task = newValue } }
        }

        var observation: NSKeyValueObservation? {
            get { lock.withLock { stored.observation } }
            set { lock.withLock { stored.observation = newValue } }
        }
    }
}
