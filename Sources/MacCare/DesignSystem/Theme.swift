// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import SwiftUI

enum Spacing {
    static let small: CGFloat = 6
    static let medium: CGFloat = 12
    static let large: CGFloat = 20
}

/// A state shown with colour, icon and words, never colour alone.
enum Status: Int, Comparable {
    case good, warning, serious, critical

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var color: Color {
        switch self {
        case .good: .green
        case .warning: .yellow
        case .serious: .orange
        case .critical: .red
        }
    }

    var symbol: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .warning: "exclamationmark.circle.fill"
        case .serious, .critical: "exclamationmark.triangle.fill"
        }
    }
}
