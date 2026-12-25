// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import QuickLookThumbnailing
import SwiftUI

/// Puts pictures and PDFs into one PDF. The order in the list is the order of the pages.
struct CombineView: View {
    let store: CombineStore
    let isForPictures: Bool

    var body: some View {
        @Bindable var store = store
        List {
            DropArea(
                title: isForPictures ? "Drop pictures here" : "Drop PDFs and pictures here", detail: "Drag the rows to change the order. The originals stay as they are.",
                symbol: isForPictures ? "photo.badge.plus" : "doc.badge.plus", types: isForPictures ? [.image] : [.pdf, .image], onAdd: store.add
            )
            .listRowSeparator(.hidden)
            Section("Options") {
                Picker("Page size", selection: $store.options.paper) {
                    Text("Same as the picture").tag(PaperSize?.none)
                    ForEach(PaperSize.allCases) { Text($0.title).tag(Optional($0)) }
                }
                Toggle("White margin", isOn: $store.options.hasMargin)
                Toggle("Smaller file", isOn: $store.options.isSmall).help("Pictures get fewer pixels and stronger compression")
                if store.hasPDF { PasswordField(text: $store.password) }
            }
            .disabled(store.isWorking)
            if !store.items.isEmpty {
                Section {
                    ForEach(store.items) { item in CombineRow(file: item.file) { store.remove(item.id) } }
                        .onMove(perform: store.move)
                        .disabled(store.isWorking)
                } header: {
                    HStack {
                        Text("Pages in this order")
                        Spacer()
                        Button("Sort by Name", action: store.sortByName).controlSize(.small).disabled(store.isWorking)
                    }
                }
            }
        }
        .bottomBar {
            if store.isWorking {
                ProgressView().controlSize(.small)
                Text("Creating the PDF…")
            } else if let problem = store.problem {
                ProblemLabel(text: problem).lineLimit(2)
            } else if let output = store.output {
                StatusLabel(text: "\(output.lastPathComponent) created", status: .good)
                FinderButton(file: output)
            } else if !store.items.isEmpty {
                Text("^[\(store.items.count) file](inflect: true)")
            }
            Spacer()
            if store.isWorking {
                Button("Stop", action: store.stop)
            } else {
                Button("Clear", action: store.clear).disabled(store.items.isEmpty)
            }
            Button("Create PDF…", action: store.create).buttonStyle(.borderedProminent).disabled(store.isWorking || store.items.isEmpty)
        }
    }
}

private struct CombineRow: View {
    let file: URL
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: Spacing.medium) {
            FileThumbnail(file: file)
            Text(file.lastPathComponent).lineLimit(1).truncationMode(.middle).help(file.path)
            Spacer()
            Button("Remove from List", systemImage: "minus.circle", action: onRemove)
                .labelStyle(.iconOnly).buttonStyle(.borderless).help("Remove from the list. The file stays.")
            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .padding(.vertical, 2)
    }
}

/// Small preview. Lists show only the visible ones, so nothing is kept for the others.
private struct FileThumbnail: View {
    private static let side: CGFloat = 32

    let file: URL
    @Environment(\.displayScale) private var scale
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image { Image(decorative: image, scale: scale).resizable().scaledToFit() } else { Image(systemName: "doc").foregroundStyle(.secondary) }
        }
        .frame(width: Self.side, height: Self.side)
        .task(id: file) {
            let request = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: Self.side, height: Self.side), scale: scale, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
        }
    }
}
