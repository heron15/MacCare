// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

extension View {
    /// Shows the result of a cleanup until the user dismisses it.
    func cleanupReport(_ report: Binding<CleanupReport?>) -> some View {
        sheet(isPresented: Binding(get: { report.wrappedValue != nil }, set: { if !$0 { report.wrappedValue = nil } })) {
            if let report = report.wrappedValue { CleanupReportView(report: report) }
        }
    }
}

private struct CleanupReportView: View {
    let report: CleanupReport
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text(report.removedPaths.isEmpty ? "Nothing was cleaned" : "Cleaning finished").font(.title3.weight(.semibold))
            if report.freedBytes > 0 {
                Label("\(Format.disk(report.freedBytes)) freed", systemImage: "checkmark.circle")
            }
            if report.trashedBytes > 0 {
                Label("\(Format.disk(report.trashedBytes)) moved to the Trash. Empty it to free the space.", systemImage: "trash")
            }
            if !report.failures.isEmpty {
                Label("^[\(report.failures.count) item](inflect: true) not removed", systemImage: "exclamationmark.triangle")
                List(report.failures) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Format.homeRelative(failure.path)).lineLimit(1).truncationMode(.middle)
                        Text(failure.message).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 160)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(Spacing.large)
        .frame(width: 440)
    }
}
