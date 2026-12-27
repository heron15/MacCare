// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import MacCareCore
import SwiftUI

/// The colors that a Flutter app keeps in classes such as `AppColors`.
struct ColorsPage: View {
    @Environment(FlutterCodeStore.self) private var store
    @State private var search = ""
    @State private var onlyUnused = false
    @State private var selection: Set<FlutterColor.ID> = []
    @State private var newColor = Color.blue
    @State private var newName = ""
    @State private var toRemove: [FlutterColor] = []

    var body: some View {
        let shown = shown
        let selected = shown.filter { selection.contains($0.id) }
        let unused = store.code.colors.filter { !$0.isUsed }
        VStack(spacing: 0) {
            HStack(spacing: Spacing.small) {
                PageSearchField(prompt: "Name or HEX", text: $search)
                Toggle("Unused", isOn: $onlyUnused).toggleStyle(.button)
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, 8)
            Divider()
            List(selection: $selection) {
                ForEach(shown) { ColorRow(color: $0) }
            }
            .overlay {
                if shown.isEmpty {
                    ContentUnavailableView(store.code.colors.isEmpty ? "No colors yet" : onlyUnused && search.isEmpty ? "Every color is used" : "Nothing found", systemImage: "paintpalette")
                }
            }
            .contextMenu(forSelectionType: FlutterColor.ID.self) { ids in
                let colors = shown.filter { ids.contains($0.id) }
                if let color = colors.first, colors.count == 1 {
                    Button("Copy \(color.constant)") { Pasteboard.copy(color.constant) }
                    if let value = color.value { Button("Copy \(Color(argb: value).hex)") { Pasteboard.copy(Color(argb: value).hex) } }
                }
                if !colors.isEmpty { Button("Remove…", role: .destructive) { toRemove = colors } }
            }
            .onDeleteCommand { toRemove = selected }
            Divider()
            HStack(spacing: Spacing.small) {
                ColorPicker("Color", selection: $newColor).labelsHidden()
                TextField("New color, for example: primary blue", text: $newName).textFieldStyle(.roundedBorder).onSubmit(add)
                Button("Add", action: add).disabled(DartName.camelCase(newName).isEmpty || store.isWorking)
                    .help("Adds it to \(store.colorHome?.className ?? "AppColors") in \(store.colorHome?.file ?? "the code")")
            }
            .padding(Spacing.medium)
        }
        .bottomBar {
            if selected.isEmpty {
                Text("\(store.code.colors.count) colors · \(unused.isEmpty ? "nothing unused" : "\(unused.count) unused")")
                Spacer()
                if !unused.isEmpty {
                    Button("Select Unused") {
                        (onlyUnused, search) = (true, "")
                        selection = Set(unused.map(\.id))
                    }
                }
            } else {
                Text("\(selected.count) selected")
                Spacer()
                Button("Remove…", role: .destructive) { toRemove = selected }.disabled(store.isWorking)
            }
        }
        .confirmationDialog(toRemove.count == 1 ? "Remove \(toRemove[0].constant)?" : "Remove \(toRemove.count) colors?", isPresented: Binding(get: { !toRemove.isEmpty }, set: { if !$0 { toRemove = [] } })) {
            Button("Remove from the Code", role: .destructive) { [toRemove] in Task { await store.remove(toRemove) } }
        } message: {
            let used = toRemove.count(where: \.isUsed)
            Text(used == 0 ? "No code uses \(toRemove.count == 1 ? "it" : "them"). To undo, use Git." : "\(used) still used in the code. The app will show errors there until you change it. To undo, use Git.")
        }
    }

    private var shown: [FlutterColor] {
        store.code.colors.filter { color in
            (!onlyUnused || !color.isUsed)
                && (search.isEmpty || color.constant.localizedCaseInsensitiveContains(search) || color.value.map { Color(argb: $0).hex.localizedCaseInsensitiveContains(search) } == true)
        }
    }

    private func add() {
        let (value, name) = (newColor.argb, newName)
        Task { if await store.addColor(value, name: name) { newName = "" } }
    }
}

private struct ColorRow: View {
    let color: FlutterColor

    var body: some View {
        HStack(spacing: Spacing.medium) {
            RoundedRectangle(cornerRadius: 6)
                .fill(color.value.map { Color(argb: $0) } ?? .clear)
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
                .overlay { if color.value == nil { Image(systemName: "questionmark").foregroundStyle(.secondary) } }
                .frame(width: 28, height: 28)
            Text(color.constant).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: Spacing.small)
            if !color.isUsed { StatusLabel(text: "Unused", status: .serious).fixedSize() }
            Text(color.value.map { Color(argb: $0).hex } ?? "From other code").font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .help(color.file)
    }
}
