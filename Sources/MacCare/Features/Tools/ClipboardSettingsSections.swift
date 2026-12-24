import AppKit
import MacCareCore
import SwiftUI
import UniformTypeIdentifiers

struct ClipboardSettingsSections: View {
    @Environment(ClipboardStore.self) private var clipboard
    @State private var isDeleting = false
    @State private var isChoosingApp = false

    var body: some View {
        @Bindable var clipboard = clipboard
        Section {
            Picker("Keep", selection: $clipboard.settings.limit) {
                ForEach([50, 100, 300, 1000], id: \.self) { Text("\($0) items").tag($0) }
            }
            Toggle("Paste directly into the app I am using", isOn: $clipboard.settings.pastesDirectly)
        } header: {
            Text("History")
        } footer: {
            Text("Pinned items are always kept.").font(.caption).foregroundStyle(.secondary)
        }
        Section {
            ForEach(clipboard.settings.ignoredBundleIDs, id: \.self) { id in
                HStack {
                    Text(Self.appName(id))
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") { clipboard.settings.ignoredBundleIDs.removeAll { $0 == id } }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            Button("Add App…") { isChoosingApp = true }
        } header: {
            Text("Never save copies from")
        } footer: {
            Text("Passwords that a password manager marks as secret are never saved.").font(.caption).foregroundStyle(.secondary)
        }
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            guard case let .success(url) = result, let id = Bundle(url: url)?.bundleIdentifier,
                  !clipboard.settings.ignoredBundleIDs.contains(id) else { return }
            clipboard.settings.ignoredBundleIDs.append(id)
        }
        Section {
            if let error = clipboard.errorMessage { Label(error, systemImage: "exclamationmark.triangle") }
            if clipboard.items.isEmpty {
                Text(clipboard.search.isEmpty ? "Nothing saved yet." : "Nothing found.").foregroundStyle(.secondary)
            }
            ForEach(clipboard.items) { ClipboardRow(item: $0) }
        } header: {
            HStack {
                Text("Saved copies")
                Spacer()
                TextField("Search", text: $clipboard.search).textFieldStyle(.roundedBorder).frame(width: 160)
                Button("Delete All…") { isDeleting = true }
            }
            .controlSize(.small)
        }
        .onAppear {
            clipboard.search = ""
            clipboard.reload()
        }
        .confirmationDialog("Delete the clipboard history?", isPresented: $isDeleting) {
            Button("Delete All Except Pinned", role: .destructive) { clipboard.deleteAll(includingPinned: false) }
            Button("Delete Everything", role: .destructive) { clipboard.deleteAll(includingPinned: true) }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private static func appName(_ bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.deletingPathExtension().lastPathComponent ?? bundleID
    }
}
