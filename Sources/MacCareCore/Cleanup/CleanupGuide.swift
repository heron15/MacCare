// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

/// Answers what a person wants to know before deleting something.
public struct CleanupGuide: Sendable, Equatable {
    public enum Risk: Sendable { case low, medium, high }

    /// What changes right after deleting.
    public let effect: String
    /// Whether anything has to be installed or downloaded again, and how.
    public let restore: String
    public let risk: Risk
    public let riskNote: String

    init(effect: String, restore: String, risk: Risk, riskNote: String) {
        self.effect = effect
        self.restore = restore
        self.risk = risk
        self.riskNote = riskNote
    }
}
