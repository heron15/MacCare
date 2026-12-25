// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

struct ImageToolsView: View {
    @Environment(ImageToolsStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Section {
                DropArea(title: "Drop pictures here", detail: "Copies are saved next to the originals, which stay as they are.", symbol: "photo.badge.plus", types: [.image], onAdd: store.add)
                Picker("Format", selection: $store.options.format) {
                    Text("Same as the original").tag(ImageFormat?.none)
                    ForEach(store.formats) { Text($0.title).tag(Optional($0)) }
                }
                Picker("Longest side", selection: $store.options.maximumSide) {
                    Text("Unchanged").tag(Int?.none)
                    ForEach([3840, 2560, 1920, 1280, 1024, 512], id: \.self) { Text("\(String($0)) pixels").tag(Optional($0)) }
                }
                if store.options.format?.hasQuality != false {
                    LabeledContent("Quality") {
                        HStack {
                            Slider(value: $store.options.quality, in: 0.3...1, step: 0.05).frame(maxWidth: 220).labelsHidden()
                            Text(Format.percent(store.options.quality)).monospacedDigit().frame(width: 44, alignment: .trailing)
                        }
                    }
                }
            } header: {
                Text("Smaller pictures")
            } footer: {
                Text("Copies contain no location, camera or date information. PNG keeps every detail, so choose WebP or JPEG to make it much smaller.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !store.queue.entries.isEmpty { results }
            Section {
                DropArea(title: "Drop one square picture here", detail: "PNG, at least 512 pixels wide. 1024 is best.", symbol: "photo.badge.plus", types: [.image], allowsSeveral: false) { files in
                    if let file = files.first { Task { await store.createIcons(from: file) } }
                }
                .disabled(store.isCreatingIcons)
                if store.isCreatingIcons { ProgressView().controlSize(.small) }
                if let problem = store.iconProblem { ProblemLabel(text: problem) }
            } header: {
                Text("App icons")
            } footer: {
                Text("Creates the iOS, Android and web icons of a Flutter app, the icons of a Next.js site and the Google Play icon, in folders named as in your project.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var results: some View {
        Section {
            ForEach(store.queue.entries) { ImageEntryRow(entry: $0) }
        } header: {
            HStack {
                Text(store.savedBytes > 0 ? "\(Format.disk(store.savedBytes)) saved" : "Results")
                Spacer()
                Button("Clear", action: store.queue.clear).controlSize(.small)
            }
        }
    }
}

private struct ImageEntryRow: View {
    let entry: FileQueue<ImageResult>.Entry

    var body: some View {
        LabeledContent {
            switch entry.state {
            case .waiting: Text("Waiting")
            case .working: ProgressView().controlSize(.small)
            case let .failed(message): Text(message).foregroundStyle(.red)
            case let .done(result):
                HStack {
                    if let output = result.output {
                        Text("\(Format.disk(result.oldBytes)) → \(Format.disk(result.newBytes))").monospacedDigit()
                        FinderButton(file: output)
                    } else {
                        Text("Already small, no copy made")
                    }
                }
            }
        } label: {
            Text(entry.file.lastPathComponent).lineLimit(1).truncationMode(.middle)
        }
    }
}
