// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Place to drop files, or click to choose them.
struct DropArea: View {
    let title: String
    let detail: String
    let symbol: String
    let types: [UTType]
    var allowsSeveral = true
    let onAdd: ([URL]) -> Void
    @State private var isTargeted = false
    @State private var isChoosing = false

    var body: some View {
        Button { isChoosing = true } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.secondary)
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.large)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(isTargeted ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator, style: StrokeStyle(lineWidth: 1, dash: [5])) }
        .dropDestination(for: URL.self) { files, _ in add(files) } isTargeted: { isTargeted = $0 }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: types, allowsMultipleSelection: allowsSeveral) { result in
            if case let .success(files) = result { onAdd(files) }
        }
    }

    private func add(_ files: [URL]) -> Bool {
        let fitting = files.filter { file in
            UTType(filenameExtension: file.pathExtension).map { type in types.contains { type.conforms(to: $0) } } == true
        }
        if fitting.count < files.count { Toast.shared.show("This page cannot use all of these files", icon: .symbol("exclamationmark.triangle")) }
        if !fitting.isEmpty { onAdd(fitting) }
        return !fitting.isEmpty
    }
}

/// Small button that shows a file in Finder.
struct FinderButton: View {
    let file: URL

    var body: some View {
        Button("Show in Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show in Finder")
    }
}
