// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore

extension CleanupCategory {
    var title: String {
        switch self {
        case .developer: "Developer tools"
        case .projects: "Your projects"
        case .applications: "Apps"
        case .system: "Logs and Trash"
        }
    }
}

extension CleanupGuide.Risk {
    var title: String {
        switch self {
        case .low: "Low risk"
        case .medium: "Some risk"
        case .high: "High risk"
        }
    }

    var status: Status {
        switch self {
        case .low: .good
        case .medium: .warning
        case .high: .critical
        }
    }
}

extension RemovalMethod {
    var explanation: String {
        switch self {
        case .permanent: "Deleted directly. You cannot undo it, and the space is free right away."
        case .trash: "Moved to the Trash. You can put it back, and the space is free once you empty the Trash."
        }
    }
}

extension CleanupSafety {
    var title: String {
        switch self {
        case .safe: "Safe"
        case .review: "Check first"
        }
    }

    var status: Status {
        switch self {
        case .safe: .good
        case .review: .warning
        }
    }
}
