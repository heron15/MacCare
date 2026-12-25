// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import Observation

/// Looks for a newer version once a day, and installs it when the user asks for it.
@MainActor
@Observable
final class UpdateStore {
    enum Phase: Equatable {
        case idle, checking, upToDate
        case available(AppRelease)
        /// From 0 to 1. At 1 the download is checked and the app replaced.
        case installing(AppRelease, progress: Double)
        case failed(String)
    }

    private struct Saved: Codable {
        var checksAutomatically = true
        var lastCheck: Date?
        /// The version the user was last told about.
        var announced: String?
    }

    private static let preference = Preference(key: "updates.settings", defaultValue: Saved())
    private static let interval: TimeInterval = 24 * 3600

    private(set) var phase: Phase = .idle
    private var saved: Saved { didSet { Self.preference.save(saved) } }

    /// Nil when MacCare runs without its app bundle, as with `swift run`. Then there is nothing to replace.
    @ObservationIgnored private let current = AppInfo.version.flatMap(AppVersion.init)
    @ObservationIgnored private let feed = UpdateFeed(repository: AppInfo.repository)
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(notifications: NotificationService) {
        self.notifications = notifications
        saved = Self.preference.load()
    }

    var isSupported: Bool { current != nil }
    var lastCheck: Date? { saved.lastCheck }

    var available: AppRelease? {
        switch phase {
        case let .available(release), let .installing(release, _): release
        default: nil
        }
    }

    var checksAutomatically: Bool {
        get { saved.checksAutomatically }
        set { saved.checksAutomatically = newValue }
    }

    /// Why this copy cannot replace itself, if so. The user then downloads the version by hand.
    var obstacle: String? { UpdateInstaller.obstacle(for: Bundle.main.bundleURL)?.localizedDescription }

    // MARK: - Looking

    /// Called once when the app starts. Wakes up a few times a day, which costs nothing while it waits.
    func start() {
        guard isSupported, loop == nil else { return }
        loop = Task { [weak self] in
            // Not during the launch, when the Mac is busy.
            try? await Task.sleep(for: .seconds(60), tolerance: .seconds(30))
            while !Task.isCancelled {
                await self?.checkIfDue()
                try? await Task.sleep(for: .seconds(6 * 3600), tolerance: .seconds(1800))
            }
        }
    }

    private func checkIfDue() async {
        guard checksAutomatically, phase == .idle || phase == .upToDate,
              saved.lastCheck.map({ Date.now.timeIntervalSince($0) >= Self.interval }) ?? true else { return }
        await check(isAutomatic: true)
    }

    /// A check the user did not ask for stays quiet when it fails, for example without a network.
    func check(isAutomatic: Bool = false) async {
        guard let current, phase != .checking, available == nil else { return }
        let before = phase
        phase = .checking
        do {
            let release = try await feed.latest()
            saved.lastCheck = .now
            guard let release, release.version > current else {
                phase = .upToDate
                return
            }
            phase = .available(release)
            announce(release)
        } catch {
            phase = isAutomatic ? before : .failed(error is UpdateError ? error.localizedDescription : "GitHub could not be reached. Check your internet connection.")
        }
    }

    private func announce(_ release: AppRelease) {
        guard saved.announced != release.version.description else { return }
        saved.announced = release.version.description
        notifications.send(id: "update", title: "MacCare \(release.version) is available", body: "Open MacCare and choose About to install it.")
    }

    // MARK: - Installing

    /// Downloads the version, checks its signature, replaces the app and opens it again.
    func install() async {
        guard case let .available(release) = phase, let bundleID = Bundle.main.bundleIdentifier else { return }
        phase = .installing(release, progress: 0)
        let installer = UpdateInstaller(publicKey: AppInfo.updateKey, bundleID: bundleID)
        do {
            try await installer.install(release, over: Bundle.main.bundleURL, current: current) { [weak self] fraction in
                Task { @MainActor in
                    guard let self, case .installing = self.phase else { return }
                    self.phase = .installing(release, progress: fraction)
                }
            }
            Self.reopen()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// Starts the new version as soon as this one has ended.
    private static func reopen() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; exec /usr/bin/open "$2""#, "sh",
            String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ]
        try? process.run()
        NSApp.terminate(nil)
    }
}
