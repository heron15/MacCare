// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// The app that runs, with hot reload and its log. Part of the Run section.
struct FlutterRunPanel: View {
    @Environment(FlutterRunStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.small) {
                status
                Spacer(minLength: Spacing.small)
                if store.isActive {
                    Button("Stop", systemImage: "stop.fill", role: .destructive, action: store.stop)
                } else {
                    Button("Close", action: store.close)
                }
            }
            if store.isActive {
                HStack(spacing: Spacing.small) {
                    Button("Hot Reload", systemImage: "bolt.fill") { store.reload(restart: false) }
                        .keyboardShortcut("r")
                        .help("Shows changed code and keeps the state of the app (⌘R)")
                    Button("Restart", systemImage: "arrow.clockwise") { store.reload(restart: true) }
                        .keyboardShortcut("r", modifiers: [.command, .shift])
                        .help("Starts the app from the beginning with the changed code (⇧⌘R)")
                    if store.isReloading { ProgressView().controlSize(.small) }
                    Spacer(minLength: Spacing.small)
                    if store.screenDevice != nil {
                        Button("Show Screen", systemImage: "rectangle.on.rectangle") { Task { await store.showScreen() } }
                            .help("See and control the device in a window, with scrcpy")
                    }
                }
                .disabled(store.phase != .running || store.isReloading)
                if store.screenDevice?.kind == .phone {
                    Toggle("Show the phone's screen when the app starts", isOn: $store.showsScreen).toggleStyle(.checkbox).font(.callout)
                }
            }
            if let note = store.note { Text(note).font(.callout).foregroundStyle(.secondary).lineLimit(4).textSelection(.enabled) }
            LogTextView(lines: store.lines, generation: store.generation)
                .frame(height: 240)
                .background(.background, in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.separator) }
                .overlay { if store.lines.isEmpty { Text("The log appears here").font(.callout).foregroundStyle(.secondary) } }
            HStack {
                Spacer()
                Button("Clear", action: store.clear)
                CopyButton(title: "Copy Log", text: store.lines.isEmpty ? "" : store.lines.map(\.text).joined(separator: "\n"))
            }
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private var status: some View {
        let device = store.target?.name ?? ""
        switch store.phase {
        case let .starting(text):
            ProgressView().controlSize(.small)
            Text(text).lineLimit(1).truncationMode(.middle)
        case .running: StatusLabel(text: "Running on \(device)", status: .good)
        case let .ended(problem?): ProblemLabel(text: problem)
        case .ended(nil): Text("Stopped").foregroundStyle(.secondary)
        }
    }
}
