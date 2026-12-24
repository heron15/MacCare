// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Quit button for a row, or a lock when the process must keep running.
struct ProcessStopControl: View {
    let group: ProcessGroup
    /// Passed in, because table cells can be drawn before they receive the environment.
    let actions: ProcessActionStore

    var body: some View {
        if let reason = group.protection.reason {
            Image(systemName: "lock.fill")
                .foregroundStyle(.tertiary)
                .help(reason)
                .accessibilityLabel("Protected. \(reason)")
        } else if actions.stopping.contains(group.id) {
            ProgressView().controlSize(.small)
        } else {
            Button("Quit") { actions.request(.quit, for: group) }
                .buttonStyle(.bordered)
                .controlSize(.small)
                // Works on the first click, even while another app is in front. It only opens a confirmation.
                .allowsWindowActivationEvents(true)
                .accessibilityLabel("Quit \(group.name)")
        }
    }
}
