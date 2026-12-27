// MacCare © 2026 Heronmoy Biswas. GPL-3.0-only with additional terms, see NOTICE.md.

import AppKit
import MacCareCore
import SwiftUI

/// All assets of a Flutter app with their size and use. Adds, renames and removes them together with their code.
struct AssetsPage: View {
    private enum Filter: Hashable {
        case all, unused, kind(FlutterAsset.Kind)
    }

    private enum Order: String, CaseIterable {
        case folder = "Folder", size = "Largest First", date = "Newest First"
    }

    private enum Sheet: Identifiable {
        case add([URL]), online

        var id: String { if case .add = self { "add" } else { "online" } }
    }

    @Environment(FlutterCodeStore.self) private var store
    @State private var search = ""
    @State private var filter = Filter.all
    @State private var order = Order.folder
    @State private var selection: Set<FlutterAsset.ID> = []
    @State private var sheet: Sheet?
    @State private var isChoosing = false
    @State private var isTargeted = false
    @State private var toRemove: [FlutterAsset] = []
    @State private var toRename: FlutterAsset?
    @State private var newName = ""

    var body: some View {
        let shown = shown
        // Only what is visible counts, so nothing hidden is ever removed.
        let selected = shown.filter { selection.contains($0.id) }
        VStack(spacing: 0) {
            bar
            Divider()
            if store.code.assets.isEmpty, store.code.missing.isEmpty {
                ContentUnavailableView("No assets yet", systemImage: "photo.on.rectangle", description: Text("Drop pictures, icons or animations here, or find some online."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                list(shown)
            }
        }
        .bottomBar { summary(shown, selected) }
        .dropDestination(for: URL.self) { files, _ in
            let files = files.filter(\.isFileURL)
            if !files.isEmpty { sheet = .add(files) }
            return !files.isEmpty
        } isTargeted: { isTargeted = $0 }
        .overlay { if isTargeted { RoundedRectangle(cornerRadius: 8).strokeBorder(.tint, lineWidth: 3).allowsHitTesting(false) } }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case let .success(files) = result, !files.isEmpty { sheet = .add(files) }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case let .add(files): AddAssetsSheet(files: files)
            case .online: OnlineAssetsSheet()
            }
        }
        .confirmationDialog(removeTitle, isPresented: Binding(get: { !toRemove.isEmpty }, set: { if !$0 { toRemove = [] } })) {
            Button("Move to Trash", role: .destructive) { [toRemove] in Task { await store.remove(toRemove) } }
        } message: {
            Text(removeMessage)
        }
        .alert("Rename", isPresented: Binding(get: { toRename != nil }, set: { if !$0 { toRename = nil } }), presenting: toRename) { asset in
            TextField("Name", text: $newName)
            Button("Rename") { [newName] in Task { await store.rename(asset, to: newName) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The code that uses it is changed too.")
        }
    }

    // MARK: - Top

    private var bar: some View {
        HStack(spacing: Spacing.small) {
            PageSearchField(prompt: "Name, folder or constant", text: $search)
            Menu {
                Picker("Show", selection: $filter) {
                    Text("All Assets").tag(Filter.all)
                    Text("Unused").tag(Filter.unused)
                    Divider()
                    ForEach(FlutterAsset.Kind.allCases.filter { kind in store.code.assets.contains { $0.kind == kind } }, id: \.self) { Text($0.title).tag(Filter.kind($0)) }
                }
                Picker("Sort By", selection: $order) { ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
            } label: {
                Text(filterTitle)
            }
            .pickerStyle(.inline)
            .fixedSize()
            Button("Add", systemImage: "plus") { isChoosing = true }
                .help("Choose files, or drop them anywhere on this page")
            Button("Online", systemImage: "globe") { sheet = .online }
                .help("Find icons, pictures and animations, or download from a link")
        }
        .disabled(store.isWorking)
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, 8)
    }

    private var filterTitle: String {
        switch filter {
        case .all: "All"
        case .unused: "Unused"
        case let .kind(kind): kind.title
        }
    }

    private var shown: [FlutterAsset] {
        let found = store.code.assets.filter { asset in
            let fits = switch filter {
            case .all: true
            case .unused: asset.isUnused
            case let .kind(kind): asset.kind == kind
            }
            return fits && (search.isEmpty || asset.path.localizedCaseInsensitiveContains(search) || asset.constants.contains { $0.localizedCaseInsensitiveContains(search) })
        }
        return switch order {
        case .folder: found
        case .size: found.sorted { $0.size > $1.size }
        case .date: found.sorted { $0.date > $1.date }
        }
    }

    // MARK: - List

    private func list(_ shown: [FlutterAsset]) -> some View {
        List(selection: $selection) {
            if !store.code.missing.isEmpty, filter == .all, search.isEmpty { missing }
            if order == .folder {
                let folders = Dictionary(grouping: shown, by: \.folder)
                ForEach(folders.keys.sorted(), id: \.self) { folder in
                    let assets = folders[folder] ?? []
                    Section {
                        ForEach(assets) { AssetRow(asset: $0, project: store.project ?? "", showsFolder: false) }
                    } header: {
                        HStack {
                            Text(folder).truncationMode(.middle)
                            Spacer()
                            Text("\(assets.count) · \(Format.disk(assets.size))").monospacedDigit()
                        }
                        .lineLimit(1)
                    }
                }
            } else {
                ForEach(shown) { AssetRow(asset: $0, project: store.project ?? "", showsFolder: true) }
            }
        }
        .overlay { if shown.isEmpty, store.code.missing.isEmpty || filter != .all || !search.isEmpty { nothing } }
        .contextMenu(forSelectionType: FlutterAsset.ID.self) { ids in menu(for: shown.filter { ids.contains($0.id) }) } primaryAction: { ids in
            if let asset = shown.first(where: { ids.contains($0.id) }), let file = file(asset) { NSWorkspace.shared.open(file) }
        }
        .onDeleteCommand { toRemove = shown.filter { selection.contains($0.id) } }
        .disabled(store.isWorking)
    }

    @ViewBuilder
    private var nothing: some View {
        if filter == .unused, search.isEmpty {
            ContentUnavailableView("Every asset is used", systemImage: "checkmark.circle")
        } else {
            ContentUnavailableView("Nothing found", systemImage: "magnifyingglass")
        }
    }

    private var missing: some View {
        Section {
            ForEach(store.code.missing) { item in
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.constant).lineLimit(1).truncationMode(.middle)
                    Text(item.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                .help("In \(item.file)")
                .selectionDisabled()
            }
        } header: {
            HStack {
                Label("In the code, but the file is gone", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Spacer()
                Button("Clean Up") { Task { await store.removeMissing() } }
                    .controlSize(.small)
                    .help("Removes these constants. Code that still uses them will show an error, so you find it.")
            }
        }
    }

    @ViewBuilder
    private func menu(for assets: [FlutterAsset]) -> some View {
        if let asset = assets.first, assets.count == 1 {
            if let constant = asset.constants.first { Button("Copy \(constant)") { Pasteboard.copy(constant) } }
            Button("Copy Path") { Pasteboard.copy(asset.path) }
            if let file = file(asset) { Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) } }
            if !asset.places.isEmpty {
                Menu("Used In") {
                    ForEach(asset.places.prefix(30), id: \.self) { place in
                        Button(place) { if let project = store.project { NSWorkspace.shared.open(URL(fileURLWithPath: project + "/" + place)) } }
                    }
                }
            }
            Divider()
            Button("Rename…") {
                newName = (asset.name as NSString).deletingPathExtension
                toRename = asset
            }
            if ["png", "jpg", "jpeg"].contains((asset.name as NSString).pathExtension.lowercased()) {
                Button("Convert to WebP") { Task { await store.convertToWebP(asset) } }
            }
            if !asset.isBundled, asset.kind != .font { Button("Add \(asset.folder)/ to pubspec.yaml") { Task { await store.addToApp(asset.folder) } } }
            Divider()
        }
        if !assets.isEmpty { Button("Remove…", role: .destructive) { toRemove = assets } }
    }

    private func file(_ asset: FlutterAsset) -> URL? {
        guard let project = store.project, let file = asset.files.first else { return nil }
        return URL(fileURLWithPath: project + "/" + file)
    }

    // MARK: - Bottom

    @ViewBuilder
    private func summary(_ shown: [FlutterAsset], _ selected: [FlutterAsset]) -> some View {
        let unused = store.code.assets.filter(\.isUnused)
        if selected.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(store.code.assets.count) assets · \(Format.disk(store.code.assets.size))")
                Group {
                    if store.code.hasGeneratedNames {
                        Text("A tool writes the asset names here, so unused ones cannot be told apart.")
                    } else {
                        Text(unused.isEmpty ? "Nothing unused" : "\(unused.count) unused · \(Format.disk(unused.size))")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        } else {
            Text("\(selected.count) selected · \(Format.disk(selected.size))")
        }
        Spacer()
        if store.isWorking { ProgressView().controlSize(.small) }
        if !selected.isEmpty {
            Button("Remove…", role: .destructive) { toRemove = selected }.disabled(store.isWorking)
        } else if !unused.isEmpty {
            Button("Select Unused") {
                (filter, search) = (.unused, "")
                selection = Set(unused.map(\.id))
            }
        }
    }

    private var removeTitle: String {
        toRemove.count == 1 ? "Remove \(toRemove[0].name)?" : "Remove \(toRemove.count) assets, \(Format.disk(toRemove.size))?"
    }

    private var removeMessage: String {
        let used = toRemove.filter { $0.usage != .unused }
        let after = "The files go to the Trash, and their constants are taken out of the code."
        guard let first = used.first else { return after }
        let place = first.places.first.map { " in \($0)" } ?? ""
        let warning = used.count == 1 ? "\(first.name) is still used\(place)." : "\(used.count) of them are still used, such as \(first.name)\(place)."
        return "\(warning) The app will show errors there until you change it.\n\n\(after)"
    }
}

private extension [FlutterAsset] {
    var size: Int64 { reduce(0) { $0 + $1.size } }
}

private struct AssetRow: View {
    let asset: FlutterAsset
    let project: String
    let showsFolder: Bool

    var body: some View {
        HStack(spacing: Spacing.medium) {
            AssetThumbnail(source: source, symbol: asset.kind.symbol, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(asset.name).lineLimit(1).truncationMode(.middle)
                Text(showsFolder ? asset.folder : asset.constants.first ?? asset.kind.title)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Spacing.small)
            if asset.isUnused {
                StatusLabel(text: "Unused", status: .serious).fixedSize()
            } else if asset.usage == .possible {
                Tag(text: "Maybe used").help("The code puts paths in this folder together while the app runs, so MacCare cannot tell.")
            } else if !asset.isBundled, asset.kind != .font {
                Tag(text: "Not in app").help("pubspec.yaml does not list it, so it is not part of the finished app. That is right for files that only tools need, such as the picture for the app icon.")
            }
            Text(Format.disk(asset.size)).font(.callout).monospacedDigit().foregroundStyle(.secondary).frame(width: 68, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .help(asset.places.isEmpty ? asset.path : "\(asset.path)\nUsed in \(asset.places.prefix(4).joined(separator: ", "))")
    }

    private var source: AssetThumbnail.Source? {
        guard asset.kind.canBeDrawn, let file = asset.files.first else { return nil }
        return .file(URL(fileURLWithPath: project + "/" + file), asset.date)
    }
}
