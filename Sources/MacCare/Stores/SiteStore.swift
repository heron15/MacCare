// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import Network
import Observation

struct Site: Codable, Identifiable, Equatable {
    var id = UUID()
    let url: URL

    var name: String { url.absoluteString.replacing(/^https?:\/\//, with: "").replacing(/\/$/, with: "") }
}

/// Checks the user's sites every few minutes. Does nothing until a site is added.
@MainActor
@Observable
final class SiteStore {
    private struct Settings: Codable {
        var sites: [Site] = []
        var checksInBackground = true
        var minutes = 5
    }

    private static let preference = Preference(key: "sites.settings", defaultValue: Settings())
    private static let certificateWarningDays = 14

    private(set) var results: [Site.ID: SiteResult] = [:]
    private(set) var checking: Set<Site.ID> = []
    private var settings: Settings { didSet { Self.preference.save(settings) } }

    @ObservationIgnored private let checker = SiteChecker()
    @ObservationIgnored private let notifications: NotificationService
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var failures: [Site.ID: Int] = [:]
    @ObservationIgnored private var warnedCertificates: [Site.ID: Date] = [:]

    init(notifications: NotificationService) {
        self.notifications = notifications
        settings = Self.preference.load()
    }

    var sites: [Site] { settings.sites }
    var isMonitoring: Bool { settings.checksInBackground && !sites.isEmpty }
    var downCount: Int { sites.count { results[$0.id]?.isUp == false } }

    var checksInBackground: Bool {
        get { settings.checksInBackground }
        set {
            settings.checksInBackground = newValue
            restart()
        }
    }

    var minutes: Int {
        get { settings.minutes }
        set {
            settings.minutes = newValue
            restart()
        }
    }

    /// Also called when the app starts, to go on with saved sites.
    func restart() {
        loop?.cancel()
        loop = nil
        guard isMonitoring else { return }
        let interval = Duration.seconds(max(minutes, 1) * 60)
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkAll()
                // The tolerance lets macOS do this together with other work, which saves battery.
                try? await Task.sleep(for: interval, tolerance: interval / 10)
            }
        }
    }

    /// Returns false when the text is not an address.
    func add(_ text: String) -> Bool {
        guard let url = SiteChecker.address(from: text) else { return false }
        guard !sites.contains(where: { $0.url == url }) else { return true }
        let site = Site(url: url)
        settings.sites.append(site)
        if isMonitoring, loop == nil { restart() } else { Task { await check(site) } }
        return true
    }

    func remove(_ site: Site) {
        settings.sites.removeAll { $0.id == site.id }
        results[site.id] = nil
        failures[site.id] = nil
        if sites.isEmpty { restart() }
    }

    func checkAll() async {
        // Without a network every site would look down.
        guard await Self.isOnline() else { return }
        await withTaskGroup(of: Void.self) { group in
            for (index, site) in sites.enumerated() {
                if index >= 4 { await group.next() }
                group.addTask { await self.check(site) }
            }
        }
    }

    private func check(_ site: Site) async {
        guard checking.insert(site.id).inserted else { return }
        defer { checking.remove(site.id) }
        let result = await checker.check(site.url)
        guard !Task.isCancelled, sites.contains(where: { $0.id == site.id }) else { return }
        results[site.id] = result
        notify(site, result)
    }

    // MARK: - Messages

    private func notify(_ site: Site, _ result: SiteResult) {
        switch result.health {
        case .up:
            if failures[site.id, default: 0] >= 2 { notifications.send(id: "site-\(site.id)", title: "\(site.name) is back", body: "It answers again.") }
            failures[site.id] = 0
        case let .down(reason):
            // One failed check can be a short hiccup, so the message comes with the second one.
            failures[site.id, default: 0] += 1
            if failures[site.id] == 2 { notifications.send(id: "site-\(site.id)", title: "\(site.name) is down", body: reason) }
        }
        if let days = result.daysOfCertificateLeft(), days <= Self.certificateWarningDays,
           !(warnedCertificates[site.id].map { Calendar.current.isDateInToday($0) } ?? false) {
            warnedCertificates[site.id] = .now
            notifications.send(id: "certificate-\(site.id)", title: "Certificate of \(site.name) ends soon", body: days < 0 ? "It has expired." : "Days left: \(days).")
        }
    }

    private static func isOnline() async -> Bool {
        for await path in NWPathMonitor() { return path.status == .satisfied }
        return true
    }
}
