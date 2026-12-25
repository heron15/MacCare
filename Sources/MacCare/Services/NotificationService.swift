// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import Foundation
import MacCareCore
import UserNotifications

@MainActor
final class NotificationService {
    /// Notifications need a bundled app. The system API crashes when run from a bare executable.
    private let isAvailable = Bundle.main.bundleIdentifier != nil

    func sendHighUsageAlert(for group: ProcessGroup) {
        send(
            id: group.id, title: "\(group.name) is using a lot of CPU",
            body: "It has been at about \(Format.cpu(group.cpuPercent)) for a while, which can heat up your Mac."
        )
    }

    /// A new message with the same `id` replaces the older one.
    func send(id: String, title: String, body: String) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)

        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(request)
        }
    }
}
