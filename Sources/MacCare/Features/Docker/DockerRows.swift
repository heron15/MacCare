// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct DockerJunkRow: View {
    let item: DockerJunk
    @Environment(DockerStore.self) private var docker

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Toggle(isOn: Binding(get: { docker.isSelected(item) }, set: { docker.setSelected($0, item: item) })) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel("Select \(title)")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1).truncationMode(.middle).help(title)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            CleanupGuideButton(title: title, detail: item.detail, guide: item.guide, removal: .permanent)
            Spacer()
            StatusLabel(text: item.safety.title, status: item.safety.status).frame(width: 90, alignment: .leading)
            Text(Format.disk(item.size)).monospacedDigit().frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 3)
    }

    private var title: String {
        switch item {
        case .buildCache: "Build cache"
        case let .image(reference, _, _): reference
        }
    }

    private var subtitle: String {
        switch item {
        case .buildCache: item.detail
        case let .image(_, _, age): "Unused image, created \(age)"
        }
    }
}

struct DockerUsageRow: View {
    let usage: DockerUsage

    var body: some View {
        HStack(spacing: Spacing.medium) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(title) (\(usage.count))")
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Format.disk(usage.size)).monospacedDigit()
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch usage.kind {
        case .images: "Images"
        case .containers: "Containers"
        case .volumes: "Volumes"
        case .buildCache: "Build cache"
        }
    }

    private var note: String {
        switch usage.kind {
        case .images: "Images used by a container are kept."
        case .containers: "Always kept. They can hold your data."
        case .volumes: "Always kept. Databases usually live here."
        case .buildCache: "Speeds up “docker build”."
        }
    }
}
