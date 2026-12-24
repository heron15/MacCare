// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// Info button that explains what deleting this data means.
struct CleanupGuideButton: View {
    let title: String
    let detail: String
    let guide: CleanupGuide
    let removal: RemovalMethod
    @State private var isPresented = false

    var body: some View {
        Button("About \(title)", systemImage: "info.circle") { isPresented = true }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("What happens if I delete this?")
            .popover(isPresented: $isPresented, arrowEdge: .trailing) { 
                CleanupGuideView(title: title, detail: detail, guide: guide, removal: removal)
             }
    }
}

struct CleanupGuideView: View {
    let title: String
    let detail: String
    let guide: CleanupGuide
    let removal: RemovalMethod

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                StatusLabel(text: guide.risk.title, status: guide.risk.status)
            }
            answer("What is it?", detail)
            answer("What happens if I delete it?", guide.effect)
            answer("Do I have to install anything again?", guide.restore)
            answer("Is there a risk?", guide.riskNote)
            answer("How is it removed?", removal.explanation)
        }
        .padding(Spacing.medium)
        .frame(width: 340)
    }

    private func answer(_ question: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(question).font(.caption).foregroundStyle(.secondary)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
