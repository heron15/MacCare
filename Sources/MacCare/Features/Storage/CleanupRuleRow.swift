// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// One kind of data, expandable to its individual folders.
struct CleanupRuleRow: View {
    let section: CleanupStore.Section
    @Environment(CleanupStore.self) private var cleanup
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(section.items) { CleanupItemRow(item: $0) }
        } label: {
            HStack(spacing: Spacing.medium) {
                Toggle(isOn: allSelected) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(section.removableItems.isEmpty)
                    .accessibilityLabel("Select \(section.rule.name)")
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Spacing.small) {
                        Text(section.rule.name)
                        if selectedCount > 0, selectedCount < section.items.count {
                            Tag(text: "\(selectedCount) of \(section.items.count)")
                        }
                    }
                    Text(section.rule.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                CleanupGuideButton(
                    title: section.rule.name, detail: section.rule.detail,
                    guide: section.rule.guide, removal: section.rule.removal
                )
                Spacer()
                if section.removableItems.isEmpty, let reason = section.items.first?.blockedReason { Tag(text: reason) }
                StatusLabel(text: section.rule.safety.title, status: section.rule.safety.status)
                    .frame(width: 90, alignment: .leading)
                Text(Format.disk(section.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
            }
            .padding(.vertical, 3)
        }
    }

    private var selectedCount: Int { section.items.count(where: cleanup.isSelected) }

    private var allSelected: Binding<Bool> {
        Binding(
            get: { !section.removableItems.isEmpty && section.removableItems.allSatisfy(cleanup.isSelected) },
            set: { cleanup.setSelected($0, items: section.items) }
        )
    }
}

private struct CleanupItemRow: View {
    let item: CleanupItem
    @Environment(CleanupStore.self) private var cleanup

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Toggle(isOn: isSelected) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(item.blockedReason != nil)
                .accessibilityLabel("Select \(item.title)")
            Text(item.title).lineLimit(1).truncationMode(.middle).help(item.path)
            if let reason = item.blockedReason { Tag(text: reason) }
            Spacer()
            if let date = item.lastModified {
                Text("Changed \(date.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary)
            }
            Button("Show in Finder", systemImage: "magnifyingglass") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show in Finder")
            Text(Format.disk(item.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .font(.callout)
    }

    private var isSelected: Binding<Bool> {
        Binding(get: { cleanup.isSelected(item) }, set: { cleanup.setSelected($0, items: [item]) })
    }
}
