// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ProcessFilterBar: View {
    @Binding var filter: ProcessFilter
    let count: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar { kindPicker.pickerStyle(.segmented) }
            bar { kindPicker.pickerStyle(.menu) }
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
    }

    private func bar(kinds: () -> some View) -> some View {
        HStack(spacing: Spacing.medium) {
            kinds().labelsHidden().fixedSize()
            Picker("Quit or locked", selection: $filter.access) {
                ForEach(ProcessAccess.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .help("Locked processes belong to macOS or another user and cannot be stopped here")
            Spacer(minLength: 0)
            Text("^[\(count) item](inflect: true)").font(.caption).foregroundStyle(.secondary).fixedSize()
        }
    }

    private var kindPicker: some View {
        Picker("Show", selection: $filter.kind) {
            Text("All").tag(ProcessKind?.none)
            ForEach(ProcessKind.allCases) { Text($0.title).tag(ProcessKind?.some($0)) }
        }
    }
}

private extension ProcessAccess {
    var title: String {
        switch self {
        case .quittable: "Can quit"
        case .locked: "Locked"
        case .all: "Everything"
        }
    }

    var symbol: String {
        switch self {
        case .quittable: "xmark.circle"
        case .locked: "lock"
        case .all: "list.bullet"
        }
    }
}
